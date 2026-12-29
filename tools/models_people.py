"""Люди, их одежда и оружие, руки от первого лица, обозная телега."""
import math

import numpy as np

from modelkit import Model, TAU, ellipse, vec
import rig
from models_forge import barrel_staves, crate, hoop, nails, planks

BUILDERS = {}
LIPS = (0.86, 0.6, 0.55)


def builder(fn):
    BUILDERS[fn.__name__] = fn
    return fn


# --- Тело -----------------------------------------------------------------

def head(m, hair="wood_dark", hair_tint=1.0, beard=None, moustache=False, stubble=False, braid=False, bun=False, covered=False, brow=1.0, age=0.0, soft=False, tone=1.0):
    """Голова: центр на высоте 1.62, лицом к +Z. covered — волосы спрятаны под убором."""
    with m.bone(rig.head):
        n = 16
        jaw = 0.92 if soft else 1.0
        m.lathe([(0.066, 1.39), (0.056, 1.44), (0.054, 1.47), (0.058, 1.53)], 12, mat="skin", tint=0.86 * tone, caps=False)
        rows = [(0.026, 0.026, 1.486, 0.056), (0.05, 0.052, 1.493, 0.044), (0.074, 0.078, 1.512, 0.027), (0.088, 0.094, 1.542, 0.014), (0.096, 0.104, 1.575, 0.007), (0.1, 0.108, 1.605, 0.003),
                (0.101, 0.108, 1.632, 0.0), (0.105, 0.113, 1.662, 0), (0.106, 0.114, 1.69, -0.002), (0.099, 0.107, 1.718, -0.005), (0.082, 0.09, 1.748, -0.008), (0.05, 0.054, 1.77, -0.01)]
        rings = []
        for rx, rz, y, z in rows:
            k = jaw if y < 1.56 else 1.0
            ring = ellipse(rx * k, rz, y, n, (0, z), math.pi / n, 0.88)
            front = np.clip(ring[:, 2] / 0.1, 0, 1)
            side = np.abs(ring[:, 0])
            # Глазницы, скулы и впадины щёк.
            if 1.62 < y < 1.65:
                ring[:, 2] -= front * np.exp(-((side - 0.045) / 0.03) ** 2) * 0.007
            if 1.59 < y < 1.62:
                ring[:, 0] *= 1 + 0.035 * front
            if 1.53 < y < 1.58:
                ring[:, 0] *= 1 - (0.03 + 0.05 * age) * front
            rings.append(ring)
        shade = [0.86, 0.9, 0.95, 0.98, 1.0, 1.04, 0.98, 1.0, 1.02, 1.0, 1.0, 1.0]
        if stubble:
            shade[:5] = [0.66, 0.68, 0.72, 0.8, 0.94]
        m.loft(rings, "skin", vary=0.02, tint=tone, ring_tints=shade)
        # Нос: переносица, спинка, крылья.
        m.loft([[(-0.01, 1.662, 0.1), (0.01, 1.662, 0.1), (0.006, 1.662, 0.114), (-0.006, 1.662, 0.114)],
                [(-0.013, 1.63, 0.098), (0.013, 1.63, 0.098), (0.007, 1.63, 0.126), (-0.007, 1.63, 0.126)],
                [(-0.017, 1.603, 0.1), (0.017, 1.603, 0.1), (0.0095, 1.602, 0.141), (-0.0095, 1.602, 0.141)],
                [(-0.016, 1.59, 0.098), (0.016, 1.59, 0.098), (0.009, 1.588, 0.13), (-0.009, 1.588, 0.13)]], "skin", tint=1.05 * tone)
        for s in (-1, 1):
            m.ball(0.0095, (s * 0.0135, 1.597, 0.113), "skin", 7, 4, (0.8, 0.8, 1.1), tint=0.98 * tone)
            # Глаз: белок, радужка, зрачок, блик, веки.
            with m.at((s * 0.041, 1.639, 0.099), (0, s * 13, 0)):
                m.box((0.036, 0.017, 0.012), (0, 0, 0), "paper", bevel=0.005, tint=1.12, vary=0)
                with m.bone(rig.rigid("Gaze")):
                    m.cylinder(0.0075, 0.003, (-s * 0.001, 0, 0.006), (90, 0, 0), "leather" if s and hair != "straw" else "cloth_blue", 8, bevel=0.001, tint=1.25, vary=0)
                    m.cylinder(0.0038, 0.002, (-s * 0.001, 0, 0.008), (90, 0, 0), "ash", 6, bevel=0, tint=0.6, vary=0)
                    m.box((0.0022, 0.0022, 0.001), (0.0015, 0.0028, 0.0093), "paper", bevel=0, tint=1.45, vary=0)
                with m.bone(rig.rigid("Lids")):
                    m.box((0.044, 0.009, 0.015), (0, 0.0125, 0.0015), "skin", (0, 0, s * (5 - 9 * age)), bevel=0.0035, tint=0.88 * tone, vary=0)
                m.box((0.04, 0.0055, 0.012), (0, -0.0115, 0.0005), "skin", bevel=0.003, tint=0.93 * tone, vary=0)
                with m.bone(rig.rigid("Lids")):
                    m.box((0.0445, 0.002, 0.0165), (0, 0.0072, 0.0025), "ash", (0, 0, s * (5 - 9 * age)), bevel=0, tint=1.4, vary=0)
            for i in range(4):
                x = 0.024 + i * 0.0125
                y = 1.674 + ((0.001, 0.006, 0.007, 0.002) if soft else (-0.003, 0.0025, 0.0055, 0.002))[i]
                with m.bone(rig.rigid("Brows")):
                    m.box((0.0145, (0.0095 if soft else 0.0125) * brow, 0.01), (s * x, y, 0.1115 - i * 0.0032), hair, (0, s * (8 + i * 7), s * (22 - i * 15)), bevel=0.003, tint=hair_tint * 0.85, vary=0.12)
            # Ухо с завитком и мочкой.
            with m.at((s * 0.104, 1.632, -0.008), (0, s * -18, 0)):
                m.ball(0.025, (0, 0, 0), "skin", 9, 5, (0.38, 1.25, 0.85), tint=0.96 * tone)
                m.ball(0.015, (s * 0.005, 0.002, 0.003), "skin", 7, 4, (0.4, 1.2, 0.8), tint=0.72 * tone)
                m.ball(0.009, (0, -0.028, 0.004), "skin", 6, 4, tint=1.0 * tone)
            if age:
                for k in range(2):
                    m.box((0.034, 0.0012, 0.002), (s * 0.021, 1.697 + k * 0.012, 0.1118 - k * 0.0025), "skin", (0, s * 9, s * -3), bevel=0, tint=0.84, vary=0)
                m.box((0.0018, 0.03, 0.002), (s * 0.034, 1.584, 0.1055), "skin", (0, s * 16, s * 22), bevel=0, tint=0.82, vary=0)
        # Губы: верхняя с выемкой, нижняя полнее.
        red = tuple(np.array(LIPS) * (1.1 if soft else 0.95) * tone)
        for s in (-1, 1):
            m.box((0.022, 0.006, 0.008), (s * 0.0102, 1.5572, 0.1075), "skin", (0, s * 12, s * -7), bevel=0.0028, tint=red, vary=0)
        with m.bone(rig.rigid("Jaw")):
            m.box((0.031, 0.008 if soft else 0.0065, 0.009), (0, 1.549, 0.1065), "skin", bevel=0.0035, tint=tuple(np.array(red) * 1.08), vary=0)
        with m.bone(rig.rigid("Mouth")):
            m.box((0.041, 0.0014, 0.004), (0, 1.5533, 0.1095), "ash", bevel=0, tint=2.0, vary=0)
        if moustache or beard:
            for s in (-1, 1):
                m.tube([(s * 0.003, 1.574, 0.117), (s * 0.02, 1.571, 0.1165), (s * 0.037, 1.558, 0.107), (s * 0.045, 1.538, 0.097)], [0.008, 0.0095, 0.007, 0.002], hair, 5, tint=hair_tint * 0.95, vary=0.16)
        if beard:
            with m.bone(rig.beard):
                # Борода прядями: два ряда поверх плотной основы.
                long = {"short": 0.35, "full": 1.0}[beard]
                rows = [(0.02, 0.02, 1.49 - 0.075 * long, 0.07), (0.05, 0.04, 1.49 - 0.045 * long, 0.058), (0.078, 0.07, 1.505, 0.038), (0.095, 0.096, 1.538, 0.021), (0.102, 0.092, 1.585, 0.004)]
                full = [ellipse(rx, rz, y, 20, (0, z)) for rx, rz, y, z in rows]
                m.loft([r[1:10] for r in full], hair, wrap=False, both=True, tint=hair_tint * 0.85, vary=0.16)
                for row, (r, y) in enumerate(((0.092, 1.548), (0.083, 1.518))):
                    for i in range(9 + row):
                        a = math.pi * (0.1 + 0.8 * i / (8 + row))
                        mouth = abs(math.cos(a)) < 0.32 and row == 0
                        x, z = math.cos(a) * r, math.sin(a) * r * 1.02 + 0.026
                        drop = (0.035 + 0.05 * long * math.sin(a)) * m.rng.uniform(0.85, 1.15)
                        y0 = y - 0.014 if mouth else y
                        m.tube([(x, y0, z), (x * 0.92, y0 - drop * 0.55, z + 0.006), (x * 0.66, y0 - drop, z - 0.004)], [0.012, 0.011, 0.002], hair, 5, tint=hair_tint * m.rng.uniform(0.9, 1.15), vary=0.08)
        if covered:
            # Из-под убора видны виски и затылок.
            for s in (-1, 1):
                for k in range(3):
                    m.tube([(s * 0.103, 1.71, 0.045 - k * 0.022), (s * 0.108, 1.665, 0.04 - k * 0.022), (s * 0.105, 1.63 - 0.012 * k, 0.036 - k * 0.022)], [0.008, 0.008, 0.002], hair, 4, tint=hair_tint, vary=0.15)
            for i in range(7):
                a = math.pi * (1.15 + 0.7 * i / 6)
                m.tube([(math.cos(a) * 0.1, 1.67, math.sin(a) * 0.112), (math.cos(a) * 0.1, 1.61, math.sin(a) * 0.112), (math.cos(a) * 0.085, 1.555, math.sin(a) * 0.1)], [0.022, 0.02, 0.006], hair, 5, tint=hair_tint, vary=0.15)
        else:
            rows = [(0.108, 0.114, 1.59, -0.016), (0.112, 0.12, 1.65, -0.014), (0.112, 0.12, 1.71, -0.012), (0.096, 0.102, 1.76, -0.012), (0.05, 0.052, 1.788, -0.012)]
            full = [ellipse(rx, rz, y, 16, (0, z)) for rx, rz, y, z in rows]
            m.loft([r[np.arange(7, 18) % 16] for r in full[:3]], hair, wrap=False, both=True, tint=hair_tint * 0.85, vary=0.16)
            m.loft(full[2:], hair, tint=hair_tint * 0.85, vary=0.16)
            # Пряди от макушки наружу.
            for ring, (count, y, r) in enumerate(((16, 1.755, 0.085), (11, 1.782, 0.05))):
                for i in range(count):
                    a = i / count * TAU + ring * 0.2
                    front = math.sin(a) > 0.35
                    length = 0.045 if front else 0.11 - ring * 0.02
                    x, z = math.cos(a), math.sin(a)
                    m.tube([(x * r * 0.7, y + 0.012, z * r * 0.75 - 0.012), (x * (r + 0.024), y - 0.012, z * (r + 0.03) - 0.012),
                            (x * 0.116 + m.rand(0.006), y - 0.012 - length, z * 0.123 - 0.012)], [0.016, 0.018, 0.005], hair, 5, tint=hair_tint * m.rng.uniform(0.88, 1.16), vary=0.08)
        if braid:
            with m.bone(rig.drape):
                path = [(0.03, 1.6, -0.125), (0.075, 1.53, -0.12), (0.11, 1.45, -0.05), (0.125, 1.38, 0.06), (0.125, 1.3, 0.135), (0.12, 1.2, 0.165), (0.118, 1.11, 0.168)]
                for i in range(len(path) * 5 - 5):
                    t = i / 5
                    k = int(t)
                    p = np.array(path[k]) * (1 - t + k) + np.array(path[k + 1]) * (t - k)
                    m.ball(0.026 - i * 0.0003, p + [0.006 if i % 2 else -0.006, 0, 0], hair, 7, 4, (0.85, 1.0, 0.8), (0, 0, 32 if i % 2 else -32), tint=hair_tint * (1.05 if i % 2 else 0.9), vary=0.08)
                m.lathe([(0.014, -0.012), (0.018, 0), (0.014, 0.012)], 8, path[-1], mat="gold")
                m.tube([path[-1], (0.118, 1.06, 0.168)], [0.013, 0.003], hair, 6, tint=hair_tint)
        if bun:
            m.ball(0.046, (0, 1.7, -0.15), hair, 10, 6, tint=hair_tint, vary=0.15)


def hand(m, side=1, mat="skin"):
    """Расслабленная кисть: запястье в начале координат, пальцы вниз."""
    with m.bone(rig.hand("L" if side > 0 else "R")):
        _hand(m, side, mat)


def _hand(m, side, mat):
    m.box((0.036, 0.085, 0.078), (0, -0.045, 0), mat, bevel=0.012, taper=(0.9, 0.78))
    for i in range(4):
        long = (0.05, 0.058, 0.054, 0.044)[i]
        z = 0.029 - i * 0.0195
        m.box((0.02, long, 0.0165), (-side * 0.002, -0.085 - long / 2, z), mat, (0, 0, side * 7), bevel=0.005, tint=0.98)
        m.box((0.018, long * 0.7, 0.015), (-side * 0.012, -0.088 - long * 1.28, z), mat, (0, 0, side * 24), bevel=0.005, tint=0.95)
    m.box((0.02, 0.056, 0.02), (-side * 0.014, -0.052, 0.047), mat, (-26, 0, side * 10), bevel=0.006)


def fist(m, mat="skin", tint=1.0):
    """Кулак на рукояти вдоль Z; запястье со стороны +Y."""
    m.box((0.082, 0.05, 0.088), (0.004, 0.03, 0), mat, bevel=0.014, tint=tint)
    m.box((0.03, 0.074, 0.086), (0.036, 0.0, 0), mat, bevel=0.011, tint=tint)
    for i in range(4):
        z = 0.032 - i * 0.0215
        m.box((0.066, 0.026, 0.0195), (0.006, -0.032, z), mat, bevel=0.007, tint=tint * 1.02)
        m.box((0.024, 0.046, 0.019), (-0.031, -0.012, z), mat, (0, 0, -6), bevel=0.007, tint=tint * 0.98)
        m.ball(0.0125, (0.045, -0.026, z), mat, 6, 4, tint=tint * 1.12)
    m.tube([(0.02, 0.03, 0.045), (-0.02, 0.022, 0.056), (-0.038, 0.0, 0.05), (-0.038, -0.014, 0.036)], [0.016, 0.0145, 0.013, 0.01], mat, 6, tint=tint)


def limb(m, points, radii, mat, n=9, tint=1.0, vary=0.05, flat=1.0, tones=None):
    m.tube(points, radii, mat, n, flat, tint=tint, vary=vary, ring_tints=tones)


def boot(m, x, mat="wood_dark", height=0.24, tint=1.0):
    with m.bone(rig.leg("L" if x > 0 else "R")):
        _boot(m, x, mat, height, tint)


def _boot(m, x, mat, height, tint):
    outline = [(-0.05, -0.085), (0.0, -0.1), (0.05, -0.085), (0.056, 0.02), (0.052, 0.11), (0.022, 0.165), (-0.022, 0.165), (-0.052, 0.11), (-0.056, 0.02)]
    m.loft([[(x + a, y, b) for a, b in outline] for y in (0, 0.022)], "ash", tint=1.3)
    ring = lambda k, y, z=0.0: [(x + a * k, y, b * k + z) for a, b in outline]
    m.loft([ring(0.93, 0.022), ring(0.95, 0.05), ring(0.86, 0.085, -0.008)], mat, tint=tint, ring_tints=[0.9, 1.05, 1.0])
    m.loft([ellipse(0.054, 0.066, 0.075, 10, (x, -0.022)), ellipse(0.058, 0.062, 0.14, 10, (x, -0.02)), ellipse(0.068, 0.072, height - 0.02, 10, (x, -0.016)),
            ellipse(0.076, 0.08, height - 0.01, 10, (x, -0.016)), ellipse(0.076, 0.08, height + 0.02, 10, (x, -0.016))], mat, tint=tint, ring_tints=[0.9, 1, 1, 1.25, 1.2])
    for y in (0.1, 0.15):
        m.lathe([(0.061, -0.008), (0.066, 0), (0.061, 0.008)], 10, (x, y, -0.02), mat="leather", caps=False, tint=1.2)
        m.box((0.02, 0.022, 0.008), (x + np.sign(x) * 0.062, y, -0.01), "gold", (0, 90, 0), bevel=0.002, tint=0.8)


def cloth(m, rows, mat, folds=0, depth=0.0, n=24, tint=1.0, vary=0.04, caps=True, tones=None, power=1.0):
    """Ткань по сечениям (rx, rz, y, z, доля складок)."""
    rings = []
    for rx, rz, y, z, amount in rows:
        ring = ellipse(rx, rz, y, n, (0, z), power=power)
        a = np.arange(n) / n * TAU
        wave = 1 + depth * amount * np.cos(a * folds)
        ring[:, 0] *= wave
        ring[:, 2] = z + (ring[:, 2] - z) * wave
        rings.append(ring)
    m.loft(rings, mat, tint=tint, vary=vary, caps=caps, ring_tints=tones)


def belt(m, rx, rz, y, height=0.055, z=0.0, mat="wood_dark", buckle="gold"):
    m.loft([ellipse(rx + d, rz + d, y + h, 20, (0, z)) for d, h in ((-0.01, -height / 2), (0.006, -height / 2), (0.01, -height / 2 + 0.006), (0.01, height / 2 - 0.006), (0.006, height / 2), (-0.01, height / 2))],
           mat, ring_tints=[0.8, 1.2, 1, 1, 1.3, 1.1])
    front = z + rz + 0.014
    for s in (-1, 1):
        m.box((0.009, height + 0.016, 0.01), (s * 0.03, y, front), buckle, bevel=0.002)
        m.box((0.069, 0.009, 0.01), (0, y + s * (height / 2 + 0.004), front), buckle, bevel=0.002)
    m.box((0.05, 0.007, 0.008), (0.012, y, front + 0.005), buckle, bevel=0.002)
    m.box((0.03, 0.12, 0.012), (0.062, y - 0.06, front - 0.01), mat, (0, 0, 8), bevel=0.004, tint=1.15)


def pouch(m, x, y, z, yaw=0):
    with m.at((x, y, z), (0, yaw, 0)):
        m.box((0.085, 0.09, 0.05), (0, 0, 0), "leather", bevel=0.014, taper=(0.86, 0.8))
        m.box((0.09, 0.045, 0.056), (0, 0.028, 0.002), "leather", bevel=0.01, tint=1.25)
        m.rivets([(0, 0.014, 0.03)], 0.007, "gold", "z", 1.0)


# --- Гость кузницы --------------------------------------------------------

@builder
def visitor_robe(name):
    """Перекрашивается игрой, поэтому ткань здесь светлая и одна."""
    m = Model(name, 31)
    with m.bone(rig.skirt):
        cloth(m, [(0.3, 0.28, 0.07, 0, 1), (0.31, 0.29, 0.085, 0, 1), (0.275, 0.25, 0.35, 0, 0.8), (0.225, 0.19, 0.72, 0, 0.45), (0.2, 0.158, 0.93, 0, 0.1)],
              "plaster", 9, 0.07, 36, tones=[0.7, 1.15, 0.95, 0.95, 0.85])
    with m.bone(rig.torso):
        cloth(m, [(0.2, 0.158, 0.93, 0, 0), (0.215, 0.165, 1.02, 0, 0), (0.235, 0.17, 1.2, 0, 0), (0.24, 0.155, 1.33, 0, 0), (0.19, 0.12, 1.41, 0, 0), (0.09, 0.08, 1.46, 0, 0)],
              "plaster", 5, 0.02, 24, tones=[0.85, 0.95, 1, 1.05, 1.1, 1.1], power=0.92)
        # Распах с тесьмой и шнуровкой.
        for i in range(5):
            y = 1.12 + i * 0.05
            m.box((0.07, 0.007, 0.007), (0, y, 0.176 - max(0, i - 2) * 0.007), "plaster", (0, 0, 24 if i % 2 else -24), bevel=0.002, tint=0.5)
    for s in (-1, 1):
        with m.bone(rig.arm("L" if s > 0 else "R")):
            limb(m, [(s * 0.2, 1.36, 0), (s * 0.265, 1.32, 0.0), (s * 0.298, 1.23, 0.0), (s * 0.305, 1.15, 0), (s * 0.306, 1.09, 0), (s * 0.306, 1.02, 0)],
                 [0.075, 0.082, 0.078, 0.075, 0.075, 0.084], "plaster", 10, tones=[1, 1.1, 1.05, 1, 0.95, 0.85])
    return m


@builder
def visitor_body(name):
    m = Model(name, 37)
    for x in (-0.09, 0.09):
        boot(m, x, "leather")
    for s in (-1, 1):
        with m.bone(rig.arm("L" if s > 0 else "R")):
            limb(m, [(s * 0.306, 1.1, 0), (s * 0.306, 1.03, 0), (s * 0.306, 0.94, 0), (s * 0.306, 0.89, 0)], [0.064, 0.058, 0.05, 0.05], "wood_dark", 9)
            limb(m, [(s * 0.306, 0.955, 0), (s * 0.306, 0.9, 0)], [0.056, 0.055], "leather", 9, tint=1.2)
        with m.at((s * 0.306, 0.89, 0), scale=0.98):
            hand(m, s)
    with m.bone(rig.rigid("Hips")):
        belt(m, 0.206, 0.166, 0.935)
        pouch(m, 0.19, 0.85, 0.13, 50)
        # Нож в ножнах и моток верёвки.
        with m.at((-0.2, 0.86, 0.09), (6, -40, 8)):
            m.box((0.032, 0.16, 0.016), (0, -0.03, 0), "leather", bevel=0.005, taper=(1.25, 1))
            m.box((0.022, 0.085, 0.018), (0, 0.09, 0), "wood", bevel=0.006)
            m.box((0.045, 0.01, 0.02), (0, 0.047, 0), "iron", bevel=0.003)
    return m


@builder
def hat_straw(name):
    m = Model(name, 41)
    n = 20
    with m.bone(rig.rigid("Head")):
        ring = lambda r, y, wave=0.0: ellipse(r, r, y, n) + np.stack([np.zeros(n), wave * np.cos(np.arange(n) / n * TAU * 3 + 1), np.zeros(n)], 1)
        m.loft([ring(0.118, 1.745), ring(0.2, 1.738, 0.006), ring(0.3, 1.742, 0.014), ring(0.305, 1.752, 0.014), ring(0.2, 1.758, 0.006), ring(0.128, 1.768)], "straw",
               caps=False, vary=0.14, ring_tints=[0.7, 0.75, 0.8, 1.2, 1.05, 0.9])
        m.loft([ring(0.128, 1.768), ring(0.132, 1.8), ring(0.122, 1.86), ring(0.1, 1.89), ring(0.05, 1.9)], "straw", vary=0.14, ring_tints=[0.85, 1, 1.05, 1.2, 1.1])
        m.loft([ring(0.132, 1.772), ring(0.137, 1.776), ring(0.137, 1.8), ring(0.13, 1.804)], "cloth_red", caps=False)
        for i in range(12):
            a = i / 12 * TAU + 0.1
            m.tube([(math.cos(a) * 0.29, 1.75 + 0.014 * math.cos(a * 3 + 1), math.sin(a) * 0.29), (math.cos(a) * 0.33, 1.742 + m.rand(0.015), math.sin(a + 0.05) * 0.33)], [0.005, 0.002], "straw", 3)
        m.tube([(0.12, 1.79, 0.06), (0.15, 1.86, 0.06), (0.16, 1.95, 0.02)], [0.004, 0.005, 0.002], "leaf", 4)
    head(m, "stone_light", 1.15, beard="full", covered=True, age=0.8)
    return m


@builder
def hat_scarf(name):
    m = Model(name, 43)
    n = 18
    with m.bone(rig.drape):
        rows = [(0.122, 0.12, 1.52, -0.025), (0.13, 0.135, 1.6, -0.02), (0.132, 0.138, 1.68, -0.018), (0.12, 0.128, 1.75, -0.016), (0.08, 0.085, 1.79, -0.014), (0.03, 0.03, 1.802, -0.014)]
        full = [ellipse(rx, rz, y, n, (0, z)) for rx, rz, y, z in rows]
        m.loft([r[np.arange(7, 21) % n] for r in full[:4]], "cloth_red", wrap=False, both=True, vary=0.1)
        m.loft(full[3:], "cloth_red", vary=0.1)
        cloth(m, [(0.118, 0.116, 1.73, -0.004, 1), (0.126, 0.13, 1.742, -0.008, 1), (0.122, 0.128, 1.762, -0.012, 1)], "cloth_red", 7, 0.02, 18, caps=False, tint=1.2)
        cloth(m, [(0.1, 0.1, 1.41, 0, 1), (0.13, 0.12, 1.43, 0, 1), (0.13, 0.125, 1.47, 0.0, 1), (0.095, 0.095, 1.5, 0.0, 1)], "cloth_red", 8, 0.05, 24, caps=False)
        m.ball(0.032, (0, 1.525, -0.16), "cloth_red", 8, 5)
        for s in (-1, 1):
            m.loft([[(s * 0.005 + a, 1.53, -0.165 + b) for a, b in ((-0.015, -0.006), (0.015, -0.006), (0.015, 0.006), (-0.015, 0.006))],
                    [(s * 0.055 + a, 1.38, -0.2 + b) for a, b in ((-0.035, -0.005), (0.035, -0.005), (0.035, 0.005), (-0.035, 0.005))]], "cloth_red", tint=1.1)
    head(m, "stone", 1.1, covered=True, age=0.5, soft=True)
    return m


def helmet_shape(m, y=1.7, band="iron", spike=True, mail=True):
    """Клёпаный шлем с наносником и кольчужной бармицей."""
    with m.bone(rig.drape):
        _helmet_shape(m, y, band, spike, mail)


def _helmet_shape(m, y, band, spike, mail):
    n = 16
    bowl = [(0.137, 0), (0.138, 0.03), (0.129, 0.07), (0.106, 0.112), (0.068, 0.148), (0.022, 0.172)]
    m.lathe([(r, y + h) for r, h in bowl], n, (0, 0, -0.006), mat="steel", tint=1.02, vary=0.05, ring_tints=[0.85, 0.95, 1.0, 1.08, 1.15, 1.2])
    m.lathe([(0.128, y - 0.022), (0.148, y - 0.022), (0.152, y - 0.016), (0.151, y + 0.014), (0.147, y + 0.02), (0.13, y + 0.02)], n, (0, 0, -0.006), mat=band, caps=False,
            ring_tints=[0.8, 1.1, 1.1, 1.1, 1.4, 1.1], tint=1.15)
    for i in range(4):
        a = i * math.pi / 2 + math.pi / 2
        path = [(math.cos(a) * (r + 0.004), y + h, math.sin(a) * (r + 0.004) - 0.006) for r, h in bowl]
        for (r, h), (r2, h2) in zip(bowl[:-1], bowl[1:]):
            p, q = vec(math.cos(a) * r, y + h, math.sin(a) * r - 0.006), vec(math.cos(a) * r2, y + h2, math.sin(a) * r2 - 0.006)
            side = vec(-math.sin(a), 0, math.cos(a)) * 0.014
            out = vec(math.cos(a), 0.5, math.sin(a)) * 0.007
            m.loft([[p - side - out, p + side - out, p + side + out, p - side + out], [q - side - out, q + side - out, q + side + out, q - side + out]], band, tint=1.2)
    for i in range(16):
        a = i / 16 * TAU + 0.2
        with m.at((0, 0, -0.006), (0, 90 - math.degrees(a), 0)):
            m.rivets([(0, y, 0.15)], 0.0065, "steel", "z", 1.2)
    m.lathe([(0.026, y + 0.166), (0.03, y + 0.172), (0.016, y + 0.184)] + ([(0.01, y + 0.21), (0.0, y + 0.245)] if spike else [(0.012, y + 0.196), (0.0, y + 0.2)]), 8, (0, 0, -0.006), mat=band, tint=1.25)
    m.extrude([(-0.02, 0.02), (-0.012, -0.03), (-0.019, -0.095), (0, -0.112), (0.019, -0.095), (0.012, -0.03), (0.02, 0.02)], 0.01, "steel", 0.003, (0, y, 0.146), (-3, 0, 0), tint=1.1)
    if mail:
        size = 20
        rows = [(0.138, 0.14, y - 0.01, 0), (0.142, 0.146, 1.6, 1), (0.148, 0.148, 1.53, 0), (0.17, 0.158, 1.47, 1), (0.215, 0.18, 1.425, 0)]
        rings = []
        for rx, rz, h, shift in rows:
            ring = ellipse(rx, rz, h, size, (0, -0.01))
            if h == 1.425:
                ring[:, 1] += np.where(np.arange(size) % 2, 0.018, -0.012)
            rings.append(ring[np.arange(8, 23) % size])
        m.loft(rings, "iron", wrap=False, both=True, tint=1.3, vary=0.3)


@builder
def hat_helmet(name):
    m = Model(name, 47)
    helmet_shape(m, 1.71)
    head(m, "brick", 1.15, covered=True, braid=True, soft=True)
    return m


@builder
def hat_hood(name):
    m = Model(name, 53)
    n = 18
    with m.bone(rig.drape):
        # Капюшон: открытое лицо, заломленный верх, пелерина на плечах.
        rows = [(0.125, 0.12, 1.47, -0.02), (0.142, 0.14, 1.55, -0.022), (0.15, 0.155, 1.65, -0.022), (0.145, 0.155, 1.75, -0.025), (0.11, 0.13, 1.83, -0.04), (0.05, 0.075, 1.885, -0.085), (0.015, 0.02, 1.88, -0.17)]
        full = [ellipse(rx, rz, y, n, (0, z)) for rx, rz, y, z in rows]
        m.loft([r[np.arange(6, 22) % n] for r in full[:4]], "cloth_blue", wrap=False, both=True, vary=0.08)
        m.loft(full[3:], "cloth_blue", vary=0.08, both=False)
        edge = [r[i] for i, rs in ((6, full[:4]),) for r in rs] + [full[3][5], full[3][4], full[3][3]] + [r[21 % n] for r in full[:4]][::-1]
        m.tube(edge, 0.013, "cloth_blue", 6, tint=1.25)
        cloth(m, [(0.3, 0.215, 1.27, 0, 1), (0.305, 0.22, 1.285, 0, 1), (0.27, 0.185, 1.38, 0, 0.7), (0.17, 0.14, 1.45, 0, 0.3), (0.115, 0.115, 1.49, 0, 0)], "cloth_blue", 8, 0.045, 32,
              tones=[0.7, 1.2, 1, 1.05, 0.9])
        m.box((0.036, 0.036, 0.014), (0, 1.42, 0.165), "gold", (0, 0, 45), bevel=0.006)
    head(m, "ash", 1.5, stubble=True, covered=True, brow=1.15, tone=0.97)
    return m


# --- Солдат ---------------------------------------------------------------

def coat(name, mat, trim, seed):
    m = Model(name, seed)
    with m.bone(rig.skirt):
        cloth(m, [(0.265, 0.24, 0.56, 0, 1), (0.27, 0.245, 0.575, 0, 1), (0.235, 0.205, 0.76, 0, 0.8), (0.195, 0.155, 0.98, 0, 0.1)], mat, 8, 0.075, 32, tones=[0.65, 1.0, 0.95, 0.85])
        cloth(m, [(0.268, 0.243, 0.57, 0, 1), (0.272, 0.248, 0.6, 0, 1), (0.266, 0.24, 0.618, 0, 1)], trim, 8, 0.075, 32, caps=False)
    with m.bone(rig.torso):
        cloth(m, [(0.195, 0.155, 0.98, 0, 0), (0.21, 0.165, 1.08, 0, 0), (0.24, 0.175, 1.25, 0, 0), (0.245, 0.16, 1.36, 0, 0), (0.18, 0.12, 1.43, 0, 0), (0.08, 0.075, 1.46, 0, 0)], mat, 5, 0.012, 24,
              tones=[0.85, 0.95, 1, 1.05, 1.1, 1.0], power=0.9)
    # Рукава до локтя.
    for s, side in ((-1, "R"), (1, "L")):
        with m.bone(rig.arm(side)):
            limb(m, [(s * 0.2, 1.36, 0), (s * 0.265, 1.33, 0), (s * 0.295, 1.24, 0), (s * 0.304, 1.16, 0), (s * 0.306, 1.1, 0)], [0.075, 0.08, 0.075, 0.072, 0.08], mat, 10)
    return m


@builder
def soldier_coat_ally(name):
    return coat(name, "cloth_red", "gold", 61)


@builder
def soldier_coat_enemy(name):
    return coat(name, "cloth_blue", "iron", 62)


def shell(m, rows, mat, start, stop, n=20, thick=0.012, tones=None, tint=1.0):
    """Кованая пластина, облегающая тело: дуга сечений с толщиной."""
    outer, inner = [], []
    pick = np.arange(start, stop + 1) % n
    for rx, rz, y, z in rows:
        outer.append(ellipse(rx, rz, y, n, (0, z))[pick])
        inner.append(ellipse(rx - thick, rz - thick, y, n, (0, z))[pick])
    rings = [np.concatenate([o, i[::-1]]) for o, i in zip(outer, inner)]
    m.loft(rings, mat, tint=tint, ring_tints=tones, vary=0.04)


@builder
def soldier_body(name):
    m = Model(name, 67)
    for s in (-1, 1):
        x = s * 0.1
        boot(m, x, "wood_dark", 0.3)
        with m.bone(rig.leg("L" if s > 0 else "R")):
            limb(m, [(x, 0.26, -0.01), (x, 0.42, 0.0), (x, 0.52, 0.012), (x, 0.74, 0.0)], [0.06, 0.066, 0.072, 0.085], "leather", 9, tint=0.95)
            # Наколенник.
            m.ball(0.062, (x, 0.5, 0.03), "iron", 9, 5, (0.95, 1.05, 0.85), tint=1.15)
            m.rivets([(x, 0.5, 0.083)], 0.009, "steel")
    with m.bone(rig.rigid("Hips")):
        belt(m, 0.202, 0.163, 0.985, 0.06)
        pouch(m, -0.18, 0.9, 0.14, -48)
    # Кираса с ребром посередине, под ней кольчужный подол.
    with m.bone(rig.rigid("Chest")):
        rows = [(0.215, 0.178, 1.04, 0.006), (0.232, 0.192, 1.1, 0.008), (0.25, 0.208, 1.2, 0.01), (0.252, 0.204, 1.29, 0.008), (0.232, 0.176, 1.37, 0.002), (0.2, 0.142, 1.405, 0)]
        n = 20
        shell(m, rows, "iron", 1, 9, n, 0.014, [1.4, 1.1, 1.05, 1.1, 1.2, 1.5], 1.12)
        shell(m, [(rx, rz * 0.97, y, -z) for rx, rz, y, z in rows], "iron", 11, 19, n, 0.014, [1.4, 1.1, 1.05, 1.1, 1.2, 1.5], 1.05)
        ridge = [(0, y, z + rz) for rx, rz, y, z in rows]
        for p, q in zip(ridge[:-1], ridge[1:]):
            m.loft([[(-0.016, c[1], c[2] - 0.006), (0, c[1], c[2] + 0.009), (0.016, c[1], c[2] - 0.006)] for c in (p, q)], "steel", tint=1.05)
        for s in (-1, 1):
            for y, z in ((1.09, 0.172), (1.21, 0.186), (1.33, 0.166)):
                m.rivets([(s * 0.115, y, z + 0.004)], 0.009, "gold", "z", 0.9)
            m.tube([(s * 0.13, 1.385, 0.125), (s * 0.14, 1.43, 0.05), (s * 0.135, 1.42, -0.06), (s * 0.13, 1.37, -0.13)], 0.017, "leather", 5, flat=0.5, tint=1.2)
            m.box((0.03, 0.026, 0.012), (s * 0.133, 1.4, 0.118), "gold", (-40, 0, 0), bevel=0.003)
    for s in (-1, 1):
        # Наплечник из трёх пластин.
        with m.bone(rig.rigid("Pauldron_L" if s > 0 else "Pauldron_R")):
            with m.at((s * 0.262, 1.385, 0), (0, 0, -s * 16)):
                for i in range(3):
                    r = 0.112 - i * 0.004
                    m.lathe([(r, -0.02 - i * 0.036), (r + 0.006, -0.026 - i * 0.036), (r + 0.004, -0.012 - i * 0.036), (r * 0.94, 0.014 - i * 0.03)]
                            + ([(r * 0.72, 0.05), (r * 0.36, 0.07), (0.0, 0.075)] if i == 0 else []), 12, mat="iron", caps=False, tint=1.15 - i * 0.07,
                            ring_tints=[1.5, 1.45, 1.1, 1.0] + ([1.05, 1.15, 1.2] if i == 0 else []), both=i > 0)
                m.rivets([(0, 0.072, 0)], 0.012, "gold", "y", 1.0)
    for s, side in ((-1, "R"), (1, "L")):
        with m.bone(rig.arm(side)):
            limb(m, [(s * 0.298, 1.24, 0), (s * 0.306, 1.12, 0), (s * 0.306, 1.0, 0), (s * 0.306, 0.89, 0)], [0.06, 0.06, 0.055, 0.044], "leather", 10)
            limb(m, [(s * 0.306, 1.07, 0), (s * 0.306, 1.06, 0), (s * 0.306, 0.945, 0), (s * 0.306, 0.92, 0)], [0.06, 0.067, 0.058, 0.064], "iron", 10, tint=1.15, tones=[1, 1.3, 1, 1.4])
            for y in (1.04, 0.965):
                m.lathe([(0.063, -0.008), (0.069, 0), (0.063, 0.008)], 10, (s * 0.306, y, 0), mat="leather", caps=False, tint=1.4)
    # Правая рука держит оружие, левая свободна или лежит на щите.
    with m.bone(rig.rigid("Hand_R")), m.at((-0.306, 0.845, 0), scale=(-1, 1, 1)):
        fist(m, "leather", 1.15)
    with m.at((0.306, 0.89, 0), scale=1.06):
        hand(m, 1, "leather")
    helmet_shape(m, 1.71, spike=False)
    m.shade(lambda p: np.clip(0.78 + p[..., 1] * 0.25, 0.78, 1.0))
    return m


def blade_ring(hy, hx, z, y=0.0, fuller=0.0):
    """Сечение клинка: широко по Y, тонко по X, с долом."""
    return [(0, y - hy, z), (hx, y - hy * 0.45, z), (hx * (1 - fuller), y, z), (hx, y + hy * 0.45, z), (0, y + hy, z), (-hx, y + hy * 0.45, z), (-hx * (1 - fuller), y, z), (-hx, y - hy * 0.45, z)]


@builder
def soldier_sword(name):
    m = Model(name, 73)
    with m.at((0, -0.52, 0)):
        rings = [blade_ring(0.034, 0.009, 0.1, fuller=0.55), blade_ring(0.033, 0.009, 0.5, fuller=0.55), blade_ring(0.03, 0.0085, 0.62, fuller=0.1), blade_ring(0.024, 0.007, 0.74), blade_ring(0.004, 0.002, 0.83)]
        m.loft(rings, "steel", tint=1.1, vary=0.04)
        m.extrude([(-0.02, -0.02), (-0.105, -0.012), (-0.118, 0.012), (-0.1, 0.022), (0, 0.016), (0.1, 0.022), (0.118, 0.012), (0.105, -0.012), (0.02, -0.02)], 0.03, "gold", 0.006,
                  (0, 0, 0.09), (0, 90, 90))
        m.lathe([(0.016, -0.075), (0.018, 0.0), (0.016, 0.08)], 8, (0, 0, 0.0), (90, 0, 0), "wood_dark")
        m.lathe([(0.012, -0.02), (0.026, -0.014), (0.03, 0), (0.026, 0.014), (0.012, 0.02)], 10, (0, 0, -0.09), (90, 0, 0), "gold")
    return m


@builder
def soldier_axe(name):
    m = Model(name, 79)
    with m.at((0, -0.52, 0)):
        m.tube([(0, 0, -0.16), (0, 0.004, 0.1), (0, 0, 0.5), (0, 0.004, 0.98)], [0.022, 0.019, 0.02, 0.022], "wood", 8, vary=0.08)
        for i in range(5):
            m.lathe([(0.021, -0.006), (0.025, 0), (0.021, 0.006)], 8, (0, 0.002, 0.08 + i * 0.026), (90, 0, 0), "leather", caps=False)
        # Бородка топора: контур в плоскости ZY, лезвие вниз.
        outline = [(0.76, 0.03), (0.94, 0.03), (0.95, -0.05), (0.99, -0.14), (1.03, -0.22), (0.93, -0.262), (0.8, -0.268), (0.66, -0.235), (0.6, -0.19), (0.72, -0.12), (0.765, -0.05)]
        n = len(outline)
        mid = np.array(outline).mean(0)
        rings = []
        for x, k in ((-0.004, 1.0), (-0.017, 0.86), (0.017, 0.86), (0.004, 1.0)):
            rings.append([(x, mid[1] + (b - mid[1]) * k, mid[0] + (a - mid[0]) * k) for a, b in outline])
        m.loft(rings, "steel", ring_tints=[1.5, 1.0, 1.0, 1.5], vary=0.04)
        m.box((0.05, 0.09, 0.11), (0, 0.0, 0.85), "iron", bevel=0.012, tint=1.2)
        m.box((0.036, 0.09, 0.05), (0, 0.075, 0.85), "steel", bevel=0.008, taper=(0.5, 0.6))
        m.rivets([(0.024, -0.005, 0.85)], 0.012, "gold", "x", 1.0)
        m.lathe([(0.02, 0), (0.014, 0.03), (0.0, 0.1)], 6, (0, 0.004, 0.97), (90, 0, 0), "steel")
        m.lathe([(0.02, 0), (0.028, 0.012), (0.018, 0.04)], 8, (0, 0, -0.15), (-90, 0, 0), "iron")
    return m


@builder
def soldier_shield(name):
    """Каплевидный щит: доски, железная кромка, умбон; лицом к +Z."""
    m = Model(name, 83)

    def curve(x):
        return -0.32 * x * x

    boards = 6
    for i in range(boards):
        x0, x1 = -0.28 + i * 0.56 / boards + 0.002, -0.28 + (i + 1) * 0.56 / boards - 0.002
        low = lambda x: -0.39 + 0.9 * abs(x) ** 1.9
        rings = [[(x0, y0, curve(x0) - 0.018), (x1, y1, curve(x1) - 0.018), (x1, y1, curve(x1) + 0.012), (x0, y0, curve(x0) + 0.012)] for y0, y1 in ((low(x0), low(x1)), (0.38, 0.38))]
        m.loft(rings, ("wood", "wood_light", "wood")[i % 3], tint=0.95 + m.rand(0.1), vary=0.03)
    xs = np.linspace(-0.29, 0.29, 11)
    rim = [(x, -0.395 + 0.9 * abs(x) ** 1.9, curve(x)) for x in xs] + [(0.29, 0.1, curve(0.29)), (0.29, 0.385, curve(0.29))] + [(x, 0.392, curve(x)) for x in xs[::-1][1:-1]] \
        + [(-0.29, 0.385, curve(0.29)), (-0.29, 0.1, curve(0.29)), (-0.29, -0.395 + 0.9 * 0.29 ** 1.9, curve(0.29))]
    m.tube(rim, 0.02, "iron", 6, caps=False, tint=1.2)
    for y in (0.2, -0.16):
        for a, b in zip(xs[:-1], xs[1:]):
            m.loft([[(x, y - 0.024, curve(x) + 0.008), (x, y + 0.024, curve(x) + 0.008), (x, y + 0.02, curve(x) + 0.02), (x, y - 0.02, curve(x) + 0.02)] for x in (a, b)], "iron", tint=1.15)
        m.rivets([(x, y, curve(x) + 0.02) for x in (-0.23, -0.14, 0.14, 0.23)], 0.011, "steel")
    m.lathe([(0.115, 0), (0.118, 0.012), (0.095, 0.02), (0.085, 0.035), (0.068, 0.065), (0.035, 0.085), (0.012, 0.092), (0, 0.11)], 14, (0, 0.02, 0.01), (90, 0, 0), "iron",
            ring_tints=[1, 1.4, 1.1, 1, 1.1, 1.2, 1.3, 1.5], tint=1.1)
    for i in range(6):
        a = i / 6 * TAU
        m.rivets([(math.cos(a) * 0.105, 0.02 + math.sin(a) * 0.105, 0.026)], 0.008, "steel")
    m.box((0.13, 0.03, 0.02), (0, 0.02, -0.045), "leather", bevel=0.006)
    return m


@builder
def soldier_crest(name):
    """Капитан: гребень на шлеме и плащ."""
    m = Model(name, 89)
    with m.bone(rig.rigid("Head")):
        for i in range(13):
            t = i / 12
            a = math.pi * (0.2 + 0.72 * t)
            z, y = math.cos(a) * 0.15 - 0.006, 1.71 + math.sin(a) * 0.17
            out = vec(0, math.sin(a), math.cos(a))
            length = 0.1 + 0.05 * math.sin(math.pi * t) + 0.04 * t
            p = vec(0, y, z)
            m.loft([[p + vec(x, 0, 0) * w + out * d + vec(0, math.cos(a), -math.sin(a)) * s for x, s in ((-1, -0.014), (1, -0.014), (1, 0.014), (-1, 0.014))]
                    for d, w in ((0, 0.012), (length * 0.5, 0.02), (length, 0.008))], "gold" if i % 2 else "cloth_red", vary=0.1, ring_tints=[0.8, 1, 1.25])
    with m.bone(rig.cape):
        xs = np.linspace(-1, 1, 15)
        rows = []
        for k, t in enumerate(np.linspace(0, 1, 9)):
            width = 0.2 + 0.13 * t
            rows.append([(x * width, 1.42 - 1.0 * t + 0.012 * math.cos(x * 9), -0.17 - 0.16 * t - 0.03 * (1 - x * x) + (0.01 + 0.03 * t) * math.sin(x * 11 + t)) for x in xs])
        m.loft(rows, "cloth_red", wrap=False, both=True, vary=0.05, ring_tints=[1.1] + [1] * 7 + [0.8])
    with m.bone(rig.rigid("Chest")):
        for s in (-1, 1):
            m.ball(0.026, (s * 0.17, 1.43, -0.1), "gold", 8, 4, (1, 1, 0.6))
        m.tube([(-0.17, 1.42, -0.09), (-0.12, 1.39, 0.13), (0, 1.36, 0.17), (0.12, 1.39, 0.13), (0.17, 1.42, -0.09)], 0.007, "gold", 5)
    return m


@builder
def soldier_face_1(name):
    m = Model(name, 91)
    head(m, "wood_dark", 1.0, stubble=True, covered=True)
    return m


@builder
def soldier_face_2(name):
    m = Model(name, 92)
    head(m, "wood", 1.1, beard="short", covered=True, brow=1.2, tone=1.04)
    return m


@builder
def soldier_face_3(name):
    m = Model(name, 93)
    head(m, "straw", 0.75, moustache=True, covered=True, age=0.5, tone=0.94)
    return m


# --- Руки от первого лица -------------------------------------------------

@builder
def fighter_hand(name):
    """Кулак в перчатке на вертикальной рукояти."""
    m = Model(name, 97)
    with m.at((0, 0, 0), (90, 0, 0), (1.02, 1.02, -1.02)):
        fist(m, "leather", 1.05)
    return m


@builder
def fighter_sleeve(name):
    """Предплечье вдоль +Z с наручем на ремнях."""
    m = Model(name, 101)
    n = 12
    ring = lambda r, z: [(math.cos(a) * r, math.sin(a) * r * 0.92, z) for a in np.arange(n) / n * TAU]
    m.loft([ring(0.034, -0.17), ring(0.042, -0.1), ring(0.054, 0.05), ring(0.062, 0.2), ring(0.066, 0.4), ring(0.075, 0.9)], "cloth_red", vary=0.05)
    return m


@builder
def fighter_bracer(name):
    m = Model(name, 103)
    n = 12
    ring = lambda r, z: [(math.cos(a) * r, math.sin(a) * r * 0.92, z) for a in np.arange(n) / n * TAU]
    m.loft([ring(0.046, -0.165), ring(0.05, -0.155), ring(0.052, -0.08), ring(0.062, 0.05), ring(0.068, 0.055), ring(0.06, 0.06)], "leather", caps=False, ring_tints=[1, 1.4, 1, 1, 1.4, 1.1])
    for z, r in ((-0.12, 0.051), (-0.04, 0.056), (0.025, 0.061)):
        m.loft([ring(r, z - 0.009), ring(r + 0.004, z), ring(r, z + 0.009)], "wood_dark", caps=False, tint=1.1)
        m.box((0.02, 0.008, 0.024), (0.006, r * 0.92 + 0.004, z), "gold", bevel=0.002)
    for z, r in ((-0.08, 0.052), (-0.005, 0.0575)):
        m.rivets([(x, r * 0.92 * math.sqrt(1 - (x / r) ** 2), z) for x in (-0.02, 0.03)], 0.006, "steel", "y")
    return m


def smith_arm(m, wrist, along):
    """Предплечье кузнеца: перчатка с крагой, голая кожа, закатанный рукав."""
    wrist, along = np.array(wrist, float), np.array(along, float)
    along /= np.linalg.norm(along)
    at = lambda d: wrist + along * d
    m.tube([at(-0.03), at(0.02), at(0.075), at(0.08), at(0.07)], [0.036, 0.04, 0.056, 0.053, 0.045], "leather", 12, tint=0.72, caps=False, ring_tints=[1, 1, 1.25, 1.1, 0.5], vary=0.06)
    m.tube([at(0.03), at(0.12), at(0.2), at(0.3)], [0.034, 0.041, 0.05, 0.055], "skin", 12, vary=0.025)
    m.tube([at(0.27), at(0.28), at(0.33), at(0.34), at(0.5)], [0.056, 0.066, 0.068, 0.062, 0.075], "plaster", 12, ring_tints=[0.7, 1.15, 1.1, 0.8, 1], vary=0.05)
    m.tube([at(0.036), at(0.05)], [0.0475, 0.0515], "wood_dark", 12, caps=False, vary=0.05)


@builder
def smith_hammer_hand(name):
    """Правая рука на рукояти молота: начало координат как у молота."""
    m = Model(name, 109)
    turn = np.array([[0, 0, 1], [1, 0, 0], [0, 1, 0]], float)
    with m.at((0.295, 0.029, 0), turn, (1, 1, -1)):
        fist(m, "leather", 0.72)
    smith_arm(m, (0.305, 0.036, 0.05), (0.62, 0.22, 0.75))
    return m


@builder
def smith_tongs_hand(name):
    """Левая рука на клещах: начало координат как у клещей."""
    m = Model(name, 113)
    turn = np.array([[0, 1, 0], [-1, 0, 0], [0, 0, 1]], float)
    with m.at((0.004, -0.03, 0.5), turn, (-1, 1, -1)):
        fist(m, "leather", 0.72)
    smith_arm(m, (0.058, -0.026, 0.52), (0.62, 0.1, 0.78))
    return m


# --- Телега ---------------------------------------------------------------

def wheel(m, pos, r=0.45):
    with m.at(pos, (0, 0, 90)):
        parts = 10
        for i in range(parts):
            a0, a1 = i / parts * TAU + 0.012, (i + 1) / parts * TAU - 0.012
            rings = [[(math.cos(a) * q, y, math.sin(a) * q) for q, y in ((r - 0.075, -0.035), (r - 0.012, -0.035), (r - 0.012, 0.035), (r - 0.075, 0.035))] for a in (a0, (a0 + a1) / 2, a1)]
            m.loft(rings, "wood_dark", tint=1.1 + m.rand(0.12))
        m.lathe([(r - 0.014, -0.03), (r, -0.03), (r, 0.03), (r - 0.014, 0.03)], 20, mat="iron", caps=False, tint=1.2)
        for i in range(parts):
            a = (i + 0.5) / parts * TAU
            m.tube([(math.cos(a) * 0.08, 0, math.sin(a) * 0.08), (math.cos(a) * (r - 0.06), 0, math.sin(a) * (r - 0.06))], [0.03, 0.022], "wood", 6, vary=0.08)
        m.lathe([(0.06, -0.1), (0.085, -0.09), (0.095, -0.04), (0.1, 0), (0.095, 0.04), (0.085, 0.09), (0.06, 0.1)], 12, mat="wood_dark")
        for y in (-0.06, 0.06):
            m.lathe([(0.092, -0.012), (0.1, -0.01), (0.1, 0.01), (0.092, 0.012)], 12, (0, y, 0), mat="iron", caps=False, tint=1.2)
        m.lathe([(0.035, -0.13), (0.04, -0.1), (0.04, 0.1), (0.035, 0.13)], 8, mat="iron")


def sack(m, pos, r=0.28, h=0.46, yaw=0):
    n = 14
    with m.at(pos, (m.rand(6), yaw, m.rand(6))):
        rows = [(0.7, 0), (0.98, 0.1), (1.0, 0.4), (0.85, 0.68), (0.45, 0.84), (0.2, 0.9), (0.32, 1.0)]
        m.loft([ellipse(r * k, r * k * 0.85, h * y, n) * (1 + m.rng.uniform(-0.04, 0.04, (n, 1)) * [1, 0, 1]) for k, y in rows], "straw", vary=0.08, tint=0.92, ring_tints=[0.7, 0.9, 1, 1.05, 1, 0.8, 1.1])
        m.lathe([(r * 0.21, -0.012), (r * 0.26, 0), (r * 0.21, 0.012)], 10, (0, h * 0.9, 0), mat="leather", caps=False)


@builder
def wagon(name):
    m = Model(name, 107)
    planks(m, (1.3, 0.06, 2.6), (0, 0.75, 0), 6, "z", nail_axis="y")
    for z in (-0.85, 0, 0.85):
        m.box((1.36, 0.09, 0.1), (0, 0.67, z), "wood_dark", bevel=0.014)
    for x in (-0.42, 0.42):
        m.box((0.09, 0.09, 2.7), (x, 0.6, 0), "wood_dark", bevel=0.014)
    for z in (-0.85, 0.85):
        m.cylinder(0.035, 1.6, (0, 0.45, z), (0, 0, 90), "iron", 8)
        for x in (-0.42, 0.42):
            m.box((0.1, 0.16, 0.13), (x, 0.51, z), "wood", bevel=0.014)
        for x in (-0.76, 0.76):
            wheel(m, (x, 0.45, z))
    for x in (-0.66, 0.66):
        planks(m, (0.035, 0.38, 2.6), (x, 0.97, 0), 3, "z", ("wood", "wood_dark"))
        for z in (-1.2, -0.4, 0.4, 1.2):
            m.box((0.06, 0.52, 0.07), (x * 1.04, 0.95, z), "wood_dark", bevel=0.01)
            m.rivets([(x * 1.04 + np.sign(x) * 0.03, y, z) for y in (0.86, 1.06)], 0.012, axis="x" if x > 0 else "-x")
    for z in (-1.3, 1.3):
        planks(m, (1.28, 0.38, 0.035), (0, 0.97, z), 3, "x", ("wood", "wood_dark"))
    for x in (-0.3, 0.3):
        m.tube([(x, 0.6, 1.3), (x, 0.55, 2.0), (x * 0.95, 0.5, 2.75)], [0.045, 0.04, 0.03], "wood", 7)
    m.box((0.75, 0.05, 0.06), (0, 0.51, 2.62), "wood_dark", bevel=0.012)
    for pos, yaw in (((-0.3, 1.01, -0.72), 12), ((0.3, 1.01, -0.6), -8), ((0, 1.47, -0.66), 25)):
        crate(m, (0.52, 0.45, 0.5), pos, (0, yaw, 0))
    for pos, yaw in (((-0.3, 0.78, 0.22), 0), ((0.3, 0.78, 0.32), 50), ((-0.02, 0.78, 0.86), 90), ((0.0, 1.13, 0.4), 30)):
        sack(m, pos, yaw=yaw)
    with m.at((0.42, 0.78, 0.9)):
        barrel_staves(m, [(0.14, 0), (0.17, 0.2), (0.14, 0.4)], 11, 0.02)
        m.cylinder(0.13, 0.015, (0, 0.385, 0), mat="wood_light", n=11)
        for y in (0.08, 0.32):
            hoop(m, 0.158, 0.158, y, 0.03, 22, 0.006, rivets=1)
    # Верёвка поверх груза и фонарная жердь.
    m.tube([(-0.68, 1.1, -0.9), (-0.45, 1.3, -0.88), (-0.2, 1.74, -0.8), (0.2, 1.74, -0.76), (0.5, 1.3, -0.72), (0.68, 1.1, -0.7)], 0.013, "straw", 5, tint=0.8)
    m.shade(lambda p: np.clip(0.7 + p[..., 1] * 0.35, 0.7, 1.0))
    return m
