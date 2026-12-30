"""Лепка: формы задаются полем расстояний, поверхность снимается с него одной гладкой сеткой.

Нужен только numpy. Поле — функция (N,3) -> (N,), отрицательная внутри.
"""
import numpy as np


def smin(a, b, k):
    """Объединение с плавным переходом шириной k."""
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b * (1 - h) + a * h - k * h * (1 - h)


def carve(a, b, k):
    """Вырезает b из a, скругляя кромку."""
    return -smin(-a, b, k)


def ellipsoid(p, center, radii):
    q = p - np.asarray(center, float)
    r = np.asarray(radii, float)
    k0 = np.linalg.norm(q / r, axis=-1)
    k1 = np.linalg.norm(q / (r * r), axis=-1)
    return k0 * (k0 - 1) / np.maximum(k1, 1e-9)


def capsule(p, a, b, ra, rb=None):
    a, b = np.asarray(a, float), np.asarray(b, float)
    rb = ra if rb is None else rb
    along = b - a
    t = np.clip((p - a) @ along / (along @ along), 0, 1)
    return np.linalg.norm(p - a - t[..., None] * along, axis=-1) - (ra + (rb - ra) * t)


def slab(p, center, half, r):
    """Брусок со скруглением r."""
    q = np.abs(p - np.asarray(center, float)) - (np.asarray(half, float) - r)
    return np.linalg.norm(np.maximum(q, 0), axis=-1) + np.minimum(q.max(-1), 0) - r


def gradient(field, p, e=4e-4):
    g = np.empty_like(p)
    for i in range(3):
        d = np.zeros(3)
        d[i] = e
        g[:, i] = field(p + d) - field(p - d)
    return g / (2 * e)


def settle(field, p, steps=4, offset=0.0):
    """Опускает точки на поверхность поля (или на offset над ней)."""
    p = np.array(p, float)
    for _ in range(steps):
        g = gradient(field, p)
        p -= (field(p) - offset)[:, None] * g / np.maximum((g * g).sum(1, keepdims=True), 0.05)
    return p


def surface(field, low, high, cell):
    """Гладкая сетка поверхности (surface nets): вершины и треугольники.

    cell — шаг сетки или три готовых набора узлов, если где-то нужна сетка чаще.
    """
    uneven = isinstance(cell, tuple)
    if uneven:
        axes = cell
        size = np.array([len(a) for a in axes])
    else:
        low, high = np.asarray(low, float), np.asarray(high, float)
        size = np.ceil((high - low) / cell).astype(int) + 1
        axes = [low[i] + np.arange(size[i]) * cell for i in range(3)]
    grid = np.stack(np.meshgrid(*axes, indexing="ij"), -1).reshape(-1, 3)
    value = np.concatenate([field(part) for part in np.array_split(grid, max(1, len(grid) // 400000))]).reshape(size)
    inside = value < 0
    total, count = np.zeros((*(size - 1), 3)), np.zeros(size - 1)
    for axis in range(3):
        u, w = [i for i in range(3) if i != axis]
        for du in (0, 1):
            for dw in (0, 1):
                a, b = [slice(0, -1)] * 3, [slice(0, -1)] * 3
                b[axis] = slice(1, None)
                for i, d in ((u, du), (w, dw)):
                    a[i] = b[i] = slice(d, size[i] - 1 + d)
                va, vb = value[tuple(a)], value[tuple(b)]
                cross = inside[tuple(a)] != inside[tuple(b)]
                t = np.where(cross, va / np.where(cross, va - vb, 1), 0)
                point = np.zeros((*t.shape, 3))
                point[..., axis], point[..., u], point[..., w] = t, du, dw
                total += point * cross[..., None]
                count += cross
    used = count > 0
    index = np.full(used.shape, -1)
    index[used] = np.arange(used.sum())
    points = np.argwhere(used) + total[used] / count[used][:, None]
    points = np.stack([np.interp(points[:, i], np.arange(size[i]), axes[i]) for i in range(3)], 1) if uneven else low + points * cell
    quads = []
    for axis in range(3):
        u, w = (axis + 1) % 3, (axis + 2) % 3
        a, b = [slice(1, -1)] * 3, [slice(1, -1)] * 3
        a[axis], b[axis] = slice(0, -1), slice(1, None)
        cross = inside[tuple(a)] != inside[tuple(b)]
        at = np.argwhere(cross)
        at[:, u] += 1
        at[:, w] += 1
        corner = []
        for du, dw in ((-1, -1), (0, -1), (0, 0), (-1, 0)):
            c = at.copy()
            c[:, u] += du
            c[:, w] += dw
            corner.append(index[c[:, 0], c[:, 1], c[:, 2]])
        quad = np.stack(corner, 1)
        flip = ~inside[tuple(a)][cross]
        quad[flip] = quad[flip][:, ::-1]
        quads.append(quad)
    quads = np.concatenate(quads)
    quads = quads[(quads >= 0).all(1)]
    points = settle(field, points, 3)
    return points, np.concatenate([quads[:, [0, 1, 2]], quads[:, [0, 2, 3]]])
