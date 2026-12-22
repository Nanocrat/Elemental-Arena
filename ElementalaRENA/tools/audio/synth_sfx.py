"""Sound designs: Fire's set and the shared hit sounds.

Every hit is built from the same four parts - transient, body, low thump, tail - so the set
reads as one family. Each design takes a seeded generator, so variants differ in timing,
pitch, texture and brightness, not only in noise.
"""
import numpy as np

from synth_core import (SR, add_room, band_noise, click, crackle, curve, db, decay, filt, modes, moving_noise,
                        room, saturate, secs, thump, times, turbulence)


def place(track, part, seconds=0.0, gain=1.0):
    """Adds `part` into `track` at a time offset."""
    start = secs(seconds)
    m = min(len(part), len(track) - start)
    track[start:start + m] += gain * part[:m]
    return track


def flame(n, rng, center, width, flicker=0.35):
    """A tongue of fire: turbulent low roar, a moving mid body and an airy hiss, each flickering on its own."""
    body = moving_noise(n, rng, center, width) * turbulence(n, rng, 28.0, flicker)
    roar = band_noise(n, rng, 70.0, 320.0) * turbulence(n, rng, 14.0, flicker * 1.2)
    hiss = band_noise(n, rng, 3200.0, 11000.0) * turbulence(n, rng, 45.0, flicker * 1.5)
    return body + 0.75 * roar + 0.34 * hiss


def fire_burst(rng):
    """A thrown flame: ignition snap, a "fwoomp" that opens and closes, embers trailing off."""
    n = secs(rng.uniform(0.62, 0.8))
    size = rng.uniform(0.88, 1.14)
    peak = rng.uniform(0.09, 0.15)
    x = flame(n, rng, curve(n, [(0, 320 * size), (peak, 1300 * size), (0.45, 620 * size), (1, 300 * size)]),
              curve(n, [(0, 0.8), (peak, 1.25), (1, 0.9)]))
    x *= decay(n, rng.uniform(0.012, 0.026), rng.uniform(0.12, 0.17), 0.9)
    place(x, click(secs(0.03), rng, 1800, 7500, rng.uniform(0.003, 0.006)), rng.uniform(0.0, 0.006), 1.5)
    place(x, thump(secs(0.3), 175 * size, 58 * size, 0.035, 0.085, 0.004, 1.6), 0.004, 1.9)
    x += crackle(n, rng, curve(n, [(0, 10), (0.15, 90), (0.5, 45), (1, 6)])) * 0.55
    return add_room(x, room(0.32, rng, 3500), 0.22)


def fire_impact(rng):
    """Flame meeting a body: a hard crack, a burst that collapses fast, sparks thrown out."""
    n = secs(rng.uniform(0.5, 0.66))
    size = rng.uniform(0.9, 1.12)
    x = flame(n, rng, curve(n, [(0, 2600 * size), (0.12, 1200 * size), (0.5, 480 * size), (1, 260)]), 1.2, 0.3)
    x *= decay(n, 0.0015, rng.uniform(0.06, 0.09), 0.8)
    place(x, click(secs(0.02), rng, 1200, 9000, 0.0025), 0.0, 2.6)
    place(x, modes(secs(0.12), [(410 * size, 1.0, 0.018), (690 * size, 0.6, 0.012), (1130 * size, 0.4, 0.008)], rng, 0.04), 0.0, 0.8)
    place(x, thump(secs(0.32), 210 * size, 62 * size, 0.022, 0.075, 0.001, 2.0), 0.0, 1.7)
    x += crackle(n, rng, curve(n, [(0, 160), (0.25, 110), (1, 8)]), 1200, 8000) * 0.7
    return add_room(saturate(x, 0.9), room(0.35, rng, 4000), 0.22)


def fire_loop(rng):
    """Steady flame for breath, spin and braziers. Built on a circle, so it has no seam."""
    n = secs(5.0)
    low = band_noise(n, rng, 60, 260) * turbulence(n, rng, 9.0, 0.45)
    mid = band_noise(n, rng, 280, 1300) * turbulence(n, rng, 16.0, 0.38)
    lick = band_noise(n, rng, 700, 2600) * turbulence(n, rng, 5.0, 0.7)
    hiss = band_noise(n, rng, 3500, 10000) * turbulence(n, rng, 24.0, 0.5)
    pops = crackle(n, rng, 26.0, 900, 6500, loop=True) + 1.6 * crackle(n, rng, 3.0, 500, 1800, loop=True)
    return add_room(0.95 * low + mid + 0.5 * lick + 0.3 * hiss + 0.5 * pops, room(0.3, rng, 3000), 0.15, loop=True)


def overheat(rng):
    """The meter blows: a pressure pop, steam venting down in pitch, a sagging groan and dying embers."""
    n = secs(1.7)
    vent = moving_noise(n, rng, curve(n, [(0, 6500), (0.2, 5200), (0.6, 2600), (1, 1300)]), 0.7)
    vent *= turbulence(n, rng, 38.0, 0.3) * decay(n, 0.05, 0.42)
    fire = flame(n, rng, curve(n, [(0, 1700), (0.15, 900), (1, 260)]), 1.2) * decay(n, 0.008, 0.26, 0.85)
    x = 0.75 * vent + fire
    t = times(n)
    groan = np.cumsum(70 + 75 * np.exp(-t / 0.35)) / SR * 2 * np.pi
    x += 0.5 * np.tanh(2.2 * np.sin(groan) + 0.8 * np.sin(1.503 * groan)) * decay(n, 0.03, 0.3) * turbulence(n, rng, 20.0, 0.2)
    place(x, click(secs(0.04), rng, 900, 8000, 0.006), 0.0, 2.4)
    place(x, thump(secs(0.7), 150, 38, 0.05, 0.2, 0.0015, 2.2), 0.0, 2.3)
    x += crackle(n, rng, curve(n, [(0, 120), (0.3, 70), (1, 6)])) * 0.6
    return add_room(saturate(x, 0.9), room(0.6, rng, 4500), 0.25)


def nova(rng):
    """A big blast: hard front, deep boom, a fireball that swells outward and rolls away."""
    n = secs(rng.uniform(1.35, 1.6))
    size = rng.uniform(0.92, 1.08)
    ball = flame(n, rng, curve(n, [(0, 300 * size), (0.1, 1500 * size), (0.35, 700 * size), (1, 190)]),
                 curve(n, [(0, 0.9), (0.12, 1.5), (1, 1.0)]), 0.32) * decay(n, 0.035, 0.27, 0.9)
    roll = band_noise(n, rng, 40, 170) * turbulence(n, rng, 8.0, 0.5) * decay(n, 0.12, 0.42)
    x = ball + 0.9 * roll
    place(x, click(secs(0.05), rng, 500, 6500, 0.008), 0.0, 2.2)
    place(x, thump(secs(0.9), 165 * size, 36 * size, 0.045, 0.24, 0.0015, 2.4), 0.0, 2.9)
    x += crackle(n, rng, curve(n, [(0, 30), (0.2, 85), (0.6, 35), (1, 4)]), 700, 5500) * 0.6
    return add_room(saturate(x, 1.0), room(0.75, rng, 3500), 0.28)


def hit_light(rng):
    """A clean strike: snap, short slap, small knock. Sits under every element's own impact."""
    n = secs(0.24)
    size = rng.uniform(0.86, 1.18)
    x = moving_noise(n, rng, curve(n, [(0, 2600 * size), (0.2, 1300 * size), (1, 500)]), 1.0) * decay(n, 0.0006, rng.uniform(0.016, 0.026))
    place(x, click(secs(0.012), rng, 2200, 10000, 0.0016), 0.0, 1.8)
    x += modes(n, [(285 * size, 1.0, 0.03), (505 * size, 0.7, 0.02), (840 * size, 0.45, 0.012)], rng, 0.05) * 0.75
    x += thump(n, 230 * size, 88 * size, 0.014, 0.042, 0.0008, 1.8) * 1.4
    return add_room(x, room(0.2, rng, 5000, 0.004), 0.2)


def hit_heavy(rng):
    """A blow that moves you: a doubled crack, crunching mid, a driven low drop and a short room."""
    n = secs(rng.uniform(0.55, 0.65))
    size = rng.uniform(0.9, 1.12)
    crunch = moving_noise(n, rng, curve(n, [(0, 1900 * size), (0.15, 750 * size), (1, 220)]), 1.3)
    x = crunch * decay(n, 0.0008, 0.065, 0.85) * turbulence(n, rng, 60.0, 0.3)
    place(x, click(secs(0.02), rng, 1000, 8500, 0.003), 0.0, 2.4)
    place(x, click(secs(0.03), rng, 500, 4500, 0.007), rng.uniform(0.011, 0.019), 1.4)
    x += modes(n, [(176 * size, 1.0, 0.05), (297 * size, 0.7, 0.035), (462 * size, 0.5, 0.022)], rng, 0.05) * 0.9
    x += thump(n, 190 * size, 41 * size, 0.032, 0.15, 0.001, 2.6) * 2.5
    x += crackle(n, rng, curve(n, [(0, 0), (0.06, 110), (0.3, 0), (1, 0)]), 500, 2600) * 0.45
    return add_room(saturate(x, 1.2), room(0.45, rng, 3500), 0.26)


def land(rng):
    """Feet meeting ground: heel, then toe, with a scuff of dust."""
    n = secs(0.34)
    size = rng.uniform(0.9, 1.15)
    x = np.zeros(n)
    for at, gain in ((0.0, 1.0), (rng.uniform(0.02, 0.042), rng.uniform(0.35, 0.6))):
        place(x, thump(secs(0.2), 140 * size, 60 * size, 0.018, 0.045, 0.002, 1.5), at, 1.5 * gain)
        place(x, band_noise(secs(0.12), rng, 160, 1100) * decay(secs(0.12), 0.001, 0.018), at, 1.0 * gain)
    scuff = band_noise(n, rng, 900, 4200) * decay(n, 0.02, 0.05) * turbulence(n, rng, 60.0, 0.5)
    return add_room(x + 0.28 * scuff, room(0.18, rng, 3000, 0.004), 0.16)


def whoosh(rng):
    """Something fast going past: air that rises, peaks and falls away, with a thin whistling edge."""
    n = secs(rng.uniform(0.34, 0.46))
    peak = rng.uniform(0.34, 0.46)
    top = rng.uniform(1500, 2300)
    path = [(0, 0.22), (peak, 1.0), (1, 0.3)]
    center = curve(n, path) * top
    x = moving_noise(n, rng, center, 0.75) + 0.45 * moving_noise(n, rng, center * 2.1, 0.16) + 0.6 * band_noise(n, rng, 120, 420)
    shape = curve(n, [(0, 0), (peak * 0.55, 0.28), (peak, 1.0), (peak + 0.2, 0.42), (1, 0)])
    return add_room(x * shape * turbulence(n, rng, 32.0, 0.14), room(0.2, rng, 5000), 0.12)


def gong(n, rng, base, bright=1.0):
    """Temple gong: inharmonic partials; the high ones bloom late and die first."""
    t = times(n)
    out = np.zeros(n)
    for ratio, gain, tau, bloom in ((1.0, 1.0, 1.5, 0.004), (1.51, 0.5, 1.2, 0.01), (2.02, 0.55, 1.0, 0.02), (2.74, 0.4, 0.8, 0.05),
                                    (3.55, 0.34, 0.65, 0.09), (4.63, 0.26, 0.5, 0.13), (5.92, 0.2, 0.42, 0.16), (7.4, 0.14, 0.34, 0.18)):
        for side in (-1, 1):   # two close partials beat against each other: the shimmer
            freq = base * ratio * (1 + side * rng.uniform(0.0008, 0.0028))
            out += 0.5 * gain * (bright if ratio > 2.5 else 1.0) * (1 - np.exp(-t / bloom)) * np.exp(-t / tau) * np.sin(2 * np.pi * freq * t)
    return out


def ko_sting(rng):
    """The round is over: a great drum struck twice as one, a gong opening behind it. Stereo, tuned to the music's D."""
    n = secs(3.8)
    drum = thump(n, 200, 55, 0.03, 0.34, 0.001, 2.6) * 2.6 + thump(n, 120, 36.7, 0.06, 0.5, 0.002, 1.5) * 1.3
    place(drum, click(secs(0.03), rng, 400, 6500, 0.006), 0.0, 2.6)
    place(drum, click(secs(0.03), rng, 300, 3500, 0.01), 0.021, 1.5)
    drum += modes(n, [(117, 0.9, 0.12), (171, 0.6, 0.09), (236, 0.45, 0.06)], rng, 0.02)
    ring = gong(n, rng, 146.83)
    wash = band_noise(n, rng, 2500, 9000) * decay(n, 0.09, 0.4) * 0.12
    sides = []
    for _ in range(2):
        x = saturate(drum, 1.0) + 0.75 * ring + wash
        sides.append(add_room(x, room(1.3, rng, 3500, 0.012), 0.3))
    m = min(len(s) for s in sides)
    return np.stack([s[:m] for s in sides], axis=1)


# name -> (design, number of variants)
SOUNDS = {
    "fire_burst": (fire_burst, 5),
    "fire_impact": (fire_impact, 4),
    "fire_loop": (fire_loop, 1),
    "overheat": (overheat, 1),
    "nova": (nova, 3),
    "hit_light": (hit_light, 5),
    "hit_heavy": (hit_heavy, 4),
    "land": (land, 4),
    "whoosh": (whoosh, 5),
    "ko_sting": (ko_sting, 1),
}
