"""Сборка гранёных мешей и запись в GLB. Нужен только numpy.

Цвета берутся из assets/materials/*.tres; оттенок каждой грани лежит в цвете вершин.
"""
import json
import math
import re
import struct
from contextlib import contextmanager
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
MATERIALS = ROOT / "assets/materials"
MODELS = ROOT / "assets/models"
# Godot хранит цвет вершин в 0..1, поэтому запас яркости для бликов лежит в материале.
HEADROOM = 1.5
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


class Model:
    def __init__(self, name, seed=1):
        self.name = name
        self.rng = np.random.default_rng(seed)
        self.parts = {}
        self.part("Mesh")
        self._basis, self._origin = np.eye(3), np.zeros(3)

    def part(self, name):
        """Дальнейшие грани попадут в отдельный узел с этим именем."""
        self._faces = self.parts.setdefault(name, {})

    @contextmanager
    def at(self, pos=(0, 0, 0), rot=(0, 0, 0), scale=1.0):
        saved = self._basis, self._origin
        self._origin = self._origin + self._basis @ np.array(pos, float)
        self._basis = self._basis @ euler(*rot) * scale
        yield self
        self._basis, self._origin = saved

    def rand(self, amount):
        return self.rng.uniform(-amount, amount)

    def add(self, tris, mat, tint=1.0, closed=True, both=False):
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
        tris = tris @ self._basis.T + self._origin
        if np.linalg.det(self._basis) < 0:
            tris, color = tris[:, ::-1], color[:, ::-1]
        if both:
            tris = np.concatenate([tris, tris[:, ::-1]])
            color = np.concatenate([color, color[:, ::-1]])
        self._faces.setdefault(mat, []).append((tris, color))

    def box(self, size, pos=(0, 0, 0), mat="wood", rot=(0, 0, 0), bevel=0.008, tint=1.0, vary=0.07,
            jitter=0.0, taper=(1.0, 1.0), wear=WEAR):
        """Брусок с фасками: ловят свет и показывают потёртые края."""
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
        a = np.linspace(-math.pi / 2, math.pi / 2, rings + 1)
        shape = [ellipse(math.cos(t) * r * squash[0], math.cos(t) * r * squash[2], math.sin(t) * r * squash[1], n) for t in a]
        with self.at(pos, rot):
            self.loft(shape, mat, **options)

    def tube(self, path, radius, mat="iron", n=6, flat=1.0, **options):
        """Прут вдоль ломаной; radius — число или список, flat сплющивает сечение."""
        path = np.asarray(path, float)
        radii = np.broadcast_to(radius, len(path))
        rings, side = [], None
        for i, p in enumerate(path):
            along = path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]
            along /= np.linalg.norm(along)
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
        outer = np.array([[-w, -h], [w, -h], [w, h], [-w, h]]) / 2
        inner = np.sign(outer) * (np.abs(outer) - min(bevel, w * 0.3, h * 0.3))
        back = [vec(u + x, v + y, 0) for x, y in outer]
        edge = [vec(u + x, v + y, depth - min(bevel, depth) * 0.7) for x, y in outer]
        face = [vec(u + x, v + y, depth) for x, y in inner]
        tris, shade = [], []
        for i in range(4):
            j = (i + 1) % 4
            tris += [[back[i], back[j], edge[j]], [back[i], edge[j], edge[i]]]
            tris += [[edge[i], edge[j], face[j]], [edge[i], face[j], face[i]]]
            tone = (0.8, 1.05, 1.18, 1.0)[i]
            shade += [tone * 0.8] * 2 + [tone] * 2
        tris += [[face[0], face[1], face[2]], [face[0], face[2], face[3]]]
        shade += [1.0] * 2
        tone = tint * (1 + self.rand(0.12))
        self.add(np.array(tris), mat, np.array(shade) * tone, closed=False)

    def shade(self, fn):
        """Домножает оттенок по положению вершин: fn((...,3)) -> (...)."""
        for faces in self.parts.values():
            for mat, chunks in faces.items():
                faces[mat] = [(t, c * np.asarray(fn(t))[..., None]) for t, c in chunks]

    def triangles(self):
        return sum(len(t) for f in self.parts.values() for c in f.values() for t, _ in c)

    def save(self):
        MODELS.mkdir(parents=True, exist_ok=True)
        write_glb(self, MODELS / f"{self.name}.glb")
        return self.triangles()


def _linear(c):
    return [((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c]


def read_material(name):
    text = (MATERIALS / f"{name}.tres").read_text()

    def value(key, default):
        found = re.search(rf"^{key} = (.*)$", text, re.M)
        if not found:
            return default
        numbers = [float(x) for x in re.findall(r"-?\d+\.?\d*", found[1])]
        return numbers if "Color" in found[1] else numbers[0]

    color = _linear(value("albedo_color", [1, 1, 1])[:3])
    result = {
        "name": name,
        "pbrMetallicRoughness": {
            "baseColorFactor": [c * HEADROOM for c in color] + [1.0],
            "metallicFactor": value("metallic", 0.0),
            "roughnessFactor": value("roughness", 1.0),
        },
    }
    if "emission" in text:
        energy = value("emission_energy_multiplier", 1.0)
        result["emissiveFactor"] = _linear(value("emission", color + [1])[:3])
        if energy != 1.0:
            result["extensions"] = {"KHR_materials_emissive_strength": {"emissiveStrength": energy}}
    # Яркость выше единицы GLB не допускает: такие цвета остаются без запаса.
    peak = max(result["pbrMetallicRoughness"]["baseColorFactor"][:3])
    scale = min(1.0, 1.0 / peak)
    factor = result["pbrMetallicRoughness"]["baseColorFactor"]
    result["pbrMetallicRoughness"]["baseColorFactor"] = [c * scale for c in factor[:3]] + [1.0]
    return result, HEADROOM * scale


def write_glb(model, path):
    blob = bytearray()
    views, accessors, materials, meshes, nodes = [], [], [], [], []
    known = {}

    def accessor(data, kind, component, target=34962):
        while len(blob) % 4:
            blob.append(0)
        raw = data.tobytes()
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(raw), "target": target})
        blob.extend(raw)
        entry = {"bufferView": len(views) - 1, "componentType": component, "count": len(data), "type": kind}
        if kind == "VEC3":
            entry["min"], entry["max"] = data.min(0).tolist(), data.max(0).tolist()
        if component == 5121:
            entry["normalized"] = True
        accessors.append(entry)
        return len(accessors) - 1

    for name, faces in model.parts.items():
        if not faces:
            continue
        primitives = []
        for mat, chunks in faces.items():
            if mat not in known:
                material, headroom = read_material(mat)
                known[mat] = len(materials), headroom
                materials.append(material)
            index, headroom = known[mat]
            tris = np.concatenate([t for t, _ in chunks])
            color = np.concatenate([c for _, c in chunks])
            normal = np.cross(tris[:, 1] - tris[:, 0], tris[:, 2] - tris[:, 0])
            normal /= np.linalg.norm(normal, axis=1, keepdims=True)
            rgba = np.full((len(tris) * 3, 4), 255, np.uint8)
            rgba[:, :3] = np.clip(color.reshape(-1, 3) / headroom * 255, 0, 255).round()
            primitives.append({
                "attributes": {
                    "POSITION": accessor(tris.reshape(-1, 3).astype(np.float32), "VEC3", 5126),
                    "NORMAL": accessor(np.repeat(normal, 3, 0).astype(np.float32), "VEC3", 5126),
                    "COLOR_0": accessor(rgba, "VEC4", 5121),
                },
                "material": index,
            })
        meshes.append({"name": name, "primitives": primitives})
        nodes.append({"name": name, "mesh": len(meshes) - 1})
    document = {
        "asset": {"version": "2.0", "generator": "Anvil & Ash modelkit"},
        "scene": 0, "scenes": [{"name": model.name, "nodes": list(range(len(nodes)))}],
        "nodes": nodes, "meshes": meshes, "materials": materials,
        "accessors": accessors, "bufferViews": views, "buffers": [{"byteLength": len(blob)}],
    }
    if any("extensions" in m for m in materials):
        document["extensionsUsed"] = ["KHR_materials_emissive_strength"]
    text = json.dumps(document, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    blob += b"\0" * (-len(blob) % 4)
    path.write_bytes(
        struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob))
        + struct.pack("<I4s", len(text), b"JSON") + text
        + struct.pack("<I4s", len(blob), b"BIN\0") + blob
    )
