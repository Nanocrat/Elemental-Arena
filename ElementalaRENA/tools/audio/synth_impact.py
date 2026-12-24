"""What a blow feels like (D91): three layers HitFeel stacks on every landed hit, and the guard's two answers.
All generated. Run: python tools/audio/synth_impact.py   (writes assets/audio/sfx/<name>_<n>.wav)

imp_crack   the first five milliseconds: the snap that makes a hit read as contact
imp_body    a fist into a chest: short, low, driven, no tail to blur the next one
imp_crunch  under heavy blows: something gives
imp_final   the last blow of a string: crack, drop and a short dark room
guard_block a blow taken on the forearms: dull wood and a low push
parry_ring  the perfect moment: a hard bright strike that opens into a clean falling fifth
"""
import os

import numpy as np

from synth_core import (ROOT, SR, add_room, band_noise, click, crackle, curve, db, decay, limit, modes, moving_noise,
                        room, saturate, secs, thump, times, write_wav)
from synth_sfx import place


def imp_crack(rng):
    n = secs(0.13)
    size = rng.uniform(0.9, 1.15)
    x = moving_noise(n, rng, curve(n, [(0, 5200 * size), (0.15, 2300 * size), (1, 900)]), 0.9) * decay(n, 0.0004, 0.011)
    place(x, click(secs(0.01), rng, 3000, 13000, 0.0012), 0.0, 2.4)
    place(x, click(secs(0.014), rng, 1400, 6000, 0.003), rng.uniform(0.006, 0.01), 1.1)
    return saturate(x, 1.6)


def imp_body(rng):
    n = secs(0.3)
    size = rng.uniform(0.9, 1.1)
    x = thump(n, 260 * size, 62 * size, 0.017, 0.07, 0.0007, 3.0) * 2.6
    x += band_noise(n, rng, 180, 1100) * decay(n, 0.0006, 0.022) * 0.9
    x += modes(n, [(148 * size, 1.0, 0.05), (236 * size, 0.6, 0.03)], rng, 0.04) * 0.8
    return add_room(saturate(x, 1.5), room(0.14, rng, 2600, 0.003), 0.12)


def imp_crunch(rng):
    n = secs(0.5)
    size = rng.uniform(0.9, 1.1)
    x = moving_noise(n, rng, curve(n, [(0, 1500 * size), (0.2, 600), (1, 180)]), 1.2) * decay(n, 0.0007, 0.06)
    x += crackle(n, rng, curve(n, [(0, 260), (0.12, 120), (0.35, 0), (1, 0)]), 350, 2400) * 0.8
    x += thump(n, 170 * size, 36 * size, 0.04, 0.16, 0.001, 3.2) * 2.8
    return add_room(saturate(x, 1.7), room(0.35, rng, 2800), 0.2)


def imp_final(rng):
    n = secs(0.75)
    x = np.zeros(n)
    place(x, imp_crack(rng), 0.0, 1.6)
    place(x, imp_crunch(rng)[:n], 0.004, 1.0)
    x += thump(n, 120, 31, 0.09, 0.26, 0.001, 2.6) * 2.4
    return add_room(saturate(x, 1.4), room(0.7, rng, 2400), 0.3)


def guard_block(rng):
    n = secs(0.34)
    size = rng.uniform(0.92, 1.1)
    x = modes(n, [(196 * size, 1.0, 0.05), (318 * size, 0.8, 0.035), (522 * size, 0.5, 0.02), (911 * size, 0.3, 0.012)], rng, 0.03) * 1.3
    x += thump(n, 150 * size, 70 * size, 0.03, 0.09, 0.001, 2.2) * 1.8
    x += band_noise(n, rng, 500, 2600) * decay(n, 0.0008, 0.016) * 0.9
    return add_room(saturate(x, 1.3), room(0.25, rng, 3500), 0.2)


def parry_ring(rng):
    n = secs(1.3)
    base = rng.uniform(1480, 1560)
    t = times(n)
    x = np.zeros(n)
    for ratio, gain, tau in ((1.0, 1.0, 0.34), (1.5, 0.75, 0.26), (2.01, 0.4, 0.17), (2.99, 0.3, 0.1), (4.2, 0.16, 0.06)):
        for side in (-1, 1):
            x += 0.5 * gain * np.exp(-t / tau) * np.sin(2 * np.pi * base * ratio * (1 + side * 0.0009) * t)
    x *= np.minimum(t / 0.0005, 1.0)
    place(x, imp_crack(rng), 0.0, 1.5)
    x += thump(n, 210, 58, 0.025, 0.11, 0.0008, 2.6) * 1.7
    return add_room(x, room(0.9, rng, 9000), 0.26)


SOUNDS = {"imp_crack": (imp_crack, 5, -15.0), "imp_body": (imp_body, 5, -11.0), "imp_crunch": (imp_crunch, 4, -11.0),
          "imp_final": (imp_final, 3, -10.5), "guard_block": (guard_block, 4, -12.0), "parry_ring": (parry_ring, 3, -13.0)}

for index, (name, (design, takes, level)) in enumerate(SOUNDS.items()):
    for take in range(takes):
        x = design(np.random.default_rng(9100 + index * 100 + take))
        m = min(len(x), secs(0.12))
        x = x * db(level) / np.sqrt(np.mean(x[:m] ** 2))   # loudness of the hit itself, not of its tail
        x = limit(x, db(-1.0), 0.03)
        fade = secs(0.01)
        x[-fade:] *= np.linspace(1, 0, fade)
        write_wav(os.path.join(ROOT, "assets", "audio", "sfx", f"{name}_{take + 1}.wav"), x)
        print(name, take + 1, round(len(x) / SR, 2), "s, peak", round(float(np.abs(x).max()), 2))
