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


def save(name, tone, height, slope):
    """tone — линейная яркость (среднее станет 0.8), height — рельеф, slope — его крутизна."""
    tone = np.clip(tone / tone.mean() * 0.8, 0.05, 1)
    srgb = np.where(tone <= 0.0031308, tone * 12.92, 1.055 * tone ** (1 / 2.4) - 0.055)
    Image.fromarray((srgb * 255).round().astype(np.uint8), "L").save(OUT / f"{name}.png", optimize=True)
    gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * slope
    gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * slope
    n = np.stack([-gx, gy, np.ones_like(gx)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    Image.fromarray(((n * 0.5 + 0.5) * 255).round().astype(np.uint8), "RGB").save(OUT / f"{name}_n.png", optimize=True)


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
    # Ткань: переплетение нитей и мягкие заломы.
    y, x = np.mgrid[0:N, 0:N] / N * np.pi * 2
    over = np.sin(x * 32) * np.sin(y * 32) > 0
    weave = np.where(over, np.abs(np.sin(x * 32)), np.abs(np.sin(y * 32)))
    save("cloth", 1 + 0.16 * (weave - 0.64) + 0.06 * noise(2, 12) + 0.04 * noise(30, 200), 1.2 * weave + 0.9 * noise(2, 9), 0.18)
    # Кожа: мелкие бляшки и заломы.
    d = cells(900)
    plate = np.clip((d[1] - d[0]) / 7, 0, 1)
    crease = np.clip(noise(4, 26, 2.5) - 1.5, 0, None)
    save("leather", 0.9 + 0.16 * plate + 0.08 * noise(2, 14) - 0.2 * crease, 1.1 * plate + 0.7 * noise(4, 20) - 1.4 * crease, 0.20)
    # Земля, трава, листва: зернистые пятна.
    clumps, blades = noise(5, 50), noise(40, 256)
    save("ground", 1 + 0.13 * clumps + 0.12 * blades, 0.9 * clumps + 0.5 * blades, 0.22)
    save_world_noise()
    for f in sorted(OUT.glob("*.png")):
        print(f"{f.name:16} {f.stat().st_size // 1024:5} КБ")


if __name__ == "__main__":
    main()
