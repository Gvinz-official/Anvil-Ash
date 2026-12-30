"""Дома деревни: пять разных построек cottage_0..4.

Дом стоит в начале координат, дверь смотрит в +Z. Места домов — VillageMap.HOUSES в
scripts/village/village_map.gd; игра сама ставит туда модели и вешает двери (house_door).
Общие для всех: проём двери 0.88 × 2.0 по центру на z = 1.7 и ступень перед ним.
"""
import math

import numpy as np

from masonry import beam, plaster, rubble, shingles, smooth, strut, thatch
from modelkit import Model, TAU, ellipse, vec
from models_world import grass_tuft, leaves, log

BUILDERS = {}
W, D = 3.96, 3.4          # наружные размеры стен
BASE = 0.42               # верх каменного цоколя
FRONT = D / 2


def builder(fn):
    BUILDERS[fn.__name__] = fn
    return fn


# --- Проёмы ---------------------------------------------------------------

def window(m, w=0.56, h=0.66, panes=(2, 3), shutters=True, box=True, curtain=True, lattice=False, mat="wood_dark"):
    """Окно в плоскости XY: стекло утоплено, у каждого стёклышка свой наклон и свой блик."""
    deep = -0.085
    for s in (-1, 1):
        m.box((0.03, h, 0.1), (s * (w / 2 + 0.005), 0, deep / 2), "plaster", bevel=0.004, tint=0.8)
    m.box((w, 0.03, 0.1), (0, h / 2 + 0.005, deep / 2), "plaster", bevel=0.004, tint=0.65)
    nx, ny = panes
    m.box((w + 0.04, h + 0.04, 0.01), (0, 0, deep - 0.045), "ash", bevel=0)
    for i in range(nx):
        for j in range(ny):
            x, y = (i + 0.5) / nx * w - w / 2, (j + 0.5) / ny * h - h / 2
            with m.at((x, y, deep), (m.rand(1.5), m.rand(1.5), 0)), m.soft(60):
                m.sheet(lambda u, v: ((u - 0.5) * w / nx, (0.5 - v) * h / ny, 0.004 * np.sin(u * 3.1) * np.sin(v * 3.1)), 5, 5, "lamp_glow", m.rng.uniform(0.82, 1.06))
    for i in range(1, nx):
        m.box((0.032 if i * 2 == nx else 0.018, h, 0.034), (i / nx * w - w / 2, 0, deep + 0.012), mat, bevel=0.006)
    for j in range(1, ny):
        m.box((w, 0.02, 0.03), (0, j / ny * h - h / 2, deep + 0.011), mat, bevel=0.005)
    if curtain:
        for s in (-1, 1):
            m.sheet(lambda u, v: (s * (w / 2 - 0.01 - u * w * (0.3 - 0.13 * np.sin(v * 2.6))), h / 2 - 0.01 - v * h * 0.93, deep + 0.012 + 0.006 * np.sin(u * 17)), 22, 12, "linen", 0.9, lambda u, v: 1 + 0.16 * np.sin(u * 17))
    # Коробка с выпуском и наличник.
    t = 0.075
    for s in (-1, 1):
        beam(m, (t, h + 0.05, 0.1), (s * (w / 2 + t / 2 - 0.004), 0, 0.012), mat=mat, tint=1.1)
    beam(m, (w + 0.24, t + 0.01, 0.12), (0, h / 2 + t / 2, 0.018), mat=mat, tint=1.1)
    beam(m, (w + 0.22, 0.06, 0.18), (0, -h / 2 - 0.03, 0.045), mat=mat, tint=1.15)
    if shutters:
        for s in (-1, 1):
            with m.at((s * (w / 2 + t + 0.004), 0, 0.05), (0, s * -m.rng.uniform(5, 26), 0)):
                wide = w / 2 + 0.03
                for k in range(3):
                    x = s * (k + 0.5) * wide / 3
                    beam(m, (wide / 3 - 0.006, h + 0.04 + m.rand(0.008), 0.026), (x, 0, 0.013), mat="wood", tint=0.95 + m.rand(0.13), rough=0.5)
                for y in (-h * 0.3, h * 0.3):
                    m.box((wide * 0.96, 0.06, 0.02), (s * wide / 2, y, 0.036), "wood_dark", bevel=0.005)
                    m.box((wide * 0.62, 0.024, 0.006), (s * wide * 0.31, y, 0.05), "iron", bevel=0.002)
                    m.rivets([(s * wide * q, y, 0.053) for q in (0.08, 0.3, 0.55)], 0.006, "iron")
                strut(m, (s * wide * 0.14, -h * 0.27, 0.034), (s * wide * 0.86, h * 0.27, 0.034), 0.05, 0.016, "wood_dark")
    if box:
        flower_box(m, (0, -h / 2 - 0.16, 0.13), w + 0.1)


def flower_box(m, pos, w):
    with m.at(pos):
        for z, y in ((0.085, 0), (-0.085, 0)):
            beam(m, (w, 0.15, 0.022), (0, y, z), mat="wood", rough=0.5)
        for s in (-1, 1):
            m.box((0.022, 0.15, 0.16), (s * (w / 2 - 0.012), 0, 0), "wood", bevel=0.005)
            strut(m, (s * w * 0.32, -0.25, -0.1), (s * w * 0.32, -0.08, 0.06), 0.03, 0.03)
        m.box((w - 0.04, 0.02, 0.15), (0, 0.05, 0), "dirt", bevel=0, tint=0.7)
        for i in range(5):
            leaves(m, (0.1, 0.09, 0.09), ((i - 2) * w * 0.2, 0.1, 0.01), "leaf_light" if i % 2 else "leaf", 26, 0.055)
        for _ in range(17):
            blossom(m, (m.rand(w / 2 - 0.03), 0.17 + m.rand(0.05), m.rng.uniform(0.0, 0.16)), 0.032, ("cloth_red", "cloth_red", "paper", "gold")[m.rng.integers(4)])


def blossom(m, pos, r, mat):
    """Цветок в пять лепестков, лицом вверх и чуть наружу."""
    a = np.arange(20) / 20 * TAU
    k = r * (0.72 + 0.34 * np.cos(a * 5))
    ring = np.stack([np.cos(a) * k, 0.25 * r + 0 * a, np.sin(a) * k], 1)
    with m.at(pos, (m.rng.uniform(5, 60), m.rng.uniform(-60, 60), 0)):
        m.add(np.stack([np.zeros((20, 3)), np.roll(ring, -1, 0), ring], 1), mat, m.rng.uniform(0.95, 1.4), closed=False, both=True)
        m.ball(r * 0.24, (0, r * 0.12, 0), "gold", 4, 2, tint=1.2)


def doorway(m, arch=False, wall=0.0):
    """Косяки, порог и комната за дверью."""
    z = FRONT + 0.03 + wall
    for s in (-1, 1):
        beam(m, (0.13, 2.02, 0.17), (s * 0.505, 1.04, z), tint=1.05)
    beam(m, (1.3, 0.17, 0.19), (0, 2.12, z + 0.01), tint=1.1)
    if arch:
        for s in (-1, 1):
            strut(m, (s * 0.46, 1.78, z + 0.05), (s * 0.26, 2.06, z + 0.05), 0.07, 0.07)
    # Ступени: два плоских камня.
    for size, pos in (((1.32, 0.1, 0.56), (0.02, 0.045, 2.03)), ((1.08, 0.09, 0.34), (-0.02, 0.1, 1.86))):
        m.box(size, pos, "stone_light", (0, m.rand(2), 0), bevel=0.03, jitter=0.016)
    # Комната: видна, пока открыта дверь.
    for i in range(7):
        m.box((0.31, 0.03, 2.9), ((i - 3) * 0.32, 0.11, 0.2), "wood" if i % 2 else "wood_light", bevel=0.004, tint=0.7, vary=0.12)
    m.box((2.3, 2.2, 0.05), (0, 1.2, -1.2), "plaster", bevel=0, tint=0.6)
    for s in (-1, 1):
        m.box((0.05, 2.2, 2.85), (s * 1.13, 1.2, 0.2), "plaster", bevel=0, tint=0.5)
    m.box((2.3, 0.05, 2.85), (0, 2.28, 0.2), "wood_dark", bevel=0, tint=0.6)
    for x in (-0.6, 0.0, 0.6):
        beam(m, (0.11, 0.13, 2.8), (x, 2.2, 0.2), tint=0.7)
    m.box((0.95, 0.05, 0.5), (0.25, 0.82, -0.7), "wood", bevel=0.01)
    for x in (-0.15, 0.65):
        m.box((0.06, 0.7, 0.4), (x, 0.47, -0.7), "wood_dark", bevel=0.008)
    m.lathe([(0.05, 0.845), (0.085, 0.89), (0.09, 0.93), (0.08, 0.935), (0.045, 0.87), (0, 0.865)], 12, (0.05, 0, -0.65), mat="brick")
    m.cylinder(0.018, 0.13, (0.45, 0.91, -0.7), mat="paper", n=8)
    m.ball(0.013, (0.45, 0.99, -0.7), "lamp_glow", 6, 4, (1, 1.8, 1), tint=1.4)
    m.box((0.85, 0.03, 0.18), (-0.45, 1.5, -1.1), "wood_dark", bevel=0.006)
    for i in range(5):
        m.lathe([(0.03, 0), (0.045, 0.03), (0.04, 0.08), (0.025, 0.11)], 9, (-0.78 + i * 0.16, 1.515, -1.1), mat=("brick", "stone_light", "wood", "brick", "straw")[i])


def lantern(m, pos):
    with m.at(pos):
        m.tube([(0, 0.05, -0.16), (0, 0.13, -0.08), (0, 0.12, 0), (0, 0.04, 0)], 0.008, "iron", 6)
        m.box((0.085, 0.13, 0.085), (0, -0.05, 0), "lamp_glow", bevel=0.006)
        for a in (-1, 1):
            for b in (-1, 1):
                m.box((0.012, 0.16, 0.012), (a * 0.05, -0.05, b * 0.05), "iron", bevel=0.002)
        m.box((0.125, 0.018, 0.125), (0, -0.13, 0), "iron", bevel=0.004)
        m.loft([ellipse(0.1, 0.1, 0.028, 4, phase=math.pi / 4), ellipse(0.022, 0.022, 0.09, 4, phase=math.pi / 4)], "iron")


# --- Стены ----------------------------------------------------------------

def sides(m, depth=FRONT, wide=W / 2):
    """Четыре стены: (имя, система координат с +Z наружу, ширина)."""
    return (("front", (0, 0, depth), 0, wide * 2), ("back", (0, 0, -depth), 180, wide * 2),
            ("left", (-wide, 0, 0), -90, depth * 2), ("right", (wide, 0, 0), 90, depth * 2))


def plinth(m, top=BASE):
    for name, pos, yaw, w in sides(m, FRONT + 0.03, W / 2 + 0.03):
        with m.at(pos, (0, yaw, 0)):
            if name == "front":
                for s in (-1, 1):
                    with m.at((s * (w / 4 + 0.225), top / 2, 0)):
                        rubble(m, w / 2 - 0.45, top + 0.04, 0.15, 0.27)
            else:
                with m.at((0, top / 2, 0)):
                    rubble(m, w, top + 0.04, 0.15, 0.27)
            # Плаха-подкладка под каркас и трава у самой стены.
            parts = ((-w / 2, -0.44), (0.44, w / 2)) if name == "front" else ((-w / 2, w / 2),)
            for a, b in parts:
                beam(m, (b - a + 0.04, 0.12, 0.16), ((a + b) / 2, top + 0.05, -0.05))
            for _ in range(int(w * 5)):
                x = m.rand(w / 2)
                if name != "front" or abs(x) > 0.75:
                    grass_tuft(m, x, 0.06 + m.rng.uniform(0, 0.08), m.rng.uniform(0.1, 0.24), ("grass", "leaf")[m.rng.integers(2)], 5)


def bay(m, x0, x1, y0, y1, opening=None, damage=0.35, tone=1.0, soil=False):
    """Заполнение между балками."""
    x, y = (x0 + x1) / 2, (y0 + y1) / 2
    hole = None if opening is None else (opening[0] - x, opening[1] - y, opening[2] - x, opening[3] - y)
    with m.at((x, y, 0)):
        plaster(m, x1 - x0, y1 - y0, hole, damage, tone, soil=soil)


def framed(m, y0, y1, tone, windows=(-1.2, 1.2), door=True, braces="cross", depth=FRONT, wide=W / 2, side_windows=(), damage=0.35, window_y=None, window_kw={}):
    """Фахверк: стойки, ригели, раскосы и заполнение."""
    high = y1 - y0
    wy = window_y if window_y is not None else y0 + high * 0.54
    ww, wh = 0.56, 0.66
    for name, pos, yaw, w in sides(m, depth, wide):
        with m.at(pos, (0, yaw, 0)):
            half = w / 2
            if name == "front":
                posts = [-half + 0.09, -0.62, 0.62, half - 0.09]
                holes = windows
            else:
                posts = list(np.linspace(-half + 0.09, half - 0.09, 4))
                holes = side_windows if name in ("left", "right") else ()
            for a, b in zip(posts[:-1], posts[1:]):
                hole = next((x for x in holes if a < x < b), None)
                if name == "front" and door and a < 0 < b:
                    if y1 > 2.3:
                        bay(m, a, b, 2.2, y1, None, 0, tone)
                    continue
                if hole is not None:
                    bay(m, a, b, y0, y1, (hole - ww / 2, wy - wh / 2, hole + ww / 2, wy + wh / 2), damage, tone, y0 < 1)
                    with m.at((hole, wy, 0.012)):
                        window(m, ww, wh, **window_kw)
                    # Короткий ригель под окном.
                    for s, e in ((a + 0.05, b - 0.05),):
                        beam(m, (e - s, 0.09, 0.08), ((s + e) / 2, wy - wh / 2 - 0.33, 0.012))
                    for s in (-1, 1):
                        q = a if s < 0 else b
                        strut(m, (q - s * 0.06, y0 + 0.02, 0.008), (q - s * 0.36, wy - wh / 2 - 0.36, 0.008), 0.085, 0.07)
                else:
                    bay(m, a, b, y0, y1, None, damage, tone, y0 < 1)
                    middle = y0 + high * 0.52
                    beam(m, (b - a - 0.06, 0.1, 0.085), ((a + b) / 2, middle, 0.012))
                    if braces == "cross":
                        strut(m, (a + 0.07, y0 + 0.03, 0.006), (b - 0.07, middle - 0.05, 0.006), 0.085, 0.068)
                        strut(m, (b - 0.07, y0 + 0.03, 0.003), (a + 0.07, middle - 0.05, 0.003), 0.085, 0.066)
                    elif braces == "slant":
                        d = 1 if a + b < 0 else -1
                        strut(m, ((a if d > 0 else b) + d * 0.07, y0 + 0.03, 0.006), ((b if d > 0 else a) - d * 0.07, y1 - 0.1, 0.004), 0.1, 0.07)
                    else:
                        k = 1 if a + b < 0 else -1
                        strut(m, ((a if k > 0 else b) + k * 0.05, middle + 0.05, 0.006), ((a if k > 0 else b) + k * 0.42, y1 + 0.02, 0.006), 0.085, 0.068)
            for x in posts[1:-1]:
                beam(m, (0.13, high, 0.12), (x, (y0 + y1) / 2, 0.012))
                m.rivets([(x + m.rand(0.02), y, 0.076) for y in (y0 + 0.12, y1 - 0.12)], 0.012, "wood", tint=1.1)
            beam(m, (w + 0.1, 0.15, 0.15), (0, y1 + 0.04, 0.0))
    for sx in (-1, 1):
        for sz in (-1, 1):
            beam(m, (0.2, high + 0.04, 0.2), (sx * (wide - 0.07), (y0 + y1) / 2, sz * (depth - 0.07)))


# --- Крыша ----------------------------------------------------------------

def roof(m, length, half, y0, rise, cover="shingle", over=0.32, tint=1.0, moss=0.1, tails=True, boards=None):
    """Двускатная крыша: конёк вдоль X, карниз на высоте y0 при z = ±half."""
    drop = over * rise / half
    run = math.hypot(half + over, rise + drop)
    angle = math.degrees(math.atan2(rise + drop, half + over))
    wide = length + 0.62
    for s in (-1, 1):
        with m.at((0, y0 + (rise - drop) / 2 + 0.05, s * (half + over) / 2), (s * angle, 0, 0)):
            with m.at(rot=(0, 0 if s > 0 else 180, 0)):
                m.box((wide - 0.04, 0.05, run), (0, 0, 0), "wood_dark", bevel=0.006, tint=0.75)
                if cover == "thatch":
                    with m.at((0, 0.02, 0.03)):
                        thatch(m, wide + 0.06, run + 0.12)
                else:
                    shingles(m, wide, run + 0.04, 0.05, round(run / 0.2), round(wide / 0.235), moss=moss)
                    beam(m, (wide, 0.13, 0.035), (0, 0.0, run / 2 + 0.012), rough=0.6)
                if tails:
                    for x in np.linspace(-wide / 2 + 0.2, wide / 2 - 0.2, round(wide / 0.5)):
                        beam(m, (0.08, 0.11, over + 0.42), (x, -0.075, run / 2 - over / 2 - 0.16), rough=0.7)
                # Причелины по краям ската.
                for e in (-1, 1):
                    beam(m, (0.045, 0.19, run + 0.05), (e * (wide / 2 + 0.012), -0.02, 0.015), mat="wood" if cover == "thatch" else "wood_dark", tint=1.05)
    top = y0 + rise + 0.1
    if cover == "thatch":
        # Коньковый валик, прижатый вязками.
        noise = m.rng.uniform(0, TAU)
        m.tube([(x, top + 0.17 + 0.015 * math.sin(x * 3 + noise), 0) for x in np.linspace(-wide / 2 - 0.02, wide / 2 + 0.02, 14)], 0.17, "straw", 9, 0.75, tint=(0.6, 0.55, 0.46), vary=0.12)
        n = int(wide / 0.035)
        for s in (-1, 1):
            x = m.rng.uniform(-wide / 2, wide / 2, n)
            k = np.array([0, 0.5, 1])
            paths = np.stack([np.repeat(x[:, None], 3, 1) + m.rng.normal(0, 0.03, (n, 1)) * k, top + 0.33 - 0.36 * k[None] ** 1.3 + np.zeros((n, 1)), s * (0.02 + 0.33 * k[None]) + np.zeros((n, 1))], -1)
            with m.bend(lambda p: np.broadcast_to(m._basis @ (vec(0, 0.85, s * 0.5)), p.shape)):
                m.cards(paths, np.broadcast_to(vec(0, 0.7, s * 0.7), paths.shape), np.full((n, 3), 0.06), "thatch", np.array([0.95, 0.88, 0.76]) * m.rng.uniform(0.6, 1.15, (n, 1)), m.rng)
        for x in np.linspace(-wide / 2 + 0.25, wide / 2 - 0.25, 8):
            for s in (-1, 1):
                strut(m, (x - 0.22, top + 0.33, s * 0.04), (x + 0.12, top + 0.02, s * 0.42), 0.035, 0.035, "wood")
    else:
        # Коньковые плахи внахлёст.
        count = round(wide / 0.34)
        for i in range(count):
            x = -wide / 2 + (i + 0.5) * wide / count
            with m.soft(50):
                a = np.linspace(-1.15, 1.15, 9)
                ring = lambda r, q: np.stack([np.full(9, q), top + 0.02 + r * (np.cos(a) - 0.62), np.sin(a) * r * 1.05], 1)
                r = 0.145 + m.rand(0.004)
                lift = m.rng.uniform(0, 0.01)
                m.loft([ring(r - 0.012, x - 0.19), ring(r, x - 0.17), ring(r + 0.012 + lift, x + 0.19), ring(r - 0.012, x + 0.192)], "roof", wrap=False, both=True, tint=0.95 + m.rand(0.13))


def pediment(m, x, half, y0, rise, style="boards", tone=1.0, light=True):
    """Фронтон в плоскости x = const, лицом наружу."""
    side = 1 if x > 0 else -1
    with m.at((x, y0, 0), (0, side * 90, 0)):
        top = lambda q: rise * (1 - abs(q) / half)
        m.add(np.array([[(-half, 0, -0.07), (half, 0, -0.07), (0, rise, -0.07)]]), "wood_dark", 0.4, closed=False, both=True)
        if style == "boards":
            count = round(half * 2 / 0.16)
            for i in range(count):
                a, b = -half + i * 2 * half / count + 0.003, -half + (i + 1) * 2 * half / count - 0.003
                q = (a + b) / 2
                if top(q) > 0.08:
                    high = top(q) + 0.03
                    beam(m, (b - a, high, 0.032), (q, high / 2 - 0.02 - m.rng.uniform(0, 0.05), -0.02 + m.rand(0.005)), mat=("wood", "wood", "wood_light", "wood_dark")[m.rng.integers(4)], tint=0.9, rough=0.6)
        else:
            # Заполнение треугольником той же неровной сетки.
            with m.warp(lambda p: np.stack([p[:, 0] * np.clip(1 - p[:, 1] / rise, 0.0, 1), p[:, 1], p[:, 2]], 1)):
                with m.at((0, rise * 0.49, 0)):
                    plaster(m, half * 2, rise * 0.98, None, 0, tone, soil=False)
            beam(m, (half * 1.12, 0.11, 0.09), (0, rise * 0.45, 0.012))
            beam(m, (0.12, rise * 0.95, 0.1), (0, rise * 0.48, 0.008))
            for s in (-1, 1):
                strut(m, (s * half * 0.62, 0.05, 0.006), (s * half * 0.3, rise * 0.43, 0.006), 0.09, 0.075)
        beam(m, (half * 2 + 0.1, 0.16, 0.13), (0, 0.02, 0.02))
        if light:
            # Слуховое окошко.
            with m.at((0, rise * (0.36 if style == "boards" else 0.27), 0.03)):
                m.box((0.3, 0.3, 0.02), (0, 0, 0.0), "lamp_glow", bevel=0)
                for s in (-1, 1):
                    m.box((0.05, 0.4, 0.06), (s * 0.17, 0, 0.015), "wood_dark", bevel=0.008)
                    m.box((0.39, 0.05, 0.06), (0, s * 0.17, 0.02), "wood_dark", bevel=0.008)
                m.box((0.022, 0.3, 0.03), (0, 0, 0.015), "wood_dark", bevel=0.004)
                m.box((0.3, 0.022, 0.03), (0, 0, 0.015), "wood_dark", bevel=0.004)


def finial(m, x, y):
    """Скрещённые причелины с резными концами."""
    for s in (-1, 1):
        strut(m, (x, y - 0.1, s * 0.1), (x, y + 0.34, -s * 0.24), 0.1, 0.035, "wood")
        m.ball(0.055, (x, y + 0.37, -s * 0.27), "wood", 7, 4, (0.45, 1, 1))


def chimney(m, y0, y1, x=1.1, z=-0.5, w=0.52, mats=("stone", "stone_light", "brick", "stone_dark")):
    high = y1 - y0
    m.box((w - 0.03, high, w - 0.03), (x, (y0 + y1) / 2, z), "stone_dark", bevel=0, tint=0.6)
    for k in range(4):
        with m.at((x, (y0 + y1) / 2, z), (0, k * 90, 0)), m.at((0, 0, w / 2 - 0.02)):
            m.relief(w, high, 0.125, 0.22, mats, 0.035, 0.012)
    for size, y in ((w + 0.12, y1 + 0.02), (w + 0.2, y1 + 0.09)):
        m.box((size, 0.075, size), (x, y, z), "stone_light" if size > w + 0.15 else "stone", bevel=0.02, jitter=0.012)
    m.box((w - 0.16, 0.02, w - 0.16), (x, y1 + 0.13, z), "ash", bevel=0, tint=0.5)
    for a in (-1, 1):
        m.box((0.09, 0.1, w * 0.9), (x + a * (w / 2 - 0.05), y1 + 0.17, z), "brick", bevel=0.014, jitter=0.006)


def canopy(m, y=2.5, out=0.85, w=1.5):
    """Навес над дверью на двух подкосах."""
    for s in (-1, 1):
        beam(m, (0.09, 0.1, out), (s * (w / 2 - 0.12), y - 0.02, FRONT + out / 2))
        strut(m, (s * (w / 2 - 0.12), y - 0.62, FRONT + 0.05), (s * (w / 2 - 0.12), y - 0.05, FRONT + out * 0.74), 0.075, 0.075)
    angle = math.degrees(math.atan2(0.34, out))
    with m.at((0, y + 0.22, FRONT + out / 2 + 0.02), (angle, 0, 0)):
        run = math.hypot(out, 0.34) + 0.12
        m.box((w, 0.035, run), (0, 0, 0), "wood_dark", bevel=0.005, tint=0.8)
        shingles(m, w + 0.06, run + 0.04, 0.035, 5, 7, moss=0.25)
        for s in (-1, 1):
            beam(m, (0.035, 0.12, run + 0.04), (s * (w / 2 + 0.03), 0.0, 0))


def dormer(m, x, y=3.22, z=1.28):
    """Слуховое окно со своей двускатной крышей."""
    w, h, rise, back = 0.86, 0.72, 0.36, 1.3
    with m.at((x, y, z)):
        with m.at((0, h / 2, 0)):
            plaster(m, w, h, (-0.2, -0.2, 0.2, 0.24), 0, 1.0, soil=False)
            with m.at((0, 0.02, 0.01)):
                window(m, 0.4, 0.44, (2, 2), shutters=False, box=False)
        for s in (-1, 1):
            with m.at((s * w / 2, h / 2, -back / 2), (0, s * 90, 0)):
                plaster(m, back, h, None, 0, 0.95, soil=False)
            beam(m, (0.11, h + 0.06, 0.11), (s * (w / 2 - 0.02), h / 2, 0))
        m.add(np.array([[(-w / 2, h, 0), (w / 2, h, 0), (0, h + rise, 0)]]), "plaster", 0.95, closed=False)
        beam(m, (w + 0.16, 0.1, 0.12), (0, h + 0.02, 0.02))
        beam(m, (w + 0.1, 0.08, 0.13), (0, 0.02, 0.02))
        run = math.hypot(w / 2 + 0.14, rise * 1.33)
        angle = math.degrees(math.atan2(rise * 1.33, w / 2 + 0.14))
        for s in (-1, 1):
            # Скат: X вдоль конька (в глубь крыши), +Z наружу.
            with m.at((0, h + 0.06, 0.14 - back / 2), (0, s * 90, 0)), m.at((0, rise * 0.34, (w / 2 + 0.14) / 2), (angle, 0, 0)):
                m.box((back + 0.02, 0.035, run), (0, 0, 0), "wood_dark", bevel=0.004, tint=0.75)
                shingles(m, back + 0.05, run + 0.03, 0.035, 4, 7, moss=0.12)
                beam(m, (0.035, 0.12, run + 0.03), (-s * (back / 2 + 0.04), -0.01, 0))
        beam(m, (0.09, 0.07, back + 0.1), (0, h + rise * 1.12, 0.14 - back / 2), mat="roof")


def firewood(m, pos, yaw, w=1.2, rows=5):
    with m.at(pos, (0, yaw, 0)):
        for s in (-1, 1):
            beam(m, (0.06, rows * 0.13 + 0.16, 0.06), (s * (w / 2 + 0.05), rows * 0.065 + 0.08, 0))
        for row in range(rows):
            count = int(w / 0.135)
            for i in range(count):
                r = m.rng.uniform(0.052, 0.066)
                log(m, r, 0.36 + m.rand(0.03), ((i - (count - 1) / 2) * 0.135 + (0.03 if row % 2 else -0.03), 0.065 + row * 0.117, 0), (90, 0, m.rng.uniform(0, 90)))


def ivy(m, x0, x1, y1, z=FRONT, count=420):
    """Плющ по стене: гуще внизу и у края."""
    for k in range(7):
        x = m.rng.uniform(x0, x1)
        path = [(x + m.rand(0.1) * i, 0.1 + i * y1 / 7 * m.rng.uniform(0.7, 1.0), z + 0.03) for i in range(7)]
        m.tube(path, np.linspace(0.016, 0.004, 7), "wood_dark", 5)
    u, v = m.rng.uniform(0, 1, count), m.rng.uniform(0, 1, count) ** 1.25
    keep = v < 0.45 + 0.55 * np.abs(np.sin(u * 7 + 1)) * (0.4 + 0.6 * u)
    # Окно хозяева обрезают.
    keep &= ~((np.abs(x0 + (x1 - x0) * u - 1.2) < 0.36) & (0.15 + v * y1 > 1.12) & (0.15 + v * y1 < 2.02))
    u, v = u[keep], v[keep]
    n = len(u)
    base = np.stack([x0 + (x1 - x0) * u, 0.15 + v * y1, np.full(n, z + 0.03) + m.rng.uniform(0, 0.05, n)], 1)
    a = m.rng.uniform(-1.1, 1.1, n)
    out = np.stack([np.sin(a), -np.cos(a) * 0.8 + 0.2, m.rng.uniform(0.15, 0.6, n)], 1)
    long = m.rng.uniform(0.17, 0.3, (n, 1))
    t = np.linspace(0, 1, 3)[None, :, None]
    paths = base[:, None] + out[:, None] * long[:, None] * t + vec(0, -0.05, -0.05) * t ** 2
    with m.bend(lambda p: np.broadcast_to(m._basis @ vec(0, 0.35, 0.94), p.shape)):
        m.cards(paths, np.broadcast_to(vec(0, 0.3, 0.95), paths.shape), np.repeat(long * 0.4, 3, 1), "twig", m.rng.uniform(0.7, 1.25, (n, 1)) * np.ones(3), m.rng)


# --- Кривизна и тень ------------------------------------------------------

def crooked(m, half, top, sag=0.07, lean=0.02):
    """Старый дом: конёк просел, стены чуть повело. Дверь и окна у земли остаются на месте."""
    phase = m.rng.uniform(0, TAU, 3)

    def bend(p):
        high = smooth(2.3, top, p[:, 1])
        q = p.copy()
        q[:, 1] -= sag * high * np.cos(np.clip(p[:, 0] / half, -1, 1) * math.pi / 2) + 0.012 * high * np.sin(p[:, 0] * 2.1 + phase[0])
        q[:, 0] += lean * high * np.sin(phase[1] + 1) * 2 + 0.01 * high * np.sin(p[:, 2] * 2 + phase[2])
        q[:, 2] += 0.014 * high * np.sin(p[:, 0] * 1.7 + phase[1])
        return q

    return m.warp(bend)


def silhouette(m, boxes, length, half, y0, rise, over=0.32, turned=False, ridge=0.08):
    """Невидимый упрощённый дом, который отбрасывает тень."""
    m.part("Shadow")
    for size, pos in boxes:
        m.box(size, pos, "ash", bevel=0)
    with m.at(rot=(0, 90 if turned else 0, 0)):
        drop = over * rise / half
        run, angle = math.hypot(half + over, rise + drop), math.degrees(math.atan2(rise + drop, half + over))
        for s in (-1, 1):
            m.box((length + 0.6, 0.06, run), (0, y0 + (rise - drop) / 2 - 0.05, s * (half + over) / 2), "ash", (s * angle, 0, 0), bevel=0)
        # Гребень до самого верха кровли: он затеняет теневой скат целиком.
        m.box((length + 0.6, 0.4 + ridge, 0.03), (0, y0 + rise - 0.2 + ridge / 2, 0), "ash", bevel=0)
        for e in (-1, 1):
            m.loft([[(e * length / 2 + q, y0, -half), (e * length / 2 + q, y0, half), (e * length / 2 + q, y0 + rise - 0.12, 0)] for q in (-0.02, 0.02)], "ash")
    m.box((0.5, 1.6, 0.5), (1.1, y0 + rise + 0.0, -0.5), "ash", bevel=0)


# --- Дома -----------------------------------------------------------------

@builder
def cottage_0(name):
    """Фахверк под дранкой, слуховое окно в крыше, поленница у стены."""
    m = Model(name, 501)
    with crooked(m, 2.3, 4.6):
        plinth(m)
        framed(m, BASE + 0.1, 2.52, 1.0, braces="cross", side_windows=(0.0,), window_kw=dict(box=True))
        roof(m, W, FRONT, 2.62, 1.95, moss=0.12)
        for x in (-W / 2 + 0.02, W / 2 - 0.02):
            pediment(m, x, FRONT, 2.62, 1.95, "boards")
        finial(m, -W / 2 - 0.33, 4.62)
        finial(m, W / 2 + 0.33, 4.62)
        dormer(m, -0.5)
        chimney(m, 3.3, 5.05)
    doorway(m)
    lantern(m, (0.74, 2.02, FRONT + 0.2))
    firewood(m, (-W / 2 - 0.24, 0, -0.45), 90, 1.5, 6)
    silhouette(m, [((W, 2.6, D - 0.1), (0, 1.3, 0)), ((1.0, 1.0, 1.0), (-0.5, 3.6, 0.75))], W, FRONT, 2.62, 1.95)
    return m


@builder
def cottage_1(name):
    """Два этажа: верхний нависает над улицей на выпусках балок, фронтон смотрит на дорогу."""
    m = Model(name, 502)
    out = 0.34
    y1, y2 = 2.42, 4.3
    with crooked(m, 2.4, 6.2, 0.05, 0.03):
        plinth(m)
        framed(m, BASE + 0.1, y1 - 0.06, 0.95, braces="corner", damage=0.5, window_y=1.42, window_kw=dict(box=False, panes=(3, 4)))
        for x in np.linspace(-W / 2 + 0.12, W / 2 - 0.12, 9):
            beam(m, (0.12, 0.14, D + out + 0.22), (x, y1 + 0.1, out / 2 + 0.03))
        # Перекрытие: доски снизу, торец закрыт обвязкой.
        for i in range(12):
            wide = (D + out + 0.04) / 12
            m.box((W + 0.02, 0.03, wide - 0.004), (0, y1 + 0.185, -FRONT - 0.02 + (i + 0.5) * wide), ("wood", "wood_dark")[i % 2], bevel=0.004, tint=0.85)
        m.box((W - 0.1, 0.36, D - 0.1), (0, y1 + 0.08, 0), "plaster", bevel=0, tint=0.6)
        for z in (-FRONT, FRONT + out):
            beam(m, (W + 0.12, 0.15, 0.17), (0, y1 + 0.25, z))
        for s in (-1, 1):
            beam(m, (0.17, 0.15, D + out), (s * W / 2, y1 + 0.25, out / 2))
        with m.at((0, 0, out / 2)):
            framed(m, y1 + 0.24, y2, 1.05, windows=(-1.2, 0.0, 1.2), door=False, braces="slant", depth=FRONT + out / 2, side_windows=(0.0,), window_y=3.42, window_kw=dict(panes=(2, 3)))
            with m.at(rot=(0, 90, 0)):
                roof(m, D + out, W / 2, y2 + 0.1, 1.75, moss=0.0)
                for x in (-(D + out) / 2 + 0.02, (D + out) / 2 - 0.02):
                    pediment(m, x, W / 2, y2 + 0.1, 1.75, "plaster", 1.05)
                finial(m, -(D + out) / 2 - 0.33, y2 + 1.85)
        chimney(m, 4.6, 6.75)
    doorway(m, arch=True)
    lantern(m, (-0.74, 2.0, FRONT + 0.2))
    # Вывеска пекарни на кронштейне.
    with m.at((-1.86, 2.2, FRONT + 0.1)):
        m.tube([(0, 0, 0), (0, 0.02, 0.62)], 0.014, "iron", 6)
        m.tube([(0, -0.25, 0), (0, -0.12, 0.2), (0, 0.0, 0.34)], 0.01, "iron", 6)
        with m.at((0, -0.27, 0.42), (0, 90, 0)):
            m.box((0.44, 0.3, 0.03), (0, 0, 0), "wood", bevel=0.01)
            for z in (-1, 1):
                m.ball(0.12, (0, 0, z * 0.016), "straw", 10, 5, (1, 0.62, 0.16), tint=(1.05, 0.72, 0.42))
        for z in (0.26, 0.58):
            m.tube([(0, 0.01, z), (0, -0.13, z)], 0.005, "iron", 4)
    silhouette(m, [((W, y1, D - 0.1), (0, y1 / 2, 0)), ((W, y2 - y1, D + out - 0.1), (0, (y1 + y2) / 2, out / 2))], D + out, W / 2, y2 + 0.1, 1.75, turned=True)
    return m


@builder
def cottage_2(name):
    """Каменный дом под соломой, по стене вьётся плющ."""
    m = Model(name, 503)
    top = 2.42
    thick = 0.05
    with crooked(m, 2.3, 4.7, 0.08, 0.0):
        for name_, pos, yaw, w in sides(m):
            with m.at(pos, (0, yaw, 0)), m.at((0, top / 2, 0)):
                holes = ((-1.2, 1.45), (1.2, 1.45)) if name_ == "front" else ((0, 1.45),) if name_ in ("left", "right") else ()
                m.box((w, top, 0.02), (0, 0, -0.14), "stone_dark", bevel=0, tint=0.5) if name_ != "front" else None

                def skip(u, v):
                    y = v + top / 2
                    return (name_ == "front" and abs(u) < 0.57 and y < 2.14) or any(abs(u - x) < 0.31 and abs(y - q) < 0.36 for x, q in holes)

                # Раствор между камнями, с проёмами.
                xs = np.linspace(-w / 2, w / 2, 45)
                ys = np.linspace(-top / 2, top / 2, 29)
                x, y = np.meshgrid(xs, ys)
                p = np.stack([x, y, np.full(x.shape, 0.012)], -1)
                quads = [[p[j, i], p[j, i + 1], p[j + 1, i + 1], p[j + 1, i]] for j in range(28) for i in range(44)
                         if not ((name_ == "front" and abs((xs[i] + xs[i + 1]) / 2) < 0.48 and (ys[j] + ys[j + 1]) / 2 + top / 2 < 2.05)
                                 or any(abs((xs[i] + xs[i + 1]) / 2 - a) < 0.27 and abs((ys[j] + ys[j + 1]) / 2 + top / 2 - b) < 0.32 for a, b in holes))]
                q = np.array(quads)
                m.add(np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]]), "stone_light", 0.62, closed=False)
                rubble(m, w, top, 0.17, 0.29, skip, ("stone", "stone_light", "stone_light", "stone", "stone_dark"), thick)
                for x_, y_ in holes:
                    with m.at((x_, y_ - top / 2, 0.03)):
                        window(m, box=name_ == "front")
        # Угловые камни вперевязку.
        for sx in (-1, 1):
            for sz in (-1, 1):
                for k in range(9):
                    long = k % 2
                    m.box((0.42 if long else 0.24, 0.255, 0.24 if long else 0.42), (sx * (W / 2 + 0.035 - (0.21 if long else 0.12)), 0.14 + k * 0.268, sz * (FRONT + 0.035 - (0.12 if long else 0.21))),
                          ("stone_light", "stone")[m.rng.integers(2)], bevel=0.025, jitter=0.014, vary=0.12)
        for sz in (-1, 1):
            beam(m, (W + 0.1, 0.14, 0.2), (0, top + 0.07, sz * (FRONT - 0.03)))
        roof(m, W, FRONT, 2.56, 1.95, "thatch", over=0.36)
        for x in (-W / 2 + 0.02, W / 2 - 0.02):
            pediment(m, x, FRONT, 2.5, 1.95, "boards")
        chimney(m, 3.4, 5.1)
    doorway(m, wall=0.02)
    lantern(m, (0.74, 1.98, FRONT + 0.24))
    ivy(m, 0.75, W / 2 + 0.05, 2.5, FRONT + thick, 520)
    for _ in range(60):
        x = m.rand(W / 2)
        if abs(x) > 0.8:
            grass_tuft(m, x, FRONT + 0.1 + m.rng.uniform(0, 0.1), m.rng.uniform(0.12, 0.26), ("grass", "leaf")[m.rng.integers(2)], 5)
    silhouette(m, [((W, 2.6, D - 0.06), (0, 1.3, 0))], W, FRONT, 2.7, 1.98, 0.36, ridge=0.28)
    return m


@builder
def cottage_3(name):
    """Дом Гордея: фахверк под соломой, штукатурка сыплется, у стены инструмент."""
    m = Model(name, 504)
    with crooked(m, 2.3, 4.7, 0.1, 0.035):
        plinth(m)
        framed(m, BASE + 0.1, 2.44, 0.86, braces="corner", side_windows=(0.0,), damage=0.95, window_kw=dict(box=False, panes=(2, 2)))
        roof(m, W, FRONT, 2.54, 1.95, "thatch", over=0.36)
        for x in (-W / 2 + 0.02, W / 2 - 0.02):
            pediment(m, x, FRONT, 2.5, 1.95, "plaster", 0.86)
        chimney(m, 3.4, 5.05, mats=("brick", "brick", "stone_dark"))
    doorway(m, arch=True)
    firewood(m, (W / 2 + 0.24, 0, -0.5), 90, 1.6, 7)
    # Лопата и грабли у стены.
    for x, tilt in ((1.72, 6), (1.86, -5)):
        with m.at((x, 0.05, FRONT + 0.16), (-7, 0, tilt)):
            m.tube([(0, 0.05, 0), (0.006, 0.7, 0), (0, 1.35, 0)], 0.016, "wood_light", 7)
            if tilt > 0:
                m.box((0.17, 0.25, 0.012), (0, 1.42, 0), "iron", bevel=0.004, taper=(1.15, 1))
            else:
                m.box((0.36, 0.035, 0.03), (0, 1.36, 0), "wood", bevel=0.006)
                for k in range(7):
                    m.box((0.012, 0.012, 0.1), (-0.15 + k * 0.05, 1.36, 0.05), "wood_light", bevel=0.002)
    silhouette(m, [((W, 2.55, D - 0.1), (0, 1.27, 0))], W, FRONT, 2.66, 1.98, 0.36, ridge=0.28)
    return m


@builder
def cottage_4(name):
    """Сруб: брёвна в обло, мох в пазах, фронтон с резными причелинами на улицу."""
    m = Model(name, 505)
    r = 0.115
    step = r * 1.78
    rows = 12
    y0 = 0.3
    with crooked(m, 2.3, 4.9, 0.05, 0.02):
        for name_, pos, yaw, w in sides(m, FRONT + 0.03, W / 2 + 0.03):
            with m.at(pos, (0, yaw, 0)):
                for part in (((-w / 2, -0.45), (0.45, w / 2)) if name_ == "front" else ((-w / 2, w / 2),)):
                    with m.at(((part[0] + part[1]) / 2, 0.14, 0)):
                        rubble(m, part[1] - part[0], 0.34, 0.17, 0.3)
                half = w / 2
                holes = [(-1.2, 1.5, 0.36, 0.4), (1.2, 1.5, 0.36, 0.4)] if name_ == "front" else [(0.0, 1.5, 0.36, 0.4)] if name_ in ("left", "right") else []
                if name_ == "front":
                    holes = holes + [(0.0, 1.05, 0.52, 1.13)]
                lift = step / 2 if name_ in ("left", "right") else 0
                for k in range(rows):
                    y = y0 + r + k * step + lift
                    cuts = [(-half - 0.26, half + 0.26)]
                    for x, q, a, b in holes:
                        if abs(y - q) < b + r * 0.55:
                            cuts = [c for p, s in cuts for c in ((p, min(s, x - a)), (max(p, x + a), s)) if c[1] - c[0] > 0.02]
                    for a, b in cuts:
                        t = np.linspace(a, b, max(3, round((b - a) / 0.3)))
                        bow = m.rand(0.008)
                        m.tube([(x, y + bow * math.sin((x - a) / (b - a) * 3.1), -0.09) for x in t], r * (1 + m.rng.uniform(-0.05, 0.05, len(t))), "wood", 8, tint=0.92 + m.rand(0.1), vary=0.1)
                        for e, d in ((a, -1), (b, 1)):
                            for i, tone in enumerate((0.95, 1.2, 0.9)):
                                m.cylinder(r * (0.98 - i * 0.3), 0.006, (e + d * (0.002 + i * 0.003), y, -0.09), (0, 0, 90), "wood_light", 9, bevel=0.001, tint=tone)
                        # Мох в пазу.
                        m.tube([(x, y + step / 2, -0.03 + m.rand(0.008)) for x in t], 0.026, "straw", 5, tint=(0.55, 0.62, 0.32), vary=0.2)
                for x, q, a, b in holes:
                    if b < 1:
                        with m.at((x, q, 0.015)):
                            window(m, box=name_ == "front", mat="wood")
        top = y0 + rows * step + 0.1
        with m.at(rot=(0, 90, 0)):
            roof(m, D, W / 2, top, 1.75, moss=0.42)
            for x in (-D / 2 - 0.02, D / 2 + 0.02):
                pediment(m, x, W / 2, top - 0.04, 1.75, "boards")
            for x in (-D / 2 - 0.33, D / 2 + 0.33):
                finial(m, x, top + 1.72)
            # Резные полотенца на причелинах.
        for s in (-1, 1):
            for k in range(9):
                t = (k + 0.5) / 9
                m.lathe([(0.045, -0.012), (0.05, 0), (0.045, 0.012)], 9, (s * (W / 2 + 0.2) * (1 - t), top - 0.33 + (1.75 + 0.28) * t, FRONT + 0.355), (90, 0, 0), "wood_light")
        chimney(m, 3.2, 5.15)
    # Стены изнутри, чтобы в пазы не было видно неба.
    for s in (-1, 1):
        m.box((0.02, 2.4, D - 0.3), (s * (W / 2 - 0.16), 1.5, 0), "ash", bevel=0)
    m.box((W - 0.3, 2.4, 0.02), (0, 1.5, -FRONT + 0.16), "ash", bevel=0)
    doorway(m, wall=0.0)
    canopy(m, 2.52, 0.8)
    lantern(m, (0.0, 2.36, FRONT + 0.62))
    silhouette(m, [((W, top, D - 0.06), (0, top / 2, 0))], D, W / 2, top + 0.02, 1.75, turned=True)
    return m
