"""Люди, их одежда и оружие, руки от первого лица, обозная телега."""
import math

import numpy as np

from modelkit import Model, TAU, ellipse, vec
from models_forge import barrel_staves, crate, hoop, nails, planks

BUILDERS = {}
LIPS = (0.86, 0.6, 0.55)


def builder(fn):
    BUILDERS[fn.__name__] = fn
    return fn


# --- Тело -----------------------------------------------------------------

def head(m, hair="wood_dark", beard=None, hair_tint=1.0, helmeted=False):
    """Голова: центр на высоте 1.62, лицом к +Z."""
    n = 12
    m.lathe([(0.062, 1.4), (0.054, 1.46), (0.056, 1.53)], 10, mat="skin", tint=0.88, caps=False)
    rows = [(0.03, 0.03, 1.488, 0.055), (0.062, 0.062, 1.5, 0.036), (0.084, 0.088, 1.532, 0.016), (0.096, 0.104, 1.575, 0.006), (0.1, 0.11, 1.62, 0.002),
            (0.106, 0.114, 1.662, 0), (0.104, 0.112, 1.705, -0.004), (0.086, 0.094, 1.745, -0.008), (0.05, 0.054, 1.77, -0.01)]
    m.loft([ellipse(rx, rz, y, n, (0, z), math.pi / n, 0.86) for rx, rz, y, z in rows], "skin", vary=0.025)
    # Нос, глаза, губы, уши.
    m.loft([[(-0.011, 1.655, 0.103), (0.011, 1.655, 0.103), (0.008, 1.655, 0.116), (-0.008, 1.655, 0.116)],
            [(-0.016, 1.61, 0.1), (0.016, 1.61, 0.1), (0.01, 1.606, 0.142), (-0.01, 1.606, 0.142)],
            [(-0.02, 1.588, 0.098), (0.02, 1.588, 0.098), (0.012, 1.588, 0.134), (-0.012, 1.588, 0.134)]], "skin", tint=1.04)
    for s in (-1, 1):
        m.box((0.036, 0.02, 0.016), (s * 0.044, 1.64, 0.103), "paper", (0, s * 14, 0), bevel=0.006, tint=1.12, vary=0)
        m.box((0.015, 0.018, 0.006), (s * 0.042, 1.64, 0.111), "ash", (0, s * 14, 0), bevel=0.003, vary=0)
        m.box((0.046, 0.011, 0.018), (s * 0.044, 1.653, 0.106), "skin", (0, s * 14, s * -5), bevel=0.004, tint=0.9, vary=0)
        m.box((0.05, 0.011, 0.012), (s * 0.045, 1.677, 0.113), hair, (0, s * 14, s * 7), bevel=0.004, tint=hair_tint * 0.9)
        m.ball(0.026, (s * 0.106, 1.628, -0.006), "skin", 7, 4, (0.42, 1.25, 0.9), tint=0.95)
    m.box((0.05, 0.009, 0.012), (0, 1.555, 0.108), "skin", bevel=0.003, tint=LIPS, vary=0)
    m.box((0.038, 0.009, 0.012), (0, 1.545, 0.107), "skin", bevel=0.003, tint=LIPS, vary=0)
    if beard:
        rows = [(0.02, 0.02, 1.43, 0.075), (0.052, 0.04, 1.455, 0.062), (0.08, 0.07, 1.495, 0.038), (0.098, 0.095, 1.535, 0.022), (0.103, 0.09, 1.58, 0.004)]
        full = [ellipse(rx, rz, y, 16, (0, z)) for rx, rz, y, z in rows]
        m.loft([r[1:8] for r in full], beard, wrap=False, both=True, tint=hair_tint, vary=0.16)
        for s in (-1, 1):
            m.box((0.045, 0.016, 0.018), (s * 0.022, 1.573, 0.112), beard, (0, s * 12, s * -16), bevel=0.005, tint=hair_tint)
    rows = [(0.112, 0.116, 1.6, -0.014), (0.115, 0.122, 1.66, -0.014), (0.114, 0.122, 1.715, -0.012), (0.096, 0.102, 1.762, -0.012), (0.05, 0.052, 1.788, -0.012)]
    full = [ellipse(rx, rz, y, 16, (0, z)) for rx, rz, y, z in rows]
    # Волосы открывают лицо спереди и сходятся на макушке.
    m.loft([r[np.arange(7, 18) % 16] for r in full[:3]], hair, wrap=False, both=True, tint=hair_tint, vary=0.16)
    if not helmeted:
        m.loft(full[2:], hair, tint=hair_tint, vary=0.16)
        for i in range(7):
            a = 0.35 + i * 0.4
            m.box((0.036, 0.03, 0.022), (math.cos(a) * 0.1, 1.722 + m.rand(0.006), math.sin(a) * 0.106 - 0.01), hair, (0, 90 - math.degrees(a), m.rand(20)), bevel=0.007,
                  tint=hair_tint, vary=0.15)


def hand(m, side=1, mat="skin"):
    """Расслабленная кисть: запястье в начале координат, пальцы вниз."""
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
    cloth(m, [(0.3, 0.28, 0.07, 0, 1), (0.31, 0.29, 0.085, 0, 1), (0.275, 0.25, 0.35, 0, 0.8), (0.225, 0.19, 0.72, 0, 0.45), (0.2, 0.158, 0.93, 0, 0.1)],
          "plaster", 9, 0.07, 36, tones=[0.7, 1.15, 0.95, 0.95, 0.85])
    cloth(m, [(0.2, 0.158, 0.93, 0, 0), (0.215, 0.165, 1.02, 0, 0), (0.235, 0.17, 1.2, 0, 0), (0.24, 0.155, 1.33, 0, 0), (0.19, 0.12, 1.41, 0, 0), (0.09, 0.08, 1.46, 0, 0)],
          "plaster", 5, 0.02, 24, tones=[0.85, 0.95, 1, 1.05, 1.1, 1.1], power=0.92)
    # Распах с тесьмой и шнуровкой.
    for i in range(5):
        y = 1.12 + i * 0.05
        m.box((0.07, 0.007, 0.007), (0, y, 0.176 - max(0, i - 2) * 0.007), "plaster", (0, 0, 24 if i % 2 else -24), bevel=0.002, tint=0.5)
    for s in (-1, 1):
        limb(m, [(s * 0.2, 1.36, 0), (s * 0.265, 1.32, 0.0), (s * 0.3, 1.2, 0.0), (s * 0.31, 1.08, 0.01)], [0.075, 0.082, 0.076, 0.084], "plaster", 10,
             tones=[1, 1.1, 1, 0.85])
    return m


@builder
def visitor_body(name):
    m = Model(name, 37)
    for x in (-0.09, 0.09):
        boot(m, x, "leather")
    for s in (-1, 1):
        limb(m, [(s * 0.306, 1.12, 0.01), (s * 0.312, 1.02, 0.03), (s * 0.308, 0.93, 0.075), (s * 0.306, 0.915, 0.082)], [0.06, 0.056, 0.05, 0.054], "wood_dark", 9)
        limb(m, [(s * 0.307, 0.945, 0.068), (s * 0.306, 0.905, 0.086)], [0.056, 0.055], "leather", 9, tint=1.2)
        with m.at((s * 0.304, 0.925, 0.078), (-24, 0, 0), 0.98):
            hand(m, s)
    belt(m, 0.206, 0.166, 0.935)
    pouch(m, 0.19, 0.85, 0.13, 50)
    # Нож в ножнах и моток верёвки.
    with m.at((-0.2, 0.86, 0.09), (6, -40, 8)):
        m.box((0.032, 0.16, 0.016), (0, -0.03, 0), "leather", bevel=0.005, taper=(1.25, 1))
        m.box((0.022, 0.085, 0.018), (0, 0.09, 0), "wood", bevel=0.006)
        m.box((0.045, 0.01, 0.02), (0, 0.047, 0), "iron", bevel=0.003)
    head(m)
    return m


@builder
def hat_straw(name):
    m = Model(name, 41)
    n = 20
    ring = lambda r, y, wave=0.0: ellipse(r, r, y, n) + np.stack([np.zeros(n), wave * np.cos(np.arange(n) / n * TAU * 3 + 1), np.zeros(n)], 1)
    m.loft([ring(0.118, 1.745), ring(0.2, 1.738, 0.006), ring(0.3, 1.742, 0.014), ring(0.305, 1.752, 0.014), ring(0.2, 1.758, 0.006), ring(0.128, 1.768)], "straw",
           caps=False, vary=0.14, ring_tints=[0.7, 0.75, 0.8, 1.2, 1.05, 0.9])
    m.loft([ring(0.128, 1.768), ring(0.132, 1.8), ring(0.122, 1.86), ring(0.1, 1.89), ring(0.05, 1.9)], "straw", vary=0.14, ring_tints=[0.85, 1, 1.05, 1.2, 1.1])
    m.loft([ring(0.132, 1.772), ring(0.137, 1.776), ring(0.137, 1.8), ring(0.13, 1.804)], "cloth_red", caps=False)
    for i in range(12):
        a = i / 12 * TAU + 0.1
        m.tube([(math.cos(a) * 0.29, 1.75 + 0.014 * math.cos(a * 3 + 1), math.sin(a) * 0.29), (math.cos(a) * 0.33, 1.742 + m.rand(0.015), math.sin(a + 0.05) * 0.33)], [0.005, 0.002], "straw", 3)
    m.tube([(0.12, 1.79, 0.06), (0.15, 1.86, 0.06), (0.16, 1.95, 0.02)], [0.004, 0.005, 0.002], "leaf", 4)
    return m


@builder
def hat_scarf(name):
    m = Model(name, 43)
    n = 18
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
    return m


def helmet_shape(m, y=1.7, band="iron", spike=True, mail=True, cloth_mat=None):
    """Клёпаный шлем с наносником и кольчужной бармицей."""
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
    return m


@builder
def hat_hood(name):
    m = Model(name, 53)
    n = 18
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
    return m


# --- Солдат ---------------------------------------------------------------

def coat(name, mat, trim, seed):
    m = Model(name, seed)
    cloth(m, [(0.265, 0.24, 0.56, 0, 1), (0.27, 0.245, 0.575, 0, 1), (0.235, 0.205, 0.76, 0, 0.8), (0.195, 0.155, 0.98, 0, 0.1)], mat, 8, 0.075, 32, tones=[0.65, 1.0, 0.95, 0.85])
    cloth(m, [(0.268, 0.243, 0.57, 0, 1), (0.272, 0.248, 0.6, 0, 1), (0.266, 0.24, 0.618, 0, 1)], trim, 8, 0.075, 32, caps=False)
    cloth(m, [(0.195, 0.155, 0.98, 0, 0), (0.21, 0.165, 1.08, 0, 0), (0.24, 0.175, 1.25, 0, 0), (0.245, 0.16, 1.36, 0, 0), (0.18, 0.12, 1.43, 0, 0), (0.08, 0.075, 1.46, 0, 0)], mat, 5, 0.012, 24,
          tones=[0.85, 0.95, 1, 1.05, 1.1, 1.0], power=0.9)
    # Рукава до локтя.
    limb(m, [(-0.2, 1.37, 0), (-0.27, 1.34, 0), (-0.3, 1.22, 0.015), (-0.305, 1.15, 0.03)], [0.075, 0.08, 0.072, 0.078], mat, 10)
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
        limb(m, [(x, 0.26, -0.01), (x, 0.42, 0.0), (x, 0.52, 0.012), (x, 0.74, 0.0)], [0.06, 0.066, 0.072, 0.085], "leather", 9, tint=0.95)
        # Наколенник.
        m.ball(0.062, (x, 0.5, 0.03), "iron", 9, 5, (0.95, 1.05, 0.85), tint=1.15)
        m.rivets([(x, 0.5, 0.083)], 0.009, "steel")
    belt(m, 0.202, 0.163, 0.985, 0.06)
    pouch(m, -0.18, 0.9, 0.14, -48)
    # Кираса с ребром посередине, под ней кольчужный подол.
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
        # Наплечник из трёх пластин.
        with m.at((s * 0.262, 1.385, 0), (0, 0, -s * 16)):
            for i in range(3):
                r = 0.112 - i * 0.004
                m.lathe([(r, -0.02 - i * 0.036), (r + 0.006, -0.026 - i * 0.036), (r + 0.004, -0.012 - i * 0.036), (r * 0.94, 0.014 - i * 0.03)]
                        + ([(r * 0.72, 0.05), (r * 0.36, 0.07), (0.0, 0.075)] if i == 0 else []), 12, mat="iron", caps=False, tint=1.15 - i * 0.07,
                        ring_tints=[1.5, 1.45, 1.1, 1.0] + ([1.05, 1.15, 1.2] if i == 0 else []), both=i > 0)
            m.rivets([(0, 0.072, 0)], 0.012, "gold", "y", 1.0)
    # Левая рука согнута.
    limb(m, [(-0.303, 1.2, 0.02), (-0.306, 1.1, 0.045), (-0.29, 1.03, 0.12), (-0.27, 0.985, 0.2)], [0.056, 0.055, 0.05, 0.044], "leather", 9)
    limb(m, [(-0.287, 1.022, 0.13), (-0.273, 0.99, 0.19)], [0.057, 0.05], "iron", 9, tint=1.2)
    with m.at((-0.27, 0.985, 0.2), (-62, 0, 0)):
        hand(m, -1, "leather")
    head(m, "wood_dark", None, helmeted=True)
    helmet_shape(m, 1.71, spike=False)
    m.shade(lambda p: np.clip(0.78 + p[..., 1] * 0.25, 0.78, 1.0))
    return m


@builder
def soldier_arm(name):
    """Правая рука: плечо в начале координат, кулак на высоте -0.52."""
    m = Model(name, 71)
    limb(m, [(-0.01, 0.0, 0), (0, -0.12, 0), (0, -0.24, 0.0), (0, -0.36, 0.0), (0, -0.475, 0.0)], [0.068, 0.066, 0.06, 0.056, 0.044], "leather", 10)
    limb(m, [(0, -0.29, 0), (0, -0.3, 0), (0, -0.42, 0), (0, -0.445, 0)], [0.06, 0.067, 0.058, 0.064], "iron", 10, tint=1.15, tones=[1, 1.3, 1, 1.4])
    for y in (-0.32, -0.4):
        m.lathe([(0.063, -0.008), (0.069, 0), (0.063, 0.008)], 10, (0, y, 0), mat="leather", caps=False, tint=1.4)
    with m.at((0, -0.52, 0)):
        fist(m, "leather", 1.15)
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
    for i in range(13):
        t = i / 12
        a = math.pi * (0.2 + 0.72 * t)
        z, y = math.cos(a) * 0.15 - 0.006, 1.71 + math.sin(a) * 0.17
        out = vec(0, math.sin(a), math.cos(a))
        length = 0.1 + 0.05 * math.sin(math.pi * t) + 0.04 * t
        p = vec(0, y, z)
        m.loft([[p + vec(x, 0, 0) * w + out * d + vec(0, math.cos(a), -math.sin(a)) * s for x, s in ((-1, -0.014), (1, -0.014), (1, 0.014), (-1, 0.014))]
                for d, w in ((0, 0.012), (length * 0.5, 0.02), (length, 0.008))], "gold" if i % 2 else "cloth_red", vary=0.1, ring_tints=[0.8, 1, 1.25])
    xs = np.linspace(-1, 1, 15)
    rows = []
    for k, t in enumerate(np.linspace(0, 1, 9)):
        width = 0.2 + 0.13 * t
        rows.append([(x * width, 1.42 - 1.0 * t + 0.012 * math.cos(x * 9), -0.17 - 0.16 * t - 0.03 * (1 - x * x) + (0.01 + 0.03 * t) * math.sin(x * 11 + t)) for x in xs])
    m.loft(rows, "cloth_red", wrap=False, both=True, vary=0.05, ring_tints=[1.1] + [1] * 7 + [0.8])
    for s in (-1, 1):
        m.ball(0.026, (s * 0.17, 1.43, -0.1), "gold", 8, 4, (1, 1, 0.6))
    m.tube([(-0.17, 1.42, -0.09), (-0.12, 1.39, 0.13), (0, 1.36, 0.17), (0.12, 1.39, 0.13), (0.17, 1.42, -0.09)], 0.007, "gold", 5)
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
    m.loft([ring(0.034, -0.17), ring(0.042, -0.1), ring(0.054, 0.05), ring(0.062, 0.2), ring(0.062, 0.32)], "cloth_red", vary=0.05)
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
    for z in (-0.08, -0.005):
        m.rivets([(-0.02, 0.05, z), (0.03, 0.047, z)], 0.006, "steel", "y")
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
