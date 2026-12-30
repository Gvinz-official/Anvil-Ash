"""Сочиняет музыку в assets/music. Нужны numpy и soundfile.

Запуск из корня проекта: python3 tools/generate_music.py [имя трека ...]
Все треки построены на одной теме (THEME_A и THEME_B). Любой .ogg можно
заменить записанным с тем же именем, и код менять не придётся.
"""
import sys
from pathlib import Path

import numpy as np
import soundfile as sf

RATE = 44100
OUT = Path("assets/music")
NAMES = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}

# Тема: такты по три доли, "нота:длительность". Дорийский лад от ре.
THEME_A = [
    "D4:1 F4:1 A4:1", "G4:1.5 E4:.5 C4:1", "D4:1 F4:1 G4:1", "A4:3",
    "C5:1.5 A4:.5 F4:1", "G4:1 A4:.5 G4:.5 E4:1", "F4:1 E4:1 C4:1", "D4:3",
]
CHORDS_A = ["Dm", "C", "Dm", "Am", "F", "C", "Am", "Dm"]
THEME_B = [
    "A4:1 C5:1 D5:1", "E5:1.5 D5:.5 C5:1", "B4:1 D5:1 B4:1", "A4:3",
    "C5:1 A4:1 F4:1", "G4:1 E4:1 G4:1", "A4:1.5 G4:.5 E4:1", "D4:3",
]
CHORDS_B = ["F", "C", "G", "Dm", "F", "C", "Am", "Dm"]
CHORDS = {
    "Dm": "D3 F3 A3", "C": "C3 E3 G3", "Am": "A2 C3 E3", "F": "F2 A2 C3", "G": "G2 B2 D3",
    "Bb": "Bb2 D3 F3", "Gm": "G2 Bb2 D3", "A": "A2 C#3 E3", "Em": "E2 G2 B2",
}


def midi(name):
    n = NAMES[name[0]]
    rest = name[1:]
    if rest[0] in "#b":
        n += 1 if rest[0] == "#" else -1
        rest = rest[1:]
    return n + 12 * (int(rest) + 1)


def hz(m):
    return 440 * 2 ** ((m - 69) / 12)


def chord(name):
    return [midi(x) for x in CHORDS[name].split()]


def parse(bars, bar_beats=3):
    """[(доля начала, длительность в долях, нота)] для списка тактов."""
    notes = []
    for i, bar in enumerate(bars):
        beat = i * bar_beats
        for item in bar.split():
            name, length = item.split(":")
            if name != "-":
                notes.append((beat, float(length), midi(name)))
            beat += float(length)
    return notes


def tone_filter(x, lo, hi, order=4):
    f = np.fft.rfftfreq(len(x), 1 / RATE)
    gain = 1 / (1 + (lo / np.maximum(f, 1)) ** order) / (1 + (f / hi) ** order)
    return np.fft.irfft(np.fft.rfft(x) * gain, len(x))


# --- инструменты: частота, длительность в секундах, сила 0..1 -> моно ---

def lute(rng, f, d, v):
    """Щипок по Карплусу — Стронгу: период за периодом звук глохнет и темнеет."""
    d = max(d, 0.9) + 0.9
    period = RATE / f - 0.5
    n = int(period)
    wave = tone_filter(rng.uniform(-1, 1, n * 8), 40, 1500 + 3500 * v, 2)[:n]
    wave -= wave.mean()
    # Щипок ближе к подставке: гребёнка убирает часть обертонов.
    wave -= 0.7 * np.roll(wave, n // 5)
    loss = 0.996 - 0.0000045 * f
    rows = [wave]
    for _ in range(int(d * RATE / n)):
        wave = loss * (0.5 * wave + 0.5 * np.roll(wave, 1))
        rows.append(wave)
    y = np.concatenate(rows)
    # Дробную часть периода исправляет пересчёт шкалы времени.
    y = np.interp(np.arange(int(d * RATE)) * n / period, np.arange(len(y)), y)
    x = np.arange(len(y)) / RATE
    y *= np.minimum(1, (d - x) / 0.15)
    return y / (np.abs(y).max() + 1e-9) * v


def flute(rng, f, d, v):
    x = np.arange(int((d + 0.12) * RATE)) / RATE
    vibrato = 0.005 * np.sin(2 * np.pi * 5.1 * x + rng.uniform(0, 6)) * np.clip((x - 0.25) / 0.4, 0, 1)
    phase = 2 * np.pi * f * np.cumsum(1 + vibrato - 0.012 * np.exp(-x * 30)) / RATE
    y = np.sin(phase) + 0.28 * np.sin(2 * phase) + 0.1 * np.sin(3 * phase) + 0.03 * np.sin(4 * phase)
    breath = tone_filter(rng.uniform(-1, 1, len(x)), f, f * 3) * 0.5
    env = np.minimum(x / 0.07, 1) * np.clip((d + 0.12 - x) / 0.14, 0, 1)
    return (y + breath * (0.3 + np.exp(-x * 14))) * env * v * 0.6


def strings(rng, f, d, v, bright=5.0, attack=0.35, release=0.5):
    x = np.arange(int((d + release) * RATE)) / RATE
    y = np.zeros(len(x))
    for detune in (-0.004, -0.0013, 0.0017, 0.0042):
        wobble = 1 + detune + 0.0018 * np.sin(2 * np.pi * rng.uniform(4.5, 5.6) * x + rng.uniform(0, 6))
        phase = 2 * np.pi * f * np.cumsum(wobble) / RATE + rng.uniform(0, 6)
        for k in range(1, 13):
            if f * k < 9000:
                y += np.sin(k * phase) / k * np.exp(-(k - 1) / bright)
    env = np.minimum(x / attack, 1) ** 1.3 * np.clip((d + release - x) / release, 0, 1)
    return y * env * v * 0.22


def spiccato(rng, f, d, v):
    x = np.arange(int(0.34 * RATE)) / RATE
    y = strings(rng, f, 0.3, v, 7.0, 0.008, 0.1)[: len(x)]
    return y * np.exp(-x * 9) * np.minimum(1, (0.34 - x) / 0.03) * 1.9


def horn(rng, f, d, v):
    x = np.arange(int((d + 0.25) * RATE)) / RATE
    env = np.minimum(x / 0.09, 1) * np.clip((d + 0.25 - x) / 0.3, 0, 1)
    phase = 2 * np.pi * f * np.cumsum(1 + 0.003 * np.sin(2 * np.pi * 4.8 * x) - 0.02 * np.exp(-x * 25)) / RATE
    y = sum(np.sin(k * phase) * np.exp(-(k - 1) * (0.75 - 0.4 * env * v)) for k in range(1, 11))
    return y * env * v * 0.4


def bell(rng, f, d, v):
    x = np.arange(int(4.0 * RATE)) / RATE
    y = sum(a * np.sin(2 * np.pi * f * r * x) * np.exp(-x * k)
            for r, a, k in ((1, 1, 1.1), (2.0, 0.5, 1.7), (3.01, 0.22, 2.8), (4.2, 0.14, 4.5), (6.8, 0.06, 8)))
    return y * np.minimum(x / 0.004, 1) * np.minimum(1, (4.0 - x) / 0.4) * v * 0.5


def drum(rng, f, d, v):
    x = np.arange(int(1.1 * RATE)) / RATE
    body = np.sin(2 * np.pi * np.cumsum(f * (1 + 0.9 * np.exp(-x * 32))) / RATE) * np.exp(-x * 6.5)
    skin = tone_filter(rng.uniform(-1, 1, len(x)), 120, 1300) * np.exp(-x * 45) * 3
    return (body + skin * 0.5) * v


def frame_drum(rng, f, d, v):
    x = np.arange(int(0.4 * RATE)) / RATE
    body = np.sin(2 * np.pi * f * x * (1 + 0.3 * np.exp(-x * 50))) * np.exp(-x * 16)
    slap = tone_filter(rng.uniform(-1, 1, len(x)), 700, 4200) * np.exp(-x * 60) * 2
    return (body * 0.8 + slap * 0.35) * v


def shaker(rng, f, d, v):
    x = np.arange(int(0.12 * RATE)) / RATE
    return tone_filter(rng.uniform(-1, 1, len(x)), 4500, 12000) * np.sin(np.pi * x / 0.12) ** 2 * v * 2


def anvil(rng, f, d, v):
    """Далёкий молот: кузница слышна и в музыке."""
    x = np.arange(int(1.2 * RATE)) / RATE
    return sum(np.sin(2 * np.pi * f * r * x) * np.exp(-x * k) / (1 + i)
               for i, (r, k) in enumerate(((1, 5), (2.47, 8), (4.6, 13)))) * v * 0.5


class Track:
    """Дорожка в долях: копит ноты, потом сводит с реверберацией."""

    def __init__(self, bpm, beats, seed, loop=False, tail=4.0):
        self.beat = 60 / bpm
        self.loop = loop
        self.length = int(beats * self.beat * RATE)
        self.size = self.length if loop else self.length + int(tail * RATE)
        self.dry = np.zeros((self.size, 2))
        self.wet = np.zeros((self.size, 2))
        self.rng = np.random.default_rng(seed)

    def play(self, voice, beat, length, note, v=0.7, pan=0.0, send=0.3, human=0.008, **args):
        f = hz(note) if note < 200 else note
        y = voice(self.rng, f, length * self.beat, v * self.rng.uniform(0.92, 1.05), **args)
        start = int((beat * self.beat + self.rng.uniform(0, human)) * RATE)
        where = np.arange(start, start + len(y))
        if self.loop:
            where %= self.size
        else:
            y, where = y[where < self.size], where[where < self.size]
        stereo = y[:, None] * np.array([np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)])
        # Ноты короче дорожки, поэтому индексы не повторяются.
        self.dry[where] += stereo
        self.wet[where] += stereo * send

    def melody(self, voice, bars, at, shift=0, v=0.7, legato=1.0, stretch=1.0, bar_beats=3, **args):
        for beat, length, note in parse(bars, bar_beats):
            accent = 1.08 if beat % bar_beats == 0 else 0.94
            self.play(voice, at + beat * stretch, length * stretch * legato, note + shift, v * accent, **args)

    def pad(self, names, at, bar=3, v=0.3, shift=0, bright=2.2, **args):
        for i, name in enumerate(names):
            for k, note in enumerate(chord(name)):
                self.play(strings, at + i * bar, bar, note + shift, v, pan=(k - 1) * 0.5, send=0.5,
                          bright=bright, attack=0.6, release=1.0, **args)

    def render(self, name, room=2.2, loudness=0.09):
        n = int(room * RATE)
        x = np.arange(n) / RATE
        out = self.dry.copy()
        size = self.size if self.loop else self.size + n
        for c in range(2):
            impulse = tone_filter(self.rng.normal(size=n), 180, 4200, 2) * np.exp(-x * 6.9 / room)
            impulse[: int(0.012 * RATE)] = 0
            impulse /= np.sqrt((impulse**2).sum())
            # Для петли свёртка круговая: хвост конца звучит в начале.
            wet = np.fft.irfft(np.fft.rfft(self.wet[:, c], size) * np.fft.rfft(impulse, size), size)
            out[:, c] += wet[: self.size]
        out -= out.mean(axis=0)
        if not self.loop:
            fade = int(1.5 * RATE)
            out[-fade:] *= np.linspace(1, 0, fade)[:, None] ** 1.5
        out *= loudness / np.sqrt((out**2).mean())
        # Мягкий ограничитель: тихое не трогает, пики округляет.
        out = np.where(np.abs(out) > 0.6, np.sign(out) * (0.6 + 0.35 * np.tanh((np.abs(out) - 0.6) / 0.35)), out)
        with sf.SoundFile(OUT / f"{name}.ogg", "w", RATE, 2, format="OGG", subtype="VORBIS") as file:
            for i in range(0, len(out), 65536):
                file.write(out[i : i + 65536])
        print(f"{name}: {len(out) / RATE:.1f} с, пик {np.abs(out).max():.2f}")


def arpeggio(t, names, at, v=0.42, pattern=(0, 1, 2, 3, 2, 1), step=0.5, **args):
    for i, name in enumerate(names):
        notes = chord(name)
        notes = [notes[0], notes[1] + 12, notes[2] + 12, notes[0] + 24]
        for k, p in enumerate(pattern):
            beat = at + i * len(pattern) * step + k * step
            t.play(lute, beat, 1.2, notes[p], v * (1.15 if k == 0 else 0.85), pan=-0.35, send=0.25, **args)


def bass(t, names, at, bar=3, v=0.5):
    for i, name in enumerate(names):
        root = chord(name)[0] - 12
        t.play(lute, at + i * bar, bar, root if root > 30 else root + 12, v, pan=0.05, send=0.15)


def forge_day():
    """Утро в кузнице: лютня, потом флейта, ручной барабан и далёкая наковальня."""
    t = Track(104, 44 * 3, 1)
    form = [(4, CHORDS_A[:4]), (12, CHORDS_A), (36, CHORDS_B), (60, CHORDS_A), (84, CHORDS_B), (108, CHORDS_A)]
    arpeggio(t, ["Dm", "C", "Dm", "Am"], 0)
    for at, names in form[1:]:
        arpeggio(t, names, at, 0.36)
        bass(t, names, at)
    t.melody(lute, THEME_A, 12, 12, 0.62, pan=0.25)
    t.melody(flute, THEME_B, 36, 0, 0.5, 0.95, pan=0.2, send=0.45)
    t.melody(flute, THEME_A, 60, 12, 0.45, 0.95, pan=0.2, send=0.45)
    t.melody(lute, THEME_B, 84, 0, 0.62, pan=0.25)
    t.melody(flute, THEME_B, 84, 0, 0.36, 0.95, pan=-0.2, send=0.5)
    t.melody(lute, THEME_A, 108, 12, 0.55, pan=0.25)
    t.pad(CHORDS_B, 84, v=0.16)
    t.pad(CHORDS_A, 108, v=0.14)
    for bar in range(12, 36):
        t.play(frame_drum, bar * 3, 1, 298.0, 0.34, pan=-0.1)
        t.play(frame_drum, bar * 3 + 2, 1, 330.0, 0.18, pan=0.1)
        if bar % 2:
            t.play(frame_drum, bar * 3 + 2.5, 1, 330.0, 0.13, pan=0.1)
    for bar in range(20, 44, 4):
        t.play(anvil, bar * 3 + 1, 1, 1174.7, 0.10, pan=0.6, send=1.2)
        t.play(anvil, bar * 3 + 2, 1, 1174.7, 0.06, pan=0.6, send=1.2)
    t.play(lute, 132, 4, midi("D3"), 0.6)
    t.play(lute, 132.1, 4, midi("A3"), 0.5)
    t.play(lute, 132.2, 4, midi("D4"), 0.5)
    t.render("forge_day")


def forge_work():
    """Бодрая плясовая на той же теме: работа спорится, деревня живёт."""
    t = Track(138, 48 * 3, 2)
    jig = [
        "D5:.5 E5:.5 F5:.5 A5:.5 F5:.5 D5:.5", "C5:.5 E5:.5 G5:.5 E5:.5 C5:1",
        "D5:.5 E5:.5 F5:.5 G5:.5 A5:.5 F5:.5", "E5:.5 C5:.5 A4:.5 B4:.5 C5:1",
        "F5:1 A5:.5 G5:.5 F5:1", "E5:.5 G5:.5 E5:.5 C5:.5 G4:1",
        "A4:.5 C5:.5 E5:.5 D5:.5 C5:.5 E5:.5", "D5:2 A4:1",
    ]
    order = [("i", CHORDS_A), ("a", CHORDS_A), ("b", CHORDS_B), ("j", CHORDS_A), ("b", CHORDS_B), ("j", CHORDS_A)]
    for section, (kind, names) in enumerate(order):
        at = section * 24
        arpeggio(t, names, at, 0.34, (0, 2, 1, 3, 1, 2))
        if section:
            bass(t, names, at, v=0.48)
        if kind == "a":
            t.melody(lute, THEME_A, at, 12, 0.6, pan=0.25)
        elif kind == "b":
            t.melody(flute, THEME_B, at, 12 if section > 3 else 0, 0.42, 0.9, pan=0.2, send=0.4)
        elif kind == "j":
            t.melody(lute, jig, at, 0, 0.56, pan=0.25)
            if section > 3:
                t.melody(flute, jig, at, 0, 0.32, 0.85, pan=-0.2, send=0.4)
        if section:
            for bar in range(8):
                for beat, f, v in ((0, 290.0, 0.36), (1, 340.0, 0.14), (1.5, 340.0, 0.2), (2.5, 340.0, 0.16)):
                    t.play(frame_drum, at + bar * 3 + beat, 1, f, v, pan=-0.1)
                if section > 1:
                    for k in range(6):
                        t.play(shaker, at + bar * 3 + k / 2, 1, 440, 0.07 if k % 3 else 0.12, pan=0.4)
    for k, name in enumerate(("D3", "A3", "D4", "F4")):
        t.play(lute, 144 + k * 0.08, 4, midi(name), 0.55)
    t.render("forge_work")


def evening():
    """Тревожный вечер: тема внизу у струнных, редкий барабан, холодный верх."""
    t = Track(72, 24 * 3, 3)
    names = ["Dm", "Bb", "Gm", "A", "Dm", "Bb", "Gm", "A"]
    t.pad(names, 0, v=0.26, bright=1.8)
    dark = [bar.replace("B4", "Bb4") for bar in THEME_A]
    t.melody(strings, dark, 24, -12, 0.75, 0.98, pan=0.15, send=0.5, attack=0.12, bright=4.0)
    t.pad(CHORDS_A, 24, v=0.2, bright=1.6)
    t.melody(strings, ["D4:3", "D4:2 F4:1", "G4:2 F4:1", "E4:3", "A4:3", "Bb4:2 A4:1", "G4:1.5 F4:.5 E4:1", "D4:3"],
             48, 0, 0.6, 0.98, pan=-0.15, send=0.6, attack=0.15, bright=3.5)
    t.pad(["Dm", "Bb", "Gm", "A", "Dm", "Gm", "A", "Dm"], 48, v=0.22, bright=1.8)
    for bar in range(4, 24):
        t.play(low_drum(58), bar * 3, 1, 60, 0.4, send=0.6)
        if bar % 2:
            t.play(low_drum(58), bar * 3 + 2.5, 1, 60, 0.22, send=0.6)
    for beat, note in ((10, "A5"), (22, "E5"), (34, "F5"), (46, "E5"), (58, "Bb5"), (70, "A5")):
        t.play(bell, beat, 3, midi(note), 0.1, pan=0.5, send=1.0)
    t.render("evening", 3.0)


def night():
    """Ночь: одинокая лютня вспоминает тему, под ней почти тишина."""
    t = Track(66, 26 * 3, 4)
    for i, name in enumerate(["Dm", "Dm"] + CHORDS_A + CHORDS_B + CHORDS_A):
        low = chord(name)
        t.play(lute, i * 3, 3, low[0], 0.36, pan=-0.2, send=0.5)
        t.play(lute, i * 3 + 1.5, 2, low[2], 0.22, pan=-0.2, send=0.5)
    t.melody(lute, THEME_A, 6, 0, 0.46, pan=0.2, send=0.6, human=0.03)
    t.melody(lute, THEME_B, 30, 0, 0.42, pan=0.2, send=0.6, human=0.03)
    t.melody(flute, THEME_A, 54, 0, 0.28, 0.95, pan=0.1, send=0.9)
    t.pad(CHORDS_B, 30, v=0.13, bright=1.4)
    t.pad(CHORDS_A, 54, v=0.15, bright=1.4)
    for beat, note in ((3, "D6"), (28, "A5"), (52, "D6"), (76, "A5")):
        t.play(bell, beat, 3, midi(note), 0.09, pan=0.5, send=1.0)
    t.render("night", 3.2, 0.065)


def low_drum(size):
    return lambda rng, f, d, v: drum(rng, size, d, v)


def siege():
    """Осада: военные барабаны, гул струнных и рог с обрывком темы. Петля."""
    t = Track(84, 24 * 4, 5, loop=True)
    names = ["Dm", "Dm", "Bb", "Gm", "Dm", "Bb", "Gm", "A"]
    for bar in range(24):
        at = bar * 4
        for beat, v in ((0, 0.75), (1.5, 0.4), (2, 0.6), (3, 0.35), (3.5, 0.45)):
            t.play(low_drum(52), at + beat, 1, 60, v, pan=-0.15, send=0.55)
        if bar % 4 == 3:
            for k in range(4):
                t.play(low_drum(84), at + 3 + k / 4, 1, 60, 0.25 + 0.1 * k, pan=0.3, send=0.5)
        root = chord(names[bar % 8])[0]
        for k in range(8):
            step = (0, 0, 12, 0, 0, 7, 0, 12)[k]
            if names[bar % 8] != "Dm" and step == 7:
                step = 0
            t.play(spiccato, at + k / 2, 0.5, root + step, 0.62 if k % 4 == 0 else 0.42, pan=0.2, send=0.35)
    t.pad(names, 32, 4, 0.2)
    t.pad(names, 64, 4, 0.26)
    call = ["D4:1 F4:1 A4:2", "G4:1.5 F4:.5 D4:2", "-:4", "-:4", "D4:1 F4:1 A4:2", "Bb4:1.5 A4:.5 F4:2", "G4:2 F4:1 D4:1", "E4:4"]
    t.melody(horn, call, 32, -12, 0.6, 0.95, bar_beats=4, pan=-0.3, send=0.7)
    t.melody(horn, call, 64, -12, 0.62, 0.95, bar_beats=4, pan=-0.3, send=0.7)
    t.melody(strings, call, 64, 12, 0.4, 0.98, bar_beats=4, pan=0.3, send=0.6, attack=0.1)
    t.render("siege", 2.6, 0.095)


def battle():
    """Вылазка: быстрые струнные, барабаны, тема в полный голос. Петля."""
    t = Track(148, 40 * 4, 6, loop=True)
    names = ["Dm", "Dm", "C", "C", "Bb", "Bb", "A", "A"]
    theme_names = ["Dm", "C", "Dm", "Am", "F", "C", "Am", "Dm"]
    hero = ["D4:1.5 F4:1.5 A4:1", "G4:2 E4:1 C4:1", "D4:1.5 F4:1.5 G4:1", "A4:4",
            "C5:2 A4:1 F4:1", "G4:1.5 A4:.5 G4:1 E4:1", "F4:1.5 E4:1.5 C4:1", "D4:4"]
    answer = ["A4:1.5 C5:1.5 D5:1", "E5:2 D5:1 C5:1", "A4:1.5 D5:1.5 F5:1", "E5:4",
              "F5:2 E5:1 C5:1", "E5:1.5 D5:.5 C5:1 G4:1", "A4:1.5 C5:1.5 E5:1", "D5:4"]
    for section in range(5):
        at = section * 32
        chords = names if section in (0, 3) else theme_names
        for bar, name in enumerate(chords):
            low = chord(name)
            line = (0, 0, 12, 0, 1, 0, 12, 2) if section % 2 else (0, 0, 0, 12, 0, 0, 1, 2)
            for k, step in enumerate(line):
                note = low[0] + step if step in (0, 12) else low[step]
                t.play(spiccato, at + bar * 4 + k / 2, 0.5, note, 0.7 if k % 3 == 0 else 0.48, pan=0.25, send=0.25)
                if section > 1:
                    t.play(spiccato, at + bar * 4 + k / 2, 0.5, note + 12, 0.28, pan=-0.35, send=0.3)
            for beat, v in ((0, 0.8), (1.5, 0.55), (3, 0.6)):
                t.play(low_drum(60), at + bar * 4 + beat, 1, 60, v, pan=-0.1, send=0.35)
            for beat in (1, 2, 2.5, 3.5):
                t.play(low_drum(120), at + bar * 4 + beat, 1, 60, 0.2, pan=0.35, send=0.3)
            for k in range(8):
                t.play(shaker, at + bar * 4 + k / 2, 1, 440, 0.13 if k % 2 else 0.07, pan=0.5)
        for k in range(8):
            t.play(low_drum(95), at + 30 + k / 4, 1, 60, 0.2 + 0.06 * k, pan=0.2, send=0.4)
    t.melody(horn, hero, 32, 0, 0.55, 0.95, bar_beats=4, pan=-0.3, send=0.5)
    t.melody(horn, hero, 64, 0, 0.58, 0.95, bar_beats=4, pan=-0.3, send=0.5)
    t.melody(strings, answer, 64, 0, 0.55, 0.98, bar_beats=4, pan=0.3, send=0.5, attack=0.06)
    t.melody(horn, answer, 128, -12, 0.6, 0.95, bar_beats=4, pan=-0.3, send=0.5)
    t.melody(strings, answer, 128, 0, 0.6, 0.98, bar_beats=4, pan=0.3, send=0.5, attack=0.06)
    t.pad(names, 96, 4, 0.26, bright=3.0)
    t.pad(theme_names, 128, 4, 0.22, bright=3.0)
    t.render("battle", 1.8, 0.105)


def star():
    """Звездопад: тема на колокольчиках в светлом ладу над тёплыми струнными."""
    t = Track(63, 28 * 3, 7)
    lydian = ["F", "C", "G", "Am", "F", "C", "G", "F"]
    t.pad(["F", "C"] + lydian + lydian + lydian + ["F", "C"], 0, v=0.24, bright=1.8)
    # Тема терцией выше: те же шаги, но от фа — мажор вместо минора.
    bright = ["F4:1 A4:1 C5:1", "B4:1.5 G4:.5 E4:1", "D4:1 G4:1 B4:1", "C5:3",
              "E5:1.5 C5:.5 A4:1", "G4:1 C5:.5 B4:.5 G4:1", "A4:1 G4:1 B4:1", "C5:3"]
    t.melody(bell, bright, 6, 12, 0.5, pan=0.15, send=0.9)
    t.melody(flute, bright, 30, 0, 0.36, 0.95, pan=-0.2, send=0.9)
    t.melody(bell, bright, 54, 12, 0.45, pan=0.15, send=0.9)
    t.melody(strings, bright, 54, 0, 0.42, 0.98, pan=-0.1, send=0.8, attack=0.2, bright=3.0)
    for i, name in enumerate(lydian * 3):
        for k, note in enumerate(chord(name)):
            t.play(lute, 6 + i * 3 + k * 0.5 + 0.5, 2, note + 12, 0.24, pan=-0.4 + 0.3 * k, send=0.6)
    for beat in range(4, 80, 5):
        t.play(bell, beat + 0.5, 2, midi(str(t.rng.choice(["C7", "E7", "G6", "B6", "A6"]))), 0.05,
               pan=t.rng.uniform(-0.8, 0.8), send=1.2)
    t.render("star", 3.8, 0.075)


def menu():
    """Главное меню: тема не спеша, от одинокой лютни к струнным и рогу. Петля."""
    t = Track(76, 32 * 3, 8, loop=True)
    for at, names in ((0, CHORDS_A), (24, CHORDS_A), (48, CHORDS_B), (72, CHORDS_A)):
        arpeggio(t, names, at, 0.3)
        bass(t, names, at, v=0.36)
        t.pad(names, at, v=0.13 if at == 0 else 0.2, bright=1.7)
    t.melody(lute, THEME_A, 0, 12, 0.5, pan=0.2, send=0.5, human=0.02)
    t.melody(flute, THEME_A, 24, 0, 0.42, 0.95, pan=0.2, send=0.7)
    t.melody(strings, THEME_B, 48, 0, 0.55, 0.98, pan=0.15, send=0.6, attack=0.14, bright=3.6)
    t.melody(horn, THEME_B, 48, -12, 0.36, 0.95, pan=-0.3, send=0.8)
    t.melody(strings, THEME_A, 72, 0, 0.42, 0.98, pan=-0.15, send=0.6, attack=0.16, bright=3.0)
    t.melody(lute, THEME_A, 72, 12, 0.4, pan=0.25, send=0.5, human=0.02)
    for bar in range(16, 32, 2):
        t.play(low_drum(56), bar * 3, 1, 60, 0.3, send=0.7)
    for bar in range(1, 32, 4):
        t.play(anvil, bar * 3 + 1, 1, 1174.7, 0.07, pan=0.6, send=1.3)
        t.play(anvil, bar * 3 + 2, 1, 1174.7, 0.045, pan=0.6, send=1.3)
    for beat, note in ((22, "A5"), (46, "D6"), (70, "A5"), (94, "D6")):
        t.play(bell, beat, 3, midi(note), 0.1, pan=-0.4, send=1.0)
    t.render("menu", 2.8, 0.08)


TRACKS = {f.__name__: f for f in (forge_day, forge_work, evening, night, siege, battle, star, menu)}

if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for track in sys.argv[1:] or TRACKS:
        TRACKS[track]()
