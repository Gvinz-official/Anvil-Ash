"""Женские и детские лица, их причёски и платки.

Лепка отдельная от мужской в anatomy.py: овал лица, миндалевидный разрез глаз, полные губы.
Глаза, рот и подбородок стоят там же, где у мужчин, поэтому скелет и мимика общие.
"""
import math
from dataclasses import dataclass

import numpy as np

import rig
from anatomy import BASE, HAIR, IRIS, SOLID, grow, smooth, sphere_points, wobble
from modelkit import TAU, vec
from sculpt import capsule, carve, ellipsoid, smin

EYE = vec(0.0405, 1.6385, 0.0835)
MOUTH = 1.5538


@dataclass
class Face:
    """Черты лица; 1.0 — обычная взрослая женщина."""
    seed: float = 1.0
    age: float = 0.0
    child: float = 0.0
    full: float = 0.3      # полнота щёк
    jaw: float = 1.0       # ширина челюсти
    nose: float = 1.0      # длина и крупность носа
    lips: float = 1.0
    eyes: float = 1.0
    smile: float = 0.5
    freckles: float = 0.0
    iris: str = "brown"
    tone: float = 1.0

    @property
    def eye_r(self):
        return 0.0172 * (1 + 0.05 * self.child)

    @property
    def chin_y(self):
        return 1.5 + 0.012 * self.child


def lids(face, dx):
    """Верхний и нижний край разреза глаза; dx от -1 у носа до 1 у виска."""
    size = face.eyes * (1 + 0.14 * face.child)
    arc = np.clip(1 - dx ** 2, 0, 1)
    tilt = 0.0013 * dx * (1 - face.age * 0.9)
    top = tilt + 0.0073 * size * (1 - 0.2 * face.age) * arc ** 0.62 * (1 - 0.08 * dx)
    low = tilt - 0.0066 * size * arc ** 0.8 * (1 + 0.14 * dx)
    return top, low


def eye_width(face):
    return 0.0182 * (0.6 + 0.4 * face.eyes) * (1 + 0.04 * face.child)


def lips(x, y, face):
    """Рельеф губ на поверхности лица: выпуклость в метрах, маска цвета, близость к линии рта."""
    k = face.lips * (1 - 0.3 * face.age)
    u = x / (0.0252 - 0.0035 * face.child)
    arc = np.clip(1 - u ** 2, 1e-6, 1)
    dy = y - MOUTH - 0.0024 * face.smile * u ** 2 + 0.0004
    # Верхняя губа с ложбинкой посередине, нижняя полнее.
    top = 0.0082 * k * arc ** 0.85 * (1 - 0.2 * np.exp(-(u / 0.15) ** 2))
    low = 0.0098 * k * arc ** 0.6
    t = np.where(dy > 0, dy / top, -dy / low)
    bulge = np.where(dy > 0, 0.0027, 0.0037) * k * arc ** 0.4 * np.sin(np.clip(t, 0, 1) ** 0.75 * math.pi)
    inside = smooth(1.0, 1.12, np.abs(u))
    line = np.exp(-(dy / 0.001) ** 2) * (1 - inside)
    corner = np.exp(-(((np.abs(u) - 1.04) * 0.025 / 0.0036) ** 2) - (dy / 0.0036) ** 2)
    return bulge - 0.0017 * line - 0.0011 * corner, smooth(1.12, 0.86, t) * smooth(1.04, 0.94, np.abs(u)), line


def field_of(face):
    t, child, age = face, face.child, face.age
    w = eye_width(face)

    def field(p):
        q = np.stack([np.abs(p[..., 0]), p[..., 1], p[..., 2]], -1)
        x, y, z = q[..., 0], q[..., 1], q[..., 2]
        # Череп, лоб и виски, сужение к подбородку.
        f = ellipsoid(q, (0, 1.684, -0.012), (0.098, 0.094, 0.12))
        f = smin(f, ellipsoid(q, (0.028, 1.678, 0.034), (0.058, 0.062, 0.062)), 0.03)
        f = smin(f, ellipsoid(q, (0, 1.602, 0.018), (0.0765, 0.082, 0.076)), 0.032)
        f = smin(f, ellipsoid(q, (0, t.chin_y + 0.052, 0.034), (0.057 * t.jaw, 0.05, 0.058)), 0.03)
        f = smin(f, capsule(q, (0.056 * t.jaw, 1.576, 0.002), (0.014 * t.jaw, t.chin_y + 0.016, 0.07), 0.0155, 0.0145), 0.032)
        f = smin(f, ellipsoid(q, (0, t.chin_y + 0.0145, 0.0825), (0.0175 * t.jaw, 0.0148, 0.0165)), 0.018)
        # Скулы и щёки: с возрастом щека опускается.
        f = smin(f, ellipsoid(q, (0.053, 1.612, 0.06), (0.026, 0.017, 0.026)), 0.028)
        cheek = 0.5 * t.full + 0.45 * child
        f = smin(f, ellipsoid(q, (0.0425, 1.586 - 0.012 * age, 0.059), (0.022 + 0.013 * cheek, 0.023 + 0.009 * cheek, 0.021 + 0.012 * cheek)), 0.026)
        if t.full > 0.6:
            f = smin(f, ellipsoid(q, (0, t.chin_y - 0.004, 0.045), (0.036, 0.016, 0.034)), 0.02 * t.full)
        # Шея расширяется к вороту.
        f = smin(f, capsule(q, (0, 1.36, -0.02), (0, 1.445, -0.018), 0.068, 0.0535), 0.02)
        f = smin(f, capsule(q, (0, 1.42, -0.018), (0, 1.56, -0.014), 0.0525 + 0.004 * t.full, 0.049), 0.026)
        f = smin(f, capsule(q, (0.012, 1.41, 0.028), (0.062, 1.57, -0.02), 0.006, 0.01), 0.024)
        # Глазницы неглубокие, надбровье едва намечено.
        f = smin(f, capsule(q, (0.016, 1.668, 0.094), (0.062, 1.6695, 0.073), 0.0062, 0.005), 0.024)
        f = carve(f, ellipsoid(q, (0.0405, 1.641, 0.1175), (0.027, 0.0165, 0.019)), 0.018)
        f = carve(f, ellipsoid(q, (0.0155, 1.6425, 0.1165), (0.0065, 0.011, 0.0095)), 0.012)
        # Нос: узкая спинка, вздёрнутый кончик, маленькие крылья.
        out = 0.0095 * (t.nose - 1) - 0.007 * child
        short = 0.004 * child
        tip = 1.6045 + short - 0.004 * (t.nose - 1)
        f = smin(f, capsule(q, (0, 1.66, 0.0955 - 0.002 * child), (0, tip + 0.007, 0.1165 + out), 0.0062, 0.0074 + 0.0006 * child), 0.013)
        f = smin(f, ellipsoid(q, (0, tip, 0.1195 + out), (0.0094 * (0.5 + t.nose / 2), 0.0088, 0.0098)), 0.0075)
        f = smin(f, ellipsoid(q, (0.0106 * (0.6 + 0.4 * t.nose), tip - 0.0045, 0.1075 + out * 0.4), (0.0064, 0.0066, 0.0092)), 0.0065)
        f = carve(f, ellipsoid(q, (0.0058, tip - 0.0115, 0.1135 + out * 0.6), (0.0028, 0.0042, 0.0047)), 0.0028)
        # Рот.
        f = smin(f, ellipsoid(q, (0, MOUTH + 0.002, 0.0795), (0.029, 0.021, 0.0185)), 0.018)
        f = carve(f, capsule(q, (0, tip - 0.014, 0.112), (0, MOUTH + 0.0112, 0.1085), 0.0021, 0.003), 0.0055)
        f = f - lips(x, y, t)[0] * smooth(0.05, 0.075, z)
        f = carve(f, ellipsoid(q, (0, MOUTH - 0.0195, 0.101), (0.016, 0.0045, 0.0055)), 0.009)
        # Веки: шар глаза, миндалевидный разрез, складка верхнего века.
        f = smin(f, np.linalg.norm(q - EYE, axis=-1) - (t.eye_r + 0.0026), 0.0055)
        dx = (x - EYE[0]) / w
        dy = y - EYE[1]
        top, low = lids(t, dx)
        opening = np.maximum.reduce([dy - top, low - dy, (np.abs(dx) - 1) * w, EYE[2] - z])
        f = carve(f, opening, 0.0011)
        ahead = smooth(0.082, 0.094, z)
        crease = np.exp(-((dy - top - 0.0046) / 0.0013) ** 2) * smooth(1.2, 0.75, np.abs(dx)) * ahead
        f = f + 0.0013 * crease
        # Ухо: раковина с завитком и мочкой.
        e = q - vec(0.0945, 1.632, -0.012)
        turn = np.stack([e[..., 0] * 0.9 + e[..., 2] * 0.43, e[..., 1], e[..., 2] * 0.9 - e[..., 0] * 0.43], -1)
        ear = ellipsoid(turn, (0.004, 0.002, -0.004), (0.0075, 0.028, 0.0178))
        ear = carve(ear, ellipsoid(turn, (0.0115, 0.005, -0.002), (0.0068, 0.018, 0.0108)), 0.004)
        ear = smin(ear, capsule(turn, (0.0085, 0.015, -0.007), (0.0075, -0.01, -0.007), 0.0027), 0.004)
        f = smin(f, ear, 0.006)
        if age:
            front = smooth(0.05, 0.09, z)
            lines = np.sin((y - 1.69 + 0.006 * np.cos(x * 30)) * TAU / 0.0125) * smooth(1.685, 1.692, y) * smooth(1.728, 1.718, y) * smooth(0.07, 0.04, x)
            f = f + 0.0006 * age * lines * front
            f = carve(f, capsule(q, (0.0175, 1.596, 0.1085), (0.0335, 1.558, 0.0945), 0.0012 + 0.0008 * age), 0.007)
            f = carve(f, capsule(q, (0.0315, 1.5465, 0.094), (0.0325, 1.528, 0.086), 0.0008 + 0.0006 * age), 0.007)
            f = smin(f, ellipsoid(q, (0.0405, 1.6215, 0.0925), (0.0145, 0.0022 + 0.0016 * age, 0.005)), 0.006)
            # Гусиные лапки: от улыбки, а не от суровости.
            for lift in (-0.35, 0.05, 0.45):
                f = carve(f, capsule(q, (0.063, 1.639 + lift * 0.004, 0.0865), (0.0735, 1.639 + lift * 0.021, 0.074), 0.0007 * age, 0.0003), 0.003)
        return f + 0.0005 * wobble(p, 26, t.seed) + 0.00018 * wobble(p, 75, t.seed + 3)

    return field


def hairline(p):
    """Высота, с которой начинаются волосы."""
    x, z = np.abs(p[..., 0]), p[..., 2]
    front = 1.7345 - 0.07 * smooth(0.035, 0.092, x) + 0.0025 * np.cos(x * 60)
    return np.where(z > 0.02, front, 1.572 + np.maximum(z + 0.035, 0) * 1.95)


def paint_of(face, hair):
    skin = np.array([0.571, 0.274, 0.147])
    under = np.array(HAIR[hair]) / skin
    rng = np.random.default_rng(int(face.seed * 100))
    dots = np.stack([rng.uniform(0, 0.062, 90) * rng.choice([-1, 1], 90), rng.normal(1.612, 0.011, 90), np.full(90, 0.12)], 1)
    w = eye_width(face)

    def paint(p):
        q = np.stack([np.abs(p[:, 0]), p[:, 1], p[:, 2]], 1)
        x, y, z = q.T
        c = np.ones((len(p), 3)) * face.tone * [1.03, 1.05, 1.08]
        spot = lambda a, r: np.exp(-(np.linalg.norm((q - a) / r, axis=1) ** 2))[:, None]
        glow = 1 + 0.5 * face.child
        c *= 1 + glow * spot((0.055, 1.597, 0.08), (0.026, 0.018, 0.04)) * (0.07, -0.15, -0.12)
        c *= 1 + spot((0, 1.605, 0.127), (0.013, 0.01, 0.014)) * (0.05, -0.12, -0.1)
        c *= 1 + spot((0, face.chin_y + 0.014, 0.1), (0.014, 0.01, 0.014)) * (0.03, -0.06, -0.05)
        c *= 1 + spot((0.105, 1.632, -0.02), (0.016, 0.04, 0.03)) * (0.08, -0.16, -0.14)
        c *= 1 + (0.03 * wobble(p, 45, face.seed) + 0.025 * wobble(p, 130, face.seed))[:, None] * (0.5, 1, 1)
        # Веки: тень в складке, тёмная кромка у ресниц.
        dx, dy = (x - EYE[0]) / w, y - EYE[1]
        top, low = lids(face, np.clip(dx, -1, 1))
        near = (smooth(1.35, 0.8, np.abs(dx)) * (z > 0.08))[:, None]
        c *= 1 - near * np.exp(-((dy - top - 0.004) / 0.0045) ** 2)[:, None] * (0.13, 0.24, 0.2)
        c *= 1 - near * np.exp(-((dy - top) / 0.0014) ** 2)[:, None] * 0.4
        c *= 1 - near * np.exp(-((dy - low + 0.003) / 0.004) ** 2)[:, None] * (0.05, 0.12, 0.09) * (1 + face.age)
        # Губы: темнее к линии рта, мягкий край.
        _, lip, line = lips(x, y, face)
        lip = (lip * (z > 0.06))[:, None]
        rose = np.array([0.82, 0.42, 0.46]) * (1 - face.age * 0.1) + np.array([0.0, 0.12, 0.12]) * face.age
        c = c * (1 - lip) + lip * rose * face.tone
        c *= 1 - 0.55 * (line * (z > 0.06))[:, None]
        if face.freckles:
            d = np.linalg.norm(p[:, None, :2] - dots[None, :, :2], axis=2).min(1)
            c *= 1 - face.freckles * (smooth(0.0021, 0.0007, d) * (z > 0.06) * (1 - lip[:, 0]))[:, None] * (0.18, 0.32, 0.36)
        if face.age:
            c *= 1 - 0.09 * face.age * smooth(0.35, 0.8, wobble(p, 95, face.seed + 9))[:, None]
        scalp = smooth(-0.003, 0.007, y - hairline(p)) * (np.linalg.norm(np.stack([x - 0.106, (y - 1.632) * 0.6, z + 0.018], 1), axis=1) > 0.022)
        return c * (1 - scalp[:, None]) + under * 0.75 * scalp[:, None]

    return paint


def _axis(low, high, a, b, coarse, fine):
    """Узлы сетки: частые между a и b, редкие по краям."""
    part = lambda u, v, step: np.linspace(u, v, max(2, int(math.ceil((v - u) / step)) + 1))
    return np.concatenate([part(low, a, coarse)[:-1], part(a, b, fine), part(b, high, coarse)[1:]])


def _quads(grid, flip=False):
    a, b, c, d = grid[:-1, :-1], grid[:-1, 1:], grid[1:, 1:], grid[1:, :-1]
    if flip:
        b, d = d, b
    return np.concatenate([np.stack([a, b, c], 2), np.stack([a, c, d], 2)]).reshape(-1, 3, 3)


def _eye(m, face, side):
    centre = EYE * [side, 1, 1]
    r, w = face.eye_r, eye_width(face)

    def patch(radius, azimuths, heights, mat, paint):
        a, h = np.meshgrid(azimuths, heights)
        p = np.stack([centre[0] + radius * np.sin(a) * np.cos(h), centre[1] + radius * np.sin(h), centre[2] + radius * np.cos(a) * np.cos(h)], -1)
        m.add(_quads(p), mat, _quads(paint(a, h)), closed=False)

    patch(r, np.linspace(-1.25, 1.25, 17), np.linspace(-0.8, 0.8, 13), "eye",
          lambda a, h: np.stack([0.7 - 0.1 * np.abs(a), 0.66 - 0.17 * np.abs(a), 0.64 - 0.18 * np.abs(a)], -1) * (1 - 0.5 * smooth(0.12, 0.5, h))[..., None] / BASE)
    # Радужка крупная: верхнее веко чуть прикрывает её, и взгляд не выглядит испуганным.
    turn = np.linspace(0, TAU, 41)
    grow_iris = 1 + 0.1 * face.child
    radii = np.array([0.0, 0.0036, 0.0039, 0.0056, 0.0075, 0.0085]) * grow_iris
    colour = np.array(IRIS[face.iris])
    shades = [np.array([0.006] * 3), np.array([0.006] * 3), colour * 0.45, colour * 1.0, colour * 0.7, colour * 0.08]
    streak = 1 + 0.3 * np.sin(turn * 11 + 1) * np.sin(turn * 6)
    streak[-1] = streak[0]
    rings, tones = [], []
    for k, (q, shade) in enumerate(zip(radii, shades)):
        rings.append(np.stack([centre[0] + side * 0.001 + q * np.cos(turn), centre[1] + 0.0003 + q * np.sin(turn), np.full(41, centre[2] + np.sqrt((r + 0.0004) ** 2 - q * q))], 1))
        # Сверху радужку затеняет веко, снизу свет её просвечивает.
        light = (1 - 0.35 * np.sin(turn))[:, None] if k > 1 else 1
        tones.append(shade * (streak[:, None] if k in (2, 3, 4) else np.ones((41, 1))) * light / BASE)
    with m.bone(rig.rigid("Gaze")):
        m.add(_quads(np.array(rings), True), "eye", _quads(np.array(tones), True), closed=False)

    across = np.linspace(-1, 1, 19)
    top, low = lids(face, across)
    # Кромка века лежит на шаре чуть большего радиуса.
    edge = lambda dy, lift: np.stack([centre[0] + side * across * w, centre[1] + dy, centre[2] + np.sqrt(np.maximum((r + lift) ** 2 - (across * w) ** 2 - dy ** 2, 2e-5))], 1)
    with m.bone(rig.rigid("Lids")):
        patch(r + 0.0021, np.linspace(-1.12, 1.12, 17), np.linspace(0.52, 1.6, 9), "skin", lambda a, h: np.ones((*a.shape, 3)) * [0.94, 0.9, 0.93] * face.tone)
        line = edge(top + 0.0002, 0.0031)
        with m.flutter(SOLID):
            thick = np.interp(across, [-1, -0.6, 0.2, 0.85, 1], [0.0003, 0.0006, 0.001, 0.0012, 0.0004]) * (1 - 0.35 * face.age)
            m.tube(line, thick, "hair", 6, tint=(0.05, 0.04, 0.04), vary=0)
            # Ресницы: короче у носа, длиннее и веером у виска.
            for u in np.linspace(-0.75, 0.98, 15):
                root = vec(*(np.interp(u, across, line[:, i]) for i in range(3)))
                long = np.interp(u, [-0.75, 0.6, 1], [0.0028, 0.0058, 0.0062]) * (1 - 0.35 * face.age)
                way = vec(side * (0.15 + 0.75 * u), 0.35, 1.0 - 0.45 * max(u, 0))
                way /= np.linalg.norm(way)
                m.tube([root, root + way * long * 0.55, root + way * long + vec(0, long * 0.35, 0)], [0.00042, 0.0003, 0.0001], "hair", 3, tint=(0.05, 0.04, 0.04), vary=0)
    m.tube(edge(low, 0.0024), np.interp(across, [-1, 0, 1], [0.0004, 0.0008, 0.0005]), "skin", 6, tint=(0.95, 0.68, 0.66), vary=0)
    # Слёзный бугорок.
    m.ball(0.0014, (centre[0] - side * w * 0.9, centre[1] + top[1] * 0.2, centre[2] + r * 0.72), "skin", 6, 5, tint=(0.95, 0.62, 0.6), vary=0)


# --- Причёски -------------------------------------------------------------

def _side(p):
    return np.where(p[:, 0] >= 0, 1.0, -1.0)


def _gather(p, knot):
    """Точка, где собраны волосы; knot — одна на всех или по одной с каждой стороны (x > 0)."""
    x, y, z, both = (*knot, False) if len(knot) == 3 else knot
    return np.stack([_side(p) * x if both else np.full(len(p), x), np.full(len(p), y), np.full(len(p), z)], 1)


def parted(knot):
    """От пробора в стороны, по вискам за уши и к узлу на затылке."""
    def flow(p):
        goal = _gather(p, knot) - p
        goal /= np.maximum(np.linalg.norm(goal, axis=1, keepdims=True), 1e-6)
        fall = np.stack([_side(p), np.full(len(p), -0.55), np.full(len(p), -0.12)], 1)
        k = smooth(0.045, 0.092, np.abs(p[:, 0]))[:, None] * smooth(0.09, 0.03, p[:, 2])[:, None]
        k = np.maximum(k, smooth(-0.02, -0.08, p[:, 2])[:, None])
        return fall * (1 - k) + goal * k
    return flow


def _reach(p, knot):
    """Длина пряди, которой хватает ровно до узла; grow() сам укорачивает передние, это учтено."""
    return np.linalg.norm(p - _gather(p, knot), axis=1) * 1.12 / (1 - 0.42 * smooth(0.02, 0.07, p[:, 2]))


def roots(m, count, low=1.4, high=1.8, front=-1.0):
    d = sphere_points(m.rng, count * 10)
    p = vec(0, 1.684, -0.012) + d * [0.1, 0.094, 0.121]
    below = p[:, 1] < 1.66
    p[below, 1] -= (m.rng.uniform(0, 0.09, len(p)) * (p[:, 2] < 0.0))[below]
    keep = (p[:, 1] > hairline(p)) & (p[:, 1] > low) & (p[:, 1] < high) & (p[:, 2] > front)
    return p[keep][:count]


def _tone(hair, tint):
    return np.array(HAIR[hair]) / BASE * tint


def hidden_hair(m, field, hair, tint=1.0, tuck=1.76, knot=(0.0, 1.565, -0.128), nape=False):
    """Волосы под платком: видна только полоска у лба и висков, остальное прижато."""
    edge = roots(m, 1500, 1.6, tuck, 0.0)
    edge = edge[edge[:, 1] < hairline(edge) + 0.03]
    grow(m, field, edge, parted(knot), 0.075, 0.007, hair, tint, 9, 0.0016, 0.03, 0.0, 0.05)
    if nape:
        back = roots(m, 900, 1.5, 1.68)
        back = back[back[:, 2] < 0.01]
        grow(m, field, back, parted(knot), _reach(back, knot), 0.007, hair, tint * 0.9, 9, 0.002, 0.03, 0.0, 0.05)


def smooth_hair(m, field, hair, tint=1.0, dense=1.0, knot=(0.03, 1.6, -0.12)):
    """Гладко зачёсанные на пробор волосы."""
    flow = parted(knot)
    under = roots(m, int(520 * dense), 1.57, 1.74)
    grow(m, field, under, flow, np.minimum(_reach(under, knot), 0.1), 0.0085, hair, tint * 0.8, 9, 0.003, 0.03, 0.02, 0.05)
    over = roots(m, int(620 * dense), 1.66, 1.8)
    grow(m, field, over, flow, _reach(over, knot), 0.0075, hair, tint, 13, 0.007, 0.03, 0.02, 0.045)
    # Ряд прядей от самого пробора.
    n = int(170 * dense)
    z = m.rng.uniform(-0.08, 0.1, n)
    part = np.stack([m.rng.choice([-1, 1], n) * m.rng.uniform(0.0008, 0.003, n), 1.8 - 0.052 * smooth(0.05, 0.1, z), z], 1)
    grow(m, field, part, flow, _reach(part, knot), 0.007, hair, tint * 1.04, 13, 0.0075, 0.02, 0.0, 0.05)
    # Выбившиеся прядки у висков.
    for s in (-1, 1):
        curl = np.stack([np.full(7, s * 0.088) + m.rng.normal(0, 0.003, 7), m.rng.uniform(1.672, 1.69, 7), m.rng.uniform(0.034, 0.05, 7)], 1)
        grow(m, field, curl, lambda p: np.broadcast_to(vec(0, -1, 0.12), p.shape), 0.095, 0.0032, hair, tint, 8, 0.004, 0.5, 0.35, 0.12)


def plait(m, path, hair, tint=1.0, thick=1.0, tie="leather"):
    """Коса из трёх прядей; поверх каждой лежат волоски."""
    path = np.asarray(path, float)
    count = max(40, int(np.linalg.norm(np.diff(path, axis=0), axis=1).sum() / 0.0065))
    t = np.linspace(0, len(path) - 1, count)
    centre = np.stack([np.interp(t, range(len(path)), path[:, i]) for i in range(3)], 1)
    pad = np.pad(centre, ((5, 5), (0, 0)), mode="reflect", reflect_type="odd")
    centre = np.stack([np.convolve(pad[:, i], np.ones(11) / 11, "valid") for i in range(3)], 1)
    along = np.gradient(centre, axis=0)
    along /= np.linalg.norm(along, axis=1, keepdims=True)
    side = np.cross(along, vec(1, 0, 0.35))
    side /= np.linalg.norm(side, axis=1, keepdims=True)
    out = np.cross(side, along)
    thin = np.linspace(1, 0.62, count) * thick
    length = np.r_[0, np.cumsum(np.linalg.norm(np.diff(centre, axis=0), axis=1))]
    for k in range(3):
        w = length / (0.062 * thick) * TAU / 1.0 + k * TAU / 3
        strand = centre + side * (np.sin(w) * 0.0125 * thin)[:, None] + out * (np.sin(2 * w) * 0.0068 * thin)[:, None]
        with m.flutter(SOLID):
            m.tube(strand, 0.0108 * thin, "hair", 10, tint=tuple(_tone(hair, tint * 0.72)), vary=0)
        way = np.gradient(strand, axis=0)
        way /= np.linalg.norm(way, axis=1, keepdims=True)
        u = np.cross(way, vec(0.3, 0.1, 1))
        u /= np.linalg.norm(u, axis=1, keepdims=True)
        v = np.cross(way, u)
        paths, normals = [], []
        for start in range(0, count - 9, 5):
            piece = slice(start, start + 10)
            for a in np.arange(7) / 7 * TAU + m.rng.uniform(0, 1):
                n = u[piece] * math.cos(a) + v[piece] * math.sin(a)
                paths.append(strand[piece] + n * (0.0112 * thin[piece])[:, None])
                normals.append(n)
        many = len(paths)
        m.cards(np.array(paths), np.array(normals), np.tile(np.array([0.7, 1, 1, 1, 1, 1, 1, 1, 0.8, 0.4]) * 0.0062 * thick, (many, 1)), "hair",
                _tone(hair, tint) * m.rng.uniform(0.85, 1.2, (many, 1)), m.rng)
    end, last = centre[-1], thin[-1]
    m.lathe([(0.012 * last, -0.011), (0.0185 * last, -0.007), (0.0195 * last, 0), (0.0185 * last, 0.007), (0.012 * last, 0.011)], 14, end, mat=tie)
    n = 34
    tips = end + m.rng.normal(0, 0.0042 * thick, (n, 3))
    ends = np.stack([tips + along[-1] * 0.052 * u + m.rng.normal(0, 0.0045, (n, 3)) * u for u in np.linspace(0, 1, 4)], 1)
    m.cards(ends, np.broadcast_to(vec(0.5, 0, 0.85), ends.shape), np.full((n, 4), 0.006) * [1, 1, 0.8, 0.3], "hair", _tone(hair, tint) * m.rng.uniform(0.8, 1.2, (n, 1)), m.rng)


def bun(m, at, r, hair, tint=1.0):
    """Узел волос: пряди, намотанные по шару."""
    at = np.asarray(at, float)
    with m.flutter(SOLID):
        m.ball(r * 0.93, at, "hair", 16, 10, (1, 0.9, 0.85), tint=tuple(_tone(hair, tint * 0.7)), vary=0)
    paths, normals = [], []
    for _ in range(150):
        h, a = m.rng.uniform(-0.95, 0.95), m.rng.uniform(0, TAU)
        turn = a + np.linspace(0, 1.5, 9)
        lift = np.clip(h + np.linspace(-0.12, 0.12, 9), -0.97, 0.97)
        n = np.stack([np.cos(turn) * np.sqrt(1 - lift ** 2), np.sin(turn) * np.sqrt(1 - lift ** 2), lift], 1)
        paths.append(at + n * r * [1, 0.9, 0.85])
        normals.append(n)
    m.cards(np.array(paths), np.array(normals), np.full((150, 9), 0.0085), "hair", _tone(hair, tint) * m.rng.uniform(0.8, 1.2, (150, 1)), m.rng)


# --- Голова ---------------------------------------------------------------

def face(m, look, hair="wood_dark", tint=1.0, brow=1.0):
    """Лицо без причёски. Возвращает поле, по которому растут волосы."""
    field = field_of(look)
    axes = (_axis(-0.125, 0.125, -0.064, 0.064, 0.0045, 0.002), _axis(1.385, 1.8, 1.536, 1.656, 0.0045, 0.0018), _axis(-0.15, 0.142, 0.07, 0.13, 0.0045, 0.0026))
    with m.bone(rig.head):
        m.sculpt(field, None, None, axes, "skin", paint_of(look, hair))
        for s in (-1, 1):
            _eye(m, look, s)
    with m.bone(rig.rigid("Mouth")):
        m.ball(1, (0, MOUTH, 0.0972), "skin", 14, 6, (0.0175, 0.0008, 0.0055), tint=(0.1, 0.03, 0.03), vary=0)
    with m.bone(rig.rigid("Brows")):
        for s in (-1, 1):
            n = 95
            u = np.sort(m.rng.uniform(0, 1, n))
            arch = 1.6675 + 0.0062 * np.sin(np.minimum(u / 0.66, 1) * math.pi / 2) - 0.0052 * smooth(0.62, 1.0, u)
            thick = (0.0019 - 0.0016 * u) * brow
            start = np.stack([s * (0.0185 + 0.0435 * u), arch + m.rng.uniform(-1, 1, n) * thick, np.full(n, 0.115)], 1)
            flow = lambda p: np.stack([np.full(len(p), s * 1.0), 0.55 - np.clip((np.abs(p[:, 0]) - 0.018) / 0.03, 0, 1.6) * 0.62, 0 * p[:, 0]], 1)
            grow(m, field, start, flow, 0.0098, 0.0012, hair, tint * 0.75, 4, 0.0004, spread=0.12)
    return field


# --- Платки ---------------------------------------------------------------

def _wrinkles(p, knot, amp):
    """Складки, сходящиеся к узлу."""
    d = p - knot
    a = np.arctan2(d[..., 0], d[..., 1])
    r = np.linalg.norm(d, axis=-1)
    fold = np.abs(np.sin(a * 9 + 1.6 * np.sin(r * 26) + 0.8 * np.sin(a * 4))) ** 0.7
    return amp * (fold - 0.6) * smooth(0.0, 0.05, r) + 0.0009 * wobble(p, 60, 3)


def _tails(m, at, ends, mat, wide=0.026):
    """Два конца платка из узла."""
    for i, end in enumerate(ends):
        a, b = np.asarray(at, float), np.asarray(end, float)
        middle = (a + b) / 2 + vec(0, 0.004, 0.014)
        def shape(u, v, a=a, b=b, middle=middle, i=i):
            line = (1 - v)[..., None] ** 2 * a + (2 * v * (1 - v))[..., None] * middle + (v ** 2)[..., None] * b
            half = wide * (0.35 + 0.95 * v)
            fold = np.sin(u * 13 + v * 3 + i) * 0.0045 * (1 - 0.3 * v)
            tip = (u - 0.5) * 0.03 * v ** 3 * (1 if i else -1)
            return line[..., 0] + (u - 0.5) * 2 * half, line[..., 1] + tip, line[..., 2] + fold
        m.sheet(shape, 22, 18, mat, 1.05, lambda u, v, i=i: 1 + 0.13 * np.sin(u * 13 + v * 3 + i))
    m.ball(1, at, mat, 14, 9, (0.021, 0.016, 0.014), tint=0.95, vary=0.05)


def scarf(m, face_field, mat="cloth_red", shawl=0.0):
    """Платок, завязанный под подбородком; shawl — насколько он спускается на плечи."""
    knot = vec(0, 1.474, 0.082)

    def field(p):
        q = np.stack([np.abs(p[..., 0]), p[..., 1], p[..., 2]], -1)
        f = ellipsoid(q, (0, 1.69, -0.02), (0.111, 0.104, 0.131))
        f = smin(f, ellipsoid(q, (0, 1.6, -0.008), (0.1, 0.12, 0.1)), 0.04)
        f = smin(f, capsule(q, (0, 1.525, -0.004), (0.0, 1.47, 0.012), 0.076, 0.071), 0.03)
        f = smin(f, capsule(q, (0.078, 1.56, 0.02), (0.0, 1.478, 0.072), 0.02, 0.017), 0.024)
        # Угол платка на спине.
        f = smin(f, ellipsoid(q, (0, 1.435 - 0.02 * shawl, -0.075), (0.115 + 0.075 * shawl, 0.075 + 0.05 * shawl, 0.05 + 0.03 * shawl)), 0.04)
        f = smin(f, ellipsoid(q, (0, 1.425, -0.004), (0.148 + 0.03 * shawl, 0.052, 0.112)), 0.03)
        f = smin(f, face_field(p) - 0.0105 + 0.06 * smooth(1.63, 1.56, q[..., 1]), 0.02)
        # Проём для лица уже книзу и закрыт под подбородком.
        hole = np.hypot(q[..., 0] / (0.079 - 0.02 * smooth(1.58, 1.5, q[..., 1])), (q[..., 1] - 1.6205) / 0.1215) - 1
        hole = np.maximum(hole * 0.082, 0.004 - q[..., 2] + 0.25 * np.maximum(1.6 - q[..., 1], 0))
        f = f + _wrinkles(p, knot, 0.0042)
        return carve(f, hole, 0.006)

    def paint(p):
        fold = _wrinkles(p, knot, 1.0)
        return np.repeat((1 - 0.2 * np.clip(fold, -0.6, 0.5))[:, None], 3, 1)

    with m.bone(rig.drape):
        m.sculpt(field, (-0.21, 1.27, -0.175), (0.21, 1.81, 0.13), 0.005, mat, paint)
        _tails(m, knot + vec(0, -0.004, 0.012), [(-0.045, 1.35, 0.178), (0.05, 1.335, 0.182)], mat)


def kerchief(m, face_field, mat="cloth_red"):
    """Косынка, завязанная на затылке: уши и волосы у лба открыты."""
    knot = vec(0, 1.592, -0.142)

    def field(p):
        q = np.stack([np.abs(p[..., 0]), p[..., 1], p[..., 2]], -1)
        f = ellipsoid(q, (0, 1.69, -0.02), (0.1105, 0.104, 0.133))
        f = smin(f, ellipsoid(q, (0, 1.63, -0.06), (0.086, 0.07, 0.083)), 0.03)
        f = smin(f, face_field(p) - 0.0115, 0.006) + _wrinkles(p, knot, 0.003)
        cut = (1.6765 + 0.62 * p[..., 2] - 0.1 * np.maximum(0.05 - np.abs(p[..., 2]), 0) - p[..., 1]) / 1.18
        return -smin(-f, -cut, 0.005)

    def paint(p):
        return np.repeat((1 - 0.2 * np.clip(_wrinkles(p, knot, 1.0), -0.6, 0.5))[:, None], 3, 1)

    with m.bone(rig.rigid("Head")):
        m.sculpt(field, (-0.13, 1.54, -0.17), (0.13, 1.81, 0.13), 0.004, mat, paint)
        _tails(m, knot, [(-0.05, 1.475, -0.168), (0.045, 1.46, -0.17)], mat, 0.022)
