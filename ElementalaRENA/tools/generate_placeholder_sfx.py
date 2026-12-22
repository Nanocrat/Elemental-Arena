"""Generates synthetic placeholder sound effects for the game.

Pure standard library (no numpy). Writes 16-bit mono WAVs to assets/audio/generated/.
Real sounds placed in assets/audio/sfx/ with the same base name override these at runtime,
so this only needs to produce something that reads correctly in-game.

Run from the project folder:  python tools/generate_placeholder_sfx.py [names to rebuild, default all]
"""

import math
import os
import random
import struct
import sys
import wave
import zlib

SR = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio", "generated")


# ---------------------------------------------------------------- building blocks

def silence(seconds):
    return [0.0] * int(SR * seconds)


def mix(*tracks):
    length = max(len(t) for t in tracks)
    out = [0.0] * length
    for track in tracks:
        for i, v in enumerate(track):
            out[i] += v
    return out


def gain(track, amount):
    return [v * amount for v in track]


def offset(track, seconds):
    return silence(seconds) + track


def envelope(n, attack, decay, sustain=0.0, curve=4.0):
    """Linear attack then exponential decay (decay = time constant-ish in seconds)."""
    out = []
    a = max(1, int(attack * SR))
    for i in range(n):
        t = i / SR
        if i < a:
            out.append(i / a)
        else:
            out.append(sustain + (1.0 - sustain) * math.exp(-(t - attack) * curve / max(decay, 1e-4)))
    return out


def bell(n, peak=0.4):
    """Rise to peak (fraction of length) then fall; smooth."""
    out = []
    for i in range(n):
        x = i / max(n - 1, 1)
        if x < peak:
            out.append(math.sin(0.5 * math.pi * x / peak) ** 2)
        else:
            out.append(math.cos(0.5 * math.pi * (x - peak) / (1 - peak)) ** 2)
    return out


def apply(track, env):
    return [v * e for v, e in zip(track, env)]


def noise(seconds, rng):
    return [rng.uniform(-1.0, 1.0) for _ in range(int(SR * seconds))]


def lowpass(track, cutoff):
    """One-pole lowpass; cutoff may be a number or a per-sample list."""
    out, y = [], 0.0
    for i, x in enumerate(track):
        fc = cutoff[i] if isinstance(cutoff, list) else cutoff
        a = 1.0 - math.exp(-2.0 * math.pi * fc / SR)
        y += a * (x - y)
        out.append(y)
    return out


def highpass(track, cutoff):
    low = lowpass(track, cutoff)
    return [x - l for x, l in zip(track, low)]


def bandpass(track, center, q=1.5):
    """Chamberlin state-variable filter. center may be a per-sample list."""
    out, low, band = [], 0.0, 0.0
    damp = 1.0 / q
    for i, x in enumerate(track):
        fc = center[i] if isinstance(center, list) else center
        f = 2.0 * math.sin(math.pi * min(fc, SR / 6.0) / SR)
        low += f * band
        high = x - low - damp * band
        band += f * high
        out.append(band)
    return out


def sweep(n, start, end, shape=1.0):
    return [start + (end - start) * ((i / max(n - 1, 1)) ** shape) for i in range(n)]


def sweep3(n, a, b, c, peak=0.4):
    out = []
    for i in range(n):
        x = i / max(n - 1, 1)
        out.append(a + (b - a) * (x / peak) if x < peak else b + (c - b) * ((x - peak) / (1 - peak)))
    return out


def tone(seconds, freq, kind="sine", phase=0.0):
    """freq may be a number or per-sample list."""
    n = int(SR * seconds)
    out, ph = [], phase
    for i in range(n):
        f = freq[i] if isinstance(freq, list) else freq
        ph += 2.0 * math.pi * f / SR
        if kind == "sine":
            out.append(math.sin(ph))
        elif kind == "tri":
            out.append(2.0 / math.pi * math.asin(math.sin(ph)))
        elif kind == "square":
            out.append(0.6 * math.copysign(1.0, math.sin(ph)) + 0.4 * math.sin(ph))
    return out


def thump(seconds, f_start, f_end, decay):
    n = int(SR * seconds)
    return apply(tone(seconds, sweep(n, f_start, f_end, 0.5)), envelope(n, 0.002, decay))


def crackles(seconds, rng, rate, length=0.004, cutoff=4000):
    """Random short clicks (fire crackle, rock grit)."""
    n = int(SR * seconds)
    out = [0.0] * n
    count = int(rate * seconds)
    for _ in range(count):
        start = rng.randrange(0, max(1, n - int(length * SR)))
        amp = rng.uniform(0.3, 1.0)
        for j in range(int(length * SR)):
            out[start + j] += amp * rng.uniform(-1, 1) * math.exp(-j / (length * SR * 0.3))
    return highpass(out, cutoff * 0.3)


def normalize(track, peak=0.9):
    m = max(1e-6, max(abs(v) for v in track))
    return [v * peak / m for v in track]


def fade_edges(track, fade_in=0.003, fade_out=0.02):
    n = len(track)
    a, b = int(fade_in * SR), int(fade_out * SR)
    out = list(track)
    for i in range(min(a, n)):
        out[i] *= i / a
    for i in range(min(b, n)):
        out[n - 1 - i] *= i / b
    return out


def make_loop(track, crossfade=0.25):
    """Crossfades the tail into the head so the sample loops seamlessly."""
    c = int(crossfade * SR)
    body = track[: len(track) - c]
    tail = track[len(track) - c:]
    for i in range(c):
        w = i / c
        body[i] = body[i] * w + tail[i] * (1.0 - w)
    return body


def write(name, track, peak=0.9, loop=False):
    data = normalize(track, peak)
    if not loop:
        data = fade_edges(data)
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(SR)
        f.writeframes(b"".join(struct.pack("<h", int(max(-1.0, min(1.0, v)) * 32767)) for v in data))
    return path


# ---------------------------------------------------------------- sound designs

def swell(n, turns, low, phase=0.0):
    """Slow rise and fall between `low` and 1 that repeats exactly over the clip."""
    return [low + (1.0 - low) * (0.5 + 0.5 * math.sin(2 * math.pi * (turns * i / n) + phase)) for i in range(n)]


def river_loop(rng):
    d = 7.0
    n = int(SR * d)
    run = apply(bandpass(noise(d, rng), 650, 0.8), swell(n, 3, 0.7))
    lap = apply(bandpass(noise(d, rng), 1900, 0.9), swell(n, 5, 0.35, 1.7))
    return make_loop(mix(gain(lowpass(noise(d, rng), 260), 1.1), run, gain(lap, 0.45), gain(bubbles(d, rng, 190), 0.16)), 0.6)


def waterfall_loop(rng):
    d = 6.0
    n = int(SR * d)
    body = lowpass(noise(d, rng), 1100)
    hiss = apply(highpass(noise(d, rng), 2600), swell(n, 4, 0.75))
    return make_loop(mix(body, gain(lowpass(noise(d, rng), 150), 2.4), gain(hiss, 0.22)), 0.6)


def leaves_loop(rng):
    d = 9.0
    n = int(SR * d)
    rustle = apply(bandpass(noise(d, rng), 4200, 0.8), swell(n, 2, 0.12))
    air = apply(lowpass(noise(d, rng), 420), swell(n, 2, 0.3, -0.5))
    return make_loop(mix(rustle, gain(air, 0.8)), 0.8)


def bird_song(rng):
    """A short phrase of whistled notes: each glides, some trill."""
    out, at = [], 0.0
    home = rng.uniform(2300, 3100)
    for _ in range(rng.randint(3, 6)):
        length = rng.uniform(0.07, 0.2)
        n = int(SR * length)
        a, b = home * rng.uniform(0.85, 1.3), home * rng.uniform(0.85, 1.3)
        trill = rng.choice((0.0, 0.0, 0.07))
        freq = [f * (1 + trill * math.sin(2 * math.pi * 34 * i / SR)) for i, f in enumerate(sweep(n, a, b))]
        out.append(offset(apply(mix(tone(length, freq), gain(tone(length, [f * 2 for f in freq]), 0.12)), bell(n, 0.3)), at))
        at += length + rng.uniform(0.03, 0.1)
    return mix(*out)


def bird_flutter(rng):
    beats, at = [], 0.0
    for i in range(10):
        n = int(SR * 0.07)
        beats.append(offset(gain(apply(bandpass(noise(0.07, rng), rng.uniform(700, 1100), 0.8), bell(n, 0.25)), 1.0 - i * 0.085), at))
        at += 0.062 + i * 0.004
    return mix(*beats)


def fish_plop(rng):
    n = int(SR * 0.12)
    drop = apply(tone(0.12, sweep3(n, 520, 260, 900, 0.35)), envelope(n, 0.002, 0.07))
    return mix(drop, gain(water_splash(rng, 0.35), 0.35))


def flood_roar(rng):
    """Builds for the 2.6 s of warning, then breaks and dies away."""
    d = 6.5
    n = int(SR * d)
    rise = [min(1.0, (i / SR) / 2.6) ** 2 * (1.0 if i / SR < 3.6 else math.exp(-(i / SR - 3.6) * 1.1)) for i in range(n)]
    body = lowpass(noise(d, rng), [300 + 1500 * e for e in rise])
    return apply(mix(body, gain(lowpass(noise(d, rng), 110), 3.0), gain(bandpass(noise(d, rng), 2300, 0.8), 0.25)), rise)


def wood_crack(rng):
    d = 0.7
    snaps = [offset(gain(apply(bandpass(noise(0.05, rng), rng.uniform(900, 2200), 2.0), envelope(int(SR * 0.05), 0.001, 0.02)), g), t)
             for t, g in ((0.0, 1.3), (0.035, 0.8), (0.09, 0.7), (0.17, 0.45), (0.26, 0.35), (0.4, 0.2))]
    creak = apply(bandpass(noise(d, rng), 420, 6.0), envelope(int(SR * d), 0.01, 0.25))
    return mix(*snaps, gain(creak, 0.5), gain(thump(0.3, 160, 70, 0.1), 0.8))


def hit_light(rng):
    d = 0.16
    n = int(SR * d)
    body = apply(bandpass(noise(d, rng), rng.uniform(1300, 2600), 1.2), envelope(n, 0.001, 0.05))
    return mix(body, gain(thump(d, 180, 90, 0.06), 0.8))


def hit_heavy(rng):
    d = 0.45
    n = int(SR * d)
    crunch = apply(lowpass(noise(d, rng), 1100), envelope(n, 0.001, 0.12))
    return mix(gain(thump(d, 95, 42, 0.28), 1.2), crunch, gain(crackles(0.12, rng, 60), 0.5))


def whoosh(rng, d=0.38):
    n = int(SR * d)
    sig = bandpass(noise(d, rng), sweep3(n, 350, rng.uniform(2000, 3000), 500, 0.45), 1.8)
    return apply(sig, bell(n, 0.45))


def fire_burst(rng):
    d = 0.7
    n = int(SR * d)
    roar = apply(lowpass(noise(d, rng), sweep(n, 2500, 700)), envelope(n, 0.02, 0.35))
    return mix(roar, gain(crackles(d, rng, 90), 0.6), gain(thump(0.3, 110, 60, 0.15), 0.7))


def fire_loop(rng):
    d = 2.3
    n = int(SR * d)
    flutter = [0.75 + 0.25 * math.sin(2 * math.pi * 7.3 * i / SR) * math.sin(2 * math.pi * 1.1 * i / SR) for i in range(n)]
    roar = apply(lowpass(noise(d, rng), 1300), flutter)
    rumble = gain(lowpass(noise(d, rng), 180), 1.6)
    return make_loop(mix(roar, rumble, gain(crackles(d, rng, 70), 0.5)))


def fire_impact(rng):
    d = 0.55
    n = int(SR * d)
    burst = apply(lowpass(noise(d, rng), 2600), envelope(n, 0.001, 0.14))
    return mix(burst, gain(thump(d, 120, 55, 0.2), 0.9), gain(crackles(0.4, rng, 80), 0.5))


def bubbles(seconds, rng, count):
    n = int(SR * seconds)
    out = [0.0] * n
    for _ in range(count):
        start = rng.randrange(0, max(1, n - int(0.06 * SR)))
        f0 = rng.uniform(400, 1300)
        length = int(rng.uniform(0.02, 0.06) * SR)
        for j in range(length):
            f = f0 * (1 + 1.5 * j / length)
            out[start + j] += math.sin(2 * math.pi * f * j / SR) * math.exp(-5 * j / length)
    return out


def water_splash(rng, d=0.65):
    n = int(SR * d)
    wash = apply(bandpass(noise(d, rng), sweep(n, 3200, 700), 1.0), envelope(n, 0.005, d * 0.45))
    return mix(wash, gain(bubbles(d, rng, 14), 0.35))


def water_impact(rng):
    return mix(water_splash(rng, 0.42), gain(thump(0.3, 130, 70, 0.1), 0.6))


def whip_crack(rng):
    d = 0.3
    n = int(SR * d)
    snap = apply(highpass(noise(d, rng), 2500), envelope(n, 0.0005, 0.03))
    tail = apply(bandpass(noise(d, rng), sweep(n, 6000, 900), 3.0), envelope(n, 0.001, 0.12))
    return mix(gain(snap, 1.3), tail, gain(whoosh(rng, 0.2), 0.4))


def ice_skate_loop(rng):
    d = 1.6
    n = int(SR * d)
    strokes = [0.35 + 0.65 * max(0.0, math.sin(2 * math.pi * 1.25 * i / SR)) ** 2 for i in range(n)]
    scrape = apply(bandpass(highpass(noise(d, rng), 2500), 5200, 0.9), strokes)
    return make_loop(scrape)


def rock_crack(rng):
    d = 0.55
    n = int(SR * d)
    grit = gain(crackles(d * 0.6, rng, 140, 0.006, 3000), 1.2)
    body = apply(lowpass(noise(d, rng), 1400), envelope(n, 0.001, 0.12))
    return mix(body, grit, gain(thump(d, 80, 40, 0.2), 1.1))


def earth_rumble(rng):
    d = 1.1
    n = int(SR * d)
    rumble = apply(lowpass(noise(d, rng), 220), bell(n, 0.2))
    trem = [0.7 + 0.3 * math.sin(2 * math.pi * 13 * i / SR) for i in range(n)]
    return mix(gain(apply(rumble, trem), 2.2), gain(apply(tone(d, 38), bell(n, 0.25)), 0.6), gain(crackles(d, rng, 30), 0.25))


def wall_rise(rng):
    return mix(earth_rumble(rng), offset(gain(rock_crack(rng), 0.8), 0.05), offset(gain(rock_crack(rng), 0.5), 0.22))


def boulder_impact(rng):
    return mix(gain(hit_heavy(rng), 1.0), rock_crack(rng), gain(earth_rumble(rng)[: int(0.7 * SR)], 0.6))


def wind_gust(rng):
    d = 0.75
    n = int(SR * d)
    gust = bandpass(noise(d, rng), sweep3(n, 280, 1300, 420, 0.35), 2.5)
    return apply(gust, bell(n, 0.3))


def zap(rng):
    """Electric snap: a buzzy square-wave chirp over sharp crackles."""
    d = 0.32
    n = int(SR * d)
    buzz = apply(tone(d, 120, "square"), envelope(n, 0.001, 0.08))
    sizzle = apply(highpass(noise(d, rng), 3000), envelope(n, 0.0005, 0.06))
    return mix(gain(buzz, 0.5), gain(sizzle, 1.1), gain(crackles(d, rng, 260, 0.002, 6000), 1.3))


def blade_ring(rng):
    """Steel: a drawn blade - a bright inharmonic ring with a scrape on the front."""
    d = 0.7
    n = int(SR * d)
    base = rng.uniform(1150, 1350)
    ring = mix(*[gain(apply(tone(d, base * r), envelope(n, 0.002, 0.18 + 0.12 * i)), g)
                 for i, (r, g) in enumerate([(1.0, 0.5), (2.76, 0.3), (5.4, 0.18), (8.93, 0.1)])])
    scrape = apply(bandpass(noise(d, rng), 5200, 3.0), envelope(n, 0.01, 0.07))
    return mix(ring, gain(scrape, 0.8))


def metal_impact(rng):
    """Steel hit: a clang (low inharmonic partials) over a hard knock."""
    d = 0.55
    n = int(SR * d)
    base = rng.uniform(310, 380)
    clang = mix(*[gain(apply(tone(d, base * r), envelope(n, 0.001, 0.12 + 0.06 * i)), g)
                  for i, (r, g) in enumerate([(1.0, 0.55), (1.59, 0.4), (2.14, 0.3), (2.92, 0.2)])])
    knock = apply(lowpass(noise(d, rng), 1800), envelope(n, 0.0005, 0.03))
    return mix(clang, gain(knock, 1.0), gain(thump(d, 140, 60, 0.08), 0.6))


def thunder(rng):
    """A sharp crack followed by a long rolling rumble."""
    d = 1.6
    n = int(SR * d)
    crack = apply(highpass(noise(d, rng), 1800), envelope(n, 0.0005, 0.05))
    roll = apply(lowpass(noise(d, rng), 260), bell(n, 0.18))
    trem = [0.6 + 0.4 * abs(math.sin(2 * math.pi * 5.5 * i / SR)) for i in range(n)]
    return mix(gain(crack, 1.4), gain(apply(roll, trem), 2.4), gain(thump(d, 70, 30, 0.5), 0.9))


def electric_loop(rng):
    """Steady crackling hum for charging and overcharge."""
    d = 1.5
    n = int(SR * d)
    hum = gain(tone(d, 90, "square"), 0.25)
    return make_loop(mix(hum, gain(crackles(d, rng, 90, 0.003, 5500), 0.9), gain(bandpass(noise(d, rng), 3500, 2.0), 0.3)))


def cyclone_loop(rng):
    d = 2.0
    n = int(SR * d)
    center = [600 + 320 * math.sin(2 * math.pi * 3.0 * i / SR) for i in range(n)]
    howl = bandpass(noise(d, rng), center, 3.0)
    return make_loop(mix(howl, gain(lowpass(noise(d, rng), 160), 1.4)))


def levitate_loop(rng):
    d = 1.6
    n = int(SR * d)
    air = bandpass(noise(d, rng), [700 + 120 * math.sin(2 * math.pi * 0.9 * i / SR) for i in range(n)], 2.0)
    shimmer = gain(bandpass(noise(d, rng), 4200, 4.0), 0.4)
    return make_loop(mix(air, shimmer))


def jump(rng):
    d = 0.16
    n = int(SR * d)
    puff = apply(lowpass(noise(d, rng), 900), envelope(n, 0.003, 0.05))
    return mix(puff, gain(apply(tone(d, sweep(n, 200, 360)), envelope(n, 0.003, 0.05)), 0.4))


def stone_slide(rng):
    """Stone Command: a wall grinding along the ground (low rumble + gritty crackle)."""
    d = 0.7
    n = int(SR * d)
    grind = apply(lowpass(noise(d, rng), 500), bell(n, 0.25))
    return mix(gain(grind, 1.2), gain(crackles(d, rng, 90, 0.006, 2500), 0.9), gain(earth_rumble(rng)[:n], 0.5))


def shadow_whoosh(rng):
    """Shadow's double jump: a low, breathy whoosh dropping in pitch."""
    d = 0.4
    n = int(SR * d)
    air = bandpass(noise(d, rng), sweep(n, 900, 220, 1.0), 2.0)
    return apply(air, bell(n, 0.35))


def air_impact(rng):
    """Air hit: a sharp puff of wind with a soft low thump under it."""
    d = 0.3
    n = int(SR * d)
    puff = apply(bandpass(noise(d, rng), sweep(n, 1800, 500, 1.0), 2.2), envelope(n, 0.002, 0.07))
    return mix(gain(puff, 1.2), gain(thump(d, 140, 60, 0.06), 0.6))


def shadow_impact(rng):
    """Shadow hit: a muffled dark thud with a hiss trailing off."""
    d = 0.4
    n = int(SR * d)
    hiss = apply(lowpass(noise(d, rng), sweep(n, 3000, 400, 1.0)), envelope(n, 0.003, 0.12))
    return mix(gain(thump(d, 110, 45, 0.09), 0.9), gain(hiss, 0.6))


def double_jump(rng):
    d = 0.32
    n = int(SR * d)
    chirp = apply(tone(d, sweep(n, 320, 760, 0.7), "tri"), envelope(n, 0.004, 0.12))
    return mix(gain(whoosh(rng, d), 0.9), gain(chirp, 0.35))


def land(rng):
    d = 0.22
    n = int(SR * d)
    return mix(thump(d, 100, 55, 0.07), apply(lowpass(noise(d, rng), 650), envelope(n, 0.001, 0.05)))


def footstep(rng):
    d = 0.1
    n = int(SR * d)
    return mix(apply(lowpass(noise(d, rng), rng.uniform(600, 1100)), envelope(n, 0.001, 0.025)), gain(thump(d, 90, 60, 0.03), 0.5))


def overheat(rng):
    d = 1.2
    n = int(SR * d)
    hiss = apply(highpass(noise(d, rng), 2200), envelope(n, 0.01, 0.6))
    return mix(gain(thump(d, 70, 30, 0.45), 1.3), hiss, fire_burst(rng), gain(crackles(d, rng, 120), 0.4))


def nova(rng):
    d = 1.0
    n = int(SR * d)
    whoomp = apply(lowpass(noise(d, rng), sweep(n, 300, 2600, 0.4)), envelope(n, 0.03, 0.4))
    return mix(whoomp, gain(thump(d, 90, 38, 0.35), 1.3), gain(crackles(d, rng, 100), 0.5))


def geyser(rng):
    d = 1.1
    n = int(SR * d)
    rush = apply(bandpass(noise(d, rng), sweep(n, 500, 3200, 0.6), 1.2), envelope(n, 0.02, 0.5))
    return mix(rush, gain(thump(d, 80, 45, 0.3), 0.9), gain(bubbles(d, rng, 30), 0.3), gain(water_splash(rng, 0.8), 0.5))


def ui_click(rng):
    d = 0.06
    n = int(SR * d)
    return mix(apply(tone(d, 1250), envelope(n, 0.001, 0.015)), gain(apply(highpass(noise(d, rng), 3000), envelope(n, 0.0005, 0.005)), 0.3))


def ui_hover(rng):
    d = 0.04
    n = int(SR * d)
    return apply(tone(d, 1800), envelope(n, 0.001, 0.01))


def note(freq, seconds, kind="tri", decay=0.3):
    n = int(SR * seconds)
    return apply(mix(tone(seconds, freq, kind), gain(tone(seconds, freq * 2, "sine"), 0.25)), envelope(n, 0.005, decay))


def countdown_beep(rng):
    return note(660, 0.22, "square", 0.12)


def fight_go(rng):
    d = 0.7
    return mix(note(880, d, "square", 0.35), gain(note(1320, d, "square", 0.35), 0.6), gain(whoosh(rng, 0.5), 0.4))


def ko_sting(rng):
    d = 1.6
    n = int(SR * d)
    ring = mix(*[gain(apply(tone(d, f), envelope(n, 0.002, 0.9)), a) for f, a in ((220, 1.0), (331, 0.6), (467, 0.45), (612, 0.3))])
    boom = mix(gain(thump(d, 70, 32, 0.7), 1.6), apply(lowpass(noise(d, rng), 700), envelope(n, 0.002, 0.3)))
    return mix(boom, gain(ring, 0.5))


def victory(rng):
    notes = [523.25, 659.25, 783.99, 1046.5]
    track = silence(0)
    for i, f in enumerate(notes):
        track = mix(track, offset(note(f, 0.5, "tri", 0.25), i * 0.14))
    chord = mix(*[gain(note(f, 1.2, "tri", 0.7), 0.5) for f in (523.25, 659.25, 783.99, 1046.5)])
    return mix(track, offset(chord, 0.6))


def defeat(rng):
    notes = [392.0, 349.23, 311.13, 261.63]
    track = silence(0)
    for i, f in enumerate(notes):
        track = mix(track, offset(lowpass(note(f, 0.7, "tri", 0.5), 1800), i * 0.28))
    return track


SOUNDS = {
    "bird_song": (bird_song, 5, 0.6),
    "bird_flutter": (bird_flutter, 2, 0.6),
    "fish_plop": (fish_plop, 2, 0.6),
    "flood_roar": (flood_roar, 1, 0.95),
    "wood_crack": (wood_crack, 2, 0.9),
    "zap": (zap, 3, 0.8),
    "thunder": (thunder, 2, 0.95),
    "hit_light": (hit_light, 3, 0.85),
    "hit_heavy": (hit_heavy, 2, 0.9),
    "whoosh": (whoosh, 3, 0.75),
    "fire_burst": (fire_burst, 2, 0.85),
    "fire_impact": (fire_impact, 2, 0.85),
    "water_splash": (water_splash, 2, 0.8),
    "water_impact": (water_impact, 2, 0.85),
    "whip_crack": (whip_crack, 2, 0.85),
    "rock_crack": (rock_crack, 2, 0.9),
    "earth_rumble": (earth_rumble, 1, 0.85),
    "wall_rise": (wall_rise, 1, 0.9),
    "boulder_impact": (boulder_impact, 1, 0.95),
    "wind_gust": (wind_gust, 2, 0.8),
    "jump": (jump, 2, 0.6),
    "double_jump": (double_jump, 1, 0.7),
    "stone_slide": (stone_slide, 2, 0.85),
    "air_impact": (air_impact, 2, 0.8),
    "shadow_impact": (shadow_impact, 2, 0.85),
    "shadow_whoosh": (shadow_whoosh, 2, 0.7),
    "blade_ring": (blade_ring, 2, 0.75),
    "metal_impact": (metal_impact, 2, 0.85),
    "land": (land, 2, 0.7),
    "footstep": (footstep, 4, 0.5),
    "overheat": (overheat, 1, 0.95),
    "nova": (nova, 1, 0.95),
    "geyser": (geyser, 1, 0.9),
    "ui_click": (ui_click, 1, 0.6),
    "ui_hover": (ui_hover, 1, 0.35),
    "countdown_beep": (countdown_beep, 1, 0.7),
    "fight_go": (fight_go, 1, 0.85),
    "ko_sting": (ko_sting, 1, 0.95),
    "victory": (victory, 1, 0.8),
    "defeat": (defeat, 1, 0.8),
}
LOOPS = {
    "river_loop": (river_loop, 0.7),
    "waterfall_loop": (waterfall_loop, 0.75),
    "leaves_loop": (leaves_loop, 0.6),
    "electric_loop": (electric_loop, 0.55),
    "fire_loop": (fire_loop, 0.7),
    "ice_skate_loop": (ice_skate_loop, 0.55),
    "cyclone_loop": (cyclone_loop, 0.75),
    "levitate_loop": (levitate_loop, 0.5),
}


def main():
    os.makedirs(OUT, exist_ok=True)
    wanted = sys.argv[1:]
    count = 0
    for name, (fn, variants, peak) in SOUNDS.items():
        if wanted and name not in wanted:
            continue
        for v in range(1, variants + 1):
            rng = random.Random(zlib.crc32(f"{name}{v}".encode()))
            write(f"{name}_{v}" if variants > 1 else name, fn(rng), peak)
            count += 1
    for name, (fn, peak) in LOOPS.items():
        if wanted and name not in wanted:
            continue
        write(name, fn(random.Random(zlib.crc32(name.encode()))), peak, loop=True)
        count += 1
    print(f"Wrote {count} sounds to {os.path.normpath(OUT)}")


if __name__ == "__main__":
    main()
