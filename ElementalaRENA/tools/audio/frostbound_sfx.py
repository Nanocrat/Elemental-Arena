"""Frostbound Harbour's own sounds: ice, the bowhead, the squall, chains, birds and seals, and three quiet loops.

Run from the project folder:  python tools/audio/frostbound_sfx.py
Writes assets/audio/generated/frostbound_<name>.wav (mono, 44.1 kHz).
"""
import os
import zlib

import numpy as np

from synth_core import (GENERATED, SR, add_room, band_noise, click, crackle, curve, db, decay, filt, finish, limit, loudness, modes, moving_noise,
                        room, saturate, secs, thump, times, turbulence, write_wav)
from synth_sfx import place


def basin(rng, seconds=1.8, brightness=3000.0):
    """The echo between the ice cliffs."""
    return room(seconds, rng, brightness, 0.045)


def sweep(freq):
    return np.sin(2 * np.pi * np.cumsum(freq) / SR)


def chirp(seconds, top, low, rate):
    """Ice carries high notes faster than low ones, so a far crack arrives as a falling 'pew'."""
    n = secs(seconds)
    t = times(n)
    return sweep(low + (top - low) * np.exp(-t * rate)) * decay(n, 0.001, seconds * 0.28)


def ping(rng):
    x = np.zeros(secs(1.1))
    top = rng.uniform(2600, 5200)
    place(x, chirp(0.7, top, rng.uniform(170, 320), rng.uniform(16, 30)), 0.0, 1.0)
    if rng.random() < 0.6:
        place(x, chirp(0.5, top * 0.7, 200, 24), rng.uniform(0.1, 0.35), 0.45)
    return add_room(x, basin(rng, 2.4), 0.6)


def crack(rng):
    """Cracks running out through a sheet for three seconds, closer and closer."""
    n = secs(2.9)
    x = crackle(n, rng, curve(n, [(0, 30), (0.5, 60), (1, 260)]), 500, 5200) * curve(n, [(0, 0.5), (0.6, 0.6), (1, 1.0)]) * 0.6
    at = 0.0
    while at < 2.6:
        place(x, chirp(0.4, rng.uniform(1800, 4200), rng.uniform(110, 260), rng.uniform(22, 40)), at, rng.uniform(0.6, 1.1))
        place(x, thump(secs(0.3), 160, 60, 0.03, 0.07, 0.001, 1.8), at, 0.9)
        at += rng.uniform(0.12, 0.5) * (1.25 - at / 3.0)
    return add_room(x, basin(rng, 1.4), 0.3)


def burst(rng):
    n = secs(1.8)
    x = crackle(n, rng, curve(n, [(0, 900), (0.15, 300), (0.5, 40), (1, 2)]), 350, 6000) * 0.8
    place(x, thump(secs(0.9), 150, 38, 0.05, 0.22, 0.002, 2.4), 0.0, 3.2)
    place(x, click(secs(0.2), rng, 250, 4200, 0.045), 0.0, 2.6)
    for _ in range(7):
        place(x, modes(secs(0.35), [(rng.uniform(500, 1500), 1.0, 0.05), (rng.uniform(1600, 3600), 0.6, 0.03)]), rng.uniform(0.05, 0.9), rng.uniform(0.3, 0.8))
    x += band_noise(n, rng, 300, 3600) * curve(n, [(0, 0), (0.08, 0.9), (0.35, 0.35), (1, 0)]) * 0.7
    return add_room(x, basin(rng, 1.6), 0.3)


def breach(rng):
    """Forty tons through the ice: a deep blow, water going up, and water coming down again."""
    n = secs(3.4)
    x = np.zeros(n)
    place(x, thump(secs(1.6), 105, 27, 0.09, 0.42, 0.004, 2.6), 0.0, 4.2)
    x += band_noise(n, rng, 180, 2600) * turbulence(n, rng, 16, 0.4) * curve(n, [(0, 0), (0.05, 1.6), (0.25, 0.7), (0.42, 0.45), (0.58, 1.15), (0.75, 0.4), (1, 0)])
    x += band_noise(n, rng, 2200, 9000) * curve(n, [(0, 0), (0.1, 0.35), (0.4, 0.2), (0.6, 0.45), (1, 0)])
    place(x, thump(secs(1.0), 90, 32, 0.08, 0.3, 0.01, 2.0), 1.95, 2.2)
    x += crackle(n, rng, curve(n, [(0, 700), (0.2, 80), (1, 0.5)]), 400, 5000) * 0.6
    return add_room(saturate(x, 0.7), basin(rng, 2.2, 2600), 0.35)


def whale_song(rng):
    """A bowhead sings with two voices at once: a moan sliding up and over, and a thin cry above it."""
    n = secs(3.6)
    low = curve(n, [(0, 92), (0.25, 128), (0.5, 210), (0.68, 176), (1, 104)]) * (1 + 0.012 * np.sin(2 * np.pi * 5.1 * times(n)))
    cry = curve(n, [(0, 330), (0.35, 420), (0.55, 760), (0.7, 640), (1, 380)]) * (1 + 0.016 * np.sin(2 * np.pi * 6.3 * times(n)))
    voice = sweep(low) + 0.55 * sweep(low * 2.0) + 0.32 * sweep(low * 3.01) + 0.16 * sweep(low * 4.02)
    x = voice * curve(n, [(0, 0), (0.15, 0.8), (0.55, 1), (0.8, 0.6), (1, 0)]) * turbulence(n, rng, 7, 0.14)
    x += (sweep(cry) + 0.25 * sweep(cry * 2)) * curve(n, [(0, 0), (0.28, 0.0), (0.45, 0.45), (0.7, 0.3), (0.9, 0), (1, 0)])
    return add_room(filt(x, "low", 1900.0), basin(rng, 4.2, 1700), 0.95)


def groan(rng):
    """The whole floor bending."""
    n = secs(2.8)
    pitch = curve(n, [(0, 58), (0.3, 74), (0.6, 49), (1, 38)]) * turbulence(n, rng, 9, 0.05)
    rub = np.maximum(0.0, sweep(pitch)) ** 5 * band_noise(n, rng, 90, 1100)
    x = (1.4 * rub + 0.6 * sweep(pitch * 0.5) + 0.3 * sweep(pitch * 2.0)) * curve(n, [(0, 0), (0.15, 1), (0.6, 0.8), (1, 0)])
    return add_room(saturate(x, 1.2), basin(rng, 2.6, 1800), 0.5)


def blow(rng):
    """Breath: a hoarse burst of air and spray falling."""
    n = secs(1.5)
    air = moving_noise(n, rng, curve(n, [(0, 480), (0.12, 900), (0.5, 520), (1, 380)]), 0.8) * curve(n, [(0, 0), (0.05, 1), (0.3, 0.5), (1, 0)])
    return add_room(air + 0.3 * band_noise(n, rng, 3000, 9000) * curve(n, [(0, 0), (0.1, 0.8), (0.6, 0.2), (1, 0)]), basin(rng, 1.4), 0.3)


def freeze(rng):
    """Frost shooting across water: a rising glassy crackle that sets with a knock."""
    n = secs(1.3)
    env = curve(n, [(0, 0.2), (0.5, 1), (0.75, 0.6), (1, 0)])
    x = crackle(n, rng, 420 * env, 2200, 10500) * 0.7 + 0.25 * moving_noise(n, rng, curve(n, [(0, 1800), (0.7, 5200), (1, 6000)]), 0.5) * env
    for i in range(9):
        place(x, modes(secs(0.3), [(rng.uniform(1500, 4200), 1.0, 0.05)]), 0.08 * i + rng.uniform(0, 0.04), 0.22)
    place(x, chirp(0.4, 2400, 180, 30), 0.72, 0.9)
    return add_room(x, basin(rng, 1.4, 5000), 0.3)


def steam(rng):
    n = secs(1.9)
    x = band_noise(n, rng, 1500, 9500) * turbulence(n, rng, 20, 0.25) * curve(n, [(0, 0), (0.08, 1), (0.45, 0.6), (1, 0)])
    return x + 0.5 * band_noise(n, rng, 250, 900) * turbulence(n, rng, 28, 0.6) * curve(n, [(0, 0), (0.15, 0.8), (0.7, 0.5), (1, 0)])


def foghorn(rng):
    """Two reeds an off fourth apart, breathing in slowly and stopping with a grunt, across the bay."""
    n = secs(3.0)
    drop = curve(n, [(0, 0.96), (0.1, 1.0), (0.86, 1.0), (1, 0.82)])
    x = np.zeros(n)
    for f, g in ((87.0, 1.0), (116.6, 0.7), (87.6, 0.5)):
        for h, a in ((1, 1.0), (2, 0.75), (3, 0.55), (4, 0.36), (5, 0.24), (6, 0.14), (7, 0.09)):
            x += g * a * sweep(f * h * drop)
    x = saturate(x, 0.8) + 0.25 * band_noise(n, rng, 200, 1200)
    return add_room(x * curve(n, [(0, 0), (0.09, 0.9), (0.82, 1), (0.9, 0.75), (0.93, 0.0), (1, 0)]), basin(rng, 4.0, 1500), 0.7)


def chain_groan(rng):
    """A blow on the great anchor, then its chain taking the strain."""
    n = secs(1.3)
    x = np.zeros(n)
    place(x, modes(secs(1.0), [(118, 1.0, 0.34), (203, 0.8, 0.26), (331, 0.6, 0.2), (547, 0.4, 0.13), (902, 0.25, 0.08)], rng, 0.02), 0.0, 1.4)
    place(x, click(secs(0.03), rng, 400, 5000, 0.005), 0.0, 1.6)
    m = secs(0.95)
    pitch = curve(m, [(0, 44), (0.5, 66), (1, 52)])
    creak = np.maximum(0, sweep(pitch)) ** 14 * band_noise(m, rng, 260, 2100)
    place(x, creak * np.sin(np.pi * np.linspace(0, 1, m)), 0.18, 2.4)
    for _ in range(7):
        place(x, modes(secs(0.14), [(rng.uniform(600, 1200), 1.0, 0.03), (rng.uniform(1400, 2600), 0.5, 0.015)]), rng.uniform(0.1, 0.9), rng.uniform(0.3, 0.6))
    return add_room(x, basin(rng, 1.4), 0.25)


def anchor_swing(rng):
    """Two tons of iron going past, and the chain creaking after it."""
    n = secs(1.5)
    x = moving_noise(n, rng, curve(n, [(0, 130), (0.42, 420), (0.6, 330), (1, 120)]), 0.8) * curve(n, [(0, 0), (0.42, 1), (0.6, 0.6), (1, 0)])
    m = secs(1.0)
    creak = np.maximum(0, sweep(curve(m, [(0, 38), (0.6, 52), (1, 40)]))) ** 14 * band_noise(m, rng, 300, 1700)
    place(x, creak * np.sin(np.pi * np.linspace(0, 1, m)), 0.4, 0.9)
    return add_room(x, basin(rng, 1.0), 0.15)


def bell(rng):
    """The bell buoy out beyond the sea wall: one or two uneven strokes, far off."""
    n = secs(3.2)
    x = np.zeros(n)
    tone = [(412, 1.0, 1.1), (494, 0.35, 0.8), (827, 0.6, 0.6), (1236, 0.4, 0.4), (1702, 0.2, 0.25)]
    place(x, modes(secs(2.4), tone, rng, 0.002), 0.0, 1.0)
    place(x, modes(secs(2.0), tone, rng, 0.002), rng.uniform(0.6, 1.1), 0.5)
    return add_room(filt(x, "low", 2600.0), basin(rng, 3.0, 2200), 0.6)


def seal(rng):
    """A short wet bark or two."""
    n = secs(0.9)
    x = np.zeros(n)
    at = 0.0
    for _ in range(int(rng.integers(1, 3))):
        m = secs(rng.uniform(0.22, 0.32))
        pitch = curve(m, [(0, 250), (0.3, 340), (1, 190)]) * rng.uniform(0.9, 1.1) * turbulence(m, rng, 40, 0.06)
        bark = sum(sweep(pitch * h) * a for h, a in ((1, 1.0), (2, 0.9), (3, 0.7), (4, 0.5), (6, 0.25))) + 0.7 * band_noise(m, rng, 400, 1900)
        place(x, bark * curve(m, [(0, 0), (0.12, 1), (0.6, 0.7), (1, 0)]), at, 0.8)
        at += 0.36
    return add_room(x, basin(rng, 1.4), 0.3)


def guillemot(rng):
    """Black guillemots whistle: a thin high trill."""
    n = secs(rng.uniform(0.7, 1.2))
    t = times(n)
    pitch = rng.uniform(3600, 4600) * (1 + 0.05 * np.sin(2 * np.pi * rng.uniform(11, 16) * t)) * curve(n, [(0, 1.05), (0.4, 1.0), (1, 0.92)])
    return add_room(sweep(pitch) * curve(n, [(0, 0), (0.1, 1), (0.7, 0.8), (1, 0)]) * (0.75 + 0.25 * np.sin(2 * np.pi * 13 * t)), basin(rng, 1.8, 6000), 0.4)


def gale_loop(rng):
    n = secs(8.0)
    x = band_noise(n, rng, 90, 420) * turbulence(n, rng, 1.2, 0.45)
    t = times(n)
    howl = moving_noise(n, rng, 520 + 170 * np.sin(2 * np.pi * t / 8.0 * 2) + 90 * np.sin(2 * np.pi * t / 8.0 * 5), 0.16, loop=True) * turbulence(n, rng, 1.6, 0.6)
    return x + 0.55 * howl + 0.18 * band_noise(n, rng, 2600, 8500) * turbulence(n, rng, 3.0, 0.7)


def harbour_loop(rng):
    """Cold air over the ice, and rigging that ticks and creaks now and then."""
    n = secs(14.0)
    x = band_noise(n, rng, 70, 260) * turbulence(n, rng, 0.4, 0.4) + 0.30 * band_noise(n, rng, 500, 1700) * turbulence(n, rng, 0.5, 0.8)
    for _ in range(7):
        m = secs(rng.uniform(0.5, 1.0))
        creak = np.maximum(0, sweep(curve(m, [(0, 24), (0.5, rng.uniform(32, 46)), (1, 26)]))) ** 16 * band_noise(m, rng, 260, 1300)
        np.add.at(x, (int(rng.integers(n)) + np.arange(m)) % n, creak * np.sin(np.pi * np.linspace(0, 1, m)) * rng.uniform(0.5, 1.1))
    return x


def lapping_loop(rng):
    n = secs(7.0)
    x = 0.12 * band_noise(n, rng, 300, 1500) * turbulence(n, rng, 1.0, 0.8)
    for _ in range(70):
        m = secs(rng.uniform(0.08, 0.2))
        base = rng.uniform(170, 620)
        lap = sweep(base * np.linspace(1.0, rng.uniform(1.3, 1.9), m)) * np.sin(np.pi * np.linspace(0, 1, m)) ** 2
        np.add.at(x, (int(rng.integers(n)) + np.arange(m)) % n, lap * rng.uniform(0.2, 0.9))
    return x


# name -> (design, variants, loudness in dB)
SOUNDS = {
    "ping": (ping, 5, -21.0), "crack": (crack, 2, -15.0), "burst": (burst, 2, -12.0), "breach": (breach, 1, -10.0), "whale_song": (whale_song, 2, -16.0), "groan": (groan, 2, -15.0),
    "blow": (blow, 1, -15.0), "freeze": (freeze, 2, -15.0), "steam": (steam, 1, -16.0), "foghorn": (foghorn, 1, -14.0), "chain_groan": (chain_groan, 2, -14.0),
    "anchor_swing": (anchor_swing, 2, -16.0), "bell": (bell, 2, -22.0), "seal": (seal, 3, -19.0), "guillemot": (guillemot, 3, -23.0),
    "gale_loop": (gale_loop, 1, -17.0), "harbour_loop": (harbour_loop, 1, -21.0), "lapping_loop": (lapping_loop, 1, -21.0),
}


def main():
    for name, (design, count, target) in SOUNDS.items():
        for i in range(count):
            x = design(np.random.default_rng(zlib.crc32(name.encode()) + i))
            if name.endswith("_loop"):
                x = np.fft.irfft(np.fft.rfft(x) * (np.fft.rfftfreq(len(x), 1 / SR) > 35), len(x))
                x = limit(x * db(target - loudness(x, 1.0)), 0.9, loop=True)
                seam = abs(x[0] - x[-1]) / (np.abs(np.diff(x)).max() + 1e-9)
            else:
                x, seam = finish(x, target), 0.0
            path = os.path.join(GENERATED, "frostbound_%s%s.wav" % (name, "_%d" % (i + 1) if count > 1 else ""))
            write_wav(path, x)
            print("%-34s %.2f s  peak %.2f  loudness %.1f  seam %.2f" % (os.path.basename(path), len(x) / SR, np.abs(x).max(), loudness(x), seam))


if __name__ == "__main__":
    main()
