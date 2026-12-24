"""Sounds that tell the player when to press (D94). They sit above the fight: short, pitched and dry, each with its own shape,
so they can be told apart without looking.
All generated. Run: python tools/audio/synth_cues.py   (writes assets/audio/sfx/<name>.wav)

cue_parry  a blow that can be parried is about to land: one bright steel ting, high
cue_dodge  one that can't: two low drum knocks, the second lower
cue_tick   the ring is closing (Paper Sun): a dry wooden tick
cue_now    the ring touches: the same wood an octave up, with a bell on it
cue_open   an opening (answer, chase, Final Stroke): two notes going up
cue_link   your ability landed, the next one may follow: a soft low pluck
"""
import os

import numpy as np

from synth_core import ROOT, SR, add_room, click, db, limit, modes, room, secs, thump, times, write_wav
from synth_sfx import place


def bell(n, hz, tau, rng):
    return modes(n, [(hz, 1.0, tau), (hz * 2.0, 0.45, tau * 0.6), (hz * 3.01, 0.22, tau * 0.35), (hz * 5.4, 0.1, tau * 0.15)], rng, 0.0)


def cue_parry(rng):
    n = secs(0.42)
    x = bell(n, 2349, 0.09, rng) + 0.5 * bell(n, 3520, 0.05, rng)
    place(x, click(secs(0.01), rng, 4000, 14000, 0.001), 0.0, 0.8)
    return add_room(x, room(0.2, rng, 9000, 0.003), 0.1)


def cue_dodge(rng):
    n = secs(0.42)
    x = np.zeros(n)
    for at, top, low, gain in ((0.0, 420, 290, 0.8), (0.085, 300, 180, 1.2)):
        m = secs(0.3)
        place(x, thump(m, top, low, 0.02, 0.07, 0.0008, 2.4) + 0.6 * modes(m, [(low * 2.1, 1.0, 0.03), (low * 3.7, 0.6, 0.015)], rng, 0.0)
              + 0.5 * np.pad(click(secs(0.01), rng, 900, 5000, 0.002), (0, m - secs(0.01))), at, gain)
    return add_room(x, room(0.2, rng, 4000, 0.003), 0.1)


def wood(n, hz, rng):
    return modes(n, [(hz, 1.0, 0.018), (hz * 1.72, 0.7, 0.011), (hz * 2.9, 0.4, 0.006)], rng, 0.0)


def cue_tick(rng):
    return wood(secs(0.1), 880, rng)


def cue_now(rng):
    n = secs(0.36)
    return wood(n, 1760, rng) + 0.7 * bell(n, 1760, 0.08, rng)


def cue_open(rng):
    n = secs(0.5)
    x = np.zeros(n)
    place(x, bell(secs(0.3), 1175, 0.07, rng), 0.0, 0.8)
    place(x, bell(secs(0.4), 1760, 0.1, rng), 0.075, 1.0)
    return add_room(x, room(0.25, rng, 7000, 0.003), 0.12)


def cue_link(rng):
    n = secs(0.2)
    return modes(n, [(587, 1.0, 0.05), (1174, 0.5, 0.03), (1762, 0.2, 0.015)], rng, 0.0)


SOUNDS = {"cue_parry": (cue_parry, -13.0), "cue_dodge": (cue_dodge, -11.0), "cue_tick": (cue_tick, -17.0), "cue_now": (cue_now, -13.0),
          "cue_open": (cue_open, -15.0), "cue_link": (cue_link, -19.0)}

for index, (name, (design, level)) in enumerate(SOUNDS.items()):
    x = design(np.random.default_rng(9400 + index))
    head = x[:secs(0.1)]
    x = limit(x * db(level) / np.sqrt(np.mean(head ** 2)), db(-1.0), 0.02)
    fade = secs(0.02)
    x[-fade:] *= np.linspace(1, 0, fade)
    write_wav(os.path.join(ROOT, "assets", "audio", "sfx", name + ".wav"), x)
    print(name, round(len(x) / SR, 2), "s, peak", round(float(np.abs(x).max()), 2))
