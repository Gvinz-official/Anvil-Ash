"""Станции кузницы, инструменты и мелочь."""
import math

import numpy as np

from modelkit import Model, TAU, ellipse, euler, vec

BUILDERS = {}


def builder(fn):
    BUILDERS[fn.__name__] = fn
    return fn


# --- Общие детали ---------------------------------------------------------

def nails(m, points, axis="y", r=0.007):
    m.rivets(points, r, "iron", axis)


def planks(m, size, pos, count, along="x", mats=("wood", "wood_light"), gap=0.004, nail_axis=None, bevel=0.007):
    """Щит из досок: size — общий габарит, доски идут вдоль along."""
    size, pos = np.array(size, float), np.array(pos, float)
    axis = "xyz".index(along)
    across = max((i for i in range(3) if i != axis), key=lambda i: size[i])
    thin = 3 - axis - across
    width = size[across] / count
    for i in range(count):
        board, place = size.copy(), pos.copy()
        board[across] = width - gap
        board[thin] += m.rand(0.003)
        place[across] += -size[across] / 2 + (i + 0.5) * width
        m.box(board, place, mats[i % len(mats)], bevel=bevel, vary=0.12)
        if nail_axis:
            for end in (-1, 1):
                p = place.copy()
                p[axis] += end * (size[axis] / 2 - 0.05)
                p[thin] += (1 if "-" not in nail_axis else -1) * board[thin] / 2
                nails(m, [p], nail_axis)


def stump(m, r_bottom, r_top, height, n=16):
    """Чурбак: кора с трещинами, годовые кольца на срезе."""
    wobble = 1 + m.rng.uniform(-0.03, 0.03, n)
    rings = [
        ellipse(r, r, y, n) * np.stack([wobble, np.ones(n), wobble], 1)
        for r, y in ((r_bottom * 1.06, 0), (r_bottom, height * 0.12), (r_top * 1.02, height * 0.6), (r_top, height - 0.012), (r_top - 0.014, height))
    ]
    m.loft(rings, "wood", tint=0.8, caps=False, vary=0.16)
    inner = r_top - 0.014
    radii = np.linspace(inner, 0, 7)
    for i in range(6):
        pair = [ellipse(r, r, height, n) * np.stack([wobble, np.ones(n), wobble], 1) for r in radii[i:i + 2]]
        m.loft(pair, "wood_light", tint=(1.0, 0.84)[i % 2], caps=False, vary=0.05)
    for _ in range(3):
        a = m.rng.uniform(0, TAU)
        m.box((inner * 0.7, 0.002, 0.006), (math.cos(a) * inner * 0.55, height + 0.0005, math.sin(a) * inner * 0.55), "wood_dark",
              (0, -math.degrees(a), 0), bevel=0)


def hoop(m, r_low, r_high, y, height=0.05, n=16, thick=0.01, mat="iron", rivets=2, phase=0.4):
    """Кованый обруч с нахлёстом и заклёпками."""
    b = 0.006
    m.lathe([(r_low - 0.01, y - height / 2), (r_low + thick - 0.004, y - height / 2), (r_low + thick, y - height / 2 + b),
             (r_high + thick, y + height / 2 - b), (r_high + thick - 0.004, y + height / 2), (r_high - 0.01, y + height / 2)],
            n, mat=mat, caps=False, ring_tints=[0.8, 1.1, 1.0, 1.0, 1.3, 1.1], vary=0.08)
    for i in range(rivets):
        a = phase + i * 0.14
        with m.at((0, y, 0), (0, -math.degrees(a) + 90, 0)):
            m.rivets([(0, 0, (r_low + r_high) / 2 + thick - 0.004)], 0.011)


def crate(m, size, pos, rot=(0, 0, 0), mat="wood_light", open_top=False):
    """Ящик из реек с угловыми планками."""
    w, h, d = size
    with m.at(pos, rot):
        m.box((w - 0.05, h - 0.03, d - 0.05), (0, -0.006 if open_top else 0, 0), "wood_dark", bevel=0, tint=0.55)
        slats = max(2, round(h / 0.13))
        for i in range(slats):
            y = -h / 2 + (i + 0.5) * h / slats
            for side in (-1, 1):
                m.box((w, h / slats - 0.012, 0.022), (0, y, side * (d / 2 - 0.013)), mat, bevel=0.005, vary=0.14)
                m.box((0.022, h / slats - 0.012, d - 0.03), (side * (w / 2 - 0.013), y, 0), mat, bevel=0.005, vary=0.14)
        for x in (-1, 1):
            for z in (-1, 1):
                m.box((0.05, h + 0.006, 0.018), (x * (w / 2 - 0.028), 0, z * (d / 2 + 0.006)), "wood", bevel=0.005)
                nails(m, [(x * (w / 2 - 0.028), y, z * (d / 2 + 0.014)) for y in (-h * 0.32, h * 0.32)], "z" if z > 0 else "-z", 0.006)
        if not open_top:
            count = max(3, round(d / 0.12))
            planks(m, (w, 0.02, d), (0, h / 2, 0), count, "x", (mat,))


def pot(m, r, h, pos, mat="brick", handles=True):
    m.lathe([(r * 0.62, 0), (r * 0.95, h * 0.22), (r, h * 0.48), (r * 0.82, h * 0.74), (r * 0.58, h * 0.88), (r * 0.72, h), (r * 0.6, h),
             (r * 0.45, h * 0.86)], 14, pos, mat=mat, caps=False, both=False, vary=0.05, ring_tints=[0.8, 0.9, 1, 1.05, 0.95, 1.25, 0.8, 0.35])
    m.lathe([(r * 0.86, h * 0.68), (r * 0.9, h * 0.71), (r * 0.84, h * 0.74)], 14, pos, mat=mat, caps=False, tint=0.7)
    if handles:
        for s in (-1, 1):
            path = [(s * r * 0.6, h * 0.86, 0), (s * r * 1.05, h * 0.84, 0), (s * r * 1.12, h * 0.68, 0), (s * r * 0.94, h * 0.56, 0)]
            m.tube(np.array(path) + pos, r * 0.09, mat)


def bucket(m, r, h, pos, staves=11):
    with m.at(pos):
        barrel_staves(m, [(r * 0.8, 0), (r, h)], staves, 0.016)
        m.cylinder(r * 0.82, 0.012, (0, 0.03, 0), mat="wood_dark", n=staves, tint=0.7)
        for y in (0.2, 0.75):
            k = r * (0.8 + 0.2 * y)
            hoop(m, k, k, h * y, 0.018, staves * 2, 0.004, rivets=1)
        path = [(math.cos(a) * r, h * 0.92 + math.sin(a) * r * 0.75, 0) for a in np.linspace(0, math.pi, 9)]
        m.tube(path, 0.005, "iron", 5)


def barrel_staves(m, profile, count, thick, mats=("wood", "wood", "wood_dark"), tint=1.0):
    """Клёпки бочки: каждая со своим оттенком и фаской по щели."""
    step = TAU / count
    for i in range(count):
        a, half = i * step, step / 2 * 0.94
        rings = []
        for r, y in profile:
            rings.append([
                (math.cos(t) * q, y, math.sin(t) * q)
                for t, q in ((a - half, r - thick), (a - half, r - 0.005), (a - half * 0.8, r), (a + half * 0.8, r), (a + half, r - 0.005), (a + half, r - thick))
            ])
        m.loft(rings, mats[m.rng.integers(len(mats))], tint=tint * (1 + m.rand(0.13)), vary=0.03)


def horseshoe(m, pos, rot=(0, 0, 0), size=0.07, mat="iron"):
    path = [(math.sin(a) * size, -math.cos(a) * size * 1.1, 0) for a in np.linspace(-2.5, 2.5, 13)]
    with m.at(pos, rot):
        m.tube(path, [0.008] + [0.013] * 11 + [0.008], mat, 4, flat=0.5, tint=1.2)


# --- Инструменты ----------------------------------------------------------

def hammer_shape(m, head="cross", handle=0.36, scale=1.0, head_mat="iron"):
    """Молот: боёк вдоль Z, рукоять вдоль +X."""
    with m.at(scale=scale):
        k = 0.0275
        cut = 0.011

        def section(half, z, y=0.0, c=cut):
            c = min(c, half * 0.6)
            return [(x, 0.028 + y + yy, z) for x, yy in (
                (-half, -half + c), (-half + c, -half), (half - c, -half), (half, -half + c),
                (half, half - c), (half - c, half), (-half + c, half), (-half, half - c))]

        rings = [section(k * 0.86, -0.066), section(k * 1.04, -0.06), section(k * 1.04, -0.047), section(k * 0.82, -0.036),
                 section(k * 0.86, -0.024), section(k * 1.08, -0.018), section(k * 1.08, 0.018), section(k * 0.86, 0.024)]
        tones = [1.7, 1.6, 1.1, 0.85, 0.95, 1.15, 1.1, 0.95]
        if head == "cross":
            def peen(hx, hy, z):
                c = min(hx, hy) * 0.4
                return [(x, 0.028 + y, z) for x, y in ((-hx, -hy + c), (-hx + c, -hy), (hx - c, -hy), (hx, -hy + c),
                                                      (hx, hy - c), (hx - c, hy), (-hx + c, hy), (-hx, hy - c))]
            rings += [peen(k * 0.95, k * 0.8, 0.034), peen(k * 1.0, k * 0.42, 0.054), peen(k * 0.96, k * 0.2, 0.064)]
            tones += [0.95, 1.1, 1.7]
        elif head == "ball":
            rings += [section(k * 0.7, 0.032), section(k * 0.95, 0.042, c=0.018), section(k * 0.85, 0.056, c=0.02), section(k * 0.4, 0.066)]
            tones += [0.9, 1.1, 1.4, 1.7]
        else:
            rings += [section(k * 0.82, 0.036), section(k * 1.04, 0.047), section(k * 1.04, 0.06), section(k * 0.86, 0.066)]
            tones += [0.85, 1.1, 1.6, 1.7]
        m.loft(rings, head_mat, tint=1.05, ring_tints=tones, vary=0.05)
        # Рукоять проходит насквозь, расклинена и утолщается к концу.
        xs = [-0.036, -0.03, 0.03, 0.07, handle * 0.45, handle * 0.75, handle * 0.93, handle, handle + 0.008]
        ry = [0.010, 0.012, 0.012, 0.0105, 0.0115, 0.0135, 0.0155, 0.014, 0.008]
        grip = [[(x, 0.029 + math.sin(t) * r * 1.25, math.cos(t) * r) for t in np.arange(8) / 8 * TAU] for x, r in zip(xs, ry)]
        m.loft(grip, "wood_light", ring_tints=[0.8, 1, 1, 1.05, 1.0, 0.9, 0.85, 0.95, 0.9], vary=0.06)
        m.box((0.004, 0.018, 0.004), (-0.036, 0.029, 0), "steel", bevel=0)
        for x in (handle * 0.78, handle * 0.84, handle * 0.9):
            m.lathe([(0.0165, -0.004), (0.0178, 0), (0.0165, 0.004)], 8, (x, 0.029, 0), (0, 0, 90), "leather", caps=False)


@builder
def hammer(name):
    m = Model(name)
    hammer_shape(m)
    return m


def tongs_shape(m, open_angle=0.0):
    for s in (-1, 1):
        # Губка с желобком, шарнир, длинная ручка с загнутым концом.
        m.tube([(s * 0.012, 0, -0.02), (s * 0.022, 0, 0.03), (s * 0.034, 0, 0.09), (s * 0.02, 0, 0.145), (-s * 0.004, s * 0.006, 0.18)],
               [0.009, 0.0105, 0.011, 0.012, 0.015], "iron", 6, tint=1.05)
        m.box((0.01, 0.022, 0.05), (s * 0.014, 0, 0.0), "steel", (0, s * 10, 0), bevel=0.003, tint=0.85)
        m.tube([(-s * 0.004, s * 0.006, 0.18), (-s * 0.018, 0, 0.23), (-s * 0.03, -0.018, 0.4), (-s * 0.036, -0.045, 0.62),
                (-s * 0.034, -0.053, 0.69), (-s * 0.05, -0.056, 0.71)], [0.014, 0.010, 0.0085, 0.0085, 0.009, 0.007], "iron", 6)
    m.cylinder(0.017, 0.036, (0, 0, 0.18), mat="steel", n=8)
    m.ball(0.012, (0, 0.018, 0.18), "steel", 8, 4, (1, 0.6, 1), tint=1.2)


@builder
def tongs(name):
    m = Model(name)
    tongs_shape(m)
    return m


# --- Наковальня -----------------------------------------------------------

@builder
def anvil(name):
    m = Model(name, 3)
    stump(m, 0.31, 0.275, 0.42, 18)
    hoop(m, 0.287, 0.284, 0.33, 0.05, 18)
    hoop(m, 0.306, 0.3, 0.09, 0.05, 18, phase=2.2)

    def slab(hx, hz, y, cut=0.03, x=0.02):
        return [(x + a, y, b) for a, b in ((-hx, -hz + cut), (-hx + cut, -hz), (hx - cut, -hz), (hx, -hz + cut),
                                          (hx, hz - cut), (hx - cut, hz), (-hx + cut, hz), (-hx, hz - cut))]

    # Лапы, перехват и плечи одним плавным обводом.
    steps = [(0.262, 0.138, 0.42), (0.262, 0.138, 0.452), (0.248, 0.13, 0.466), (0.21, 0.113, 0.492), (0.168, 0.092, 0.524), (0.142, 0.078, 0.56),
             (0.132, 0.072, 0.6), (0.14, 0.074, 0.632), (0.172, 0.083, 0.658), (0.228, 0.1, 0.682), (0.296, 0.12, 0.704), (0.32, 0.128, 0.722),
             (0.322, 0.129, 0.782), (0.314, 0.122, 0.79)]
    m.loft([slab(hx, hz, y) for hx, hz, y in steps], "iron",
           ring_tints=[0.8, 0.95, 1.3, 0.95, 0.9, 0.88, 0.9, 0.9, 0.92, 0.95, 1.0, 1.1, 1.1, 1.3], vary=0.05)
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.box((0.09, 0.034, 0.06), (0.02 + sx * 0.235, 0.437, sz * 0.125), "iron", bevel=0.01)
            # Скобы держат лапы на чурбаке.
            m.tube([(0.02 + sx * 0.22, 0.4, sz * 0.17), (0.02 + sx * 0.22, 0.462, sz * 0.15), (0.02 + sx * 0.22, 0.458, sz * 0.115)], 0.009, "steel", 5, tint=0.8)
    # Лицо: полированная сталь, слегка сбитая по краям.
    m.box((0.64, 0.02, 0.252), (0.02, 0.79, 0), "steel", bevel=0.007, tint=1.12, wear=1.3, vary=0)
    m.box((0.034, 0.001, 0.034), (0.285, 0.8003, -0.05), "ash", bevel=0)
    m.cylinder(0.01, 0.001, (0.285, 0.8003, 0.045), mat="ash", n=8, bevel=0)
    # Ступенька и рог.
    m.box((0.085, 0.07, 0.2), (-0.325, 0.738, 0), "iron", bevel=0.01, tint=1.05)
    rings, tones = [], []
    for i, t in enumerate(np.linspace(0, 1, 10)):
        r = 0.098 * math.sqrt(max(1 - t ** 1.7, 0)) * (1 - 0.15 * t) + 0.004
        x, y = -0.35 - 0.29 * t, 0.779 - r + 0.006 * t ** 2
        rings.append([(x, y + math.sin(a) * r, math.cos(a) * r * 1.02) for a in np.arange(14) / 14 * TAU])
        tones.append(1.05 + 0.35 * t)
    m.loft(rings, "iron", ring_tints=tones, vary=0.05)
    # Хвост сходит на нет снизу.
    m.loft([[(x, y, z) for y, z in ((lo, -hz), (0.785, -hz), (0.785, hz), (lo, hz))]
            for x, lo, hz in ((0.33, 0.7, 0.125), (0.4, 0.735, 0.118), (0.445, 0.76, 0.105), (0.452, 0.768, 0.098))], "iron", tint=1.05)
    m.box((0.12, 0.014, 0.21), (0.395, 0.789, 0), "steel", bevel=0.006, tint=1.05, vary=0)
    # Клеймо на боку и инструмент на ремешке.
    for z in (0.0745,):
        m.box((0.05, 0.008, 0.004), (0.02, 0.615, z), "steel", bevel=0.001, tint=0.8)
        m.box((0.022, 0.018, 0.004), (0.02, 0.603, z), "steel", bevel=0.001, tint=0.8)
    a = 1.15
    with m.at((math.cos(a) * 0.297, 0.21, math.sin(a) * 0.297), (0, 90 - math.degrees(a), 0)):
        m.box((0.17, 0.028, 0.012), (0, 0.04, 0.008), "leather", bevel=0.004)
        m.rivets([(-0.075, 0.04, 0.014), (0, 0.04, 0.014), (0.075, 0.04, 0.014)], 0.006)
        for x, mat in ((-0.04, "steel"), (0.036, "iron")):
            m.lathe([(0.004, -0.09), (0.008, -0.07), (0.009, 0.05), (0.013, 0.07), (0.012, 0.085)], 6, (x, 0.03, 0.02), mat=mat, tint=1.1)
    m.shade(lambda p: np.clip(0.72 + p[..., 1] * 1.6, 0.72, 1.0))
    return m


# --- Горн -----------------------------------------------------------------

def brick_ring(m, half_x, half_z, y, height, length, mat, center_z, shift, depth=0.05, mats=None):
    """Венец кирпичей по прямоугольнику."""
    for side in range(4):
        along, other = (half_x, half_z) if side % 2 == 0 else (half_z, half_x)
        count = max(1, round(2 * along / length))
        width = 2 * along / count
        for i in range(count):
            u = -along + (i + 0.5) * width + (width * 0.25 if shift else -width * 0.25) * (1 if 0 < i < count - 1 else 0)
            with m.at((0, y, center_z), (0, side * 90, 0)):
                m.box((width - 0.008, height - 0.008, depth), (u, 0, other - depth / 2 + m.rand(0.004)),
                      mats[m.rng.integers(len(mats))] if mats else mat, bevel=0.007, vary=0.16)


@builder
def forge(name):
    m = Model(name, 7)
    m.box((1.53, 0.84, 1.13), (0, 0.42, 0), "stone_dark", bevel=0, tint=0.55, vary=0)

    def pit(u, v):
        return abs(u) < 0.36 and v < 0.24

    stones = ("stone", "stone_light", "stone", "stone_dark", "brick")
    with m.at((0, 0.42, 0.565)):
        m.relief(1.56, 0.84, 0.14, 0.27, stones, 0.028, skip=pit)
    for side in (-1, 1):
        with m.at((side * 0.765, 0.42, 0), (0, side * 90, 0)):
            m.relief(1.16, 0.84, 0.14, 0.27, stones, 0.028)
    # Поддувало: тёмный зев, угольки и свод из клинчатых камней.
    m.box((0.5, 0.46, 0.01), (0, 0.25, 0.566), "ash", bevel=0, tint=0.6)
    for x in (-0.31, 0.31):
        for i, y in enumerate((0.07, 0.2, 0.31)):
            m.box((0.12, 0.125, 0.09), (x, y, 0.575), "stone_light", bevel=0.012, vary=0.12)
    for a in np.linspace(12, 168, 7):
        t = math.radians(a)
        m.box((0.118, 0.105, 0.1), (math.cos(t) * 0.31, 0.33 + math.sin(t) * 0.27, 0.58), "stone_light", (0, 0, a), bevel=0.012, vary=0.12)
    for _ in range(16):
        s = m.rng.uniform(0.02, 0.045)
        glow = m.rng.random() < 0.3
        m.box((s, s * 0.7, s), (m.rand(0.2), 0.02 + m.rng.uniform(0, 0.05), 0.59 + m.rng.uniform(0, 0.05)), "lamp_glow" if glow else "ash",
              tuple(m.rng.uniform(0, 90, 3)), bevel=0.006, tint=0.7 if glow else 1.6)
    # Каменная кромка очага.
    for side, (length, z) in enumerate(((1.64, 0.49), (1.64, -0.49))):
        for i in range(6):
            m.box((length / 6 - 0.008, 0.21, 0.235), (-length / 2 + (i + 0.5) * length / 6, 0.942, z), ("stone", "stone_light")[(i + side) % 2],
                  bevel=0.018, vary=0.13, jitter=0.004)
    for x in (-0.69, 0.69):
        for i in range(3):
            m.box((0.255, 0.21, 0.245), (x, 0.942, -0.25 + i * 0.25), ("stone_light", "stone")[i % 2], bevel=0.018, vary=0.13, jitter=0.004)
    m.box((1.12, 0.02, 0.74), (0, 0.97, 0), "ash", bevel=0)
    for _ in range(46):
        s = m.rng.uniform(0.03, 0.065)
        u, w = m.rand(0.54), m.rand(0.35)
        if max(abs(u) / 0.54, abs(w) / 0.35) < 0.72:
            continue
        m.box((s, s * 0.7, s * 0.9), (u, 0.995 + m.rng.uniform(0, 0.03), w), "ash", tuple(m.rng.uniform(0, 90, 3)), bevel=0.01, tint=m.rng.uniform(1.2, 2.0))
    # Столбы держат вытяжку.
    for x in (-0.68, 0.68):
        for i in range(7):
            m.box((0.18 + m.rand(0.008), 0.143, 0.18 + m.rand(0.008)), (x, 1.12 + i * 0.147, -0.46), ("stone", "stone_light", "stone_dark")[m.rng.integers(3)],
                  bevel=0.014, vary=0.1)
    # Закопчённая задняя стенка за огнём.
    with m.at((0, 1.56, -0.5)):
        m.relief(1.2, 1.0, 0.1, 0.21, ("brick",), 0.025, tint=0.45)
    m.box((1.2, 1.0, 0.03), (0, 1.56, -0.515), "stone_dark", bevel=0, tint=0.5)
    # Железный пояс и ступенчатый кирпичный шатёр.
    for x, z, size in ((0, 0.8, (1.68, 0.09, 0.05)), (0, -0.8, (1.68, 0.09, 0.05)), (0.815, 0, (0.05, 0.09, 1.6)), (-0.815, 0, (0.05, 0.09, 1.6))):
        m.box(size, (x, 2.07, z - 0.08), "iron", bevel=0.01, tint=1.1)
    m.rivets([(x, 2.07, 0.746) for x in np.linspace(-0.75, 0.75, 9)], 0.014)
    for s, axis in ((-1, "-x"), (1, "x")):
        m.rivets([(s * 0.841, 2.07, z) for z in np.linspace(-0.8, 0.62, 8)], 0.014, axis=axis)
    m.lathe([(1.08, 2.05), (0.34, 2.82)], 4, (0, 0, -0.08), mat="stone_dark", phase=math.pi / 4, tint=0.35, caps=False, both=True)
    courses = 10
    for i in range(courses):
        half = 0.79 - (0.79 - 0.28) * i / (courses - 1)
        brick_ring(m, half, half, 2.155 + i * 0.075, 0.075, 0.2, "brick", -0.08, i % 2, 0.07)
    m.box((0.46, 3.0, 0.46), (0, 4.35, -0.08), "stone_dark", bevel=0, tint=0.5)
    for i in range(21):
        brick_ring(m, 0.26, 0.26, 2.96 + i * 0.138, 0.138, 0.26, "brick", -0.08, i % 2, 0.05)
    brick_ring(m, 0.31, 0.31, 5.86, 0.12, 0.2, "stone_dark", -0.08, 0, 0.12)
    # Кочерга, совок и щётка на перекладине справа.
    m.tube([(0.9, 1.0, -0.42), (0.9, 1.0, 0.42)], 0.011, "iron")
    for z in (-0.38, 0.38):
        m.tube([(0.8, 1.0, z), (0.9, 1.0, z)], 0.012, "iron")
    for z, kind in ((-0.24, 0), (0.0, 1), (0.22, 2)):
        m.tube([(0.925, 0.96, z), (0.93, 1.02, z), (0.905, 1.03, z)], 0.006, "iron", 5)
        m.tube([(0.925, 0.96, z), (0.925, 0.42, z)], 0.0085, "iron", 6)
        if kind == 0:
            m.tube([(0.925, 0.42, z), (0.925, 0.39, z + 0.012), (0.925, 0.4, z + 0.06)], [0.0085, 0.009, 0.005], "iron", 6)
        elif kind == 1:
            m.box((0.012, 0.16, 0.12), (0.925, 0.35, z), "iron", bevel=0.004, tint=1.15, taper=(1, 0.75))
            for s in (-1, 1):
                m.box((0.03, 0.15, 0.008), (0.935, 0.35, z + s * 0.055), "iron", bevel=0.002)
        else:
            m.box((0.04, 0.04, 0.12), (0.925, 0.41, z), "wood", bevel=0.008)
            for i in range(9):
                m.lathe([(0.012, -0.1), (0.007, 0)], 5, (0.925 + m.rand(0.008), 0.395, z - 0.05 + i * 0.0125), mat="straw", vary=0.2)
    m.shade(lambda p: np.clip(0.75 + p[..., 1] * 0.8, 0.75, 1.0) * np.where(p[..., 1] > 2.0, np.clip(1.15 - (p[..., 1] - 2.0) * 0.1, 0.8, 1), 1))
    m.part("Shadow")
    m.box((1.6, 1.0, 1.15), (0, 0.5, 0), "ash", bevel=0)
    m.box((1.4, 0.9, 0.12), (0, 1.45, -0.48), "ash", bevel=0)
    for x in (-0.68, 0.68):
        m.box((0.2, 0.9, 0.2), (x, 1.45, 0.42), "ash", bevel=0)
    m.box((0.8, 4.4, 0.8), (0, 4.1, 0), "ash", bevel=0)
    return m


def _coal_height(x, z):
    """Груда: ложбина под заготовку посередине, валики по сторонам, к камням угли осыпаются."""
    side = np.clip((np.abs(z) - 0.06) / 0.11, 0, 1)
    rim = np.minimum((0.57 - np.abs(x)) / 0.13, (0.385 - np.abs(z)) / 0.1).clip(0, 1)
    ends = np.clip((np.abs(x) - 0.3) / 0.14, 0, 1)
    bumps = 0.012 * np.sin(x * 17 + 2 * np.sin(z * 13)) * np.sin(z * 21 + 1.5)
    return 0.99 + 0.038 * rim + 0.045 * np.maximum(side, ends) ** 1.5 * rim + bumps * rim


@builder
def forge_coals(name):
    """Отдельные куски угля. В развёртке лежит не текстура, а номер куска и высота точки на нём — для coals.gdshader."""
    m = Model(name, 9)
    # Жар под кусками: сплошное дно, видное только в щелях.
    u, w = np.meshgrid(np.linspace(-0.575, 0.575, 47), np.linspace(-0.385, 0.385, 31))
    p = np.stack([u, np.maximum(_coal_height(u, w) - 0.042, 0.982), w], -1)
    quad = np.concatenate([np.stack([p[:-1, :-1], p[1:, 1:], p[:-1, 1:]], 2), np.stack([p[:-1, :-1], p[1:, :-1], p[1:, 1:]], 2)]).reshape(-1, 3, 3)
    m.add(quad, "ash", closed=False, uv=np.full((len(quad), 3, 2), (0.5, 0.0)))
    ball = _round_cube(4)
    for step, sink, low, high in ((0.043, 0.014, 0.029, 0.038), (0.058, -0.002, 0.021, 0.042)):
        for x0 in np.arange(-0.54, 0.541, step):
            for z0 in np.arange(-0.35, 0.351, step):
                x, z = x0 + m.rand(step * 0.42), z0 + m.rand(step * 0.42)
                if sink < 0 and (m.rng.random() < 0.18 or (abs(z) < 0.055 and abs(x) < 0.34)):
                    continue
                size = m.rng.uniform(low, high)
                # Сколы: несколько плоскостей срезают ком.
                q = ball.copy()
                for _ in range(9):
                    d = m.rng.normal(size=3)
                    d /= np.linalg.norm(d)
                    over = np.maximum(q @ d - m.rng.uniform(0.52, 0.86), 0)
                    q = q - over[..., None] * d
                q = q * (m.rng.uniform(0.85, 1.25), m.rng.uniform(0.62, 0.9), m.rng.uniform(0.8, 1.15))
                turn = euler(*m.rng.uniform(0, 360, 3))
                q = q @ turn.T * size
                top = (q[..., 1] - q[..., 1].min()) / np.ptp(q[..., 1])
                uv = np.stack([np.full(top.shape, m.rng.random()), top], -1)
                m.add(q + vec(x, _coal_height(x, z) - sink, z), "ash", uv=uv)
    return m


def _round_cube(n):
    """Шар из граней куба: треугольники почти одинаковые."""
    t = np.linspace(-1, 1, n + 1)
    u, v = np.meshgrid(t, t)
    faces = []
    for axis in range(3):
        for s in (-1, 1):
            p = np.insert(np.stack([u, v], -1), axis, s, -1)
            quad = np.concatenate([np.stack([p[:-1, :-1], p[:-1, 1:], p[1:, 1:]], 2), np.stack([p[:-1, :-1], p[1:, 1:], p[1:, :-1]], 2)]).reshape(-1, 3, 3)
            out = np.einsum("ij,ij->i", np.cross(quad[:, 1] - quad[:, 0], quad[:, 2] - quad[:, 0]), quad.mean(1))
            quad[out < 0] = quad[out < 0][:, ::-1]
            faces.append(quad)
    p = np.concatenate(faces)
    return p / np.linalg.norm(p, axis=-1, keepdims=True)


def teardrop(length, width, n=16, tail=0.05):
    """Контур мехов в плоскости XZ: острый нос на +X."""
    points = []
    for i in range(n):
        t = i / n * TAU
        x = math.cos(t)
        spread = tail + (1 - tail) * (0.5 - 0.5 * x) ** 0.55 if x > -0.2 else 1.0
        points.append((x * length / 2, math.sin(t) * width / 2 * (spread if abs(math.sin(t)) > 0.01 else 1)))
    return points


def _bellows_board(m, x):
    outline = teardrop(0.7, 0.46)
    b = 0.006
    rings = [[(px * k + x, y, pz * k) for px, pz in outline] for y, k in ((-0.02, 0.97), (-0.02 + b, 1), (0.02 - b, 1), (0.02, 0.97))]
    m.loft(rings, "wood", ring_tints=[0.85, 1.2, 1.2, 1.0], vary=0.04)
    for px, pz in outline[::2]:
        m.rivets([(px * 0.93 + x, 0.02, pz * 0.9)], 0.008, "gold", "y", 1.0)


@builder
def bellows_top(name):
    """Верхняя доска с ручкой; ось качания в начале координат."""
    m = Model(name, 2)
    _bellows_board(m, -0.33)
    m.box((0.46, 0.022, 0.06), (-0.34, 0.03, 0), "wood_dark", bevel=0.006)
    m.lathe([(0.014, -0.17), (0.018, -0.12), (0.015, 0), (0.02, 0.1), (0.017, 0.15)], 8, (-0.78, 0, 0), (0, 0, 90), "wood_dark")
    m.tube([(-0.9, 0.0, 0), (-0.9, -0.06, 0.0), (-0.9, -0.16, 0.004)], 0.007, "straw", 5)
    m.ball(0.018, (-0.9, -0.17, 0), "straw", 6, 4)
    return m


@builder
def bellows_leather(name):
    """Гармошка мехов; высота 0.24, середина в начале координат."""
    m = Model(name, 2)
    outline = np.array(teardrop(0.64, 0.42))
    rings, tones = [], []
    folds = 5
    for i in range(folds * 2 + 1):
        k = 1.0 if i % 2 == 0 else 0.9
        rings.append([(x * k - 0.0, -0.12 + 0.24 * i / (folds * 2), z * k) for x, z in outline])
        tones.append(1.25 if i % 2 == 0 else 0.7)
    m.loft(rings, "leather", ring_tints=tones, vary=0.06)
    return m


@builder
def bellows_base(name):
    m = Model(name, 2)
    _bellows_board(m, 0)
    for x in (-0.25, 0.22):
        for z in (-0.17, 0.17):
            m.box((0.055, 0.62, 0.055), (x, -0.31, z), "wood_dark", bevel=0.008, taper=(0.95, 0.95))
        m.box((0.04, 0.04, 0.34), (x, -0.42, 0), "wood_dark", bevel=0.006)
    m.box((0.5, 0.04, 0.035), (-0.015, -0.42, 0), "wood", bevel=0.006)
    m.lathe([(0.075, -0.13), (0.08, -0.11), (0.06, -0.08), (0.045, 0.02), (0.034, 0.14), (0.04, 0.15), (0.04, 0.17), (0.028, 0.17)], 10,
            (0.44, 0.06, 0), (0, 0, -78), "iron")
    return m


# --- Бочка для закалки ----------------------------------------------------

@builder
def quench_barrel(name):
    m = Model(name, 11)
    profile = [(0.335, 0), (0.365, 0.2), (0.392, 0.45), (0.4, 0.68), (0.396, 0.885), (0.388, 0.9)]
    barrel_staves(m, profile, 16, 0.03)
    m.lathe([(0.33, 0.02), (0.36, 0.45), (0.366, 0.88)], 16, mat="wood_dark", caps=False, both=True, tint=0.45)
    hoop(m, 0.352, 0.36, 0.13, 0.05, 32)
    hoop(m, 0.383, 0.388, 0.38, 0.045, 32, phase=2.0)
    hoop(m, 0.398, 0.396, 0.8, 0.05, 32, phase=1.2)
    # Ковш висит на краю.
    m.tube([(0.0, 0.93, 0.36), (0.0, 0.93, 0.415), (0.0, 0.88, 0.43), (0.0, 0.6, 0.44)], 0.007, "iron", 6)
    m.lathe([(0.028, -0.035), (0.045, -0.02), (0.05, 0.03), (0.046, 0.03), (0.03, -0.015)], 10, (0, 0.57, 0.465), mat="iron", caps=False, both=True, tint=1.2)
    m.shade(lambda p: np.clip(0.7 + p[..., 1] * 0.7, 0.7, 1.0))
    return m


# --- Верстак --------------------------------------------------------------

@builder
def workbench(name):
    m = Model(name, 5)
    planks(m, (2.0, 0.07, 0.8), (0, 0.865, 0), 5, "x", nail_axis="y", bevel=0.009)
    m.box((1.86, 0.1, 0.035), (0, 0.78, 0.33), "wood_dark", bevel=0.008)
    m.box((1.86, 0.1, 0.035), (0, 0.78, -0.33), "wood_dark", bevel=0.008)
    for x in (-0.88, 0.88):
        for z in (-0.3, 0.3):
            m.box((0.11, 0.83, 0.11), (x, 0.415, z), "wood_dark", bevel=0.012, vary=0.1)
            m.cylinder(0.014, 0.012, (x, 0.79, z + 0.058 * np.sign(z)), (90, 0, 0), "wood_light", 7)
        m.box((0.06, 0.08, 0.56), (x, 0.2, 0), "wood_dark", bevel=0.008)
        m.box((0.04, 0.05, 0.42), (x * 0.86, 0.62, -0.29), "wood", (0, 90, 40 * np.sign(x)), bevel=0.006)
    planks(m, (1.7, 0.03, 0.56), (0, 0.3, 0), 4, "x", ("wood", "wood_dark"))
    # Ящик с кованой ручкой.
    m.box((0.46, 0.13, 0.5), (-0.35, 0.765, 0.1), "wood", bevel=0.006)
    m.box((0.42, 0.1, 0.02), (-0.35, 0.765, 0.362), "wood_light", bevel=0.007)
    ring = [(-0.35 + math.cos(a) * 0.03, 0.752 + math.sin(a) * 0.03, 0.385) for a in np.linspace(0, TAU, 13)]
    m.tube(ring, 0.005, "iron", 5, caps=False)
    m.cylinder(0.015, 0.014, (-0.35, 0.782, 0.376), (90, 0, 0), "iron", 8)
    # Тиски.
    with m.at((0.82, 0.9, 0.3)):
        m.box((0.16, 0.025, 0.16), (0, 0.012, 0), "iron", bevel=0.006)
        nails(m, [(x, 0.024, z) for x in (-0.06, 0.06) for z in (-0.06, 0.06)], r=0.01)
        m.loft([[(x * w, y, z * d) for x, z in ((-1, -1), (1, -1), (1, 1), (-1, 1))] for w, d, y in
                ((0.055, 0.05, 0.02), (0.042, 0.035, 0.05), (0.05, 0.035, 0.09), (0.075, 0.035, 0.115), (0.075, 0.035, 0.16))], "iron", tint=1.05)
        m.loft([[(x * w, y, 0.085 + z * d) for x, z in ((-1, -1), (1, -1), (1, 1), (-1, 1))] for w, d, y in
                ((0.03, 0.018, 0.0), (0.042, 0.022, 0.05), (0.05, 0.022, 0.09), (0.075, 0.025, 0.115), (0.075, 0.025, 0.16))], "iron", tint=1.05)
        for z in (0.03, 0.065):
            m.box((0.145, 0.034, 0.008), (0, 0.142, z), "steel", bevel=0.002, tint=1.1)
        m.cylinder(0.014, 0.2, (0, 0.06, 0.1), (90, 0, 0), "steel", 8)
        for i in range(7):
            m.lathe([(0.014, -0.003), (0.0175, 0), (0.014, 0.003)], 8, (0, 0.06, 0.12 + i * 0.01), (90, 0, 0), "steel", caps=False)
        m.cylinder(0.024, 0.03, (0, 0.06, 0.205), (90, 0, 0), "iron", 8)
        m.cylinder(0.007, 0.18, (0.02, 0.06, 0.205), (0, 0, 78), "steel", 6)
        for s in (-1, 1):
            m.ball(0.012, (0.02 + s * 0.088, 0.06 + s * 0.019, 0.205), "steel", 7, 4)
    # Щит с инструментом.
    planks(m, (1.9, 0.7, 0.035), (0, 1.55, -0.482), 4, "x", ("wood_dark", "wood_dark"))
    for x in (-0.86, 0.86):
        m.box((0.07, 0.76, 0.03), (x, 1.55, -0.452), "wood", bevel=0.007)
        nails(m, [(x, y, -0.436) for y in (1.29, 1.46, 1.64, 1.81)], "z")
    m.box((1.62, 0.035, 0.05), (0, 1.72, -0.44), "wood", bevel=0.007)

    def peg(x, y=1.7):
        m.tube([(x, y, -0.46), (x, y, -0.4), (x, y + 0.02, -0.39)], 0.006, "iron", 5)

    for x, head in ((-0.72, "cross"), (-0.56, "ball"), (-0.4, "sledge")):
        peg(x - 0.018)
        peg(x + 0.018)
        with m.at((x, 1.71, -0.43), (0, 90, -90)):
            hammer_shape(m, head, 0.27, 0.95)
    peg(-0.21)
    with m.at((-0.21, 1.5, -0.44), (90, 0, 0), 0.5):
        tongs_shape(m)
    # Напильники и зубила в кожаных петлях.
    m.box((0.36, 0.03, 0.014), (0.1, 1.62, -0.452), "leather", bevel=0.004)
    for i in range(6):
        x = -0.05 + i * 0.06
        long = 0.1 + 0.02 * (i % 3)
        if i < 3:
            m.box((0.017, long * 1.5, 0.007), (x, 1.6 - long * 0.75, -0.438), "steel", bevel=0.002, tint=0.85, taper=(1, 1))
            m.lathe([(0.008, 0), (0.013, 0.02), (0.011, 0.06), (0.014, 0.085), (0.008, 0.095)], 7, (x, 1.6, -0.438), mat="wood_light")
        else:
            m.lathe([(0.003, -long), (0.009, -long + 0.03), (0.009, 0.05), (0.013, 0.055), (0.012, 0.068)], 6, (x, 1.62, -0.438), mat="iron", tint=1.2)
    # Пила.
    with m.at((0.5, 1.56, -0.445)):
        teeth = [(-0.13 + i * 0.013, -0.045 - (0.008 if i % 2 else 0)) for i in range(20)]
        m.extrude(teeth + [(0.125, 0.0), (-0.13, 0.035)], 0.004, "steel", 0.001, tint=1.05)
        m.extrude([(-0.13, -0.05), (-0.13, 0.05), (-0.17, 0.06), (-0.2, 0.03), (-0.2, -0.03), (-0.17, -0.055)], 0.02, "wood_light", 0.006)
        m.box((0.045, 0.034, 0.022), (-0.165, 0.0, 0), "wood_dark", bevel=0.004, tint=0.5)
    horseshoe(m, (0.74, 1.6, -0.445))
    peg(0.74, 1.67)
    # Полка снизу: ящик, ведро, обрезки.
    crate(m, (0.42, 0.24, 0.38), (-0.5, 0.44, 0), open_top=True)
    for i in range(6):
        m.box((0.03, 0.26, 0.012), (-0.62 + i * 0.045, 0.52 + m.rand(0.02), m.rand(0.08)), ("iron", "steel")[i % 2], (m.rand(12), 0, m.rand(14)), bevel=0.003)
    bucket(m, 0.13, 0.22, (0.3, 0.315, 0.05))
    for i in range(3):
        m.cylinder(0.03, 0.34, (0.62 + i * 0.055, 0.345 + (i == 1) * 0.0, 0), (90, m.rand(4), 0), "wood_light", 7)
    m.shade(lambda p: np.clip(0.7 + p[..., 1] * 0.5, 0.7, 1.0))
    return m


# --- Стеллаж --------------------------------------------------------------

def ingot(m, pos, mat, yaw=0.0):
    m.box((0.1, 0.066, 0.42), pos, mat, (0, yaw, 0), bevel=0.009, taper=(0.74, 0.92), tint=1.05, vary=0.14)


@builder
def rack(name):
    m = Model(name, 13)
    for x in (-0.67, 0.67):
        for z in (-0.26, 0.26):
            m.box((0.075, 1.5, 0.075), (x, 0.75, z), "wood_dark", bevel=0.01, vary=0.1)
            m.lathe([(0.03, 0), (0.042, 0.015), (0.03, 0.04), (0.01, 0.05)], 8, (x, 1.5, z), mat="wood_dark")
        for y in (0.2, 0.65, 1.1):
            m.box((0.05, 0.05, 0.48), (x, y, 0), "wood_dark", bevel=0.007)
    for y in (0.25, 0.7, 1.15):
        planks(m, (1.42, 0.045, 0.6), (0, y, 0), 4, "x", nail_axis="y")
        m.box((1.28, 0.045, 0.02), (0, y + 0.03, -0.29), "wood_dark", bevel=0.005)
    for s in (-1, 1):
        m.box((1.5, 0.04, 0.02), (0, 0.72, -0.31), "wood_dark", (0, 0, s * 38), bevel=0.005)
    for i in range(5):
        ingot(m, (-0.52 + i * 0.14, 0.306, 0), "iron", m.rand(3))
    for i in range(3):
        ingot(m, (-0.45 + i * 0.14, 0.372, 0), "iron", m.rand(6))
    for i in range(6):
        ingot(m, (-0.5 + i * 0.13, 0.756, 0), "steel", m.rand(3))
    for i in range(3):
        ingot(m, (-0.43 + i * 0.13, 0.822, 0), "steel", m.rand(6))
    for i in range(6):
        m.box((0.42, 0.011, 0.44), (0.42, 0.73 + i * 0.0125, 0), "steel", (0, m.rand(6), 0), bevel=0.003, tint=0.9 + 0.05 * (i % 3))
    # Прутки в связке и уголь в корзине.
    for i in range(7):
        a = i / 6 * TAU
        r = 0.026 if i else 0
        m.tube([(0.24, 0.31 + math.sin(a) * r, 0.02 + math.cos(a) * r), (0.63, 0.31 + math.sin(a) * r, 0.02 + math.cos(a) * r)], 0.012, "iron", 6, tint=1.15)
    for x in (0.32, 0.54):
        m.tube([(x, 0.31 + math.sin(a) * 0.042, 0.02 + math.cos(a) * 0.042) for a in np.linspace(0, TAU, 11)], 0.006, "straw", 5, caps=False)
    crate(m, (0.4, 0.22, 0.36), (-0.38, 1.285, 0), open_top=True)
    for _ in range(26):
        s = m.rng.uniform(0.04, 0.07)
        m.box((s, s * 0.8, s), (-0.38 + m.rand(0.14), 1.385 + m.rng.uniform(0, 0.045), m.rand(0.12)), "ash", tuple(m.rng.uniform(0, 90, 3)), bevel=0.012,
              tint=m.rng.uniform(1.3, 2.2))
    pot(m, 0.12, 0.25, (0.12, 1.173, 0.06))
    pot(m, 0.09, 0.18, (0.4, 1.173, -0.06), "stone_light", False)
    m.cylinder(0.045, 0.36, (0.6, 1.218, 0.0), (90, 0, 0), "leather", 10)
    m.cylinder(0.04, 0.32, (0.53, 1.213, 0.02), (90, 6, 0), "cloth_red", 10)
    m.shade(lambda p: np.clip(0.72 + p[..., 1] * 0.5, 0.72, 1.0))
    return m


# --- Прилавок -------------------------------------------------------------

@builder
def counter(name):
    m = Model(name, 17)
    planks(m, (2.3, 0.07, 0.76), (0, 0.965, 0), 4, "x", ("wood_light", "wood"), bevel=0.01)
    for x in (-1.12, 1.12):
        m.box((0.06, 0.082, 0.78), (x, 0.965, 0), "wood_dark", bevel=0.01)
    m.box((2.16, 0.05, 0.05), (0, 0.905, 0.32), "wood_dark", bevel=0.01)
    m.box((2.2, 0.1, 0.07), (0, 0.05, 0.31), "wood_dark", bevel=0.012)
    for i in range(3):
        x = -0.7 + i * 0.7
        planks(m, (0.62, 0.8, 0.03), (x, 0.49, 0.29), 5, "y", ("wood", "wood", "wood_light"))
        m.box((0.6, 0.055, 0.028), (x, 0.8, 0.312), "wood_dark", bevel=0.007)
        m.box((0.6, 0.055, 0.028), (x, 0.17, 0.312), "wood_dark", bevel=0.007)
        nails(m, [(x + s * 0.24, y, 0.326) for s in (-1, 1) for y in (0.17, 0.8)], "z")
    for x in (-1.05, -0.35, 0.35, 1.05):
        m.box((0.09, 0.92, 0.09), (x, 0.47, 0.32), "wood_dark", bevel=0.012)
    for x in (-1.05, 1.05):
        planks(m, (0.05, 0.86, 0.56), (x, 0.48, 0), 4, "y", ("wood", "wood_light"))
    m.box((2.0, 0.03, 0.5), (0, 0.45, -0.04), "wood", bevel=0.006)
    # Доска заказов под навесом.
    planks(m, (1.7, 1.0, 0.04), (0, 1.95, -0.535), 6, "x", ("wood", "wood_light", "wood"))
    for y in (1.44, 2.46):
        m.box((1.86, 0.075, 0.08), (0, y, -0.52), "wood_dark", bevel=0.012)
    for x in (-0.87, 0.87):
        m.box((0.075, 1.0, 0.075), (x, 1.95, -0.52), "wood_dark", bevel=0.01)
        m.rivets([(x, y, -0.48) for y in (1.44, 2.46)], 0.016)
    for x in (-0.6, 0.6):
        m.box((0.07, 0.5, 0.06), (x, 1.2, -0.53), "wood_dark", bevel=0.01)
    for i in range(12):
        m.box((0.168, 0.022, 0.2), (-0.935 + i * 0.17, 2.545 + (i % 2) * 0.006, -0.47), "roof", (24, 0, 0), bevel=0.005, vary=0.18)
    # Монеты, счётные весы, книга, перо.
    for x, z, count in ((-0.85, 0.1, 9), (-0.77, 0.05, 6), (-0.86, 0.0, 4), (-0.79, 0.14, 3)):
        for i in range(count):
            m.cylinder(0.027, 0.0064, (x + m.rand(0.003), 1.0035 + i * 0.0066, z + m.rand(0.003)), mat="gold", n=10, bevel=0.0015, vary=0.1)
    m.cylinder(0.027, 0.0064, (-0.7, 1.0035, 0.13), mat="gold", n=10, bevel=0.0015)
    with m.at((0.1, 1.0, -0.14), (0, 12, 0)):
        m.lathe([(0.075, 0), (0.078, 0.012), (0.03, 0.025), (0.012, 0.05), (0.015, 0.12), (0.01, 0.2), (0.014, 0.29), (0.004, 0.33)], 10, mat="gold", tint=0.9)
        m.tube([(-0.15, 0.285, 0), (-0.08, 0.3, 0), (0, 0.297, 0), (0.08, 0.294, 0), (0.15, 0.275, 0)], [0.004, 0.006, 0.008, 0.006, 0.004], "gold", 6)
        for s, y in ((-1, 0.09), (1, 0.08)):
            for a in (0.5, 2.6, 4.7):
                m.tube([(s * 0.15, 0.28, 0), (s * 0.15 + math.cos(a) * 0.05, y + 0.008, math.sin(a) * 0.05)], 0.0015, "iron", 4)
            m.lathe([(0.02, y - 0.012), (0.05, y), (0.057, y + 0.01), (0.05, y + 0.006), (0.0, y - 0.004)], 12, (s * 0.15, 0, 0), mat="gold", caps=False, both=True)
        m.cylinder(0.016, 0.024, (0.15, 0.094, 0), mat="iron", n=8)
    with m.at((0.75, 1.0, 0.05), (0, 14, 0)):
        for s in (-1, 1):
            m.box((0.165, 0.008, 0.25), (s * 0.084, 0.006, 0), "cloth_red", bevel=0.002)
            for i in range(4):
                m.box((0.156 - i * 0.003, 0.006, 0.235), (s * 0.08, 0.013 + i * 0.006, 0), "paper", (0, 0, s * (-1.5 - i)), bevel=0.001, tint=0.95 + 0.04 * (i % 2))
            for i in range(7):
                m.box((0.11 - 0.02 * (i % 3), 0.0008, 0.004), (s * 0.08, 0.037 - 0.0, -0.085 + i * 0.027), "ash", (0, 0, s * -4.5), bevel=0, tint=2.5)
    m.lathe([(0.03, 0), (0.034, 0.01), (0.03, 0.045), (0.016, 0.055), (0.018, 0.062)], 9, (0.52, 1.0, -0.12), mat="stone_dark")
    m.tube([(0.52, 1.05, -0.12), (0.545, 1.12, -0.13), (0.585, 1.21, -0.15)], [0.002, 0.003, 0.002], "paper", 4)
    m.extrude([(0, 0), (0.014, 0.03), (0.012, 0.09), (0, 0.13), (-0.012, 0.08), (-0.012, 0.02)], 0.002, "paper", 0.0005, (0.553, 1.12, -0.132), (0, 0, -20))
    m.shade(lambda p: np.clip(0.7 + p[..., 1] * 0.5, 0.7, 1.0))
    return m


@builder
def order_note(name):
    """Листок заказа: строчки, печать, загнутый угол."""
    m = Model(name, 4)
    w, h = 0.17, 0.22
    grid = [[(x, y, 0.004 + 0.012 * max(0, (-y / h)) ** 3 + 0.02 * max(0, (x / w + -y / h) - 1.25)) for x in np.linspace(-w, w, 6)] for y in np.linspace(-h, h, 7)]
    m.loft(grid, "paper", wrap=False, both=True, vary=0.02)
    for i in range(6):
        width = 0.24 - 0.07 * (i % 3 == 2)
        m.box((width, 0.007, 0.001), (-0.12 + width / 2, 0.1 - i * 0.038, 0.007), "ash", bevel=0, tint=2.8)
    m.box((0.14, 0.013, 0.001), (0, 0.155, 0.006), "cloth_red", bevel=0)
    m.lathe([(0.02, 0), (0.022, 0.004), (0.014, 0.007)], 9, (-0.1, -0.165, 0.008), (90, 0, 0), "cloth_red", wobble=0.12)
    return m


# --- Фонарь, стенд, легенда ----------------------------------------------

@builder
def lantern(name):
    m = Model(name)
    m.box((0.104, 0.15, 0.104), mat="lamp_glow", bevel=0.004)
    m.box((0.16, 0.018, 0.16), (0, -0.092, 0), "iron", bevel=0.005)
    m.box((0.12, 0.014, 0.12), (0, -0.107, 0), "iron", bevel=0.004)
    m.lathe([(0.122, 0.082), (0.126, 0.094), (0.05, 0.142), (0.032, 0.146), (0.036, 0.165), (0.012, 0.178)], 4, mat="iron", phase=math.pi / 4)
    for x in (-1, 1):
        for z in (-1, 1):
            m.box((0.014, 0.17, 0.014), (x * 0.062, 0, z * 0.062), "iron", bevel=0.003)
    for s in (-1, 1):
        for y in (-0.028, 0.028):
            m.box((0.118, 0.006, 0.006), (0, y, s * 0.058), "iron", bevel=0.001)
            m.box((0.006, 0.006, 0.118), (s * 0.058, y, 0), "iron", bevel=0.001)
    m.tube([(math.cos(a) * 0.024, 0.2 + math.sin(a) * 0.024, 0) for a in np.linspace(0, TAU, 11)], 0.004, "iron", 5, caps=False)
    return m


@builder
def test_stump(name):
    m = Model(name, 19)
    stump(m, 0.36, 0.32, 0.9, 18)
    hoop(m, 0.33, 0.329, 0.72, 0.05, 18)
    # Зарубки от испытаний.
    for _ in range(9):
        a, r = m.rng.uniform(0, TAU), m.rng.uniform(0.05, 0.24)
        m.box((m.rng.uniform(0.05, 0.12), 0.002, 0.007), (math.cos(a) * r, 0.9008, math.sin(a) * r), "wood_dark", (0, m.rng.uniform(0, 180), 0), bevel=0, tint=0.6)
    m.shade(lambda p: np.clip(0.7 + p[..., 1] * 0.5, 0.7, 1.0))
    return m


def straw_tuft(m, pos, direction, count=9, length=0.12, spread=0.5):
    direction = np.array(direction, float) / np.linalg.norm(direction)
    for _ in range(count):
        d = direction + m.rng.uniform(-spread, spread, 3)
        d /= np.linalg.norm(d)
        start = np.array(pos) + m.rng.uniform(-0.02, 0.02, 3)
        m.tube([start, start + d * length * m.rng.uniform(0.6, 1.2)], [0.005, 0.002], "straw", 3, tint=m.rng.uniform(0.8, 1.2))


@builder
def dummy(name):
    """Соломенный манекен; лицом к +Z, ось столба в начале координат."""
    m = Model(name, 23)
    m.box((0.1, 1.3, 0.1), (0, 0.65, 0), "wood_dark", bevel=0.014)
    for s in (-1, 1):
        m.box((0.05, 0.5, 0.05), (s * 0.13, 0.17, 0), "wood_dark", (0, 0, s * 38), bevel=0.008)
    m.box((0.46, 0.05, 0.09), (0, 0.025, 0), "wood_dark", bevel=0.01)
    m.box((0.09, 0.05, 0.46), (0, 0.03, 0), "wood_dark", bevel=0.01)
    m.lathe([(0.035, -0.52), (0.042, -0.5), (0.04, 0.5), (0.034, 0.52)], 8, (0, 1.4, 0), (0, 0, 90), "wood", wobble=0.08)
    n = 14
    profile = [(0.12, 0.07, 0.84), (0.2, 0.125, 0.88), (0.235, 0.155, 1.0), (0.222, 0.15, 1.12), (0.235, 0.158, 1.25), (0.262, 0.16, 1.38), (0.24, 0.14, 1.47), (0.12, 0.09, 1.53), (0.06, 0.06, 1.56)]
    m.loft([ellipse(rx, rz, y, n) * (1 + m.rng.uniform(-0.025, 0.025, (n, 1)) * [1, 0, 1]) for rx, rz, y in profile], "straw", vary=0.1,
           ring_tints=[0.7, 0.85, 1, 0.95, 1, 1.05, 1.1, 0.95, 0.8])
    # Верёвки перетягивают мешок.
    for y, rx, rz in ((0.985, 0.24, 0.16), (1.12, 0.228, 0.156), (1.545, 0.075, 0.072)):
        for dy in (-0.012, 0.012):
            m.tube(np.array(ellipse(rx, rz, y + dy, 18).tolist() + [ellipse(rx, rz, y + dy, 18)[0]]), 0.009, "leather", 5, caps=False, tint=1.3)
    # Мишень на груди и заплатка.
    for r, mat, z in ((0.095, "cloth_red", 0.158), (0.064, "paper", 0.162), (0.034, "cloth_red", 0.166)):
        m.cylinder(r, 0.012, (0, 1.27, z), (90, 0, 0), mat, 14, bevel=0.002)
    m.box((0.1, 0.09, 0.008), (0.12, 0.93, 0.135), "leather", (0, 22, 8), bevel=0.002)
    for i in range(4):
        m.box((0.004, 0.02, 0.003), (0.085 + i * 0.024, 0.978, 0.146 - i * 0.008), "paper", (0, 22, 0), bevel=0)
    head = [(0.05, 1.56), (0.1, 1.6), (0.135, 1.68), (0.138, 1.77), (0.115, 1.86), (0.06, 1.915), (0.02, 1.93)]
    m.loft([ellipse(r, r * 0.95, y, 12) for r, y in head], "straw", vary=0.08, tint=1.05)
    for s in (-1, 1):
        for a in (45, -45):
            m.box((0.05, 0.01, 0.006), (s * 0.05, 1.775, 0.127), "ash", (0, s * 20, a), bevel=0.001)
    m.box((0.08, 0.008, 0.006), (0, 1.69, 0.13), "ash", bevel=0.001)
    for i in range(5):
        m.box((0.006, 0.024, 0.006), (-0.034 + i * 0.017, 1.69, 0.131), "ash", bevel=0.001)
    # Помятый шлем набекрень.
    with m.at((0, 1.86, -0.01), (-8, 0, 9)):
        m.lathe([(0.17, 0), (0.175, 0.012), (0.146, 0.022), (0.14, 0.06), (0.105, 0.115), (0.04, 0.145), (0.0, 0.15)], 12, mat="iron", wobble=0.03, caps=False, tint=1.2, both=True)
    for s in (-1, 1):
        straw_tuft(m, (s * 0.24, 1.42, 0), (s, -0.1, 0), 14, 0.16)
        straw_tuft(m, (s * 0.5, 1.4, 0), (s, 0, 0), 10, 0.1)
    straw_tuft(m, (0, 0.86, 0), (0, -1, 0), 22, 0.16, 0.7)
    straw_tuft(m, (0, 1.57, 0), (0, 0.2, 0.3), 12, 0.09, 0.9)
    return m


@builder
def legend_plinth(name):
    m = Model(name, 29)
    m.box((1.24, 0.5, 0.36), (0, 0.25, 0), "stone_dark", bevel=0, tint=0.6)
    with m.at((0, 0.25, 0.18)):
        m.relief(1.3, 0.5, 0.165, 0.3, ("stone_dark", "stone", "stone_dark"), 0.03)
    for s in (-1, 1):
        with m.at((s * 0.62, 0.25, 0), (0, s * 90, 0)):
            m.relief(0.42, 0.5, 0.165, 0.22, ("stone_dark", "stone"), 0.03)
    for i in range(4):
        m.box((0.345, 0.08, 0.48), (-0.525 + i * 0.35, 0.53, 0), "stone_light", bevel=0.014, vary=0.08)
    # Полотнище со складками и наковальней.
    def curtain(u, v):
        x = (u - 0.5) * 0.9
        fold = np.sin(x * 38 + 0.8 * np.sin(v * 3) + 0.5 * np.sin(x * 9)) + 0.35 * np.sin(x * 80 + v * 2)
        return x * (0.98 + 0.02 * v), 2.12 - 1.04 * v - 0.03 * v ** 6 * (1 - np.abs(u * 2 - 1)), -0.165 + (0.008 + 0.018 * v) * fold
    m.sheet(curtain, 120, 50, "cloth_blue", shade=lambda u, v: 1 + 0.2 * np.sin((u - 0.5) * 34 + 0.8 * np.sin(v * 3) + 0.5 * np.sin((u - 0.5) * 8)))
    for s in (-1, 1):
        m.box((0.02, 1.0, 0.004), (s * 0.41, 1.6, -0.135), "gold", bevel=0.001)
    m.lathe([(0.03, -0.56), (0.034, -0.53), (0.022, -0.5), (0.022, 0.5), (0.034, 0.53), (0.03, 0.56)], 8, (0, 2.12, -0.15), (0, 0, 90), "wood_dark")
    for s in (-1, 1):
        m.ball(0.036, (s * 0.58, 2.12, -0.15), "gold", 8, 5)
    for x in (-0.2, 0.22):
        m.lathe([(0.035, 0), (0.035, 0.008), (0.018, 0.012)], 8, (x, 1.5, -0.14), (90, 0, 0), "iron")
        m.tube([(x, 1.5, -0.14), (x, 1.492, -0.05), (x, 1.505, -0.025), (x, 1.56, -0.02)], [0.012, 0.011, 0.011, 0.006], "iron", 6)
    for x in (-0.52, 0.52):
        m.lathe([(0.06, 0.57), (0.066, 0.578), (0.05, 0.586), (0.02, 0.588)], 10, (x, 0, 0.05), mat="gold", tint=0.8)
        m.lathe([(0.036, 0.585), (0.033, 0.62), (0.03, 0.72), (0.024, 0.735), (0.01, 0.728)], 9, (x, 0, 0.05), mat="paper", wobble=0.06)
        for a in (0.4, 2.7, 4.4):
            m.tube([(x + math.cos(a) * 0.03, 0.725, 0.05 + math.sin(a) * 0.03), (x + math.cos(a) * 0.035, 0.67 + 0.02 * math.sin(a), 0.05 + math.sin(a) * 0.035)], [0.006, 0.008], "paper", 5)
        m.lathe([(0.002, 0.73), (0.011, 0.75), (0.008, 0.772), (0.0, 0.795)], 6, (x, 0, 0.05), mat="lamp_glow")
    return m


# --- Лежанка, полка с товаром, рабочее место подмастерья -------------------

@builder
def bed(name):
    """Лежанка кузнеца: изголовье к +Z, тюфяк, подушка и шерстяное одеяло."""
    m = Model(name, 61)
    for x in (-0.4, 0.4):
        for z, h in ((0.9, 0.92), (-0.9, 0.62)):
            m.box((0.085, h, 0.085), (x, h / 2, z), "wood_dark", bevel=0.014, vary=0.1)
            m.lathe([(0.034, 0), (0.046, 0.016), (0.034, 0.042), (0.01, 0.054)], 10, (x, h, z), mat="wood_dark")
        m.box((0.045, 0.16, 1.74), (x, 0.3, 0), "wood", bevel=0.012, vary=0.12)
        m.rivets([(x + math.copysign(0.026, x), 0.3, z) for z in (-0.8, 0.8)], 0.012, axis="x")
    planks(m, (0.74, 0.42, 0.035), (0, 0.66, 0.9), 4, "y", ("wood", "wood_light", "wood"))
    m.box((0.86, 0.07, 0.07), (0, 0.885, 0.9), "wood_dark", bevel=0.016)
    planks(m, (0.74, 0.22, 0.035), (0, 0.45, -0.9), 4, "y", ("wood", "wood_light", "wood"))
    m.box((0.82, 0.06, 0.06), (0, 0.575, -0.9), "wood_dark", bevel=0.014)
    for i in range(7):
        m.box((0.78, 0.022, 0.13), (0, 0.285, -0.75 + i * 0.25), "wood_light", bevel=0.005, vary=0.15)

    def lump(x, z):
        return 0.008 * math.sin(x * 9 + z * 4) + 0.007 * math.sin(z * 11 - x * 5)

    # Тюфяк с соломой: мешковина, продавленная посередине.
    rings = []
    for z in np.linspace(-0.86, 0.86, 23):
        edge = 1 - 0.1 * abs(z / 0.86) ** 8
        ring = []
        for a in np.arange(28) / 28 * TAU:
            c, s = math.cos(a), math.sin(a)
            x = 0.385 * edge * math.copysign(abs(c) ** 0.35, c)
            y = 0.385 + 0.085 * edge * math.copysign(abs(s) ** 0.5, s)
            if s > 0:
                y += lump(x, z) - 0.018 * (1 - (x / 0.4) ** 2)
            ring.append((x, y, z))
        rings.append(ring)
    m.loft(rings, "burlap", vary=0.03)
    for _ in range(26):
        x, z = math.copysign(0.385, m.rng.uniform(-1, 1)), m.rng.uniform(-0.8, 0.8)
        m.box((0.07, 0.003, 0.005), (x, 0.32 + m.rng.uniform(0, 0.03), z), "straw", (0, m.rng.uniform(0, 180), m.rand(30)), bevel=0, vary=0.25)
    # Подушка.
    rings = []
    for x in np.linspace(-0.27, 0.27, 17):
        k = max(1 - abs(x / 0.275) ** 5, 0) ** 0.5
        rings.append([(x, 0.525 + 0.062 * k * math.sin(a) - 0.022 * (1 - (x / 0.27) ** 2) * max(math.sin(a), 0) + 0.004 * math.sin(x * 40 + a * 3),
                       0.66 + (0.06 + 0.1 * k) * math.cos(a)) for a in np.arange(20) / 20 * TAU])
    m.loft(rings, "linen")

    def cover(z0, z1, lift, drop, mat, rows, tint=1.0, both=True):
        """Ткань поперёк лежанки: лежит сверху и свисает по бокам складками."""
        rows_ = []
        for z in np.linspace(z0, z1, rows):
            row = []
            for t in np.linspace(-1, 1, 41):
                over = max(abs(t) - 0.62, 0) / 0.38
                side = math.copysign(1, t)
                x = side * min(abs(t) / 0.62, 1) * 0.405
                y = 0.478 + lift + lump(x, z) + 0.012 * math.sin(z * 17 + x * 8) * (1 - over)
                if over > 0:
                    fold = 0.016 * math.sin(z * 23 + 2 * side) + 0.01 * math.sin(z * 41)
                    x += side * (0.028 * min(over * 4, 1) + fold * over)
                    y -= over * (drop + 0.02 * math.sin(z * 9 + side))
                row.append((x, y, z))
            rows_.append(row)
        m.loft(rows_, mat, wrap=False, both=both, tint=tint)

    cover(-0.84, 0.36, 0.022, 0.27, "cloth_blue", 41, 1.15)
    cover(0.28, 0.48, 0.036, 0.22, "linen", 9, 1.0)
    # Полосы по краю одеяла.
    cover(-0.72, -0.67, 0.026, 0.271, "linen", 4, 0.9)
    cover(-0.62, -0.6, 0.026, 0.271, "linen", 3, 0.9)
    # Сапоги под лежанкой.
    for x in (0.46, 0.57):
        with m.at((x, 0, -0.52), (0, 82 + m.rand(8), 0)):
            m.loft([ellipse(0.046, 0.05, y, 12, (0, 0.01 * math.sin(y * 30))) for y in (0.05, 0.12, 0.2, 0.26)], "leather", caps=False, both=True)
            m.ball(1, (0, 0.038, 0.055), "leather", 12, 6, (0.045, 0.04, 0.115))
            m.box((0.085, 0.016, 0.22), (0, 0.008, 0.05), "wood_dark", bevel=0.005)
    m.shade(lambda p: np.clip(0.66 + p[..., 1] * 0.75, 0.66, 1.0))
    return m


@builder
def goods_shelf(name):
    """Полка для партий: три доски под товар, внизу корзина и ветошь. Лицом к +Z."""
    m = Model(name, 67)
    for x in (-0.585, 0.585):
        for z in (-0.16, 0.16):
            m.box((0.06, 1.66, 0.06), (x, 0.83, z), "wood_dark", bevel=0.01, vary=0.1)
        for y in (0.1, 0.4, 0.83, 1.26):
            m.box((0.045, 0.045, 0.3), (x, y, 0), "wood_dark", bevel=0.007)
    for y in (0.1225, 0.4225, 0.8525, 1.2825):
        planks(m, (1.2, 0.035, 0.4), (0, y, 0), 3, "x", ("wood_light", "wood", "wood_light"), nail_axis="y")
    for y in (0.44, 0.87, 1.3):
        # Бортик, чтобы товар не скатывался.
        m.box((1.16, 0.026, 0.014), (0, y + 0.008, 0.195), "wood_dark", bevel=0.004)
    planks(m, (1.2, 1.5, 0.018), (0, 0.9, -0.196), 7, "y", ("wood", "wood_dark", "wood"))
    m.box((1.3, 0.05, 0.44), (0, 1.68, 0.0), "wood_dark", bevel=0.014)
    m.box((1.16, 0.09, 0.02), (0, 1.6, 0.185), "wood", bevel=0.008)
    horseshoe(m, (0, 1.61, 0.2), (0, 0, 180), 0.05)
    # Корзина, свёрток и моток верёвки внизу.
    with m.at((-0.3, 0.14, 0.0)):
        m.lathe([(0.1, 0), (0.125, 0.05), (0.14, 0.12), (0.142, 0.15)], 20, mat="straw", caps=False, both=True, ring_tints=[0.7, 0.9, 1.0, 1.1])
        m.cylinder(0.1, 0.008, (0, 0.004, 0), mat="straw", n=16)
        for y, r in ((0.05, 0.128), (0.1, 0.14), (0.148, 0.145)):
            m.tube([(math.cos(a) * r, y, math.sin(a) * r) for a in np.linspace(0, TAU, 25)], 0.007, "straw", 5, caps=False, tint=0.85)
        for i in range(5):
            m.ball(0.055, (m.rand(0.05), 0.07 + i * 0.012, m.rand(0.05)), ("linen", "cloth_red", "burlap")[i % 3], 9, 6, (1.2, 0.6, 1))
    for i in range(4):
        m.tube([(0.22 + math.cos(a) * 0.1, 0.155 + i * 0.018, math.sin(a) * 0.1) for a in np.linspace(0, TAU, 23)], 0.011, "straw", 6, caps=False, tint=0.9)
    m.shade(lambda p: np.clip(0.74 + p[..., 1] * 0.3, 0.74, 1.0))
    return m


@builder
def apprentice_kit(name):
    """Рабочее место подмастерья во дворе: малая наковальня, жаровня, ведро и чурбак с инструментом."""
    from models_world import patch
    m = Model(name, 71)
    patch(m, 1.15, (0.25, 0, -0.1), "dirt", 0.02, 20, 0.16, 0.9)
    stump(m, 0.22, 0.2, 0.46, 16)
    hoop(m, 0.206, 0.203, 0.38, 0.04, 16)

    def slab(hx, hz, y):
        c = 0.018
        return [(a, y, b) for a, b in ((-hx, -hz + c), (-hx + c, -hz), (hx - c, -hz), (hx, -hz + c), (hx, hz - c), (hx - c, hz), (-hx + c, hz), (-hx, hz - c))]

    m.loft([slab(*s) for s in ((0.13, 0.085, 0.46), (0.13, 0.085, 0.485), (0.085, 0.055, 0.53), (0.075, 0.048, 0.575), (0.1, 0.058, 0.615), (0.17, 0.07, 0.645), (0.17, 0.07, 0.7), (0.165, 0.066, 0.706))],
           "iron", ring_tints=[0.85, 1, 0.9, 0.9, 0.95, 1, 1.1, 1.25], vary=0.05)
    m.box((0.33, 0.014, 0.135), (0, 0.708, 0), "steel", bevel=0.005, tint=1.1, vary=0)
    rings = []
    for t in np.linspace(0, 1, 8):
        r = 0.05 * math.sqrt(max(1 - t ** 1.7, 0)) + 0.003
        rings.append([(-0.17 - 0.17 * t, 0.698 - r + math.sin(a) * r, math.cos(a) * r) for a in np.arange(12) / 12 * TAU])
    m.loft(rings, "iron", tint=1.15)
    # Жаровня на трёх ногах.
    with m.at((0.95, 0, -0.05)):
        m.lathe([(0.1, 0.5), (0.2, 0.52), (0.26, 0.6), (0.275, 0.68), (0.262, 0.68), (0.245, 0.61), (0.19, 0.55), (0.0, 0.54)], 24, mat="iron", caps=False, both=True, vary=0.08)
        for i in range(3):
            a = i / 3 * TAU + 0.4
            m.tube([(math.cos(a) * 0.17, 0.53, math.sin(a) * 0.17), (math.cos(a) * 0.2, 0.3, math.sin(a) * 0.2), (math.cos(a) * 0.29, 0.0, math.sin(a) * 0.29)], [0.016, 0.014, 0.012], "iron", 7)
        m.tube([(math.cos(a) * 0.2, 0.28, math.sin(a) * 0.2) for a in np.linspace(0, TAU, 21)], 0.009, "iron", 6, caps=False)
        for _ in range(44):
            r, a, s = 0.215 * math.sqrt(m.rng.uniform(0, 1)), m.rng.uniform(0, TAU), m.rng.uniform(0.035, 0.06)
            m.box((s, s * 0.8, s * 0.9), (math.cos(a) * r, 0.6 + 0.045 * (1 - r / 0.22), math.sin(a) * r), "ash", tuple(m.rng.uniform(0, 90, 3)), bevel=0.01, tint=m.rng.uniform(1.0, 2.0))
    with m.at((-0.62, 0, -0.1)):
        bucket(m, 0.14, 0.25, (0, 0, 0), 12)
        m.cylinder(0.122, 0.004, (0, 0.2, 0), mat="water", n=18, bevel=0)
    with m.at((0.62, 0, -0.75)):
        stump(m, 0.17, 0.16, 0.36, 12)
        with m.at((0.0, 0.375, 0.0), (0, 40, 0), 0.5):
            tongs_shape(m, 0)
        for i in range(3):
            m.box((0.17, 0.016, 0.024), (-0.03 + i * 0.03, 0.37 + i * 0.014, 0.06), "iron", (0, 20 + i * 28, 0), bevel=0.003)
    return m
