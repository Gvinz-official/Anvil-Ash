"""Сборка гранёных мешей и запись в GLB. Нужен только numpy.

Цвета берутся из assets/materials/*.tres; оттенок каждой грани и тени в щелях лежат
в цвете вершин. Развёртка идёт вдоль самой длинной стороны каждой детали.
"""
import json
import math
import re
import struct
from contextlib import contextmanager
from pathlib import Path

import numpy as np

from rig import BONES
from sculpt import surface

ROOT = Path(__file__).resolve().parent.parent
MATERIALS = ROOT / "assets/materials"
MODELS = ROOT / "assets/models"
# Godot хранит цвет вершин в 0..1, поэтому запас яркости для бликов лежит в материале.
HEADROOM = 1.5
# Рельеф материала: текстура, плиток на метр, сила нормалей, шероховатость из текстуры.
SURFACES = {
    "wood": ("wood", 1.1, 0.8), "wood_dark": ("wood", 1.1, 0.8), "wood_light": ("wood", 1.1, 0.7),
    "straw": ("wood", 3.0, 0.8), "stone": ("stone", 1.3, 1.0), "stone_dark": ("stone", 1.3, 1.0),
    "stone_light": ("stone", 1.3, 0.9), "brick": ("stone", 2.4, 1.0), "roof": ("stone", 1.6, 1.0),
    "plaster": ("plaster", 0.5, 0.9), "crust": ("plaster", 4.0, 0.45), "burlap": ("cloth", 5.0, 1.2), "iron": ("iron", 2.2, 0.9), "steel": ("steel", 4.5, 0.6), "gold": ("iron", 5.0, 0.5),
    "cloth_red": ("cloth", 9.0, 0.9), "cloth_blue": ("cloth", 9.0, 0.9), "linen": ("cloth", 7.0, 1.0), "skin": ("skin", 9.0, 0.5), "leather": ("leather", 7.0, 0.7),
    "dirt": ("ground", 0.6, 1.0), "grass": ("ground", 0.45, 0.8), "grass_dark": ("ground", 0.45, 0.8), "hill": ("ground", 0.12, 0.6),
    "leaf": ("ground", 1.0, 0.7), "leaf_light": ("ground", 1.0, 0.7),
}
TEXTURE_MEAN = 0.8
# Глубина рельефа в метрах: её рисует рейтрейсинг по карте высот в surface.gdshader.
RELIEF = {"stone": 0.013, "stone_dark": 0.013, "stone_light": 0.011, "brick": 0.012, "roof": 0.014, "wood": 0.006, "wood_dark": 0.007,
          "wood_light": 0.005, "plaster": 0.008, "dirt": 0.028, "straw": 0.008}
# Шейдер материала и его особые параметры; остальные остаются обычными StandardMaterial3D.
SHADERS = {
    **{name: ("metal", {}) for name in ("iron", "steel", "gold")},
    **{name: ("surface", {}) for name in ("wood", "wood_dark", "wood_light", "straw", "brick", "roof", "plaster", "crust", "burlap")},
    **{name: ("surface", {"puddles": 0.8}) for name in ("stone", "stone_dark", "stone_light")},
    "dirt": ("surface", {"puddles": 1.0}),
    **{name: ("surface", {"meadow": 1.0}) for name in ("grass", "grass_dark", "hill")},
    **{name: ("foliage", {}) for name in ("leaf", "leaf_light")},
    "lamp_glow": ("lamp", {}),
    **{name: ("cloth", {}) for name in ("cloth_red", "cloth_blue", "linen")},
    **{name: ("branch", {}) for name in ("twig", "twig_light", "spruce")},
    "skin": ("skin", {}), "hair": ("hair", {}), "thatch": ("hair", {"sheen": 0.15}), "eye": ("eye", {}),
    "water": ("water", {}),
}
# Округлые детали получают во столько раз больше граней; ниже этого угла грани сглаживаются.
ROUNDNESS = 2.2
SMOOTH_ANGLE = 38.0
# Эти материалы остаются гранёными.
FACETED = {"stone", "stone_dark", "stone_light", "brick", "leaf", "leaf_light", "hill", "grass", "grass_dark", "dirt", "ash", "roof"}
# Эти модели сами собирают упрощённый силуэт для теней из крупных деталей.
SILHOUETTES = {"workbench", "rack", "counter", "wagon", "dummy", "quench_barrel", "legend_plinth"}
WEAR = 1.22
TAU = math.tau


def vec(*a):
    return np.array(a, float)


def euler(rx=0.0, ry=0.0, rz=0.0):
    """Поворот в градусах, порядок осей как у Godot (YXZ)."""
    x, y, z = (math.radians(a) for a in (rx, ry, rz))
    cx, sx, cy, sy, cz, sz = math.cos(x), math.sin(x), math.cos(y), math.sin(y), math.cos(z), math.sin(z)
    return (
        np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
        @ np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]])
        @ np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])
    )


def ellipse(rx, rz, y, n, center=(0.0, 0.0), phase=0.0, power=1.0):
    """Кольцо в плоскости XZ; power < 1 делает его угловатее."""
    a = np.arange(n) / n * TAU + phase
    c, s = np.cos(a), np.sin(a)
    return np.stack([
        center[0] + rx * np.sign(c) * np.abs(c) ** power,
        np.full(n, float(y)),
        center[1] + rz * np.sign(s) * np.abs(s) ** power,
    ], 1)


def smooth_normals(tris, group, sharp):
    """Нормали вершин: соседние грани одной детали усредняются, если угол между ними меньше sharp (свой у каждой грани)."""
    cross = np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0])
    flat = cross / np.linalg.norm(cross, axis=1, keepdims=True)
    result = np.repeat(flat, 3, 0)
    keys = np.concatenate([np.repeat(group, 3)[:, None], (tris.reshape(-1, 3) * 20000).round()], 1).astype(np.int64)
    order = np.lexsort(keys.T)
    fresh = np.r_[True, (np.diff(keys[order], axis=0) != 0).any(1)]
    start = np.flatnonzero(fresh)
    size = np.diff(np.r_[start, len(order)])
    # Все пары углов, сошедшихся в одной точке.
    repeat = np.repeat(size, size)
    first = np.repeat(np.arange(len(order)), repeat)
    begin = np.repeat(np.repeat(start, size), repeat)
    second = begin + np.arange(len(first)) - np.repeat(np.cumsum(repeat) - repeat, repeat)
    a, b = order[first], order[second]
    near = np.einsum("ij,ij->i", flat[a // 3], flat[b // 3]) > np.cos(np.radians(sharp))[a // 3]
    total = np.zeros_like(result)
    np.add.at(total, a[near], cross[b[near] // 3])
    length = np.linalg.norm(total, axis=1, keepdims=True)
    return np.where(length > 1e-12, total / np.maximum(length, 1e-12), result)


def rounder(n):
    return n if n < 6 else int(round(n * ROUNDNESS / 2)) * 2


def soften(path, radii, tints):
    """Удваивает точки ломаной сплайном Катмулла — Рома."""
    p = np.concatenate([[2 * path[0] - path[1]], path, [2 * path[-1] - path[-2]]])
    mid = (-p[:-3] + 9 * p[1:-2] + 9 * p[2:-1] - p[3:]) / 16
    points = np.empty((len(path) * 2 - 1, 3))
    points[::2], points[1::2] = path, mid
    between = lambda v: np.interp(np.arange(len(points)) / 2, np.arange(len(path)), v)
    return points, between(radii), None if tints is None else between(tints)


class Model:
    def __init__(self, name, seed=1):
        self.name = name
        self.rng = np.random.default_rng(seed)
        self.parts = {}
        self.part("Mesh")
        self._basis, self._origin = np.eye(3), np.zeros(3)
        # Свой генератор, чтобы развёртка и силуэты не сдвигали остальной узор.
        self._uv_rng = np.random.default_rng(seed + 1000)
        self.auto_shadow = name in SILHOUETTES
        # Правило, по которому новые грани следуют за костями; None — модель без скелета.
        self._weigher = None
        self.weighers = {}
        # Насколько ткань колышется на ветру: функция точек -> 0..1.
        self._flutter = None
        self.flutters = {}
        # Свои нормали: крона из карточек освещается как цельный ком.
        self._bend = None
        self.bends = {}
        # Угол сглаживания отдельных деталей и общий изгиб постройки.
        self._soft = None
        self.softs = {}
        self._warp = None

    @contextmanager
    def bone(self, weigher):
        saved, self._weigher = self._weigher, weigher
        yield self
        self._weigher = saved

    @contextmanager
    def flutter(self, fn):
        saved, self._flutter = self._flutter, fn
        yield self
        self._flutter = saved

    @contextmanager
    def soft(self, angle):
        """Сглаживает грани до этого угла, даже если материал обычно гранёный."""
        saved, self._soft = self._soft, angle
        yield self
        self._soft = saved

    @contextmanager
    def warp(self, fn):
        """Кривит всё построенное внутри: fn(точки) -> точки в текущей системе координат."""
        saved, basis, origin = self._warp, self._basis.copy(), self._origin.copy()
        inverse = np.linalg.inv(basis)
        self._warp = lambda p: fn((p - origin) @ inverse.T) @ basis.T + origin
        yield self
        self._warp = saved

    @contextmanager
    def bend(self, fn):
        saved, self._bend = self._bend, fn
        yield self
        self._bend = saved

    def part(self, name):
        """Дальнейшие грани попадут в отдельный узел с этим именем."""
        self._faces = self.parts.setdefault(name, {})

    @contextmanager
    def at(self, pos=(0, 0, 0), rot=(0, 0, 0), scale=1.0):
        saved = self._basis, self._origin
        self._origin = self._origin + self._basis @ np.array(pos, float)
        self._basis = self._basis @ (rot if isinstance(rot, np.ndarray) else euler(*rot)) * scale
        yield self
        self._basis, self._origin = saved

    def rand(self, amount):
        return self.rng.uniform(-amount, amount)

    def add(self, tris, mat, tint=1.0, closed=True, both=False, uv=None):
        """tris — (N,3,3). tint — число, RGB, по граням (N,) или по вершинам (N,3,3)."""
        tris = np.asarray(tris, float)
        area = np.linalg.norm(np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0]), axis=1)
        keep = area > 1e-10
        tint = np.asarray(tint, float)
        if tint.ndim == 1 and len(tint) == len(tris) and len(tris) != 3:
            tint = tint[:, None, None]
        color = np.broadcast_to(tint, (len(tris), 3, 3))[keep].copy()
        tris = tris[keep]
        if closed:
            middle = tris.reshape(-1, 3).mean(0)
            q = tris - middle
            if np.einsum("ij,ij->i", q[:, 0], np.cross(q[:, 1], q[:, 2])).sum() < 0:
                tris = tris[:, ::-1]
                color = color[:, ::-1]
        uv = self._unwrap(tris) if uv is None else np.asarray(uv, float)[keep]
        tris = tris @ self._basis.T + self._origin
        if self._warp is not None:
            tris = self._warp(tris.reshape(-1, 3)).reshape(-1, 3, 3)
        if np.linalg.det(self._basis) < 0:
            tris, color, uv = tris[:, ::-1], color[:, ::-1], uv[:, ::-1]
        if both:
            tris = np.concatenate([tris, tris[:, ::-1]])
            color = np.concatenate([color, color[:, ::-1]])
            uv = np.concatenate([uv, uv[:, ::-1]])
        self._faces.setdefault(mat, []).append((tris, color, uv))
        self.weighers.setdefault((id(self._faces), mat), []).append(self._weigher)
        self.flutters.setdefault((id(self._faces), mat), []).append(self._flutter)
        self.bends.setdefault((id(self._faces), mat), []).append(self._bend)
        self.softs.setdefault((id(self._faces), mat), []).append(self._soft)

    def sculpt(self, field, low, high, cell, mat, paint=None):
        """Гладкая форма по полю расстояний; paint(точки) — оттенок RGB."""
        points, faces = surface(field, low, high, cell)
        tint = np.ones((len(points), 3)) if paint is None else np.broadcast_to(paint(points), (len(points), 3))
        # Развёртка цилиндром вокруг оси: почти без разрезов, поэтому вершины остаются общими.
        middle = (points.min(0) + points.max(0)) / 2
        q = points - middle
        around = np.arctan2(q[:, 0], q[:, 2])
        uv = np.stack([around * np.median(np.hypot(q[:, 0], q[:, 2])), points[:, 1]], 1)[faces]
        wrap = np.ptp(uv[..., 0], axis=1) > np.pi * np.median(np.hypot(q[:, 0], q[:, 2]))
        uv[..., 0] += (wrap[:, None] & (uv[..., 0] < 0)) * 2 * np.pi * np.median(np.hypot(q[:, 0], q[:, 2]))
        self.add(points[faces], mat, tint[faces], closed=False, uv=uv)

    def sheet(self, fn, nu, nv, mat, tint=1.0, shade=None):
        """Полотно: fn(u, v) -> точки, u и v — сетки 0..1. Две стороны, без швов на гранях."""
        v, u = np.meshgrid(np.linspace(0, 1, nv), np.linspace(0, 1, nu), indexing="ij")
        p = np.stack(np.broadcast_arrays(*fn(u, v)), -1).astype(float)
        c = np.ones((nv, nu)) if shade is None else np.broadcast_to(shade(u, v), (nv, nu))
        quad = lambda a: np.concatenate([np.stack([a[:-1, :-1], a[:-1, 1:], a[1:, 1:]], 2), np.stack([a[:-1, :-1], a[1:, 1:], a[1:, :-1]], 2)]).reshape(-1, 3, *a.shape[2:])
        self.add(quad(p), mat, quad(c[..., None] * np.broadcast_to(tint, 3)), closed=False, both=True,
                 uv=quad(np.stack(np.broadcast_arrays(np.linalg.norm(np.diff(p, axis=1), axis=2).sum(1).max() * u, np.linalg.norm(np.diff(p, axis=0), axis=2).sum(0).max() * v), -1)))

    def sheet_from(self, rings, shade, mat, tint=1.0, uv_long=None):
        """Замкнутая труба из частых сечений (K,N,3) с оттенком каждой вершины, лицом наружу."""
        rings = np.concatenate([rings, rings[:, :1]], 1)
        shade = np.concatenate([shade, shade[:, :1]], 1)
        color = shade[..., None] * np.broadcast_to(np.asarray(tint, float), 3)
        quad = lambda a: np.concatenate([np.stack([a[:-1, :-1], a[1:, 1:], a[:-1, 1:]], 2), np.stack([a[:-1, :-1], a[1:, :-1], a[1:, 1:]], 2)]).reshape(-1, 3, 3)
        tris, color = quad(rings), quad(color)
        middle = (rings[:-1].mean(1) + rings[1:].mean(1)) / 2
        axis = np.concatenate([np.repeat(middle, rings.shape[1] - 1, 0)] * 2)
        normal = np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0])
        if np.einsum("ij,ij->i", normal, tris.mean(1) - axis).sum() < 0:
            tris, color = tris[:, ::-1], color[:, ::-1]
        # Развёртка без швов: по окружности и вдоль трубы, в метрах.
        n = rings.shape[1]
        around = np.r_[0, np.cumsum(np.linalg.norm(np.diff(rings, axis=1), axis=2).mean(0))]
        along = np.r_[0, np.cumsum(np.linalg.norm(np.diff(rings, axis=0), axis=2).mean(1))]
        uv = np.stack(np.broadcast_arrays(around[None, :], along[:, None]), -1)
        uv = np.concatenate([np.stack([uv[:-1, :-1], uv[1:, 1:], uv[:-1, 1:]], 2), np.stack([uv[:-1, :-1], uv[1:, :-1], uv[1:, 1:]], 2)]).reshape(-1, 3, 2)
        if np.einsum("ij,ij->i", normal, quad(rings).mean(1) - axis).sum() < 0:
            uv = uv[:, ::-1]
        if uv_long is not None:
            # У дерева волокна идут вдоль детали.
            uv = uv[..., ::-1]
        self.add(tris, mat, color, closed=False, uv=uv + self._uv_rng.uniform(0, 4, 2))

    def cards(self, paths, normals, widths, mat, tints, rng):
        """Пряди: paths (N,K,3), normals (N,K,3), ширина (N,K); узор из одной из четырёх полос текстуры."""
        along = np.gradient(paths, axis=1)
        side = np.cross(along, normals)
        side /= np.maximum(np.linalg.norm(side, axis=2, keepdims=True), 1e-9)
        a, b = paths - side * widths[..., None], paths + side * widths[..., None]
        count, k = paths.shape[:2]
        strip = rng.integers(0, 4, count)[:, None] / 4 + 0.01
        v = np.broadcast_to(np.linspace(0, 1, k), (count, k))
        ua, ub = np.stack([np.broadcast_to(strip, (count, k)), v], 2), np.stack([np.broadcast_to(strip + 0.23, (count, k)), v], 2)
        # Корни темнее концов.
        c = tints[:, None] * (0.7 + 0.4 * v)[..., None]
        def quads(x, y):
            return np.concatenate([np.stack([x[:, :-1], y[:, :-1], y[:, 1:]], 2), np.stack([x[:, :-1], y[:, 1:], x[:, 1:]], 2)], 1).reshape(-1, 3, x.shape[-1])
        # Нормаль наружу: лицевая сторона карточки смотрит от головы.
        tris, color, uv = quads(a, b), quads(c, c), quads(ua, ub)
        out = np.concatenate([np.repeat(normals[:, :-1], 1, 1)] * 2, 1).reshape(-1, 3)
        back = np.einsum("ij,ij->i", np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0]), out) < 0
        for x in (tris, color, uv):
            x[back] = x[back][:, ::-1]
        self.add(tris, mat, color, closed=False, uv=uv * [1, -1])

    def _unwrap(self, tris):
        """Проекция каждой грани на ближайшую плоскость; U — вдоль длинной стороны."""
        if not len(tris):
            return np.zeros((0, 3, 2))
        points = tris.reshape(-1, 3)
        order = np.argsort(-(points.max(0) - points.min(0)), kind="stable")
        rank = np.empty(3, int)
        rank[order] = range(3)
        normal = np.abs(np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0]))
        drop = normal.argmax(1)
        axes = np.array([sorted((a for a in range(3) if a != d), key=lambda a: rank[a]) for d in range(3)])[drop]
        uv = np.take_along_axis(tris, np.repeat(axes[:, None, :], 3, 1), 2)
        return uv + self._uv_rng.uniform(0, 4, 2)

    def _cast(self, size, pos, rot):
        """Грубая копия крупной детали в силуэт для теней."""
        if not self.auto_shadow or sorted(size)[1] < 0.05:
            return
        faces, self._faces = self._faces, self.parts.setdefault("Shadow", {})
        saved, self.auto_shadow = self.rng, False
        self.rng = self._uv_rng
        self.box(np.array(size, float) * 0.96, pos, "ash", rot, bevel=0)
        self.rng, self.auto_shadow, self._faces = saved, True, faces

    def box(self, size, pos=(0, 0, 0), mat="wood", rot=(0, 0, 0), bevel=0.008, tint=1.0, vary=0.07,
            jitter=0.0, taper=(1.0, 1.0), wear=WEAR):
        """Брусок с фасками: ловят свет и показывают потёртые края."""
        self._cast(size, pos, rot)
        half = np.array(size, float) / 2
        b = min(bevel, half.min() * 0.45)
        signs = np.array([[x, y, z] for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)], float)
        corners = np.repeat((signs * half)[:, None], 3, 1)
        for axis in range(3):
            for other in range(3):
                if other != axis:
                    corners[:, axis, other] -= signs[:, other] * b
        if jitter:
            corners += self.rng.uniform(-jitter, jitter, (8, 1, 3))
        top = corners[..., 1] > 0
        corners[..., 0] = np.where(top, corners[..., 0] * taper[0], corners[..., 0])
        corners[..., 2] = np.where(top, corners[..., 2] * taper[1], corners[..., 2])
        tris, shade = [], []

        def quad(a, b_, c, d, s):
            tris.extend([[a, b_, c], [a, c, d]])
            shade.extend([s, s])

        def index(s):
            return int((s[0] > 0) * 4 + (s[1] > 0) * 2 + (s[2] > 0))

        for axis in range(3):
            u, w = [i for i in range(3) if i != axis]
            for side in (-1, 1):
                loop = []
                for su, sw in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    s = [0, 0, 0]
                    s[axis], s[u], s[w] = side, su, sw
                    loop.append(corners[index(s), axis])
                quad(*loop, 1.0 if side > 0 or axis != 1 else 0.85)
        if b > 0:
            for axis in range(3):
                u, w = [i for i in range(3) if i != axis]
                for su in (-1, 1):
                    for sw in (-1, 1):
                        lo, hi = [0, 0, 0], [0, 0, 0]
                        lo[axis], hi[axis] = -1, 1
                        lo[u] = hi[u] = su
                        lo[w] = hi[w] = sw
                        i, j = index(lo), index(hi)
                        quad(corners[i, u], corners[j, u], corners[j, w], corners[i, w], wear)
            for i in range(8):
                tris.append(list(corners[i]))
                shade.append(wear)
        tris = np.array(tris)
        # Брусок выпуклый: наружу смотрит всё, что смотрит от середины.
        normal = np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0])
        inward = np.einsum("ij,ij->i", normal, tris.mean(1) - tris.reshape(-1, 3).mean(0)) < 0
        tris[inward] = tris[inward][:, ::-1]
        tint = np.asarray(tint, float) * (1 + self.rand(vary))
        shade = np.array(shade)[:, None, None] * (tint if tint.ndim else tint.reshape(1))
        with self.at(pos, rot):
            self.add(tris, mat, np.broadcast_to(shade, (len(tris), 3, 3)), closed=False)

    def loft(self, rings, mat, tint=1.0, caps=True, vary=0.03, both=False, ring_tints=None, wrap=True):
        """Обтягивает сечения: rings — (K,N,3), снизу вверх."""
        rings = np.asarray(rings, float)
        count, n = rings.shape[:2]
        tris, shade = [], []
        for k in range(count - 1):
            tone = 1.0 if ring_tints is None else (ring_tints[k] + ring_tints[k + 1]) / 2
            for i in range(n if wrap else n - 1):
                j = (i + 1) % n
                a, b, c, d = rings[k, i], rings[k, j], rings[k + 1, j], rings[k + 1, i]
                tris += [[a, d, c], [a, c, b]]
                shade += [tone * (1 + self.rand(vary))] * 2
        if caps and wrap:
            for k, order in ((0, 1), (count - 1, -1)):
                middle = rings[k].mean(0)
                tone = 1.0 if ring_tints is None else ring_tints[k]
                for i in range(n):
                    tris.append([middle, rings[k, i], rings[k, (i + 1) % n]][::order])
                    shade.append(tone)
        tris = np.array(tris)
        if wrap and not caps:
            # Открытую трубу разворачиваем наружу относительно её оси.
            normal = np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0])
            axis = np.repeat((rings[:-1].mean(1) + rings[1:].mean(1)) / 2, n * 2, 0)
            if np.einsum("ij,ij->i", normal, tris.mean(1) - axis).sum() < -1e-9:
                tris = tris[:, ::-1]
        shade = np.array(shade)[:, None, None] * np.atleast_1d(np.asarray(tint, float))
        self.add(tris, mat, np.broadcast_to(shade, (len(tris), 3, 3)), closed=caps and wrap, both=both)

    def lathe(self, profile, n=12, pos=(0, 0, 0), rot=(0, 0, 0), mat="iron", wobble=0.0, phase=0.0, **options):
        """Точёная деталь: profile — пары (радиус, высота)."""
        widest = max(r for r, _ in profile)
        low, high = min(y for _, y in profile), max(y for _, y in profile)
        if self.auto_shadow and widest > 0.04 and high - low > 0.04:
            with self.at(pos, rot):
                self._cast((widest * 1.75, high - low, widest * 1.75), (0, (low + high) / 2, 0), (0, 22, 0))
        n = rounder(n)
        factor = 1 + self.rng.uniform(-wobble, wobble, n) if wobble else np.ones(n)
        rings = [ellipse(1, 1, y, n, phase=phase) * np.stack([factor * r, np.ones(n), factor * r], 1) for r, y in profile]
        with self.at(pos, rot):
            self.loft(rings, mat, **options)

    def cylinder(self, r, h, pos=(0, 0, 0), rot=(0, 0, 0), mat="iron", n=10, top=None, bevel=0.004, **options):
        r2 = r if top is None else top
        b = min(bevel, h * 0.4, r * 0.4)
        self.lathe(
            [(r - b, -h / 2), (r, -h / 2 + b), (r2, h / 2 - b), (max(r2 - b, 0), h / 2)],
            n, pos, rot, mat, **options
        )

    def ball(self, r, pos=(0, 0, 0), mat="iron", n=8, rings=5, squash=(1, 1, 1), rot=(0, 0, 0), **options):
        n, rings = rounder(n), max(rings, round(rings * 1.8))
        a = np.linspace(-math.pi / 2, math.pi / 2, rings + 1)
        shape = [ellipse(math.cos(t) * r * squash[0], math.cos(t) * r * squash[2], math.sin(t) * r * squash[1], n) for t in a]
        with self.at(pos, rot):
            self.loft(shape, mat, **options)

    def tube(self, path, radius, mat="iron", n=6, flat=1.0, **options):
        """Прут вдоль ломаной; radius — число или список, flat сплющивает сечение."""
        path = np.asarray(path, float)
        radii = np.broadcast_to(radius, len(path))
        n = rounder(n)
        if len(path) > 2:
            path, radii, tints = soften(path, radii, options.get("ring_tints"))
            if tints is not None:
                options["ring_tints"] = tints
        rings, side = [], None
        for i, p in enumerate(path):
            along = path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]
            if not along.any():  # ломаная повернула назад
                along = p - path[i - 1]
            along = along / np.linalg.norm(along)
            if side is None:
                up = vec(0, 1, 0) if abs(along[1]) < 0.9 else vec(1, 0, 0)
                side = np.cross(up, along)
            side = side - along * side.dot(along)
            side /= np.linalg.norm(side)
            other = np.cross(along, side)
            a = np.arange(n) / n * TAU + math.pi / n
            rings.append(p + radii[i] * (np.cos(a)[:, None] * side + np.sin(a)[:, None] * other * flat))
        self.loft(rings, mat, **options)

    def extrude(self, outline, depth, mat, bevel=0.004, pos=(0, 0, 0), rot=(0, 0, 0), **options):
        """Плоский контур XY с толщиной по Z и фаской по краю."""
        outline = np.asarray(outline, float)
        middle = outline.mean(0)
        reach = np.linalg.norm(outline - middle, axis=1, keepdims=True)
        inner = middle + (outline - middle) * (1 - np.minimum(bevel / np.maximum(reach, 1e-6), 0.45))
        b = min(bevel, depth * 0.4)
        rings = [
            np.column_stack([o, np.full(len(o), z)])
            for o, z in ((inner, -depth / 2), (outline, -depth / 2 + b), (outline, depth / 2 - b), (inner, depth / 2))
        ]
        with self.at(pos, rot):
            self.loft(rings, mat, **options)

    def rivets(self, points, r=0.008, mat="iron", axis="z", tint=1.35):
        rot = {"x": (0, 0, -90), "-x": (0, 0, 90), "y": (0, 0, 0), "-y": (180, 0, 0), "z": (90, 0, 0), "-z": (-90, 0, 0)}[axis]
        for p in points:
            self.lathe([(r, 0), (r * 0.8, r * 0.5), (r * 0.3, r * 0.75)], 6, p, rot, mat, tint=tint)

    def relief(self, u_size, v_size, course, length, mats, depth=0.02, gap=0.012, skip=None, tint=1.0, bevel=0.012):
        """Кладка на плоскости XY (центр в начале координат), лицом к +Z.

        Рисуется только видимая сторона камней. skip(u, v) пропускает камень.
        """
        rows = max(1, round(v_size / course))
        height = v_size / rows
        for row in range(rows):
            v = -v_size / 2 + (row + 0.5) * height
            u = -u_size / 2
            step = length * (0.5 if row % 2 else self.rng.uniform(0.8, 1.2))
            while u < u_size / 2 - 0.01:
                width = min(step, u_size / 2 - u)
                if u_size / 2 - u - width < length * 0.35:
                    width = u_size / 2 - u
                center = u + width / 2
                if skip is None or not skip(center, v):
                    self._stone(center, v, width - gap, height - gap, depth * self.rng.uniform(0.75, 1.2), bevel,
                                mats[self.rng.integers(len(mats))], tint)
                u += width
                step = length * self.rng.uniform(0.8, 1.2)

    def _stone(self, u, v, w, h, depth, bevel, mat, tint):
        """Камень кладки: выпуклая подушка со скруглёнными углами и сколами."""
        small = max(w, h) < 0.19
        a = np.array([-1, -0.86, 0, 0.86, 1]) if small else np.array([-1, -0.93, -0.7, -0.2, 0.3, 0.74, 0.94, 1])
        b = np.array([-1, -0.8, 0.8, 1]) if small else np.array([-1, -0.9, -0.6, 0.1, 0.65, 0.92, 1])
        x, y = np.meshgrid(a, b)
        rim = np.maximum(np.abs(x), np.abs(y))
        dome = np.sqrt(np.clip(1 - rim ** 7, 0, 1)) * (0.86 + 0.14 * (1 - rim ** 2))
        rough = self.rng.normal(0, 0.05 if small else 0.085, x.shape) * (rim < 0.99)
        # Углы стёсаны, каждый по-своему.
        corner = self.rng.uniform(0.02, 0.16, (2, 2))
        cut = 1 - (np.abs(x) * np.abs(y)) ** 5 * corner[(y > 0).astype(int), (x > 0).astype(int)]
        skew = self.rng.uniform(-0.05, 0.05, 2)
        px = u + (x + skew[0] * y * (np.abs(x) < 0.99)) * cut * w / 2
        py = v + (y + skew[1] * x * (np.abs(y) < 0.99)) * cut * h / 2
        p = np.stack([px, py, depth * np.clip(dome + rough, 0, 1.3)], -1)
        shade = (0.62 + 0.42 * dome + rough * 1.2 + 0.05 * y) * tint * (1 + self.rand(0.14))
        quad = lambda q: np.concatenate([np.stack([q[:-1, :-1], q[:-1, 1:], q[1:, 1:]], 2), np.stack([q[:-1, :-1], q[1:, 1:], q[1:, :-1]], 2)]).reshape(-1, 3, *q.shape[2:])
        with self.soft(50):
            self.add(quad(p), mat, np.broadcast_to(quad(shade)[..., None], (len(quad(shade)), 3, 3)), closed=False)

    def shade(self, fn):
        """Домножает оттенок по положению вершин: fn((...,3)) -> (...)."""
        for faces in self.parts.values():
            for mat, chunks in faces.items():
                faces[mat] = [(t, c * np.asarray(fn(t))[..., None], uv) for t, c, uv in chunks]

    def tessellate(self, longest, mats=None):
        """Делит крупные грани, чтобы тени в углах не растягивались на всю стену."""
        for name, faces in self.parts.items():
            if name == "Shadow":
                continue
            for mat in faces:
                if mats and mat not in mats:
                    continue
                t, c, uv = (np.concatenate([chunk[i] for chunk in faces[mat]]) for i in range(3))
                while True:
                    edge = np.linalg.norm(t - np.roll(t, -1, 1), axis=2)
                    long = edge.max(1) > longest
                    if not long.any():
                        break
                    turn = (edge[long].argmax(1)[:, None] + np.arange(3)) % 3
                    parts = []
                    for a in (t, c, uv):
                        q = np.take_along_axis(a[long], turn[..., None], 1)
                        mid = (q[:, :1] + q[:, 1:2]) / 2
                        parts.append(np.concatenate([a[~long], np.concatenate([q[:, :1], mid, q[:, 2:]], 1), np.concatenate([mid, q[:, 1:]], 1)]))
                    t, c, uv = parts
                faces[mat] = [(t, c, uv)]

    def occlude(self, cell=0.03, radius=0.45, strength=0.75, floor=0.42, bounds=None):
        """Запекает мягкие тени в щелях и под навесами в цвет вершин."""
        chunks = [chunk for name, f in self.parts.items() if name != "Shadow" for mat, group in f.items() for chunk in group]
        if not chunks:
            return
        tris = np.concatenate([c[0] for c in chunks])
        low, high = bounds or (tris.reshape(-1, 3).min(0), tris.reshape(-1, 3).max(0))
        low, high = np.array(low, float) - 3 * cell, np.array(high, float) + 3 * cell
        shape = np.ceil((high - low) / cell).astype(int) + 1
        grid = np.zeros(shape, bool)
        near = ((tris.max(1) > low) & (tris.min(1) < high)).all(1)

        def fill(points):
            i = ((points - low) / cell).astype(int)
            i = i[((points >= low) & (i < shape)).all(1)]
            grid[i[:, 0], i[:, 1], i[:, 2]] = True

        steps = np.ceil(np.linalg.norm(tris - np.roll(tris, -1, 1), axis=2).max(1) / (cell * 0.75)).astype(int)
        for count in np.unique(np.ceil(1.35 ** np.ceil(np.log(np.maximum(steps[near], 1)) / math.log(1.35))).astype(int)):
            pick = near & (np.ceil(1.35 ** np.ceil(np.log(np.maximum(steps, 1)) / math.log(1.35))).astype(int) == count)
            u, v = np.meshgrid(np.arange(count + 1) / count, np.arange(count + 1) / count)
            inside = u + v <= 1 + 1e-9
            w = np.stack([1 - u - v, u, v], -1)[inside]
            group = tris[pick]
            size = max(1, 2_000_000 // len(w))
            for k in range(0, len(group), size):
                fill(np.einsum("sk,tkc->tsc", w, group[k:k + size]).reshape(-1, 3))
        k = np.arange(26) + 0.5
        polar, turn = np.arccos(1 - 2 * k / 26), math.pi * (1 + 5 ** 0.5) * k
        rays = np.stack([np.sin(polar) * np.cos(turn), np.cos(polar), np.sin(polar) * np.sin(turn)], 1)
        reach = np.geomspace(cell * 1.6, radius, 6)
        normal = np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0])
        normal /= np.linalg.norm(normal, axis=1, keepdims=True)
        # Точка чуть внутри грани и над ней: соседние детали не перекрывают её целиком.
        size = np.linalg.norm(tris - tris.mean(1, keepdims=True), axis=2, keepdims=True)
        pull = np.minimum(cell / np.maximum(size, 1e-6), 0.5)
        points = tris + (tris.mean(1, keepdims=True) - tris) * pull + normal[:, None] * cell * 1.25
        points, facing = points.reshape(-1, 3), np.repeat(normal, 3, 0)
        dark, weight = np.zeros(len(points)), np.zeros(len(points))
        for ray in rays:
            along = np.clip(facing @ ray, 0, None)
            todo = np.flatnonzero(along > 0.05)
            weight[todo] += along[todo]
            for distance in reach:
                p = points[todo] + ray * distance
                i = ((p - low) / cell).astype(int)
                ok = ((p >= low) & (i < shape)).all(1)
                hit = np.zeros(len(todo), bool)
                hit[ok] = grid[i[ok, 0], i[ok, 1], i[ok, 2]]
                dark[todo[hit]] += along[todo[hit]] * (1 - 0.75 * distance / radius)
                todo = todo[~hit]
        light = np.clip(1 - strength * dark / np.maximum(weight, 1e-6), floor, 1).reshape(-1, 3)
        start = 0
        for name, faces in self.parts.items():
            if name == "Shadow":
                continue
            for mat, group in faces.items():
                done = []
                for t, c, uv in group:
                    piece = light[start:start + len(t)]
                    start += len(t)
                    glowing = mat in ("lamp_glow", "star_glow")
                    done.append((t, c if glowing else c * piece[..., None], uv))
                faces[mat] = done

    def triangles(self):
        return sum(len(t) for f in self.parts.values() for c in f.values() for t, _, _ in c)

    def save(self):
        MODELS.mkdir(parents=True, exist_ok=True)
        write_glb(self, MODELS / f"{self.name}.glb")
        return self.triangles()


def _linear(c):
    return [((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c]


def write_material(name):
    """Материал моделей: цвет из assets/materials, рельеф из assets/textures."""
    text = (MATERIALS / f"{name}.tres").read_text()
    lines = [line for line in text.split("[resource]", 1)[1].strip().splitlines() if line]
    texture = SURFACES.get(name)
    gain = HEADROOM / (TEXTURE_MEAN if texture else 1.0)
    head, body = [], []
    for line in lines:
        if line.startswith("albedo_color"):
            color = [float(x) for x in re.findall(r"\d+\.?\d*", line)][:3]
            bright = [c * gain for c in _linear(color)]
            encoded = [1.055 * c ** (1 / 2.4) - 0.055 if c > 0.0031308 else c * 12.92 for c in bright]
            line = "albedo_color = Color(%s, 1)" % ", ".join(f"{c:.4f}" for c in encoded)
        body.append(line)
    body.append("vertex_color_use_as_albedo = true")
    if texture:
        image, scale, bump = texture
        head = [f'[ext_resource type="Texture2D" path="res://assets/textures/{image}.png" id="tone"]',
                f'[ext_resource type="Texture2D" path="res://assets/textures/{image}_n.png" id="bump"]',
                f'[ext_resource type="Texture2D" path="res://assets/textures/{image}_orm.png" id="orm"]', ""]
        body += ['albedo_texture = ExtResource("tone")', "normal_enabled = true", f"normal_scale = {bump}", 'normal_texture = ExtResource("bump")',
                 f"uv1_scale = Vector3({scale}, {scale}, 1)", "texture_filter = 5",
                 "ao_enabled = true", 'ao_texture = ExtResource("orm")', "ao_texture_channel = 0"]
    if name in SHADERS:
        write_shader_material(name, dict(line.split(" = ", 1) for line in body if " = " in line), texture)
        return
    folder = MATERIALS / "models"
    folder.mkdir(exist_ok=True)
    (folder / f"{name}.tres").write_text("\n".join(['[gd_resource type="StandardMaterial3D" format=3]', "", *head, "[resource]", *body, ""]))


def write_shader_material(name, props, texture):
    """То же самое, но поверх одного из assets/shaders."""
    shader, params = SHADERS[name]
    head = [f'[ext_resource type="Shader" path="res://assets/shaders/{shader}.gdshader" id="shader"]']
    values = {"tint" if shader == "water" else "albedo": props["albedo_color"]}
    if texture:
        image, scale, bump = texture
        head += [f'[ext_resource type="Texture2D" path="res://assets/textures/{image}.png" id="tone"]']
        values.update(tone='ExtResource("tone")', tiles=float(scale))
        if shader in ("surface", "cloth", "skin", "metal"):
            head += [f'[ext_resource type="Texture2D" path="res://assets/textures/{image}_n.png" id="bump"]']
            values.update(bump='ExtResource("bump")', bump_scale=float(bump), roughness=float(props["roughness"]))
        if shader in ("surface", "metal"):
            head += [f'[ext_resource type="Texture2D" path="res://assets/textures/{image}_orm.png" id="orm"]']
            values["orm"] = 'ExtResource("orm")'
        if name in RELIEF:
            values["relief_depth"] = RELIEF[name]
    if shader in ("hair", "branch"):
        image = {"hair": "hair", "thatch": "hair", "spruce": "spruce"}.get(name, "twig")
        head += [f'[ext_resource type="Texture2D" path="res://assets/textures/{image}.png" id="strands"]']
        values["strands"] = 'ExtResource("strands")'
    if shader == "lamp":
        values.update(emission=props["emission"], energy=float(props["emission_energy_multiplier"]))
    values.update(params)
    body = ['shader = ExtResource("shader")', *(f"shader_parameter/{key} = {value}" for key, value in values.items())]
    (MATERIALS / "models" / f"{name}.tres").write_text("\n".join(['[gd_resource type="ShaderMaterial" format=3]', "", *head, "", "[resource]", *body, ""]))


def weld(attributes):
    """Склеивает одинаковые вершины: с индексами Godot сам строит упрощённые копии для дальних планов."""
    raw = np.concatenate([np.ascontiguousarray(a).view(np.uint8).reshape(len(a), -1) for a in attributes], 1)
    keys = raw.view(np.dtype((np.void, raw.shape[1]))).ravel()
    _, first, index = np.unique(keys, return_index=True, return_inverse=True)
    return [a[first] for a in attributes], index.astype(np.uint32).ravel()


def skin_weights(weighers, chunks):
    """Четыре самые сильные кости каждой вершины."""
    full = np.concatenate([weigh(chunk[0].reshape(-1, 3)) for weigh, chunk in zip(weighers, chunks)])
    joints = np.argsort(-full, axis=1, kind="stable")[:, :4]
    weights = np.take_along_axis(full, joints, 1)
    joints = np.where(weights > 0, joints, 0)
    return joints.astype(np.uint8), (weights / weights.sum(1, keepdims=True) * 65535).round().astype(np.uint16)


def write_glb(model, path):
    blob = bytearray()
    views, accessors, materials, meshes, nodes = [], [], [], [], []
    known = {}
    skinned = any(w for group in model.weighers.values() for w in group)

    def accessor(data, kind, component, target=34962, normalized=False):
        while len(blob) % 4:
            blob.append(0)
        raw = data.tobytes()
        view = {"buffer": 0, "byteOffset": len(blob), "byteLength": len(raw)}
        views.append({**view, "target": target} if target else view)
        blob.extend(raw)
        entry = {"bufferView": len(views) - 1, "componentType": component, "count": len(data), "type": kind}
        if kind == "VEC3":
            entry["min"], entry["max"] = data.min(0).tolist(), data.max(0).tolist()
        if normalized:
            entry["normalized"] = True
        accessors.append(entry)
        return len(accessors) - 1

    for name, faces in model.parts.items():
        if not faces:
            continue
        primitives = []
        for mat, chunks in faces.items():
            if mat not in known:
                write_material(mat)
                known[mat] = len(materials)
                # Настоящий материал подставит import_model.gd по имени.
                materials.append({"name": mat})
            tris, color, uv = (np.concatenate([chunk[i] for chunk in chunks]) for i in range(3))
            group = np.repeat(np.arange(len(chunks)), [len(chunk[0]) for chunk in chunks])
            usual = 1.0 if mat in FACETED else SMOOTH_ANGLE
            softs = model.softs.get((id(faces), mat), [])
            angles = [usual if a is None else a for a in softs] if len(softs) == len(chunks) else [usual] * len(chunks)
            normal = smooth_normals(tris, group, np.repeat(np.array(angles, float), [len(chunk[0]) for chunk in chunks]))
            begin = 0
            for fn, chunk in zip(model.bends.get((id(faces), mat), []), chunks):
                if fn is not None:
                    normal[begin:begin + len(chunk[0]) * 3] = fn(chunk[0].reshape(-1, 3))
                begin += len(chunk[0]) * 3
            rgba = np.full((len(tris) * 3, 4), 255, np.uint8)
            rgba[:, :3] = np.clip(color.reshape(-1, 3) / HEADROOM * 255, 0, 255).round()
            sway = model.flutters.get((id(faces), mat), [])
            if len(sway) == len(chunks) and any(sway):
                # Прозрачность вершины — сколько ткани держит крепление.
                loose = np.concatenate([np.zeros(len(chunk[0]) * 3) if fn is None else np.clip(fn(chunk[0].reshape(-1, 3)), 0, 1) for fn, chunk in zip(sway, chunks)])
                rgba[:, 3] = 255 - (loose * 255).round()
            arrays = [tris.reshape(-1, 3).astype(np.float32), np.round(normal, 3).astype(np.float32) + 0.0, rgba, (uv.reshape(-1, 2) * [1, -1]).astype(np.float32)]
            if skinned:
                arrays += skin_weights(model.weighers[id(faces), mat], chunks)
            # Тень в щелях посчитана для каждой грани отдельно; у общей вершины она должна быть одна.
            (_, *_), same = weld([a for i, a in enumerate(arrays) if i != 2])
            count = np.bincount(same)
            arrays[2] = np.stack([np.bincount(same, rgba[:, i]) / count for i in range(4)], 1).round().astype(np.uint8)[same]
            arrays, index = weld(arrays)
            primitives.append({
                "attributes": {
                    "POSITION": accessor(arrays[0], "VEC3", 5126),
                    "NORMAL": accessor(arrays[1], "VEC3", 5126),
                    "COLOR_0": accessor(arrays[2], "VEC4", 5121, normalized=True),
                    "TEXCOORD_0": accessor(arrays[3], "VEC2", 5126),
                },
                "indices": accessor(index, "SCALAR", 5125, 34963),
                "material": known[mat],
            })
            if skinned:
                primitives[-1]["attributes"].update({"JOINTS_0": accessor(arrays[4], "VEC4", 5121), "WEIGHTS_0": accessor(arrays[5], "VEC4", 5123, normalized=True)})
        meshes.append({"name": name, "primitives": primitives})
        nodes.append({"name": name, "mesh": len(meshes) - 1, **({"skin": 0} if skinned else {})})
    roots, skins = list(range(len(nodes))), []
    if skinned:
        first = len(nodes)
        at = {name: np.array(pos, float) for name, _, pos in BONES}
        for name, parent, _ in BONES:
            offset = at[name] - (at[parent] if parent else 0)
            children = [first + i for i, bone in enumerate(BONES) if bone[1] == name]
            nodes.append({"name": name, "translation": offset.tolist(), **({"children": children} if children else {})})
        inverse = np.tile(np.eye(4, dtype=np.float32), (len(BONES), 1, 1))
        inverse[:, 3, :3] = [-at[name] for name, _, _ in BONES]  # столбцы подряд, как в glTF
        skins = [{"inverseBindMatrices": accessor(inverse.reshape(-1, 16), "MAT4", 5126, None), "joints": list(range(first, first + len(BONES))), "skeleton": first}]
        roots.append(first)
    document = {
        "asset": {"version": "2.0", "generator": "Anvil & Ash modelkit"},
        "scene": 0, "scenes": [{"name": model.name, "nodes": roots}],
        "nodes": nodes, "meshes": meshes, "materials": materials,
        "accessors": accessors, "bufferViews": views, "buffers": [{"byteLength": len(blob)}],
        **({"skins": skins} if skins else {}),
    }
    text = json.dumps(document, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    blob += b"\0" * (-len(blob) % 4)
    path.write_bytes(
        struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob))
        + struct.pack("<I4s", len(text), b"JSON") + text
        + struct.pack("<I4s", len(blob), b"BIN\0") + blob
    )
