"""Выпечка и снедь на прилавке Марты."""
import math

import numpy as np

from modelkit import TAU, ellipse, vec
from sculpt import ellipsoid, smin

PALE, GOLD, DARK, FLOUR = (np.array(c) for c in ((0.80, 0.56, 0.28), (0.60, 0.27, 0.075), (0.24, 0.075, 0.02), (0.86, 0.78, 0.62)))


def _crust(m, field, low, high, cell, cuts, top, flour=0.35):
    """Запечённая корка: темнее сверху, светлая в надрезах, припудрена мукой."""
    seed = m.rng.uniform(0, 50, 3)
    def paint(p):
        q = p * 60 + seed
        spot = np.sin(q[:, 0] + 2 * np.sin(q[:, 2] * 0.7)) * np.sin(q[:, 1] * 1.3 + q[:, 2]) * 0.5 + 0.5
        bake = np.clip((p[:, 1] - low[1]) / (top - low[1]), 0, 1)
        color = PALE + (GOLD - PALE) * np.clip(bake * 2.2, 0, 1)[:, None]
        color = color + (DARK - color) * (np.clip(bake - 0.62, 0, 1) * 1.1 + 0.16 * spot * bake)[:, None]
        open_ = np.clip(1 - cuts(p) / 0.011, 0, 1)[:, None]
        color = color + (PALE * 1.06 - color) * open_
        dust = np.clip(spot * 1.6 - 0.9, 0, 1) * flour * np.clip(bake * 2 - 1, 0, 1)
        return color + (FLOUR - color) * dust[:, None]
    def scored(p):
        c = np.clip(1 - cuts(p) / 0.01, 0, 1)
        return field(p) + 0.011 * c - 0.004 * np.clip(1 - np.abs(cuts(p) - 0.014) / 0.008, 0, 1) + 0.0012 * np.sin(p[:, 0] * 90 + seed[0]) * np.sin(p[:, 2] * 80 + seed[1])
    with m.soft(70):
        m.sculpt(scored, low, high, cell, "crust", paint)


def round_loaf(m, pos, r=0.12, yaw=0, style="cross"):
    h = r * 0.72
    def field(p):
        return np.maximum(ellipsoid(p, (0, h * 0.42, 0), (r, h * 0.62, r)), -p[:, 1])
    def cuts(p):
        if style == "cross":
            return np.minimum(np.abs(p[:, 0]), np.abs(p[:, 2])) + np.clip(np.hypot(p[:, 0], p[:, 2]) - r * 0.68, 0, 1) + (p[:, 1] < h * 0.5)
        ring = np.abs(np.hypot(p[:, 0], p[:, 2]) - r * 0.5)
        return ring + (p[:, 1] < h * 0.5)
    with m.at(pos, (0, yaw, 0)):
        _crust(m, field, (-r * 1.1, -0.01, -r * 1.1), (r * 1.1, h * 1.15, r * 1.1), r / 15, cuts, h)


def long_loaf(m, pos, length=0.34, r=0.05, yaw=0, tilt=0):
    """Батон вдоль Z с косыми надрезами."""
    def field(p):
        k = np.sqrt(np.clip(1 - (p[:, 2] / (length / 2)) ** 2, 0.0, 1)) ** 0.55
        return np.maximum((np.hypot(p[:, 0], (p[:, 1] - r * 0.72) * 1.12) - r * k) * 0.8, np.abs(p[:, 2]) - length / 2)
    def cuts(p):
        t = (p[:, 2] + p[:, 0] * 0.9) / 0.062
        return np.abs(t - np.round(t)) * 0.05 + np.clip(np.abs(p[:, 2]) - length * 0.38, 0, 1) + np.clip(np.abs(p[:, 0]) - r * 0.62, 0, 1) + (p[:, 1] < r)
    with m.at(pos, (tilt, yaw, 0)):
        _crust(m, field, (-r * 1.2, -r * 0.4, -length * 0.53), (r * 1.2, r * 1.8, length * 0.53), 0.0065, cuts, r * 1.6)


def bun(m, pos, r=0.042):
    def field(p):
        return np.maximum(ellipsoid(p, (0, r * 0.45, 0), (r, r * 0.72, r)), -p[:, 1])
    with m.at(pos, (m.rand(8), m.rng.uniform(0, 360), m.rand(8))):
        _crust(m, field, (-r * 1.1, -0.006, -r * 1.1), (r * 1.1, r * 1.3, r * 1.1), r / 8, lambda p: np.full(len(p), 1.0), r * 1.2, 0.1)


def pretzel(m, pos, size=0.085, rot=(0, 0, 0)):
    t = np.linspace(0, 1, 30)
    # Узел: два уха и перекрещенные концы.
    a = np.linspace(-0.82 * math.pi, 0.82 * math.pi, 22)
    big = [(1.0 * math.sin(q) * (1.05 - 0.12 * math.cos(q)), 0.75 * math.cos(q), 0) for q in a]
    left = [(-0.05, -0.42, 0.14), (0.38, 0.1, 0.16), (0.5, 0.52, 0.16)]
    right = [(0.05, -0.42, -0.02), (-0.38, 0.1, 0.16), (-0.5, 0.52, 0.16)]
    path = np.array([*reversed(right), *big, *left]) * size
    radii = np.r_[np.linspace(0.1, 0.15, 3), 0.15 + 0.06 * np.cos(a * 0.55) ** 2, np.linspace(0.15, 0.1, 3)] * size
    with m.at(pos, rot), m.soft(80):
        m.tube(path, radii, "crust", 7, tint=tuple(DARK * 0.55 + GOLD * 0.5))
        for _ in range(16):
            q = m.rng.integers(3, 24)
            p = path[q] + vec(m.rand(0.012), m.rand(0.01), radii[q] * 0.92)
            m.box((0.005, 0.004, 0.004), p, "paper", tuple(m.rng.uniform(0, 90, 3)), bevel=0)


def pie(m, pos, r=0.1):
    """Открытый пирог: защипанный край, ягодная начинка, решётка из теста."""
    x, y, z = pos
    n = 180
    a = np.arange(n) / n * TAU
    crimp = np.cos(a * 18)
    def ring(q, h, wave=0.0):
        k = r * q * (1 + 0.022 * wave * crimp)
        return np.stack([np.cos(a) * k, np.full(n, h) + 0.0035 * wave * crimp, np.sin(a) * k], 1)
    with m.at(pos, (0, m.rng.uniform(0, 360), 0)):
        m.lathe([(r * 0.78, 0.0), (r * 0.97, 0.026), (r * 1.0, 0.027), (r * 0.99, 0.022), (r * 0.8, -0.002)], 20, mat="iron", tint=1.3, caps=False)
        with m.soft(75):
            tones = [PALE * 0.8, GOLD * 1.05, GOLD * 1.1, DARK * 1.45, GOLD * 1.15, PALE * 0.9]
            rings = [ring(0.8, 0.004), ring(0.95, 0.026), ring(1.05, 0.034, 1), ring(1.0, 0.046, 1), ring(0.9, 0.044, 0.5), ring(0.84, 0.03)]
            faces = []
            for i in range(len(rings) - 1):
                p, q = rings[i], rings[i + 1]
                p2, q2 = np.roll(p, -1, 0), np.roll(q, -1, 0)
                tint = np.broadcast_to(np.stack([tones[i], tones[i + 1], tones[i + 1]]), (n, 3, 3)), np.broadcast_to(np.stack([tones[i], tones[i + 1], tones[i]]), (n, 3, 3))
                faces.append((np.stack([p, q, q2], 1), tint[0]))
                faces.append((np.stack([p, q2, p2], 1), tint[1]))
            m.add(np.concatenate([f[0] for f in faces]), "crust", np.concatenate([f[1] for f in faces]), closed=False, both=True)
            m.lathe([(r * 0.88, 0.034), (r * 0.5, 0.0375), (0, 0.039)], 20, mat="apple", tint=(0.34, 0.05, 0.045), caps=False)
            for _ in range(26):
                q, t = r * 0.78 * math.sqrt(m.rng.random()), m.rng.uniform(0, TAU)
                m.ball(r * m.rng.uniform(0.06, 0.085), (math.cos(t) * q, 0.0385, math.sin(t) * q), "apple", 5, 4, tint=tuple(vec(0.42, 0.06, 0.08) * m.rng.uniform(0.7, 1.4)))
            for turn in (0, 90):
                with m.at((0, 0, 0), (0, turn, 0)):
                    for i in range(-2, 3):
                        u = i * r * 0.34
                        half = math.sqrt(max((r * 0.9) ** 2 - u * u, 0))
                        t = np.linspace(-1, 1, 15)
                        weave = 0.0032 * np.cos((t * half / (r * 0.34) + (i % 2) + (turn == 90)) * math.pi)
                        path = np.stack([np.full(15, u), 0.0485 + weave - 0.005 * np.abs(t) ** 4, t * half], 1)
                        m.tube(path, r * 0.072, "crust", 6, 0.42, tint=tuple(GOLD * m.rng.uniform(1.0, 1.15)))


def apple(m, pos, r=0.05, color=None):
    """Яблоко с ямкой, черешком и румяным боком."""
    color = np.array(color if color is not None else ((0.72, 0.1, 0.07), (0.8, 0.22, 0.09), (0.62, 0.66, 0.18))[m.rng.integers(3)])
    pale = np.array((0.84, 0.72, 0.26))
    n, rows = 20, 15
    t = np.linspace(0.0, math.pi, rows)[:, None]
    a = (np.arange(n + 1) / n * TAU)[None]
    lobes = 1 + 0.03 * np.cos(a * 5) * np.sin(t / 2) ** 2
    q = np.sin(t) * (1 + 0.08 * np.cos(t)) * lobes
    h = np.cos(t) * 0.93 - 0.3 * np.exp(-(t / 0.36) ** 2) + 0.16 * np.exp(-((math.pi - t) / 0.3) ** 2)
    p = np.stack(np.broadcast_arrays(np.cos(a) * q, h, np.sin(a) * q), -1) * r
    blush = np.clip(0.62 + 0.55 * np.cos(a - 1) * np.sin(t) + 0.12 * np.sin(a * 17), 0, 1) * np.clip(t / 0.6, 0, 1)
    c = pale + (color - pale) * blush[..., None]
    quad = lambda g: np.concatenate([np.stack([g[:-1, :-1], g[:-1, 1:], g[1:, 1:]], 2), np.stack([g[:-1, :-1], g[1:, 1:], g[1:, :-1]], 2)]).reshape(-1, 3, 3)
    with m.at(pos, (m.rand(35), m.rng.uniform(0, 360), m.rand(35))):
        m.add(quad(p), "apple", quad(c))
        m.tube([(0, r * 0.55, 0), (r * 0.04, r * 0.95, 0), (r * 0.16, r * 1.22, 0)], r * 0.05, "wood_dark", 4)


def basket(m, pos, r=0.17, h=0.11, yaw=0):
    """Плетёная корзина: прутья обвивают стойки."""
    stakes = 18
    with m.at(pos, (0, yaw, 0)):
        m.cylinder(r * 0.8, 0.012, (0, 0.006, 0), mat="straw", n=14, tint=(0.6, 0.42, 0.25))
        rows = 9
        a = np.linspace(0, TAU, stakes * 4 + 1)
        for k in range(rows):
            v = (k + 0.5) / rows
            q = r * (0.8 + 0.22 * v) + 0.006 * np.cos(a * stakes / 2 + k * math.pi)
            path = np.stack([np.cos(a) * q, np.full(len(a), 0.008 + v * h), np.sin(a) * q], 1)
            m.tube(path, 0.0068, "straw", 4, tint=tuple(vec(0.78, 0.55, 0.32) * m.rng.uniform(0.8, 1.15)))
        for i in range(stakes):
            t = (i + 0.5) / stakes * TAU
            m.tube([(math.cos(t) * r * 0.8, 0, math.sin(t) * r * 0.8), (math.cos(t) * r * 1.02, h, math.sin(t) * r * 1.02)], 0.005, "straw", 4, tint=(0.6, 0.42, 0.25))
        t = np.linspace(0, TAU, 61)
        for turn in (0, math.pi):
            m.tube(np.stack([np.cos(t) * (r * 1.02 + 0.006 * np.cos(t * 15 + turn)), h + 0.004 + 0.006 * np.sin(t * 15 + turn), np.sin(t) * (r * 1.02 + 0.006 * np.cos(t * 15 + turn))], 1), 0.008, "straw", 5, tint=(0.72, 0.5, 0.28))


def cheese(m, pos, r=0.1, h=0.07):
    """Голова сыра с вырезанным ломтем."""
    n, gap = 40, 0.95
    a = np.linspace(gap / 2, TAU - gap / 2, n)
    with m.at(pos, (0, 200, 0)), m.soft(50):
        rim = [(0.94, 0), (1, 0.12), (1, 0.88), (0.94, 1), (0, 1)]
        m.loft([[(math.cos(t) * r * k, h * v, math.sin(t) * r * k) for t in a] for k, v in rim], "crust", wrap=False, both=True, caps=False, tint=(0.82, 0.46, 0.1))
        for t in (a[0], a[-1]):
            d = vec(math.cos(t), 0, math.sin(t)) * r
            m.add(np.array([[vec(0, 0, 0), d, d + vec(0, h, 0)], [vec(0, 0, 0), d + vec(0, h, 0), vec(0, h, 0)]]), "crust", (0.95, 0.72, 0.3), closed=False, both=True)


def counter_goods(m):
    """Всё, что лежит на прилавке (доска на высоте 0.95, покупатель со стороны -Z)."""
    top = 0.952
    # Скатерть под пирогами.
    def runner(u, v):
        z = -0.43 + 0.8 * v
        drop = np.clip(0.07 - v, 0, 1) / 0.07
        return -1.06 + 0.78 * u, top + 0.004 + 0.002 * np.sin(u * 30) * np.sin(v * 20) - 0.16 * drop, np.where(v < 0.07, -0.385 - 0.01 * np.sin(u * 20), z)
    with m.flutter(lambda p: np.clip(top - p[:, 1], 0, 1) * 1.2):
        m.sheet(runner, 40, 60, "linen")
    for x, z, r in ((-0.9, -0.2, 0.115), (-0.62, -0.19, 0.105), (-0.78, 0.07, 0.11), (-0.48, 0.06, 0.1)):
        pie(m, (x, top + 0.008, z), r)
    # Круглые хлебы горкой.
    for x, y, z, r, style in ((-0.14, 0, -0.17, 0.115, "cross"), (0.1, 0, -0.14, 0.11, "ring"), (-0.02, 0, 0.1, 0.12, "cross"), (0.01, 0.075, -0.06, 0.1, "cross")):
        round_loaf(m, (x, top + y, z), r, m.rng.uniform(0, 90), style)
    # Корзина с батонами и миска булочек.
    basket(m, (0.47, top, 0.02), 0.185, 0.12)
    for i, (x, z) in enumerate(((-0.07, 0.03), (0.0, -0.02), (0.07, 0.03), (-0.035, 0.0), (0.04, 0.0))):
        long_loaf(m, (0.47 + x, top + (0.075 if i < 3 else 0.14), 0.02 + z), 0.36, 0.045, m.rand(16), m.rand(5))
    for i in range(6):
        t = i / 5 * TAU
        k = 0.055 if i < 5 else 0
        bun(m, (0.45 + math.cos(t) * k, top + (0 if i < 5 else 0.045), -0.28 + math.sin(t) * k))
    cheese(m, (0.82, top, -0.17))
    # Кренделя на стойке.
    with m.at((0.98, top, 0.17)):
        m.cylinder(0.05, 0.02, (0, 0.01, 0), mat="wood_dark", n=10)
        m.cylinder(0.009, 0.36, (0, 0.19, 0), mat="wood_dark", n=6)
        m.cylinder(0.008, 0.3, (0, 0.32, 0), (0, 0, 90), "wood_dark", 6)
        for x in (-0.11, -0.05, 0.05, 0.11):
            pretzel(m, (x, 0.255, -0.004), 0.08, (0, 78 + m.rand(8), 0))
