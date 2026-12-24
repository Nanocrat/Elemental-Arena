"""The Grand Dojo's own quiet sounds: the bamboo that knocks, wind bells, timber settling, wind and a trickle.

Run from the project folder:  python tools/audio/dojo_v3_sfx.py
Writes assets/audio/generated/dojo_<name>.wav (mono, 44.1 kHz).
"""
import os
import zlib

import numpy as np

from synth_core import (GENERATED, SR, add_room, band_noise, click, curve, db, decay, finish, limit, loudness, modes, moving_noise, room, secs, times,
                        turbulence, write_wav)


def add(x, y, at, gain):
    i = secs(at)
    m = min(len(y), len(x) - i)
    x[i:i + m] += y[:m] * gain


def garden(rng):
    return room(0.7, rng, 3200.0, 0.02)


def knock(rng):
    """Hollow bamboo landing on a stone: a short round 'tok' and a small second touch."""
    x = np.zeros(secs(0.8))
    base = 415 * rng.uniform(0.96, 1.04)
    tok = modes(secs(0.4), [(base, 1.0, 0.055), (base * 2.13, 0.55, 0.032), (base * 3.41, 0.28, 0.018), (base * 0.52, 0.5, 0.04)], rng, 0.01)
    add(x, tok, 0.0, 1.0), add(x, click(secs(0.03), rng, 900, 4200, 0.004), 0.0, 0.35)
    add(x, tok, 0.19, 0.16)
    return add_room(x, garden(rng), 0.30)


def bubble_run(x, rng, count, start, length, low, high, gain, loop=False):
    for _ in range(count):
        m = secs(0.06)
        s = times(m)
        blip = np.sin(2 * np.pi * np.cumsum(rng.uniform(low, high) * (1 + 6 * s)) / SR) * decay(m, 0.002, rng.uniform(0.006, 0.018)) * rng.uniform(0.2, 1.0) * gain
        i = secs(start + rng.uniform(0, length)) + np.arange(m)
        if loop:
            np.add.at(x, i % len(x), blip)
        else:
            np.add.at(x, i[i < len(x)], blip[i < len(x)])


def pour(rng):
    """A cupful of water falling into the pond."""
    n = secs(1.3)
    x = band_noise(n, rng, 700, 4200) * curve(n, [(0, 0), (0.08, 0.7), (0.4, 0.5), (0.7, 0.08), (1, 0)]) * turbulence(n, rng, 24, 0.5) * 0.35
    bubble_run(x, rng, 46, 0.03, 0.75, 420, 1500, 0.9)
    return add_room(x, garden(rng), 0.2)


def chime(rng):
    """A small bronze bell touched once or twice by the wind."""
    x = np.zeros(secs(3.4))
    base = rng.choice([1318.5, 1480.0, 1760.0])
    for i in range(int(rng.integers(1, 4))):
        ring = modes(secs(2.6), [(base, 1.0, 0.85), (base * 1.0035, 0.6, 0.9), (base * 2.41, 0.4, 0.42), (base * 3.9, 0.16, 0.2), (base * 5.6, 0.07, 0.1)], rng, 0.002)
        add(x, ring * decay(len(ring), 0.0015, 9.0), i * rng.uniform(0.22, 0.6), (1.0, 0.45, 0.25)[i])
    return add_room(x, garden(rng), 0.3)


def creak(rng):
    """An old beam easing: a slow run of stick-slip ticks through resonant timber."""
    n = secs(1.5)
    rate = curve(n, [(0, 26), (0.35, 60), (0.7, 38), (1, 16)]) * rng.uniform(0.85, 1.2)
    phase = np.cumsum(rate * turbulence(n, rng, 6, 0.12)) / SR
    ticks = np.zeros(n)
    ticks[np.flatnonzero(np.diff(np.floor(phase)) > 0)] = 1.0
    ticks *= turbulence(n, rng, 30, 0.4)
    body = modes(secs(0.12), [(210, 1.0, 0.018), (390, 0.8, 0.013), (720, 0.45, 0.009), (1350, 0.2, 0.005)], rng, 0.06)
    x = np.convolve(ticks, body)[:n] * curve(n, [(0, 0), (0.15, 0.7), (0.5, 1.0), (0.8, 0.4), (1, 0)])
    return add_room(x, room(1.4, rng, 1800.0, 0.02), 0.4)


def wind_loop(rng):
    """Air moving round a big wooden hall: low and soft, with slow gusts."""
    n = secs(12.0)
    slow = turbulence(n, rng, 0.35, 0.35)
    x = band_noise(n, rng, 90, 420) * slow + 0.35 * moving_noise(n, rng, 520 * turbulence(n, rng, 0.3, 0.15), 0.5, loop=True) * slow ** 1.6
    return x + 0.05 * band_noise(n, rng, 1500, 5000) * slow


def trickle_loop(rng):
    """The bamboo pipe filling its cup."""
    n = secs(6.0)
    x = 0.10 * band_noise(n, rng, 1400, 6000) * turbulence(n, rng, 7, 0.3)
    bubble_run(x, rng, 150, 0.0, 6.0, 900, 2600, 0.7, loop=True)
    return x


# name -> (design, variants, loudness in dB)
SOUNDS = {"knock": (knock, 3, -16.0), "pour": (pour, 2, -21.0), "chime": (chime, 5, -20.0), "creak": (creak, 4, -21.0), "wind_loop": (wind_loop, 1, -22.0), "trickle_loop": (trickle_loop, 1, -24.0)}


def main():
    for name, (design, count, target) in SOUNDS.items():
        for i in range(count):
            x = design(np.random.default_rng(zlib.crc32(("dojo_" + name).encode()) + i))
            seam = 0.0
            if name.endswith("_loop"):
                x = np.fft.irfft(np.fft.rfft(x) * (np.fft.rfftfreq(len(x), 1 / SR) > 35), len(x))
                x = limit(x * db(target - loudness(x, 1.0)), 0.9, loop=True)
                seam = abs(x[0] - x[-1]) / (np.abs(np.diff(x)).max() + 1e-9)
            else:
                x = finish(x, target)
            path = os.path.join(GENERATED, "dojo_%s%s.wav" % (name, "_%d" % (i + 1) if count > 1 else ""))
            write_wav(path, x)
            print("%-26s %.2f s  peak %.2f  loudness %.1f  seam %.2f" % (os.path.basename(path), len(x) / SR, np.abs(x).max(), loudness(x), seam))


if __name__ == "__main__":
    main()
