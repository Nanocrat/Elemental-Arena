"""Fire's own sound per move, in the approved Fire style (same `flame` body, crackle and low whump as synth_sfx)."""
import numpy as np

from synth_core import (add_room, band_noise, click, crackle, curve, decay, moving_noise, room, saturate, secs, thump,
                        times, turbulence, SR)
from synth_elements import circle
from synth_sfx import flame, place


def fire_dash(rng):
    """Flame tearing past: a kick-off, a rip of air, the trail catching behind."""
    n = secs(rng.uniform(0.72, 0.85))
    size = rng.uniform(0.9, 1.12)
    x = flame(n, rng, curve(n, [(0, 480), (0.13, 2100 * size), (0.45, 800 * size), (1, 300)]), 0.9, 0.3) * curve(n, [(0, 0.2), (0.12, 1), (0.35, 0.4), (1, 0)])
    x += 0.6 * moving_noise(n, rng, curve(n, [(0, 900), (0.14, 4200 * size), (0.5, 1200), (1, 500)]), 0.35) * curve(n, [(0, 0), (0.13, 1), (0.4, 0.15), (1, 0)])
    place(x, thump(secs(0.25), 190 * size, 66 * size, 0.025, 0.055, 0.002, 1.6), 0.0, 1.7)
    x += crackle(n, rng, curve(n, [(0, 0), (0.3, 80), (0.7, 60), (1, 5)])) * 0.55
    return add_room(x, room(0.35, rng, 4000), 0.22)


def throat(n, rng, scale):
    """The dragon in the breath: three wide formants over the roar."""
    return moving_noise(n, rng, 260 * scale, 0.35) + 0.8 * moving_noise(n, rng, 720 * scale, 0.3) + 0.5 * moving_noise(n, rng, 1700 * scale, 0.35)


def fire_breath(rng):
    """The breath lets go: a throaty ignition that opens into the loop."""
    n = secs(1.05)
    size = rng.uniform(0.93, 1.08)
    scale = curve(n, [(0, 0.6), (0.2, 1.25), (1, 0.8)]) * size
    x = 0.9 * throat(n, rng, scale) * turbulence(n, rng, 34.0, 0.35) + 0.8 * flame(n, rng, 900 * scale, 1.2)
    x *= curve(n, [(0, 0), (0.1, 1), (0.45, 0.65), (1, 0)])
    place(x, click(secs(0.03), rng, 1500, 7000, 0.005), 0.0, 1.4)
    place(x, thump(secs(0.5), 140 * size, 50 * size, 0.05, 0.12, 0.005, 1.8), 0.0, 1.8)
    return add_room(x + 0.4 * crackle(n, rng, 40.0), room(0.4, rng, 3500), 0.22)


def fire_breath_loop(rng):
    """A pressurised jet of flame, tighter and angrier than the brazier loop. Seamless."""
    n, t = circle(4.0)
    scale = 1.0 + 0.12 * np.sin(2 * np.pi * 3 * t / 4.0) + 0.06 * np.sin(2 * np.pi * 7 * t / 4.0 + 1)
    jet = sum(g * moving_noise(n, rng, f * scale, w, loop=True) for f, g, w in ((250, 1.0, 0.4), (720, 0.9, 0.35), (1700, 0.55, 0.4)))
    x = jet * turbulence(n, rng, 38.0, 0.32) + 0.7 * band_noise(n, rng, 55, 200) * turbulence(n, rng, 12.0, 0.35)
    x += 0.32 * band_noise(n, rng, 3000, 10000) * turbulence(n, rng, 45.0, 0.45) + 0.45 * crackle(n, rng, 34.0, loop=True)
    return add_room(x, room(0.3, rng, 3500), 0.14, loop=True)


def fire_orb_charge(rng):
    """Fire rolled between the palms: a warbling, tightening swell."""
    n = secs(1.3)
    t = times(n)
    wobble = 1 + 0.25 * np.sin(2 * np.pi * np.cumsum(5 + 9 * t) / SR)
    x = flame(n, rng, curve(n, [(0, 350), (1, 1300)]) * (0.9 + 0.1 * wobble), 0.6, 0.25) * wobble * curve(n, [(0, 0.25), (0.65, 1), (1, 0)])
    hum = np.cumsum(82 + 60 * t) / SR * 2 * np.pi
    x += 0.7 * (np.sin(hum) + 0.4 * np.sin(2 * hum)) * wobble * curve(n, [(0, 0.1), (0.7, 1), (1, 0)])
    return add_room(x + 0.35 * crackle(n, rng, curve(n, [(0, 20), (0.8, 70), (1, 10)])), room(0.35, rng, 3500), 0.2)


def fire_orb(rng):
    """The orb let fly: a round "voomp" and a fluttering ball leaving."""
    n = secs(rng.uniform(0.8, 0.95))
    size = rng.uniform(0.9, 1.1)
    t = times(n)
    spin = 1 + 0.45 * np.sin(2 * np.pi * np.cumsum(24 - 12 * t) / SR)
    x = flame(n, rng, curve(n, [(0, 420), (0.1, 1050 * size), (1, 260)]), 0.9, 0.25) * decay(n, 0.018, 0.2, 0.95) * spin
    place(x, thump(secs(0.5), 235 * size, 58 * size, 0.06, 0.11, 0.006, 1.5), 0.0, 2.3)
    x += 0.5 * crackle(n, rng, curve(n, [(0, 20), (0.3, 55), (1, 6)]))
    return add_room(x, room(0.4, rng, 3200), 0.24)


def fire_meteor(rng):
    """Heaving a burning rock: a strained heave, then a deep roar dragging after it."""
    n = secs(1.45)
    size = rng.uniform(0.94, 1.07)
    x = flame(n, rng, curve(n, [(0, 260), (0.2, 900 * size), (1, 210)]), 1.3, 0.4) * curve(n, [(0, 0.15), (0.17, 1), (0.5, 0.5), (1, 0)])
    x += 0.9 * band_noise(n, rng, 40, 190) * turbulence(n, rng, 9.0, 0.45) * curve(n, [(0, 0.3), (0.25, 1), (1, 0)])
    place(x, thump(secs(0.8), 110 * size, 40 * size, 0.08, 0.2, 0.01, 2.2), 0.08, 2.4)
    x += 0.6 * crackle(n, rng, curve(n, [(0, 10), (0.3, 70), (1, 10)]), 500, 3500)
    return add_room(saturate(x, 0.9), room(0.6, rng, 2800), 0.25)


def fire_meteor_impact(rng):
    """It lands: rock and fire together, a crater's worth of boom, burning stones raining down."""
    n = secs(2.0)
    size = rng.uniform(0.94, 1.06)
    x = flame(n, rng, curve(n, [(0, 1900), (0.08, 1200 * size), (0.4, 480), (1, 170)]), 1.4, 0.35) * decay(n, 0.004, 0.27, 0.85)
    x += 1.1 * band_noise(n, rng, 35, 150) * turbulence(n, rng, 8.0, 0.5) * decay(n, 0.05, 0.5)
    place(x, click(secs(0.06), rng, 350, 6500, 0.011), 0.0, 2.6)
    place(x, click(secs(0.04), rng, 250, 2500, 0.014), 0.025, 1.8)
    place(x, thump(secs(1.2), 175 * size, 31 * size, 0.045, 0.3, 0.001, 2.6), 0.0, 3.4)
    x += 0.9 * crackle(n, rng, curve(n, [(0, 0), (0.12, 90), (0.5, 40), (1, 4)]), 300, 3000)
    return add_room(saturate(x, 1.1), room(1.0, rng, 3000), 0.3)


def fire_vent(rng):
    """Everything let out at once: a valve bursting, a flat wide ring of flame and steam."""
    n = secs(1.4)
    size = rng.uniform(0.94, 1.07)
    x = flame(n, rng, curve(n, [(0, 2600), (0.15, 1300 * size), (1, 260)]), 1.1, 0.3) * decay(n, 0.006, 0.2, 0.85)
    steam = moving_noise(n, rng, curve(n, [(0, 7500), (0.3, 5000), (1, 2200)]), 0.5) * turbulence(n, rng, 40.0, 0.25)
    x += 0.75 * steam * decay(n, 0.015, 0.3)
    place(x, click(secs(0.04), rng, 900, 9000, 0.005), 0.0, 2.2)
    place(x, thump(secs(0.6), 200 * size, 48 * size, 0.035, 0.15, 0.001, 2.0), 0.0, 2.4)
    return add_room(saturate(x + 0.5 * crackle(n, rng, curve(n, [(0, 90), (0.7, 0), (1, 0)])), 0.9), room(0.7, rng, 4500), 0.26)


def fire_kindle(rng):
    """Two seconds of heat gathering (Kindle's warm-up): embers, then a climbing draught, a heartbeat under it."""
    n = secs(2.05)
    x = flame(n, rng, curve(n, [(0, 260), (0.95, 1500), (1, 1500)]), 0.8, 0.35) * curve(n, [(0, 0.08), (0.5, 0.35), (0.95, 1), (1, 0)])
    for at, gain in ((0.1, 0.5), (0.65, 0.7), (1.1, 0.9), (1.45, 1.0), (1.72, 1.1)):
        place(x, thump(secs(0.25), 92, 56, 0.03, 0.06, 0.006, 1.6), at, 1.2 * gain)
    x += 0.6 * crackle(n, rng, curve(n, [(0, 14), (0.95, 110), (1, 30)]))
    return add_room(x, room(0.45, rng, 3500), 0.2)


def fire_kindle_burst(rng):
    """It takes: a bright, clean ignition with a warm ring in it."""
    n = secs(1.15)
    size = rng.uniform(0.95, 1.06)
    x = flame(n, rng, curve(n, [(0, 700), (0.1, 2300 * size), (0.5, 900), (1, 320)]), 1.0, 0.28) * decay(n, 0.012, 0.2, 0.9)
    t = times(n)
    for freq, gain in ((146.8, 0.6), (220.0, 0.45), (293.7, 0.35), (440.0, 0.2)):
        x += gain * np.sin(2 * np.pi * freq * t) * decay(n, 0.02, 0.28)
    place(x, click(secs(0.03), rng, 2000, 9000, 0.004), 0.0, 1.8)
    place(x, thump(secs(0.5), 180 * size, 55 * size, 0.035, 0.12, 0.002, 1.8), 0.0, 2.0)
    return add_room(x + 0.5 * crackle(n, rng, curve(n, [(0, 100), (0.5, 30), (0.75, 0), (1, 0)])), room(0.6, rng, 4500), 0.26)


def fire_crucible(rng):
    """The ring of flame standing up: a fire that runs round the circle and closes with a roar."""
    n = secs(1.9)
    run = flame(n, rng, curve(n, [(0, 900), (0.25, 1700), (0.4, 1100), (1, 260)]), 1.0, 0.35)
    pulse = 1 + 0.5 * np.sin(2 * np.pi * np.cumsum(curve(n, [(0, 6), (0.35, 16), (1, 16)])) / SR) * curve(n, [(0, 1), (0.35, 0.8), (0.45, 0), (1, 0)])
    x = run * pulse * curve(n, [(0, 0.4), (0.3, 1), (0.5, 0.6), (1, 0)])
    x += 0.8 * band_noise(n, rng, 45, 180) * curve(n, [(0, 0.4), (0.33, 1), (1, 0)])
    place(x, thump(secs(0.5), 150, 55, 0.04, 0.12, 0.002, 1.8), 0.0, 1.7)
    place(x, thump(secs(0.8), 130, 40, 0.05, 0.2, 0.004, 2.2), 0.55, 2.2)
    return add_room(saturate(x + 0.5 * crackle(n, rng, curve(n, [(0, 80), (1, 6)])), 0.9), room(0.9, rng, 3500), 0.28)


def fire_ultimate(rng):
    """The ultimate moment: a furnace door thrown open."""
    n = secs(3.0)
    x = flame(n, rng, curve(n, [(0, 500), (0.07, 1700), (0.3, 800), (1, 200)]), 1.5, 0.35) * curve(n, [(0, 0.3), (0.05, 1), (0.3, 0.55), (1, 0)])
    x += 0.35 * throat(n, rng, curve(n, [(0, 0.8), (0.1, 1.2), (1, 0.6)])) * curve(n, [(0, 0), (0.12, 1), (1, 0)]) * turbulence(n, rng, 24.0, 0.4)
    x += band_noise(n, rng, 38, 160) * turbulence(n, rng, 8.0, 0.45) * curve(n, [(0, 0.3), (0.1, 1), (1, 0)])
    place(x, click(secs(0.05), rng, 500, 7000, 0.008), 0.0, 2.2)
    place(x, thump(secs(1.3), 165, 34, 0.05, 0.32, 0.001, 2.4), 0.0, 3.1)
    x += 0.6 * crackle(n, rng, curve(n, [(0, 60), (0.3, 80), (1, 5)]))
    return add_room(saturate(x, 1.0), room(1.3, rng, 3500), 0.3)


FIRE_MOVES = {
    "fire_dash": (fire_dash, 4, "fire_burst"), "fire_breath": (fire_breath, 3, "fire_burst"),
    "fire_breath_loop": (fire_breath_loop, 1, "fire_loop"), "fire_orb_charge": (fire_orb_charge, 2, "fire_burst"),
    "fire_orb": (fire_orb, 3, "fire_burst"), "fire_meteor": (fire_meteor, 2, "fire_burst"),
    "fire_meteor_impact": (fire_meteor_impact, 2, "nova"), "fire_vent": (fire_vent, 2, "nova"),
    "fire_kindle": (fire_kindle, 1, "nova"), "fire_kindle_burst": (fire_kindle_burst, 2, "nova"),
    "fire_crucible": (fire_crucible, 1, "nova"), "fire_ultimate": (fire_ultimate, 1, "nova"),
}
