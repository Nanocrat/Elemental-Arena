"""Original music for the game: a menu theme and a layered battle track, played by synthesised instruments.

Both pieces share one five-note motif (D - Eb - D - A - Bb) in a Japanese in-scale (D Eb G A Bb, C in passing).
Every part is written onto a circle of exactly one loop length, reverb included, so the files repeat with no seam.
The battle track comes as two files of identical length: the base, and an intensity layer to fade in on top.
"""
import os

import numpy as np

from scipy.signal import lfilter

from synth_core import (SR, band_noise, click, curve, db, decay, filt, fold, k_weight, limit, modes, moving_noise, room,
                        saturate, secs, thump, times, write_ogg, write_wav)
from synth_sfx import gong

NAMES = {"C": 0, "Db": 1, "D": 2, "Eb": 3, "E": 4, "F": 5, "Gb": 6, "G": 7, "Ab": 8, "A": 9, "Bb": 10, "B": 11}


def hz(note):
    """'Eb4' -> frequency."""
    return 440.0 * 2 ** ((NAMES[note[:-1]] + 12 * (int(note[-1]) + 1) - 69) / 12)


class Song:
    """One loop: a stereo circle of samples plus a reverb send."""

    def __init__(self, bpm, bars, seed):
        self.beat = 60.0 / bpm
        self.n = secs(self.beat * 4 * bars)
        self.rng = np.random.default_rng(seed)
        self.dry = np.zeros((self.n, 2))
        self.send = np.zeros((self.n, 2))

    def add(self, sound, bar, step, gain=1.0, pan=0.0, wet=0.2, loose=0.004):
        """Places a sound at a bar and 16th step, a few ms off the grid like a player would be."""
        at = (bar * 4 + step / 4) * self.beat + self.rng.normal(0, loose / 2)
        index = (secs(at) + np.arange(len(sound))) % self.n
        angle = (np.clip(pan, -1, 1) + 1) * np.pi / 4
        for side, level in enumerate((np.cos(angle), np.sin(angle))):
            np.add.at(self.dry[:, side], index, sound * gain * level)
            np.add.at(self.send[:, side], index, sound * gain * level * wet)

    def mix(self, hall_seconds, brightness):
        """Adds the hall (a different one per side, for width) and removes rumble, all on the circle."""
        f = np.fft.rfftfreq(self.n, 1 / SR)
        cut = f ** 4 / (f ** 4 + 30.0 ** 4)
        out = []
        for side in range(2):
            ir = fold(room(hall_seconds, self.rng, brightness, 0.018), self.n)
            f_send = np.fft.rfft(self.send[:, side]) * (f ** 2 / (f ** 2 + 150.0 ** 2))   # keep the lows dry and firm
            out.append(np.fft.irfft((np.fft.rfft(self.dry[:, side]) + f_send * np.fft.rfft(ir)) * cut, self.n))
        return np.stack(out, axis=1)


# ------------------------------------------------------------ instruments

def string(freq, seconds, rng, ring=2.5, bright=0.5, pluck=0.13, snap=0.0):
    """Plucked string (Karplus-Strong). ring = seconds to fade by 60 dB, bright 0-1, pluck = where it is struck."""
    n = secs(seconds)
    period = SR / freq
    smooth = 0.5 - 0.42 * bright
    whole = int(period - smooth)
    frac = period - smooth - whole
    source = np.zeros(n)
    m = int(period) + 1
    burst = rng.uniform(-1, 1, m)
    source[:m] = burst - burst.mean()
    source = lfilter([1 - bright * 0.1, 0], [1, -(0.75 - 0.7 * bright)], source)
    comb = max(1, int(period * pluck))
    source[comb:] -= source[:-comb].copy()
    loss = 10 ** (-3 * period / SR / ring)
    taps = loss * np.convolve([1 - smooth, smooth], [1 - frac, frac])
    a = np.zeros(whole + 3)
    a[0] = 1.0
    a[whole:whole + 3] -= taps
    x = lfilter([1.0], a, source)
    x /= np.abs(x).max() + 1e-9
    if snap > 0.0:
        x[:secs(0.02)] += snap * click(secs(0.02), rng, 900, 6000, 0.003) * 0.35
    m = n // 4
    x[-m:] *= np.cos(np.linspace(0, np.pi / 2, m)) ** 2
    return x


def bend(x, points):
    """Changes pitch over time: (seconds, semitones) points, as a player pressing the string."""
    t = times(len(x))
    px, py = zip(*points)
    speed = 2 ** (np.interp(t, px, py) / 12)
    return np.interp(np.cumsum(speed) - speed[0], np.arange(len(x)), x, right=0.0)


def koto(note, rng, seconds=2.6, press=0.0):
    x = string(hz(note), seconds, rng, 2.8, 0.62, rng.uniform(0.1, 0.16), 0.5)
    x = x + 0.25 * filt(x, "bandpass", [280, 520]) + 0.2 * filt(x, "bandpass", [900, 1500])
    if press:
        x = bend(x, [(0, 0), (0.22, 0), (0.34, press), (0.6, press), (0.8, 0)])
    return x


def shamisen(note, rng, seconds=0.9, press=0.0):
    """Short, dry and buzzing, with the plectrum striking the skin."""
    x = string(hz(note), seconds, rng, 0.75, 0.8, 0.07, 0.0)
    x = np.tanh(2.2 * x) * 0.6 + 0.4 * filt(x, "bandpass", [700, 2600])
    n = secs(0.12)
    x[:n] += 0.55 * modes(n, [(330, 1.0, 0.018), (560, 0.7, 0.012), (930, 0.5, 0.008)], rng, 0.03) + 0.4 * click(n, rng, 1200, 7000, 0.003)
    return bend(x, [(0, press), (0.09, press), (0.15, 0)]) if press else x


def flute(note, seconds, rng, scoop=-0.8, fall=0.0):
    """Shakuhachi-like: breath first, a scoop up to pitch, vibrato that arrives late."""
    n = secs(seconds)
    t = times(n)
    base = hz(note)
    vib = 0.22 * np.clip((t - 0.35) / 0.6, 0, 1) * np.sin(2 * np.pi * (4.6 * t + 0.25 * np.sin(1.3 * t)))
    slide = scoop * np.exp(-t / 0.07) + fall * np.clip((t - seconds * 0.75) / (seconds * 0.25), 0, 1) ** 2
    freq = base * 2 ** ((vib + slide) / 12)
    phase = 2 * np.pi * np.cumsum(freq) / SR
    shape = curve(n, [(0, 0), (min(0.09 / seconds, 0.3), 1.0), (0.6, 0.85), (1, 0)])
    x = np.sin(phase) + shape * (0.34 * np.sin(2 * phase + 0.4) + 0.16 * np.sin(3 * phase) + 0.05 * np.sin(4 * phase))
    breath = moving_noise(n, rng, freq, 0.22) * 0.16 + band_noise(n, rng, 1500, 6000) * 0.035
    chiff = band_noise(n, rng, base, base * 5) * np.exp(-t / 0.035) * 0.22
    return (x * (1 + 0.12 * np.sin(2 * np.pi * 4.6 * t) * np.clip(t - 0.5, 0, 1)) + breath) * shape * 0.6 + chiff * curve(n, [(0, 0), (0.02, 1), (1, 1)])


def bowed(notes, seconds, rng, cutoff=900.0, attack=0.25, release=0.3):
    """Low string section: several slightly detuned bows per note."""
    n = secs(seconds)
    t = times(n)
    out = np.zeros(n)
    for note in notes:
        base = hz(note)
        for _ in range(4):
            drift = 1 + rng.uniform(-0.003, 0.003) + 0.0012 * np.sin(2 * np.pi * rng.uniform(4.5, 5.8) * t + rng.uniform(0, 6))
            phase = 2 * np.pi * np.cumsum(base * drift) / SR + rng.uniform(0, 6)
            for k in range(1, int(min(24, 4000 / base)) + 1):
                out += np.sin(k * phase) / k / (1 + (k * base / cutoff) ** 3)
    out += 0.05 * band_noise(n, rng, 800, 3000) * out.std()
    a, r = secs(attack), secs(release)
    shape = np.ones(n)
    shape[:a] = np.sin(np.linspace(0, np.pi / 2, a)) ** 2
    shape[-r:] *= np.cos(np.linspace(0, np.pi / 2, r)) ** 2
    return out * shape / (4 * len(notes)) ** 0.7


def odaiko(rng, tune=1.0, tau=0.38):
    """Great drum: driven falling skin tone, inharmonic skin modes and the slap of the stick."""
    n = secs(1.5)
    x = thump(n, 118 * tune, 61 * tune, 0.028, tau, 0.001, 1.7) * 1.2
    x += modes(n, [(97 * tune, 0.5, 0.14), (131 * tune, 0.36, 0.1), (178 * tune, 0.25, 0.07), (247 * tune, 0.15, 0.05)], rng, 0.015)
    x[:secs(0.05)] += 0.9 * click(secs(0.05), rng, 350, 3800, rng.uniform(0.006, 0.009))
    return x


def taiko(rng, tune=1.0):
    """Mid drum."""
    n = secs(0.6)
    x = thump(n, 230 * tune, 128 * tune, 0.018, 0.13, 0.0008, 1.4)
    x += modes(n, [(204 * tune, 0.5, 0.07), (275 * tune, 0.35, 0.05), (366 * tune, 0.25, 0.035)], rng, 0.02)
    x[:secs(0.03)] += 0.8 * click(secs(0.03), rng, 600, 5000, 0.004)
    return x


def shime(rng, tune=1.0):
    """Small, high, tightly roped drum."""
    n = secs(0.22)
    x = modes(n, [(415 * tune, 1.0, 0.04), (660 * tune, 0.6, 0.026), (905 * tune, 0.45, 0.018), (1210 * tune, 0.3, 0.012)], rng, 0.015)
    return x + 0.7 * click(n, rng, 1500, 8000, 0.007)


def rim(rng, tune=1.0):
    """Stick on the drum's wooden edge."""
    n = secs(0.12)
    return modes(n, [(870 * tune, 1.0, 0.014), (1420 * tune, 0.7, 0.01), (2350 * tune, 0.4, 0.006)], rng, 0.03) + 0.35 * click(n, rng, 2000, 9000, 0.002)


def chappa(rng, open_tau=0.35):
    """Hand cymbals."""
    n = secs(open_tau * 4)
    x = np.zeros(n)
    t = times(n)
    for _ in range(22):
        x += np.sin(2 * np.pi * rng.uniform(2400, 9500) * t + rng.uniform(0, 6)) * np.exp(-t / (open_tau * rng.uniform(0.4, 1.0)))
    return x / 9 * decay(n, 0.002, open_tau * 2) + 0.35 * band_noise(n, rng, 4000, 13000) * decay(n, 0.001, open_tau * 0.5)


def swell(rng, seconds, low, high):
    """Air rushing in towards a downbeat."""
    n = secs(seconds)
    return band_noise(n, rng, low, high) * np.linspace(0, 1, n) ** 3 * np.minimum(1, (n - np.arange(n)) / secs(0.02))


def line(song, play, start, notes, gain, pan, wet, loose=0.006):
    """Writes a melody: (bar, step, note, extra keyword arguments) relative to `start`."""
    for bar, step, note, options in notes:
        song.add(play(note, song.rng, **options), start + bar, step, gain * song.rng.uniform(0.88, 1.08), pan, wet, loose)


# ------------------------------------------------------------ menu theme

def menu():
    """24 bars at 80 bpm (72 s): koto alone, the flute's theme, then both over slow drums."""
    song = Song(80, 24, 101)
    rng = song.rng

    def blow(note, rng, long, **options):
        return flute(note, long * song.beat, rng, **options)

    # Ground: low open strings that breathe with the phrases.
    for bar, notes in enumerate((("D2", "A2"), ("D2", "A2"), ("Eb2", "Bb2"), ("D2", "A2"), ("G2", "D3"), ("G2", "Bb2"), ("Eb2", "Bb2"), ("D2", "A2"),
                                 ("D2", "A2", "D3"), ("Bb2", "D3"), ("G2", "D3"), ("D2", "A2"))):
        song.add(bowed(notes, song.beat * 8.8, rng, 520, 1.6, 2.0), bar * 2, 0, 0.14, 0.0, 0.35)

    # Koto: the motif stated plainly, answered higher.
    first = [(0, 0, "D4", {}), (0, 6, "Eb4", {}), (0, 8, "D4", {}), (1, 0, "A3", {"press": 1.0}), (1, 8, "D3", {}),
             (2, 0, "D4", {}), (2, 6, "Eb4", {}), (2, 8, "G4", {}), (3, 0, "A4", {"press": 1.0}), (3, 10, "G4", {}), (3, 12, "Eb4", {}),
             (4, 0, "G3", {}), (4, 0, "Eb4", {}), (4, 6, "D4", {}), (4, 12, "Bb3", {}), (5, 0, "A3", {"press": 1.0}), (5, 8, "Bb3", {}), (5, 12, "Eb4", {}),
             (6, 0, "D4", {}), (6, 0, "D3", {}), (7, 0, "A3", {}), (7, 2, "Bb3", {}), (7, 4, "D4", {}), (7, 6, "Eb4", {}), (7, 8, "G4", {}), (7, 10, "A4", {}), (7, 12, "Bb4", {}), (7, 14, "D5", {})]
    line(song, koto, 0, first, 0.72, -0.25, 0.4)
    # Under the flute the koto turns to a quiet rocking figure.
    for bar, notes in enumerate((("D3", "A3", "D4", "Eb4"), ("D3", "A3", "Bb3", "D4"), ("G3", "D4", "G4", "A4"), ("G3", "Bb3", "D4", "Eb4"),
                                 ("Eb3", "Bb3", "Eb4", "G4"), ("Eb3", "Bb3", "D4", "Eb4"), ("D3", "A3", "D4", "G4"), ("D3", "A3", "Eb4", "D4"))):
        for repeat in (8, 16):
            for step, index in ((0, 0), (3, 1), (6, 2), (8, 3), (11, 2), (14, 1)):
                song.add(koto(notes[index], rng, 2.2), repeat + bar, step, 0.44 * rng.uniform(0.75, 1.1), -0.3 + 0.1 * index, 0.35, 0.012)

    # Flute theme: the motif opened out into one long arch.
    theme = [(0, 0, "D4", {"long": 1.6}), (0, 6, "Eb4", {"long": 0.7}), (0, 8, "D4", {"long": 1.9}), (1, 0, "A4", {"long": 3.6, "fall": -0.6}),
             (2, 0, "Bb4", {"long": 1.6}), (2, 6, "A4", {"long": 0.8}), (2, 8, "G4", {"long": 1.9}), (3, 0, "A4", {"long": 1.9}), (3, 8, "D4", {"long": 1.8}),
             (4, 0, "Eb4", {"long": 2.6}), (4, 10, "G4", {"long": 1.6}), (5, 0, "A4", {"long": 1.6}), (5, 6, "G4", {"long": 0.8}), (5, 8, "Eb4", {"long": 1.9}),
             (6, 0, "D4", {"long": 5.4, "fall": -1.0})]
    line(song, blow, 8, theme, 0.3, 0.18, 0.55, 0.012)
    high = [(0, 0, "D5", {"long": 1.6}), (0, 6, "Eb5", {"long": 0.7}), (0, 8, "D5", {"long": 1.9}), (1, 0, "A4", {"long": 1.9}), (1, 8, "Bb4", {"long": 1.9}),
            (2, 0, "D5", {"long": 2.8}), (2, 12, "C5", {"long": 1.0}), (3, 0, "Bb4", {"long": 1.6}), (3, 6, "A4", {"long": 2.4}),
            (4, 0, "G4", {"long": 1.6}), (4, 6, "A4", {"long": 0.8}), (4, 8, "Bb4", {"long": 1.9}), (5, 0, "A4", {"long": 1.6}), (5, 6, "G4", {"long": 0.8}), (5, 8, "Eb4", {"long": 1.9}),
            (6, 0, "D4", {"long": 5.0, "fall": -1.0})]
    line(song, blow, 16, high, 0.27, 0.18, 0.55, 0.012)

    # Drums: single strokes at first, a slow procession in the last third.
    for bar in (0, 4, 8, 10, 12, 14):
        song.add(odaiko(rng, 0.9, 0.55), bar, 0, 0.3, 0.0, 0.5)
    song.add(rim(rng), 3, 14, 0.3, 0.4, 0.6)
    song.add(rim(rng), 7, 14, 0.3, 0.4, 0.6)
    for bar in range(16, 23):
        for step, gain in ((0, 0.32), (6, 0.13), (8, 0.21), (14, 0.11)):
            song.add(odaiko(rng, 0.9 if step == 0 else 1.08, 0.45), bar, step, gain, -0.1 if step % 8 else 0.0, 0.4)
        for step, gain in ((4, 0.24), (12, 0.3), (13, 0.12), (15, 0.17)):
            song.add(rim(rng), bar, step, gain, 0.35, 0.5)
    for bar in (0, 8, 16):
        song.add(gong(secs(6), rng, hz("D3"), 0.8) * decay(secs(6), 0.004, 3.0), bar, 0, 0.3, 0.1, 0.6)
    song.add(swell(rng, song.beat * 4, 1500, 7000), 15, 0, 0.035, 0.0, 0.4)
    return song.mix(2.2, 3800)


# ------------------------------------------------------------ battle track

BATTLE_BPM, BATTLE_BARS = 144, 32
# One chord per two bars, the same path under both layers.
ROOTS = ["D", "D", "Eb", "D", "D", "G", "Eb", "D", "D", "Bb", "G", "D", "G", "Eb", "Bb", "D"]
FIFTH = {"D": "A", "Eb": "Bb", "G": "D", "Bb": "D"}


def battle_base():
    """32 bars at 144 bpm (53 s): drums and a shamisen riff, the koto's theme in the middle."""
    song = Song(BATTLE_BPM, BATTLE_BARS, 202)
    rng = song.rng
    for bar in range(BATTLE_BARS):
        part = bar // 8
        root = ROOTS[bar // 2]
        last = bar % 8 == 7
        # Great drum: 3+3+4+3+3, thinned when the theme plays.
        for step, gain in ((0, 0.36), (3, 0.16), (6, 0.24), (10, 0.21), (13, 0.15)):
            if part == 2 and step in (3, 13):
                continue
            song.add(odaiko(rng, 1.0 if step in (0, 10) else 1.1, 0.26), bar, step, gain * rng.uniform(0.92, 1.05), 0.0, 0.18, 0.003)
        for step, gain in ((4, 0.21), (12, 0.25), (15, 0.11)):
            song.add(taiko(rng), bar, step, gain, -0.35, 0.22, 0.004)
        for step in range(0, 16, 2):
            song.add(shime(rng), bar, step, (0.21 if step % 4 else 0.11) * rng.uniform(0.8, 1.15), 0.38, 0.18, 0.004)
        for step in ((7, 11) if bar % 2 else (7,)):
            song.add(rim(rng), bar, step, 0.28, 0.55, 0.25, 0.004)
        if last:   # turn into the next part
            for step, tune in ((8, 1.25), (9, 1.25), (10, 1.12), (11, 1.12), (12, 1.0), (13, 1.0), (14, 0.88), (15, 0.88)):
                song.add(taiko(rng, tune), bar, step, 0.15 + 0.018 * (step - 8), (12 - step) * 0.12, 0.25, 0.003)
        # Bass: plucked low string on the drum's accents.
        for step, note in ((0, root), (6, root), (10, FIFTH[root]), (13, root)):
            octave = "1" if note == "Bb" else "2"
            pluck = string(hz(note + octave), 0.8, rng, 1.1, 0.35, 0.2)
            song.add(np.tanh(1.8 * pluck) * 0.6, bar, step, 0.72 if step == 0 else 0.5, 0.0, 0.08, 0.003)
        # Shamisen riff, following the chord; it rests under the theme's long notes.
        riffs = {"D": ("D4", "Eb4", "D4", "A3", "Bb3"), "Eb": ("Eb4", "G4", "Eb4", "Bb3", "D4"),
                 "G": ("G4", "A4", "G4", "D4", "Eb4"), "Bb": ("Bb3", "D4", "Bb3", "G3", "A3")}[root]
        steps = (0, 3, 6, 10, 13) if part != 2 else (6, 13)
        for index, step in enumerate(steps):
            note = riffs[index] if part != 2 else riffs[(2, 4)[index]]
            song.add(shamisen(note, rng, press=-1.0 if step == 3 and bar % 4 == 2 else 0.0), bar, step, 0.5, -0.22, 0.16, 0.004)
        if part in (1, 3):   # sixteenth pick-ups make the second pass busier
            for step, note in ((1, riffs[0]), (8, riffs[3]), (14, riffs[2]), (15, riffs[1])):
                song.add(shamisen(note, rng), bar, step, 0.32, -0.22, 0.16, 0.004)
    # Koto answers in part two.
    line(song, koto, 8, [(1, 8, "A4", {}), (1, 10, "Bb4", {}), (1, 12, "D5", {}), (3, 8, "D5", {}), (3, 10, "Bb4", {}), (3, 12, "A4", {}), (3, 14, "G4", {}),
                         (5, 8, "Eb5", {}), (5, 11, "D5", {}), (5, 14, "Bb4", {}), (6, 0, "A4", {"press": 1.0})], 0.62, 0.3, 0.35)
    # The menu theme, at battle speed, on koto in octaves.
    theme = [(0, 0, "D4"), (0, 12, "Eb4"), (1, 0, "D4"), (1, 6, "A4"), (2, 0, "Bb4"), (2, 12, "A4"), (3, 0, "G4"), (3, 6, "A4"),
             (4, 0, "Bb4"), (4, 6, "D5"), (4, 12, "Bb4"), (5, 0, "A4"), (5, 6, "G4"), (5, 12, "Eb4"), (6, 0, "D4"), (6, 6, "Eb4"), (6, 12, "G4"), (7, 0, "A4")]
    for bar, step, note in theme:
        for name, gain in ((note, 0.85), (note[:-1] + str(int(note[-1]) + 1), 0.45)):
            song.add(koto(name, rng, 1.8), 16 + bar, step, gain, 0.12, 0.35, 0.006)
    for bar in (0, 16):
        song.add(gong(secs(4), rng, hz("D3")) * decay(secs(4), 0.004, 1.8), bar, 0, 0.32, 0.0, 0.4)
    return song.mix(1.1, 4200)


def battle_intensity():
    """The layer for a last round: running drums, driving low strings, cymbals and a high flute call."""
    song = Song(BATTLE_BPM, BATTLE_BARS, 303)
    rng = song.rng
    for bar in range(BATTLE_BARS):
        part = bar // 8
        root = ROOTS[bar // 2]
        for step in range(16):
            accent = 0.27 if step in (0, 3, 6, 10, 13) else 0.12
            song.add(shime(rng, 1.12), bar, step, accent * rng.uniform(0.8, 1.15), -0.45, 0.15, 0.003)
        for step, gain in ((2, 0.24), (8, 0.36), (11, 0.24), (14, 0.28)):
            song.add(taiko(rng, 0.88), bar, step, gain, 0.4, 0.2, 0.003)
        if bar % 2 == 0:
            song.add(odaiko(rng, 0.82, 0.5), bar, 0, 0.33, 0.0, 0.35, 0.002)
        for step in (4, 12):
            song.add(chappa(rng, 0.07), bar, step, 0.16, 0.3, 0.25, 0.004)
        if bar % 8 == 0:
            song.add(chappa(rng, 0.6), bar, 0, 0.32, 0.1, 0.4, 0.002)
        # Strings: eighth-note pulse on the chord with a semitone lean at the end of each bar.
        lean = {"D": "Eb", "Eb": "D", "G": "A", "Bb": "A"}[root]
        for step in range(0, 16, 2):
            note = lean if step == 14 else root
            octave = 2 if note not in ("Bb", "A") else 1
            stroke = bowed((note + str(octave), note + str(octave + 1)), song.beat * 0.46, rng, 1500, 0.012, 0.07)
            song.add(stroke, bar, step, (0.31 if step in (0, 6, 10) else 0.21), 0.15, 0.18, 0.004)
        if part in (1, 3) and bar % 2 == 0:
            held = {"D": ("D4", "A4"), "Eb": ("Eb4", "Bb4"), "G": ("D4", "G4"), "Bb": ("D4", "Bb4")}[root]
            song.add(bowed(held, song.beat * 8, rng, 1800, 0.5, 0.5), bar, 0, 0.14, -0.1, 0.4)

    def cry(note, rng, long, **options):
        return flute(note, long * song.beat, rng, **options)

    call = [(0, 0, "A5", {"long": 2.6, "scoop": -2.0}), (0, 12, "Bb5", {"long": 0.9}), (1, 0, "A5", {"long": 2.8, "fall": -2.0}),
            (4, 0, "D5", {"long": 1.4}), (4, 6, "Eb5", {"long": 1.4}), (4, 12, "G5", {"long": 0.9}), (5, 0, "A5", {"long": 3.4, "scoop": -2.0, "fall": -2.0})]
    line(song, cry, 0, call, 0.3, 0.3, 0.5)
    line(song, cry, 24, call, 0.33, 0.3, 0.5)
    for bar in (7, 15, 23, 31):
        song.add(swell(rng, song.beat * 4, 900, 7000), bar, 0, 0.07, 0.0, 0.2)
    return song.mix(1.1, 4500)


def level(x):
    """Plain K-weighted mean level over the whole piece (dB)."""
    return 10 * np.log10((k_weight(x) ** 2).mean(axis=0).sum() + 1e-12) - 0.691


def build(folder):
    theme = saturate(menu(), 0.6)
    theme = limit(theme * db(-18.0 - level(theme)), 0.9, 0.12, loop=True)
    base, layer = saturate(battle_base(), 0.8), saturate(battle_intensity(), 0.8)
    base *= db(-17.0 - level(base))
    layer *= db(-18.5 - level(layer))
    # The two battle files play on top of each other, so limit each to leave room for the sum.
    base, layer = limit(base, 0.55, 0.08, loop=True), limit(layer, 0.42, 0.08, loop=True)
    for name, x in (("menu", theme), ("battle", base), ("battle_intensity", layer)):
        path = os.path.join(folder, name + ".wav")
        write_wav(path, x)
        write_ogg(path)
        print(f"{name}: {len(x) / SR:.3f}s level {level(x):.1f} peak {np.abs(x).max():.2f}")
    print(f"battle + intensity: level {level(base + layer):.1f} peak {np.abs(base + layer).max():.2f}")
