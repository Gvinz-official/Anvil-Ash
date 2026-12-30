"""Строительные детали: тёсаные балки, неровная штукатурка, кладка, кровля."""
import math

import numpy as np

from modelkit import TAU, ellipse, vec


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def wavy(rng, count=5):
    """Случайный гладкий шум точек (…,3) около нуля."""
    k, phase = rng.normal(size=(count, 3)), rng.uniform(0, TAU, count)
    return lambda p, scale: sum(np.sin((p @ k[i]) * scale + phase[i]) for i in range(count)) / count


def beam(m, size, pos=(0, 0, 0), rot=(0, 0, 0), mat="wood_dark", tint=1.0, rough=1.0):
    """Тёсаная балка: рёбра стёсаны топором, грани чуть волнистые, на торцах кольца."""
    size = np.array(size, float)
    axis = int(size.argmax())
    u, w = (axis + 1) % 3, (axis + 2) % 3
    long, a, b = size[axis], size[u] / 2, size[w] / 2
    c = min(a, b) * 0.3
    outline = np.array([(a, -b + c), (a, 0), (a, b - c), (a - c, b), (0, b), (-a + c, b), (-a, b - c), (-a, 0), (-a, -b + c), (-a + c, -b), (0, -b), (a - c, -b)])
    count = int(np.clip(long / 0.16, 3, 28))
    t = np.linspace(-0.5, 0.5, count + 1)
    inset = np.ones(count + 1)
    # Торец с фаской.
    t = np.r_[t[0], t[0] + min(0.012 / long, 0.1), t[1:-1], t[-1] - min(0.012 / long, 0.1), t[-1]]
    inset = np.r_[0.86, np.ones(len(t) - 2), 0.86]
    thin = min(a, b)
    hew = m.rng.normal(0, 0.045 * rough, (len(t), 12)) * thin
    bow = np.sin((t + 0.5) * math.pi) * m.rand(0.006 * rough) * long
    twist = m.rand(0.05) * rough * t
    rings = np.zeros((len(t), 12, 3))
    norm = outline / np.linalg.norm(outline, axis=1, keepdims=True)
    for i in range(len(t)):
        o = outline * inset[i] + norm * hew[i][:, None]
        cs, sn = math.cos(twist[i]), math.sin(twist[i])
        rings[i, :, axis] = t[i] * long
        rings[i, :, u] = o[:, 0] * cs - o[:, 1] * sn + bow[i]
        rings[i, :, w] = o[:, 0] * sn + o[:, 1] * cs
    # Стёсанные рёбра светлее, вдоль бруса тянутся трещины.
    edge = np.array([1.14, 0.95, 1.14] * 4)
    crack = np.where(m.rng.random(12) < 0.14, 0.62, 1.0)
    shade = edge * crack * tint * (1 + m.rand(0.13)) * (1 + m.rng.normal(0, 0.05, (len(t), 12)))
    with m.at(pos, rot), m.soft(48):
        m.sheet_from(rings, shade, mat, uv_long=axis)
        for k, s in ((0, -1), (-1, 1)):
            middle = rings[k].mean(0)
            half = middle + (rings[k] - middle) * 0.55
            tris = np.concatenate([np.stack([half, rings[k], np.roll(rings[k], -1, 0)], 1), np.stack([half, np.roll(rings[k], -1, 0), np.roll(half, -1, 0)], 1),
                                   np.stack([np.broadcast_to(middle, half.shape), half, np.roll(half, -1, 0)], 1)])
            out = np.zeros(3)
            out[axis] = s
            if (np.cross(tris[0, 1] - tris[0, 0], tris[0, 2] - tris[0, 0]) @ out) < 0:
                tris = tris[:, ::-1]
            m.add(tris, mat, np.r_[np.full(24, 1.15), np.full(12, 0.8)] * tint, closed=False)


def strut(m, a, b, width, depth, mat="wood_dark", tint=1.0):
    """Балка между двумя точками; depth — толщина вдоль Z."""
    a, b = np.array(a, float), np.array(b, float)
    d = b - a
    long = np.linalg.norm(d)
    y = d / long
    x = np.cross(y, vec(0, 0, 1) if abs(y[2]) < 0.9 else vec(1, 0, 0))
    x /= np.linalg.norm(x)
    turn = np.stack([x, y, np.cross(x, y)], 1)
    beam(m, (width, long, depth), (a + b) / 2, turn, mat, tint)


def plaster(m, w, h, opening=None, damage=0.4, tone=1.0, mat="plaster", cell=0.065, soil=True):
    """Штукатурка в плоскости XY, лицом к +Z: рукой заглажена, местами отвалилась до кирпича.

    opening — прямоугольник (x0, y0, x1, y1), который остаётся пустым.
    """
    def lines(size, cuts):
        base = np.linspace(-size / 2, size / 2, max(2, round(size / cell)) + 1)
        for cut in cuts:
            base = base[np.abs(base - cut) > cell * 0.45]
        return np.sort(np.r_[base, cuts])

    inside = lambda v, size: [q for q in v if abs(q) < size / 2 - 0.01]
    xs = lines(w, inside((opening[0], opening[2]), w) if opening else [])
    ys = lines(h, inside((opening[1], opening[3]), h) if opening else [])
    x, y = np.meshgrid(xs, ys)
    noise = wavy(m.rng)
    q = np.stack([x, y, 0 * x], -1)
    z = 0.006 * noise(q, 5) + 0.003 * noise(q, 17) + m.rng.normal(0, 0.0007, x.shape)
    keep = np.ones((len(ys) - 1, len(xs) - 1), bool)
    mx, my = (xs[:-1] + xs[1:]) / 2, (ys[:-1] + ys[1:]) / 2
    cx, cy = np.meshgrid(mx, my)
    if opening:
        keep &= ~((cx > opening[0]) & (cx < opening[2]) & (cy > opening[1]) & (cy < opening[3]))
    dark = np.ones_like(x)
    if w > 0.8 and h > 0.8 and m.rng.random() < damage:
        # Отвалившийся кусок: край рваный, под ним кирпич.
        r = m.rng.uniform(0.16, 0.3)
        spot = vec(m.rng.uniform(-0.5, 0.5) * (w - 2.4 * r), m.rng.uniform(-0.48, 0.3) * (h - 2.4 * r))
        if opening is None or not (opening[0] - r < spot[0] < opening[2] + r and opening[1] - r < spot[1] < opening[3] + r):
            k = m.rng.uniform(0, TAU, 3)

            def reach(px, py):
                a = np.arctan2((py - spot[1]) * 1.35, px - spot[0])
                return r * (1 + 0.2 * np.sin(a * 2 + k[0]) + 0.13 * np.sin(a * 5 + k[1]) + 0.08 * np.sin(a * 9 + k[2]))

            far = lambda px, py: np.hypot(px - spot[0], (py - spot[1]) * 1.35)
            d, edge = far(x, y), reach(x, y)
            near = np.abs(d - edge) < cell * 0.62
            pull = np.where(near, edge / np.maximum(d, 1e-6), 1)
            x, y = np.where(near, spot[0] + (x - spot[0]) * pull, x), np.where(near, spot[1] + (y - spot[1]) * pull, y)
            keep &= far((x[:-1, :-1] + x[1:, 1:]) / 2, (y[:-1, :-1] + y[1:, 1:]) / 2) > reach((x[:-1, :-1] + x[1:, 1:]) / 2, (y[:-1, :-1] + y[1:, 1:]) / 2)
            z = z + 0.007 * np.exp(-((far(x, y) - edge) / 0.05) ** 2)
            dark *= 1 - 0.2 * np.exp(-((far(x, y) - edge) / 0.045) ** 2)
            with m.at((spot[0], spot[1], -0.036)):
                m.add(np.array([[(-r * 1.5, -r * 1.3, 0), (r * 1.5, -r * 1.3, 0), (r * 1.5, r * 1.3, 0)], [(-r * 1.5, -r * 1.3, 0), (r * 1.5, r * 1.3, 0), (-r * 1.5, r * 1.3, 0)]]), "stone_dark", 0.8, closed=False)
                m.relief(r * 2.9, r * 2.5, 0.072, 0.17, ("brick", "brick", "brick", "stone_dark"), 0.017, 0.012, lambda a, b: far(a + spot[0], b + spot[1]) > r * 1.55)
    p = np.stack([x, y, z], -1)
    q = np.stack([x, y, 0 * x], -1)
    tint = dark * (1 + 0.05 * noise(q, 3) + 0.03 * noise(q, 11))
    border = np.minimum(np.minimum(x + w / 2, w / 2 - x), h / 2 - y)
    tint *= 0.84 + 0.16 * smooth(0, 0.12, border)
    if soil:
        # Брызги земли понизу, потёки под окном.
        tint *= 0.74 + 0.26 * smooth(0, 0.4, y + h / 2 + 0.1 * noise(q, 6))
    if opening:
        streak = (y < opening[1]) * np.exp(-((np.abs(x - (opening[0] + opening[2]) / 2) - (opening[2] - opening[0]) * 0.42) / 0.06) ** 2) * smooth(0.6, 0, opening[1] - y)
        tint *= 1 - 0.24 * streak
    tint = (tint * tone)[..., None] * np.ones(3)
    quads = lambda a: np.stack([a[:-1, :-1], a[:-1, 1:], a[1:, 1:], a[1:, :-1]], 2)[keep]
    f, c = quads(p), quads(tint)
    split = lambda a: np.concatenate([a[:, [0, 1, 2]], a[:, [0, 2, 3]]])
    m.add(split(f), mat, split(c), closed=False)
    # Толщина слоя видна на всех краях.
    solid = np.pad(keep, 1)
    index = np.argwhere(keep)
    rim, tone_ = [], []
    for (dy, dx), (i, j) in (((-1, 0), (0, 1)), ((0, 1), (1, 2)), ((1, 0), (2, 3)), ((0, -1), (3, 0))):
        open_ = ~solid[index[:, 0] + 1 + dy, index[:, 1] + 1 + dx]
        a, b = f[open_][:, i], f[open_][:, j]
        back = vec(0, 0, -0.04)
        rim += [np.stack([b, a, a + back], 1), np.stack([b, a + back, b + back], 1)]
        tone_ += [c[open_][:, :1].repeat(3, 1) * 0.8] * 2
    if sum(len(r) for r in rim):
        m.add(np.concatenate(rim), mat, np.concatenate(tone_), closed=False)


def shingles(m, width, depth, thick, rows, columns, mat="roof", moss=0.0):
    """Скат в своей системе: X вдоль конька, +Z вниз по скату. Дранка разной ширины, где-то поднялась, где-то сползла."""
    step = depth / rows
    noise = wavy(m.rng)
    tris, shade = [], []
    for row in range(rows):
        z = -depth / 2 + (row + 0.5) * step
        cuts = -width / 2 + np.cumsum(np.r_[0, m.rng.uniform(0.62, 1.38, columns + 1)]) * width / columns
        cuts = np.r_[cuts[cuts < width / 2 - width / columns * 0.4], width / 2]
        for x0, x1 in zip(cuts[:-1] + 0.004, cuts[1:] - 0.004):
            w = x1 - x0
            a, b = z - step * 0.6, z + step * (0.6 + m.rng.uniform(-0.09, 0.11) + (0.16 if m.rng.random() < 0.05 else 0))
            lift = 0.03 + m.rng.uniform(0, 0.012) + (0.02 if m.rng.random() < 0.06 else 0)
            tilt = m.rand(0.007)
            curl = m.rng.uniform(0.002, 0.008)
            us = np.array([0, 0.5, 1])
            vs = np.array([0, 0.55, 0.93, 1.0])
            u, v = np.meshgrid(us, vs)
            wear = np.array([m.rand(0.014), m.rand(0.008), m.rand(0.014)])
            round_ = np.where(v > 0.98, 0.1, 0.0) * (np.abs(u - 0.5) * 2)
            px = x0 + w * (u + round_ * np.sign(0.5 - u) * 0.6)
            pz = a + (b - a) * v + wear * (v > 0.9)
            py = thick / 2 + 0.006 + lift * v + tilt * (u - 0.5) * 2 * v + curl * (1 - (2 * u - 1) ** 2) - 0.004 * (v > 0.98)
            p = np.stack([px, py, pz], -1)
            low = p[-1] - vec(0, 0.022, 0)
            tone = 1 + m.rng.normal(0, 0.13)
            colour = np.array([1, 1, 1.0]) * tone
            if moss:
                green = smooth(0.12, 0.5, noise(vec((x0 + x1) / 2, 0, z), 1.6) + moss - 0.35 + m.rand(0.18))
                colour = colour * (1 - green) + np.array([0.75, 1.5, 0.55]) * tone * green
            s = np.array([0.72, 0.95, 1.08, 1.2])[:, None] * np.array([0.94, 1.04, 0.94])
            quad = lambda q: np.concatenate([np.stack([q[:-1, :-1], q[1:, 1:], q[:-1, 1:]], 2), np.stack([q[:-1, :-1], q[1:, :-1], q[1:, 1:]], 2)]).reshape(-1, 3, *q.shape[2:])
            tris.append(quad(p))
            if x0 < -width / 2 + 0.01 or x1 > width / 2 - 0.01:
                # Крайние дранки видны и снизу.
                tris.append(quad(p)[:, ::-1])
                shade.append(quad(s[..., None] * colour) * 0.5)
            shade.append(quad(s[..., None] * colour))
            front = np.stack([p[-1], low], 0)
            tris.append(quad(front))
            shade.append(np.broadcast_to(colour * 0.62, (4, 3, 3)))
            sides = np.array([[p[1, 0], p[-1, 0], low[0]], [p[-1, 2], p[1, 2], low[2]]])
            tris += [sides, sides[:, ::-1]]
            shade.append(np.broadcast_to(colour * 0.6, (4, 3, 3)))
    with m.soft(30):
        m.add(np.concatenate(tris), mat, np.concatenate(shade), closed=False)


def thatch(m, width, depth, thick=0.24):
    """Соломенный скат: толстый слой с ровно подрезанным низом и пучками сверху."""
    noise = wavy(m.rng)

    def skin(u, v):
        x = (u - 0.5) * width
        z = (v - 0.5) * depth
        q = np.stack([x, 0 * x, z], -1)
        side = np.minimum(np.minimum(u, 1 - u) * width / 0.2, 1)
        round_ = np.sqrt(np.clip(1 - (1 - side) ** 2, 0, 1))
        end = np.sqrt(np.clip(1 - np.clip((v - 0.93) / 0.07, 0, 1) ** 2, 0, 1))
        return x, thick * (0.25 + 0.75 * round_) * (0.55 + 0.45 * end) + 0.02 * noise(q, 3) + 0.01 * np.sin(x * 47 + z * 3), z

    tone = lambda u, v: (0.62 + 0.12 * np.sin((u - 0.5) * width * 47)) * np.ones_like(v)
    m.sheet(skin, 90, 26, "straw", (0.55, 0.5, 0.43), tone)
    # Подрез по нижнему краю.
    m.sheet(lambda u, v: ((u - 0.5) * width, thick * 0.6 - v * (thick * 0.6 + 0.1), depth / 2 - 0.05 * v), 60, 3, "straw", (0.55, 0.48, 0.4))
    rows, count = int(depth / 0.15), int(width / 0.075)
    x = (np.tile((np.arange(count) + 0.5) / count, rows) - 0.5) * width + m.rng.uniform(-0.04, 0.04, rows * count)
    x = np.clip(x, -width / 2 + 0.02, width / 2 - 0.02)
    z = np.repeat((np.arange(rows) + 0.6) / rows - 0.5, count) * depth + m.rng.uniform(-0.05, 0.05, rows * count)
    long = m.rng.uniform(0.26, 0.4, len(x))
    lean = m.rng.normal(0, 0.05, len(x))
    t = np.linspace(0, 1, 4)
    px, pz = x[:, None] + lean[:, None] * t, z[:, None] - long[:, None] * 0.6 + long[:, None] * t
    pz = np.minimum(pz, depth / 2 + 0.05)
    _, py, _ = skin(np.clip(px / width + 0.5, 0, 1), np.clip(pz / depth + 0.5, 0, 0.94))
    paths = np.stack([px, py + 0.006 + 0.02 * t, pz], -1)
    colour = np.array([1.0, 0.95, 0.88]) * m.rng.uniform(0.62, 1.2, (len(x), 1))
    # Кое-где солому прихватил мох.
    green = smooth(0.25, 0.6, noise(np.stack([x, 0 * x, z], -1), 1.3) + 0.12)[:, None]
    colour = colour * (1 - 0.6 * green) + np.array([0.42, 0.62, 0.22]) * 0.6 * green
    up = np.broadcast_to(vec(0, 1, 0), paths.shape)
    with m.bend(lambda p: np.broadcast_to(m._basis @ vec(0, 1, 0), p.shape)):
        m.cards(paths, up, np.full((len(x), 4), 0.07), "thatch", colour, m.rng)
        # Бахрома под стрехой.
        n = int(width / 0.05)
        x = np.linspace(-width / 2, width / 2, n) + m.rng.uniform(-0.02, 0.02, n)
        drop = m.rng.uniform(0.1, 0.19, n)
        paths = np.stack([np.stack([x, np.full(n, thick * 0.45) - drop * k * 1.1, np.full(n, depth / 2 + 0.005) + 0.012 * math.sin(k * 3)], -1) for k in (0, 0.5, 1)], 1)
        m.cards(paths, np.broadcast_to(vec(0, 0, 1), paths.shape), np.full((n, 3), 0.055), "thatch", np.ones((n, 3)) * m.rng.uniform(0.5, 0.95, (n, 1)), m.rng)


def rubble(m, w, h, course=0.2, length=0.32, skip=None, mats=("stone", "stone_light", "stone", "stone_dark"), depth=0.045, tint=1.0):
    """Бутовая стена в плоскости XY лицом к +Z: ряды гуляют, между камнями раствор."""
    m.add(np.array([[(-w / 2, -h / 2, 0.002), (w / 2, -h / 2, 0.002), (w / 2, h / 2, 0.002)], [(-w / 2, -h / 2, 0.002), (w / 2, h / 2, 0.002), (-w / 2, h / 2, 0.002)]]), "stone_dark", 0.75, closed=False) if skip is None else None
    phase = m.rng.uniform(0, TAU, 2)
    level = lambda u, v: v + 0.022 * np.sin(u * 2.3 + phase[0]) * (1 - (2 * v / h) ** 2) + 0.012 * np.sin(u * 6.1 + phase[1]) * (1 - (2 * v / h) ** 2)
    with m.warp(lambda p: np.stack([p[:, 0], level(p[:, 0], p[:, 1]), p[:, 2]], 1)):
        m.relief(w, h, course, length, mats, depth, 0.014, skip, tint)
