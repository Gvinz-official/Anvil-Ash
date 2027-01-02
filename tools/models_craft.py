"""Полировка, плавка, рудная жила и пристройки кузницы."""
import math

import numpy as np

from modelkit import TAU, Model
from models_forge import hoop, planks

BUILDERS = {}


def builder(fn):
    BUILDERS[fn.__name__] = fn
    return fn


def boulder(m, r, pos, mat="stone", squash=(1, 0.8, 1), tint=1.0):
    """Глыба: шар, которому сбили бока."""
    m.ball(r, pos, mat, 9, 6, tuple(s * m.rng.uniform(0.88, 1.12) for s in squash), (m.rand(25), m.rng.uniform(0, 360), m.rand(25)), vary=0.16, tint=tint)


@builder
def grindstone(name):
    m = Model(name, 41)
    for x in (-0.17, 0.17):
        for s in (-1, 1):
            m.tube([(x * 1.35, 0.02, s * 0.36), (x * 1.1, 0.45, s * 0.17), (x, 0.78, s * 0.035)], 0.03, "wood_dark", 6)
        m.box((0.05, 0.1, 0.13), (x, 0.74, 0), "wood_dark", bevel=0.01)
        m.box((0.045, 0.05, 0.52), (x * 1.25, 0.24, 0), "wood", bevel=0.008)
        m.cylinder(0.034, 0.03, (x * 1.18, 0.72, 0), (0, 0, 90), "iron", 12)
    m.box((0.5, 0.045, 0.06), (0, 0.14, -0.3), "wood", bevel=0.008)
    # Корыто с водой под камнем.
    for s in (-1, 1):
        m.box((0.2, 0.13, 0.022), (0, 0.42, s * 0.25), "wood", (s * -14, 0, 0), bevel=0.005)
        m.box((0.02, 0.13, 0.5), (s * 0.105, 0.42, 0), "wood", bevel=0.005)
    m.box((0.2, 0.02, 0.5), (0, 0.365, 0), "wood_dark", bevel=0.004)
    m.box((0.19, 0.004, 0.46), (0, 0.44, 0), "water", bevel=0)
    # Педаль и шатун.
    m.box((0.13, 0.022, 0.46), (0.3, 0.1, 0.1), "wood_light", (9, 0, 0), bevel=0.006)
    m.tube([(0.3, 0.14, 0.22), (0.3, 0.5, 0.06), (0.27, 0.72, 0.05)], 0.009, "iron", 6)
    m.tube([(0.2, 0.72, 0), (0.25, 0.72, 0), (0.25, 0.72, 0.05), (0.3, 0.72, 0.05)], 0.011, "iron", 7)
    # Тряпка и паста для блеска.
    m.box((0.1, 0.02, 0.14), (-0.235, 0.3, 0.08), "linen", (6, 20, 0), bevel=0.008)
    m.shade(lambda p: np.clip(0.7 + p[..., 1] * 0.6, 0.7, 1.0))
    return m


@builder
def grind_wheel(name):
    m = Model(name, 42)
    m.lathe([(0.05, -0.05), (0.27, -0.046), (0.294, -0.04), (0.3, -0.028), (0.301, 0), (0.3, 0.028), (0.294, 0.04), (0.27, 0.046), (0.05, 0.05)], 30,
            (0, 0, 0), (0, 0, 90), "stone_light", wobble=0.004)
    for s in (-1, 1):
        m.cylinder(0.06, 0.012, (s * 0.053, 0, 0), (0, 0, 90), "iron", 8)
        m.cylinder(0.018, 0.16, (s * 0.12, 0, 0), (0, 0, 90), "iron", 10)
        for k in range(4):
            a = k * TAU / 4
            m.ball(0.008, (s * 0.061, math.cos(a) * 0.042, math.sin(a) * 0.042), "steel", 6, 4)
    return m


@builder
def smelter(name):
    m = Model(name, 43)
    # Каменный цоколь и глиняная шахта с обручами.
    for row in range(3):
        n = 11
        for k in range(n):
            a = (k + 0.5 * (row % 2)) / n * TAU
            if math.sin(a) > 0.72:
                continue
            r = 0.56 - row * 0.03
            m.box((0.3, 0.17, 0.2), (math.cos(a) * r, 0.09 + row * 0.172, math.sin(a) * r - 0.1), ("stone", "stone_dark", "stone_light")[(k * 2 + row) % 3],
                  (m.rand(3), 90 - math.degrees(a), m.rand(3)), bevel=0.02, vary=0.12)
    m.lathe([(0.5, 0.3), (0.5, 0.52), (0.44, 0.8), (0.37, 1.1), (0.34, 1.32), (0.36, 1.37), (0.3, 1.38), (0.27, 1.3), (0.3, 1.0)], 20, (0, 0, -0.1), mat="brick",
            wobble=0.014, caps=False, both=True, ring_tints=[0.7, 0.85, 0.95, 0.9, 0.7, 0.55, 0.4, 0.25, 0.15])
    for y, r in ((0.62, 0.488), (1.0, 0.403)):
        with m.at((0, 0, -0.1)):
            hoop(m, r + 0.01, r - 0.006, y, 0.045, 18)
    # Устье, чаша и жёлоб.
    m.box((0.34, 0.3, 0.16), (0, 0.33, 0.36), "stone_dark", bevel=0.02)
    for s in (-1, 1):
        m.box((0.1, 0.34, 0.14), (s * 0.19, 0.65, 0.34), "stone", (0, 0, s * -6), bevel=0.018)
    m.box((0.5, 0.11, 0.16), (0, 0.86, 0.3), "stone_light", bevel=0.02)
    m.box((0.24, 0.26, 0.04), (0, 0.66, 0.3), "ash", bevel=0.004)
    m.box((0.42, 0.42, 0.34), (0, 0.21, 0.56), "stone", bevel=0.03)
    m.lathe([(0.02, 0.44), (0.12, 0.45), (0.165, 0.5), (0.18, 0.56), (0.2, 0.56), (0.205, 0.5), (0.17, 0.41)], 18, (0, 0, 0.56), mat="iron", caps=False, both=True)
    m.box((0.09, 0.02, 0.3), (0, 0.44, 0.86), "iron", (31, 0, 0), bevel=0.004)
    for s in (-1, 1):
        m.box((0.014, 0.045, 0.3), (s * 0.045, 0.455, 0.86), "iron", (31, 0, 0), bevel=0.003)
    # Изложницы на плахе.
    m.box((0.78, 0.2, 0.36), (0, 0.1, 1.12), "wood_dark", bevel=0.02)
    for k in range(3):
        x = (k - 1) * 0.24
        for s in (-1, 1):
            m.box((0.02, 0.08, 0.28), (x + s * 0.075, 0.24, 1.12), "iron", bevel=0.004)
            m.box((0.17, 0.08, 0.02), (x, 0.24, 1.12 + s * 0.13), "iron", bevel=0.004)
        m.box((0.15, 0.012, 0.26), (x, 0.206, 1.12), "ash", bevel=0)
    # Меха сбоку и куча угля.
    for y, tint in ((0.3, 0.9), (0.52, 1.05)):
        m.box((0.62, 0.035, 0.34), (-0.92, y, -0.1), "wood", (0, 0, 10 if y > 0.4 else 0), bevel=0.01, tint=tint)
    for k in range(4):
        m.box((0.55 - k * 0.02, 0.04, 0.3), (-0.91, 0.34 + k * 0.045, -0.1), "leather", (0, 0, k * 3), bevel=0.014, tint=0.8 + 0.1 * (k % 2))
    m.tube([(-0.62, 0.36, -0.1), (-0.5, 0.36, -0.1), (-0.4, 0.38, -0.1)], 0.035, "iron", 8)
    for x in (-1.15, -0.7):
        m.box((0.06, 0.28, 0.3), (x, 0.14, -0.1), "wood_dark", bevel=0.01)
    for _ in range(46):
        a, q = m.rng.uniform(0, TAU), m.rng.uniform(0, 1) ** 0.6
        s = m.rng.uniform(0.05, 0.1)
        m.box((s, s * 0.8, s), (0.88 + math.cos(a) * q * 0.28, 0.03 + (1 - q) * 0.22, -0.15 + math.sin(a) * q * 0.28), "ash", tuple(m.rng.uniform(0, 90, 3)),
              bevel=0.014, tint=m.rng.uniform(1.2, 2.2))
    m.shade(lambda p: np.clip(0.72 + p[..., 1] * 0.5, 0.72, 1.0))
    return m


@builder
def smelter_heap(name):
    m = Model(name, 44)
    for _ in range(26):
        a, q = m.rng.uniform(0, TAU), m.rng.uniform(0, 1) ** 0.5
        boulder(m, m.rng.uniform(0.035, 0.065), (math.cos(a) * q * 0.2, (1 - q) * 0.12, math.sin(a) * q * 0.2), ("stone_dark", "ash", "stone")[int(m.rng.integers(3))])
    return m


@builder
def cast_ingots(name):
    m = Model(name, 45)
    for k in range(3):
        m.part(f"Ingot{k}")
        m.box((0.13, 0.06, 0.24), ((k - 1) * 0.24, 0.245, 1.12), "steel", bevel=0.012, vary=0.04)
    return m


@builder
def ore_vein(name):
    m = Model(name, 46)
    for r, pos, sq, mat in ((0.95, (0, 0.35, -0.35), (1.25, 0.95, 0.8), "stone"), (0.62, (-0.95, 0.2, -0.1), (1, 0.85, 0.9), "stone_dark"), (0.58, (0.9, 0.15, -0.05), (1.1, 0.8, 0.9), "stone"),
                            (0.5, (0.25, 0.95, -0.55), (1, 0.8, 0.9), "stone_light"), (0.3, (-0.45, 0.1, 0.5), (1, 0.7, 1), "stone_dark"), (0.22, (0.75, 0.06, 0.6), (1.1, 0.7, 1), "stone"),
                            (0.16, (0.2, 0.05, 0.78), (1, 0.7, 1), "stone_light")):
        boulder(m, r, pos, mat, sq)
    # Щебень и тачка инструмента.
    for _ in range(30):
        boulder(m, m.rng.uniform(0.02, 0.055), (m.rand(1.2), 0.02, 0.75 + m.rand(0.35)), ("stone", "stone_dark")[int(m.rng.integers(2))])
    return m


@builder
def ore_chunks(name):
    m = Model(name, 47)
    spots = [(-0.5, 0.62, 0.3), (0.02, 0.55, 0.43), (0.42, 0.82, 0.18), (-0.15, 1.0, 0.18), (0.55, 0.38, 0.42)]
    for k, (x, y, z) in enumerate(spots):
        m.part(f"Chunk{k}")
        # Рыжая порода, из которой торчат грани металла.
        for j in range(15):
            mat = ("iron", "gold", "steel")[(k + j) % 3] if j > 7 else ("brick", "stone_dark")[j % 2]
            s = m.rng.uniform(0.07, 0.13) if j < 8 else m.rng.uniform(0.025, 0.05)
            d = 0.0 if j < 8 else 0.035
            m.box((s, s * m.rng.uniform(0.6, 1.0), s * 0.8), (x + m.rand(0.1), y + m.rand(0.08), z + d + m.rand(0.02)), mat, tuple(m.rng.uniform(0, 90, 3)),
                  bevel=s * 0.16, tint=m.rng.uniform(0.7, 1.15))
    return m


@builder
def pickaxe(name):
    """Кайло: конец рукояти в нуле, боёк наверху смотрит вперёд (-Z)."""
    m = Model(name, 48)
    m.tube([(0, 0, 0), (0, 0.3, 0.008), (0, 0.72, 0)], 0.017, "wood_light", 8)
    m.tube([(0, 0.62, -0.29), (0, 0.69, -0.15), (0, 0.71, 0), (0, 0.69, 0.15), (0, 0.63, 0.25)], 0.021, "iron", 7, flat=0.8)
    m.box((0.05, 0.07, 0.07), (0, 0.705, 0), "iron", bevel=0.01)
    return m


@builder
def graver(name):
    """Резец: остриё в нуле, грибок рукояти вверх и к мастеру."""
    m = Model(name, 49)
    with m.at((0, 0, 0), (38, 0, -24)):
        m.loft([[(x * k, y, z * k) for x, z in ((-1, -1), (1, -1), (1, 1), (-1, 1))] for y, k in ((0, 0.0004), (0.012, 0.0028), (0.075, 0.003))], "steel")
        m.lathe([(0.004, 0.07), (0.008, 0.075), (0.008, 0.083), (0.007, 0.09), (0.012, 0.105), (0.016, 0.122), (0.013, 0.136), (0.004, 0.141)], 12, mat="wood_light")
    return m


@builder
def shop_sign(name):
    """Большая вывеска над воротами кузницы."""
    m = Model(name, 50)
    planks(m, (2.3, 0.62, 0.05), (0, 0, 0), 4, "x", nail_axis="z")
    for s in (-1, 1):
        m.box((0.07, 0.72, 0.03), (s * 1.02, 0, 0.035), "iron", bevel=0.008)
        m.rivets([(s * 1.02, y, 0.052) for y in (-0.28, 0, 0.28)], 0.014)
        m.tube([(s * 1.02, 0.3, 0.05), (s * 1.28, 0.34, 0.05), (s * 1.34, 0.2, 0.05), (s * 1.24, 0.14, 0.05)], 0.014, "iron", 7)
    # Золочёная наковальня и молот поверх неё.
    outline = [(-0.34, 0.1), (0.2, 0.1), (0.38, 0.17), (0.38, 0.04), (0.18, 0.0), (0.1, -0.05), (0.1, -0.12), (0.22, -0.2), (-0.22, -0.2), (-0.1, -0.12), (-0.1, -0.05), (-0.2, 0.0)]
    m.extrude(outline, 0.03, "gold", pos=(0, -0.02, 0.05))
    with m.at((0, 0.1, 0.085), (0, 0, 32)):
        m.box((0.045, 0.4, 0.02), (0, 0.02, 0), "wood_light", bevel=0.006)
        m.box((0.2, 0.09, 0.035), (0, 0.19, 0), "steel", bevel=0.01)
    for s in (-1, 1):
        for k in range(5):
            m.ball(0.02, (s * 0.72 + math.cos(k * TAU / 5) * 0.08, math.sin(k * TAU / 5) * 0.08, 0.04), "gold", 7, 5)
        m.ball(0.035, (s * 0.72, 0, 0.045), "gold", 8, 5)
    return m


@builder
def second_forge(name):
    """Вторая жаровня и наковальня для подмастерья."""
    m = Model(name, 51)
    m.lathe([(0.16, 0), (0.2, 0.04), (0.14, 0.1), (0.13, 0.42), (0.3, 0.56), (0.33, 0.7), (0.3, 0.7), (0.26, 0.62), (0.05, 0.58)], 18, (0.55, 0, 0), mat="iron", caps=False, both=True)
    for _ in range(40):
        a, q = m.rng.uniform(0, TAU), m.rng.uniform(0, 1) ** 0.5
        s = m.rng.uniform(0.04, 0.07)
        m.box((s, s, s), (0.55 + math.cos(a) * q * 0.24, 0.65 + (1 - q) * 0.05, math.sin(a) * q * 0.24), "lamp_glow" if m.rng.uniform() < 0.3 else "ash",
              tuple(m.rng.uniform(0, 90, 3)), bevel=0.01, tint=1.4)
    m.lathe([(0.22, 0), (0.21, 0.44), (0.2, 0.46)], 14, (-0.35, 0, 0), mat="wood_dark", wobble=0.01)
    m.box((0.3, 0.06, 0.17), (-0.35, 0.49, 0), "iron", bevel=0.012)
    m.box((0.14, 0.1, 0.1), (-0.35, 0.56, 0), "iron", bevel=0.012)
    m.box((0.42, 0.09, 0.15), (-0.35, 0.645, 0), "iron", bevel=0.012)
    m.box((0.42, 0.014, 0.15), (-0.35, 0.695, 0), "steel", bevel=0.004)
    m.box((0.2, 0.02, 0.035), (-0.33, 0.713, 0), "steel", (0, 12, 0), bevel=0.004)
    return m


@builder
def vitrine(name):
    """Настенная витрина: бархат, кольца, цепь и нож."""
    m = Model(name, 52)
    m.box((0.98, 0.74, 0.04), (0, 0, 0), "wood_dark", bevel=0.008)
    for s in (-1, 1):
        m.box((0.06, 0.8, 0.13), (s * 0.48, 0, 0.05), "wood", bevel=0.01)
        m.box((1.02, 0.06, 0.14), (0, s * 0.38, 0.05), "wood", bevel=0.01)
        for t in (-1, 1):
            m.box((0.08, 0.08, 0.012), (s * 0.47, t * 0.37, 0.122), "gold", bevel=0.004)
    for y, mat in ((0.17, "cloth_red"), (-0.17, "cloth_blue")):
        m.box((0.88, 0.32, 0.025), (0, y, 0.032), mat, bevel=0.012)
    for k in range(5):
        a = (k - 2) * 0.16
        m.tube([(a + math.cos(t) * 0.026, 0.24 + math.sin(t) * 0.026, 0.055) for t in np.linspace(0, TAU, 17)], 0.005, ("gold", "steel")[k % 2], 7, caps=False)
    m.tube([(-0.3 + 0.6 * t, 0.15 - 0.09 * math.sin(math.pi * t), 0.052) for t in np.linspace(0, 1, 15)], 0.005, "gold", 6)
    m.ball(0.022, (0, 0.05, 0.056), "gold", 8, 5, (1, 1, 0.5))
    m.box((0.34, 0.03, 0.006), (-0.14, -0.1, 0.055), "steel", (0, 0, 8), bevel=0.002)
    m.box((0.12, 0.028, 0.02), (-0.37, -0.132, 0.058), "leather", (0, 0, 8), bevel=0.008)
    for x in (0.16, 0.3):
        m.tube([(x + math.cos(t) * 0.052, -0.2 + math.sin(t) * 0.052, 0.056) for t in np.linspace(0, TAU, 19)], 0.009, "steel" if x < 0.2 else "gold", 8, caps=False)
    return m


@builder
def cup(name):
    """Кубок ярмарки."""
    m = Model(name, 53)
    m.lathe([(0.045, 0), (0.046, 0.012), (0.03, 0.02), (0.012, 0.035), (0.01, 0.06), (0.018, 0.068), (0.012, 0.076), (0.035, 0.092), (0.052, 0.12), (0.056, 0.16), (0.06, 0.185),
             (0.056, 0.185), (0.048, 0.13), (0.01, 0.1)], 18, mat="gold", caps=False, both=True)
    for s in (-1, 1):
        m.tube([(s * 0.054, 0.165, 0), (s * 0.088, 0.17, 0), (s * 0.09, 0.13, 0), (s * 0.05, 0.11, 0)], 0.006, "gold", 7)
    return m


@builder
def cup_shelf(name):
    m = Model(name, 54)
    m.box((1.1, 0.035, 0.2), (0, 0, 0.1), "wood", bevel=0.008)
    for x in (-0.42, 0.42):
        m.box((0.035, 0.16, 0.035), (x, -0.09, 0.03), "wood_dark", bevel=0.006)
        m.tube([(x, -0.15, 0.04), (x, -0.06, 0.15)], 0.014, "wood_dark", 6)
    return m


@builder
def court_banner(name):
    """Знамя придворного кузнеца: синее полотно с золотой короной."""
    m = Model(name, 55)
    m.tube([(-0.42, 0, 0.05), (0.42, 0, 0.05)], 0.018, "wood_dark", 8)
    for s in (-1, 1):
        m.ball(0.035, (s * 0.43, 0, 0.05), "gold", 8, 6)
        m.box((0.03, 0.05, 0.07), (s * 0.3, 0, 0.02), "iron", bevel=0.005)

    def cloth(u, v):
        fall = -v * (1.3 - 0.22 * abs(2 * u - 1))
        return ((u - 0.5) * 0.74, fall - 0.01, 0.055 + 0.02 * math.sin(u * 14) * v)
    rows = [[cloth(u, v) for u in np.linspace(0, 1, 19)] for v in np.linspace(0, 1, 13)]
    for a, b in zip(rows, rows[1:]):
        for k in range(18):
            quad = [a[k], b[k], b[k + 1], a[k + 1]]
            m.add(np.array([[quad[0], quad[1], quad[2]], [quad[0], quad[2], quad[3]]]), "cloth_blue", closed=False, both=True)
    with m.at((0, -0.52, 0.085)):
        m.extrude([(-0.17, -0.09), (0.17, -0.09), (0.2, 0.12), (0.1, 0.0), (0, 0.17), (-0.1, 0.0), (-0.2, 0.12)], 0.012, "gold")
        m.box((0.36, 0.03, 0.016), (0, -0.11, 0), "gold", bevel=0.004)
    return m
