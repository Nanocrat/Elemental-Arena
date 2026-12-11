"""Draws Fire's ability effects with PhotoCraft, anime cel style, in the same format as Lightning's
(tools/generate_lightning_effects_photocraft.py, whose client, layer rules and drawing it reuses):
four white 1024 px layers (glow, rim, mid, core), 4x4 = 16 frames, nothing within 4 px of a cell edge,
tinted in game with Vfx.ELEMENT_TINTS[&"fire"]. Flames are teardrop tongues whose core sits near the
base (each layer shrinks toward the tongue's root), with embers and a few dark smoke puffs.

Output: <out_dir>/<effect>/fire_<effect>_<layer>.png and <out_dir>/effects.json.
Usage: python tools/generate_fire_effects_photocraft.py [out_dir] [effect ...]  (default assets/vfx/fire/abilities)
"""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from generate_lightning_effects_photocraft import (  # noqa: E402
    FRAMES, Effect, Prim, build, circle, clamp_radius, fade, seeded, shards)
from generate_lightning_hit_photocraft import PhotoCraft  # noqa: E402

FIRE_TINTS = [[1.0, 0.43, 0.12, 0.55], [0.9, 0.24, 0.08, 1.0], [1.0, 0.59, 0.14, 1.0], [1.0, 0.94, 0.75, 1.0]]
SMOKE = frozenset({"glow", "rim"})


def tongue(bx: float, by: float, length: float, width: float, angle: float, rnd, wobble: float = 0.18) -> Prim:
    """A teardrop flame rooted at (bx, by) pointing along `angle` (the classic teardrop curve
    x = cos t, y = sin t * sin(t/2)^1.3: round base, sharp tip), bent into a gentle S. Layers shrink
    toward a point low in the flame, so the hot core sits near the base."""
    ux, uy = math.cos(angle), math.sin(angle)
    px, py = -uy, ux
    bend = rnd.uniform(-1.0, 1.0) * wobble * width * 1.6
    pts = []
    for k in range(28):
        t = k / 28 * math.tau
        along = (math.cos(t) + 1.0) * 0.5 * length * 1.12 - length * 0.12     # tip at t = 0, round base behind the root
        across = math.sin(t) * abs(math.sin(t / 2)) ** 1.3 * width * 0.62
        across += bend * math.sin(math.pi * max(0.0, along) / length) * (along / length)
        pts.append(clamp_radius(bx + ux * along + px * across, by + uy * along + py * across))
    return Prim("fill", pts, center=(bx + ux * length * 0.2, by + uy * length * 0.2), outline=False, hardness=0.72)


def ring_of_tongues(radius: float, count: int, length: float, width: float, rnd, turn: float = 0.0,
                    squash: float = 1.0, outward: bool = True) -> list[Prim]:
    prims = []
    for i in range(count):
        a = turn + i * math.tau / count + rnd.uniform(-0.12, 0.12)
        bx, by = math.cos(a) * radius, math.sin(a) * radius * squash
        direction = a if outward else -math.pi / 2
        prims.append(tongue(bx, by, length * rnd.uniform(0.75, 1.1), width, direction, rnd))
    return prims


def smoke(frame: int, key: str, start: int, end: int, count: int = 5, origin=(0.0, 0.0), spread=60.0) -> list[Prim]:
    """Dark puffs rising and swelling (drawn on glow + rim only, so they read as smoke)."""
    if frame < start or frame > end:
        return []
    rnd = seeded(key, "smoke")
    t = (frame - start) / max(end - start, 1)
    prims = []
    for _ in range(count):
        x = origin[0] + rnd.uniform(-spread, spread)
        y = origin[1] - 10 - t * rnd.uniform(30, 60)
        r = rnd.uniform(10, 18) * (0.6 + t)
        prims.append(Prim("fill", circle(r, 18, center=(x, y)), alpha=0.7 * (1 - t), center=(x, y), scaled=False,
                          outline=False, hardness=0.6, layers=SMOKE))
    return prims


def ember_streaks(f: int, key: str, count: int, origin=(0.0, 0.0), r0=(20.0, 30.0), r1=(70.0, 96.0),
                  arc=(0.0, math.tau), rise: float = 0.0, length=(10.0, 18.0), loop: bool = True,
                  start: int = 0, end: int = 15) -> list[Prim]:
    """Embers thrown off as streaks: thin glowing slivers stretched along their flight, slowing,
    shrinking and fading. `rise` bends them upward as they go. Loops wrap by phase (seamless)."""
    rnd = seeded(key, "embers")
    prims = []
    for i in range(count):
        a = rnd.uniform(*arc)
        a0, a1 = rnd.uniform(*r0), rnd.uniform(*r1)
        phase = rnd.random()
        if loop:
            p = (f / FRAMES + phase) % 1.0
        else:
            if f < start or f > end:
                continue
            p = (f - start) / max(end - start, 1)
        travel = 1.0 - (1.0 - p) ** 2
        d = a0 + (a1 - a0) * travel
        x = origin[0] + math.cos(a) * d
        y = origin[1] + math.sin(a) * d - rise * travel * travel
        vx = math.cos(a)
        vy = math.sin(a) - rise * 0.02 * travel
        n = math.hypot(vx, vy) or 1.0
        vx, vy = vx / n, vy / n
        ln = rnd.uniform(*length) * 1.4 * (1.0 - 0.55 * p)
        w = rnd.uniform(2.4, 3.6) * (1.0 - 0.45 * p)
        tail = (x - vx * ln, y - vy * ln)
        poly = [clamp_radius(x + vx * w, y + vy * w), (x - vy * w, y + vx * w), clamp_radius(*tail), (x + vy * w, y - vx * w)]
        prims.append(Prim("fill", poly, alpha=(1.0 - p) ** 0.7, center=(x, y), outline=False, hardness=0.7))
    return prims


def small_fire(f: int, key: str, cx: float, ground: float, half_width: float, max_height: float, count: int = 9) -> list[Prim]:
    """A low bed of overlapping flames (the flame-patch look at any size) with an ember bed."""
    t = f / FRAMES * math.tau
    prims = [Prim("fill", circle(half_width * 1.15, 26, center=(cx, ground - 2), squash=0.22), alpha=0.75, center=(cx, ground),
                  scaled=False, outline=False, layers=frozenset({"glow"})),
             Prim("fill", circle(half_width * 0.9, 26, center=(cx, ground), squash=0.16), alpha=0.85, center=(cx, ground),
                  outline=False, hardness=0.5, layers=frozenset({"rim", "mid", "core"}))]
    rnd0 = seeded(key, "fire")
    specs = []
    for i in range(count):
        x = cx - half_width + (i + 0.5) * (2 * half_width / count) + rnd0.uniform(-3, 3)
        centre = 1.0 - abs(x - cx) / (half_width * 1.2)
        specs.append((x, rnd0.uniform(0.45, 0.7) * half_width * 0.62, max_height * (0.4 + 0.6 * centre) * rnd0.uniform(0.85, 1.1),
                      rnd0.uniform(0, math.tau), rnd0.choice([1, 2])))
    for x, width, height, ph, speed in sorted(specs, key=lambda s: -s[2]):
        flicker = 1.0 + 0.18 * math.sin(t * speed + ph) + 0.08 * math.sin(t * 3 + ph * 1.7)
        lean = 0.12 * math.sin(t + ph * 0.5)
        prims.append(tongue(x, ground + 3, height * flicker, width, -math.pi / 2 + lean, seeded(key, round(x), f), 0.28))
    return prims


def fire_jab(f: int) -> list[Prim]:
    """Fire Combo 1/2 hits: a small burst of flame tongues and embers."""
    rnd = seeded("jab", f // 2)
    prims = []
    if f <= 5:
        prims.append(Prim("dot", [(0, 0)], {0: 14, 1: 18, 2: 16, 3: 12, 4: 8, 5: 4}[f]))
    length = {1: 40, 2: 62, 3: 70, 4: 58, 5: 40, 6: 22}.get(f)
    if length:
        prims += ring_of_tongues(8, 6, length, 22 * fade(f, 4, 7), rnd, rnd.uniform(0, math.tau))
    prims += shards(f, "jab", 7, 2, 13, r0=(16, 26), r1=(52, 72), length=(10, 16), width=(3.0, 4.5))
    return prims


def fire_finisher(f: int) -> list[Prim]:
    """Fire Combo Finisher hit: a wide flame burst, a ring of heat and a column licking upward."""
    rnd = seeded("fin", f // 2)
    prims = []
    if f <= 6:
        prims.append(Prim("dot", [(0, 0)], {0: 22, 1: 30, 2: 28, 3: 22, 4: 15, 5: 9, 6: 4}[f]))
    length = {1: 56, 2: 84, 3: 96, 4: 84, 5: 64, 6: 40, 7: 20}.get(f)
    if length:
        prims += ring_of_tongues(10, 9, length, 26 * fade(f, 5, 8), rnd, rnd.uniform(0, math.tau))
    ring = {1: (40, 10), 2: (62, 8), 3: (80, 5), 4: (92, 3)}.get(f)
    if ring:
        prims.append(Prim("stroke", circle(ring[0], 48) + circle(ring[0], 48)[:1], ring[1], 0.9,
                          layers=frozenset({"glow", "rim", "mid"})))
    if 2 <= f <= 10:
        h = 90 * fade(f, 6, 11)
        for x in (-16, 0, 16):
            prims.append(tongue(x, 10, h * rnd.uniform(0.7, 1.0), 26, -math.pi / 2 + rnd.uniform(-0.2, 0.2), rnd))
    prims += smoke(f, "fin", 7, 15, 5, (0, -10), 40)
    prims += shards(f, "fin", 10, 3, 15)
    return prims


def breath_stream(f: int) -> list[Prim]:
    """Dragon's Breath (loop, stretched along the stream): flame blobs flowing right, widening."""
    prims = []
    blobs = seeded("breath", "blobs")
    phases = [blobs.random() for _ in range(9)]
    for i, phase in enumerate(phases):
        p = (i / 9 + f / FRAMES + phase * 0.05) % 1.0
        x = -100 + p * 180
        r = 9 + p * 30
        rnd = seeded("breath", i, f)
        y = rnd.uniform(-1, 1) * (4 + p * 14)
        alpha = min(1.0, p * 5) * (1.0 if p < 0.85 else (1 - p) / 0.15)
        prim = tongue(x - r * 0.9, y, r * 2.4, r * 1.6, rnd.uniform(-0.15, 0.15), rnd, 0.25)
        prim.alpha = alpha
        prims.append(prim)
    return prims


def heat_vent_ring(f: int) -> list[Prim]:
    """Heat Vent (ground decal, top-down): a ring of flame bursting outward."""
    rnd = seeded("vent", f // 2)
    prims = []
    if f <= 3:
        prims.append(Prim("dot", [(0, 0)], {0: 24, 1: 30, 2: 22, 3: 12}[f]))
    radius = {0: 20, 1: 38, 2: 56, 3: 70, 4: 80, 5: 86, 6: 90, 7: 92, 8: 93}.get(f)
    if radius:
        length = 34 * fade(f, 4, 9)
        if length > 1:
            prims += ring_of_tongues(radius - 10, 16, min(length, 104 - radius), 18, rnd, f * 0.05)
        prims.append(Prim("stroke", circle(radius - 10, 56) + circle(radius - 10, 56)[:1], 9 * fade(f, 3, 9),
                          layers=frozenset({"glow", "rim", "mid"})))
    prims += shards(f, "vent", 12, 3, 15, r0=(40, 60), r1=(80, 98), length=(10, 16), width=(3.0, 4.5))
    return prims


def flame_patch(f: int) -> list[Prim]:
    """Burning ground / burning body (loop, stands on its ground row): a real little fire. An ember
    bed, nine overlapping flames of different widths and heights swaying in a shared breeze, each
    flickering on its own rhythm, licks breaking off the tips and rising away, sparks drifting up."""
    t = f / FRAMES * math.tau
    ground = 80.0
    prims = [Prim("fill", circle(58, 30, center=(0, ground - 2), squash=0.22), alpha=0.8, center=(0, ground),
                  scaled=False, outline=False, layers=frozenset({"glow"})),
             Prim("fill", circle(46, 30, center=(0, ground), squash=0.16), alpha=0.9, center=(0, ground),
                  outline=False, hardness=0.5, layers=frozenset({"rim", "mid", "core"}))]
    flames = seeded("patch", "flames")
    breeze = 0.16 * math.sin(t)
    specs = []
    for i in range(9):
        x = -50 + i * 12.5 + flames.uniform(-4, 4)
        centre = 1.0 - abs(x) / 62
        specs.append((x, flames.uniform(26, 40) * (0.65 + 0.35 * centre), (34 + 58 * centre) * flames.uniform(0.85, 1.1),
                      flames.uniform(0, math.tau), flames.choice([1, 2])))
    # Tall middle flames first, short outer ones over them, so the silhouette breaks up.
    for x, width, height, ph, speed in sorted(specs, key=lambda s: -s[2]):
        rnd = seeded("patch", round(x), f)
        flicker = 1.0 + 0.16 * math.sin(t * speed + ph) + 0.08 * math.sin(t * 3 + ph * 1.7)
        lean = breeze + 0.1 * math.sin(t * speed + ph * 0.5)
        prims.append(tongue(x, ground + 4, height * flicker, width, -math.pi / 2 + lean, rnd, 0.28))
    # Licks: small flames torn off the tips, rising and shrinking away (each on its own phase).
    licks = seeded("patch", "licks")
    for i in range(5):
        phase = licks.random()
        p = (f / FRAMES + phase) % 1.0
        x = licks.uniform(-34, 34) + 10 * math.sin(t + i)
        y = ground - 70 - p * 50
        size = 16 * (1.0 - p)
        if size > 3:
            lick = tongue(x, y, size * 1.6, size, -math.pi / 2 + breeze, seeded("lick", i, f), 0.2)
            lick.alpha = 1.0 - p
            prims.append(lick)
    sparks = seeded("patch", "sparks")
    for i in range(5):
        phase = sparks.random()
        p = (f / FRAMES + phase) % 1.0
        x = sparks.uniform(-46, 46) + 8 * math.sin(t * 2 + i)
        y = ground - 40 - p * 140
        if y > -100:
            prims.append(Prim("dot", [(x, y)], 2.8 * (1 - p) + 1.0, alpha=1 - p, layers=frozenset({"glow", "mid", "core"})))
    return prims

def inferno_vortex(f: int) -> list[Prim]:
    """Inferno Vortex (loop): a fire tornado. A hazy funnel body with thick flame ribbons that wind
    upward around it (each rises, wraps and fades; the back side is dimmer), tongues licking off the
    rim and flames at the base."""
    t = f / FRAMES * math.tau
    funnel = [(-18, 90), (-86, -92), (86, -92), (18, 90)]
    prims = [Prim("fill", funnel, alpha=0.55, center=(0, 0), scaled=False, outline=False, layers=frozenset({"glow"})),
             Prim("fill", funnel, alpha=0.3, center=(0, 0), scaled=False, outline=False, hardness=0.3,
                  layers=frozenset({"rim"}))]
    ribbons = seeded("vortex", "ribbons")
    for k in range(12):
        offset = ribbons.uniform(0, math.tau)
        p = (k / 12 + f / FRAMES) % 1.0
        fade_in = math.sin(math.pi * p)
        front, back = [], []
        for step in range(9):
            y = 88 - p * 150 - step * 6
            r = 20 + (86 - y) / 180 * 66
            a = offset + p * 4.0 + step * 0.2
            point = clamp_radius(math.cos(a) * r, y + math.sin(a) * r * 0.22)
            (front if math.sin(a) > 0 else back).append(point)
        width = 16 * (0.6 + 0.4 * fade_in)
        if len(front) > 1:
            prims.append(Prim("stroke", front, width, fade_in, "both", hardness=0.8))
        if len(back) > 1:
            prims.append(Prim("stroke", back, width * 0.8, fade_in * 0.4, "both", hardness=0.7))
    for i in range(7):
        rnd = seeded("vortex", "lick", i, f)
        a = i * math.tau / 7 + t / 7
        lick = tongue(math.cos(a) * 76, -90 + math.sin(a) * 12, 24 + 10 * math.sin(t * 2 + i), 20,
                      -math.pi / 2 + math.cos(a) * 0.5, rnd, 0.3)
        lick.outline = False
        lick.hardness = 0.75
        lick.alpha = 1.0 if math.sin(a) > 0 else 0.5
        prims.append(lick)
    # The fire at its foot: the flame-patch look (overlapping flames over an ember bed), sparks rising.
    prims += small_fire(f, "vortex_base", 0.0, 92.0, 44.0, 42.0, 9)
    prims += ember_streaks(f, "vortex_base", 6, origin=(0.0, 86.0), r0=(4, 10), r1=(40, 80),
                           arc=(-math.pi + 0.5, -0.5), rise=10.0, length=(8, 13))
    return prims

def fireball(f: int) -> list[Prim]:
    """Fireball / Blazing Orb (loop): a dense ball of fire. A white-hot core, a churning body, many
    small flames licking off all round (bent a little upward, as flames rise) and embers spitting
    off as streaks. No big licks, no outline."""
    t = f / FRAMES * math.tau
    prims = [Prim("fill", circle(74, 32), alpha=0.55, center=(0, 0), scaled=False, outline=False, layers=frozenset({"glow"}))]
    puffs = seeded("ball2", "puffs")
    for i in range(24):
        a = puffs.uniform(0, math.tau)
        d = puffs.uniform(0, 20)
        ph = puffs.uniform(0, math.tau)
        x = math.cos(a + 0.5 * math.sin(t + ph)) * d
        y = math.sin(a + 0.5 * math.sin(t + ph)) * d
        r = puffs.uniform(13, 20) * (1 + 0.14 * math.sin(t * 2 + ph))
        prims.append(Prim("fill", circle(r, 18, center=(x, y)), center=(x, y), outline=False, hardness=0.65,
                          layers=frozenset({"glow", "rim", "mid"})))
    licks = seeded("ball2", "licks")
    for i in range(16):
        a = i * math.tau / 16 + licks.uniform(-0.15, 0.15) + t / 16
        up = -math.pi / 2
        direction = a + (math.atan2(math.sin(up - a), math.cos(up - a))) * 0.4
        length = licks.uniform(14, 30) * (1 + 0.3 * math.sin(t * 2 + i * 1.9))
        bx, by = math.cos(a) * 24, math.sin(a) * 24
        lick = tongue(bx, by, length, licks.uniform(11, 16), direction, seeded("ball2", i, f), 0.3)
        lick.layers = frozenset({"glow", "rim", "mid"})
        prims.append(lick)
    heart = seeded("ball2", "heart")
    for i in range(5):
        a = heart.uniform(0, math.tau) + t * 0.5
        x, y = math.cos(a) * heart.uniform(0, 8), math.sin(a) * heart.uniform(0, 8)
        prims.append(Prim("fill", circle(heart.uniform(9, 14), 16, center=(x, y)), alpha=0.85, center=(x, y), scaled=False,
                          outline=False, hardness=0.3, layers=frozenset({"core"})))
    prims += ember_streaks(f, "ball2", 7, r0=(26, 34), r1=(70, 96), rise=18.0, length=(10, 16))
    return prims

def fire_explosion(f: int) -> list[Prim]:
    """Meteor / Blazing Orb / Sunfall impact: a round blast breaking into tongues, smoke and embers."""
    rnd = seeded("boom", f // 2)
    prims = []
    if f <= 2:
        prims.append(Prim("dot", [(0, 0)], {0: 34, 1: 46, 2: 40}[f]))
    blast = {1: 54, 2: 76, 3: 88, 4: 84, 5: 70}.get(f)
    if blast:
        prims.append(Prim("fill", circle(blast, 32, wobble=7, rnd=rnd), center=(0, 0)))
    length = {3: 40, 4: 60, 5: 70, 6: 64, 7: 48, 8: 30, 9: 16}.get(f)
    if length:
        prims += ring_of_tongues(min(blast or 60, 60), 12, length, 30 * fade(f, 6, 10), rnd, rnd.uniform(0, math.tau))
    ring = {1: (60, 10), 2: (80, 7), 3: (94, 4), 4: (100, 2.5)}.get(f)
    if ring:
        prims.append(Prim("stroke", circle(ring[0], 56) + circle(ring[0], 56)[:1], ring[1], 0.9,
                          layers=frozenset({"glow", "rim", "mid"})))
    prims += smoke(f, "boom", 6, 15, 8, (0, -6), 60)
    prims += shards(f, "boom", 14, 2, 15, r0=(30, 50), r1=(80, 98))
    return prims


def sun_orb(f: int) -> list[Prim]:
    """Sunfall's sun (loop): a white-yellow heart shading to deep orange at the limb, a faintly
    churning granulated face, long uneven corona rays, a wide soft halo, two small plasma loops on
    the rim and specks of plasma streaming off."""
    t = f / FRAMES * math.tau
    glow = frozenset({"glow"})
    prims = [Prim("fill", circle(100, 44), alpha=0.3, center=(0, 0), scaled=False, outline=False, layers=glow),
             Prim("fill", circle(76, 44), alpha=0.5, center=(0, 0), scaled=False, outline=False, layers=glow)]
    rays = seeded("sun2", "rays")
    for i in range(40):
        a = i * math.tau / 40 + rays.uniform(-0.05, 0.05) + t / 40
        length = rays.uniform(12, 46) * (1 + 0.3 * math.sin(t * 2 + i * 2.3))
        ray = tongue(math.cos(a) * 50, math.sin(a) * 50, length, rays.uniform(3.5, 6.5), a, seeded("ray", i, f), 0.15)
        ray.alpha = rays.uniform(0.6, 0.95)
        ray.hardness = 0.35
        ray.layers = frozenset({"glow", "rim", "mid"})
        prims.append(ray)
    # The disc in three bands: deep orange limb (rim), orange body (mid), white-yellow heart (core).
    prims.append(Prim("fill", circle(56, 48), center=(0, 0), scaled=False, outline=False, hardness=0.85, layers=frozenset({"rim"})))
    prims.append(Prim("fill", circle(50, 48), center=(0, 0), scaled=False, outline=False, hardness=0.45, layers=frozenset({"mid"})))
    prims.append(Prim("fill", circle(40, 48), center=(0, 0), scaled=False, outline=False, hardness=0.05, layers=frozenset({"core"})))
    cells = seeded("sun2", "cells")
    for i in range(16):
        a = cells.uniform(0, math.tau) + t / 10
        d = cells.uniform(4, 40)
        x, y = math.cos(a) * d, math.sin(a) * d
        r = cells.uniform(5, 9) * (1 + 0.3 * math.sin(t * 2 + i))
        prims.append(Prim("fill", circle(r, 14, center=(x, y)), alpha=0.18, center=(x, y), scaled=False, outline=False,
                          hardness=0.2, layers=frozenset({"core"})))
    for base_a, size in ((0.7, 1.0), (3.6, 0.7)):
        pa = base_a + t / 24
        loop = [(math.cos(pa + k * 0.07) * (54 + 16 * size * math.sin(math.pi * k / 8)),
                 math.sin(pa + k * 0.07) * (54 + 16 * size * math.sin(math.pi * k / 8))) for k in range(9)]
        prims.append(Prim("stroke", loop, 6 * size, 0.55, "both", hardness=0.2, layers=frozenset({"glow", "mid"})))
    prims += ember_streaks(f, "sun2", 9, r0=(54, 60), r1=(84, 100), rise=0.0, length=(8, 14))
    return prims

def flame_jump(f: int) -> list[Prim]:
    """Fire double jump: flame blasting down from the feet and splashing on the ground."""
    rnd = seeded("fjump", f // 2)
    feet, ground = -44.0, 74.0
    prims = []
    length = {0: 40, 1: 80, 2: 110, 3: 116, 4: 104, 5: 80, 6: 52, 7: 26}.get(f)
    if length:
        for dx in (-16, 0, 16):
            prims.append(tongue(dx * 0.4, feet, min(length, ground - feet + 6), 30 * fade(f, 5, 8),
                                math.pi / 2 + dx * 0.012, rnd))
    splash = {2: 50, 3: 72, 4: 84, 5: 78, 6: 60, 7: 36}.get(f)
    if splash:
        for side in (-1, 1):
            for k in range(3):
                a = -math.pi / 2 + side * (0.6 + k * 0.35)
                prims.append(tongue(side * (12 + k * 14), ground, splash * (0.6 - k * 0.12), 18,
                                    a, rnd))
    prims += smoke(f, "fjump", 6, 15, 4, (0, ground - 10), 50)
    return prims


EFFECTS = [
    Effect("fire_jab", 0.3, False, fire_jab, FIRE_TINTS, "Fire Combo 1/2 hits"),
    Effect("fire_finisher", 0.45, False, fire_finisher, FIRE_TINTS, "Fire Combo Finisher hit"),
    Effect("breath_stream", 0.3, True, breath_stream, FIRE_TINTS, "Dragon's Breath stream (loop, stretched)"),
    Effect("heat_vent_ring", 0.5, False, heat_vent_ring, FIRE_TINTS, "Heat Vent ring of flame (ground)"),
    Effect("flame_patch", 0.6, True, flame_patch, FIRE_TINTS, "Burning ground, Flame Dash trail, Burn (loop)"),
    Effect("inferno_vortex", 0.5, True, inferno_vortex, FIRE_TINTS, "Inferno Vortex fire tornado (loop)"),
    Effect("fireball", 0.3, True, fireball, FIRE_TINTS, "Fireballs, Meteor, Blazing Orb charge (loop)"),
    Effect("fire_explosion", 0.6, False, fire_explosion, FIRE_TINTS, "Meteor / Blazing Orb / Sunfall impact"),
    Effect("sun_orb", 0.8, True, sun_orb, FIRE_TINTS, "Sunfall's sun (loop)"),
    Effect("flame_jump", 0.35, False, flame_jump, FIRE_TINTS, "Fire double jump under the feet"),
]


def main() -> None:
    out_dir = Path(sys.argv[1] if len(sys.argv) > 1 else Path(__file__).resolve().parent.parent / "assets/vfx/fire/abilities").resolve()
    only = set(sys.argv[2:])
    out_dir.mkdir(parents=True, exist_ok=True)
    pc = PhotoCraft(out_dir)
    try:
        for effect in EFFECTS:
            if not only or effect.name in only:
                build(pc, effect, out_dir, "fire")
    finally:
        pc.close()
    meta = {e.name: {"seconds": e.seconds, "loop": e.loop, "tints": e.tints, "note": e.note} for e in EFFECTS}
    (out_dir / "effects.json").write_text(json.dumps(meta, indent=1))


if __name__ == "__main__":
    main()
