"""Синтезирует временные звуки в assets/audio. Нужен numpy.

Запуск из корня проекта: python3 tools/generate_audio.py
Замените любой .wav записанным звуком с тем же именем, и код менять не придётся.
"""
import wave
from pathlib import Path

import numpy as np

RATE = 32000
OUT = Path("assets/audio")
rng = np.random.default_rng(7)


def t(d):
    return np.arange(int(d * RATE)) / RATE


def noise(d):
    return rng.uniform(-1, 1, int(d * RATE))


def band(x, lo, hi):
    """Полосовой фильтр через FFT; сигнал считается закольцованным."""
    f = np.fft.rfftfreq(len(x), 1 / RATE)
    gain = 1 / (1 + (lo / np.maximum(f, 1)) ** 4) / (1 + (f / hi) ** 4)
    y = np.fft.irfft(np.fft.rfft(x) * gain, len(x))
    return y / np.abs(y).max()


def metal(freqs, decays, d, click=0.5, click_decay=120):
    x = t(d)
    y = sum(np.sin(2 * np.pi * f * x + i) * np.exp(-x * k) / (1 + 0.5 * i)
            for i, (f, k) in enumerate(zip(freqs, decays)))
    return y / np.abs(y).max() + band(noise(d), 1500, 9000) * np.exp(-x * click_decay) * click


def thump(f, decay, d):
    x = t(d)
    return np.sin(2 * np.pi * f * x * np.exp(-x * 6)) * np.exp(-x * decay)


# Эти звуки записаны вживую (assets/audio/CREDITS.txt), скрипт их не трогает.
RECORDED = {
    "hammer_hot_1", "hammer_hot_2", "hammer_hot_3", "anvil_ring", "hammer_cold", "test_ring", "hit_armor", "metal_click", "wood_knock", "crack",
    "paper", "coin", "whoosh", "hiss", "loop_fire", "thunder", "step_1", "step_2", "step_3",
}


def save(name, y, peak=0.85):
    if name in RECORDED:
        return
    y = y / np.abs(y).max() * peak
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes((y * 32767).astype("<i2").tobytes())


def scatter(d, count, make):
    """Рассыпает короткие звуки по закольцованной дорожке."""
    n = int(d * RATE)
    y = np.zeros(n)
    for _ in range(count):
        s = make()
        y[(rng.integers(n) + np.arange(len(s))) % n] += s
    return y


def swell(d, periods, depth):
    return 1 - depth + depth * np.sin(2 * np.pi * periods * t(d) / d)


def bird():
    base, d = rng.uniform(2300, 4200), rng.uniform(0.06, 0.13)
    x = t(d)
    one = np.sin(2 * np.pi * (base * x + rng.uniform(-6000, 6000) * x**2)) * np.sin(np.pi * x / d)
    gap = np.zeros(int(rng.uniform(0.03, 0.09) * RATE))
    return np.concatenate([np.concatenate([one, gap])] * rng.integers(2, 6)) * rng.uniform(0.1, 0.4)


def cricket():
    x = t(0.5)
    return np.sin(2 * np.pi * 4300 * x) * (np.sin(2 * np.pi * 26 * x) > 0.2) * np.sin(np.pi * x / 0.5)


def crackle():
    d = rng.uniform(0.004, 0.03)
    return noise(d) * np.exp(-t(d) * 6 / d) * rng.uniform(0.1, 1) ** 2


def bell():
    x = t(3.5)
    return sum(np.sin(2 * np.pi * 196 * r * x) * np.exp(-x * k) for r, k in
               ((1, 0.9), (2.0, 1.4), (2.4, 1.8), (3.0, 2.4), (4.5, 3.5)))


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for i, f in enumerate((640, 600, 685), 1):
        ring = metal([f, f * 2.76, f * 5.4, f * 8.9], [7, 11, 19, 30], 0.8)
        save(f"hammer_hot_{i}", ring * 0.7 + np.pad(thump(150, 30, 0.2), (0, len(ring) - int(0.2 * RATE))))
    save("hammer_cold", metal([190, 430, 910], [26, 34, 50], 0.35) * 0.5 + thump(110, 22, 0.35))
    save("anvil_ring", metal([1180, 2950, 5400, 8100], [3.2, 5, 8, 12], 1.4, 0.4))
    save("test_ring", metal([880, 2210, 4300], [2.4, 4, 7], 1.6, 0.4))
    save("crack", metal([300, 1330, 3170], [40, 55, 70], 0.4, 2.0, 35))
    save("metal_click", metal([1500, 3900], [32, 45], 0.25, 0.6))
    save("wood_knock", thump(230, 34, 0.25) + band(noise(0.25), 300, 1500) * np.exp(-t(0.25) * 60) * 0.5)
    x = t(0.9)
    save("bellows", band(noise(0.9), 120, 900) * np.sin(np.pi * x / 0.9) ** 1.5, 0.6)
    x = t(3.0)
    save("hiss", band(noise(3.0), 1800, 9000) * np.exp(-x * 1.5) * (1 - np.exp(-x * 40))
         + band(noise(3.0), 200, 900) * np.exp(-x * 2) * 0.5, 0.7)
    for i in (1, 2, 3):
        x = t(0.16)
        save(f"step_{i}", band(noise(0.16), 90, 700 + 150 * i) * np.exp(-x * 34), 0.4)
    x = t(0.6)
    coin = metal([2600, 4170, 6900], [9, 12, 18], 0.6, 0.2)
    save("coin", coin + np.roll(coin, int(0.09 * RATE)) * (x > 0.09) * 0.8, 0.5)
    x = t(5.0)
    chord = sum(np.sin(2 * np.pi * f * x) * np.exp(-x * 0.7) * (1 - np.exp(-x * (9 - i)))
                for i, f in enumerate((146.8, 220.0, 293.7, 370.0, 440.0, 587.3)))
    shimmer = scatter(5, 60, lambda: metal([rng.uniform(2200, 5200)], [9], 0.5, 0)) * np.exp(-x * 0.8)
    save("legend", chord + shimmer * 0.35, 0.7)
    x = t(0.25)
    save("paper", band(noise(0.25), 1500, 8000) * np.sin(np.pi * x / 0.25) * swell(0.25, 5, 0.5), 0.35)

    fire = band(noise(6), 60, 400) * swell(6, 7, 0.25) * 0.35 + scatter(6, 170, crackle)
    save("loop_fire", fire, 0.6)
    save("loop_day", band(noise(12), 150, 700) * swell(12, 2, 0.4) * 0.08 + scatter(12, 16, bird), 0.4)
    wind = band(noise(12), 120, 520) * swell(12, 3, 0.5)
    save("loop_evening", wind * 0.5 + band(noise(12), 1200, 9000) * 0.22 + scatter(12, 1, bell) * 0.1, 0.5)
    drum = lambda: thump(70, 7, 0.9) * rng.uniform(0.5, 1)
    siege = np.zeros(12 * RATE)
    for beat in range(12):
        for shift, power in ((0, 1.0), (0.32, 0.55)):
            hit = drum() * power
            siege[(int((beat + shift) * RATE) + np.arange(len(hit))) % len(siege)] += hit
    boom = lambda: band(noise(1.6), 30, 260) * np.exp(-t(1.6) * 2.6)
    save("loop_siege", band(siege, 30, 300) * 0.5 + scatter(12, 4, boom) * 0.7 + wind * 0.25
         + scatter(12, 90, crackle) * 0.12, 0.55)
    save("loop_night", wind * 0.2 + scatter(12, 14, cricket) * 0.07, 0.3)

    # Вылазка. Новые звуки добавляйте в конец, чтобы прежние не менялись от сдвига rng.
    x = t(0.35)
    save("whoosh", band(noise(0.35), 350, 2600) * np.sin(np.pi * x / 0.35) ** 2, 0.5)
    save("hit_armor", metal([240, 610, 1340], [22, 30, 42], 0.35, 1.2, 40) * 0.6 + thump(90, 18, 0.35))
    x = t(2.4)
    tone = sum(np.sin(2 * np.pi * 174 * k * x + 0.25 * np.sin(2 * np.pi * 5 * x)) / k**1.4 for k in range(1, 9))
    save("horn", tone * np.minimum(x / 0.18, 1) * np.minimum((2.4 - x) / 0.7, 1), 0.5)


if __name__ == "__main__":
    main()

# Дальний гром: раскат из нескольких глухих ударов. Своё зерно, чтобы не сдвинуть остальные звуки.
rng = np.random.default_rng(23)
length = 5.5
rumble = band(noise(length), 25, 170)
envelope = sum(k * np.exp(-np.maximum(t(length) - at, 0) * 1.5) * (t(length) > at) * np.minimum((t(length) - at) * 14, 1).clip(0)
               for at, k in ((0.05, 0.7), (0.45, 1.0), (1.2, 0.6), (2.1, 0.45)))
save("thunder", rumble * envelope * np.minimum((length - t(length)) * 2, 1), 0.8)

# Меню: касание металла и лёгкий удар молоточка.
rng = np.random.default_rng(31)
save("ui_hover", metal([2100, 3900], [70, 95], 0.09, 0.25, 200), 0.35)
save("ui_select", metal([880, 2180, 4050], [16, 24, 38], 0.35, 0.5, 90) + 0.5 * thump(150, 30, 0.35), 0.6)


# Голоса: слоги из гортанного тона и трёх формант. Слов нет, только интонация.
rng = np.random.default_rng(47)
VOWELS = {"a": (760, 1250, 2550), "o": (500, 900, 2450), "e": (480, 1850, 2550), "u": (340, 760, 2350), "y": (390, 1500, 2400)}
SYLLABLES = [("m", "a"), ("b", "o"), ("n", "e"), ("d", "a"), ("r", "u"), ("s", "y")]


def syllable(consonant, vowel, pitch, size, d=0.2):
    x = t(d)
    f0 = pitch * (1.06 - 0.16 * x / d) * (1 + 0.012 * np.sin(2 * np.pi * 27 * x))
    phase = 2 * np.pi * np.cumsum(f0) / RATE
    formants = [f * size for f in VOWELS[vowel]]
    y = np.zeros(len(x))
    for k in range(1, int(5200 / pitch)):
        f = k * pitch
        gain = sum(a / (1 + ((f - c) / w) ** 2) for c, w, a in zip(formants, (90, 120, 200), (1, 0.55, 0.22)))
        y += np.sin(k * phase + k * k * 0.4) * gain / k ** 0.55
    y = y / np.abs(y).max() + 0.05 * band(noise(d), 1500, 5000)
    start = 0.045
    opening = np.clip((x - start) / 0.035, 0, 1)
    if consonant in "mnr":
        hum = band(np.sin(phase) + 0.4 * np.sin(2 * phase), 60, 600)
        y = y * opening + hum * 0.4 * (1 - opening) * np.clip(x / 0.02, 0, 1)
    elif consonant == "s":
        y = y * opening + band(noise(d), 3500, 8500) * 0.25 * (1 - opening) * np.clip(x / 0.02, 0, 1)
    else:
        y = y * opening + band(noise(d), 200, 2500) * 0.5 * np.exp(-np.abs(x - start) * 260)
    return y * np.clip((d - x) / 0.07, 0, 1) ** 1.4


for kind, pitch, size in (("man", 112, 1.0), ("woman", 205, 1.16), ("child", 290, 1.34)):
    for i, (consonant, vowel) in enumerate(SYLLABLES, 1):
        save(f"voice_{kind}_{i}", syllable(consonant, vowel, pitch, size), 0.5)
