"""Лица, волосы, кисти и ткань одежды.

Головы и кисти вылеплены полем расстояний (sculpt.py), волосы — пряди-карточки,
растущие по поверхности черепа, ткань — частые сечения со складками и заломами.
"""
import math

import numpy as np

import rig
from modelkit import TAU, ellipse, vec
from sculpt import capsule, carve, ellipsoid, settle, slab, smin

# Линейные цвета волос; ключи — прежние имена материалов.
HAIR = {
    "wood_dark": (0.075, 0.042, 0.024), "wood": (0.16, 0.085, 0.042), "stone": (0.27, 0.25, 0.235), "stone_light": (0.52, 0.5, 0.47),
    "brick": (0.25, 0.075, 0.026), "straw": (0.52, 0.34, 0.15), "ash": (0.028, 0.023, 0.024), "leather": (0.12, 0.06, 0.03),
}
IRIS = {"brown": (0.16, 0.075, 0.03), "blue": (0.13, 0.27, 0.42), "green": (0.16, 0.24, 0.12), "grey": (0.24, 0.29, 0.32)}
# Линейная яркость материалов hair и eye (0.8 в sRGB): оттенок делится на неё.
BASE = 0.604
EYE, EYE_R = vec(0.0405, 1.6385, 0.0835), 0.0165


SOLID = lambda p: np.ones(len(p))


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def wobble(p, scale, seed=0.0):
    """Дешёвый гладкий шум около нуля."""
    q = p * scale + seed
    return (np.sin(q[..., 0] * 1.7 + np.sin(q[..., 1] * 1.3)) + np.sin(q[..., 1] * 2.1 + np.sin(q[..., 2] * 1.9)) + np.sin(q[..., 2] * 1.6 + np.sin(q[..., 0] * 2.3))) / 3


# --- Лицо -----------------------------------------------------------------

def face_field(nose=1.0, width=1.0, jaw=1.0, chin=1.0, cheek=0.0, age=0.0, soft=False, seed=0.0):
    """Голова лицом к +Z: темя на 1.775, подбородок на 1.486."""
    hollow = 0 if soft else 0.5 * age + cheek

    def field(p):
        q = np.stack([np.abs(p[..., 0]), p[..., 1], p[..., 2]], -1)
        f = ellipsoid(q, (0, 1.684, -0.012), (0.104 * width, 0.094, 0.121))
        f = smin(f, ellipsoid(q, (0, 1.605, 0.018), (0.088 * width, 0.115, 0.084)), 0.03)
        f = smin(f, ellipsoid(q, (0, 1.545 + 0.02 * (1 - min(jaw, 1)), 0.034), (0.069 * jaw, 0.056, 0.064)), 0.028)
        f = smin(f, capsule(q, (0.071 * jaw, 1.562, 0.0), (0.024 * jaw, 1.505, 0.072), 0.02, 0.017), 0.022)
        f = smin(f, ellipsoid(q, (0.007, 1.503, 0.083), (0.022 * chin * jaw, 0.018, 0.0195 * chin)), 0.02)
        f = smin(f, ellipsoid(q, (0.06 * width, 1.606, 0.062), (0.027, 0.019, 0.027)), 0.024)
        f = smin(f, capsule(q, (0, 1.36, -0.022), (0, 1.56, -0.012), 0.06, 0.054), 0.028)
        # Кадык и мышцы шеи.
        f = smin(f, capsule(q, (0.012, 1.405, 0.03), (0.07, 1.57, -0.02), 0.009, 0.013), 0.022)
        if not soft:
            f = smin(f, ellipsoid(q, (0, 1.455, 0.04), (0.01, 0.014, 0.011)), 0.014)
        brow = 0.0062 if soft else 0.0115
        f = smin(f, capsule(q, (0.012, 1.6655, 0.0985), (0.068, 1.667, 0.074), brow, brow * 0.8), 0.018)
        f = carve(f, ellipsoid(q, (0.041, 1.639, 0.114), (0.028, 0.0155, 0.021)), 0.014)
        f = carve(f, ellipsoid(q, (0.073 * width, 1.567, 0.074), (0.019, 0.026, 0.012)), 0.02 + 0.012 * hollow) if hollow > 0.2 else f
        # Нос: спинка, кончик, крылья, ноздри.
        out = 0.008 * (nose - 1)
        f = smin(f, capsule(q, (0, 1.658, 0.0985), (0, 1.609, 0.126 + out), 0.0085, 0.0112), 0.012)
        f = smin(f, ellipsoid(q, (0, 1.6035, 0.1275 + out), (0.0125 * nose, 0.0112, 0.0125)), 0.007)
        f = smin(f, ellipsoid(q, (0.0135 * nose, 1.5985, 0.1135), (0.0085, 0.0085, 0.0125)), 0.0055)
        f = carve(f, ellipsoid(q, (0.0074 * nose, 1.5905, 0.1215 + out * 0.5), (0.0036, 0.0055, 0.0058)), 0.003)
        # Рот: валик вокруг губ, желобок, губы.
        f = smin(f, ellipsoid(q, (0, 1.556, 0.086), (0.037, 0.026, 0.0205)), 0.014)
        f = carve(f, capsule(q, (0, 1.587, 0.119), (0, 1.5665, 0.1145), 0.0028, 0.0036), 0.006)
        full = 1.45 if soft else 0.95
        f = smin(f, capsule(q, (0.0045, 1.5598, 0.1052), (0.0245, 1.5548, 0.0925), 0.0047 * full, 0.0024), 0.0035)
        f = smin(f, capsule(q, (0.0, 1.5478, 0.1036), (0.0215, 1.5522, 0.0935), 0.0056 * full, 0.0026), 0.004)
        f = carve(f, capsule(q, (0, 1.5538, 0.1125), (0.026, 1.5543, 0.0985), 0.0016, 0.001), 0.0025)
        f = carve(f, ellipsoid(q, (0, 1.5325, 0.1045), (0.02, 0.0055, 0.006)), 0.008)
        # Веки поверх глазного яблока и разрез глаза.
        f = smin(f, np.linalg.norm(q - EYE, axis=-1) - (EYE_R + 0.003), 0.005)
        slit = np.hypot((q[..., 0] - EYE[0]) / 0.0172, (q[..., 1] - EYE[1] - 0.0006 + (q[..., 0] - EYE[0]) * -0.04) / (0.0088 if soft else 0.0071))
        opening = np.maximum((slit - 1) * 0.0078, EYE[2] - q[..., 2])
        f = carve(f, opening, 0.0016)
        # Ухо: раковина с завитком и мочкой.
        e = q - vec(0.101 * width, 1.632, -0.012)
        turn = np.stack([e[..., 0] * 0.9 - e[..., 2] * -0.43, e[..., 1], e[..., 2] * 0.9 + e[..., 0] * -0.43], -1)
        ear = ellipsoid(turn, (0.004, 0.002, -0.004), (0.0085, 0.032, 0.0205))
        ear = carve(ear, ellipsoid(turn, (0.0125, 0.005, -0.002), (0.0075, 0.0205, 0.0125)), 0.004)
        ear = smin(ear, capsule(turn, (0.0095, 0.018, -0.007), (0.0085, -0.012, -0.007), 0.0032), 0.004)
        ear = smin(ear, ellipsoid(turn, (0.003, -0.026, 0.003), (0.0055, 0.0085, 0.008)), 0.006)
        f = smin(f, ear, 0.006)
        # Возраст: складки лба, носогубные складки, мешки под глазами. Небольшая несимметрия есть у всех.
        front = smooth(0.05, 0.09, q[..., 2])
        if age:
            lines = np.sin((q[..., 1] - 1.69 + 0.006 * np.cos(q[..., 0] * 30)) * TAU / 0.0125) * smooth(1.685, 1.692, q[..., 1]) * smooth(1.728, 1.718, q[..., 1]) * smooth(0.075, 0.045, q[..., 0])
            f = f + 0.0009 * age * lines * front
            f = carve(f, capsule(q, (0.02, 1.594, 0.112), (0.036, 1.553, 0.099), 0.0014 + 0.0012 * age), 0.007)
            f = smin(f, ellipsoid(q, (0.041, 1.6215, 0.092), (0.016, 0.0035 + 0.002 * age, 0.006)), 0.006)
        elif not soft:
            f = carve(f, capsule(q, (0.021, 1.594, 0.1135), (0.035, 1.558, 0.101), 0.001), 0.007)
        return f + 0.0011 * wobble(p, 26, seed) + 0.0004 * wobble(p, 75, seed + 3)

    return field


def face_paint(hair, stubble, scalp, soft, tone, age, seed):
    """Кожа: румянец, губы, тень щетины, веснушки; под волосами — цвет волос."""
    skin = np.array([0.571, 0.274, 0.147])
    under = np.array(HAIR[hair]) / skin

    def paint(p):
        x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]
        c = np.ones((len(p), 3)) * tone
        spot = lambda a, r: np.exp(-(np.linalg.norm((np.stack([x, y, z], 1) - a) / r, axis=1) ** 2))[:, None]
        c *= 1 + spot((0.062, 1.596, 0.082), (0.028, 0.02, 0.04)) * (0.1, -0.13, -0.12)
        c *= 1 + spot((0, 1.603, 0.137), (0.016, 0.013, 0.016)) * (0.08, -0.16, -0.14)
        c *= 1 + spot((0.112, 1.632, -0.02), (0.016, 0.04, 0.03)) * (0.08, -0.16, -0.14)
        c *= 1 - spot((0.041, 1.6365, 0.1), (0.023, 0.013, 0.02)) * (0.12, 0.2, 0.18)
        c *= 1 + (0.05 * wobble(p, 45, seed) + 0.05 * wobble(p, 130, seed))[:, None] * (0.5, 1, 1)
        # Губы.
        lip = np.minimum(capsule(np.stack([x, y, z], 1), (0.0, 1.5592, 0.106), (0.024, 1.5548, 0.094), 0.0052, 0.0028),
                         capsule(np.stack([x, y, z], 1), (0.0, 1.5478, 0.104), (0.021, 1.552, 0.094), 0.0064, 0.003))
        lip = smooth(0.0016, -0.0006, lip)[:, None]
        c = c * (1 - lip) + lip * (np.array([0.88, 0.5, 0.52]) if soft else np.array([0.82, 0.58, 0.58])) * tone
        c *= 1 - 0.55 * smooth(0.0022, 0.0004, np.abs(y - 1.5538) + np.maximum(x - 0.024, 0) + np.maximum(0.092 - z, 0))[:, None]
        # Веки у ресниц.
        slit = np.hypot((x - EYE[0]) / 0.0172, (y - EYE[1]) / 0.008)
        c *= 1 - 0.35 * (smooth(1.25, 1.0, slit) * (z > 0.08))[:, None]
        if age:
            c *= 1 - 0.13 * age * smooth(0.35, 0.8, wobble(p, 95, seed + 9))[:, None]
        cheek = smooth(1.592, 1.572, y + 0.25 * np.maximum(0.03 - z, 0)) * smooth(1.462, 1.485, y) * smooth(-0.02, 0.01, z) * (1 - lip[:, 0])
        if stubble:
            c = c * (1 - 0.5 * cheek[:, None]) + 0.5 * cheek[:, None] * (0.45 * c + 0.55 * under)
        if scalp:
            line = 1.722 + 0.012 * np.cos(x * 42) - 0.018 * smooth(0.05, 0.09, x)
            top = smooth(-0.004, 0.006, y - np.where(z > 0.03, line, 1.575 + np.maximum(z + 0.035, 0) * 2.1)) * (np.linalg.norm(np.stack([x - 0.112, (y - 1.632) * 0.6, z + 0.018], 1), axis=1) > 0.022)
            c = c * (1 - top[:, None]) + under * 0.75 * top[:, None]
        return c

    return paint


def _eye(m, side, colour, lash=1.0):
    """Глазное яблоко, радужка с прожилками, подвижное веко и ресницы."""
    centre = EYE * [side, 1, 1]

    def ball(r, azimuth, height):
        return np.stack([centre[0] + r * np.sin(azimuth) * np.cos(height), centre[1] + r * np.sin(height), centre[2] + r * np.cos(azimuth) * np.cos(height)], -1)

    def patch(r, a0, a1, h0, h1, na, nh, mat, paint):
        a, h = np.meshgrid(np.linspace(a0, a1, na), np.linspace(h0, h1, nh))
        p, c = ball(r, a, h), paint(a, h)
        quad = lambda x: np.concatenate([np.stack([x[:-1, :-1], x[:-1, 1:], x[1:, 1:]], 2), np.stack([x[:-1, :-1], x[1:, 1:], x[1:, :-1]], 2)]).reshape(-1, 3, 3)
        m.add(quad(p), mat, quad(c), closed=False)

    red = lambda a, h: np.stack([0.84 - 0.05 * np.abs(a), 0.78 - 0.16 * np.abs(a), 0.73 - 0.17 * np.abs(a)], -1) * (1 - 0.35 * smooth(0.05, 0.5, h))[..., None] / BASE
    patch(EYE_R, -1.25, 1.25, -0.8, 0.8, 17, 11, "eye", red)
    # Радужка: кольца от зрачка к тёмному ободку.
    turn = np.linspace(0, TAU, 33)
    radii = [0.0, 0.0029, 0.0032, 0.0048, 0.0064, 0.0072]
    colour = np.array(colour)
    shades = [np.array([0.006] * 3), np.array([0.006] * 3), colour * 0.7, colour * 1.5, colour * 1.0, colour * 0.15]
    streak = 1 + 0.35 * np.sin(turn * 9 + 1) * np.sin(turn * 5)
    streak[-1] = streak[0]
    rings, tones = [], []
    for k, (r, shade) in enumerate(zip(radii, shades)):
        depth = np.sqrt((EYE_R + 0.0004) ** 2 - r * r)
        rings.append(np.stack([centre[0] + side * 0.0015 + r * np.cos(turn), centre[1] + 0.0002 + r * np.sin(turn), np.full(33, centre[2] + depth)], 1))
        tones.append(shade * (streak[:, None] if k in (2, 3, 4) else np.ones((33, 1))) / BASE)
    rings, tones = np.array(rings), np.array(tones)
    quad = lambda x: np.concatenate([np.stack([x[:-1, :-1], x[1:, :-1], x[1:, 1:]], 2), np.stack([x[:-1, :-1], x[1:, 1:], x[:-1, 1:]], 2)]).reshape(-1, 3, 3)
    with m.bone(rig.rigid("Gaze")):
        m.add(quad(rings), "eye", quad(tones), closed=False)
    with m.bone(rig.rigid("Lids")):
        # Прячется под верхним веком, опускается при моргании.
        patch(EYE_R + 0.0014, -1.1, 1.1, 0.5, 1.6, 17, 9, "skin", lambda a, h: np.ones((*a.shape, 3)) * [0.86, 0.76, 0.76])
        across = np.linspace(-1, 1, 13)
        upper = np.stack([centre[0] + across * 0.0178, centre[1] + 0.0006 + 0.0078 * np.sqrt(1 - across ** 2 * 0.97) , centre[2] + np.sqrt((EYE_R + 0.0032) ** 2 - (across * 0.0172) ** 2 - 0.00006)], 1)
        with m.flutter(SOLID):
            m.tube(upper, np.array([0.0006] + [0.0012] * 11 + [0.0006]) * lash, "hair", 5, tint=(0.05, 0.04, 0.04), vary=0)
    lower = np.stack([centre[0] + across * 0.0172, centre[1] + 0.0006 - 0.0076 * np.sqrt(1 - across ** 2 * 0.97), centre[2] + np.sqrt((EYE_R + 0.0026) ** 2 - (across * 0.0172) ** 2 - 0.00006)], 1)
    m.tube(lower, 0.0007, "skin", 5, tint=(0.75, 0.52, 0.5), vary=0)


# --- Волосы ---------------------------------------------------------------

def grow(m, field, roots, flow, length, width, hair, tint=1.0, steps=7, lift=0.004, curl=0.0, drop=0.0, spread=0.25):
    """Пряди от roots вдоль flow(точки) по поверхности поля; к концу отстают от неё и свисают."""
    rng, n = m.rng, len(roots)
    p = settle(field, roots, 4, 0.0015)
    length = np.broadcast_to(length, n) * (1 if hair is None or steps < 8 else 1 - 0.42 * smooth(0.02, 0.07, roots[:, 2])) * rng.uniform(0.75, 1.15, n)
    turn = rng.normal(0, spread, n)
    paths, normals = [p], [gradient_unit(field, p)]
    for k in range(1, steps):
        t = k / (steps - 1)
        normal = normals[-1]
        d = flow(p)
        d = d + np.cross(normal, d) * (turn + curl * np.sin(t * 5 + turn * 9))[:, None]
        d = d - normal * (d * normal).sum(1, keepdims=True) * (1 - drop * t)
        d = d + [0, -drop * t, 0]
        d /= np.maximum(np.linalg.norm(d, axis=1, keepdims=True), 1e-6)
        p = p + d * (length / (steps - 1))[:, None]
        height = lift * (0.4 + math.sin(t * math.pi * 0.8)) * rng.uniform(0.6, 1.4, n)
        stuck = settle(field, p, 2) + gradient_unit(field, p) * height[:, None]
        # Свисающий конец не прилипает обратно, но и внутрь головы не уходит.
        free = np.clip(drop * t * 1.3, 0, 1) * (field(p) > height)
        p = stuck * (1 - free[:, None]) + p * free[:, None]
        paths.append(p)
        normals.append(gradient_unit(field, p))
    taper = np.interp(np.linspace(0, 1, steps), [0, 0.25, 0.7, 1], [0.7, 1, 0.9, 0.35])
    tone = np.array(HAIR[hair]) / BASE * tint * rng.uniform(0.75, 1.3, (n, 1))
    m.cards(np.stack(paths, 1), np.stack(normals, 1), np.outer(np.full(n, width) * rng.uniform(0.7, 1.2, n), taper), "hair", tone, rng)


def gradient_unit(field, p):
    from sculpt import gradient
    g = gradient(field, p)
    return g / np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-9)


def sphere_points(rng, n):
    d = rng.normal(size=(n, 3))
    return d / np.linalg.norm(d, axis=1, keepdims=True)


def scalp_flow(p):
    """От макушки вниз, спереди — набок."""
    d = p - vec(0.02, 1.79, -0.035)
    d[:, 1] = -np.abs(d[:, 1]) - 0.02
    front = smooth(0.02, 0.08, p[:, 2])[:, None]
    return d / np.linalg.norm(d, axis=1, keepdims=True) * (1 - front * 0.75) + front * vec(-0.85, -0.1, 0.1)


def scalp_roots(m, count, low, high):
    """Корни на волосистой части головы между высотами low и high."""
    d = sphere_points(m.rng, count * 8)
    p = vec(0, 1.684, -0.012) + d * [0.104, 0.094, 0.121]
    x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]
    y = np.where(p[:, 1] < 1.66, p[:, 1] - m.rng.uniform(0, 0.09, len(p)) * (z < 0.0), p[:, 1])
    p[:, 1] = y
    hairline = np.where(z > 0.03, 1.722 + 0.012 * np.cos(x * 42) - 0.018 * smooth(0.05, 0.09, x), 1.575 + np.maximum(z + 0.035, 0) * 2.1)
    keep = (y > hairline) & (y > low) & (y < high)
    return p[keep][:count]


def head(m, hair="wood_dark", hair_tint=1.0, beard=None, moustache=False, stubble=False, braid=False, bun=False, covered=False, brow=1.0, age=0.0, soft=False, tone=1.0):
    """Голова: центр на высоте 1.62, лицом к +Z. covered — волосы спрятаны под убором."""
    own = np.random.default_rng(int(m.rng.integers(1 << 30)))
    seed = float(own.uniform(0, 50))
    traits = dict(nose=own.uniform(0.78, 0.88) if soft else own.uniform(0.98, 1.28), width=own.uniform(0.92, 0.95) if soft else own.uniform(0.98, 1.03), jaw=own.uniform(0.8, 0.86) if soft else own.uniform(0.98, 1.12),
                  chin=own.uniform(0.82, 0.9) if soft else own.uniform(1.0, 1.15), cheek=0 if soft else own.uniform(0, 0.5))
    field = face_field(age=age, soft=soft, seed=seed, **traits)
    iris = IRIS["blue"] if hair == "straw" else list(IRIS.values())[own.integers(4)]
    with m.bone(rig.head):
        m.sculpt(field, (-0.135, 1.385, -0.15), (0.135, 1.8, 0.16), 0.0033, "skin", face_paint(hair, stubble, True, soft, tone, age, seed))
        for s in (-1, 1):
            _eye(m, s, iris, 1.7 if soft else 1.0)
    with m.bone(rig.rigid("Mouth")):
        # Видна, только когда рот открыт.
        m.ball(1, (0, 1.5538, 0.0985), "skin", 14, 6, (0.0185, 0.0011, 0.0062), tint=(0.1, 0.03, 0.03), vary=0)
    with m.bone(rig.rigid("Brows")):
        for s in (-1, 1):
            n = 46
            t = own.uniform(0, 1, n)
            arch = 0.006 if soft else 0.0045
            roots = np.stack([s * (0.017 + 0.045 * t), 1.6655 + arch * np.sin(t * 2.4) * 1.6 + own.normal(0, 0.0019 * brow * (1 - 0.6 * t), n), np.full(n, 0.115)], 1)
            grow(m, field, roots, lambda p: np.broadcast_to(vec(s * 1.0, 0.22, 0), p.shape) - np.stack([0 * p[:, 0], np.abs(p[:, 0]) * 9, 0 * p[:, 0]], 1), 0.017, 0.0022 * brow * (0.7 if soft else 1), hair, hair_tint * 0.8, 4, 0.0011, spread=0.2)
    if moustache or beard:
        with m.bone(rig.beard):
            n = 210
            x = own.uniform(0.0, 0.031, n) * own.choice([-1, 1], n)
            roots = np.stack([x, 1.5665 + own.uniform(0, 0.012, n) - np.abs(x) * 0.12, np.full(n, 0.12)], 1)
            grow(m, field, roots, lambda p: np.stack([np.sign(p[:, 0]) * 1.0, -0.35 - np.abs(p[:, 0]) * 26, 0 * p[:, 0]], 1), 0.032, 0.0036, hair, hair_tint, 6, 0.003, spread=0.25)
    if beard:
        with m.bone(rig.beard):
            long = {"short": 0.4, "full": 1.0}[beard]
            n = 1000
            a = own.uniform(-1.62, 1.62, n)
            y = own.uniform(1.478, 1.612, n)
            roots = np.stack([np.sin(a) * 0.1, y, 0.015 + np.cos(a) * 0.1], 1)
            x = np.abs(roots[:, 0])
            clear = (y < 1.545 + 0.0095 * smooth(0.0, 0.03, x) + np.maximum(x - 0.03, 0) * 1.9) | (x > 0.092)
            clear &= ~((x < 0.021) & (y > 1.5385))
            roots = roots[clear]
            size = (0.03 + 0.085 * long * smooth(1.56, 1.49, roots[:, 1])) * (0.55 + 0.45 * smooth(-0.02, 0.06, roots[:, 2]))
            grow(m, field, roots, lambda p: np.stack([p[:, 0] * -2.5, np.full(len(p), -1.0), 0.25 + 0 * p[:, 0]], 1), size, 0.0075, hair, hair_tint, 7, 0.0065 + 0.004 * long, 0.35, 0.75, 0.22)
    with m.bone(rig.rigid("Head")):
        if covered:
            nape = scalp_roots(m, 230, 1.4, 1.68)
            grow(m, field, nape, scalp_flow, 0.05, 0.0085, hair, hair_tint, 6, 0.004, 0.2, 0.35)
        else:
            grow(m, field, scalp_roots(m, 620, 1.5, 1.72), scalp_flow, 0.095, 0.008, hair, hair_tint * 0.85, 8, 0.005, 0.25, 0.25, 0.16)
            grow(m, field, scalp_roots(m, 620, 1.7, 1.8), scalp_flow, 0.13 if not (braid or bun) else 0.16, 0.0085, hair, hair_tint, 9, 0.009, 0.3, 0.1, 0.16)
    if braid:
        with m.bone(rig.drape):
            path = np.array([(0.03, 1.6, -0.125), (0.075, 1.53, -0.12), (0.11, 1.45, -0.05), (0.125, 1.38, 0.06), (0.125, 1.3, 0.135), (0.12, 1.2, 0.165), (0.118, 1.11, 0.168)])
            t = np.linspace(0, len(path) - 1, 70)
            centre = np.stack([np.interp(t, range(len(path)), path[:, i]) for i in range(3)], 1)
            kernel = np.ones(9) / 9
            centre[4:-4] = np.stack([np.convolve(centre[:, i], kernel, "valid") for i in range(3)], 1)
            along = np.gradient(centre, axis=0)
            along /= np.linalg.norm(along, axis=1, keepdims=True)
            side = np.cross(along, vec(1, 0, 0.35))
            side /= np.linalg.norm(side, axis=1, keepdims=True)
            out = np.cross(side, along)
            thin = np.linspace(1, 0.62, 70)
            for k in range(3):
                w = t * 7.5 + k * TAU / 3
                strand = centre + side * (np.sin(w) * 0.0145 * thin)[:, None] + out * (np.sin(2 * w) * 0.0075 * thin)[:, None]
                with m.flutter(SOLID):
                    m.tube(strand, 0.0125 * thin, "hair", 8, tint=tuple(np.array(HAIR[hair]) / BASE * hair_tint * (0.9 + 0.12 * k)), vary=0.12)
            m.lathe([(0.012, -0.012), (0.0165, -0.006), (0.0165, 0.006), (0.012, 0.012)], 12, path[-1], mat="leather")
            n = 26
            tips = path[-1] + own.normal(0, 0.004, (n, 3))
            ends = np.stack([tips + vec(0, -0.058, 0) * u + own.normal(0, 0.006, (n, 3)) * u for u in np.linspace(0, 1, 4)], 1)
            normal = np.broadcast_to(vec(0.5, 0, 0.85), ends.shape)
            m.cards(ends, normal, np.full((n, 4), 0.006) * [1, 1, 0.8, 0.3], "hair", np.array(HAIR[hair]) / BASE * hair_tint * own.uniform(0.8, 1.2, (n, 1)), own)
    if bun:
        with m.bone(rig.rigid("Head")), m.flutter(SOLID):
            m.ball(0.046, (0, 1.7, -0.15), "hair", 14, 8, tint=tuple(np.array(HAIR[hair]) / BASE * hair_tint), vary=0.1)


# --- Кисти ----------------------------------------------------------------

def _knuckled(p, points, radii, k=0.004):
    f = capsule(p, points[0], points[1], radii[0], radii[1])
    for i in range(1, len(points) - 1):
        f = smin(f, capsule(p, points[i], points[i + 1], radii[i], radii[i + 1]), k)
    return f


def _hand_paint(mat, tint, tips, knuckles):
    def paint(p):
        c = np.ones((len(p), 3)) * tint
        if mat != "skin":
            return c * (1 + 0.1 * wobble(p, 60))[:, None]
        for q in knuckles:
            c *= 1 + np.exp(-(np.linalg.norm(p - q, axis=1) / 0.0085) ** 2)[:, None] * (0.05, -0.16, -0.15)
        for q, r in tips:
            # Ногти светлее и холоднее.
            c = np.where((np.linalg.norm((p - q) / r, axis=1) < 1)[:, None], np.array([1.12, 1.18, 1.25]) * tint, c)
        return c * (1 + 0.05 * wobble(p, 90))[:, None]
    return paint


def _hand(m, side, mat):
    """Расслабленная кисть: ладонь к бедру, большой палец вперёд. Строится для левой, правая — зеркало."""
    fingers = []
    for i, (long, r) in enumerate(((0.95, 1.0), (1.06, 1.03), (1.0, 0.98), (0.8, 0.88))):
        z, fan = 0.0285 - i * 0.0192, 0.0035 * (1.5 - i)
        a = vec(0.001, -0.079, z)
        b = a + vec(-0.004, -0.036 * long, fan)
        c = b + vec(-0.0105, -0.023 * long, fan * 0.4)
        fingers.append(([a, b, c, c + vec(-0.0115, -0.0145 * long, 0)], np.array([0.0093, 0.0087, 0.008, 0.0068]) * r))
    thumb = ([vec(-0.004, -0.018, 0.026), vec(-0.013, -0.045, 0.047), vec(-0.018, -0.072, 0.053), vec(-0.022, -0.09, 0.05)], [0.0135, 0.0118, 0.0102, 0.0082])

    def field(p):
        q = p * [side, 1, 1]
        f = slab(q, (0, -0.048, 0), (0.0135, 0.038, 0.037), 0.0125)
        f = smin(f, ellipsoid(q, (-0.007, -0.04, 0.02), (0.012, 0.028, 0.017)), 0.01)
        f = smin(f, capsule(q, (0, 0.03, 0), (0, -0.02, 0), 0.022, 0.021), 0.02)
        grid = None
        for points, radii in fingers:
            one = _knuckled(q, points, radii)
            grid = one if grid is None else smin(grid, one, 0.0012)
        f = smin(f, grid, 0.008)
        f = smin(f, _knuckled(q, *thumb), 0.009)
        return f + 0.0004 * wobble(p, 110)

    flip = vec(side, 1, 1)
    tips = [((points[-1] + vec(0.0052, 0.001, 0)) * flip, vec(0.0045, 0.0065, 0.0052)) for points, _ in fingers]
    knuckles = [points[k] * flip + vec(side * 0.007, 0, 0) for points, _ in fingers for k in (0, 1, 2)]
    m.sculpt(field, (-0.055, -0.178, -0.05), (0.055, 0.028, 0.072), 0.0021, mat, _hand_paint(mat, 1.0, tips, knuckles))


def fist(m, mat="skin", tint=1.0):
    """Кулак на рукояти вдоль Z; запястье со стороны +Y."""
    fingers = []
    for i in range(4):
        z = 0.0325 - i * 0.0212
        r = (1.0, 1.05, 1.0, 0.9)[i]
        fingers.append(([vec(0.041, -0.018, z), vec(0.012, -0.037, z), vec(-0.026, -0.031, z), vec(-0.034, 0.004, z)], np.array([0.0115, 0.0108, 0.0104, 0.0094]) * r))
    thumb = ([vec(0.022, 0.03, 0.037), vec(-0.014, 0.026, 0.052), vec(-0.037, 0.006, 0.047), vec(-0.04, -0.013, 0.034)], [0.0165, 0.0142, 0.0125, 0.0105])

    def field(p):
        f = slab(p, (0.006, 0.031, 0), (0.039, 0.021, 0.043), 0.019)
        f = smin(f, slab(p, (0.035, 0.004, 0), (0.0155, 0.036, 0.043), 0.0145), 0.014)
        f = smin(f, capsule(p, (0.004, 0.035, 0), (0.004, 0.075, 0), 0.03, 0.029), 0.022)
        grid = None
        for points, radii in fingers:
            one = _knuckled(p, points, radii)
            grid = one if grid is None else smin(grid, one, 0.0015)
        f = smin(f, grid, 0.007)
        f = smin(f, _knuckled(p, *thumb), 0.007)
        # Заломы кожи на сгибах перчатки.
        crease = 0.0009 * np.sin(p[..., 1] * 520 + 3 * np.sin(p[..., 2] * 60)) * smooth(0.03, 0.045, p[..., 1])
        return f + 0.0006 * wobble(p, 85) + (crease if mat != "skin" else 0)

    knuckles = [points[k] + vec(0.008, -0.004, 0) for points, _ in fingers for k in (0, 1)]
    m.sculpt(field, (-0.062, -0.058, -0.056), (0.064, 0.066, 0.078), 0.0024, mat, _hand_paint(mat, tint, [], knuckles))


# --- Ткань ----------------------------------------------------------------

FABRIC = {"plaster", "linen", "cloth_red", "cloth_blue", "paper", "leather"}


def spline(rows, times):
    """Гладкая кривая через строки таблицы (монотонные кубики по каждому столбцу)."""
    rows = np.asarray(rows, float)
    n = len(rows)
    step = np.diff(rows, axis=0)
    slope = np.zeros_like(rows)
    same = step[:-1] * step[1:] > 0
    slope[1:-1] = np.where(same, 2 * step[:-1] * step[1:] / np.where(same, step[:-1] + step[1:], 1), 0)
    slope[0], slope[-1] = step[0], step[-1]
    k = np.clip(times.astype(int), 0, n - 2)
    t = (times - k)[:, None]
    return ((1 + 2 * t) * (1 - t) ** 2 * rows[k] + t * (1 - t) ** 2 * slope[k] + t * t * (3 - 2 * t) * rows[k + 1] + t * t * (t - 1) * slope[k + 1])


def pleats(a, y, folds):
    """Складки: острые гребни разной ширины, которые ветвятся книзу. От -1 до 1."""
    if not folds:
        return 0 * a
    drift = a + 0.10 * np.sin(y * 7 + a * 2) + 0.05 * np.sin(y * 17 + a * 5)
    main = np.cos(drift * folds + 0.9 * np.sin(a * 3 + 1.3))
    fine = np.cos(drift * folds * 2 + 2.1 + 1.4 * np.sin(a * 2))
    # Округлый гребень, узкая впадина.
    return (1 - 2 * np.abs(np.sin(np.arccos(np.clip(main, -1, 1)) / 2)) ** 1.6) * 0.75 + fine * 0.28


def creases(a, y, side):
    """Мелкие косые заломы, метры."""
    return 0.0016 * np.sin(y * 95 + 3.1 * np.sin(a * 2 + y * 9)) * np.sin(a * 3 + y * 21) + 0.0011 * np.sin(y * 170 + a * 6 * side) * np.sin(a * 5 + 1)


def cloth(m, rows, mat, folds=0, depth=0.0, n=24, tint=1.0, vary=0.04, caps=True, tones=None, power=1.0):
    """Ткань по сечениям (rx, rz, y, z, доля складок): частая сетка, складки, заломы, подвёрнутый край."""
    rows = np.asarray(rows, float)
    height = np.abs(np.diff(rows[:, 2])).sum()
    count = int(np.clip(height / 0.014, len(rows) * 2, 70))
    times = np.unique(np.concatenate([np.linspace(0, len(rows) - 1, count), np.arange(len(rows))]))
    fine = np.stack([np.interp(times, range(len(rows)), rows[:, i]) for i in range(5)], 1) if len(rows) < 4 or height < 0.1 else spline(rows, times)
    n = 128 if folds and height > 0.1 else 80
    a = np.arange(n) / n * TAU
    rings, shade = [], []
    for rx, rz, y, z, amount in fine:
        ring = ellipse(rx, rz, y, n, (0, z), power=power)
        fold = pleats(a, y, folds) * depth * amount
        wrinkle = creases(a, y, 1) * (1.0 if height > 0.1 else 0.25)
        wave = 1 + fold + wrinkle / max(rx, 0.05)
        ring[:, 0] *= wave
        ring[:, 2] = z + (ring[:, 2] - z) * wave
        ring[:, 1] += 0.006 * amount * np.sin(a * 3 + 1) * (y < rows[1][2] + 0.03) if folds else 0
        rings.append(ring)
        # Впадины темнее гребней.
        shade.append(1 + np.clip(fold / max(depth, 1e-6), -1, 1) * 0.16 * min(amount * 2, 1) + wrinkle * 25)
    tone = np.ones(len(fine)) if tones is None else np.interp(times, range(len(rows)), tones)
    band = np.array(rings)
    color = np.array(shade) * tone[:, None]
    m.sheet_from(band, color, mat, tint)
    if caps:
        for k in (0, -1):
            m.loft([band[k], band[k] * [0.94, 1, 0.94] + [0, 0.012 if k == 0 else -0.004, 0]], mat, caps=False, both=True, vary=0, tint=np.asarray(tint) * 0.45)
            middle = band[k].mean(0)
            inner = band[k] * [0.94, 1, 0.94] + [0, 0.012 if k == 0 else -0.004, 0]
            m.add(np.stack([np.broadcast_to(middle, inner.shape), inner, np.roll(inner, -1, 0)], 1), mat, np.asarray(tint) * 0.18, closed=False, both=True)


def draped(m, rows, mat, face=0.95, brow=(1.7, 1.75), folds=9, depth=0.02, tint=1.0, tones=None):
    """Платок или капюшон: спереди внизу проём для лица полушириной face радиан, над бровями ткань сомкнута."""
    rows = np.asarray(rows, float)

    def shape(u, v):
        line = spline(rows, v[:, 0] * (len(rows) - 1))
        rx, rz, y, z = (line[:, i, None] for i in range(4))
        gap = face * (1 - smooth(brow[0], brow[1], y)) + 0.0001
        a = math.pi / 2 + gap + (TAU - 2 * gap) * u
        wave = 1 + depth * pleats(a, y, folds) * smooth(brow[1] + 0.04, brow[0] - 0.05, y) + creases(a, y, 1) * 7
        # Край у лица подвёрнут валиком.
        roll = 1 + 0.045 * (np.exp(-(u / 0.02) ** 2) + np.exp(-((1 - u) / 0.02) ** 2)) * (gap > 0.05)
        return np.cos(a) * rx * wave * roll, np.broadcast_to(y, a.shape), z + np.sin(a) * rz * wave * roll

    def shade(u, v):
        a = math.pi / 2 + face + (TAU - 2 * face) * u
        y = np.interp(v * (len(rows) - 1), range(len(rows)), rows[:, 2])
        tone = 1 if tones is None else np.interp(v * (len(rows) - 1), range(len(rows)), tones)
        return tone * (1 + 0.14 * pleats(a, y, folds))

    m.sheet(shape, 90, 40, mat, tint, shade)


def limb(m, points, radii, mat, n=9, tint=1.0, vary=0.05, flat=1.0, tones=None):
    """Рукав, штанина или голая рука; на ткани — кольцевые заломы у сгибов."""
    if mat not in FABRIC:
        m.tube(points, radii, mat, max(n, 12), flat, tint=tint, vary=0, ring_tints=tones)
        return
    points, radii = np.asarray(points, float), np.asarray(radii, float)
    gaps = np.r_[0, np.cumsum(np.linalg.norm(np.diff(points, axis=0), axis=1))]
    count = int(np.clip(gaps[-1] / 0.0095, 12, 60))
    times = np.unique(np.concatenate([np.interp(np.linspace(0, gaps[-1], count), gaps, range(len(points))), np.arange(len(points))]))
    path = spline(points, times)
    r = np.interp(times, range(len(points)), radii)
    tone = np.ones(len(times)) if tones is None else np.interp(times, range(len(points)), tones)
    s = np.interp(times, range(len(points)), gaps)
    a = np.arange(48) / 48 * TAU
    side, rings, shade = None, [], []
    for i, p in enumerate(path):
        along = path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]
        along /= max(np.linalg.norm(along), 1e-9)
        if side is None:
            side = np.cross(vec(0, 1, 0) if abs(along[1]) < 0.9 else vec(1, 0, 0), along)
        side = side - along * side.dot(along)
        side /= np.linalg.norm(side)
        other = np.cross(along, side)
        # Рукав собирается гармошкой: чем уже рука внутри, тем глубже.
        phase = s[i] * 230 + 2.2 * np.sin(a + s[i] * 25) + 1.1 * np.sin(a * 2 + 1)
        loose = smooth(0, 0.03, s[i]) * smooth(0, 0.012, gaps[-1] - s[i])
        ripple = (0.0026 * np.sin(phase) * (0.55 + 0.45 * np.sin(a + 0.8 + s[i] * 9)) + 0.0014 * np.sin(phase * 1.7 + a * 3)) * loose
        k = r[i] + ripple
        rings.append(p + (np.cos(a) * k)[:, None] * side + (np.sin(a) * k * flat)[:, None] * other)
        shade.append(1 + ripple * 60)
    m.sheet_from(np.array(rings), np.array(shade) * tone[:, None], mat, tint)
    for k in (0, -1):
        m.add(np.stack([np.broadcast_to(np.array(rings)[k].mean(0), rings[k].shape), rings[k], np.roll(rings[k], -1, 0)], 1), mat, np.asarray(tint, float) * 0.2, closed=False, both=True)
