"""Деревня за воротами: улица, прилавок, куры, а также одежда и утварь жителей.

Места, куда ходят жители, лежат в scripts/village/village_map.gd; двигая здесь постройки
или прилавок, поправьте и их.
"""
import math
from types import SimpleNamespace

import numpy as np

import faces
import rig
from anatomy import grow, scalp_flow, scalp_roots
from masonry import beam
from modelkit import Model, TAU, ellipse
from models_forge import barrel_staves, bucket, crate, hammer_shape, planks, tongs_shape
from models_people import BRAID, belt, cloth, head, helmet_shape, limb, sack
from models_food import apple, counter_goods, pie
from models_world import bark, blob, fence_post, fence_rail, flower, grass_tuft, leaves, patch, stepping_stones, timber

BUILDERS = {}


def builder(fn):
    BUILDERS[fn.__name__] = fn
    return fn


# --- Улица ----------------------------------------------------------------

FENCES = [((-11.5, 18.2), (-21, 18.2)), ((11.5, 18.2), (24.5, 18.2)), ((-21, 18.2), (-21, 21.6)), ((-21, 25.4), (-21, 28.6)), ((24.5, 18.2), (24.5, 21.6)), ((24.5, 25.4), (24.5, 28.6)),
          ((-21, 28.6), (-19, 28.6)), ((-14, 28.6), (-9.2, 28.6)), ((-4.8, 28.6), (2.8, 28.6)), ((7.2, 28.6), (11.6, 28.6)), ((16.6, 28.6), (18.4, 28.6)), ((23.4, 28.6), (24.5, 28.6)),
          ((-11.5, 17), (-11.5, 18.2)), ((11.5, 17), (11.5, 18.2))]
LAMPS = [(-12.7, 25.3), (-2.9, 21.7), (8.0, 25.8), (17.2, 21.9)]


def road_z(x):
    return 23.5 + 0.35 * math.sin(x * 0.23)


def fence(m, a, b):
    a, b = np.array(a, float), np.array(b, float)
    length = float(np.hypot(*(b - a)))
    yaw = -math.degrees(math.atan2(b[1] - a[1], b[0] - a[0]))
    count = max(1, round(length / 1.85))
    for i in range(count + 1):
        x, z = a + (b - a) * i / count
        fence_post(m, SimpleNamespace(pos=(x, 0.55, z), rot=(0, m.rand(9), 0), size=(0.12, 1.15, 0.12), mat="wood"))
    x, z = (a + b) / 2
    for y in (0.45, 0.85):
        fence_rail(m, SimpleNamespace(pos=(x, y, z), rot=(0, yaw, 0), size=(length, 0.08, 0.05), mat="wood_light"))


def gate(m, x):
    """Запертые ворота на конце улицы."""
    for z in (21.6, 25.4):
        timber(m, (0.2, 1.9, 0.2), (x, 0.95, z), "wood_dark")
        m.box((0.26, 0.08, 0.26), (x, 1.93, z), "wood", bevel=0.02)
    for s in (-1, 1):
        with m.at((x, 0, 23.5 + s * 0.93)):
            for y in (0.35, 0.8, 1.2):
                m.box((0.05, 0.12, 1.78), (0, y, 0), "wood", bevel=0.01, vary=0.12)
            m.box((0.045, 0.1, 1.95), (0.03, 0.78, 0), "wood_light", (s * 26, 0, 0), bevel=0.01)
            for z in (-0.8, 0.8):
                m.box((0.06, 1.1, 0.1), (0, 0.78, z), "wood_dark", bevel=0.01)
    m.box((0.08, 0.1, 0.8), (x + 0.06, 1.0, 23.5), "wood_dark", bevel=0.012)


def lamp_post(m, x, z, side):
    timber(m, (0.12, 2.6, 0.12), (x, 1.3, z), "wood_dark")
    timber(m, (0.08, 0.08, 0.62), (x, 2.45, z + side * 0.26), "wood_dark")
    timber(m, (0.06, 0.4, 0.06), (x, 2.28, z + side * 0.16), "wood_dark", (side * 45, 0, 0))
    with m.at((x, 2.08, z + side * 0.48)):
        m.tube([(0, 0.34, 0), (0, 0.24, 0)], 0.008, "iron", 5)
        m.box((0.13, 0.2, 0.13), (0, 0.08, 0), "lamp_glow", bevel=0.01)
        for a in (-1, 1):
            for b in (-1, 1):
                m.box((0.018, 0.24, 0.018), (a * 0.075, 0.08, b * 0.075), "iron", bevel=0.003)
        m.box((0.19, 0.03, 0.19), (0, -0.045, 0), "iron", bevel=0.006)
        m.loft([ellipse(0.15, 0.15, 0.2, 4, phase=math.pi / 4), ellipse(0.03, 0.03, 0.28, 4, phase=math.pi / 4)], "iron")


def stall(m, x, z):
    """Прилавок Марты: покупатели со стороны -Z."""
    with m.at((x, 0, z)):
        planks(m, (2.4, 0.06, 0.75), (0, 0.92, 0), 5, "x", ("wood_light", "wood"))
        planks(m, (2.3, 0.75, 0.04), (0, 0.5, -0.33), 9, "y", ("wood", "wood_dark"))
        for sx in (-1.1, 1.1):
            timber(m, (0.1, 2.25, 0.1), (sx, 1.12, -0.42), "wood_dark")
            timber(m, (0.1, 2.55, 0.1), (sx, 1.27, 0.55), "wood_dark")
            timber(m, (0.07, 0.07, 1.0), (sx, 0.85, 0.05), "wood_dark")
        # Полосатый навес с фестонами.
        for i in range(9):
            x0, x1 = -1.35 + i * 0.3, -1.05 + i * 0.3
            mat = "cloth_red" if i % 2 == 0 else "linen"
            def roof(u, v):
                sag = np.sin(math.pi * u) * np.sin(math.pi * v)
                return x0 + (x1 - x0) * u, 2.58 - 0.31 * v - 0.045 * sag - 0.02 * np.sin(math.pi * v), 0.68 - 1.28 * v
            def fringe(u, v):
                return x0 + (x1 - x0) * u, 2.27 - v * (0.1 + 0.09 * np.sqrt(np.clip(1 - (2 * u - 1) ** 2, 0, 1))), -0.6 - 0.03 * v + 0.006 * v * np.sin(u * 14 + i)
            m.sheet(roof, 14, 30, mat)
            with m.flutter(lambda p: (2.27 - p[:, 1]) / 0.19 * 0.55):
                m.sheet(fringe, 14, 10, mat, 0.92)
        counter_goods(m)
        with m.at((1.08, 0.95, -0.12)):
            m.lathe([(0.05, 0), (0.09, 0.05), (0.085, 0.14), (0.05, 0.19), (0.062, 0.22)], 12, mat="brick", tint=1.1)
        # Гирлянда лука.
        for k in range(7):
            m.ball(0.036, (-1.03 + (0.02 if k % 2 else -0.02), 2.0 - k * 0.055, -0.5), "straw", 8, 5, (1, 0.9, 1), tint=(1.0, 0.66, 0.4))
    crate(m, (0.55, 0.4, 0.4), (x + 1.65, 0.2, z + 0.1), (0, 12, 0), open_top=True)
    with m.at((x + 1.65, 0, z + 0.1), (0, 12, 0)):
        for i in range(22):
            layer = i // 15
            k = i - 15 * layer
            px, pz = ((k % 5 - 2) * 0.095, (k // 5 - 1) * 0.105) if layer == 0 else ((k % 4 - 1.5) * 0.1, (k // 4 - 0.5) * 0.11)
            apple(m, (px + m.rand(0.008), 0.375 + 0.07 * layer + m.rand(0.006), pz + m.rand(0.008)), 0.049)
    sack(m, (x - 1.6, 0, z + 0.25), 0.25, 0.44, 20)


def bench(m, x, z, yaw):
    with m.at((x, 0, z), (0, yaw, 0)):
        planks(m, (1.7, 0.06, 0.38), (0, 0.44, 0), 3, "x", ("wood", "wood_light"))
        for s in (-0.65, 0.65):
            m.box((0.1, 0.41, 0.32), (s, 0.205, 0), "wood_dark", bevel=0.014)
        m.box((1.2, 0.07, 0.05), (0, 0.2, 0), "wood_dark", bevel=0.01)


@builder
def village(name):
    m = Model(name, 307)
    m.part("Road")
    rows = []
    for k in range(97):
        x = -21.6 + k * 46.6 / 96
        middle, half = road_z(x), 1.45 + 0.16 * math.sin(k * 0.7) + m.rand(0.1)
        rows.append([(x, 0.003 if abs(u) == 1 else 0.024 - 0.015 * (abs(abs(u) - 0.45) < 0.16), middle + u * half) for u in np.linspace(-1, 1, 11)])
    m.loft(rows, "dirt", wrap=False, both=True, vary=0.1)
    stepping_stones(m, [(-0.6 + m.rand(0.35), z) for z in (20.5, 21.1, 21.7)])
    # Тропинки к дверям и к огороду.
    for x0, z0, x1, z1 in ((-7, 24.6, -6.62, 24.9), (4.8, 24.9, 4.8, 27.9), (12.9, 24.6, 13.1, 25.0), (-15.9, 24.5, -16.0, 24.4), (20.0, 24.6, 20.0, 24.9), (7.9, 22.2, 7.4, 21.4)):
        steps = max(1, round(math.hypot(x1 - x0, z1 - z0) / 0.62))
        stepping_stones(m, [(x0 + (x1 - x0) * i / steps + m.rand(0.1), z0 + (z1 - z0) * i / steps) for i in range(steps + 1)], 0.3)
    for _ in range(60):
        x = m.rng.uniform(-20, 23)
        s = m.rng.uniform(0.03, 0.08)
        m.box((s * 1.4, s, s), (x, s * 0.2, road_z(x) + m.rand(1.5)), "stone", (0, m.rng.uniform(0, 90), 0), bevel=s * 0.25)

    m.part("Street")
    for a, b in FENCES:
        fence(m, a, b)
    gate(m, -21)
    gate(m, 24.5)
    for x, z in LAMPS:
        lamp_post(m, x, z, 1 if z < 23 else -1)
    stall(m, -1.2, 26.4)
    bench(m, 9.7, 26.4, 180)
    bench(m, -10.7, 26.2, 180)
    # Бочка под стоком, дрова, ящики, корыто.
    for x, z, k in ((-4.4, 25.7, 1.0), (16.2, 27.0, 0.9), (-13.9, 26.6, 0.95)):
        with m.at((x, 0, z), scale=k):
            barrel_staves(m, [(0.24, 0), (0.29, 0.22), (0.305, 0.42), (0.29, 0.62), (0.24, 0.84)], 14, 0.025)
            m.cylinder(0.235, 0.02, (0, 0.74, 0), mat="water", n=20)
    crate(m, (0.6, 0.5, 0.5), (2.2, 0.25, 28.0), (0, -8, 0))
    crate(m, (0.45, 0.38, 0.4), (2.25, 0.69, 28.0), (0, 20, 0))
    sack(m, (1.6, 0, 28.1), 0.26, 0.46, 0)
    for row, count in enumerate((6, 5, 4)):
        for i in range(count):
            m.cylinder(0.085, 0.6, (-20.2 + 0.6, 0.09 + row * 0.15, 19.4 + i * 0.175 + row * 0.087), (0, 0, 90), "wood" if (i + row) % 3 else "wood_dark", 8, bevel=0.006, vary=0.12)

    m.part("Plants")
    for x, z, r in ((-18.4, 20.4, 1.1), (18.6, 20.0, 1.0)):
        bark(m, 0.11, 0.17, 1.9, (x, 0.95, z), 3)
        for _ in range(6):
            a = m.rng.uniform(0, TAU)
            k, spot = r * m.rng.uniform(0.5, 0.7), (x + math.cos(a) * r * 0.6, 2.5 + m.rand(0.4), z + math.sin(a) * r * 0.6)
            blob(m, k, spot, "leaf_light", levels=2)
            leaves(m, k, spot, "leaf_light", 420, 0.13)
        blob(m, r * 0.8, (x, 2.9, z), "leaf_light", levels=2)
        leaves(m, r * 0.8, (x, 2.9, z), "leaf_light", 800, 0.13)
        for _ in range(22):
            a, b = m.rng.uniform(0, TAU), m.rng.uniform(-0.6, 0.6)
            m.ball(0.05, (x + math.cos(a) * r * 1.08, 2.55 + b * r * 0.7, z + math.sin(a) * r * 1.08), "cloth_red", 7, 4, tint=1.25)
    placed = 0
    while placed < 330:
        x, z = m.rng.uniform(-20.6, 24), m.rng.uniform(18.4, 28.4)
        if abs(z - road_z(x)) < 1.75 or (abs(x + 0.6) < 0.9 and z < 23) or (4.9 < x < 9.1 and 18 < z < 21.8) or (-3.2 < x < 2.8 and z > 24.8):
            continue
        if m.rng.random() < 0.72:
            grass_tuft(m, x, z, m.rng.uniform(0.1, 0.24), ("grass", "leaf_light", "leaf")[m.rng.integers(3)])
        else:
            flower(m, x, z, ("paper", "gold", "cloth_red", "cloth_blue")[m.rng.integers(4)])
        placed += 1
    for x, z, s in ((-20.3, 27.6, 0.6), (-12.0, 27.8, 0.55), (10.9, 27.9, 0.5), (17.4, 28.0, 0.5), (23.6, 19.2, 0.6), (-12.4, 19.0, 0.5)):
        for _ in range(4):
            k, spot, mat = s * m.rng.uniform(0.6, 1), (x + m.rand(s), s * 0.4, z + m.rand(s * 0.5)), ("leaf", "leaf_light")[m.rng.integers(2)]
            blob(m, k, spot, mat, levels=1)
            leaves(m, k, spot, mat, 260, 0.1)
    return m


@builder
def house_door(name):
    """Дверь дома: петли в начале координат, полотно уходит в +X, наружная сторона +Z."""
    m = Model(name, 311)
    edges = np.r_[0, np.cumsum(m.rng.uniform(0.8, 1.2, 5))]
    edges = edges / edges[-1] * 0.86
    for i, (a, b) in enumerate(zip(edges[:-1], edges[1:])):
        beam(m, (b - a - 0.004, 1.96, 0.045), ((a + b) / 2, 0.98, m.rand(0.002)), mat=("wood", "wood_dark", "wood")[i % 3], tint=1.0 + m.rand(0.1), rough=0.45)
    for y in (0.35, 0.98, 1.62):
        beam(m, (0.8, 0.11, 0.03), (0.43, y, -0.034), mat="wood_dark", rough=0.5)
    for y in (0.35, 1.62):
        # Кованая петля с завитками на конце.
        m.loft([[(x, y - h, 0.024), (x, y + h, 0.024), (x, y + h * 0.7, 0.036), (x, y - h * 0.7, 0.036)] for x, h in ((0.0, 0.032), (0.2, 0.028), (0.45, 0.022), (0.6, 0.014))], "iron", tint=1.1)
        for s in (-1, 1):
            a = np.linspace(0, 4.4, 12)
            m.tube(np.stack([0.6 + 0.045 * np.sin(a) * (1 - a * 0.12) + 0.02, y + s * (0.04 - 0.045 * np.cos(a) * (1 - a * 0.12)), np.full(12, 0.03)], 1), np.linspace(0.011, 0.006, 12), "iron", 6)
        m.rivets([(x, y, 0.035) for x in (0.06, 0.2, 0.34, 0.5)], 0.011, "iron")
        m.cylinder(0.022, 0.1, (0.0, y, 0.026), mat="iron", n=9)
    for a in edges[1:-1:1]:
        m.rivets([(a - 0.05, y + m.rand(0.01), 0.024) for y in (0.98,)], 0.008, "iron")
    # Кольцо и замочная скважина.
    m.lathe([(0.045, 0), (0.048, 0.006), (0.03, 0.014), (0.012, 0.02)], 14, (0.76, 1.02, 0.022), (90, 0, 0), "iron")
    a = np.linspace(0, TAU, 21)
    m.tube(np.stack([0.76 + 0.048 * np.sin(a), 0.98 + 0.048 * np.cos(a), 0.045 + 0.012 * np.cos(a)], 1), 0.0075, "iron", 7, caps=False, tint=1.3)
    m.box((0.05, 0.09, 0.008), (0.76, 0.86, 0.024), "iron", bevel=0.002)
    m.box((0.01, 0.028, 0.003), (0.76, 0.86, 0.029), "ash", bevel=0)
    m.ball(0.026, (0.76, 0.98, -0.06), "iron", 9, 5)
    return m


# --- Одежда жителей -------------------------------------------------------

@builder
def villager_tunic(name):
    """Рубаха до колен; перекрашивается, как и длинное платье."""
    m = Model(name, 313)
    with m.bone(rig.skirt):
        cloth(m, [(0.245, 0.215, 0.6, 0, 1), (0.25, 0.22, 0.612, 0, 1), (0.225, 0.19, 0.76, 0, 0.6), (0.2, 0.158, 0.93, 0, 0.1)], "linen", 8, 0.06, 32, tones=[0.7, 1.15, 0.95, 0.85])
    with m.bone(rig.torso):
        cloth(m, [(0.2, 0.158, 0.93, 0, 0), (0.212, 0.163, 1.02, 0, 0), (0.232, 0.168, 1.2, 0, 0), (0.238, 0.153, 1.33, 0, 0), (0.19, 0.12, 1.41, 0, 0), (0.076, 0.074, 1.452, -0.008, 0), (0.07, 0.07, 1.474, -0.012, 0)],
              "linen", 5, 0.02, 24, tones=[0.85, 0.95, 1, 1.05, 1.1, 1.1, 1.0], power=0.92)
        m.box((0.012, 0.2, 0.006), (0, 1.3, 0.166), "linen", (-9, 0, 0), bevel=0.002, tint=0.5)
        for i in range(3):
            m.ball(0.008, (0.014, 1.24 + i * 0.055, 0.172 - i * 0.007), "linen", 6, 4, tint=0.45)
    for s in (-1, 1):
        with m.bone(rig.arm("L" if s > 0 else "R")):
            limb(m, [(s * 0.12, 1.355, 0), (s * 0.2, 1.36, 0), (s * 0.265, 1.32, 0.0), (s * 0.298, 1.23, 0.0), (s * 0.305, 1.13, 0), (s * 0.306, 1.09, 0), (s * 0.306, 1.07, 0)],
                 [0.05, 0.068, 0.073, 0.071, 0.07, 0.074, 0.078], "linen", 10, tones=[1, 1, 1.1, 1.05, 1, 1.15, 0.85])
    return m


@builder
def villager_trousers(name):
    m = Model(name, 317)
    for s in (-1, 1):
        x = s * 0.1
        with m.bone(rig.leg("L" if s > 0 else "R")):
            limb(m, [(x, 0.2, -0.012), (x, 0.3, -0.005), (x, 0.42, 0.0), (x, 0.52, 0.012), (x, 0.74, 0.0), (x * 0.95, 0.88, 0)], [0.07, 0.078, 0.074, 0.078, 0.09, 0.098], "linen", 10, tint=(0.3, 0.2, 0.135),
                 tones=[0.8, 1.1, 0.95, 1.05, 1, 1])
    return m


@builder
def villager_apron(name):
    m = Model(name, 331)
    _apron(m, "linen")
    return m


@builder
def smith_apron(name):
    """Кузнечный фартук: толстая кожа в подпалинах от искр, на поясе клещи."""
    m = Model(name, 332)
    _apron(m, "leather", 1.25)
    spots = np.column_stack([m.rng.uniform(-0.2, 0.2, 34), m.rng.uniform(0.42, 1.25, 34), m.rng.uniform(0.006, 0.02, 34)])

    def burnt(p):
        k = np.ones(p.shape[:-1])
        for x, y, r in spots:
            k *= 1 - 0.62 * np.exp(-(((p[..., 0] - x) ** 2 + (p[..., 1] - y) ** 2) / r ** 2)) * (p[..., 2] > 0.05)
        return k * (1 - 0.3 * np.clip((0.62 - p[..., 1]) / 0.25, 0, 1))
    m.shade(burnt)
    with m.bone(rig.rigid("Hips")):
        for s in (-1, 1):
            m.tube([(-0.213 + s * 0.012, 0.99, 0.055), (-0.222 + s * 0.006, 0.9, 0.06), (-0.226 - s * 0.012, 0.8, 0.062), (-0.222 - s * 0.016, 0.72, 0.062)], [0.007, 0.008, 0.006, 0.006], "iron", 6)
        m.box((0.03, 0.05, 0.07), (-0.213, 0.935, 0.058), "leather", bevel=0.008, tint=0.7)
    return m


def _apron(m, mat, tint=1.0):
    with m.bone(rig.skirt):
        def lap(u, v):
            a = math.pi * (0.17 + 0.66 * u)
            line = np.array([(0.232, 0.202, 0.975), (0.236, 0.206, 0.93), (0.268, 0.243, 0.75), (0.295, 0.273, 0.55), (0.314, 0.294, 0.36)])
            rx, rz, y = (np.interp(v * 4, range(5), line[:, k]) for k in range(3))
            wave = 1 + 0.05 * v * np.sin(a * 13 + 1.2 * np.sin(v * 4)) + 0.018 * np.sin(a * 29 + v * 3) * np.exp(-v * 3)
            return np.cos(a) * rx, y - 0.02 * v * np.sin(math.pi * u), np.sin(a) * rz * wave
        m.sheet(lap, 80, 56, mat, tint, shade=lambda u, v: 1 + 0.16 * v * np.sin(math.pi * (0.17 + 0.66 * u) * 13 + 1.2 * np.sin(v * 4)))
    with m.bone(rig.torso):
        def bib(u, v):
            x = (u - 0.5) * 0.26 * (1.15 - 0.3 * v)
            return x, 0.97 + 0.31 * v, 0.205 - 0.008 * v - x * x * 1.7 + 0.0022 * np.sin(v * 40 + 5 * u) * np.sin(u * 9)
        m.sheet(bib, 30, 30, mat, tint)
        m.loft([ellipse(0.226 + d, 0.194 + d, 0.975 + h, 48) for d, h in ((0, -0.016), (0.008, 0), (0, 0.016))], mat, caps=False, tint=0.82 * tint)
        for q in (-1, 1):
            m.tube([(q * 0.105, 1.275, 0.18), (q * 0.12, 1.36, 0.15), (q * 0.1, 1.43, 0.09)], 0.011, mat, 5, 0.4, tint=0.85 * tint)


def _cap(m, mat):
    n = 18
    with m.bone(rig.rigid("Head")):
        cloth(m, [(0.121, 0.13, 1.7, -0.006, 0), (0.13, 0.139, 1.703, -0.006, 0), (0.132, 0.141, 1.735, -0.008, 0), (0.123, 0.131, 1.745, -0.01, 0)], mat, n=n, tint=1.2)
        cloth(m, [(0.121, 0.13, 1.735, -0.01, 0), (0.122, 0.13, 1.79, -0.018, 1), (0.09, 0.1, 1.84, -0.03, 1), (0.035, 0.04, 1.862, -0.04, 1)], mat, 6, 0.03, n)


@builder
def hat_cap(name):
    m = Model(name, 337)
    _cap(m, "leather")
    head(m, "stone", 0.9, moustache=True, covered=True, age=0.6)
    return m


@builder
def hat_guard(name):
    """Ждан в дедовом шлеме: без бармицы и навершия."""
    m = Model(name, 347)
    helmet_shape(m, 1.71, spike=False, mail=False)
    head(m, "wood", 1.0, moustache=True, stubble=True, covered=True, brow=1.1)
    return m


@builder
def hat_guard_new(name):
    """Он же в шлеме, который выковал игрок."""
    m = Model(name, 347)
    helmet_shape(m, 1.71, "gold")
    head(m, "wood", 1.0, moustache=True, stubble=True, covered=True, brow=1.1)
    return m


@builder
def hair_bearded(name):
    m = Model(name, 349)
    head(m, "brick", 0.95, beard="short", brow=1.15, look=dict(cheek=0.0))
    return m


@builder
def hair_braid(name):
    """Лада: молодая, светлая коса через плечо."""
    m = Model(name, 353)
    field = faces.face(m, faces.Face(seed=5.0, full=0.35, jaw=0.96, nose=0.94, lips=1.12, eyes=1.06, smile=0.9, freckles=0.3, iris="blue"), "straw", 0.8)
    with m.bone(rig.rigid("Head")):
        faces.smooth_hair(m, field, "straw", 0.95)
    with m.bone(rig.drape):
        faces.plait(m, BRAID, "straw", 0.95, tie="cloth_blue")
    return m


@builder
def hair_pigtails(name):
    """Зоя: девчонка с двумя косичками."""
    m = Model(name, 354)
    field = faces.face(m, faces.Face(seed=8.0, child=1.0, full=0.5, jaw=0.98, nose=0.9, lips=0.95, eyes=1.06, smile=1.0, freckles=1.0, iris="green"), "brick", 0.9)
    with m.bone(rig.rigid("Head")):
        faces.smooth_hair(m, field, "brick", 1.0, knot=(0.062, 1.6, -0.092, True))
    for s in (-1, 1):
        with m.bone(rig.drape):
            faces.plait(m, [(s * 0.062, 1.6, -0.092), (s * 0.1, 1.565, -0.082), (s * 0.128, 1.5, -0.05), (s * 0.142, 1.43, -0.005)], "brick", 1.0, 0.82, "cloth_blue")
    return m


@builder
def hair_short(name):
    """Мишка: вихрастый мальчишка."""
    m = Model(name, 359)
    field = faces.face(m, faces.Face(seed=9.0, child=1.0, full=0.35, jaw=1.06, nose=1.0, lips=0.8, smile=0.7, freckles=0.6, iris="brown"), "wood", 1.0, 1.25)
    with m.bone(rig.rigid("Head")):
        grow(m, field, scalp_roots(m, 620, 1.5, 1.72), scalp_flow, 0.08, 0.008, "wood", 0.95, 8, 0.005, 0.25, 0.25, 0.16)
        grow(m, field, scalp_roots(m, 620, 1.7, 1.8), scalp_flow, 0.11, 0.0085, "wood", 1.1, 9, 0.009, 0.3, 0.1, 0.2)
    return m


@builder
def hair_savva(name):
    """Савва, подмастерье: молодое лицо, русые вихры, первый пух на губе."""
    m = Model(name, 373)
    head(m, "straw", 0.82, age=0.0, look=dict(nose=1.02, jaw=1.0, chin=1.02, cheek=0.35), brow=0.85)
    return m


def _radim_hair(m, field):
    """Короткие растрёпанные волосы, седина на висках, щетина с проседью."""
    def messy(p):
        d = scalp_flow(p)
        q = p * 55
        gust = np.stack([np.sin(q[:, 1] * 1.3 + q[:, 2]), 0.35 * np.sin(q[:, 0] + 1), np.cos(q[:, 0] * 1.1 - q[:, 1])], 1)
        d = d + 0.3 * gust
        return d / np.linalg.norm(d, axis=1, keepdims=True)
    grow(m, field, scalp_roots(m, 1300, 1.5, 1.72), messy, 0.046, 0.0042, "wood_dark", 1.1, 8, 0.004, 0.25, 0.05, 0.35)
    grow(m, field, scalp_roots(m, 1500, 1.7, 1.8), messy, 0.1, 0.0048, "wood_dark", 1.35, 9, 0.012, 0.35, 0.06, 0.38)
    side = scalp_roots(m, 1500, 1.5, 1.73)
    side = side[(np.abs(side[:, 0]) > 0.07) & (side[:, 2] > -0.06)][:150]
    grow(m, field, side, messy, 0.04, 0.0012, "stone_light", 0.45, 8, 0.006, 0.2, 0.1, 0.4)
    n = 9000
    a, y = m.rng.uniform(-1.6, 1.6, n), m.rng.uniform(1.472, 1.6, n)
    roots = np.stack([np.sin(a) * 0.1, y, 0.015 + np.cos(a) * 0.1], 1)
    x = np.abs(roots[:, 0])
    lip = (x < 0.027) & (y > 1.541) & (y < 1.5665)
    keep = ((y < 1.55 + np.maximum(x - 0.03, 0) * 1.5) | (x > 0.094) | ((x < 0.034) & (y < 1.577))) & ~lip
    # К скулам и к ушам щетина редеет, резкой границы нет.
    edge = np.minimum((1.562 + np.maximum(x - 0.03, 0) * 0.9 - y) / 0.03, (1.62 - np.abs(a)) / 0.45)
    keep &= (m.rng.random(n) < np.clip(edge, 0, 1)) | ((x < 0.034) & (y > 1.56) & (y < 1.577))
    roots = roots[keep]
    grey = m.rng.random(len(roots)) < np.where(np.abs(roots[:, 0]) < 0.035, 0.34, 0.13)
    down = lambda p: np.stack([p[:, 0] * 2, np.full(len(p), -1.0), 0.3 + 0 * p[:, 0]], 1)
    with m.bone(rig.beard):
        grow(m, field, roots[~grey], down, 0.003, 0.00032, "wood_dark", 1.7, 3, 0.0008, spread=0.5)
        grow(m, field, roots[grey], down, 0.0032, 0.00034, "stone_light", 0.6, 3, 0.0008, spread=0.5)


@builder
def hair_tousled(name):
    """Радим: вытянутое обветренное лицо, нос с горбинкой, складка между бровями."""
    m = Model(name, 367)
    moles = (((0.047, 1.585, 0.085), 0.0022), ((-0.058, 1.612, 0.08), 0.0017), ((-0.03, 1.522, 0.085), 0.0019), ((0.03, 1.7, 0.1), 0.0015))

    def weathered(p, c):
        for at, r in moles:
            c = c * (1 - 0.6 * np.exp(-(np.linalg.norm(p - at, axis=1) / r) ** 2))[:, None]
        # Губы обветренные, чуть темнее кожи.
        x = np.abs(p[:, 0])
        arc = np.sqrt(np.clip(1 - (x / 0.0265) ** 2, 0, 1))
        d = p[:, 1] - 1.5538
        lip = np.clip(1 - np.abs(d / np.where(d > 0, 0.0072 * arc + 1e-4, 0.0092 * arc + 1e-4)) ** 4, 0, 1) * (p[:, 2] > 0.085) * (x < 0.0265)
        c = c * (1 - 0.8 * lip[:, None]) + 0.8 * lip[:, None] * np.array([0.8, 0.56, 0.54]) * (1 - 0.45 * np.exp(-(d / 0.0009) ** 2))[:, None]
        # Ветер: румянец пятнами на скулах, носу и лбу.
        patchy = np.clip(np.sin(p[:, 0] * 70 + 1) * np.sin(p[:, 1] * 90) * 0.5 + 0.5, 0, 1)
        high = np.exp(-(((np.abs(p[:, 0]) - 0.05) / 0.03) ** 2 + ((p[:, 1] - 1.607) / 0.022) ** 2)) * (p[:, 2] > 0.03)
        return c * (1 + (high * (0.4 + 0.6 * patchy))[:, None] * (0.05, -0.15, -0.16))
    head(m, "wood_dark", 1.0, stubble=True, brow=1.1, age=0.62, tone=0.93, iris=(0.085, 0.075, 0.04), brow_drop=0.0035, paint=weathered, grown=_radim_hair,
         look=dict(nose=1.13, width=0.975, jaw=1.02, chin=1.16, cheek=-0.31, hump=1.0, frown=1.0))
    return m


# --- Утварь ---------------------------------------------------------------

@builder
def prop_bucket(name):
    """Дужка в начале координат, ведро висит ниже."""
    m = Model(name, 367)
    bucket(m, 0.15, 0.26, (0, -0.36, 0))
    m.cylinder(0.118, 0.01, (0, -0.16, 0), mat="water", n=11)
    m.cylinder(0.014, 0.1, (0, -0.01, 0), (0, 0, 90), "wood", 8)
    return m


@builder
def prop_basket(name):
    m = Model(name, 373)
    rings = [ellipse(r * 1.25, r, -0.36 + y, 18) for r, y in ((0.1, 0), (0.125, 0.04), (0.14, 0.09), (0.15, 0.15), (0.155, 0.17), (0.14, 0.17), (0.12, 0.09))]
    m.loft(rings, "straw", vary=0.2, tint=0.85, ring_tints=[0.7, 1.05, 0.85, 1.1, 1.2, 0.8, 0.6])
    for a in np.arange(18) / 18 * TAU:
        m.tube([(math.cos(a) * 0.128, -0.355, math.sin(a) * 0.102), (math.cos(a) * 0.178, -0.27, math.sin(a) * 0.142), (math.cos(a) * 0.196, -0.19, math.sin(a) * 0.157)], 0.007, "straw", 4, vary=0.2)
    m.tube([(math.cos(a) * 0.19, -0.2 + math.sin(a) * 0.2, 0) for a in np.linspace(0, math.pi, 11)], 0.012, "straw", 6, vary=0.15)
    for x, z in ((-0.07, 0), (0.06, 0.04), (0.02, -0.05)):
        m.ball(0.062, (x, -0.2, z), "straw", 9, 5, (1.2, 0.8, 0.9), tint=(1.0, 0.7, 0.42))
    m.loft([[(x, -0.165 - abs(x) * 0.12 + 0.012 * math.sin(x * 40 + z * 30), z) for x in np.linspace(-0.13, 0.05, 6)] for z in (-0.11, 0, 0.11)], "paper", wrap=False, both=True)
    return m


def _pole(m, length, mat="wood_light", r=0.015):
    m.tube([(0, -0.15, 0), (0.004, length * 0.4, 0.002), (0, length, 0)], [r, r * 1.05, r], mat, 7, vary=0.06)


@builder
def prop_hoe(name):
    """Черенок вдоль +Y от верхней руки к земле."""
    m = Model(name, 379)
    _pole(m, 1.2)
    m.lathe([(0.02, 1.12), (0.024, 1.16), (0.022, 1.22)], 8, mat="iron")
    m.loft([[(-0.03, 1.2, 0.015), (0.03, 1.2, 0.015), (0.03, 1.21, 0.022), (-0.03, 1.21, 0.022)], [(-0.075, 1.2, -0.16), (0.075, 1.2, -0.16), (0.075, 1.204, -0.16), (-0.075, 1.204, -0.16)]], "iron", tint=1.2)
    return m


@builder
def prop_broom(name):
    m = Model(name, 383)
    _pole(m, 1.0)
    for i in range(46):
        a, r = i * 2.4, 0.012 + 0.03 * math.sqrt(i / 46)
        m.tube([(math.cos(a) * r * 0.5, 0.86, math.sin(a) * r * 0.5), (math.cos(a) * r, 1.02, math.sin(a) * r), (math.cos(a) * r * 2.4, 1.27 + m.rand(0.03), math.sin(a) * r * 1.7)], [0.005, 0.005, 0.002], "straw", 4, vary=0.2)
    for y in (0.9, 0.97):
        m.lathe([(0.026, y - 0.012), (0.034, y), (0.026, y + 0.012)], 9, mat="leather", caps=False)
    return m


@builder
def prop_spear(name):
    """Держат за середину, остриё в +Y."""
    m = Model(name, 389)
    m.tube([(0, -1.0, 0), (0, 0, 0), (0, 1.0, 0)], 0.016, "wood", 8)
    m.lathe([(0.018, -1.02), (0.022, -0.98), (0.018, -0.92)], 8, mat="iron")
    m.lathe([(0.021, 0.94), (0.024, 0.98), (0.015, 1.05)], 8, mat="iron")
    ring = lambda w, y: [(-w, y, 0), (0, y, 0.011), (w, y, 0), (0, y, -0.011)]
    m.loft([ring(0.012, 1.03), ring(0.038, 1.1), ring(0.026, 1.2), ring(0.002, 1.3)], "steel", tint=1.1)
    m.loft([[(0, 0.9, 0.018), (0, 0.98, 0.018)], [(0.09, 0.86, 0.03), (0.1, 0.97, 0.03)], [(0.2, 0.84, 0.0), (0.19, 0.93, 0.0)]], "cloth_red", wrap=False, both=True)
    return m


@builder
def prop_lantern(name):
    m = Model(name, 397)
    m.tube([(math.cos(a) * 0.06, -0.09 + math.sin(a) * 0.09, 0) for a in np.linspace(0, math.pi, 9)], 0.006, "iron", 5)
    m.box((0.1, 0.15, 0.1), (0, -0.2, 0), "lamp_glow", bevel=0.01)
    for a in (-1, 1):
        for b in (-1, 1):
            m.box((0.014, 0.17, 0.014), (a * 0.056, -0.2, b * 0.056), "iron", bevel=0.003)
    m.box((0.14, 0.022, 0.14), (0, -0.29, 0), "iron", bevel=0.005)
    m.loft([ellipse(0.105, 0.105, -0.115, 4, phase=math.pi / 4), ellipse(0.03, 0.03, -0.07, 4, phase=math.pi / 4)], "iron")
    return m


# --- Курица ---------------------------------------------------------------

def _hen(m, mat):
    """Голова и ноги — отдельные узлы, их качает игра (scripts/village/hen.gd)."""
    m.part("Body")
    body = [(0.02, 0.02, -0.15, 0.27), (0.06, 0.05, -0.12, 0.25), (0.1, 0.095, -0.04, 0.2), (0.105, 0.1, 0.04, 0.19), (0.075, 0.08, 0.1, 0.21), (0.03, 0.035, 0.135, 0.22)]
    m.loft([[(math.cos(a) * rx, y + math.sin(a) * ry, z) for a in np.arange(12) / 12 * TAU] for rx, ry, z, y in body], mat, vary=0.09)
    for i in range(5):
        m.box((0.012, 0.1, 0.035), ((i - 2) * 0.014, 0.31, -0.155), mat, (-32, (i - 2) * 9, 0), bevel=0.004, tint=0.8, vary=0.15)
    for s in (-1, 1):
        m.loft([[(s * 0.098, 0.24, 0.05), (s * 0.106, 0.2, 0.05), (s * 0.098, 0.16, 0.04)], [(s * 0.1, 0.24, -0.05), (s * 0.112, 0.2, -0.06), (s * 0.1, 0.17, -0.06)], [(s * 0.06, 0.22, -0.13)] * 3], mat, tint=0.82, vary=0.12)
    # Шея начинается у (0, 0.23, 0.09): туда игра ставит узел головы.
    m.part("Head")
    m.tube([(0, -0.02, -0.02), (0, 0.08, 0.04), (0, 0.14, 0.05)], [0.055, 0.038, 0.032], mat, 8, vary=0.08)
    m.ball(0.036, (0, 0.14, 0.058), mat, 9, 6)
    with m.at((0, 0.14, 0.058)):
        m.lathe([(0.013, 0), (0.0, 0.035)], 5, (0, 0, 0.03), (90, 0, 0), "gold")
        for i in range(3):
            m.box((0.008, 0.024, 0.018), (0, 0.04, 0.018 - i * 0.016), "cloth_red", (-20, 0, 0), bevel=0.003, tint=1.3)
        m.ball(0.01, (0, -0.026, 0.03), "cloth_red", 6, 4, (0.7, 1.5, 0.7), tint=1.3)
        for s in (-1, 1):
            m.ball(0.006, (s * 0.03, 0.008, 0.018), "ash", 6, 4)
    for s, part in ((-1, "LegR"), (1, "LegL")):
        m.part(part)
        m.tube([(0, 0.02, 0.0), (0, -0.08, -0.02), (0, -0.132, 0)], 0.007, "gold", 5)
        for a in (-28, 0, 28):
            m.box((0.008, 0.007, 0.05), (math.sin(math.radians(a)) * 0.022, -0.135, 0.02), "gold", (0, a, 0), bevel=0.002)
    return m


@builder
def hen_white(name):
    return _hen(Model(name, 401), "paper")


@builder
def hen_brown(name):
    return _hen(Model(name, 409), "brick")


# --- Вещи из поручений ----------------------------------------------------

@builder
def errand_nail(name):
    """Кованый гвоздь лежит на боку."""
    m = Model(name, 431)
    with m.at((0, 0.016, 0), (0, 25, 86)):
        m.loft([ellipse(r, r, y, 4, phase=math.pi / 4) for r, y in ((0.001, -0.1), (0.008, -0.07), (0.0115, 0.07))], "iron", vary=0.08)
        m.lathe([(0.012, 0.068), (0.027, 0.072), (0.024, 0.084), (0.0, 0.092)], 7, mat="iron", wobble=0.05)
    return m


@builder
def errand_pie(name):
    m = Model(name, 433)
    planks(m, (0.3, 0.016, 0.26), (0, 0.008, 0), 3, "x", ("wood_light", "wood"))
    m.loft([[(x, 0.02 + 0.006 * math.sin(x * 40) * math.cos(z * 35), z) for x in np.linspace(-0.13, 0.13, 9)] for z in np.linspace(-0.12, 0.12, 9)], "paper", wrap=False, both=True)
    pie(m, (0, 0.024, 0), 0.105)
    return m


@builder
def errand_hammer(name):
    """Молот Радима: рукоять стёрта ладонью, обмотана кожей."""
    m = Model(name, 441)
    with m.at((-0.15, 0.0, 0)):
        hammer_shape(m, "cross", 0.36, 1.1)
        for i in range(9):
            m.tube([(0.235 + i * 0.013 + 0.008 * math.sin(a), 0.0315 + 0.0185 * math.cos(a), 0.0185 * math.sin(a)) for a in np.linspace(0, TAU, 9)], 0.0058, "leather", 5, 0.6, tint=0.9 + m.rand(0.15))
    return m


@builder
def radim_camp(name):
    """Стоянка у дороги: сундук вместо лавки, скатка, остывший костёр, свёрток с инструментом."""
    m = Model(name, 443)
    crate(m, (0.68, 0.44, 0.42), (0, 0.22, 0), (0, 0, 0), "wood")
    for x in (-0.25, 0.25):
        m.box((0.05, 0.455, 0.435), (x, 0.222, 0), "iron", bevel=0.006)
    m.box((0.09, 0.1, 0.02), (0, 0.33, 0.222), "iron", bevel=0.006)
    with m.at((1.05, 0.13, -0.3), (0, 24, 90)):
        m.lathe([(0.02, -0.42), (0.1, -0.425), (0.128, -0.405), (0.132, 0.0), (0.128, 0.405), (0.1, 0.425), (0.02, 0.42)], 16, mat="cloth_blue", wobble=0.02)
        for y in (-0.425, 0.425):
            m.tube([(math.cos(t) * (0.02 + 0.0145 * t / 2), y, math.sin(t) * (0.02 + 0.0145 * t / 2)) for t in np.linspace(0, 14, 60)], 0.007, "linen", 5)
        for y in (-0.24, 0.24):
            m.lathe([(0.134, y - 0.02), (0.14, y), (0.134, y + 0.02)], 16, mat="leather", caps=False)
    sack(m, (-0.72, 0, -0.2), 0.2, 0.42, 30)
    # Костёр.
    patch(m, 0.34, (-1.0, 0, 0.62), "ash", 0.02, 14, 0.15, 1.2)
    for i in range(10):
        a = i / 10 * TAU + m.rand(0.1)
        s = m.rng.uniform(0.06, 0.09)
        m.ball(s, (-1.0 + math.cos(a) * 0.34, s * 0.4, 0.62 + math.sin(a) * 0.34), "stone", 6, 4, (1.2, 0.75, 0.95), (0, m.rng.uniform(0, 180), 0), tint=m.rng.uniform(0.6, 1.0))
    for a in (10, 75, 130):
        m.cylinder(0.026, 0.42, (-1.0, 0.05, 0.62), (0, a, 84), "wood_dark", 7, tint=0.4)
    # Инструмент на коже.
    with m.at((0.95, 0, 0.45), (0, -18, 0)):
        m.loft([[(x, 0.012 + 0.006 * math.sin(x * 30 + z * 20), z) for x in np.linspace(-0.3, 0.3, 13)] for z in np.linspace(-0.2, 0.2, 9)], "leather", wrap=False, both=True)
        with m.at((-0.17, 0.02, 0.06), (0, 62, 0)):
            hammer_shape(m, "ball", 0.3, 0.9)
        with m.at((0.06, 0.03, -0.14), (0, 8, 0), 0.45):
            tongs_shape(m, 0)
        for k in range(3):
            m.cylinder(0.008, 0.2, (0.15 + k * 0.045, 0.03, 0.03), (90, m.rand(6), 0), "steel", 6, top=0.005)
    return m


@builder
def errand_bell(name):
    """Колокольчик на ремешке, лежит на боку."""
    m = Model(name, 439)
    with m.at((0, 0.06, 0), (0, 30, 100)):
        m.lathe([(0.012, 0.075), (0.036, 0.066), (0.044, 0.03), (0.05, -0.02), (0.064, -0.05), (0.06, -0.052), (0.044, -0.02), (0.03, 0.055)], 18, mat="gold")
        m.tube([(0, 0.05, 0), (0.008, -0.045, 0)], 0.005, "iron", 6)
        m.ball(0.013, (0.009, -0.05, 0), "iron", 8, 5)
        m.tube([(math.cos(a) * 0.02, 0.083 + math.sin(a) * 0.016, 0) for a in np.linspace(0, TAU, 11)], 0.005, "iron", 6)
    m.tube([(-0.09, 0.03, 0.02), (-0.16, 0.012, 0.07), (-0.13, 0.01, 0.15), (-0.03, 0.012, 0.17), (0.04, 0.01, 0.13)], 0.014, "leather", 6, flat=0.35)
    return m


@builder
def errand_herb(name):
    """Тысячелистник: перистые стебли с белыми щитками."""
    m = Model(name, 443)
    for i in range(6):
        a = i / 6 * TAU + m.rand(0.4)
        h, lean = 0.3 + m.rand(0.06), 0.09 + m.rand(0.03)
        top = (math.cos(a) * lean, h, math.sin(a) * lean)
        m.tube([(math.cos(a) * 0.012, 0, math.sin(a) * 0.012), (top[0] * 0.4, h * 0.55, top[2] * 0.4), top], 0.0045, "leaf_light", 5)
        for k in range(9):
            b, r = k * 2.4, 0.013 * math.sqrt(k)
            m.ball(0.0115, (top[0] + math.cos(b) * r, h + 0.008 - r * 0.15, top[2] + math.sin(b) * r), "paper", 6, 4, (1, 0.6, 1), tint=1.15)
        for t in (0.25, 0.45, 0.65):
            for side in (-1, 1):
                c = a + side * 1.2
                p = np.array(top) * (t * 0.75, t, t * 0.75)
                m.tube([p, p + (math.cos(c) * 0.035, 0.022, math.sin(c) * 0.035), p + (math.cos(c) * 0.065, 0.018, math.sin(c) * 0.065)], [0.008, 0.007, 0.001], "leaf", 4, flat=0.3)
    return m


@builder
def errand_bundle(name):
    """Узелок с гостинцем: ткань, завязанная рожками."""
    m = Model(name, 449)
    rings = []
    for r, y in ((0.05, 0), (0.1, 0.012), (0.118, 0.055), (0.105, 0.1), (0.06, 0.135), (0.026, 0.15), (0.034, 0.165)):
        rings.append([(math.cos(a) * r * (1 + 0.05 * math.sin(a * 7 + y * 20)), y, math.sin(a) * r * (1 + 0.05 * math.sin(a * 7 + y * 20))) for a in np.arange(28) / 28 * TAU])
    m.loft(rings, "cloth_blue", vary=0.05)
    for a in (0.5, 2.2, 3.6, 5.2):
        c, s = math.cos(a), math.sin(a)
        m.tube([(0, 0.152, 0), (c * 0.045, 0.185, s * 0.045), (c * 0.085, 0.172, s * 0.085)], [0.02, 0.017, 0.002], "cloth_blue", 6, flat=0.5)
    m.tube([(math.cos(a) * 0.03, 0.151, math.sin(a) * 0.03) for a in np.linspace(0, TAU, 13)], 0.006, "straw", 6)
    return m
