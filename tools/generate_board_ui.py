"""Доска заказов: доски в раме, старая бумага, гвоздь, сургуч, дощечка для кнопок → assets/ui/board/.

Запуск: python3 tools/generate_board_ui.py
Картинки вдвое крупнее, чем на экране при 1280×720, чтобы не мылились на больших мониторах.
"""
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "assets/ui/board")
WOOD = np.asarray(Image.open(os.path.join(ROOT, "assets/textures/wood.png")).convert("L"), float) / 255
# Волокна в текстуре идут вдоль V, на досках они нужны вдоль длины.
if np.abs(np.diff(WOOD, axis=0)).mean() < np.abs(np.diff(WOOD, axis=1)).mean():
    WOOD = WOOD.T
WOOD = (WOOD - WOOD.mean()) / WOOD.std()


def noise(rng, h, w, scale, stretch=1.0):
    """Гладкий шум 0..1 с пятнами размером около scale."""
    small = rng.random((max(int(h / scale) + 3, 4), max(int(w / (scale * stretch)) + 3, 4)))
    image = Image.fromarray((small * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
    return np.asarray(image, float) / 255


def fbm(rng, h, w, scale):
    return sum(noise(rng, h, w, max(scale / 2 ** i, 1.5)) / 2 ** i for i in range(5)) / 1.94


def save(name, rgb, alpha=None):
    channels = [np.clip(rgb[..., i], 0, 1) for i in range(3)] + ([np.clip(alpha, 0, 1)] if alpha is not None else [])
    Image.fromarray((np.stack(channels, -1) * 255).astype(np.uint8)).save(os.path.join(OUT, name + ".png"), optimize=True)


def blur(a, radius):
    return np.asarray(Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(radius)), float) / 255


def plank(rng, length, width, color, dark=1.0):
    """Одна доска вдоль X со скошенными тенью краями."""
    y, x = rng.integers(0, 1024 - min(width, 1000)), rng.integers(0, 1024)
    rows = np.clip(np.arange(width) + y, 0, 1023)
    grain = WOOD[np.ix_(rows, (np.arange(length) // 2 + x) % 1024)]
    tone = dark * (1 + 0.16 * grain + 0.25 * (noise(rng, width, length, width * 0.7, 5) - 0.5))
    edge = np.minimum(np.arange(width), np.arange(width)[::-1])
    tone *= (0.45 + 0.55 * np.clip(edge / 9, 0, 1))[:, None]
    tone[3:7] += 0.1
    return np.asarray(color) * tone[..., None]


def nail(size, rng):
    """Кованая шляпка с гранями и тенью."""
    c = np.linspace(-1, 1, size)
    x, y = np.meshgrid(c, c)
    angle = np.arctan2(y, x)
    r = np.hypot(x, y) * (1 + 0.05 * np.cos(angle * 5 + 1) + 0.03 * np.cos(angle * 3))
    head = np.clip((0.6 - r) * size / 3, 0, 1)
    facet = np.cos(np.round((angle + 0.4) / (np.pi / 3)) * np.pi / 3 - 0.4 + 2.2)
    light = 0.34 + 0.2 * facet * np.clip(r / 0.5, 0, 1) + 0.28 * np.exp(-((x + 0.14) ** 2 + (y + 0.18) ** 2) * 16)
    light += 0.1 * (noise(rng, size, size, 5) - 0.5)
    shadow = blur(np.roll(head, (size // 9, size // 14), (0, 1)), size / 16) * 0.65
    alpha = head + shadow * (1 - head)
    rgb = (light[..., None] * np.array([1.0, 0.93, 0.86])) * (head / np.maximum(alpha, 1e-3))[..., None]
    return rgb, alpha


def paste(base, rgb, alpha, cx, cy):
    h, w = alpha.shape
    y, x = int(cy - h / 2), int(cx - w / 2)
    a = alpha[..., None]
    base[y:y + h, x:x + w] = base[y:y + h, x:x + w] * (1 - a) + rgb * a


def board(w=2360, h=1300, frame=64):
    rng = np.random.default_rng(3)
    image = np.zeros((h, w, 3))
    inner = h - 2 * frame
    edges = np.linspace(0, inner, 7).astype(int) + frame
    for a, b in zip(edges[:-1], edges[1:]):
        image[a:b] = plank(rng, w, b - a, (0.25, 0.155, 0.09), rng.uniform(0.8, 1.05))
    # Рама бросает тень на доски.
    d = np.minimum.reduce(np.broadcast_arrays(np.arange(h)[:, None] - frame, h - frame - np.arange(h)[:, None], np.arange(w)[None] - frame, w - frame - np.arange(w)[None]))
    image *= (0.4 + 0.6 * np.clip(d / 46, 0, 1))[..., None]
    beam = (0.36, 0.225, 0.13)
    for x in (0, w - frame):
        image[:, x:x + frame] = plank(rng, h, frame, beam).transpose(1, 0, 2)
    for y in (0, h - frame):
        image[y:y + frame] = plank(rng, w, frame, beam, 1.05)
    for a in edges[:-1] + (edges[1] - edges[0]) // 2:
        for x in (frame + 30, w - frame - 30):
            paste(image, *nail(34, rng), x, a)
    for x in (frame // 2, w - frame // 2):
        for y in (frame // 2, h - frame // 2):
            paste(image, *nail(58, rng), x, y)
    save("board", image)


def paper(name, w, h, seed, torn=9, margin=30):
    """Лист с рваным краем, пятнами, сгибами и тенью; margin — поле под тень."""
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:h, 0:w].astype(float)
    d = np.minimum.reduce([x - margin, w - margin - x, y - margin, h - margin - y])
    ragged = torn * (fbm(rng, h, w, 46) - 0.5) * 3.2 + 2.5 * (noise(rng, h, w, 5) - 0.5)
    d = d - torn + ragged
    # Оторванный уголок.
    cx, cy = (w - margin, h - margin) if seed % 2 else (margin, h - margin)
    d = np.minimum(d, np.abs(x - cx) + np.abs(y - cy) - 62 - seed % 3 * 14 + ragged)
    mask = np.clip(d + 0.5, 0, 1)
    tone = 1 + 0.16 * (fbm(rng, h, w, 190) - 0.5) + 0.09 * (fbm(rng, h, w, 18) - 0.5) + 0.05 * (rng.random((h, w)) - 0.5)
    rgb = np.array([0.86, 0.755, 0.56]) * tone[..., None]
    # Края потемнели от времени, у самого обрыва светлая кромка волокон.
    old = np.exp(-np.maximum(d, 0) / 34)[..., None]
    rgb = rgb * (1 - old * np.array([0.3, 0.42, 0.56]))
    rgb += (np.exp(-((d - 2) / 1.8) ** 2) * 0.1)[..., None]
    for _ in range(1 + seed % 2):
        px, py, r = rng.uniform(0.15, 0.85) * w, rng.uniform(0.2, 0.9) * h, rng.uniform(24, 70)
        ring = np.hypot(x - px, y - py) + 34 * (noise(rng, h, w, 42) - 0.5)
        rgb *= (1 - 0.07 * np.clip((r - ring) / 8, 0, 1) - 0.09 * np.exp(-((ring - r) / 3.5) ** 2))[..., None]
    for at, axis in ((0.5 * h + rng.uniform(-20, 20), y), (0.5 * w + rng.uniform(-20, 20), x)):
        fold = axis - at + 3 * (noise(rng, h, w, 120) - 0.5)
        rgb *= (1 - 0.1 * np.exp(-(fold / 1.6) ** 2) + 0.06 * np.exp(-((fold - 4) / 2.5) ** 2) - 0.03 * np.clip(fold / 60, -1, 1))[..., None]
    shadow = blur(np.roll(mask, (11, 7), (0, 1)), 9) * 0.6
    alpha = mask + shadow * (1 - mask)
    save(name, rgb * (mask / np.maximum(alpha, 1e-3))[..., None], alpha)


def sign(name, color):
    """Дощечка для вкладок и кнопок."""
    rng = np.random.default_rng(11)
    w, h = 360, 88
    y, x = np.mgrid[0:h, 0:w].astype(float)
    d = np.minimum.reduce([x - 4, w - 5 - x, y - 4, h - 9 - y]) - 3 * noise(rng, h, w, 16)
    mask = np.clip(d, 0, 1)
    rgb = np.zeros((h, w, 3))
    rgb[3:h - 7] = plank(rng, w, h - 10, color)
    rgb *= (0.55 + 0.45 * np.clip(d / 8, 0, 1))[..., None]
    shadow = blur(np.roll(mask, 5, 0), 3) * 0.6
    alpha = mask + shadow * (1 - mask)
    save(name, rgb * (mask / np.maximum(alpha, 1e-3))[..., None], alpha)


def seal(size=150):
    """Сургуч с подковой: сюжетный заказ."""
    rng = np.random.default_rng(5)
    c = np.linspace(-1, 1, size)
    x, y = np.meshgrid(c, c)
    angle = np.arctan2(y, x)
    r = np.hypot(x, y)
    edge = 0.76 + 0.05 * np.cos(angle * 3 + 1) + 0.035 * np.cos(angle * 7) + 0.02 * np.cos(angle * 11 + 2)
    mask = np.clip((edge - r) * size / 3, 0, 1)
    stamp = Image.new("L", (size, size))
    draw = ImageDraw.Draw(stamp)
    k = size / 2
    draw.arc((k * 0.66, k * 0.6, k * 1.34, k * 1.36), 130, 50, 255, int(k * 0.16))
    height = np.clip((edge - r) / 0.12, 0, 1) - 0.45 * np.clip((0.56 - r) / 0.05, 0, 1)
    height += 0.5 * np.asarray(stamp.filter(ImageFilter.GaussianBlur(1.5)), float) / 255 + 0.06 * noise(rng, size, size, 9)
    gy, gx = np.gradient(blur(height / 1.6, 1.2) * 1.6)
    light = 0.62 - (gx + gy * 1.3) * 3.2
    rgb = np.array([0.62, 0.075, 0.06]) * light[..., None] + 0.5 * np.clip(light - 1.0, 0, 1)[..., None]
    shadow = blur(np.roll(mask, (5, 3), (0, 1)), 4) * 0.55
    alpha = mask + shadow * (1 - mask)
    save("seal", rgb * (mask / np.maximum(alpha, 1e-3))[..., None], alpha)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    board()
    for i in range(4):
        paper(f"paper_{i}", 560, 800, 21 + i)
    paper("sheet", 2180, 980, 40, torn=11)
    sign("sign", (0.4, 0.255, 0.15))
    sign("sign_hot", (0.6, 0.385, 0.2))
    save("nail", *nail(72, np.random.default_rng(2)))
    seal()
