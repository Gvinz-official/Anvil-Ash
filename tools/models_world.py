"""Здание, двор и поле вылазки.

Расстановка лежит в tools/layouts/*.tscn: простые коробки с именами. Здесь каждая
превращается в подробную модель, поэтому сдвинуть забор или дерево можно в редакторе.
"""
import math
import re
from pathlib import Path

import numpy as np

from modelkit import Model, TAU, ellipse, vec
from models_forge import bucket, crate, hoop, horseshoe, nails, planks, straw_tuft, stump
from models_people import sack

LAYOUTS = Path(__file__).resolve().parent / "layouts"
BUILDERS = {}


def builder(fn):
    BUILDERS[fn.__name__] = fn
    return fn


class Item:
    """Узел расстановки: имя без номера, габариты, материал, место, поворот в градусах."""

    def __init__(self, name, parent, kind, shape, mat, pos, rot):
        self.name, self.parent, self.kind, self.shape, self.mat, self.pos, self.rot = name, parent, kind, shape, mat, pos, rot
        self.size = shape.get("size")


def read_layout(name):
    text = (LAYOUTS / f"{name}.tscn").read_text()
    ext, sub, items, groups = {}, {}, [], {}

    def numbers(value):
        return tuple(float(x) for x in re.findall(r"-?\d+\.?\d*(?:e-?\d+)?", value.replace("Vector3", "")))

    for block in re.split(r"\n(?=\[)", text):
        head, _, body = block.partition("\n")
        attrs = dict(re.findall(r'(\w+)="([^"]*)"', head))
        props = dict(re.findall(r"^(\S+) = (.*)$", body, re.M))
        if head.startswith("[ext_resource"):
            ext[attrs["id"]] = Path(attrs["path"]).stem
        elif head.startswith("[sub_resource"):
            sub[attrs["id"]] = attrs["type"], props
        elif head.startswith("[node"):
            pos = numbers(props.get("position", "0,0,0"))
            rot = tuple(math.degrees(a) for a in numbers(props.get("rotation", "0,0,0")))
            base = re.sub(r"\d+$", "", attrs["name"])
            if "mesh" not in props:
                groups[attrs["name"]] = pos, rot
                continue
            kind, shape = sub[re.search(r'"(.+)"', props["mesh"])[1]]
            mat = ext[re.search(r'"(.+)"', shape["material"])[1]]
            shape = {k: numbers(v) if "Vector" in v else float(v) for k, v in shape.items() if k != "material" and re.match(r"Vector|-?\d", v)}
            items.append(Item(base, attrs.get("parent", "."), kind, shape, mat, pos, rot))
    return items, groups


# --- Дерево и камень ------------------------------------------------------

def timber(m, size, pos, mat="wood_dark", rot=(0, 0, 0), bevel=0.014):
    m.box(size, pos, mat, rot, bevel=bevel, vary=0.12, jitter=min(size) * 0.02)


def stone_wall(m, size, pos, course=0.24, length=0.42, mats=("stone", "stone_light", "stone", "stone_dark"), ends=False):
    """Кладка с двух широких сторон вокруг тёмного ядра."""
    along = 0 if size[0] >= size[2] else 2
    long, thick = size[along], size[2 - along]
    core = list(size)
    core[2 - along] = thick - 0.03
    m.box(core, pos, "stone_dark", bevel=0, tint=0.6, vary=0)
    for side in (-1, 1):
        yaw = (0 if side > 0 else 180) if along == 0 else side * 90
        shift = [0, 0, 0]
        shift[2 - along] = side * (thick / 2 - 0.015)
        with m.at(vec(*pos) + shift, (0, yaw, 0)):
            m.relief(long, size[1], course, length, mats, 0.03)


def shingles(m, width, depth, thick, rows, columns, mat="roof"):
    """Скат в своей системе: X вдоль конька, +Z вниз по скату."""
    step = depth / rows
    w = width / columns
    for row in range(rows):
        z = -depth / 2 + (row + 0.5) * step
        for i in range(columns + (row % 2)):
            x = -width / 2 + (i + 0.5 - 0.5 * (row % 2)) * w
            x0, x1 = max(x - w / 2 + 0.006, -width / 2), min(x + w / 2 - 0.006, width / 2)
            if x1 - x0 < 0.03:
                continue
            drop = m.rand(step * 0.07)
            a, b = z - step * 0.62, z + step * 0.6 + drop
            top, low = thick / 2 + 0.006, thick / 2 + 0.034 + m.rand(0.006)
            c = min(0.03, (x1 - x0) * 0.25)
            tone = 1 + m.rand(0.2)
            upper = [vec(x0, top, a), vec(x1, top, a), vec(x1, low, b - c), vec(x1 - c, low, b), vec(x0 + c, low, b), vec(x0, low, b - c)]
            under = [p - vec(0, 0.028, 0) for p in upper]
            tris = [[upper[0], upper[k + 1], upper[k]] for k in range(1, 5)]
            shade = [1.0] * 4
            for k in range(1, 5):
                j = k + 1
                tris += [[upper[k], upper[j], under[j]], [upper[k], under[j], under[k]]]
                shade += [1.25 if k == 3 else 0.7] * 2
            m.add(np.array(tris), mat, np.array(shade) * tone, closed=False)


def gable(m, pos, rot, size, boards=22):
    """Фронтон из вертикальных досок разной длины."""
    w, h, d = size
    with m.at(pos, rot):
        m.loft([[(-w / 2, -h / 2, z), (w / 2, -h / 2, z), (0, h / 2 + 0.02, z)] for z in (-d * 0.3, d * 0.3)], "wood_dark", tint=0.6)
        for i in range(boards):
            x0, x1 = -w / 2 + i * w / boards + 0.005, -w / 2 + (i + 1) * w / boards - 0.005
            y = lambda x: -h / 2 + h * (1 - abs(x) / (w / 2))
            m.loft([[(x0, -h / 2, z), (x1, -h / 2, z), (x1, y(x1), z), ((x0 + x1) / 2, y((x0 + x1) / 2), z), (x0, y(x0), z)] for z in (-d / 2, d / 2)],
                   ("wood", "wood", "wood_light")[m.rng.integers(3)], tint=1 + m.rand(0.12), vary=0.02)
        m.box((w * 0.52, 0.12, d + 0.06), (0, 0.0, 0), "wood_dark", bevel=0.014)


def chain(m, pos, length):
    count = max(2, round(length / 0.034))
    for i in range(count):
        y = -length / 2 + (i + 0.5) * length / count
        ring = [(math.cos(a) * 0.01, y + math.sin(a) * 0.021, 0) for a in np.linspace(0, TAU, 9)]
        with m.at(pos, (0, 90 * (i % 2), 0)):
            m.tube(ring, 0.0035, "iron", 4, caps=False)


# --- Растения -------------------------------------------------------------

def icosphere(levels):
    g = (1 + 5 ** 0.5) / 2
    points = [vec(*p) for p in ((-1, g, 0), (1, g, 0), (-1, -g, 0), (1, -g, 0), (0, -1, g), (0, 1, g), (0, -1, -g), (0, 1, -g), (g, 0, -1), (g, 0, 1), (-g, 0, -1), (-g, 0, 1))]
    faces = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8),
             (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]
    tris = np.array([[points[i] for i in f] for f in faces])
    for _ in range(levels):
        a, b, c = tris[:, 0], tris[:, 1], tris[:, 2]
        ab, bc, ca = (a + b) / 2, (b + c) / 2, (c + a) / 2
        tris = np.concatenate([np.stack(t, 1) for t in ((a, ab, ca), (ab, b, bc), (ca, bc, c), (ab, bc, ca))])
    return tris / np.linalg.norm(tris, axis=-1, keepdims=True)


SPHERES = [icosphere(i) for i in range(4)]


def blob(m, radii, pos, mat, rough=0.13, levels=2, freq=3.2, light=0.28):
    """Неровный ком: листва, холм, куст. Верх светлее низа."""
    p = SPHERES[levels].copy()
    phase = m.rng.uniform(0, TAU, 6)
    bump = (np.sin(p[..., 0] * freq + phase[0]) * np.sin(p[..., 1] * freq * 1.1 + phase[1]) + np.sin(p[..., 2] * freq * 1.3 + phase[2])
            + 0.6 * np.sin((p[..., 0] - p[..., 2]) * freq * 2.1 + phase[3]) * np.sin(p[..., 1] * freq * 2 + phase[4]))
    p *= (1 + rough * bump / 1.6)[..., None]
    height = p.mean(1)[:, 1]
    tint = (1 + light * height) * (1 + m.rng.uniform(-0.07, 0.07, len(p)))
    m.add(p * np.broadcast_to(np.array(radii, float), 3) + vec(*pos), mat, tint)


def bark(m, r_top, r_bottom, height, pos, branches=0):
    x, y, z = pos
    n = 8
    lean = m.rng.uniform(-0.05, 0.05, 2) * height
    rings = []
    for t, k in ((0, 1.75), (0.06, 1.25), (0.2, 1.0), (0.55, 0.92), (1, 1)):
        r = (r_bottom + (r_top - r_bottom) * t) * k
        wave = 1 + (0.28 if t == 0 else 0.08) * np.cos(np.arange(n) / n * TAU * 4 + z)
        rings.append(ellipse(r, r, y - height / 2 + height * t, n) * np.stack([wave, np.ones(n), wave], 1) + vec(x + lean[0] * t, 0, z + lean[1] * t))
    m.loft(rings, "wood_dark", vary=0.2, ring_tints=[0.8, 1, 1.1, 1.05, 0.9])
    for i in range(branches):
        a = m.rng.uniform(0, TAU)
        base = vec(x + lean[0] * 0.8, y + height * 0.28, z + lean[1] * 0.8)
        tip = base + vec(math.cos(a) * height * 0.38, height * 0.5, math.sin(a) * height * 0.38)
        m.tube([base, (base + tip) / 2 + vec(0, -0.04, 0), tip], [r_top * 0.55, r_top * 0.42, r_top * 0.25], "wood_dark", 5, vary=0.15)


def leaves(m, radii, pos, mat, count, size):
    """Листья поверх кома: крона получает рваный край и глубину."""
    d = m.rng.normal(size=(count, 3))
    d /= np.linalg.norm(d, axis=1, keepdims=True)
    d[:, 1] = np.where(d[:, 1] < -0.92, -d[:, 1], d[:, 1])
    base = d * np.broadcast_to(np.array(radii, float), 3) * m.rng.uniform(0.92, 1.12, (count, 1)) + vec(*pos)
    out = d + m.rng.normal(scale=0.45, size=(count, 3))
    side = np.cross(out, m.rng.normal(size=(count, 3)))
    side /= np.linalg.norm(side, axis=1, keepdims=True)
    along = np.cross(side, d) + d * 0.35
    along /= np.linalg.norm(along, axis=1, keepdims=True)
    s = size * m.rng.uniform(0.7, 1.35, (count, 1))
    left, right, tip = base + along * s * 0.45 + side * s * 0.32, base + along * s * 0.45 - side * s * 0.32, base + along * s + d * s * 0.12
    tris = np.concatenate([np.stack([base, left, right], 1), np.stack([right, left, tip], 1)])
    tone = (1.0 + 0.3 * d[:, 1]) * m.rng.uniform(0.78, 1.28, count)
    m.add(tris, mat, np.concatenate([tone, tone * 1.12]), closed=False, both=True)


def needles(m, r, height, pos, mat, count):
    """Лапы по краю яруса ели."""
    x, y, z = pos
    a, t = m.rng.uniform(0, TAU, count), m.rng.uniform(0, 1, count) ** 1.6
    out = np.stack([np.cos(a), np.zeros(count), np.sin(a)], 1)
    side = np.stack([-np.sin(a), np.zeros(count), np.cos(a)], 1)
    reach = r * (0.92 - 0.75 * t)
    base = vec(x, y - height * 0.46, z) + out * reach[:, None] + np.stack([np.zeros(count), t * height * 0.72, np.zeros(count)], 1)
    s = r * m.rng.uniform(0.16, 0.3, (count, 1))
    tip = base + out * s + vec(0, -0.55, 0) * s + side * s * m.rng.uniform(-0.3, 0.3, (count, 1))
    tris = np.stack([base + side * s * 0.3 + vec(0, 0.05, 0) * s, base - side * s * 0.3 + vec(0, 0.05, 0) * s, tip], 1)
    m.add(tris, mat, m.rng.uniform(0.8, 1.35, count), closed=False, both=True)


def conifer(m, r, height, pos, mat, yaw=0.0):
    """Ярус ели с зубчатым краем."""
    n = 18
    a = np.arange(n) / n * TAU + math.radians(yaw)
    jag = np.where(np.arange(n) % 2, 1.0, 0.74) * m.rng.uniform(0.9, 1.08, n)
    x, y, z = pos
    low = np.stack([x + np.cos(a) * r * jag, np.where(np.arange(n) % 2, -0.09, 0.05) * r + y - height / 2, z + np.sin(a) * r * jag], 1)
    mid = np.stack([x + np.cos(a) * r * 0.5, np.full(n, y - height * 0.1), z + np.sin(a) * r * 0.5], 1)
    top = np.tile(vec(x, y + height / 2, z), (n, 1)) + np.stack([np.cos(a) * 0.02, np.zeros(n), np.sin(a) * 0.02], 1)
    m.loft([low, mid, top], mat, caps=False, vary=0.12, ring_tints=[1.28, 0.95, 1.1])
    core = np.tile(vec(x, y - height * 0.3, z), (n, 1)) + np.stack([np.cos(a) * 0.1, np.zeros(n), np.sin(a) * 0.1], 1)
    tris = []
    for i in range(n):
        j = (i + 1) % n
        tris += [[low[i], low[j], core[j]], [low[i], core[j], core[i]]]
    m.add(np.array(tris), mat, 0.5, closed=False, both=True)


def grass_tuft(m, x, z, size, mat, blades=6):
    tris = []
    for _ in range(blades):
        a, lean = m.rng.uniform(0, TAU), m.rng.uniform(0.2, 0.7)
        h = size * m.rng.uniform(0.6, 1.2)
        side = vec(math.cos(a), 0, math.sin(a)) * size * 0.09
        out = vec(-math.sin(a), 0, math.cos(a)) * h * lean
        base = vec(x + m.rand(size * 0.25), 0, z + m.rand(size * 0.25))
        tris.append([base - side, base + side, base + out + vec(0, h, 0)])
    tone = np.array([[[0.75] * 3, [0.75] * 3, [1.4] * 3]] * blades) * (1 + m.rand(0.12))
    m.add(np.array(tris), mat, tone, closed=False, both=True)


def flower(m, x, z, mat):
    h = m.rng.uniform(0.12, 0.22)
    m.tube([(x, 0, z), (x + m.rand(0.02), h, z + m.rand(0.02))], 0.004, "leaf_light", 3)
    for i in range(5):
        a = i / 5 * TAU
        m.box((0.026, 0.006, 0.02), (x + math.cos(a) * 0.02, h, z + math.sin(a) * 0.02), mat, (0, -math.degrees(a), 12), bevel=0)
    m.box((0.016, 0.012, 0.016), (x, h + 0.003, z), "gold", bevel=0.003)


def ground(m, half, cell, y, mat, center=(0, 0), noise=0.16, step=0.22):
    """Земля пятнами: у каждой вершины свой оттенок, переходы плавные."""
    count = int(2 * half / cell)
    xs = np.linspace(-half, half, count + 1)
    gx, gz = np.meshgrid(xs + center[0], xs + center[1], indexing="ij")
    phase = m.rng.uniform(0, TAU, 4)
    tone = 1 + noise * (np.sin(gx * step + phase[0]) * np.sin(gz * step * 0.8 + phase[1]) + 0.6 * np.sin((gx + gz) * step * 2.3 + phase[2])) + m.rng.uniform(-0.06, 0.06, gx.shape)
    p = np.stack([gx, np.full_like(gx, y), gz], -1)
    a, b, c, d = p[:-1, :-1], p[1:, :-1], p[1:, 1:], p[:-1, 1:]
    ta, tb, tc, td = tone[:-1, :-1], tone[1:, :-1], tone[1:, 1:], tone[:-1, 1:]
    tris = np.concatenate([np.stack([a, c, b], -2).reshape(-1, 3, 3), np.stack([a, d, c], -2).reshape(-1, 3, 3)])
    tint = np.concatenate([np.stack([ta, tc, tb], -1).reshape(-1, 3), np.stack([ta, td, tc], -1).reshape(-1, 3)])
    m.add(tris, mat, np.repeat(tint[..., None], 3, -1), closed=False)


def patch(m, r, pos, mat, height=0.02, n=18, wobble=0.12, tint=1.0):
    """Плоское пятно с неровным краем: утоптанная земля, плита дорожки."""
    x, y, z = pos
    k = m.rng.uniform(1 - wobble, 1 + wobble, n)
    ring = lambda q, h: ellipse(1, 1, y + h, n) * np.stack([k * r * q, np.ones(n), k * r * q], 1) + vec(x, 0, z)
    m.loft([ring(1, -0.02), ring(1, height * 0.6), ring(0.94, height), ring(0.5, height)], mat, vary=0.05, ring_tints=[0.8, 1.1, 1.08, 0.95], tint=tint)


# --- Здание ---------------------------------------------------------------

def _building_part(item):
    x, _, z = item.pos
    if item.name in ("Slab", "Underlay"):
        return "Floor"
    if item.name in ("Roof", "Ridge"):
        return "Roof"
    if item.name in ("Tie", "King", "Gable", "Chain"):
        return "Trusses"
    if abs(x) > 4.6 and abs(z) < 3.9:
        return "Left" if x < 0 else "Right"
    return "Back" if z < -3.8 else "Front" if z > 3.8 else "Props"


@builder
def building(name):
    m = Model(name, 211)
    items, _ = read_layout("Building")
    for item in items:
        m.part(_building_part(item))
        size, pos, rot = item.size, item.pos, item.rot
        if item.name == "Wall" and item.mat == "stone":
            stone_wall(m, size, pos)
        elif item.name == "Wall":
            m.box(size, pos, item.mat, rot, bevel=0, vary=0.03)
            _plaster(m, size, pos)
        elif item.name == "Slab":
            m.box((size[0], 0.05, size[2]), (pos[0], pos[1] - 0.01, pos[2]), item.mat, rot, bevel=0.016, vary=0.14, jitter=0.005, wear=1.12)
        elif item.name == "Roof":
            _roof(m, item)
        elif item.name == "Gable":
            gable(m, pos, rot, size)
        elif item.name in ("Crate", "CrateTop"):
            crate(m, size, pos, rot)
        elif item.name == "Sack":
            sack(m, (pos[0], 0, pos[2]), 0.2, 0.52, m.rng.uniform(0, 90))
        elif item.name == "Chain":
            chain(m, pos, size[1])
        elif item.name == "Banner":
            _banner(m, pos, size)
        elif item.name in ("Strap", "BannerSign"):
            continue
        elif item.name == "Underlay":
            m.box(size, pos, item.mat, bevel=0, tint=0.6, vary=0)
        else:
            timber(m, size, pos, item.mat, rot, 0.008 if min(size) < 0.07 else 0.016)
            if item.name == "Sill":
                # Кронштейны под подоконником.
                along = 0 if size[0] > size[2] else 2
                for s in (-1, 1):
                    p = list(pos)
                    p[along] += s * size[along] * 0.38
                    p[1] -= 0.09
                    m.box((0.07, 0.12, 0.42) if along == 0 else (0.42, 0.12, 0.07), p, "wood_dark", bevel=0.012)
            elif item.name == "Tie":
                for s in (-1, 1):
                    timber(m, (0.1, 1.35, 0.1), (pos[0], pos[1] + 0.58, s * 0.85), "wood_dark", (s * 58, 0, 0), 0.012)
                    m.rivets([(pos[0] + 0.082, pos[1], s * 1.42), (pos[0] + 0.082, pos[1], s * 0.05)], 0.016, axis="x")
                m.box((0.19, 0.22, 0.05), (pos[0], pos[1], 0.0), "iron", bevel=0.006)
    # Невидимый силуэт для теней: детали кладки и черепицы их не отбрасывают.
    m.part("Shadow")
    for item in items:
        if item.name in ("Slab", "Underlay", "Chain", "Banner", "Strap", "BannerSign"):
            continue
        if item.name == "Gable":
            w, h, d = item.size
            with m.at(item.pos, item.rot):
                m.loft([[(-w / 2, -h / 2, z), (w / 2, -h / 2, z), (0, h / 2, z)] for z in (-d / 2, d / 2)], "ash")
        elif item.size:
            m.box(item.size, item.pos, "ash", item.rot, bevel=0)
    m.part("Front")
    # Подкова над воротами и у входа метла.
    horseshoe(m, (0, 2.73, 3.835), (0, 180, 180), 0.1)
    horseshoe(m, (0, 2.73, 4.265), (0, 0, 180), 0.1)
    m.part("Props")
    with m.at((-2.05, 0.0, 3.72), (9, 0, 7)):
        m.cylinder(0.014, 1.25, (0, 0.85, 0), mat="wood_light", n=7)
        for i in range(16):
            a = i / 16 * TAU
            m.tube([(math.cos(a) * 0.02, 0.36, math.sin(a) * 0.02), (math.cos(a) * 0.09, 0.02, math.sin(a) * 0.06)], [0.01, 0.006], "straw", 4, vary=0.15)
        m.lathe([(0.03, 0.27), (0.035, 0.29), (0.028, 0.31)], 8, mat="leather")
    _clutter(m)
    # Связки трав под балками.
    m.part("Trusses")
    for x, z in ((-3.3, 1.6), (-3.3, 2.05), (3.3, -0.4)):
        m.tube([(x, 3.16, z), (x, 3.0, z)], 0.005, "straw", 4)
        for i in range(12):
            a = m.rng.uniform(0, TAU)
            r = m.rng.uniform(0.03, 0.1)
            m.tube([(x, 3.02, z), (x + math.cos(a) * r, 2.72 + m.rand(0.04), z + math.sin(a) * r)], [0.006, 0.014], ("leaf", "leaf_light", "straw")[i % 3], 4, vary=0.2)
    return m


def log(m, r, length, pos, rot=(0, 0, 0), n=9):
    """Полено вдоль Y: кора и кольца на торцах."""
    with m.at(pos, rot):
        k = 1 + m.rng.uniform(-0.06, 0.06, n)
        ring = lambda q, y: ellipse(1, 1, y, n) * np.stack([k * q, np.ones(n), k * q], 1)
        h = length / 2
        m.loft([ring(r, -h), ring(r * 1.03, 0), ring(r * 0.97, h)], "wood_dark", vary=0.22, caps=False)
        for s in (-1, 1):
            for i in range(3):
                m.loft([ring(r * (1 - i / 3), s * h), ring(r * (1 - (i + 1) / 3), s * h)][::s], "wood_light", caps=False, tint=(1.05, 0.82)[i % 2])


def _clutter(m):
    """Обжитая кузница: полка, поленница, инструмент на стенах, сор на полу."""
    m.part("Props")
    # Поленница у левой стены.
    for row in range(4):
        for i in range(6 - row % 2):
            log(m, 0.062, 0.36, (-4.66, 0.07 + row * 0.112, -1.0 + (i + 0.5 * (row % 2)) * 0.128), (0, 0, 90), 8)
    for z in (-1.08, -0.28):
        timber(m, (0.05, 0.62, 0.05), (-4.62, 0.31, z))
    # Полка над бочками: склянки, кружка, свеча, клубок бечёвки.
    m.box((1.25, 0.035, 0.22), (1.72, 1.62, -3.77), "wood", bevel=0.008)
    for x in (1.22, 2.22):
        m.extrude([(0, 0), (0.17, 0), (0.15, -0.03), (0.03, -0.17), (0, -0.17)], 0.03, "wood_dark", 0.005, (x, 1.603, -3.87), (0, -90, 0))
    for x, r, h, mat, tint in ((1.2, 0.045, 0.13, "leaf", 1.1), (1.31, 0.036, 0.16, "cloth_blue", 1.5), (1.41, 0.048, 0.1, "brick", 1.1), (1.9, 0.04, 0.12, "stone_light", 1.0)):
        m.lathe([(r * 0.9, 0), (r, 0.01), (r, h * 0.6), (r * 0.45, h * 0.78), (r * 0.42, h * 0.95), (r * 0.55, h)], 10, (x, 1.638, -3.77), mat=mat, tint=tint)
        m.cylinder(r * 0.36, 0.03, (x, 1.638 + h + 0.005, -3.77), mat="wood_light", n=7)
    m.lathe([(0.04, 0), (0.042, 0.004), (0.042, 0.09), (0.035, 0.09), (0.034, 0.02)], 10, (2.06, 1.638, -3.75), mat="wood", caps=False, both=True)
    m.tube([(2.1, 1.71, -3.75), (2.125, 1.7, -3.75), (2.125, 1.665, -3.75), (2.1, 1.655, -3.75)], 0.006, "wood", 5)
    m.ball(0.05, (2.23, 1.685, -3.77), "straw", 10, 6, tint=0.85, vary=0.2)
    for i in range(3):
        m.box((0.17, 0.028, 0.12), (1.65 + m.rand(0.01), 1.652 + i * 0.029, -3.78), ("cloth_red", "leather", "cloth_blue")[i], (0, m.rand(9), 0), bevel=0.004)
        m.box((0.162, 0.02, 0.122), (1.65, 1.652 + i * 0.029, -3.776), "paper", (0, m.rand(4), 0), bevel=0, tint=0.9)
    # Готовая работа: подковы на гвоздях по столбам и балке.
    for x, z, yaw in ((-2.28, 3.87, 180), (2.28, 3.87, 180)):
        for i in range(3):
            horseshoe(m, (x + (i - 1) * 0.001, 2.05 - i * 0.24, z - 0.035), (0, yaw, 180), 0.062, ("iron", "steel")[i % 2])
            m.rivets([(x, 2.115 - i * 0.24, z - 0.035)], 0.009, axis="-z")
    # Щит и скрещённые мечи над стеллажом.
    with m.at((-3.3, 2.42, -3.86)):
        for s in (-1, 1):
            with m.at((0, 0, 0.02), (0, 0, s * 42)):
                m.loft([[(-0.024, y, 0), (0, y, 0.006), (0.024, y, 0), (0, y, -0.006)] for y in (-0.3, 0.3)] + [[(-0.002, 0.4, 0), (0, 0.4, 0.001), (0.002, 0.4, 0), (0, 0.4, -0.001)]], "steel", tint=1.05)
                m.box((0.17, 0.024, 0.024), (0, -0.3, 0), "gold", bevel=0.006)
                m.cylinder(0.013, 0.11, (0, -0.36, 0), mat="leather", n=7)
                m.ball(0.021, (0, -0.43, 0), "gold", 8, 5)
        rings = [(0.225, 0.02), (0.23, 0.03), (0.21, 0.042), (0.12, 0.062), (0.0, 0.07)]
        m.lathe(rings, 18, rot=(90, 0, 0), mat="wood", vary=0.12, ring_tints=[0.8, 1, 1, 1.05, 1.1])
        m.lathe([(0.21, 0.03), (0.235, 0.03), (0.235, 0.046), (0.21, 0.05)], 18, rot=(90, 0, 0), mat="iron", caps=False, tint=1.2)
        for i in range(4):
            with m.at((0, 0, 0.055), (0, 0, i * 45)):
                m.box((0.4, 0.022, 0.012), mat="iron", bevel=0.004)
        m.lathe([(0.06, 0.055), (0.055, 0.08), (0.03, 0.1), (0.0, 0.105)], 12, rot=(90, 0, 0), mat="gold")
        m.rivets([(math.cos(a) * 0.222, math.sin(a) * 0.222, 0.046) for a in np.arange(8) / 8 * TAU], 0.009, "steel")
    # Ведро с углём и совок у горна.
    with m.at((-0.5, 0, -2.65)):
        bucket(m, 0.15, 0.25, (0, 0, 0), 12)
        for _ in range(22):
            s = m.rng.uniform(0.035, 0.06)
            m.box((s, s * 0.75, s * 0.9), (m.rand(0.085), 0.2 + m.rng.uniform(0, 0.05), m.rand(0.085)), "ash", tuple(m.rng.uniform(0, 90, 3)), bevel=0.009, tint=m.rng.uniform(1.1, 2.0))
    # Сор: зола и окалина у горна и наковальни, солома у ящиков.
    for _ in range(190):
        near_forge = m.rng.random() < 0.6
        cx, cz, spread = (-1.5, -2.35, 1.0) if near_forge else (0.0, -0.7, 0.75)
        x, z = cx + m.rng.normal(0, spread * 0.55), cz + abs(m.rng.normal(0, spread * 0.35)) * (1 if near_forge else m.rng.choice([-1, 1]))
        s = m.rng.uniform(0.008, 0.03)
        m.box((s * 1.4, s * 0.4, s), (x, 0.018 + s * 0.15, z), "ash" if near_forge else "iron", (0, m.rng.uniform(0, 180), m.rand(12)), bevel=0, tint=m.rng.uniform(0.8, 1.9))
    for _ in range(110):
        cx, cz = ((-3.9, 2.9), (3.9, 3.2), (-4.1, -0.7), (0.0, 3.6))[m.rng.integers(4)]
        x, z, a = cx + m.rng.normal(0, 0.5), min(cz + m.rng.normal(0, 0.4), 4.2), m.rng.uniform(0, 180)
        if abs(x) < 4.8:
            m.box((m.rng.uniform(0.05, 0.14), 0.003, 0.005), (x, 0.02 + m.rng.uniform(0, 0.004), z), "straw", (0, a, m.rand(4)), bevel=0, vary=0.25)
    # Паутина в дальних углах.
    for sx in (-1, 1):
        corner = vec(sx * 4.82, 2.75, -3.82)
        a, b, c = corner + vec(-sx * 0.42, 0, 0), corner + vec(0, 0, 0.42), corner - vec(0, 0.42, 0)
        for p, q in ((a, b), (b, c), (a, c)):
            for t in (0.35, 0.62, 0.95):
                m.tube([corner + (p - corner) * t, corner + ((p + q) / 2 - corner) * t * 0.82, corner + (q - corner) * t], 0.0014, "paper", 3, caps=False, tint=0.9)


def hen(m, pos, yaw, mat="paper", peck=False):
    """Курица; peck — клюёт землю."""
    with m.at(pos, (0, yaw, 0)):
        body = [(0.02, 0.02, -0.15, 0.27), (0.06, 0.05, -0.12, 0.25), (0.1, 0.095, -0.04, 0.2), (0.105, 0.1, 0.04, 0.19), (0.075, 0.08, 0.1, 0.21), (0.03, 0.035, 0.135, 0.22)]
        m.loft([[(math.cos(a) * rx, y + math.sin(a) * ry, z) for a in np.arange(10) / 10 * TAU] for rx, ry, z, y in body], mat, vary=0.09)
        for i in range(5):
            m.box((0.012, 0.1, 0.035), ((i - 2) * 0.014, 0.31, -0.155), mat, (-32, (i - 2) * 9, 0), bevel=0.004, tint=0.8, vary=0.15)
        for s in (-1, 1):
            m.loft([[(s * 0.098, 0.24, 0.05), (s * 0.106, 0.2, 0.05), (s * 0.098, 0.16, 0.04)], [(s * 0.1, 0.24, -0.05), (s * 0.112, 0.2, -0.06), (s * 0.1, 0.17, -0.06)], [(s * 0.06, 0.22, -0.13)] * 3], mat, tint=0.82, vary=0.12)
            m.tube([(s * 0.035, 0.13, 0.01), (s * 0.035, 0.06, -0.01), (s * 0.035, 0.008, 0.01)], 0.007, "gold", 5)
            for a in (-28, 0, 28):
                m.box((0.008, 0.007, 0.05), (s * 0.035 + math.sin(math.radians(a)) * 0.022, 0.005, 0.03), "gold", (0, a, 0), bevel=0.002)
        neck = [(0, 0.22, 0.09), (0, 0.17, 0.17), (0, 0.09, 0.21)] if peck else [(0, 0.23, 0.09), (0, 0.31, 0.13), (0, 0.37, 0.14)]
        m.tube(neck, [0.055, 0.038, 0.032], mat, 8, vary=0.08)
        x, y, z = neck[-1]
        m.ball(0.036, (0, y, z + 0.008), mat, 9, 6)
        with m.at((0, y, z + 0.008), (62 if peck else 0, 0, 0)):
            m.lathe([(0.013, 0), (0.0, 0.035)], 5, (0, 0, 0.03), (90, 0, 0), "gold")
            for i in range(3):
                m.box((0.008, 0.024, 0.018), (0, 0.04, 0.018 - i * 0.016), "cloth_red", (-20, 0, 0), bevel=0.003, tint=1.3)
            m.ball(0.01, (0, -0.026, 0.03), "cloth_red", 6, 4, (0.7, 1.5, 0.7), tint=1.3)
            for s in (-1, 1):
                m.ball(0.006, (s * 0.03, 0.008, 0.018), "ash", 6, 4)


def _yard_life(m):
    """Хозяйство вокруг кузницы."""
    # Бочки, дрова и лавка под стеной.
    from models_forge import barrel_staves
    for x, z, k in ((-4.45, 4.95, 1.0), (-3.85, 5.05, 0.8)):
        with m.at((x, 0, z), scale=k):
            barrel_staves(m, [(0.24, 0), (0.29, 0.22), (0.305, 0.42), (0.29, 0.62), (0.24, 0.84)], 14, 0.025)
            m.cylinder(0.235, 0.02, (0, 0.81, 0), mat="wood_light", n=14)
            for y, r in ((0.1, 0.268), (0.3, 0.3), (0.55, 0.299), (0.74, 0.268)):
                hoop(m, r, r, y, 0.035, 28, 0.007, rivets=1)
    for row in range(5):
        for i in range(8 - row % 2):
            log(m, 0.068, 0.42, (3.35 + (i + 0.5 * (row % 2)) * 0.142, 0.08 + row * 0.12, 4.72), (90, 0, 0), 8)
    for x in (3.22, 4.42):
        timber(m, (0.06, 0.78, 0.06), (x, 0.39, 4.72))
    shingle = m.at((3.82, 0.86, 4.75), (12, 0, 0))
    with shingle:
        m.box((1.4, 0.03, 0.62), mat="wood_dark", bevel=0.005)
        shingles(m, 1.4, 0.62, 0.03, 3, 6)
    # Колода с топором и щепками.
    with m.at((5.75, 0, 6.4)):
        stump(m, 0.27, 0.25, 0.42, 14)
        with m.at((0.02, 0.44, 0.0), (0, 30, 0)):
            m.tube([(0.02, 0.05, 0), (0.24, 0.17, 0), (0.5, 0.29, 0)], [0.014, 0.015, 0.018], "wood_light", 7)
            m.extrude([(-0.07, -0.05), (0.03, -0.012), (0.045, 0.06), (-0.015, 0.075), (-0.075, 0.07)], 0.03, "iron", 0.012, (0.02, 0.03, 0), (0, 0, -20), tint=1.2)
        for _ in range(16):
            a, r = m.rng.uniform(0, TAU), m.rng.uniform(0.3, 0.75)
            m.box((0.1, 0.014, 0.03), (math.cos(a) * r, 0.012, math.sin(a) * r), "wood_light", (0, m.rng.uniform(0, 180), m.rand(10)), bevel=0.003, vary=0.2)
    # Лавка у ворот.
    m.box((1.3, 0.055, 0.32), (-2.55, 0.45, 4.62), "wood", bevel=0.014)
    for x in (-3.05, -2.05):
        m.box((0.07, 0.43, 0.28), (x, 0.215, 4.62), "wood_dark", bevel=0.01, taper=(1, 0.85))
    # Огород за забором: гряды с капустой и тыквами, пугало не нужно — есть куры.
    m.part("Plants")
    for row in range(3):
        z = 18.4 + row * 0.95
        patch(m, 0.42, (7.0, 0, z), "dirt", 0.05, 14, 0.1, 0.85)
        m.loft([[(x, 0, z - 0.32), (x, 0.13 + m.rand(0.015), z - 0.12), (x, 0.13 + m.rand(0.015), z + 0.12), (x, 0, z + 0.32)] for x in np.linspace(5.2, 8.8, 13)], "dirt", tint=0.85, vary=0.12)
        for i in range(7):
            x = 5.5 + i * 0.5
            if row == 1:
                r = m.rng.uniform(0.09, 0.14)
                lobes = [[(x + math.cos(a) * r * k * (1 + 0.1 * math.cos(a * 7)), 0.14 + r * 0.75 * (1 + h), z + math.sin(a) * r * k * (1 + 0.1 * math.cos(a * 7))) for a in np.arange(28) / 28 * TAU]
                         for k, h in ((0.45, -0.95), (0.92, -0.55), (1.0, 0), (0.85, 0.6), (0.3, 0.85))]
                m.loft(lobes, "straw", tint=(1.15, 0.72, 0.4), vary=0.05)
                m.tube([(x, 0.14 + r * 1.3, z), (x + 0.02, 0.14 + r * 1.75, z)], [0.014, 0.009], "leaf", 5)
            else:
                blob(m, 0.1, (x, 0.2, z), "leaf_light", 0.1, 1)
                for k in range(6):
                    a = k / 6 * TAU + m.rand(0.3)
                    with m.at((x, 0.15, z), (0, -math.degrees(a), 24)):
                        m.box((0.16, 0.012, 0.13), (0.1, 0.0, 0), "leaf_light" if k % 2 else "leaf", bevel=0.004, vary=0.15)
    m.part("Yard")
    # Верёвка с бельём между столбами.
    for x in (-9.6, -6.4):
        timber(m, (0.09, 2.0, 0.09), (x, 1.0, 14.6))
        timber(m, (0.07, 0.07, 0.6), (x, 1.92, 14.6))
    line = [(-9.6 + 3.2 * t, 1.92 - 0.16 * 4 * t * (1 - t), 14.6) for t in np.linspace(0, 1, 9)]
    m.tube(line, 0.007, "straw", 4)
    for x, w, h, mat in ((-9.0, 0.5, 0.62, "paper"), (-8.2, 0.62, 0.5, "cloth_red"), (-7.35, 0.7, 0.75, "plaster")):
        t = (x + 9.6 + w / 2) / 3.2
        top = 1.925 - 0.64 * t * (1 - t)
        m.loft([[(x + u * w, top - h * v, 14.6 + (0.015 + 0.05 * v) * math.sin(u * 8 + v * 2 + x)) for u in np.linspace(0, 1, 9)] for v in np.linspace(0, 1, 5)], mat, wrap=False, both=True, vary=0.05)
        for u in (0.08, 0.92):
            m.box((0.014, 0.05, 0.022), (x + u * w, top + 0.004, 14.6), "wood_light", bevel=0.003)
    # Куры у стога.
    for x, z, yaw, mat, peck in ((4.6, 9.6, 30, "paper", True), (5.3, 10.1, 200, "leather", False), (4.1, 10.5, 115, "paper", False), (4.9, 8.7, 280, "brick", True)):
        hen(m, (x, 0, z), yaw, mat, peck)
    for _ in range(40):
        m.box((0.012, 0.006, 0.008), (5 + m.rng.normal(0, 0.5), 0.004, 9.9 + m.rng.normal(0, 0.4)), "gold", (0, m.rng.uniform(0, 180), 0), bevel=0)


def _plaster(m, size, pos):
    """Осыпавшаяся штукатурка: проступает кирпич."""
    along = 0 if size[0] >= size[2] else 2
    if size[along] < 0.9 or size[1] < 0.9:
        return
    for side in (-1, 1):
        if m.rng.random() < 0.35:
            continue
        w, h = m.rng.uniform(0.4, 0.75), m.rng.uniform(0.24, 0.42)
        u = m.rng.uniform(-0.5, 0.5) * (size[along] - w - 0.15)
        v = m.rng.uniform(-0.5, 0.35) * (size[1] - h - 0.1)
        shift = [0, v, 0]
        shift[along] = u
        shift[2 - along] = side * size[2 - along] / 2
        yaw = (0 if side > 0 else 180) if along == 0 else side * 90
        with m.at(vec(*pos) + shift, (0, yaw, 0)):
            keep = lambda a, b: (a / (w / 2)) ** 2 + (b / (h / 2)) ** 2 > 1.0
            m.relief(w * 1.15, h * 1.15, 0.075, 0.17, ("brick", "brick", "stone_dark"), 0.014, 0.01, keep, bevel=0.006)


def _roof(m, item):
    w, t, d = item.size
    outward = 1 if item.pos[2] > 0 else -1
    with m.at(item.pos, item.rot):
        m.box((w, t * 0.5, d), (0, t * 0.12, 0), "roof", bevel=0, tint=0.7, vary=0)
        with m.at((0, 0, 0), (0, 0 if outward > 0 else 180, 0)):
            shingles(m, w, d, t, 13, 30)
        # Изнутри видны обрешётка и стропила.
        for i in range(15):
            m.box((w - 0.5, 0.022, 0.26), (0, -t * 0.32, -d / 2 + (i + 0.5) * d / 15), ("wood", "wood_dark")[i % 2], bevel=0.006, tint=0.85, vary=0.15)
        for i in range(12):
            m.box((0.1, 0.13, d - 0.1), (-w / 2 + 0.55 + i * (w - 1.1) / 11, -t / 2 - 0.05, 0), "wood_dark", bevel=0.012, vary=0.12)
        m.box((w, 0.16, 0.05), (0, -0.02, outward * d / 2), "wood_dark", bevel=0.012)


def _banner(m, pos, size):
    x, y, z = pos
    n = 15
    rows = []
    for k, t in enumerate(np.linspace(0, 1, 9)):
        rows.append([(x + 0.012 + (0.006 + 0.014 * t) * math.sin(u * 13 + t * 2), y + size[1] / 2 - size[1] * t - (0.16 * (1 - abs(u) * 2) if k == 8 else 0), z + u * size[2])
                     for u in np.linspace(-0.5, 0.5, n)])
    m.loft(rows, "cloth_red", wrap=False, both=True, vary=0.05)
    m.lathe([(0.012, -0.4), (0.024, -0.38), (0.014, -0.35), (0.014, 0.35), (0.024, 0.38), (0.012, 0.4)], 8, (x + 0.015, y + size[1] / 2, z), (90, 0, 0), "wood_dark")
    for s in (-1, 1):
        m.box((0.006, size[1] * 0.98, 0.02), (x + 0.034, y, z + s * size[2] * 0.44), "gold", bevel=0.001)
    # Знак кузницы: наковальня.
    with m.at((x + 0.04, y + 0.08, z), (0, 90, 0)):
        m.extrude([(-0.09, -0.12), (0.09, -0.12), (0.075, -0.085), (0.03, -0.06), (0.035, 0.0), (0.11, 0.03), (0.11, 0.08), (-0.1, 0.08), (-0.19, 0.075), (-0.1, 0.025), (-0.035, 0.0), (-0.03, -0.06), (-0.075, -0.085)],
                  0.012, "gold", 0.003)


# --- Двор -----------------------------------------------------------------

def fence_post(m, item):
    x, y, z = item.pos
    h = item.size[1]
    with m.at((x, y - h / 2, z), item.rot):
        m.box((0.13, h, 0.13), (0, h / 2, 0), item.mat, bevel=0.018, jitter=0.008, vary=0.16)
        m.loft([ellipse(0.088, 0.088, h, 4, phase=math.pi / 4), ellipse(0.02, 0.02, h + 0.07, 4, phase=math.pi / 4)], item.mat, tint=1.2)


def fence_rail(m, item):
    """Жердь между столбами: звенья с разным провисом."""
    length = item.size[0]
    parts = 13
    with m.at(item.pos, item.rot):
        for i in range(parts):
            x0, x1 = -length / 2 + i * length / parts, -length / 2 + (i + 1) * length / parts + 0.12
            a, b = m.rand(0.025), m.rand(0.025)
            m.loft([[(x, y + dy, z) for y, z in ((-0.045, -0.02), (-0.045, 0.02), (0.0, 0.034), (0.045, 0.02), (0.045, -0.02), (0.0, -0.034))]
                    for x, dy in ((x0, a), ((x0 + x1) / 2, (a + b) / 2 - 0.012), (x1, b))], item.mat, tint=1 + m.rand(0.15), vary=0.05)


def house(m, pos, rot, seed_tone=1.0):
    with m.at(pos, rot):
        stone_wall(m, (4.06, 0.5, 3.46), (0, 0.2, 0), 0.25, 0.5)
        with m.at((0, 0.2, 0)):
            for s in (-1, 1):
                with m.at((s * 2.03, 0, 0), (0, s * 90, 0)):
                    m.relief(3.4, 0.5, 0.25, 0.5, ("stone", "stone_dark"), 0.03)
        m.box((3.96, 2.2, 3.36), (0, 1.5, 0), "plaster", bevel=0, tint=seed_tone)
        for x in (-1.95, 1.95):
            for z in (-1.66, 1.66):
                timber(m, (0.18, 2.2, 0.18), (x, 1.5, z))
        for z in (-1.7, 1.7):
            timber(m, (4.0, 0.16, 0.12), (0, 2.52, z))
            timber(m, (4.0, 0.12, 0.1), (0, 0.5, z))
            for x in (-0.62, 0.62):
                timber(m, (0.13, 2.0, 0.09), (x, 1.5, z))
            for s in (-1, 1):
                timber(m, (0.1, 1.0, 0.07), (s * 1.62, 0.93, z), "wood_dark", (0, 0, s * 38))
        for s in (-1, 1):
            for z in (-0.6, 0.6):
                timber(m, (0.08, 2.0, 0.13), (s * 2.0, 1.5, z))
            timber(m, (0.08, 0.13, 3.3), (s * 2.0, 1.5, 0))
        # Крыша: два ската и фронтоны.
        slope = math.degrees(math.atan2(1.9, 2.35))
        run = math.hypot(1.9, 2.35)
        for s in (-1, 1):
            gable(m, (s * 1.95, 3.5, 0), (0, 90, 0), (3.6, 1.6, 0.1), 12)
            with m.at((0, 3.52, s * 1.05), (s * slope, 0, 0)):
                m.box((4.5, 0.06, run * 0.98), (0, 0, 0), "roof", bevel=0, tint=0.7)
                with m.at(rot=(0, 0 if s > 0 else 180, 0)):
                    shingles(m, 4.5, run * 0.98, 0.06, 7, 12)
        timber(m, (4.6, 0.12, 0.14), (0, 4.5, 0), "roof")
        for i in range(7):
            m.box((0.56, 0.2, 0.56), (1.1, 3.75 + i * 0.2, -0.5), ("stone", "stone_dark", "brick")[i % 3], bevel=0.03, jitter=0.015, vary=0.15)
        m.box((0.7, 0.1, 0.7), (1.1, 5.15, -0.5), "stone_dark", bevel=0.03)
        # Окна со ставнями, дверь на петлях.
        for x in (-1.2, 1.2):
            m.box((0.58, 0.68, 0.04), (x, 1.55, 1.69), "lamp_glow", bevel=0)
            for dx in (-0.31, 0, 0.31):
                m.box((0.05 if dx == 0 else 0.07, 0.76, 0.07), (x + dx, 1.55, 1.715), "wood_dark", bevel=0.008)
            for dy in (-0.37, 0, 0.37):
                m.box((0.68, 0.05 if dy == 0 else 0.07, 0.07), (x, 1.55 + dy, 1.715), "wood_dark", bevel=0.008)
            for s in (-1, 1):
                planks(m, (0.3, 0.72, 0.035), (x + s * 0.5, 1.55, 1.72), 3, "y", ("wood", "wood_dark"))
            m.box((0.72, 0.16, 0.18), (x, 1.05, 1.78), "wood", bevel=0.014)
            for i in range(6):
                blob(m, 0.07, (x - 0.27 + i * 0.108, 1.17, 1.79), ("leaf_light", "leaf", "cloth_red")[i % 3], levels=0)
        planks(m, (0.86, 1.66, 0.06), (0, 0.83, 1.72), 5, "y", ("wood_dark", "wood"))
        m.box((1.06, 0.13, 0.14), (0, 1.73, 1.73), "wood_dark", bevel=0.014)
        for x in (-0.49, 0.49):
            m.box((0.12, 1.7, 0.14), (x, 0.85, 1.73), "wood_dark", bevel=0.014)
        for y in (0.4, 1.3):
            m.box((0.5, 0.05, 0.015), (-0.16, y, 1.76), "iron", bevel=0.004)
        m.ball(0.03, (0.32, 0.85, 1.77), "gold", 7, 4)
        m.box((1.2, 0.14, 0.45), (0, 0.05, 1.95), "stone_light", bevel=0.03)


def castle(m, items):
    tower = [i for i in items if i.name == "Tower"]
    for t in tower:
        r, r2, h = t.shape["top_radius"], t.shape["bottom_radius"], t.shape["height"]
        x, y, z = t.pos
        n = 14
        low, high = y - h / 2, y + h / 2
        rings = [ellipse(a, a, q, n) + vec(x, 0, z) for a, q in ((r2, low), (r, high - 1.0), (r * 1.18, high - 0.6), (r * 1.18, high + 0.1))]
        m.loft(rings, "stone_dark", vary=0.1, ring_tints=[0.85, 1.05, 1.1, 1.2])
        for i in range(10):
            a = (i + 0.5) / 10 * TAU
            m.box((0.5, 0.6, 0.35), (x + math.cos(a) * r * 1.1, high + 0.38, z + math.sin(a) * r * 1.1), "stone", (0, 90 - math.degrees(a), 0), bevel=0.05)
        # Окна светятся, стены в редких камнях.
        for k in range(3):
            a = -math.pi / 2 + (k - 1) * 0.5
            q = low + h * (0.45 + 0.17 * k)
            m.box((0.28, 0.8, 0.12), (x + math.cos(a) * r * 1.03, q, z + math.sin(a) * r * 1.03), "lamp_glow" if k != 1 else "ash", (0, 90 - math.degrees(a), 0), bevel=0)
        for _ in range(26):
            a, q = m.rng.uniform(-math.pi, 0), m.rng.uniform(low + h * 0.35, high - 1.2)
            rr = r2 + (r - r2) * (q - low) / h
            m.box((0.55, 0.28, 0.14), (x + math.cos(a) * rr, q, z + math.sin(a) * rr), "stone", (0, 90 - math.degrees(a), 0), bevel=0.05, vary=0.15)
    for s in (i for i in items if i.name == "Spire"):
        r, h = s.shape["bottom_radius"], s.shape["height"]
        x, y, z = s.pos
        for k in range(6):
            a, b = k / 6, (k + 1) / 6
            m.lathe([(r * (1 - a) * 1.03, y - h / 2 + h * a - 0.1), (r * (1 - b) + 0.02, y - h / 2 + h * b)], 14, (x, 0, z), mat="roof", vary=0.14, ring_tints=[1.2, 0.9])
        m.cylinder(0.05, 1.6, (x, y + h / 2 + 0.6, z), mat="iron", n=5)
        m.loft([[(x + 0.05, y + h / 2 + 1.35, z), (x + 0.05, y + h / 2 + 0.75, z)], [(x + 0.7, y + h / 2 + 1.25, z + 0.12), (x + 0.7, y + h / 2 + 0.8, z + 0.12)],
                [(x + 1.4, y + h / 2 + 1.15, z), (x + 1.4, y + h / 2 + 0.98, z)]], "cloth_red", wrap=False, both=True)
    keep = next(i for i in items if i.name == "Keep")
    x, y, z = keep.pos
    w, h, d = keep.size
    m.box(keep.size, keep.pos, "stone_dark", bevel=0.1, vary=0)
    with m.at((x, y + 1.0, z - d / 2), (0, 180, 0)):
        m.relief(w, h - 2, 0.6, 1.2, ("stone_dark", "stone", "stone_dark"), 0.1, 0.05, bevel=0.05)
    for i in range(14):
        m.box((0.7, 0.8, 0.7), (x - w / 2 + 0.6 + i * (w - 1.2) / 13, y + h / 2 + 0.35, z - d / 2 + 0.35), "stone", bevel=0.06, vary=0.12)
    for i in range(5):
        if i != 2:
            m.box((0.35, 0.9, 0.1), (x - 5.2 + i * 2.6, y + 1.8, z - d / 2 - 0.12), "lamp_glow", bevel=0)


@builder
def yard(name):
    m = Model(name, 223)
    items, groups = read_layout("Yard")
    m.part("Ground")
    ground(m, 80, 2.5, -0.012, "grass")
    m.part("Yard")
    arena = next(i for i in items if i.name == "Arena")
    patch(m, 2.65, (arena.pos[0], 0, arena.pos[2]), "dirt", 0.02, 26, 0.07)
    for item in items:
        x, y, z = item.pos
        name_ = item.name
        far = z > 18 or abs(x) > 11.8 or z < -7.5
        m.part("Trees" if name_ in ("Trunk", "Crown", "Fir") else "Yard")
        if name_ == "Path":
            r = item.shape["bottom_radius"]
            patch(m, r, (x, 0, z), item.mat, 0.028, 7, 0.14, 1 + m.rand(0.12))
        elif name_ == "Post":
            fence_post(m, item)
        elif name_ == "Rail":
            fence_rail(m, item)
        elif name_ == "Trunk":
            bark(m, item.shape["top_radius"], item.shape["bottom_radius"], item.shape["height"], item.pos, 0 if far else 3)
        elif name_ == "Crown":
            r = item.shape["radius"]
            blob(m, r, item.pos, item.mat, levels=2)
            for _ in range(3 if far else 6):
                a, b = m.rng.uniform(0, TAU), m.rng.uniform(-0.5, 0.9)
                k, spot = r * m.rng.uniform(0.35, 0.5), (x + math.cos(a) * r * 0.85, y + b * r * 0.7, z + math.sin(a) * r * 0.85)
                blob(m, k, spot, item.mat, levels=1 if far else 2)
                leaves(m, k, spot, item.mat, 60 if far else 360, 0.2 if far else 0.13)
            leaves(m, r, item.pos, item.mat, 350 if far else 2600, 0.22 if far else 0.14)
        elif name_ == "Fir":
            r, h = item.shape["bottom_radius"], item.shape["height"]
            conifer(m, r, h, item.pos, item.mat, item.rot[1])
            needles(m, r, h, item.pos, item.mat, 70 if far else 420)
            if not far:
                conifer(m, r * 0.8, h * 0.8, (x, y + h * 0.2, z), item.mat, item.rot[1] + 11)
        elif name_ == "Hay":
            with m.at(item.pos, item.rot):
                m.box(item.size, mat="straw", bevel=0.05, jitter=0.02)
                for dx in (-0.22, 0.22):
                    m.box((0.02, item.size[1] + 0.012, item.size[2] + 0.012), (dx, 0, 0), "leather", bevel=0.004)
                for _ in range(30):
                    side = m.rng.integers(3)
                    d = vec(*m.rng.uniform(-0.4, 0.4, 3))
                    d[side] = 1 if side == 1 else m.rng.choice([-1, 1])
                    p = vec(*[m.rand(0.45) * s for s in item.size])
                    p[side] = d[side] * item.size[side] / 2
                    straw_tuft(m, p, d, 2, 0.07, 0.6)
        elif name_ == "LogEnd":
            with m.at(item.pos, item.rot):
                n = 11
                wobble = 1 + m.rng.uniform(-0.05, 0.05, n)
                ring = lambda r, q: ellipse(1, 1, q, n) * np.stack([wobble * r, np.ones(n), wobble * r], 1)
                m.loft([ring(0.16, -0.65), ring(0.165, -0.2), ring(0.158, 0.25), ring(0.16, 0.65)], "wood_dark", vary=0.22, caps=False)
                for s in (-1, 1):
                    for k, (a, b) in enumerate(((0.16, 0.11), (0.11, 0.06), (0.06, 0.0))):
                        m.loft([ring(a, s * 0.65), ring(b, s * (0.65 + 0.001 * k))][::s], "wood_light", caps=False, both=True, tint=(1.0, 0.82)[k % 2])
        elif name_ == "Well":
            _well(m, x, z)
        elif name_ == "SignPost":
            timber(m, item.size, item.pos)
            timber(m, (0.09, 0.62, 0.07), (x + 0.24, 2.08, z), "wood_dark", (0, 0, -45), 0.012)
            m.lathe([(0.09, 0), (0.1, 0.04), (0.05, 0.1), (0.0, 0.13)], 4, (x, 2.4, z), mat="wood_dark", phase=math.pi / 4)
            for i in range(5):
                a = i / 5 * TAU
                m.box((0.16, 0.12, 0.14), (x + math.cos(a) * 0.14, 0.04, z + math.sin(a) * 0.14), "stone", (0, m.rng.uniform(0, 90), 0), bevel=0.03, jitter=0.02)
        elif name_ == "SignArm":
            timber(m, item.size, item.pos)
            for dx in (-0.15, 0.35):
                chain(m, (x + dx, 2.23, z), 0.12)
        elif name_ == "Sign":
            planks(m, item.size, item.pos, 3, "x", ("wood_light", "wood"), bevel=0.01)
            for s in (-1, 1):
                m.box((0.04, 0.46, 0.065), (x + s * 0.29, y, z), "iron", bevel=0.006)
        elif name_ == "SignAnvil":
            for s in (-1, 1):
                with m.at((x, 1.98, z + s * 0.032), (0, 0 if s > 0 else 180, 0)):
                    m.extrude([(-0.1, -0.13), (0.1, -0.13), (0.085, -0.1), (0.035, -0.07), (0.04, 0.0), (0.13, 0.03), (0.13, 0.09), (-0.11, 0.09), (-0.21, 0.08), (-0.11, 0.03), (-0.04, 0.0), (-0.035, -0.07), (-0.085, -0.1)],
                              0.02, "iron", 0.005, tint=1.1)
        elif name_ in ("Hill", "CastleHill"):
            m.part("Hills")
            r, h = item.shape["radius"], item.shape["height"] / 2
            blob(m, (r, h, r), item.pos, item.mat, 0.05, 3, 3.0, 0.2)
    m.part("Village")
    for i, key in enumerate(k for k in groups if k.startswith("House")):
        house(m, *groups[key], seed_tone=(1.0, 0.92, 1.06)[i % 3])
    m.part("Shadow")
    for key, (pos, rot) in groups.items():
        if key.startswith("House"):
            with m.at(pos, rot):
                m.box((4, 2.6, 3.4), (0, 1.3, 0), "ash", bevel=0)
                m.loft([[(x, 2.5, -2.0), (x, 2.5, 2.0), (x, 4.5, 0)] for x in (-2.2, 2.2)], "ash")
    m.part("Castle")
    castle(m, items)
    m.part("Yard")
    _yard_life(m)
    # Трава, цветы и камешки гуще у забора и стен, дорожку не трогают.
    m.part("Plants")
    paths = [(i.pos[0], i.pos[2]) for i in items if i.name == "Path"]
    placed = 0
    while placed < 420:
        x, z = m.rng.uniform(-14, 14), m.rng.uniform(4.7, 21)
        if m.rng.random() < 0.35:
            x = m.rng.choice([-11.4, 11.4]) + m.rand(0.5)
        elif m.rng.random() < 0.3:
            z = 16.8 + m.rand(0.5)
        if math.hypot(x + 3, z - 7.4) < 3.0 or math.hypot(x + 1.5, z - 12) < 4.7 or min(math.hypot(x - a, z - b) for a, b in paths) < 0.62:
            continue
        kind = m.rng.random()
        if kind < 0.8:
            grass_tuft(m, x, z, m.rng.uniform(0.1, 0.26), ("grass", "leaf_light", "leaf")[m.rng.integers(3)])
        elif kind < 0.92:
            flower(m, x, z, ("paper", "gold", "cloth_red", "cloth_blue")[m.rng.integers(4)])
        else:
            s = m.rng.uniform(0.05, 0.14)
            m.box((s * 1.4, s, s * 1.1), (x, s * 0.25, z), "stone", tuple(m.rng.uniform(0, 60, 3)), bevel=s * 0.28, jitter=s * 0.1)
        placed += 1
    for x, z, s in ((-10.6, 15.8, 0.6), (10.4, 15.9, 0.7), (-10.5, 6.5, 0.5), (5.6, 4.9, 0.42), (10.6, 5.4, 0.55)):
        for _ in range(4):
            k, spot, mat = s * m.rng.uniform(0.6, 1), (x + m.rand(s), s * 0.4, z + m.rand(s * 0.6)), ("leaf", "leaf_light")[m.rng.integers(2)]
            blob(m, k, spot, mat, levels=1)
            leaves(m, k, spot, mat, 260, 0.1)
    return m


def _well(m, x, z):
    with m.at((x, 0, z)):
        for row in range(4):
            count = 12
            for i in range(count):
                a = (i + 0.5 * (row % 2)) / count * TAU
                m.box((0.4, 0.195, 0.2), (math.cos(a) * 0.71, 0.1 + row * 0.2, math.sin(a) * 0.71), ("stone", "stone_light", "stone_dark")[m.rng.integers(3)],
                      (0, 90 - math.degrees(a), 0), bevel=0.03, jitter=0.01, vary=0.12)
        for i in range(10):
            a = i / 10 * TAU
            m.box((0.47, 0.07, 0.3), (math.cos(a) * 0.7, 0.83, math.sin(a) * 0.7), "stone_light", (0, 90 - math.degrees(a), 0), bevel=0.022, vary=0.1)
        m.cylinder(0.62, 0.02, (0, 0.62, 0), mat="ash", n=14, tint=1.3)
        for s in (-1, 1):
            timber(m, (0.11, 1.95, 0.11), (s * 0.7, 0.97, 0))
            timber(m, (0.07, 0.5, 0.07), (s * 0.7, 1.72, 0.2), "wood_dark", (-42, 0, 0), 0.01)
            timber(m, (0.07, 0.5, 0.07), (s * 0.7, 1.72, -0.2), "wood_dark", (42, 0, 0), 0.01)
            with m.at((0, 2.12, s * 0.35), (s * 38, 0, 0)):
                m.box((1.8, 0.03, 0.9), mat="wood_dark", bevel=0.005)
                with m.at(rot=(0, 0 if s > 0 else 180, 0)):
                    shingles(m, 1.8, 0.9, 0.03, 4, 7)
        timber(m, (1.86, 0.07, 0.09), (0, 2.42, 0), "wood_dark")
        m.lathe([(0.06, -0.62), (0.07, -0.6), (0.07, 0.6), (0.06, 0.62)], 9, (0, 1.45, 0), (0, 0, 90), "wood")
        for i in range(9):
            m.lathe([(0.072, -0.014), (0.086, 0), (0.072, 0.014)], 9, (-0.12 + i * 0.028, 1.45, 0), (0, 0, 90), "straw", caps=False, tint=0.85)
        m.tube([(0.02, 1.4, 0.08), (0.02, 1.1, 0.08)], 0.011, "straw", 5, tint=0.85)
        bucket(m, 0.13, 0.22, (0.02, 0.86, 0.08))
        m.tube([(0.74, 1.45, 0), (0.9, 1.45, 0), (0.9, 1.22, 0), (1.03, 1.22, 0)], 0.018, "iron", 6)


# --- Поле вылазки ---------------------------------------------------------

@builder
def field(name):
    m = Model(name, 227)
    items, groups = read_layout("Field")
    m.part("Ground")
    ground(m, 55, 2.5, 0.0, "grass_dark", (0, 30))
    m.part("Road")
    _road(m, next(i for i in items if i.name == "Road"))
    for item in items:
        x, y, z = item.pos
        size, kind = item.size, item.name
        if item.parent != ".":
            continue
        if kind in ("Pine", "Trunk"):
            m.part("Trees")
        elif z < 0 and kind in ("Wall", "WallTop", "Merlon", "Tower", "Roof", "Gate", "GateBand", "Flag"):
            m.part("Castle")
        else:
            # Лагерь поделён по дороге: дальние участки не рисуются зря.
            m.part("Plants" if kind == "Tuft" else f"Camp{int(np.clip(z // 20, 0, 2)) + 1}")
        if kind == "Rut":
            m.box((size[0], 0.04, size[2]), item.pos, "dirt", item.rot, bevel=0.016, jitter=0.03, tint=0.85, vary=0.15)
        elif kind == "Tuft":
            grass_tuft(m, x, z, item.shape["height"], ("grass", "leaf", "grass_dark")[m.rng.integers(3)], 7)
        elif kind in ("Wall", "WallTop"):
            m.box(size, item.pos, "stone_dark", bevel=0, tint=0.65, vary=0)
            with m.at((x, y, z + size[2] / 2 - 0.02)):
                m.relief(size[0], size[1], 0.5, 0.95, ("stone", "stone_light", "stone", "stone_dark"), 0.07, 0.03, bevel=0.035)
        elif kind == "Merlon":
            m.box(size, item.pos, "stone_light", bevel=0.07, jitter=0.02, vary=0.12)
            m.box((size[0] + 0.12, 0.12, size[2] + 0.12), (x, y + size[1] / 2, z), "stone", bevel=0.03)
        elif kind == "Tower":
            _tower(m, item)
        elif kind == "Roof":
            r, h = item.shape["bottom_radius"], item.shape["height"]
            for k in range(8):
                a, b = k / 8, (k + 1) / 8
                m.lathe([(r * (1 - a) * 1.04, y - h / 2 + h * a - 0.06), (r * (1 - b) + 0.02, y - h / 2 + h * b)], 16, (x, 0, z), mat="roof", vary=0.16, ring_tints=[1.25, 0.9])
            m.lathe([(0.06, 0), (0.12, 0.1), (0.03, 0.22), (0.0, 0.7)], 8, (x, y + h / 2 - 0.05, z), mat="gold")
        elif kind == "Gate":
            planks(m, (size[0], size[1], 0.24), item.pos, 12, "y", ("wood_dark", "wood", "wood_dark"), bevel=0.02)
            m.box((0.05, size[1], 0.3), item.pos, "ash", bevel=0)
            for s in (-1, 1):
                ring = [(x + s * 0.45 + math.cos(a) * 0.14, 2.0 + math.sin(a) * 0.14, z + 0.2) for a in np.linspace(0, TAU, 13)]
                m.tube(ring, 0.025, "iron", 6, caps=False, tint=1.2)
        elif kind == "GateBand":
            m.box(size, item.pos, "iron", bevel=0.02, tint=1.1)
            m.rivets([(q, y, z + size[2] / 2) for q in np.linspace(-2.2, 2.2, 12)], 0.035)
        elif kind == "Flag" or kind == "Banner":
            _flag(m, item)
        elif kind == "Wedge":
            m.box((0.32, 0.32, 0.06), (x, y, z), "gold", (0, 0, 45), bevel=0.02)
            m.box((0.14, 0.14, 0.09), (x, y, z), "cloth_blue", (0, 0, 45), bevel=0.01)
        elif kind == "Pole":
            m.cylinder(0.055, 4.2, (x, 2.1, z), mat="wood", n=8, top=0.045)
            m.lathe([(0.05, 0), (0.09, 0.06), (0.05, 0.14), (0.0, 0.32)], 8, (x, 4.2, z), mat="gold")
            m.box((1.05, 0.05, 0.05), (x + 0.45, 3.9, z), "wood_dark", bevel=0.01)
        elif kind == "Stake":
            h = item.shape["height"]
            with m.at(item.pos, item.rot):
                n = 7
                m.loft([ellipse(0.13, 0.13, -h / 2, n), ellipse(0.12, 0.12, h * 0.2, n), ellipse(0.1, 0.1, h / 2 - 0.28, n), ellipse(0.012, 0.012, h / 2, n)], "wood_dark",
                       tint=1 + m.rand(0.18), vary=0.14, ring_tints=[0.8, 1, 1.25, 1.7])
        elif kind == "Tent":
            _tent(m, item)
        elif kind == "Pine":
            r, h = item.shape["bottom_radius"], item.shape["height"]
            for k in range(5):
                t = k / 5
                conifer(m, r * (1.1 - 0.85 * t), h * 0.36, (x, y - h / 2 + h * (0.14 + 0.19 * k), z), "leaf", k * 13)
                needles(m, r * (1.1 - 0.85 * t), h * 0.36, (x, y - h / 2 + h * (0.14 + 0.19 * k), z), "leaf", 60)
        elif kind == "Trunk":
            bark(m, item.shape["top_radius"], item.shape["bottom_radius"], 1.6, (x, 0.7, z))
        elif kind == "Hill":
            m.part("Hills")
            r, h = item.shape["radius"], item.shape["height"] / 2
            blob(m, (r, h, r), item.pos, "hill", 0.05, 3, 3.0, 0.2)
    for key, (pos, rot) in groups.items():
        m.part(f"Camp{int(np.clip(pos[2] // 20, 0, 2)) + 1}")
        with m.at(pos, rot):
            if key.startswith("Spikes"):
                _spikes(m)
            elif key.startswith("Campfire"):
                _campfire(m)
            elif key == "SiegeTower":
                _siege_tower(m)
    m.part("Plants")
    for _ in range(150):
        x, z = m.rng.uniform(-11, 11), m.rng.uniform(-3, 57)
        if abs(x) > 2.6:
            if m.rng.random() < 0.75:
                grass_tuft(m, x, z, m.rng.uniform(0.12, 0.3), ("grass", "leaf")[m.rng.integers(2)])
            else:
                s = m.rng.uniform(0.06, 0.2)
                m.box((s * 1.4, s, s * 1.1), (x, s * 0.25, z), "stone_dark", tuple(m.rng.uniform(0, 60, 3)), bevel=s * 0.28, jitter=s * 0.1)
    return m


def _road(m, item):
    w, _, length = item.size
    z0 = item.pos[2] - length / 2
    rows = []
    n = 9
    for k in range(49):
        z = z0 + length * k / 48
        edge = 0.22 * math.sin(k * 1.3) + m.rand(0.14)
        half = w / 2
        rows.append([(x * half + (edge if abs(x) == 1 else m.rand(0.05)), 0.004 if abs(x) == 1 else 0.022 - 0.014 * (abs(abs(x) - 0.5) < 0.14), z) for x in np.linspace(-1, 1, n)])
    m.loft(rows, "dirt", wrap=False, both=True, vary=0.1)


def _tower(m, item):
    r, r2, h = item.shape["top_radius"], item.shape["bottom_radius"], item.shape["height"]
    x, y, z = item.pos
    m.cylinder(r2 - 0.08, h, item.pos, mat="stone_dark", n=16, top=r - 0.08, tint=0.6)
    rows, count = 18, 14
    for row in range(rows):
        q = (row + 0.5) * h / rows
        rr = r2 + (r - r2) * q / h
        for i in range(count):
            a = (i + 0.5 * (row % 2)) / count * TAU
            if math.sin(a) < -0.35:
                continue
            m.box((rr * TAU / count - 0.04, h / rows - 0.03, 0.16), (x + math.cos(a) * (rr - 0.05), q, z + math.sin(a) * (rr - 0.05)),
                  ("stone_dark", "stone", "stone_dark")[m.rng.integers(3)], (0, 90 - math.degrees(a), 0), bevel=0.03, vary=0.14)
    m.lathe([(r, h - 0.5), (r * 1.15, h - 0.2), (r * 1.15, h + 0.05)], 16, (x, 0, z), mat="stone")
    for q in (4.0, 7.2):
        m.box((0.24, 0.9, 0.1), (x, q, z + r2 - 0.02), "ash", bevel=0)
        m.box((0.44, 0.14, 0.16), (x, q + 0.52, z + r2 - 0.03), "stone_light", bevel=0.03)


def _flag(m, item):
    size = item.size
    wide, tall = max(size[0], size[2]), size[1]
    with m.at(item.pos, item.rot if item.name == "Flag" else (0, 0, 0)):
        across = 0 if size[0] > size[2] else 2
        rows = []
        for k, t in enumerate(np.linspace(0, 1, 9)):
            row = []
            for u in np.linspace(-0.5, 0.5, 11):
                p = [0, tall / 2 - tall * t - (0.25 * (1 - abs(u) * 2) if k == 8 else 0), 0]
                p[across] = u * wide
                p[2 - across] = (0.02 + 0.05 * t) * math.sin(u * 9 + t * 3)
                row.append(p)
            rows.append(row)
        m.loft(rows, item.mat, wrap=False, both=True, vary=0.06, ring_tints=[1.3] + [1] * 7 + [0.85])


def _tent(m, item):
    w, h, d = item.size
    with m.at((item.pos[0], 0, item.pos[2]), item.rot):
        n, k = 7, 9
        for s in (-1, 1):
            rows = []
            for i in range(k):
                z = -d / 2 + d * i / (k - 1)
                sag = 0.1 * math.sin(math.pi * i / (k - 1)) + 0.05 * (i % 2)
                rows.append([(s * w / 2 * t, h * (1 - t) - sag * math.sin(math.pi * t) + 0.02, z) for t in np.linspace(0, 1, n)])
            m.loft(rows, item.mat, wrap=False, both=True, vary=0.06, ring_tints=[1.15, 0.95, 1.05, 0.95, 1, 0.95, 1.05, 0.95, 1.15])
        for z in (-d / 2, d / 2):
            # Полог: одна половина откинута.
            m.add([[(-w / 2, 0.02, z), (-0.35, 0.02, z), (0, h, z)], [(0.35, 0.02, z), (w / 2, 0.02, z), (0, h, z)]], item.mat, 0.85, closed=False, both=True)
            m.add([[(-0.35, 0.02, z), (0.35, 0.02, z), (0, h * 0.99, z)]], "ash", 0.9, closed=False, both=True)
            m.add([[(0.35, 0.02, z), (0.75, 0.5, z + np.sign(z) * 0.18), (0.05, h * 0.9, z)]], item.mat, 1.15, closed=False, both=True)
            m.cylinder(0.05, h + 0.3, (0, (h + 0.3) / 2, z), mat="wood", n=7)
        m.cylinder(0.045, d + 0.5, (0, h + 0.04, 0), (90, 0, 0), "wood", 7)
        for s in (-1, 1):
            for z in (-d / 2, 0, d / 2):
                m.tube([(s * w * 0.42, h * 0.16, z), (s * (w / 2 + 0.55), 0.02, z * 1.12)], 0.012, "straw", 4)
                m.cylinder(0.025, 0.24, (s * (w / 2 + 0.55), 0.08, z * 1.12), (0, 0, s * -20), "wood_dark", 5)


def _spikes(m):
    m.tube([(-1.3, 0.6, 0), (0, 0.61, 0), (1.3, 0.6, 0)], [0.1, 0.09, 0.1], "wood", 9, vary=0.14)
    for i, x in enumerate(np.linspace(-1.05, 1.05, 6)):
        with m.at((x, 0.62, 0), ((48 if i % 2 else -48) + m.rand(4), 0, 0)):
            n = 7
            m.loft([ellipse(0.055, 0.055, -0.88, n), ellipse(0.06, 0.06, 0.5, n), ellipse(0.045, 0.045, 0.7, n), ellipse(0.006, 0.006, 0.92, n)], "wood_dark", vary=0.14, ring_tints=[0.8, 1, 1.4, 1.8])
        for d in (-0.03, 0, 0.03):
            m.lathe([(0.1, -0.012), (0.115, 0), (0.1, 0.012)], 8, (x + d, 0.605, 0), (0, 0, 90), "straw", caps=False, tint=0.8)


def _campfire(m):
    patch(m, 0.75, (0, 0, 0), "ash", 0.02, 14, 0.15, 1.4)
    for i in range(10):
        a = i / 10 * TAU
        s = m.rng.uniform(0.16, 0.22)
        m.box((s, s * 0.8, s), (math.cos(a) * 0.62, 0.06, math.sin(a) * 0.62), "stone_dark", tuple(m.rng.uniform(0, 60, 3)), bevel=0.04, jitter=0.02, vary=0.15)
    for i in range(6):
        a = i / 6 * TAU
        m.tube([(math.cos(a) * 0.42, 0.06, math.sin(a) * 0.42), (math.cos(a) * 0.05, 0.36, math.sin(a) * 0.05)], [0.07, 0.05], "wood_dark", 7, tint=0.8, vary=0.2)
    for _ in range(12):
        s = m.rng.uniform(0.05, 0.09)
        m.box((s, s, s), (m.rand(0.22), 0.05, m.rand(0.22)), "lamp_glow", tuple(m.rng.uniform(0, 90, 3)), bevel=0.012, tint=0.6)
    # Котелок на треноге.
    for i in range(3):
        a = i / 3 * TAU + 0.5
        m.tube([(math.cos(a) * 0.72, 0, math.sin(a) * 0.72), (math.cos(a) * -0.04, 1.32, math.sin(a) * -0.04)], 0.022, "wood", 5)
    m.tube([(0, 1.25, 0), (0, 0.86, 0)], 0.006, "iron", 4)
    m.lathe([(0.06, 0.52), (0.15, 0.56), (0.18, 0.66), (0.16, 0.76), (0.175, 0.79), (0.15, 0.79), (0.13, 0.7)], 12, mat="iron", caps=False, both=True, tint=1.1)


def _siege_tower(m):
    for x in (-1.8, 1.8):
        for z in (-1.8, 1.8):
            timber(m, (0.32, 11, 0.32), (x, 5.5, z), "wood_dark", bevel=0.04)
    for level in range(3):
        y = 3 + level * 3
        planks(m, (4.4, 0.22, 4.4), (0, y, 0), 9, "x", ("wood", "wood_dark"), bevel=0.02)
        for yaw in (0, 90, 180, 270):
            with m.at((0, y - 1.5, 0), (0, yaw, 0)):
                for s in (-1, 1):
                    timber(m, (0.18, 4.3, 0.14), (0, 0, 1.86), "wood_dark", (0, 0, s * 50), 0.03)
                if level:
                    planks(m, (3.4, 1.5, 0.1), (0, 0.6, 1.95), 7, "y", ("wood", "wood_dark", "wood"), bevel=0.015)
                    m.box((0.6, 0.3, 0.14), (0.7 - level, 0.8, 1.98), "ash", bevel=0)
    planks(m, (4.0, 1.2, 0.12), (0, 10.6, -1.95), 8, "y", ("wood", "wood_dark"))
    for x in (-2.0, 2.0):
        for z in (-1.4, 1.4):
            with m.at((x * 1.12, 0.7, z), (0, 0, 90)):
                m.lathe([(0.66, -0.12), (0.7, -0.08), (0.7, 0.08), (0.66, 0.12)], 16, mat="wood", vary=0.12)
                m.lathe([(0.2, -0.18), (0.22, 0), (0.2, 0.18)], 10, mat="iron")


# --- Круг для боевой проверки ---------------------------------------------

@builder
def bout_ring(name):
    m = Model(name, 229)
    items, _ = read_layout("Bout")
    for item in items:
        x, y, z = item.pos
        if item.name == "Sand":
            patch(m, 4.4, (0, 0, 0), "dirt", 0.035, 36, 0.03)
            for _ in range(60):
                a, r = m.rng.uniform(0, TAU), 4.1 * math.sqrt(m.rng.random())
                s = m.rng.uniform(0.02, 0.05)
                m.box((s * 1.5, s * 0.7, s), (math.cos(a) * r, 0.036, math.sin(a) * r), "dirt", (0, m.rng.uniform(0, 180), 0), bevel=s * 0.2, tint=0.8, vary=0.2)
        elif item.name == "Post":
            h = item.size[1]
            m.box((0.12, h, 0.12), (x, h / 2, z), "wood_dark", (0, m.rng.uniform(0, 90), 0), bevel=0.018, jitter=0.006, vary=0.15)
            m.lathe([(0.075, h), (0.08, h + 0.02), (0.05, h + 0.06), (0.0, h + 0.075)], 8, (x, 0, z), mat="wood_dark", tint=1.25)
            for dy in (-0.026, 0, 0.026):
                m.lathe([(0.082, -0.014), (0.098, 0), (0.082, 0.014)], 8, (x, 0.58 + dy, z), mat="straw", caps=False)
        elif item.name == "Rope":
            half = item.size[0] / 2
            with m.at(item.pos, item.rot):
                pts = [(half * t, -0.09 * (1 - t * t), 0) for t in np.linspace(-1, 1, 11)]
                m.tube(pts, 0.019, "straw", 6, vary=0.1, ring_tints=[1 if i % 2 else 0.8 for i in range(11)])
                m.loft([[(0.1, -0.09, 0.0), (0.3, -0.085, 0.0)], [(0.1, -0.24, 0.03), (0.3, -0.235, 0.03)], [(0.16, -0.36, 0.05), (0.24, -0.36, 0.05)]],
                       ("cloth_red", "cloth_blue")[m.rng.integers(2)], wrap=False, both=True)
    return m
