"""Рельеф материалов: бесшовные текстуры в assets/textures. Нужны numpy и Pillow.

Цвет задаёт материал, текстура только меняет яркость и наклон поверхности.
Ось U у моделей идёт вдоль самой длинной стороны детали: туда же смотрят волокна.
"""
from pathlib import Path

import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parent.parent / "assets/textures"
N = 1024
RNG = np.random.default_rng(5)
FY, FX = np.meshgrid(np.fft.fftfreq(N) * N, np.fft.fftfreq(N) * N, indexing="ij")


def norm(a):
    a = a - a.mean()
    return a / (a.std() + 1e-9)


def noise(low, high, stretch=1.0):
    """Бесшовный шум: волны от low до high на плитку; stretch вытягивает пятна вдоль U."""
    f = np.hypot(FX * stretch, FY)
    band = np.where((f >= low) & (f <= high), 1 / np.maximum(f, 1) ** 1.0, 0)
    spectrum = np.fft.fft2(RNG.standard_normal((N, N))) * band
    return norm(np.fft.ifft2(spectrum).real)


def warp(a, du, dv):
    y, x = np.mgrid[0:N, 0:N]
    return a[(y + dv).round().astype(int) % N, (x + du).round().astype(int) % N]


def cells(count):
    """Расстояния до двух ближайших точек, бесшовно."""
    p = RNG.uniform(0, N, (count, 2))
    y, x = np.mgrid[0:N, 0:N]
    best = np.full((2, N, N), 1e9)
    for q in p:
        dx, dy = np.abs(x - q[0]), np.abs(y - q[1])
        d = np.hypot(np.minimum(dx, N - dx), np.minimum(dy, N - dy))
        best[1] = np.where(d < best[0], best[0], np.minimum(best[1], d))
        best[0] = np.minimum(best[0], d)
    return best


def fine_cells(count, reach):
    """То же для мелкого узора: каждая точка трогает только своё окно радиусом reach."""
    best = np.full((2, N, N), float(reach))
    span = np.arange(-reach, reach + 1)
    for q in RNG.uniform(0, N, (count, 2)):
        ix, iy = int(q[0]) + span, int(q[1]) + span
        d = np.hypot(ix[None, :] - q[0], iy[:, None] - q[1])
        at = np.ix_(iy % N, ix % N)
        first, second = best[0][at], best[1][at]
        best[1][at] = np.where(d < first, first, np.minimum(second, d))
        best[0][at] = np.minimum(first, d)
    return best


def save(name, tone, height, slope):
    """tone — линейная яркость (среднее станет 0.8), height — рельеф, slope — его крутизна."""
    tone = np.clip(tone / tone.mean() * 0.8, 0.05, 1)
    srgb = np.where(tone <= 0.0031308, tone * 12.92, 1.055 * tone ** (1 / 2.4) - 0.055)
    Image.fromarray((srgb * 255).round().astype(np.uint8), "L").save(OUT / f"{name}.png", optimize=True)
    gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * slope
    gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * slope
    save_orm(name, tone, height)
    n = np.stack([-gx, gy, np.ones_like(gx)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    Image.fromarray(((n * 0.5 + 0.5) * 255).round().astype(np.uint8), "RGB").save(OUT / f"{name}_n.png", optimize=True)


def blur(a, radius):
    """Бесшовное гауссово размытие."""
    return np.fft.ifft2(np.fft.fft2(a) * np.exp(-2 * (np.pi * radius / N) ** 2 * (FX ** 2 + FY ** 2))).real


# Насколько глубоки впадины: у штукатурки и стали почти плоско.
CAVITY = {"plaster": 0.35, "steel": 0.3, "skin": 0.4, "ground": 0.5, "stone": 0.55, "iron": 0.35}


def save_orm(name, tone, height):
    """Карта PBR: R — затенение впадин, G — шероховатость (0.5 — как в материале), B — высота."""
    low, high = np.percentile(height, (0.5, 99.5))
    level = np.clip((height - low) / (high - low), 0, 1)
    hollow = sum(np.clip(blur(level, r) - level, 0, 1) for r in (4, 14, 40))
    occlusion = np.clip(1 - 1.5 * CAVITY.get(name, 1.0) * hollow, 0.25, 1)
    # Выступы и светлое затёрты до блеска, во впадинах грязь.
    rough = np.clip(0.5 - 0.13 * norm(level - blur(level, 30)) - 0.1 * norm(tone), 0, 1)
    image = np.stack([occlusion, rough, level], -1)
    Image.fromarray((image * 255).round().astype(np.uint8), "RGB").save(OUT / f"{name}_orm.png", optimize=True)


def save_world_noise():
    """Шум для шейдеров: R — клубы, G — мелкая рябь, B — круглые ячейки. Своё зерно, чтобы не сдвинуть остальное."""
    global RNG
    kept, RNG = RNG, np.random.default_rng(11)
    billow = -np.abs(noise(2, 9)) * 0.9 + noise(2, 40) * 0.75
    near, _ = cells(420)
    channels = [norm(billow), noise(5, 90), norm(-near)]
    image = np.stack([np.clip(0.5 + c * 0.17, 0, 1) for c in channels], -1)
    Image.fromarray((image * 255).round().astype(np.uint8), "RGB").save(OUT / "world_noise.png", optimize=True)
    RNG = kept


def save_skin():
    """Поры и мелкая сетка морщинок."""
    global RNG
    kept, RNG = RNG, np.random.default_rng(23)
    near, second = fine_cells(2600, 60)
    pore = np.exp(-(near / 2.6) ** 2)
    plate = np.clip((second - near) / 5, 0, 1)
    save("skin", 1 + 0.05 * noise(3, 30) - 0.16 * pore + 0.03 * noise(60, 256), 0.5 * plate - 1.3 * pore + 0.35 * noise(10, 60), 0.16)
    RNG = kept


def save_hair():
    """Пряди для карточек: четыре полосы, волосы идут вдоль V; прозрачность режет края и концы."""
    rng = np.random.default_rng(29)
    size = 512
    image = np.zeros((size, size, 4))
    y, x = np.mgrid[0:size, 0:size] / size
    for strip in range(4):
        for i in range(46):
            u = strip / 4 + 0.012 + 0.226 * rng.beta(1.6, 1.6)
            tip = rng.uniform(0.62, 1.02)
            root = rng.uniform(-0.1, 0.06)
            bend = rng.normal(0, 0.007) * np.sin(y * rng.uniform(2, 5) + rng.uniform(0, 6))
            thick = rng.uniform(0.0022, 0.0052) * np.clip((tip - y) / 0.35, 0.15, 1)
            d = np.abs(x - u - bend) / thick
            mask = np.clip(1.4 - d, 0, 1) * (y < tip) * (y > root)
            tone = rng.uniform(0.62, 1.1) * (1 - 0.35 * d ** 2)
            over = mask > image[..., 3] * 0.6
            image[..., 0] = np.where(over & (mask > 0), np.clip(tone, 0.3, 1.1), image[..., 0])
            image[..., 3] = np.maximum(image[..., 3], mask)
    # Цвет растекается под прозрачное, чтобы края не темнели.
    image[..., 0] = np.where(image[..., 3] > 0.02, image[..., 0], 0.72)
    rgb = np.clip(image[..., :1], 0, 1).repeat(3, 2)
    out = np.concatenate([rgb, image[..., 3:]], 2)
    Image.fromarray((out * 255).round().astype(np.uint8), "RGBA").save(OUT / "hair.png", optimize=True)


def save_branches():
    """Ветки для деревьев: по четыре полосы, V — от ствола к концу."""
    from PIL import ImageDraw
    rng = np.random.default_rng(41)
    k = 3

    def finish(image, name, size):
        small = np.asarray(image.resize(size, Image.LANCZOS)).astype(float) / 255
        alpha = small[..., 3:]
        # Под прозрачным лежит средний цвет листа: края не темнеют.
        mean = (small[..., :3] * alpha).sum((0, 1)) / alpha.sum()
        rgb = np.where(alpha > 0.02, small[..., :3] , mean)
        Image.fromarray((np.concatenate([rgb, alpha], 2) * 255).round().astype(np.uint8), "RGBA").save(OUT / f"{name}.png", optimize=True)

    def tone(v):
        c = int(np.clip(v, 0, 1) * 255)
        return (c, c, c, 255)

    w, h = 1024 * k, 512 * k
    image = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    for strip in range(4):
        middle, half = (strip + 0.5) * w / 4, w / 8 * 0.94
        twigs = []
        for t in np.linspace(0.03, 0.93, 21):
            for side in (-1, 1):
                reach = half * (0.42 + 0.58 * np.sin(np.pi * min(t * 1.15 + 0.12, 1)) ** 0.7) * rng.uniform(0.78, 1.0) * (1 - 0.55 * t ** 3)
                twigs.append((t, side, reach))
        for t, side, reach in twigs:
            base = np.array([middle, t * h])
            tip = base + [side * reach, reach * 0.62]
            shade = rng.uniform(0.62, 0.88)
            for q in np.linspace(0.02, 1, int(reach / (3.0 * k))):
                p = base + (tip - base) * q + [0, -6 * k * np.sin(q * 3)]
                for way in (-1, 1):
                    along = np.array([side * 0.75, 0.66])
                    across = np.array([-along[1], along[0]]) * way
                    needle = (along * 0.75 + across * 0.8) * k * rng.uniform(9, 14) * (1.1 - 0.4 * q)
                    draw.line([tuple(p), tuple(p + needle)], fill=tone(shade * rng.uniform(0.75, 1.15)), width=int(2.6 * k))
            draw.line([tuple(base), tuple(tip)], fill=tone(0.42), width=int(2.2 * k))
        draw.line([(middle, 0), (middle, h * 0.96)], fill=tone(0.35), width=3 * k)
    finish(image, "spruce", (1024, 512))

    w, h = 1024 * k, 384 * k
    image = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    for strip in range(4):
        middle = (strip + 0.5) * w / 4
        leaves = []
        for t in np.linspace(0.1, 0.84, 11):
            for side in (-1, 1):
                leaves.append((t + rng.uniform(-0.03, 0.03), side, rng.uniform(0.5, 1.15)))
        leaves.append((0.8, 0, 0.0))
        rng.shuffle(leaves)
        draw.line([(middle, 0), (middle, h * 0.86)], fill=tone(0.4), width=3 * k)
        for t, side, turn in leaves:
            base = np.array([middle, t * h])
            along = np.array([side * np.sin(turn), np.cos(turn)])
            across = np.array([-along[1], along[0]])
            length = k * rng.uniform(54, 74) * (1.05 - 0.25 * t)
            q = np.linspace(0, 1, 12)
            wide = length * 0.31 * np.sin(np.pi * q ** 0.8)
            left = base + np.outer(q * length + 8 * k, along) + np.outer(wide, across)
            right = base + np.outer(q * length + 8 * k, along) - np.outer(wide, across)
            shade = rng.uniform(0.66, 0.92)
            spine = base + np.outer(q * length + 8 * k, along)
            draw.polygon([tuple(p) for p in np.concatenate([left, spine[::-1]])], fill=tone(shade))
            draw.polygon([tuple(p) for p in np.concatenate([right, spine[::-1]])], fill=tone(shade * 0.86))
            draw.line([tuple(base), tuple(spine[-1])], fill=tone(shade * 1.18), width=int(1.4 * k))
            for i in range(2, 10, 2):
                for edge in (left, right):
                    draw.line([tuple(spine[i]), tuple(spine[i] + (edge[min(i + 2, 11)] - spine[i]) * 0.8)], fill=tone(shade * 1.06), width=k)
    finish(image, "twig", (1024, 384))


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    # Дерево: волокна, годовые полосы, редкие трещины.
    bend = noise(1, 4, 3) * 9
    fibre = warp(noise(12, 220, 26), 0, bend)
    bands = warp(noise(3, 16, 14), 0, bend)
    pores = np.clip(warp(noise(30, 256, 14), 0, bend) - 1.5, 0, None)
    cracks = np.clip(warp(noise(6, 90, 40), 0, bend) - 2.1, 0, None)
    save("wood", 1 + 0.07 * fibre + 0.10 * bands - 0.16 * pores - 0.4 * cracks, 0.5 * fibre + 0.7 * bands - pores - 2.5 * cracks, 0.16)
    # Камень: крупные пятна, зерно, выбоины.
    big, grain = noise(2, 14), noise(30, 256)
    pits = np.clip(noise(12, 70) - 1.35, 0, None)
    save("stone", 1 + 0.09 * big + 0.05 * grain - 0.30 * pits, 0.9 * noise(3, 40) + 0.22 * grain - 2.2 * pits, 0.24)
    # Штукатурка: следы тёрки и волосяные трещины.
    d = cells(16)
    hair = np.exp(-(((d[1] - d[0]) + noise(6, 40) * 1.5) / 1.3) ** 2) * (noise(1, 4) > 0.5)
    save("plaster", 1 + 0.05 * noise(1, 7) + 0.025 * noise(20, 200) - 0.22 * hair, 0.8 * noise(3, 28, 1.8) + 0.12 * noise(40, 256) - 1.6 * hair, 0.13)
    # Железо: вмятины от молота и окалина.
    d = cells(150)
    dent = np.minimum(d[0], 26) ** 2 / 90
    scale = np.clip(noise(6, 60) - 0.9, 0, None)
    save("iron", 1 + 0.10 * noise(3, 24) + 0.05 * noise(40, 256) - 0.16 * scale + 0.012 * dent, 0.5 * dent + 0.25 * noise(20, 200) - 0.7 * scale, 0.09)
    # Сталь: тонкая шлифовка вдоль и редкие царапины.
    brush = noise(20, 256, 40)
    scratch = np.clip(warp(noise(20, 256, 60), 0, np.linspace(0, N, N, endpoint=False)[None, :] * 1.0) - 2.4, 0, None)
    save("steel", 1 + 0.022 * brush + 0.05 * noise(2, 10) + 0.18 * scratch, 0.5 * brush - 1.4 * scratch, 0.05)
    # Ткань: полотняное переплетение с узелками и неровной нитью.
    y, x = np.mgrid[0:N, 0:N] / N * np.pi * 2
    slub = warp(noise(2, 40, 12), 0, 0) * 0.35
    threads = 48
    warp_up = np.sin(x * threads / 2) * np.sin(y * threads / 2) > 0
    across, down = np.abs(np.sin(x * threads / 2)) ** 0.6, np.abs(np.sin(y * threads / 2)) ** 0.6
    weave = np.where(warp_up, across * (0.72 + 0.28 * down), down * (0.72 + 0.28 * across))
    save("cloth", 1 + 0.42 * (weave - 0.75) + 0.05 * noise(2, 12) + 0.07 * slub + 0.03 * noise(60, 256), 2.6 * weave + 0.5 * noise(2, 9) + 0.5 * slub, 0.16)
    # Кожа: мелкие бляшки и заломы.
    d = cells(900)
    plate = np.clip((d[1] - d[0]) / 7, 0, 1)
    crease = np.clip(noise(4, 26, 2.5) - 1.5, 0, None)
    save("leather", 0.9 + 0.16 * plate + 0.08 * noise(2, 14) - 0.2 * crease, 1.1 * plate + 0.7 * noise(4, 20) - 1.4 * crease, 0.20)
    # Земля, трава, листва: зернистые пятна.
    clumps, blades = noise(5, 50), noise(40, 256)
    save("ground", 1 + 0.13 * clumps + 0.12 * blades, 0.9 * clumps + 0.5 * blades, 0.22)
    save_world_noise()
    save_skin()
    save_hair()
    save_branches()
    for f in sorted(OUT.glob("*.png")):
        print(f"{f.name:16} {f.stat().st_size // 1024:5} КБ")


if __name__ == "__main__":
    main()
