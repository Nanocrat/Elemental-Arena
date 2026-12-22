"""Shared leftovers: movement, countdown, result stings and menu sounds. The musical ones use the soundtrack's instruments and scale."""
import numpy as np

from synth_core import (add_room, band_noise, click, curve, decay, modes, moving_noise, room, secs, thump, turbulence)
from synth_music import bowed, chappa, flute, hz, koto, odaiko, rim, shime, taiko
from synth_sfx import gong, place


def jump(rng):
    """Cloth and a push off the ground."""
    n = secs(0.26)
    size = rng.uniform(0.9, 1.12)
    x = moving_noise(n, rng, curve(n, [(0, 380), (0.4, 950 * size), (1, 600)]), 0.7) * curve(n, [(0, 0.3), (0.2, 1), (1, 0)])
    place(x, thump(secs(0.12), 105 * size, 165 * size, 0.03, 0.025, 0.002), 0.0, 1.4)
    x += 0.3 * band_noise(n, rng, 1800, 6000) * curve(n, [(0, 1), (0.3, 0.5), (1, 0)]) * turbulence(n, rng, 60.0, 0.4)
    return add_room(x, room(0.18, rng, 4500, 0.004), 0.14)


def double_jump(rng):
    """A second push off nothing: a lifted swish with a small bright flick."""
    n = secs(0.42)
    size = rng.uniform(0.94, 1.08)
    x = moving_noise(n, rng, curve(n, [(0, 600), (0.45, 2100 * size), (1, 1300)]), 0.6) * curve(n, [(0, 0), (0.22, 1), (1, 0)])
    x += 0.5 * moving_noise(n, rng, curve(n, [(0, 700), (0.5, 1500 * size), (1, 1650 * size)]), 0.07) * curve(n, [(0, 0), (0.3, 1), (1, 0)])
    place(x, thump(secs(0.15), 150, 260, 0.03, 0.03, 0.003), 0.0, 1.0)
    return add_room(x, room(0.28, rng, 5500), 0.2)


def footstep(rng):
    """Soft boot on packed ground: heel, roll, grit."""
    n = secs(0.17)
    size = rng.uniform(0.85, 1.18)
    x = thump(n, 125 * size, 68 * size, 0.012, 0.022, 0.0015) * 1.3 + band_noise(n, rng, 220, 1300 * size) * decay(n, 0.001, 0.012)
    place(x, band_noise(secs(0.08), rng, 700, 4200) * decay(secs(0.08), 0.008, 0.014), rng.uniform(0.018, 0.04), rng.uniform(0.3, 0.6))
    return add_room(x, room(0.14, rng, 3500, 0.003), 0.12)


def countdown_beep(rng):
    """Wooden clappers over a small drum, on D."""
    n = secs(0.5)
    x = modes(n, [(587.3, 0.8, 0.05), (1174.7, 1.0, 0.03), (1890, 0.6, 0.016), (2960, 0.35, 0.01)], rng, 0.003)
    place(x, click(secs(0.02), rng, 1500, 8000, 0.002), 0.0, 1.2)
    place(x, taiko(rng, 1.15), 0.0, 0.7)
    return add_room(x, room(0.5, rng, 5000), 0.25)


def fight_go(rng):
    """Great drum, clappers and cymbals: go."""
    n = secs(1.5)
    x = place(np.zeros(n), odaiko(rng, 1.0, 0.25), 0.0, 0.5)
    place(x, odaiko(rng, 1.12, 0.22), 0.028, 0.25)
    place(x, modes(secs(0.4), [(587.3, 0.7, 0.05), (1174.7, 1.0, 0.035), (1762, 0.7, 0.03), (2960, 0.35, 0.012)], rng, 0.003), 0.0, 1.0)
    place(x, chappa(rng, 0.3), 0.0, 0.4)
    place(x, koto("D4", rng, 1.2), 0.0, 0.8)
    place(x, koto("A4", rng, 1.2), 0.006, 0.5)
    place(x, koto("D5", rng, 1.2), 0.012, 0.5)
    return add_room(x, room(0.9, rng, 4500), 0.25)


def victory(rng):
    """The theme's five notes climbing on the koto, answered by the flute and the great drum."""
    n = secs(3.6)
    x = np.zeros(n)
    for at, note in ((0.0, "D4"), (0.14, "Eb4"), (0.28, "G4"), (0.42, "A4"), (0.56, "Bb4"), (0.7, "D5")):
        place(x, koto(note, rng, 2.4), at, 0.7)
    for note in ("D3", "A3", "D4", "A4", "D5"):
        place(x, koto(note, rng, 2.6), 0.95 + hz(note) * 0.00003, 0.55)
    place(x, flute("D5", 1.9, rng, -1.0), 0.95, 0.55)
    place(x, odaiko(rng, 1.0, 0.35), 0.95, 0.28)
    for at, gain in ((0.42, 0.1), (0.56, 0.14), (0.7, 0.18), (0.83, 0.22)):
        place(x, taiko(rng), at, gain)
    place(x, gong(secs(2.6), rng, hz("D4"), 1.1), 0.95, 0.22)
    place(x, chappa(rng, 0.45), 0.95, 0.25)
    return add_room(x, room(1.4, rng, 4800, 0.015), 0.3)


def defeat(rng):
    """The same notes falling, a breath that gives out, one low drum."""
    n = secs(3.6)
    x = np.zeros(n)
    for at, note, press in ((0.0, "A4", 0.0), (0.34, "G4", 0.0), (0.68, "Eb4", 1.0), (1.15, "D4", 0.0)):
        place(x, koto(note, rng, 2.4, press), at, 0.75)
    place(x, koto("D3", rng, 2.4), 1.15, 0.6)
    place(x, flute("D4", 2.0, rng, -0.8, -2.0), 1.2, 0.45)
    place(x, odaiko(rng, 0.8, 0.45), 0.0, 0.22)
    place(x, odaiko(rng, 0.75, 0.5), 1.15, 0.28)
    place(x, bowed(("D2", "A2"), 2.9, rng, 500, 0.8, 1.2), 0.4, 0.22)
    return add_room(x, room(1.6, rng, 3200, 0.015), 0.32)


def ui_click(rng):
    """A seal pressed to paper: small wooden tock, a touch of pad."""
    n = secs(0.13)
    x = modes(n, [(740, 1.0, 0.012), (1290, 0.7, 0.008), (2150, 0.35, 0.005)], rng, 0.01) + 0.4 * click(n, rng, 1800, 7000, 0.0015)
    return add_room(x + 0.6 * thump(n, 260, 150, 0.01, 0.015), room(0.12, rng, 5000, 0.003), 0.12)


def ui_hover(rng):
    """The flick of a brush tip."""
    n = secs(0.09)
    x = moving_noise(n, rng, curve(n, [(0, 2200), (0.4, 4200), (1, 3000)]), 0.4) * curve(n, [(0, 0), (0.25, 1), (1, 0)])
    return x + 0.5 * modes(n, [(1480, 1.0, 0.01)], rng, 0.0)


SHARED = {
    "jump": (jump, 3, "jump"), "double_jump": (double_jump, 2, "double_jump"), "footstep": (footstep, 6, "footstep"),
    "countdown_beep": (countdown_beep, 1, "countdown_beep"), "fight_go": (fight_go, 1, "fight_go"),
    "victory": (victory, 1, "victory"), "defeat": (defeat, 1, "defeat"),
    "ui_click": (ui_click, 1, "ui_click"), "ui_hover": (ui_hover, 1, "ui_hover"),
}
