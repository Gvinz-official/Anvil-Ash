"""Рисует узоры гравировки, клейма и значок для exe. Нужны numpy и Pillow.

Запуск из корня проекта: python3 tools/generate_marks.py
"""
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

OUT = Path("assets/textures")
W, H = 1024, 256
SCALE = 2


def line(d, points, width):
    points = [(x * SCALE, y * SCALE) for x, y in points]
    d.line(points, fill=255, width=width * SCALE, joint="curve")
    r = width * SCALE / 2
    for x, y in (points[0], points[-1]):
        d.ellipse((x - r, y - r, x + r, y + r), fill=255)


def leaf(d, x, y, angle, length):
    """Лист лозы: две дуги от черешка к острию."""
    c, s = math.cos(angle), math.sin(angle)
    side = []
    for k in range(13):
        t = k / 12
        side.append((t * length, math.sin(math.pi * t) * length * 0.3))
    outline = side + [(a, -b) for a, b in reversed(side)]
    d.polygon([((x + a * c - b * s) * SCALE, (y + a * s + b * c) * SCALE) for a, b in outline], fill=255)


def braid():
    """Плетёнка: три пряди, верхняя разрывает нижнюю."""
    x = np.arange(W) * 2 * np.pi / 256
    y = np.arange(H)[:, None] - H / 2
    image = np.zeros((H, W))
    phases = [k * 2 * np.pi / 3 for k in range(3)]
    for level in np.linspace(-1, 1, 24):
        for p in phases:
            # Глубина пряди меняется вдвое чаще, чем она сама поднимается и опускается.
            here = np.abs(np.cos(2 * (x + p)) - level) <= 1 / 23
            slope = 74 * np.cos(x + p) * 2 * np.pi / 256
            gap = np.abs(y - 74 * np.sin(x + p)) / np.sqrt(1 + slope**2)
            image = np.where(here & (gap < 25), 0, image)
            image = np.where(here & (gap < 25), np.clip(15.5 - gap, 0, 1) * 255, image)
    return image.astype(np.uint8)


def engravings():
    image = Image.new("L", (W * SCALE, H * 3 * SCALE))
    d = ImageDraw.Draw(image)
    # Лоза: волна с листьями и завитками.
    wave = lambda x: H / 2 + 62 * math.sin(2 * math.pi * x / 512)
    line(d, [(x, wave(x)) for x in range(-20, W + 21, 4)], 13)
    for k in range(-1, 9):
        x = k * 128 + 40
        up = 1 if k % 2 else -1
        slope = math.atan2(wave(x + 2) - wave(x - 2), 4)
        leaf(d, x, wave(x), slope + up * 0.95, 88)
        leaf(d, x + 46, wave(x + 46), slope - up * 1.0, 62)
    # Руны между двумя линиями; набор выдуманный, это просто черты.
    top = H * 2
    for y in (34, H - 34):
        line(d, [(-20, top + y), (W + 20, top + y)], 9)
    runes = [
        [[(0, 0), (0, 1)], [(0, 0), (.6, .3), (0, .55)]], [[(0, 0), (0, 1)], [(0, .2), (.55, .45)], [(0, .5), (.55, .75)]],
        [[(.3, 0), (.3, 1)], [(0, .3), (.3, 0), (.6, .3)]], [[(0, 0), (.6, 1)], [(.6, 0), (0, 1)]],
        [[(0, 1), (0, 0), (.6, .4), (.6, 1)]], [[(.3, 0), (.3, 1)], [(0, .65), (.6, .35)]],
        [[(.55, 0), (0, .5), (.55, 1)]], [[(0, 0), (0, 1)], [(.6, 0), (.6, 1)], [(0, .35), (.6, .65)]],
    ]
    for k, strokes in enumerate(runes):
        for stroke in strokes:
            line(d, [(k * 128 + 40 + x * 80, top + 64 + y * 128) for x, y in stroke], 14)
    image = image.resize((W, H * 3), Image.LANCZOS)
    image.paste(Image.fromarray(braid()), (0, H))
    image.save(OUT / "engraving.png")


def emblem(d, index, cx, cy, r):
    """Знак мастера; r — половина стороны."""
    P = lambda pts: [(cx + x * r, cy + y * r) for x, y in pts]
    if index == 0:  # наковальня
        d.polygon(P([(-.62, -.34), (.4, -.34), (.66, -.2), (.4, -.02), (.2, .04), (.16, .3), (.42, .5), (-.42, .5), (-.16, .3), (-.2, .04), (-.4, -.06), (-.62, -.1)]), fill=255)
    elif index == 1:  # подкова
        pts = [(math.sin(a) * .5, -math.cos(a) * .56) for a in [math.radians(x) for x in range(-150, 151, 6)]]
        d.line(P(pts), fill=255, width=int(r * .24), joint="curve")
    elif index == 2:  # звезда
        d.polygon(P([(math.sin(k * math.pi / 5) * (.66 if k % 2 == 0 else .27), -math.cos(k * math.pi / 5) * (.66 if k % 2 == 0 else .27)) for k in range(10)]), fill=255)
    elif index == 3:  # волк
        d.polygon(P([(-.5, -.6), (-.2, -.3), (.2, -.3), (.5, -.6), (.54, 0), (.2, .32), (0, .62), (-.2, .32), (-.54, 0)]), fill=255)
        for s in (-1, 1):
            d.polygon(P([(s * .12, .02), (s * .34, -.1), (s * .28, .08)]), fill=0)
    elif index == 4:  # пламя
        d.polygon(P([(0, -.68), (.16, -.34), (.4, -.1), (.46, .22), (.28, .52), (0, .62), (-.28, .52), (-.46, .22), (-.36, -.06), (-.2, .06), (-.14, -.3)]), fill=255)
        d.polygon(P([(.02, -.02), (.18, .22), (.12, .44), (-.06, .46), (-.16, .26)]), fill=0)
    else:  # дубовый лист
        d.line(P([(0, .7), (0, -.5)]), fill=255, width=int(r * .09))
        for x, y, w in ((0, -.42, .2), (.2, -.2, .2), (-.2, -.2, .2), (.26, .1, .22), (-.26, .1, .22), (0, .02, .3), (.14, .34, .17), (-.14, .34, .17)):
            d.ellipse((cx + (x - w) * r, cy + (y - w) * r, cx + (x + w) * r, cy + (y + w) * r), fill=255)
        d.line(P([(0, .3), (0, -.45)]), fill=0, width=int(r * .05))


def marks():
    cell = 256 * SCALE
    image = Image.new("L", (cell * 3, cell * 2))
    d = ImageDraw.Draw(image)
    for k in range(6):
        cx, cy, r = (k % 3 + .5) * cell, (k // 3 + .5) * cell, cell * .46
        d.ellipse((cx - r, cy - r, cx + r, cy + r), outline=255, width=int(r * .09))
        emblem(d, k, cx, cy, r)
    image.resize((768, 512), Image.LANCZOS).save(OUT / "marks.png")


engravings()
marks()
