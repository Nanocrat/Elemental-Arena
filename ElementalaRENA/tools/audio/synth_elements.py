"""Sound designs for Water (and ice), Earth, Air, Lightning, Shadow and Steel.

Each element is built from its own raw material, so they stay apart even when the shape of a hit is the same:
water = rising bubbles and foam, ice = glassy chimes, earth = many knocking stones, air = breath and hollow
whistles with no hard edge, lightning = irregular bursts of sparks over a mains-like buzz, shadow = muffled,
backwards and falling, steel = long inharmonic ringing.
"""
import numpy as np

from synth_core import (SR, add_room, band_noise, click, crackle, curve, decay, filt, modes, moving_noise, room,
                        saturate, secs, thump, times, turbulence)
from synth_sfx import place


def scatter(n, rng, rate, grain, loop=False):
    """Random events: `rate` per second (number or curve); grain(rng) returns one short sound."""
    out = np.zeros(n)
    chance = np.broadcast_to(rate, (n,)) / SR
    for start in np.flatnonzero(rng.random(n) < chance):
        part = grain(rng)
        index = start + np.arange(len(part))
        if loop:
            np.add.at(out, index % n, part)
        else:
            keep = index < n
            out[index[keep]] += part[keep]
    return out


def arch(n, peak, sharp=1.0):
    """Rises to 1 at `peak` (fraction of length) and falls back to 0, smoothly."""
    return curve(n, [(0, 0), (peak, 1), (1, 0)]) ** sharp


def circle(seconds):
    """Length and clock for a seamless loop: moving_noise only closes on itself over whole 256-sample hops."""
    n = round(seconds * SR / 256) * 256
    return n, np.arange(n) / n * seconds


# ------------------------------------------------------------ water

def bubble(low, high):
    def grain(rng):
        freq = low * (high / low) ** rng.random()
        tau = 0.012 * (1000.0 / freq) ** 1.15
        n = int(tau * 6 * SR)
        t = times(n)
        rise = rng.uniform(1.0, 5.0)
        x = np.sin(2 * np.pi * freq * (t + rise * t * t)) * np.exp(-t / tau) * np.minimum(t / 0.0012, 1.0)
        return x * min(rng.pareto(2.5) + 0.25, 2.0)
    return grain


def foam(n, rng, rate=26.0):
    """Fizzing spray: thousands of tiny drops, heard as uneven hiss."""
    return band_noise(n, rng, 1800, 7500) * turbulence(n, rng, rate, 0.6)


def water_splash(rng):
    n = secs(rng.uniform(0.7, 0.9))
    size = rng.uniform(0.88, 1.14)
    slap = moving_noise(n, rng, curve(n, [(0, 700 * size), (0.08, 1700 * size), (0.4, 900 * size), (1, 420)]), 0.95) * decay(n, 0.008, 0.11, 0.8)
    x = slap + 0.45 * foam(n, rng) * curve(n, [(0, 0.1), (0.14, 1), (0.5, 0.35), (1, 0)])
    x += 0.95 * scatter(n, rng, curve(n, [(0, 20), (0.12, 95), (0.5, 50), (1, 5)]), bubble(420 * size, 2400 * size))
    place(x, thump(secs(0.25), 95 * size, 190 * size, 0.05, 0.05, 0.006), 0.0, 1.0)   # cavity closing: pitch goes up
    return add_room(x, room(0.35, rng, 4500), 0.2)


def water_impact(rng):
    """A wet slap: flat smack, a gulp, drops thrown off."""
    n = secs(rng.uniform(0.46, 0.58))
    size = rng.uniform(0.88, 1.15)
    x = moving_noise(n, rng, curve(n, [(0, 1900 * size), (0.15, 950 * size), (1, 450)]), 0.9) * decay(n, 0.0015, 0.045, 0.85) * 1.3
    place(x, click(secs(0.03), rng, 700, 5500, 0.004), 0.0, 1.6)
    gulp = secs(0.2)
    t = times(gulp)
    place(x, np.sin(2 * np.pi * np.cumsum(180 * size + 520 * size * (t / 0.2) ** 1.6) / SR) * decay(gulp, 0.004, 0.05), 0.012, 1.1)
    x += 0.8 * scatter(n, rng, curve(n, [(0, 40), (0.2, 100), (1, 4)]), bubble(600 * size, 3000 * size))
    x += 0.32 * foam(n, rng) * decay(n, 0.02, 0.1)
    place(x, thump(secs(0.25), 165 * size, 72 * size, 0.02, 0.05, 0.001, 1.4), 0.0, 1.2)
    return add_room(x, room(0.3, rng, 4500), 0.2)


def whip_crack(rng):
    """The water whip: a hissing lash that ends in a wet snap."""
    n = secs(rng.uniform(0.42, 0.52))
    size = rng.uniform(0.9, 1.12)
    snap_at = rng.uniform(0.055, 0.08)
    lash = moving_noise(n, rng, curve(n, [(0, 500), (0.15, 3400 * size), (0.35, 1500 * size), (1, 600)]), 0.55)
    x = lash * curve(n, [(0, 0), (0.14, 1), (0.3, 0.35), (1, 0)])
    place(x, click(secs(0.05), rng, 1500, 9500, 0.006), snap_at, 2.6)
    place(x, modes(secs(0.06), [(1250 * size, 1.0, 0.009), (2100 * size, 0.7, 0.006)], rng, 0.05), snap_at, 1.0)
    drops = scatter(n, rng, curve(n, [(0, 0), (0.16, 0), (0.24, 130), (0.6, 40), (1, 0)]), bubble(700 * size, 3200 * size))
    x += 0.75 * drops + 0.3 * foam(n, rng) * curve(n, [(0, 0), (0.18, 0.9), (1, 0)])
    return add_room(x, room(0.28, rng, 5000), 0.2)


def geyser(rng):
    """Pressure gives way, then a column of water roars up and rains back."""
    n = secs(1.7)
    size = rng.uniform(0.92, 1.08)
    column = moving_noise(n, rng, curve(n, [(0, 260), (0.12, 1500 * size), (0.4, 1050 * size), (1, 500)]), 1.15)
    x = column * turbulence(n, rng, 22.0, 0.3) * decay(n, 0.05, 0.36, 1.2)
    x += 0.5 * foam(n, rng) * curve(n, [(0, 0.1), (0.2, 1), (0.6, 0.5), (1, 0)])
    x += scatter(n, rng, curve(n, [(0, 90), (0.15, 40), (0.45, 80), (1, 10)]), bubble(220, 1700)) * 0.9
    x += 0.8 * band_noise(n, rng, 60, 240) * decay(n, 0.02, 0.25)
    place(x, thump(secs(0.6), 130 * size, 46 * size, 0.05, 0.16, 0.003, 1.8), 0.0, 2.2)
    return add_room(saturate(x, 0.8), room(0.6, rng, 4500), 0.24)


def water_wave(rng):
    """A rolling wave under the surfer: long heave, curling crest, foam sliding away."""
    n = secs(1.35)
    size = rng.uniform(0.9, 1.1)
    x = moving_noise(n, rng, curve(n, [(0, 300), (0.3, 1200 * size), (0.6, 800 * size), (1, 350)]), 1.1) * arch(n, 0.3)
    x += 0.7 * band_noise(n, rng, 90, 380) * arch(n, 0.35) * turbulence(n, rng, 7.0, 0.35)
    x += 0.5 * foam(n, rng, 14.0) * curve(n, [(0, 0), (0.45, 1), (1, 0)])
    x += 0.8 * scatter(n, rng, curve(n, [(0, 25), (0.4, 75), (1, 8)]), bubble(320, 1800))
    return add_room(x, room(0.5, rng, 4000), 0.22)


def water_heal(rng):
    """Clear water closing over a wound: a rising run of soft drops in the music's scale."""
    n = secs(1.8)
    x = 0.35 * moving_noise(n, rng, curve(n, [(0, 500), (0.6, 1500), (1, 900)]), 0.6) * arch(n, 0.35)
    for index, freq in enumerate((293.7, 392.0, 440.0, 587.3, 784.0, 880.0, 1174.7)):
        m = secs(0.7)
        t = times(m)
        drop = np.sin(2 * np.pi * freq * (t + 0.02 * np.exp(-t / 0.01) * -0.3)) + 0.25 * np.sin(4 * np.pi * freq * t)
        place(x, drop * decay(m, 0.004, 0.13), 0.05 + index * 0.13 + rng.uniform(-0.012, 0.012), 0.6)
    x += 0.4 * scatter(n, rng, curve(n, [(0, 30), (0.5, 45), (1, 5)]), bubble(500, 2200)) + 0.12 * foam(n, rng) * arch(n, 0.4)
    return add_room(x, room(1.0, rng, 5000, 0.015), 0.35)


def water_ultimate(rng):
    """The tide comes in: a sea-deep swell that breaks over everything."""
    n = secs(3.0)
    surge = curve(n, [(0, 0.55), (0.06, 1.0), (0.2, 0.55), (0.42, 0.9), (1, 0)])
    x = moving_noise(n, rng, curve(n, [(0, 320), (0.1, 900), (0.42, 1300), (1, 380)]), 1.3) * surge
    x += 1.1 * band_noise(n, rng, 45, 200) * surge * turbulence(n, rng, 6.0, 0.4)
    x += 0.5 * foam(n, rng, 12.0) * curve(n, [(0, 0.2), (0.45, 1), (1, 0)])
    x += 0.9 * scatter(n, rng, curve(n, [(0, 80), (0.3, 50), (0.5, 90), (1, 6)]), bubble(200, 1700))
    place(x, thump(secs(1.2), 120, 38, 0.07, 0.3, 0.003, 2.0), 0.0, 2.6)
    return add_room(saturate(x, 0.9), room(1.1, rng, 4000), 0.3)


# ------------------------------------------------------------ ice

def glass(low, high, ring=0.05):
    """One splinter of ice: a bright inharmonic ping."""
    def grain(rng):
        freq = low * (high / low) ** rng.random()
        tau = ring * rng.uniform(0.3, 1.2) * (3000 / freq) ** 0.5
        n = int(tau * 6 * SR)
        t = times(n)
        x = sum(g * np.sin(2 * np.pi * freq * r * t) * np.exp(-t * (1 + k) / tau) for k, (r, g) in enumerate(((1.0, 1.0), (2.32, 0.5), (3.87, 0.25))) if freq * r < 16000)
        return x * min(rng.pareto(2.2) + 0.2, 1.8)
    return grain


def ice_cast(rng):
    """Frost forming fast: a cold rising hiss strung with glass."""
    n = secs(rng.uniform(0.55, 0.7))
    x = 0.8 * moving_noise(n, rng, curve(n, [(0, 1800), (0.3, 5200), (1, 3800)]), 0.45) * curve(n, [(0, 0.1), (0.13, 1), (0.4, 0.3), (1, 0)])
    x += 0.9 * scatter(n, rng, curve(n, [(0, 90), (0.25, 80), (1, 4)]), glass(1700, 6500, 0.05))
    place(x, modes(secs(0.4), [(1480, 1.0, 0.09), (2217, 0.7, 0.07), (3520, 0.4, 0.05)], rng, 0.04), 0.01, 0.8)
    place(x, thump(secs(0.15), 260, 130, 0.02, 0.03), 0.0, 0.6)
    return add_room(x, room(0.5, rng, 8000), 0.28)


def ice_freeze(rng):
    """Water locking solid: creaks that tighten and close with a knock."""
    n = secs(0.95)
    crack = scatter(n, rng, curve(n, [(0, 60), (0.35, 130), (0.5, 25), (1, 3)]), lambda r: click(secs(0.02), r, 1300, 8000, 0.0018) * r.uniform(0.3, 1.2))
    x = crack + 0.7 * scatter(n, rng, curve(n, [(0, 30), (0.4, 70), (1, 6)]), glass(1300, 5000, 0.08))
    t = times(n)
    creak = np.sin(2 * np.pi * np.cumsum(420 + 900 * np.clip(t / 0.4, 0, 1) ** 2) / SR) * (rng.random(n) * 0.2 + 0.8)
    x += 0.35 * creak * curve(n, [(0, 0), (0.3, 1), (0.42, 0), (1, 0)]) * turbulence(n, rng, 50, 0.5)
    place(x, modes(secs(0.4), [(330, 1.0, 0.04), (890, 0.8, 0.05), (1770, 0.7, 0.09), (2950, 0.4, 0.07)], rng, 0.04), 0.4, 1.2)
    place(x, thump(secs(0.25), 180, 80, 0.02, 0.05), 0.4, 1.2)
    return add_room(x, room(0.6, rng, 8000), 0.28)


def ice_shatter(rng):
    """A block of ice breaking: a thick crack, then a sheet of falling glass."""
    n = secs(rng.uniform(1.0, 1.2))
    size = rng.uniform(0.9, 1.1)
    x = moving_noise(n, rng, curve(n, [(0, 4200 * size), (0.2, 2800 * size), (1, 2200)]), 0.9) * decay(n, 0.0008, 0.05, 0.8)
    place(x, click(secs(0.03), rng, 900, 11000, 0.004), 0.0, 2.8)
    place(x, modes(secs(0.2), [(420 * size, 1.0, 0.025), (980 * size, 0.8, 0.03), (1660 * size, 0.6, 0.035)], rng, 0.05), 0.0, 1.0)
    x += 0.95 * scatter(n, rng, curve(n, [(0, 220), (0.15, 130), (0.5, 45), (1, 3)]), glass(1900 * size, 8000, 0.06))
    place(x, thump(secs(0.3), 190 * size, 66 * size, 0.02, 0.06, 0.001, 1.8), 0.0, 1.6)
    return add_room(x, room(0.6, rng, 9000), 0.26)


def ice_skate_loop(rng):
    """Blades on ice: one long stroke per foot, 2 seconds round, no seam."""
    n, t = circle(3.2)
    stroke = np.zeros(n)
    for index in range(4):
        phase = ((t - index * 0.8 - rng.uniform(-0.03, 0.03)) % 3.2) / 0.8
        stroke += np.where(phase < 1.15, np.sin(np.pi * np.clip(phase / 1.15, 0, 1)) ** 2 * (1 - 0.4 * phase), 0) * (1.0 if index % 2 else 0.8)
    x = moving_noise(n, rng, 2600 + 1500 * stroke, 0.4, loop=True) * (0.12 + stroke) * turbulence(n, rng, 70.0, 0.25)
    x += 0.35 * band_noise(n, rng, 280, 900) * (0.1 + stroke)
    x += 0.16 * scatter(n, rng, 9.0, glass(2500, 7000, 0.03), loop=True)
    return add_room(x, room(0.35, rng, 7000), 0.15, loop=True)


# ------------------------------------------------------------ earth

def stone(low, high):
    """One stone knocking on another: a few close, dead modes."""
    def grain(rng):
        freq = low * (high / low) ** rng.random()
        n = secs(0.05)
        x = modes(n, [(freq, 1.0, 0.007), (freq * rng.uniform(1.4, 1.7), 0.7, 0.005), (freq * rng.uniform(2.2, 2.9), 0.4, 0.003)])
        return (x + 0.5 * click(n, rng, freq, min(freq * 5, 9000), 0.002)) * min(rng.pareto(2.0) + 0.2, 2.2)
    return grain


def grind(n, rng, low=70, high=600, rate=34.0):
    """Rock dragging over rock: rough, uneven low noise."""
    return band_noise(n, rng, low, high) * np.maximum(turbulence(n, rng, rate, 0.75) - 0.35, 0.0)


def rock_crack(rng):
    n = secs(rng.uniform(0.62, 0.8))
    size = rng.uniform(0.86, 1.16)
    x = moving_noise(n, rng, curve(n, [(0, 1500 * size), (0.12, 620 * size), (1, 230)]), 1.1) * decay(n, 0.0008, 0.045, 0.8) * 0.85
    for at, gain in ((0.0, 1.0), (rng.uniform(0.018, 0.035), 0.7), (rng.uniform(0.05, 0.085), 0.45)):   # stone splits in steps
        place(x, click(secs(0.03), rng, 450, 5500, 0.004), at, 2.0 * gain)
        place(x, modes(secs(0.15), [(148 * size, 1.0, 0.03), (263 * size, 0.8, 0.022), (431 * size, 0.6, 0.014)], rng, 0.08), at, 1.9 * gain)
    x += 1.15 * scatter(n, rng, curve(n, [(0, 0), (0.1, 90), (0.45, 45), (0.72, 0), (1, 0)]), stone(260 * size, 1900 * size))
    place(x, thump(secs(0.4), 130 * size, 44 * size, 0.03, 0.085, 0.001, 2.0), 0.0, 2.0)
    return add_room(saturate(x, 0.9), room(0.35, rng, 2800), 0.22)


def stone_slide(rng):
    n = secs(rng.uniform(0.85, 1.0))
    x = 1.3 * grind(n, rng, 80, 700) * curve(n, [(0, 0.2), (0.12, 1), (0.6, 0.7), (1, 0)])
    x += 0.7 * scatter(n, rng, curve(n, [(0, 90), (0.5, 70), (1, 10)]), stone(300, 1700)) * curve(n, [(0, 1), (0.7, 0.8), (1, 0.2)])
    x += 0.6 * band_noise(n, rng, 35, 110) * arch(n, 0.3)
    place(x, thump(secs(0.25), 105, 52, 0.03, 0.06, 0.002, 1.8), 0.0, 1.4)
    return add_room(x, room(0.35, rng, 2500), 0.18)


def earth_rumble(rng):
    n = secs(1.7)
    swell = curve(n, [(0, 0.3), (0.12, 1), (0.45, 0.6), (1, 0)])
    x = 1.5 * band_noise(n, rng, 32, 120) * swell * turbulence(n, rng, 11.0, 0.45)
    x += 0.7 * grind(n, rng, 100, 420, 18.0) * swell + 0.35 * scatter(n, rng, curve(n, [(0, 25), (0.3, 35), (1, 4)]), stone(180, 900))
    return add_room(saturate(x, 1.2), room(0.6, rng, 1800), 0.2)


def wall_rise(rng):
    """A slab forced up out of the ground, stopping dead."""
    n = secs(1.15)
    stop = 0.55
    x = 1.4 * grind(n, rng, 70, 800, 40.0) * curve(n, [(0, 0.4), (0.25, 1), (stop, 0.9), (stop + 0.05, 0.12), (1, 0)])
    x += 0.8 * band_noise(n, rng, 32, 110) * curve(n, [(0, 0.5), (0.3, 1), (stop + 0.1, 0.4), (1, 0)])
    x += 0.7 * scatter(n, rng, curve(n, [(0, 80), (stop, 70), (1, 6)]), stone(240, 1500))
    place(x, thump(secs(0.5), 125, 42, 0.03, 0.1, 0.001, 2.2), 0.0, 2.0)
    place(x, thump(secs(0.45), 105, 48, 0.02, 0.09, 0.001, 2.0), stop * 1.15, 1.8)
    place(x, modes(secs(0.2), [(132, 1.0, 0.04), (221, 0.8, 0.03), (377, 0.5, 0.02)], rng, 0.05), stop * 1.15, 1.2)
    return add_room(saturate(x, 0.9), room(0.45, rng, 2500), 0.22)


def boulder_impact(rng):
    n = secs(rng.uniform(1.0, 1.2))
    size = rng.uniform(0.92, 1.08)
    x = moving_noise(n, rng, curve(n, [(0, 900 * size), (0.15, 380 * size), (1, 150)]), 1.3) * decay(n, 0.001, 0.12, 0.85) * 1.2
    place(x, click(secs(0.04), rng, 350, 4500, 0.007), 0.0, 2.4)
    x += modes(n, [(94 * size, 1.0, 0.07), (151 * size, 0.8, 0.05), (247 * size, 0.6, 0.035), (389 * size, 0.4, 0.02)], rng, 0.05) * 1.4
    x += thump(n, 145 * size, 33 * size, 0.04, 0.22, 0.001, 2.4) * 2.7
    x += 0.9 * scatter(n, rng, curve(n, [(0, 0), (0.08, 80), (0.4, 40), (0.7, 0), (1, 0)]), stone(190, 1300))
    return add_room(saturate(x, 1.0), room(0.55, rng, 2300), 0.24)


def earth_ultimate(rng):
    """The ground opens: a deep fracture running away into the distance."""
    n = secs(3.0)
    x = 1.4 * band_noise(n, rng, 30, 115) * curve(n, [(0, 0.6), (0.08, 1), (0.5, 0.6), (1, 0)]) * turbulence(n, rng, 9.0, 0.45)
    x += 0.9 * grind(n, rng, 80, 600, 24.0) * curve(n, [(0, 0.5), (0.3, 1), (1, 0)])
    for index in range(7):
        x = place(x, rock_crack(rng), 0.0 if index == 0 else 0.12 + index * 0.17, 1.4 * 0.78 ** index)
    x += 0.7 * scatter(n, rng, curve(n, [(0, 30), (0.4, 70), (1, 5)]), stone(180, 1400))
    place(x, thump(secs(1.2), 130, 31, 0.06, 0.32, 0.001, 2.4), 0.0, 3.2)
    return add_room(saturate(x, 1.0), room(1.0, rng, 2200), 0.28)


# ------------------------------------------------------------ air

def breath(n, rng, path, hollow=0.5):
    """Moving air with a hollow, almost sung note inside it: two whistling bands a fifth apart."""
    x = moving_noise(n, rng, path, 0.6)
    return x + hollow * (moving_noise(n, rng, path * 1.02, 0.07) + 0.6 * moving_noise(n, rng, path * 1.5, 0.06))


def wind_gust(rng):
    n = secs(rng.uniform(0.75, 0.95))
    size = rng.uniform(0.86, 1.16)
    peak = rng.uniform(0.18, 0.28)
    path = curve(n, [(0, 330 * size), (peak, 980 * size), (0.6, 620 * size), (1, 360 * size)])
    x = breath(n, rng, path, 0.55) * turbulence(n, rng, 11.0, 0.25) * arch(n, peak)
    x += 0.6 * band_noise(n, rng, 2500, 10000) * arch(n, peak) ** 1.5 + 0.35 * band_noise(n, rng, 90, 260) * arch(n, peak + 0.1)
    return add_room(x, room(0.5, rng, 5000), 0.24)


def air_impact(rng):
    """A punch of pressure: a soft-edged "puh" with a hollow note falling away."""
    n = secs(rng.uniform(0.42, 0.52))
    size = rng.uniform(0.88, 1.14)
    path = curve(n, [(0, 1500 * size), (0.2, 760 * size), (1, 330 * size)])
    x = breath(n, rng, path, 0.8) * decay(n, 0.007, 0.075, 0.9)
    x += 0.8 * band_noise(n, rng, 2800, 11000) * decay(n, 0.005, 0.05)
    place(x, thump(secs(0.25), 230 * size, 95 * size, 0.03, 0.045, 0.005), 0.0, 1.3)
    return add_room(x, room(0.4, rng, 5500), 0.26)


def air_dash(rng):
    """Gone on the wind: a quick inhale and a long silky exhale."""
    n = secs(rng.uniform(0.6, 0.72))
    size = rng.uniform(0.9, 1.12)
    path = curve(n, [(0, 520 * size), (0.2, 1900 * size), (1, 480 * size)])
    x = breath(n, rng, path, 0.5) * curve(n, [(0, 0), (0.17, 1), (0.4, 0.4), (1, 0)])
    x += 0.4 * band_noise(n, rng, 3000, 11000) * curve(n, [(0, 0), (0.14, 1), (0.5, 0.2), (1, 0)])
    return add_room(x, room(0.45, rng, 6000), 0.24)


def air_pop(rng):
    """The vacuum lets go: air rushes in, claps shut and blows out."""
    n = secs(1.0)
    size = rng.uniform(0.92, 1.1)
    x = np.zeros(n)
    place(x, moving_noise(secs(0.1), rng, curve(secs(0.1), [(0, 500), (1, 2200)]), 0.5) * curve(secs(0.1), [(0, 0), (0.92, 1), (1, 0)]), 0.0, 0.7)
    out = secs(0.85)
    path = curve(out, [(0, 1900 * size), (0.12, 800 * size), (1, 260 * size)])
    place(x, breath(out, rng, path, 0.6) * decay(out, 0.004, 0.16, 0.85), 0.1, 1.2)
    place(x, thump(secs(0.4), 260 * size, 62 * size, 0.03, 0.09, 0.003, 1.3), 0.1, 2.0)
    return add_room(x, room(0.55, rng, 5000), 0.28)


def cyclone_loop(rng):
    """A funnel turning past you about once a second. Seamless."""
    n, t = circle(5.0)
    turn = 0.5 + 0.5 * np.sin(2 * np.pi * 5 * t / 5.0 + 0.6 * np.sin(2 * np.pi * t / 5.0))
    path = (480 + 420 * turn) * (1 + 0.12 * np.sin(2 * np.pi * 2 * t / 5.0))
    x = moving_noise(n, rng, path, 0.55, loop=True) + 0.5 * moving_noise(n, rng, path * 1.5, 0.07, loop=True)
    x = x * (0.45 + 0.55 * turn) * turbulence(n, rng, 13.0, 0.22)
    x += 0.6 * band_noise(n, rng, 60, 220) * turbulence(n, rng, 6.0, 0.35) + 0.45 * band_noise(n, rng, 2600, 9000) * turn ** 2
    return add_room(x, room(0.5, rng, 4500), 0.18, loop=True)


def levitate_loop(rng):
    """Standing on air: a steady soft breath with a slow hollow chord. Seamless."""
    n, t = circle(4.0)
    sway = np.sin(2 * np.pi * t / 4.0)
    x = moving_noise(n, rng, 620 + 90 * sway, 0.5, loop=True) * turbulence(n, rng, 5.0, 0.2)
    for freq, gain in ((587.3, 0.5), (880.0, 0.35), (1174.7, 0.18)):
        x += gain * moving_noise(n, rng, np.full(n, freq), 0.03, loop=True) * (0.8 + 0.2 * np.sin(2 * np.pi * 2 * t / 4.0 + freq))
    return add_room(x + 0.35 * band_noise(n, rng, 3500, 9000), room(0.6, rng, 6000), 0.2, loop=True)


def air_ultimate(rng):
    """The typhoon wakes: a great breath drawn, held, and let go as a howl."""
    n = secs(3.0)
    path = curve(n, [(0, 380), (0.09, 1150), (0.25, 520), (0.55, 900), (1, 300)])
    x = breath(n, rng, path, 0.9) * curve(n, [(0, 0.25), (0.07, 1), (0.25, 0.5), (0.5, 0.75), (1, 0)]) * turbulence(n, rng, 8.0, 0.25)
    x += 0.7 * band_noise(n, rng, 50, 230) * curve(n, [(0, 0.4), (0.1, 1), (1, 0)]) + 0.6 * band_noise(n, rng, 2800, 10000) * arch(n, 0.12)
    place(x, thump(secs(1.0), 150, 48, 0.07, 0.25, 0.006, 1.4), 0.0, 2.2)
    return add_room(x, room(1.3, rng, 4500), 0.34)


# ------------------------------------------------------------ lightning

def sparks(n, rng, rate, bright=1.0):
    """Electric arcing: tight runs of near-single-sample clicks at uneven spacing."""
    out = np.zeros(n)
    chance = np.broadcast_to(rate, (n,)) / SR
    for start in np.flatnonzero(rng.random(n) < chance):
        gap = rng.uniform(0.0006, 0.003)
        at, level = float(start), min(rng.pareto(2.0) + 0.3, 2.5)
        for _ in range(rng.integers(3, 14)):
            if at >= n - 2:
                break
            out[int(at)] += level * rng.choice((-1.0, 1.0))
            at += gap * SR * rng.uniform(0.6, 1.5)
            level *= 0.86
    high = filt(out, "high", 1400)
    return high * bright * 2.5 + 0.8 * filt(out, "bandpass", [500, 2500])


def buzz(n, rng, freq, wander=0.05):
    """Hard-edged hum, slightly unstable, like a transformer about to go."""
    drift = freq * turbulence(n, rng, 30.0, wander)
    phase = np.cumsum(drift) / SR
    saw = np.zeros(n)
    base = float(np.max(freq))
    for k in range(1, int(9000 / base)):
        saw += np.sin(2 * np.pi * k * phase + 0.7 * k * k % 6.28) / k ** 0.75
    return saw / (saw.std() + 1e-9)


def zap(rng):
    n = secs(rng.uniform(0.32, 0.44))
    size = rng.uniform(0.86, 1.18)
    t = times(n)
    x = 0.55 * buzz(n, rng, (95 + 240 * np.exp(-t / 0.03)) * size) * decay(n, 0.0006, 0.05, 0.8)
    x += sparks(n, rng, curve(n, [(0, 230), (0.25, 110), (0.85, 0), (1, 0)])) * curve(n, [(0, 1), (0.6, 0.7), (1, 0.2)])
    place(x, click(secs(0.02), rng, 2000, 14000, 0.0018), 0.0, 3.0)
    x += 0.7 * band_noise(n, rng, 3000, 12000) * decay(n, 0.0004, 0.022)
    place(x, np.sin(2 * np.pi * np.cumsum(500 + 5200 * np.exp(-times(secs(0.08)) / 0.012)) / SR) * decay(secs(0.08), 0.0003, 0.016), 0.0, 1.0)
    return add_room(x, room(0.35, rng, 8000), 0.18)


def thunder(rng):
    """A bolt: tearing cracks almost on top of each other, then the sky rolling."""
    n = secs(rng.uniform(2.2, 2.6))
    x = np.zeros(n)
    at, gain = 0.0, 1.0
    for _ in range(6):
        place(x, click(secs(0.12), rng, 700, 12000, rng.uniform(0.008, 0.02)), at, 5.5 * gain)
        at += rng.uniform(0.012, 0.05)
        gain *= rng.uniform(0.65, 0.9)
    x += 1.5 * sparks(n, rng, curve(n, [(0, 260), (0.08, 90), (0.16, 0), (1, 0)]))
    x += moving_noise(n, rng, curve(n, [(0, 1900), (0.1, 500), (1, 120)]), 1.3) * decay(n, 0.001, 0.16, 0.75) * 1.2
    roll = band_noise(n, rng, 38, 230) * turbulence(n, rng, 7.0, 0.8) * curve(n, [(0, 0.2), (0.12, 1), (0.5, 0.5), (1, 0)])
    x += 0.85 * roll
    place(x, thump(secs(0.9), 140, 36, 0.04, 0.18, 0.001, 2.4), 0.0, 1.5)
    return add_room(saturate(x, 0.8), room(1.3, rng, 4500), 0.28)


def lightning_blink(rng):
    """Not here, then there: a suck of static, a snap, a snap."""
    n = secs(0.42)
    x = np.zeros(n)
    m = secs(0.075)
    place(x, (0.5 * buzz(m, rng, 140 + 500 * (times(m) / 0.075) ** 2) + band_noise(m, rng, 2500, 11000)) * np.linspace(0, 1, m) ** 2, 0.0, 0.8)
    for start, gain in ((0.075, 1.0), (0.075 + rng.uniform(0.045, 0.06), 0.75)):
        place(x, click(secs(0.05), rng, 1500, 14000, 0.005), start, 3.0 * gain)
        place(x, thump(secs(0.12), 320, 110, 0.015, 0.025), start, 1.0 * gain)
    x += sparks(n, rng, curve(n, [(0, 60), (0.2, 180), (0.5, 60), (1, 3)]))
    return add_room(x, room(0.4, rng, 8000), 0.22)


def electric_loop(rng):
    """Held charge: hum, fizz and restless arcs. Seamless."""
    n, t = circle(4.0)
    hum = sum(np.sin(2 * np.pi * 100 * k * t + k * k) / k ** 0.8 for k in range(1, 40))
    x = 0.5 * hum / hum.std() * turbulence(n, rng, 18.0, 0.3) * (0.85 + 0.15 * np.sin(2 * np.pi * 8 * t / 4.0))
    arcs = sparks(n, rng, 32.0)
    x += 1.2 * arcs + 0.3 * band_noise(n, rng, 3500, 12000) * turbulence(n, rng, 40.0, 0.6)
    return add_room(x, room(0.25, rng, 8000), 0.12, loop=True)


def lightning_ultimate(rng):
    """The storm answers: charge climbs for a heartbeat inside the first crack, then the sky falls."""
    n = secs(3.0)
    x = place(np.zeros(n), thunder(rng), 0.0, 1.0)
    x = x / np.abs(x).max()
    for at, gain in ((0.16, 0.8), (0.34, 0.9), (0.6, 0.6), (0.95, 0.35)):
        bolt = zap(rng)
        place(x, bolt / np.abs(bolt).max(), at + rng.uniform(-0.03, 0.03), gain)
    m = secs(1.4)
    place(x, buzz(m, rng, 55 + 50 * times(m)) * decay(m, 0.02, 0.4), 0.0, 0.12)
    return add_room(x, room(1.4, rng, 5000), 0.2)


# ------------------------------------------------------------ shadow

def murmur(n, rng, shift=1.0, fall=0.8):
    """A voice behind a wall: noise shaped by closed-mouth formants, sliding down."""
    slide = np.linspace(1.0, fall, n) * shift
    return (moving_noise(n, rng, 310 * slide, 0.2) + 0.7 * moving_noise(n, rng, 640 * slide, 0.14)
            + 0.28 * moving_noise(n, rng, 1150 * slide, 0.12))


def backwards(x, power=2.2):
    """Reversed swell: the sound arrives before it happens."""
    m = secs(0.006)   # stop fast, but without a click
    x = x[::-1] * np.linspace(0, 1, len(x)) ** power
    x[-m:] *= np.cos(np.linspace(0, np.pi / 2, m)) ** 2
    return x


def undertone(n, freq, fall, tau, attack=0.01):
    """Two low notes a tritone apart, sinking together."""
    t = times(n)
    slide = np.cumsum(freq * (fall + (1 - fall) * np.exp(-t / 0.12))) / SR
    return (np.tanh(1.8 * np.sin(2 * np.pi * slide)) + 0.6 * np.sin(2 * np.pi * 1.414 * slide)) * decay(n, attack, tau)


def shadow_whoosh(rng):
    n = secs(rng.uniform(0.5, 0.62))
    size = rng.uniform(0.88, 1.12)
    x = murmur(n, rng, 1.5 * size, 0.45) * curve(n, [(0, 0), (0.28, 1), (1, 0)]) + 0.5 * band_noise(n, rng, 90, 260) * arch(n, 0.4)
    x += 0.25 * undertone(n, 190 * size, 0.45, 0.16, 0.05)
    return add_room(filt(x, "low", 2200), room(0.7, rng, 1500), 0.4)


def shadow_impact(rng):
    """Swallowed, not struck: a tiny backward breath, a padded thud, ink closing over it."""
    n = secs(rng.uniform(0.6, 0.72))
    size = rng.uniform(0.88, 1.12)
    x = np.zeros(n)
    place(x, backwards(murmur(secs(0.035), rng, 1.7 * size)), 0.0, 0.8)
    m = n - secs(0.03)
    hit = murmur(m, rng, 1.25 * size, 0.5) * decay(m, 0.003, 0.085, 0.9) * 1.1
    hit += 1.3 * undertone(m, 205 * size, 0.36, 0.085, 0.002)
    hit[:secs(0.02)] += 1.2 * click(secs(0.02), rng, 300, 2200, 0.004)
    place(x, hit, 0.03)
    place(x, backwards(murmur(secs(0.22), rng, 0.9 * size, 1.3), 3.0) * 0.5, 0.16, 0.6)
    return add_room(filt(x, "low", 2600), room(0.8, rng, 1300), 0.36)


def shadow_slash(rng):
    """A dark blade: cloth-soft, quick, with a dry edge and a falling whisper."""
    n = secs(rng.uniform(0.4, 0.5))
    size = rng.uniform(0.88, 1.14)
    edge = moving_noise(n, rng, curve(n, [(0, 700), (0.15, 2300 * size), (0.45, 900 * size), (1, 320)]), 0.4)
    x = edge * curve(n, [(0, 0), (0.13, 1), (0.35, 0.3), (1, 0)]) + 0.9 * murmur(n, rng, 1.4 * size, 0.45) * curve(n, [(0, 0), (0.2, 1), (1, 0)])
    place(x, undertone(secs(0.25), 240 * size, 0.4, 0.05), 0.05, 0.6)
    return add_room(filt(x, "low", 4200), room(0.6, rng, 1700), 0.32)


def shadow_cast(rng):
    """Ink drawn up out of the floor: a backward swell that stops, and a low answer."""
    n = secs(rng.uniform(0.85, 1.0))
    size = rng.uniform(0.9, 1.1)
    m = secs(0.3)
    x = place(np.zeros(n), backwards(murmur(m, rng, 1.3 * size, 1.6) + 0.5 * band_noise(m, rng, 90, 300), 1.3), 0.0, 1.2)
    rest = n - m
    place(x, murmur(rest, rng, 1.0 * size, 0.6) * decay(rest, 0.01, 0.16), 0.3, 0.8)
    place(x, undertone(rest, 150 * size, 0.55, 0.17, 0.006), 0.3, 1.0)
    return add_room(filt(x, "low", 2400), room(0.9, rng, 1400), 0.4)


def shadow_grasp(rng):
    """Tendrils bursting up: wet, ropy pulls under a muffled heave."""
    n = secs(0.95)
    def pull(r):
        m = secs(r.uniform(0.05, 0.12))
        t = times(m)
        return np.sin(2 * np.pi * np.cumsum(r.uniform(120, 260) * (1 + 1.6 * t / t[-1])) / SR) * np.sin(np.pi * t / t[-1]) ** 2 * r.uniform(0.4, 1.0)
    x = 1.1 * murmur(n, rng, 1.3, 0.5) * decay(n, 0.02, 0.19) + 1.1 * scatter(n, rng, curve(n, [(0, 60), (0.4, 30), (1, 2)]), pull)
    x += 0.5 * grind(n, rng, 120, 700, 26.0) * decay(n, 0.01, 0.2)
    place(x, undertone(secs(0.6), 180, 0.3, 0.13, 0.003), 0.0, 1.8)
    return add_room(filt(x, "low", 2600), room(0.8, rng, 1400), 0.34)


def shadow_burst(rng):
    """Dread paid out: the light goes in, then a black, airless boom."""
    n = secs(1.7)
    size = rng.uniform(0.94, 1.06)
    x = place(np.zeros(n), backwards(murmur(secs(0.07), rng, 1.8)), 0.0, 1.0)
    m = n - secs(0.07)
    body = murmur(m, rng, 1.2 * size, 0.4) * decay(m, 0.006, 0.24, 0.9) * 1.1 + 0.9 * band_noise(m, rng, 45, 190) * decay(m, 0.03, 0.35)
    body += 1.8 * undertone(m, 150 * size, 0.27, 0.3, 0.002)
    place(x, body, 0.07)
    place(x, backwards(murmur(secs(0.6), rng, 0.8, 1.4), 3.0), 0.55, 0.5)
    return add_room(saturate(filt(x, "low", 2400), 1.0), room(1.4, rng, 1300), 0.36)


def shadow_ultimate(rng):
    """The mask splits in three: one dark swell, three falling answers."""
    n = secs(3.0)
    x = place(np.zeros(n), shadow_burst(rng), 0.0, 1.0)
    x = x / np.abs(x).max()
    for index, at in enumerate((0.34, 0.6, 0.86)):
        part = shadow_cast(rng)
        place(x, part / np.abs(part).max(), at, 0.5 - 0.09 * index)
    whisper = murmur(n, rng, 1.9, 0.8) * arch(n, 0.4) * turbulence(n, rng, 9.0, 0.7)
    return add_room(filt(x + 0.1 * whisper, "low", 2800), room(1.8, rng, 1500), 0.32)


# ------------------------------------------------------------ steel

BLADE = ((1.0, 1.0, 1.0), (2.756, 0.62, 0.72), (5.404, 0.42, 0.5), (8.933, 0.24, 0.34), (13.34, 0.12, 0.22))   # free bar


def ringing(n, rng, base, tau, partials=BLADE, bright=1.0):
    """Struck steel. Every partial is a close pair, so the ring shimmers."""
    t = times(n)
    out = np.zeros(n)
    for k, (ratio, gain, length) in enumerate(partials):
        freq = base * ratio * rng.uniform(0.985, 1.015)
        if freq > 17000:
            continue
        for side in (-1, 1):
            out += 0.5 * gain * bright ** k * np.exp(-t / (tau * length)) * np.sin(2 * np.pi * freq * (1 + side * rng.uniform(0.0004, 0.002)) * t + rng.uniform(0, 6))
    return out * np.minimum(t / 0.0006, 1.0)


PLATE = tuple((r, g, l) for r, g, l in ((1.0, 1.0, 1.0), (1.59, 0.8, 0.8), (2.14, 0.7, 0.75), (2.65, 0.55, 0.6), (3.5, 0.5, 0.5), (4.6, 0.36, 0.4), (6.1, 0.28, 0.3), (8.4, 0.18, 0.2)))


def blade_ring(rng):
    """A blade drawn: a short bright scrape opening into a clear ring."""
    n = secs(rng.uniform(1.0, 1.25))
    base = rng.uniform(1050, 1400)
    m = secs(0.14)
    scrape = moving_noise(m, rng, curve(m, [(0, 2600), (1, 7000)]), 0.35) * curve(m, [(0, 0), (0.6, 1), (1, 0)]) * turbulence(m, rng, 120.0, 0.4)
    x = place(np.zeros(n), scrape, 0.0, 0.7)
    place(x, ringing(n - secs(0.05), rng, base, 0.32), 0.05, 1.0)
    place(x, ringing(n - secs(0.05), rng, base * 1.335, 0.2), 0.05, 0.35)
    return add_room(x, room(0.6, rng, 9000), 0.22)


def metal_impact(rng):
    """Steel meeting something solid: a hard clank with weight under it and a plate-like ring."""
    n = secs(rng.uniform(0.75, 0.95))
    size = rng.uniform(0.86, 1.16)
    x = 1.1 * ringing(n, rng, 330 * size, 0.13, PLATE) + 0.75 * ringing(n, rng, 1220 * size, 0.24)
    place(x, click(secs(0.02), rng, 1500, 12000, 0.002), 0.0, 2.6)
    x += moving_noise(n, rng, curve(n, [(0, 3000), (0.1, 1200), (1, 500)]), 0.9) * decay(n, 0.0006, 0.024) * 1.0
    place(x, thump(secs(0.3), 185 * size, 70 * size, 0.02, 0.055, 0.001, 2.0), 0.0, 1.15)
    return add_room(x, room(0.5, rng, 7000), 0.2)


def steel_swing(rng):
    """A greatsword through the air: slow, heavy, with a faint singing edge."""
    n = secs(rng.uniform(0.5, 0.62))
    size = rng.uniform(0.88, 1.14)
    peak = rng.uniform(0.34, 0.44)
    path = curve(n, [(0, 220), (peak, 950 * size), (1, 260)])
    shape = curve(n, [(0, 0), (peak * 0.6, 0.3), (peak, 1), (peak + 0.22, 0.4), (1, 0)])
    x = moving_noise(n, rng, path, 0.7) + 0.6 * band_noise(n, rng, 90, 300) + 0.3 * moving_noise(n, rng, path * 4.1, 0.3)
    x = x * shape
    start = peak * n / SR * 0.7
    m = n - secs(start)
    x = place(x, ringing(m, rng, 1150 * size, 0.2) * curve(m, [(0, 0), (0.25, 1), (1, 0)]), start, 0.28)
    return add_room(x, room(0.4, rng, 7000), 0.18)


def steel_chain(rng):
    """A cable thrown and biting: links rattling out, then a taut clang."""
    n = secs(0.95)
    link = lambda r: ringing(secs(0.09), r, r.uniform(1700, 3600), 0.018, BLADE[:3]) * r.uniform(0.4, 1.0)
    x = 0.9 * scatter(n, rng, curve(n, [(0, 90), (0.3, 80), (0.34, 0), (1, 0)]), link)
    x += 0.5 * moving_noise(n, rng, curve(n, [(0, 900), (0.3, 3000), (1, 900)]), 0.5) * curve(n, [(0, 0), (0.25, 1), (0.36, 0), (1, 0)])
    m = secs(0.6)
    place(x, ringing(m, rng, 520, 0.12, PLATE) + 0.6 * ringing(m, rng, 1500, 0.14), 0.32, 1.1)
    place(x, click(secs(0.02), rng, 1500, 10000, 0.002), 0.32, 2.0)
    return add_room(x, room(0.45, rng, 8000), 0.2)


def steel_ultimate(rng):
    """Twelve blades drawn as one, over a forge hammer."""
    n = secs(3.0)
    x = ringing(n, rng, 146.8, 0.7, PLATE, 1.12) * 0.8 + 0.6 * ringing(n, rng, 293.7, 0.6, PLATE, 1.1)
    place(x, click(secs(0.04), rng, 700, 10000, 0.006), 0.0, 2.8)
    place(x, thump(secs(1.2), 150, 37, 0.045, 0.24, 0.001, 2.4), 0.0, 1.5)
    for index in range(12):
        m = secs(1.2)
        place(x, ringing(m, rng, 900 * 1.0595 ** (index * 1.0) * rng.uniform(0.99, 1.01), 0.24), 0.18 + index * 0.055, 0.6)
    return add_room(saturate(x, 0.8), room(1.4, rng, 7000), 0.28)


# element -> name -> (design, takes, the sound it stands in for today: sets its loudness)
ELEMENTS = {
    "water": {
        "water_splash": (water_splash, 4, "water_splash"), "water_impact": (water_impact, 4, "water_impact"),
        "whip_crack": (whip_crack, 4, "whip_crack"), "geyser": (geyser, 2, "geyser"),
        "ice_skate_loop": (ice_skate_loop, 1, "ice_skate_loop"),
        "water_wave": (water_wave, 2, "water_splash"), "water_heal": (water_heal, 1, "water_splash"),
        "water_ultimate": (water_ultimate, 1, "nova"), "ice_cast": (ice_cast, 3, "whip_crack"),
        "ice_freeze": (ice_freeze, 2, "rock_crack"), "ice_shatter": (ice_shatter, 3, "rock_crack")},
    "earth": {
        "rock_crack": (rock_crack, 5, "rock_crack"), "stone_slide": (stone_slide, 3, "stone_slide"),
        "earth_rumble": (earth_rumble, 2, "earth_rumble"), "wall_rise": (wall_rise, 2, "wall_rise"),
        "boulder_impact": (boulder_impact, 3, "boulder_impact"), "earth_ultimate": (earth_ultimate, 1, "nova")},
    "air": {
        "wind_gust": (wind_gust, 5, "wind_gust"), "air_impact": (air_impact, 4, "air_impact"),
        "cyclone_loop": (cyclone_loop, 1, "cyclone_loop"), "levitate_loop": (levitate_loop, 1, "levitate_loop"),
        "air_dash": (air_dash, 3, "whoosh"), "air_pop": (air_pop, 2, "wind_gust"), "air_ultimate": (air_ultimate, 1, "nova")},
    "lightning": {
        "zap": (zap, 5, "zap"), "thunder": (thunder, 3, "thunder"), "electric_loop": (electric_loop, 1, "electric_loop"),
        "lightning_blink": (lightning_blink, 3, "zap"), "lightning_ultimate": (lightning_ultimate, 1, "nova")},
    "shadow": {
        "shadow_whoosh": (shadow_whoosh, 3, "shadow_whoosh"), "shadow_impact": (shadow_impact, 4, "shadow_impact"),
        "shadow_slash": (shadow_slash, 4, "whip_crack"), "shadow_cast": (shadow_cast, 3, "wind_gust"),
        "shadow_grasp": (shadow_grasp, 2, "rock_crack"), "shadow_burst": (shadow_burst, 2, "nova"),
        "shadow_ultimate": (shadow_ultimate, 1, "nova")},
    "steel": {
        "blade_ring": (blade_ring, 4, "blade_ring"), "metal_impact": (metal_impact, 5, "metal_impact"),
        "steel_swing": (steel_swing, 4, "whoosh"), "steel_chain": (steel_chain, 2, "whip_crack"),
        "steel_ultimate": (steel_ultimate, 1, "nova")},
}
