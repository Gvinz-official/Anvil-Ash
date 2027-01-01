"""Замок на холме: донжон, круглые башни, стена с воротами и зал под черепицей.

Смотрят на него из деревни, со стороны -Z; место и высота связаны с холмом в landscape/generate.gd
и с огнём осады в scenes/models/Siege.tscn.
"""
import math

import numpy as np

from modelkit import TAU, vec

BASE = 3.0
MORTAR, WARM, GREY = (0.52, 0.5, 0.47), (1.12, 1.06, 0.95), (0.9, 0.92, 0.95)


def courses(m, place, width, height, course, length, mat, depth=0.09, lap=False, weather=None, shape=(0.9, 0.8)):
    """Ряды камней или черепицы на любой поверхности.

    place(s, v, d) -> точки: s = 0..1 поперёк, v — высота, d — выступ наружу; width(v) — ширина ряда.
    weather(s, v) -> оттенок RGB. Всё считается разом, на камень уходит 18 треугольников.
    """
    rows = max(1, round(height / course))
    step = height / rows
    a, b = np.array([-1, -shape[0], shape[0], 1]), np.array([-1, -shape[1], shape[1], 1])
    y, x = np.meshgrid(b, a, indexing="ij")
    rim = (np.maximum(np.abs(x) / shape[0], np.abs(y) / shape[1]) <= 1.0001).astype(float)
    points, tones, flat = [], [], []
    for row in range(rows):
        v = (row + 0.5) * step
        n = max(1, round(width(v) / length))
        edges = (np.arange(n + 1) + 0.5 * (row % 2) + np.r_[0, m.rng.uniform(-0.17, 0.17, n - 1), 0]) / n
        if row % 2:
            edges = np.r_[0, edges[:-1], 1]
        mid, half = (edges[1:] + edges[:-1]) / 2, np.diff(edges) / 2
        k = len(mid)
        s = mid[:, None, None] + half[:, None, None] * x * 0.985
        up = v + step / 2 * y * (1.0 if lap else 0.975)
        d = depth * m.rng.uniform(0.55, 1.3, (k, 1, 1)) * rim
        if lap:
            up = up + step * 0.16 * m.rng.uniform(-0.5, 1, (k, 1, 1)) * (y < 0) * -1
            d = depth * (0.55 - 0.5 * y) * m.rng.uniform(0.8, 1.25, (k, 1, 1))
        up = np.broadcast_to(up, s.shape)
        points.append(np.stack(np.broadcast_arrays(*place(s, up, d)), -1))
        tone = m.rng.uniform(0.78, 1.16, (k, 1, 1, 1)) * np.where(m.rng.random((k, 1, 1, 1)) < 0.5, WARM, GREY) * (0.62 + 0.38 * rim[..., None] if not lap else 0.8 + 0.2 * (y[..., None] < 0.9))
        if weather is not None:
            tone = tone * weather(s, up)
        tones.append(tone)
        flat.append(np.stack([s * width(v), up], -1))
    p, c, uv = (np.concatenate(q) for q in (points, tones, flat))
    quad = lambda q: np.concatenate([np.stack([q[:, :-1, :-1], q[:, :-1, 1:], q[:, 1:, 1:]], 3), np.stack([q[:, :-1, :-1], q[:, 1:, 1:], q[:, 1:, :-1]], 3)]).reshape(-1, 3, q.shape[-1])
    tris = quad(p)
    # Лицом наружу: сравниваем с направлением выступа.
    probe = [np.array([float(np.ravel(q)[0]) for q in place(np.array([0.5]), np.array([height / 2]), np.array([e]))]) for e in (0.0, 1.0)]
    out = probe[1] - probe[0]
    middle = np.argmin(np.linalg.norm(tris[:, 0] - probe[0], axis=1))
    normal = np.cross(tris[middle, 1] - tris[middle, 0], tris[middle, 2] - tris[middle, 0])
    c, uv = quad(c), quad(uv)
    if normal @ out < 0:
        tris, c, uv = tris[:, ::-1], c[:, ::-1], uv[:, ::-1]
    m.add(tris, mat, c, closed=False, uv=uv)


def aged(height, foot=3.0):
    """Мох и сырость внизу, потёки под зубцами."""
    def tint(s, v):
        low = np.clip(1 - v / foot, 0, 1)[..., None]
        streak = np.clip(np.sin(s * 91) * np.sin(s * 37 + 1) * 1.4 - 0.45, 0, 1) * np.clip((v - height * 0.45) / (height * 0.55), 0, 1)
        return (1 - 0.38 * streak[..., None]) * (1 - low * np.array([0.42, 0.28, 0.5]))
    return tint


def outward(a):
    """Поворот, при котором +Z смотрит по углу a."""
    return (0, 90 - math.degrees(a), 0)


def window(m, w, h, lit, sill=True):
    """Стрельчатое окно на плоскости XY, лицом к +Z."""
    arch = [(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h * 0.18), (w * 0.3, h * 0.36), (0, h / 2), (-w * 0.3, h * 0.36), (-w / 2, h * 0.18)]
    m.extrude(arch, 0.16, "lamp_glow" if lit else "ash", bevel=0.01, pos=(0, 0, 0.06), tint=1.0 if lit else 0.5)
    for s in (-1, 1):
        m.box((0.16, h * 0.72, 0.3), (s * (w / 2 + 0.07), -h * 0.15, 0.08), "stone_light", bevel=0.03)
        m.box((0.16, math.hypot(w / 2, h * 0.32) + 0.14, 0.3), (s * (w / 4 + 0.05), h * 0.36, 0.08), "stone_light", (0, 0, s * math.degrees(math.atan2(w / 2, h * 0.32))), bevel=0.03)
    if sill:
        m.box((w + 0.5, 0.16, 0.42), (0, -h / 2 - 0.08, 0.1), "stone_light", bevel=0.04)
    if w > 0.5:
        m.box((0.07, h * 0.9, 0.06), (0, -0.05, 0.16), "iron", bevel=0)
        for q in (-0.22, 0.08):
            m.box((w, 0.06, 0.06), (0, q * h, 0.16), "iron", bevel=0)


def slit(m, h=0.95):
    m.box((0.17, h, 0.12), (0, 0, 0.08), "ash", bevel=0, tint=0.4)
    m.box((0.46, 0.15, 0.12), (0, 0.05, 0.075), "ash", bevel=0, tint=0.4)


def merlon(m, w, h, d, pos, rot):
    with m.at(pos, rot):
        m.box((w, h, d), (0, h / 2, 0), "stone", bevel=0.05, jitter=0.02, vary=0.14)
        m.box((w + 0.12, 0.13, d + 0.12), (0, h + 0.04, 0), "stone_light", bevel=0.04)
        if w > 0.6:
            m.box((0.1, h * 0.5, 0.04), (0, h * 0.5, d / 2 + 0.01), "ash", bevel=0, tint=0.4)


def flag(m, x, y, z, size=1.0, mat="cloth_red"):
    m.cylinder(0.05, 1.9 * size, (x, y + 0.95 * size, z), mat="iron", n=5)
    m.ball(0.1, (x, y + 1.92 * size, z), "gold", 6, 4)
    with m.flutter(lambda p: (p[:, 0] - x) / 1.4 * 2.2):
        m.sheet(lambda u, v: (x + 0.05 + 1.5 * size * u, y + size * (1.82 - 0.12 * u - v * 0.72 * (1 - 0.35 * (1 - np.abs(2 * v - 1)) * u)), z + 0.1 * np.sin(u * 6)), 14, 8, mat)


def banner(m, x, y, z, w, h):
    with m.flutter(lambda p: (y - p[:, 1]) / h * 0.9):
        m.sheet(lambda u, v: (x + (u - 0.5) * w, y - v * h - 0.3 * w * (1 - np.abs(2 * u - 1)) * v, z - 0.05 * np.sin(u * 9) * v), 10, 16, "cloth_red")
        m.sheet(lambda u, v: (x + (u - 0.5) * w * 0.34, y - h * (0.3 + 0.24 * v), z - 0.07 - 0.03 * np.sin(u * 9)), 6, 6, "gold")
    m.cylinder(0.05, w + 0.3, (x, y + 0.02, z), (0, 0, 90), "iron", 5)


def cone(m, x, z, r, y, h, flare=0.5, tint=1.0):
    """Черепичный шатёр с отливом у края и шпилем."""
    rise = math.hypot(r, h)
    radius = lambda v: np.maximum(r * (1 - v / rise) + flare * np.clip(1 - v / rise / 0.16, 0, 1) ** 2, 0.02)
    def place(s, v, d):
        q = radius(v) + d * 0.9
        return x + np.cos(s * TAU) * q, y + v / rise * h - 0.25 * np.clip(1 - v / rise / 0.16, 0, 1) ** 2 + d * 0.4, z + np.sin(s * TAU) * q
    m.lathe([(0.05, y - 0.12), (r + flare * 0.9, y - 0.12), (r * 0.8, y + h * 0.2), (0.02, y + h * 0.985)], 14, (x, 0, z), mat="wood_dark", tint=0.5)
    courses(m, place, lambda v: TAU * float(radius(np.array(v))), rise, 0.34, 0.36, "roof", 0.085, True, lambda s, v: np.clip(0.82 + 0.3 * v / rise, 0, 1.2)[..., None] * np.array(tint), (0.86, 0.8))
    m.lathe([(0.16, y + h - 0.35), (0.19, y + h - 0.1), (0.07, y + h + 0.1), (0.13, y + h + 0.24), (0.02, y + h + 0.5)], 8, (x, 0, z), mat="iron")


def round_tower(m, x, z, r, top, roof=None, windows=(), slits=(), base=BASE, crown=True):
    """Башня на скошенном цоколе: выносная площадка на кронштейнах, зубцы или шатёр."""
    h = top - base
    radius = lambda v: r * (1 + 0.2 * np.clip(1 - v / 2.6, 0, 1) + 0.05 * (1 - v / h))
    def place(s, v, d):
        q = radius(v) + d
        return x + np.cos(s * TAU) * q, base + v, z + np.sin(s * TAU) * q
    m.lathe([(r * 1.24, base), (r * 1.0, base + 2.6), (r * 0.985, top)], 14, (x, 0, z), mat="stone_dark", tint=MORTAR, caps=False)
    courses(m, place, lambda v: TAU * r, h, 0.46, 0.85, "stone", 0.08, weather=aged(h))
    # Поясок посередине.
    m.lathe([(r * 1.02, top - h * 0.42), (r * 1.09, top - h * 0.42 + 0.08), (r * 1.08, top - h * 0.42 + 0.2), (r * 1.0, top - h * 0.42 + 0.3)], 14, (x, 0, z), mat="stone_light", caps=False)
    for a, y, w, tall, lit in windows:
        q = r * (1 + 0.05 * (top - y) / h) + 0.03
        with m.at((x + math.cos(a) * q, y, z + math.sin(a) * q), outward(a)):
            window(m, w, tall, lit)
    for a, y in slits:
        q = r * (1 + 0.05 * (top - y) / h) + 0.03
        with m.at((x + math.cos(a) * q, y, z + math.sin(a) * q), outward(a)):
            slit(m)
    R, n = r * 1.2, max(8, round(r * 8))
    if crown:
        for i in range(n):
            a = i / n * TAU
            for k, (q, tall) in enumerate(((0.16, 0.3), (0.3, 0.28))):
                m.box((0.26, tall, 0.4 + 0.2 * k), (x + math.cos(a) * (r + q - 0.05), top - 0.62 + 0.3 * k, z + math.sin(a) * (r + q - 0.05)), "stone_light", outward(a), bevel=0.04, vary=0.12)
        wall = 1.0 if roof else 0.75
        m.lathe([(r * 0.9, top - 0.1), (R, top - 0.06), (R, top + wall), (R * 0.84, top + wall), (R * 0.84, top + 0.1), (0.0, top + 0.1)], 14, (x, 0, z), mat="stone_dark", tint=MORTAR, caps=False)
        courses(m, lambda s, v, d: (x + np.cos(s * TAU) * (R + d), top - 0.05 + v, z + np.sin(s * TAU) * (R + d)), lambda v: TAU * R, wall + 0.05, 0.4, 0.7, "stone", 0.06)
        count = max(7, round(TAU * R / 1.25))
        if roof:
            for i in range(count):
                a = (i + 0.5) / count * TAU
                with m.at((x + math.cos(a) * (R + 0.03), top + 0.55, z + math.sin(a) * (R + 0.03)), outward(a)):
                    m.box((0.34, 0.5, 0.1), (0, 0, 0.03), "ash", bevel=0, tint=0.4)
        else:
            for i in range(count):
                a = (i + 0.5) / count * TAU
                merlon(m, 0.72, 0.8, 0.36, (x + math.cos(a) * R * 0.94, top + wall, z + math.sin(a) * R * 0.94), outward(a))
        top += wall
    if roof:
        cone(m, x, z, R if crown else r, top, roof, tint=(0.95, 0.98, 1.1) if r < 1.3 else 1.0)


def face(m, a, b, y0, y1, out, mat="stone", course=0.46, length=0.95):
    """Кладка на прямой стене от a до b (точки XZ), out — наружу."""
    span, h = math.dist(a, b), y1 - y0
    place = lambda s, v, d: (a[0] + (b[0] - a[0]) * s + out[0] * d, y0 + v, a[1] + (b[1] - a[1]) * s + out[1] * d)
    courses(m, place, lambda v: span, h, course, length, mat, 0.08, weather=aged(h))


def block(m, x, z, w, d, y0, y1):
    """Прямоугольный корпус: тёмная сердцевина, кладка и угловые камни."""
    m.box((w, y1 - y0, d), (x, (y0 + y1) / 2, z), "stone_dark", bevel=0, tint=MORTAR, vary=0)
    x0, x1, z0, z1 = x - w / 2, x + w / 2, z - d / 2, z + d / 2
    for a, b, out in (((x0, z0), (x1, z0), (0, -1)), ((x1, z0), (x1, z1), (1, 0)), ((x0, z1), (x0, z0), (-1, 0)), ((x1, z1), (x0, z1), (0, 1))):
        face(m, a, b, y0, y1, out)
    rows = round((y1 - y0) / 0.6)
    for i in range(rows):
        for sx in (-1, 1):
            for sz in (-1, 1):
                long = (i + (sx * sz > 0)) % 2
                m.box((0.9 if long else 0.55, 0.57, 0.55 if long else 0.9), (x + sx * (w / 2 - (0.33 if long else 0.155)), y0 + (i + 0.5) * (y1 - y0) / rows, z + sz * (d / 2 - (0.155 if long else 0.33))), "stone_light", bevel=0.05, vary=0.14)


def battlement(m, a, b, y, out, step=1.35):
    """Выносной парапет с кронштейнами и зубцами вдоль стены."""
    span = math.dist(a, b)
    along = ((b[0] - a[0]) / span, (b[1] - a[1]) / span)
    yaw = (0, math.degrees(math.atan2(out[0], out[1])), 0)
    at = lambda t, q: (a[0] + along[0] * t + out[0] * q, a[1] + along[1] * t + out[1] * q)
    for i in range(round(span / 0.62)):
        px, pz = at((i + 0.5) * span / round(span / 0.62), 0.15)
        m.box((0.24, 0.34, 0.36), (px, y - 0.2, pz), "stone_light", yaw, bevel=0.05, vary=0.12)
    px, pz = at(span / 2, 0.1)
    m.box((span, 0.75, 0.44), (px, y + 0.35, pz), "stone_dark", yaw, bevel=0, tint=MORTAR)
    e0, e1 = at(0, 0.33), at(span, 0.33)
    face(m, e0, e1, y - 0.02, y + 0.72, out, length=0.8, course=0.38)
    n = max(2, round(span / step))
    for i in range(n):
        px, pz = at((i + 0.5) * span / n, 0.12)
        merlon(m, step * 0.56, 0.78, 0.4, (px, y + 0.72, pz), yaw)


def slope(m, a, b, c, d, tint=1.0):
    """Скат крыши: a-b — карниз, d-c — верх (точки XYZ)."""
    a, b, c, d = (np.array(p, float) for p in (a, b, c, d))
    rise = np.linalg.norm((c + d - a - b) / 2)
    out = np.cross(b - a, d - a)
    out = out / np.linalg.norm(out) * (1 if out[1] > 0 else -1)
    low, high = np.linalg.norm(b - a), np.linalg.norm(c - d)
    def place(s, v, q):
        t = np.clip(v / rise, -0.03, 1)
        p = [(a[i] + (b[i] - a[i]) * s) * (1 - t) + (d[i] + (c[i] - d[i]) * s) * t + out[i] * q for i in range(3)]
        p[1] = p[1] - 0.16 * np.sin(np.pi * np.clip(t, 0, 1)) * rise / 7
        return p
    m.add(np.array([[a, b, c], [a, c, d]]) - out * 0.06, "wood_dark", 0.5, closed=False, both=True)
    courses(m, place, lambda v: max(low + (high - low) * v / rise, 0.3), rise, 0.36, 0.38, "roof", 0.085, True, lambda s, v: np.ones_like(s)[..., None] * np.array(tint), (0.86, 0.8))


def dormer(m, x, y, z, w=1.0):
    """Слуховое окно лицом к -Z."""
    with m.at((x, y, z), (0, 180, 0)):
        m.box((w, w * 1.1, 1.6), (0, w * 0.55, -0.6), "plaster", bevel=0.02, tint=0.85)
        m.box((w * 0.5, w * 0.62, 0.06), (0, w * 0.56, 0.22), "lamp_glow", bevel=0)
        for s in (-1, 1):
            m.box((0.1, w * 1.1, 0.1), (s * w * 0.48, w * 0.55, 0.2), "wood_dark", bevel=0.01)
            m.box((w * 0.86, 0.1, 2.1), (s * w * 0.31, w * 1.36, -0.5), "roof", (0, 0, -s * 42), bevel=0.02)


def gatehouse(m, x, z, top):
    """Две башни и стрельчатые ворота с решёткой."""
    for s in (-1, 1):
        round_tower(m, x + s * 2.3, z, 1.35, top, None, [(-math.pi / 2, top - 2.1, 0.5, 1.1, s > 0)], [(-math.pi / 2 - s * 0.5, top - 4.2), (-math.pi / 2, 9.4)])
    block(m, x, z + 0.5, 3.2, 2.6, BASE, top - 0.9)
    front = z - 0.82
    with m.at((x, 9.95, front), (0, 180, 0)):
        arch = [(-1.0, -2.2), (1.0, -2.2), (1.0, 0.5), (0.72, 1.15), (0, 1.75), (-0.72, 1.15), (-1.0, 0.5)]
        m.extrude(arch, 0.12, "ash", bevel=0.01, pos=(0, 0, 0.1), tint=0.45)
        for i in range(-3, 4):
            m.box((0.07, 3.6 - abs(i) * 0.25, 0.07), (i * 0.28, -0.35 - abs(i) * 0.12, 0.2), "iron", bevel=0)
        for q in range(7):
            m.box((1.95, 0.06, 0.06), (0, -2 + q * 0.42, 0.2), "iron", bevel=0)
        for s in (-1, 1):
            for q in range(6):
                m.box((0.36, 0.44, 0.34), (s * 1.16, -2 + q * 0.46, 0.16), "stone_light", bevel=0.05, vary=0.14)
            for q in range(4):
                t = (q + 0.5) / 4
                m.box((0.36, 0.5, 0.34), (s * (1.14 - 1.06 * t ** 1.4), 0.65 + 1.3 * t, 0.16), "stone_light", (0, 0, s * (14 + 42 * t)), bevel=0.05, vary=0.14)
    battlement(m, (x - 1.3, front), (x + 1.3, front), top - 0.9, (0, -1), 0.9)
    banner(m, x, top - 1.3, front - 0.62, 0.95, 1.25)


def _road(m):
    """Дорога петляет от ворот вниз по склону; высота — по тому же куполу, что и холм."""
    dome = lambda x, z: 11.0 * math.sqrt(max(1 - ((x - 2) ** 2 + (z - 70) ** 2) / 576, 0)) - 3.0
    rows = []
    for k in range(70):
        t = k / 69
        x, z = 2.0 + 3.6 * math.sin(t * 5.2) * min(1, t * 4), 66.4 - 15.5 * t
        half = 0.95 + 0.12 * math.sin(k * 0.9) + m.rand(0.07)
        rows.append([(x + u * half, dome(x + u * half, z) + (0.1 if abs(u) < 0.9 else -0.25), z) for u in np.linspace(-1, 1, 9)])
    with m.soft(60):
        m.loft(rows, "dirt", wrap=False, both=True, vary=0.08, tint=1.1)


def castle(m):
    """Силуэт несимметричный: высокая дозорная башня слева от донжона, зал справа."""
    saved, m.rng = m.rng, np.random.default_rng(701)
    F = -math.pi / 2
    # Донжон со срезанными башенками по углам.
    kx, kz, kw, kt = 2.0, 73.5, 6.6, 18.0
    block(m, kx, kz, kw, kw, BASE, kt)
    lo, hi = kx - kw / 2, kx + kw / 2
    zf, zb = kz - kw / 2, kz + kw / 2
    for a, b, out in (((lo, zf), (hi, zf), (0, -1)), ((hi, zf), (hi, zb), (1, 0)), ((lo, zb), (lo, zf), (-1, 0))):
        battlement(m, a, b, kt, out)
    for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        px, pz = kx + sx * kw / 2, kz + sz * kw / 2
        m.lathe([(0.05, kt - 2.6), (0.45, kt - 2.0), (0.82, kt - 1.2), (0.92, kt - 1.0)], 10, (px, 0, pz), mat="stone_light", caps=False)
        round_tower(m, px, pz, 0.88, kt + 1.9, 2.9, [(F, kt + 0.9, 0.34, 0.8, sx > 0)] if sz < 0 else (), base=kt - 1.05, crown=False)
    y0, y1, e, r = kt + 0.45, kt + 6.2, kw / 2 - 0.35, 0.9
    c = [(kx - e, y0, kz - e), (kx + e, y0, kz - e), (kx + e, y0, kz + e), (kx - e, y0, kz + e)]
    t = [(kx - r, y1, kz), (kx + r, y1, kz)]
    slope(m, c[0], c[1], t[1], t[0])
    slope(m, c[2], c[3], t[0], t[1])
    slope(m, c[1], c[2], t[1], t[1])
    slope(m, c[3], c[0], t[0], t[0])
    m.box((2 * r + 0.4, 0.2, 0.3), (kx, y1 + 0.02, kz), "iron", bevel=0.05)
    dormer(m, kx, kt + 1.5, kz - 2.5, 1.1)
    for i, lit in enumerate((True, False, True)):
        for row, y in enumerate((kt - 2.6, kt - 5.4)):
            with m.at((kx - 1.9 + i * 1.9, y, zf - 0.05), (0, 180, 0)):
                window(m, 0.72 if row == 0 else 0.55, 1.7 if row == 0 else 1.3, lit != (row == 1))
    flag(m, kx, y1 + 0.1, kz, 1.25)

    # Дозорная башня — самая высокая, и тонкая башенка при ней.
    round_tower(m, -3.6, 74.5, 1.75, 21.5, 5.6, [(F + 0.25, 19.6, 0.5, 1.2, True), (F - 0.5, 16.4, 0.45, 1.1, False), (F + 0.1, 13.4, 0.45, 1.1, True)], [(F - 0.2, 18), (F + 0.5, 15)])
    flag(m, -3.6, 21.5 + 1.0 + 5.9, 74.5, 1.1)
    round_tower(m, -5.3, 73.6, 0.85, 17.0, 3.4, [(F, 15.9, 0.36, 0.85, True)], crown=False)

    # Зал под двускатной крышей и часовня с башенкой.
    hx, hz, hw, hd, ht = 9.0, 73.5, 8.0, 5.0, 12.2
    block(m, hx, hz, hw, hd, BASE, ht)
    ridge, over = ht + 4.3, 0.45
    slope(m, (hx - hw / 2, ht - 0.3, hz - hd / 2 - over), (hx + hw / 2 + 0.3, ht - 0.3, hz - hd / 2 - over), (hx + hw / 2 + 0.3, ridge, hz), (hx - hw / 2, ridge, hz), (1.05, 0.95, 0.88))
    slope(m, (hx + hw / 2 + 0.3, ht - 0.3, hz + hd / 2 + over), (hx - hw / 2, ht - 0.3, hz + hd / 2 + over), (hx - hw / 2, ridge, hz), (hx + hw / 2 + 0.3, ridge, hz), (1.05, 0.95, 0.88))
    for s in (-1, 1):
        px = hx + s * (hw / 2 - 0.05)
        m.add(np.array([[(px, ht - 0.2, hz - hd / 2), (px, ht - 0.2, hz + hd / 2), (px, ridge - 0.15, hz)]], float), "stone", 0.85, closed=False, both=True)
    for i in range(4):
        with m.at((hx - 2.7 + i * 1.8, ht - 1.9, hz - hd / 2 - 0.05), (0, 180, 0)):
            window(m, 0.62, 1.9, i != 1)
        if i < 3:
            m.box((0.42, ht - BASE - 1.2, 0.7), (hx - 1.8 + i * 1.8, (ht + BASE) / 2 - 0.6, hz - hd / 2 - 0.3), "stone", bevel=0.06)
    for i in (-1.9, 1.5):
        dormer(m, hx + i, ht + 0.8, hz - 1.9, 0.85)
    m.box((0.8, 3.2, 0.8), (hx + 2.9, ridge - 0.4, hz + 0.4), "brick", bevel=0.04, vary=0.1)
    m.box((1.0, 0.2, 1.0), (hx + 2.9, ridge + 1.2, hz + 0.4), "stone_light", bevel=0.05)

    # Передняя стена с воротами и угловыми башнями.
    wall, wz = 11.8, 67.8
    for a, b in ((-8.6, -0.2), (4.2, 12.4)):
        m.box((b - a, wall - BASE, 1.3), ((a + b) / 2, (wall + BASE) / 2, wz + 0.65), "stone_dark", bevel=0, tint=MORTAR, vary=0)
        face(m, (a, wz), (b, wz), BASE, wall, (0, -1))
        battlement(m, (a, wz), (b, wz), wall, (0, -1))
        for k in range(3):
            with m.at((a + (k + 0.5) * (b - a) / 3, wall - 2.2, wz - 0.05), (0, 180, 0)):
                slit(m)
    gatehouse(m, 2.0, 67.2, 15.0)
    _road(m)
    round_tower(m, -8.9, 68.4, 2.0, 14.6, 4.9, [(F + 0.2, 12.9, 0.5, 1.2, True), (F - 0.4, 10.6, 0.45, 1.0, False)], [(F + 0.5, 11.5)])
    flag(m, -8.9, 14.6 + 1.0 + 5.2, 68.4, 0.95)
    round_tower(m, 12.9, 68.6, 2.25, 13.4, None, [(F - 0.2, 11.7, 0.5, 1.2, True)], [(F + 0.35, 10.4), (F - 0.7, 12)])
    flag(m, 12.9, 13.5, 68.6, 1.5)
    # Боковые стены уходят за холм.
    for x, out, far in ((-9.6, (-1, 0), 78), (13.6, (1, 0), 77)):
        a, b = ((x, far), (x, 69.5)) if out[0] < 0 else ((x, 69.5), (x, far))
        m.box((1.2, wall - 1 - BASE, far - 69.5), (x - out[0] * 0.6, (wall - 1 + BASE) / 2, (far + 69.5) / 2), "stone_dark", bevel=0, tint=MORTAR, vary=0)
        face(m, a, b, BASE, wall - 1, out)
        battlement(m, a, b, wall - 1, out)
    m.rng = saved
