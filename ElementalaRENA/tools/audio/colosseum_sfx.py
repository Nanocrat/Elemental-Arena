"""The Hollow Colosseum's own sounds: gong, grinding stone, chains, drips, bats and three quiet loops.

Everything stands in one big stone hall, so all of it shares a long dark echo.
Run from the project folder:  python tools/audio/colosseum_sfx.py
Writes assets/audio/generated/colosseum_<name>.wav (mono, 44.1 kHz).
"""
import os
import zlib

import numpy as np

from synth_core import (GENERATED, SR, add_room, band_noise, click, crackle, curve, decay, filt, finish, loudness, limit, db, modes,
                        moving_noise, room, saturate, secs, thump, times, turbulence, write_wav)
from synth_sfx import gong as bell_gong
from synth_sfx import place


def hall(rng, seconds=2.6, brightness=2600.0):
    return room(seconds, rng, brightness, 0.028)


def gong(rng):
    """A broad old gong somewhere above: a felted strike, a low bloom that opens late, a slow shimmer."""
    n = secs(4.6)
    x = bell_gong(n, rng, 73.4, 0.75) * 1.0 + 0.45 * bell_gong(n, rng, 110.0, 0.5)
    place(x, thump(secs(0.8), 130, 52, 0.05, 0.22, 0.004, 1.6), 0.0, 1.5)
    place(x, click(secs(0.08), rng, 200, 1600, 0.018), 0.0, 0.7)
    return add_room(x, hall(rng, 3.0), 0.35)


def grind(rng):
    """Tons of stone sliding against stone for 1.3 s, then dropping home."""
    n = secs(2.3)
    env = curve(n, [(0, 0), (0.05, 0.8), (0.3, 1.0), (0.54, 0.9), (0.6, 0.25), (1, 0)])
    scrape = moving_noise(n, rng, curve(n, [(0, 260), (0.2, 420), (0.45, 340), (0.6, 200), (1, 150)]), 0.9) * turbulence(n, rng, 34.0, 0.7)
    low = band_noise(n, rng, 32, 120) * turbulence(n, rng, 13.0, 0.5)
    grit = band_noise(n, rng, 1300, 5200) * turbulence(n, rng, 60.0, 0.9)
    x = (scrape + 1.5 * low + 0.16 * grit) * env
    x += crackle(n, rng, 90 * env + 0.5, 300, 2600) * 0.5
    place(x, thump(secs(0.7), 120, 36, 0.05, 0.16, 0.002, 2.2), 1.3, 3.6)
    place(x, click(secs(0.06), rng, 200, 2400, 0.012), 1.3, 2.2)
    return add_room(saturate(x, 0.8), hall(rng, 1.6, 2200), 0.3)


def link(rng, size=1.0):
    """One bronze chain link knocking the next."""
    n = secs(0.16)
    base = rng.uniform(900, 1700) / size
    x = modes(n, [(base, 1.0, 0.030), (base * 1.48, 0.7, 0.022), (base * 2.36, 0.5, 0.014), (base * 3.7, 0.3, 0.008)], rng, 0.03)
    return x + click(n, rng, 1500, 8000, 0.002) * 0.6


def chain_snap(rng):
    """A blow on the bronze bowl, the chain jerks taut and creaks."""
    n = secs(1.05)
    x = np.zeros(n)
    place(x, modes(secs(0.7), [(236, 1.0, 0.22), (391, 0.7, 0.16), (633, 0.55, 0.12), (1020, 0.35, 0.07)], rng, 0.02), 0.0, 1.1)
    place(x, click(secs(0.03), rng, 700, 7000, 0.004), 0.0, 1.6)
    for _ in range(11):
        place(x, link(rng, 1.15), rng.uniform(0.01, 0.62) ** 1.2, rng.uniform(0.3, 0.8))
    t = times(secs(0.6))
    pitch = 170 + 60 * np.sin(2 * np.pi * 2.1 * t)
    creak = np.maximum(0, np.sin(2 * np.pi * np.cumsum(pitch * 0.33) / SR)) ** 12 * band_noise(len(t), rng, 400, 2600)
    place(x, creak * np.sin(np.pi * np.linspace(0, 1, len(t))), 0.25, 1.1)
    return add_room(x, hall(rng, 1.5, 3600), 0.22)


def chain_run(rng):
    """A new bowl let down: links rattling over the edge, slower and slower, a last clank."""
    n = secs(2.0)
    x = np.zeros(n)
    at = 0.0
    while at < 1.55:
        place(x, link(rng, 1.25), at, rng.uniform(0.45, 0.9))
        at += rng.uniform(0.035, 0.06) * (1 + 1.5 * (at / 1.6) ** 3)
    x += band_noise(n, rng, 300, 1400) * curve(n, [(0, 0.0), (0.1, 0.12), (0.7, 0.08), (0.8, 0), (1, 0)])
    place(x, modes(secs(0.4), [(236, 1.0, 0.16), (391, 0.7, 0.12), (633, 0.5, 0.08)], rng, 0.02), 1.58, 1.0)
    return add_room(x, hall(rng, 1.8, 3400), 0.3)


def drip(rng):
    """One drop into a shallow pool, and the hall answering."""
    n = secs(0.35)
    t = times(n)
    x = np.zeros(n)
    base = rng.uniform(620, 1250)
    for at, gain in ((0.0, 1.0), (rng.uniform(0.05, 0.12), rng.uniform(0.2, 0.5))):
        m = secs(0.09)
        s = t[:m]
        freq = base * (1 + 1.1 * (s / 0.09) ** 1.6) * (1.25 if at else 1.0)
        place(x, np.sin(2 * np.pi * np.cumsum(freq) / SR) * decay(m, 0.001, 0.017), at, gain)
    place(x, click(secs(0.01), rng, 2500, 9000, 0.0012), 0.0, 0.3)
    return add_room(x, hall(rng, 2.8, 3000), 0.55)


def bats(rng):
    """The colony goes up: leather wings by the dozen, thin squeaks over them, fading round the vault."""
    n = secs(3.4)
    x = np.zeros(n)
    env = curve(n, [(0, 0.0), (0.12, 1.0), (0.4, 0.75), (1, 0.0)])
    for _ in range(150):
        at = rng.uniform(0.0, 3.1)
        m = secs(0.05)
        flap = band_noise(m, rng, 160, rng.uniform(700, 1500)) * np.sin(np.pi * np.linspace(0, 1, m)) ** 2
        place(x, flap, at, rng.uniform(0.3, 1.0) * env[secs(at)])
    for _ in range(26):
        at = rng.uniform(0.05, 2.7)
        m = secs(rng.uniform(0.03, 0.07))
        freq = np.linspace(rng.uniform(5200, 7600), rng.uniform(3800, 5200), m)
        chirp = np.sin(2 * np.pi * np.cumsum(freq) / SR) * np.sin(np.pi * np.linspace(0, 1, m)) ** 2
        place(x, chirp, at, rng.uniform(0.08, 0.26) * env[secs(at)])
    return add_room(x, hall(rng, 2.0, 5000), 0.35)


def cave_loop(rng):
    """Air moving through the hollow mountain: a low breath and the wind over the opening."""
    n = secs(12.0)
    low = band_noise(n, rng, 45, 180) * turbulence(n, rng, 0.35, 0.35)
    breath = band_noise(n, rng, 220, 620) * turbulence(n, rng, 0.5, 0.6)
    over = band_noise(n, rng, 900, 2400) * turbulence(n, rng, 0.7, 0.9)
    t = times(n)
    hollow = sum(np.sin(2 * np.pi * round(f * 12) / 12 * t + p) * g for f, g, p in ((98.0, 0.25, 0.0), (147.0, 0.14, 1.0), (196.5, 0.08, 2.0)))
    return low + 0.42 * breath + 0.10 * over + hollow * turbulence(n, rng, 0.4, 0.5)


def trickle_loop(rng):
    """A thread of water into a bronze basin."""
    n = secs(6.0)
    x = 0.16 * band_noise(n, rng, 1400, 6000) * turbulence(n, rng, 12.0, 0.4)
    for _ in range(170):
        m = secs(0.05)
        base = rng.uniform(500, 1900)
        s = times(m)
        blip = np.sin(2 * np.pi * np.cumsum(base * (1 + 7 * s)) / SR) * decay(m, 0.002, rng.uniform(0.006, 0.014))
        np.add.at(x, (int(rng.integers(n)) + np.arange(m)) % n, blip * rng.uniform(0.15, 0.8))
    return add_room(x, hall(rng, 1.2, 4000), 0.25, loop=True)


def sand_loop(rng):
    """Sand running out of the roof onto its own heap."""
    n = secs(5.0)
    hiss = band_noise(n, rng, 2600, 9500) * turbulence(n, rng, 2.5, 0.35)
    body = band_noise(n, rng, 500, 1600) * turbulence(n, rng, 5.0, 0.4)
    return hiss + 0.35 * body + 0.25 * crackle(n, rng, 60, 1800, 7000, loop=True)


# name -> (design, variants, loudness in dB)
SOUNDS = {
    "gong": (gong, 1, -15.0), "grind": (grind, 2, -14.0), "chain_snap": (chain_snap, 2, -15.0), "chain_run": (chain_run, 1, -17.0), "drip": (drip, 5, -20.0), "bats": (bats, 2, -20.0),
    "cave_loop": (cave_loop, 1, -20.0), "trickle_loop": (trickle_loop, 1, -21.0), "sand_loop": (sand_loop, 1, -23.0),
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
            path = os.path.join(GENERATED, "colosseum_%s%s.wav" % (name, "_%d" % (i + 1) if count > 1 else ""))
            write_wav(path, x)
            print("%-34s %.2f s  peak %.2f  loudness %.1f  seam %.2f" % (os.path.basename(path), len(x) / SR, np.abs(x).max(), loudness(x), seam))


if __name__ == "__main__":
    main()
