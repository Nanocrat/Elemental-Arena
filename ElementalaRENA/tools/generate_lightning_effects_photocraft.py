"""Draws every Lightning ability effect with PhotoCraft (photocraft-cli serve), anime cel style.

Same format as the hit (tools/generate_lightning_hit_photocraft.py): per effect four white 1024 px
layers (glow, rim, mid, core), 4x4 = 16 frames, nothing within 4 px of a cell edge, tinted and
stacked in game. Each effect is a list of primitives per frame (strokes, filled shapes, dots); one
primitive is drawn on every layer at that layer's width/scale, so the rim is a solid outline, mid
and core sit inside it, and glow is a blurred halo.

Output: <out_dir>/<effect>/lightning_<effect>_<layer>.png and <out_dir>/effects.json (timing, loop,
tints per effect, read by the preview and the game).

Usage: python tools/generate_lightning_effects_photocraft.py [out_dir] [effect ...]
  out_dir defaults to assets/vfx/lightning/abilities.
"""
from __future__ import annotations

import json
import math
import random
import sys
import zlib
from dataclasses import dataclass, field
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from generate_lightning_hit_photocraft import (  # noqa: E402  (shared client and bolt maths)
    CELL, FRAMES, GRID, LAYERS, SIZE, PhotoCraft, clamp_radius, clear_cell_borders, jagged)

ALL = frozenset(LAYERS)
STROKE_WIDTH = {"glow": 2.1, "rim": 1.0, "mid": 0.55, "core": 0.22}
FILL_SCALE = {"glow": 1.1, "rim": 1.0, "mid": 0.78, "core": 0.5}
OUTLINE = {"glow": 14.0, "rim": 6.0}
DOT_SCALE = {"glow": 1.5, "rim": 1.0, "mid": 0.72, "core": 0.42}
GLOW_BLUR = 7.0
LIGHTNING_TINTS = [[0.55, 0.48, 1.0, 0.6], [0.4, 0.35, 1.0, 1.0], [0.67, 0.75, 1.0, 1.0], [0.96, 0.98, 1.0, 1.0]]
CLOUD_TINTS = [[0.16, 0.16, 0.26, 0.6], [0.11, 0.11, 0.17, 1.0], [0.25, 0.26, 0.36, 1.0], [0.82, 0.85, 1.0, 1.0]]


@dataclass
class Prim:
    kind: str                                   # "stroke" | "fill" | "dot"
    points: list
    width: float = 6.0                          # stroke rim width / dot rim radius
    alpha: float = 1.0
    taper: str = "none"                         # "none" | "out" (thick start) | "both" (thick middle)
    closed: bool = False
    layers: frozenset = ALL
    center: tuple | None = None                 # fill: scale about this point
    scaled: bool = True                         # fill: shrink per layer (False = same shape on every layer)
    outline: bool = True                        # fill: trace a rim/glow outline around it
    hardness: float | None = None               # brush edge (None = hard, glow soft)


@dataclass
class Effect:
    name: str
    seconds: float
    loop: bool
    frames: callable
    tints: list = field(default_factory=lambda: LIGHTNING_TINTS)
    note: str = ""


def seeded(*key) -> random.Random:
    return random.Random(zlib.crc32(repr(key).encode()))


def fade(frame: int, start: int, end: int) -> float:
    """1 before `start`, linear to 0 at `end`."""
    if frame < start:
        return 1.0
    return max(0.0, 1.0 - (frame - start + 1) / (end - start + 1))


def star(outer: float, spikes: int, rnd: random.Random, inner: float = 0.3, center=(0.0, 0.0),
         squash: float = 1.0, turn: float | None = None) -> list:
    turn = rnd.uniform(0, math.tau) if turn is None else turn
    points = []
    for i in range(spikes * 2):
        angle = turn + i * math.pi / spikes
        radius = outer * (rnd.uniform(0.55, 1.0) if i % 2 == 0 else rnd.uniform(inner - 0.05, inner + 0.05))
        points.append(clamp_radius(center[0] + math.cos(angle) * radius, center[1] + math.sin(angle) * radius * squash))
    return points


def circle(radius: float, n: int = 40, center=(0.0, 0.0), squash: float = 1.0, wobble: float = 0.0,
           rnd: random.Random | None = None) -> list:
    points = []
    for i in range(n):
        angle = i / n * math.tau
        r = radius + (rnd.uniform(-wobble, wobble) if rnd and wobble else 0.0)
        points.append(clamp_radius(center[0] + math.cos(angle) * r, center[1] + math.sin(angle) * r * squash))
    return points


def jagged_ring(radius: float, rnd: random.Random, n: int = 14, squash: float = 1.0, rough: float = 0.18,
                center=(0.0, 0.0)) -> list:
    """A crackling closed ring: zig-zag between points on a circle."""
    corners = circle(radius, n, center, squash)
    path = []
    for a, b in zip(corners, corners[1:] + corners[:1]):
        path.extend(jagged(a, b, rnd, depth=2, roughness=rough)[:-1])
    return [clamp_radius(x, y) for x, y in path] + [path[0]]


def diamond(cx: float, cy: float, angle: float, length: float, width: float) -> list:
    ux, uy = math.cos(angle), math.sin(angle)
    return [clamp_radius(cx + ux * length * 0.6, cy + uy * length * 0.6), (cx - uy * width, cy + ux * width),
            (cx - ux * length * 0.4, cy - uy * length * 0.4), (cx + uy * width, cy - ux * width)]


def shards(frame: int, key: str, count: int, start: int, end: int, r0=(20, 36), r1=(66, 86),
           length=(20, 32), width=(4.0, 6.5), arc=(0.0, math.tau), origin=(0.0, 0.0)) -> list[Prim]:
    """Spark shards flying out from `origin` between frames start..end, slowing and fading."""
    if frame < start or frame > end:
        return []
    rnd = seeded(key, "shards")
    t = (frame - start) / max(end - start, 1)
    travel = 1.0 - (1.0 - t) ** 2.4
    alpha = 1.0 if t < 0.6 else max(0.0, 1.0 - (t - 0.6) / 0.4)
    prims = []
    for _ in range(count):
        angle = rnd.uniform(*arc)
        a, b = rnd.uniform(*r0), rnd.uniform(*r1)
        d = a + (b - a) * travel
        cx, cy = origin[0] + math.cos(angle) * d, origin[1] + math.sin(angle) * d
        poly = diamond(cx, cy, angle, rnd.uniform(*length) * (1 - t * 0.65), rnd.uniform(*width) * (1 - t * 0.5))
        prims.append(Prim("fill", poly, alpha=alpha, center=(cx, cy)))
    return prims


def bolt(start, end, rnd, width, alpha=1.0, depth=3, rough=0.42, taper="out", layers=ALL) -> Prim:
    return Prim("stroke", jagged(start, end, rnd, depth=depth, roughness=rough), width, alpha, taper, layers=layers)


def radial_bolts(frame: int, key: str, count: int, reach: float, width: float, rnd_frame: int,
                 alpha: float = 1.0, forks: bool = True, start_r: float = 0.0) -> list[Prim]:
    rnd = seeded(key, "bolts", rnd_frame)
    base = rnd.uniform(0, math.tau)
    prims = []
    for i in range(count):
        angle = base + i * math.tau / count + rnd.uniform(-0.35, 0.35)
        length = reach * rnd.uniform(0.75, 1.0)
        s = (math.cos(angle) * start_r, math.sin(angle) * start_r)
        e = (math.cos(angle) * length, math.sin(angle) * length)
        main = bolt(s, e, rnd, width, alpha)
        prims.append(main)
        if forks:
            pivot = main.points[len(main.points) * 2 // 3]
            fa = angle + rnd.choice([-1, 1]) * rnd.uniform(0.45, 0.8)
            fl = length * rnd.uniform(0.25, 0.38)
            prims.append(bolt(pivot, (pivot[0] + math.cos(fa) * fl, pivot[1] + math.sin(fa) * fl), rnd, width * 0.6, alpha, depth=2))
    return prims


# ------------------------------------------------------------------------------------- effects

def spark_snap(f: int) -> list[Prim]:
    """Autos: a small fast 5-point snap with stubby bolts."""
    rnd = seeded("snap", f // 2)
    prims = []
    outer = {0: 0, 1: 46, 2: 60, 3: 52, 4: 40, 5: 28, 6: 15}.get(f, 0)
    if f <= 6:
        prims.append(Prim("dot", [(0, 0)], {0: 12, 1: 13, 2: 12, 3: 9, 4: 7, 5: 5, 6: 3}[f]))
    if outer:
        prims.append(Prim("fill", star(outer, 5, rnd, 0.32), center=(0, 0)))
    if 1 <= f <= 7:
        prims += radial_bolts(f, "snap", 3, {1: 50, 2: 70, 3: 76}.get(f, 76), 8 * fade(f, 5, 8), f // 2, forks=False, start_r=12)
    prims += shards(f, "snap", 6, 2, 13, r0=(16, 26), r1=(52, 70), length=(14, 22), width=(3.0, 4.5))
    return prims


def finisher_slash(f: int) -> list[Prim]:
    """Bolt Finisher: a horizontal slash of lightning with speed lines, breaking apart."""
    rnd = seeded("slash", f // 2)
    tilt = math.radians(-10)
    rot = lambda x, y: (x * math.cos(tilt) - y * math.sin(tilt), x * math.sin(tilt) + y * math.cos(tilt))
    prims = []
    if f == 0:
        prims.append(Prim("stroke", [rot(-100, 0), rot(100, 0)], 4, 0.9, "both", layers=frozenset({"rim", "mid", "core"})))
    if 1 <= f <= 5:
        width = {1: 16, 2: 18, 3: 15, 4: 12, 5: 9}[f]
        path = [rot(x, y) for x, y in jagged((-104, 0), (104, 0), rnd, depth=4, roughness=0.22)]
        prims.append(Prim("stroke", path, width, taper="both"))
        for _ in range(2):
            pivot = path[rnd.randrange(len(path) // 4, len(path) * 3 // 4)]
            fa = rnd.choice([-1, 1]) * rnd.uniform(1.0, 1.6) + tilt
            prims.append(bolt(pivot, (pivot[0] + math.cos(fa) * 40, pivot[1] + math.sin(fa) * 40), rnd, width * 0.5, depth=2))
    if 6 <= f <= 10:
        path = [rot(x, y) for x, y in jagged((-104, 0), (104, 0), seeded("slash", 2), depth=4, roughness=0.22)]
        gap = (f - 5) * 3
        drift = (f - 5) * 4.0
        width = 10 * fade(f, 7, 11)
        for piece in range(4):
            seg = path[piece * 4: piece * 4 + 4 - (1 if gap > 6 else 0)]
            if len(seg) < 2:
                continue
            side = -1 if piece < 2 else 1
            seg = [(x + side * drift, y) for x, y in seg]
            prims.append(Prim("stroke", seg, width, taper="both"))
    outer = {1: 70, 2: 82, 3: 62, 4: 40, 5: 22}.get(f)
    if outer:
        prims.append(Prim("fill", star(outer, 8, rnd, 0.28), center=(0, 0)))
        prims.append(Prim("dot", [(0, 0)], outer * 0.3))
    if 2 <= f <= 9:
        lines = seeded("slash", "lines")
        for i in range(6):
            y = lines.choice([-1, 1]) * lines.uniform(22, 62)
            x0 = lines.uniform(-90, -40) + (f - 2) * 6
            length = lines.uniform(40, 80) * fade(f, 6, 10)
            prims.append(Prim("stroke", [rot(x0, y), rot(min(x0 + length, 100), y)], 3.2, 0.9, "both",
                              layers=frozenset({"rim", "mid", "core"})))
    prims += shards(f, "slash", 8, 3, 15, arc=(-0.6, 0.6)) + shards(f, "slash2", 6, 3, 15, arc=(math.pi - 0.6, math.pi + 0.6))
    return prims


def ball_orb(f: int) -> list[Prim]:
    """Ball Lightning (loop): a cel orb with arcs crawling over it; four-fold, quarter turn per loop."""
    rnd = seeded("orb", f)
    spin = f / FRAMES * (math.tau / 4)
    prims = [Prim("fill", circle(40, 28, wobble=2.0, rnd=rnd), center=(0, 0))]
    for i in range(4):
        a = spin + i * math.tau / 4
        p0 = (math.cos(a) * 38, math.sin(a) * 38)
        mid = (math.cos(a + 0.45) * rnd.uniform(66, 80), math.sin(a + 0.45) * rnd.uniform(66, 80))
        p1 = (math.cos(a + 0.95) * 38, math.sin(a + 0.95) * 38)
        path = jagged(p0, mid, rnd, depth=2, roughness=0.5)[:-1] + jagged(mid, p1, rnd, depth=2, roughness=0.5)
        prims.append(Prim("stroke", path, 6.5, taper="both"))
    if f % 2 == 0:
        prims.append(Prim("stroke", jagged_ring(88, rnd, 12, rough=0.12), 3.0, 0.7, layers=frozenset({"glow", "rim", "mid"})))
    prims.append(Prim("dot", [(rnd.uniform(-6, 6), rnd.uniform(-6, 6))], 14, layers=frozenset({"core", "mid"})))
    return prims


def ball_detonate(f: int) -> list[Prim]:
    """Ball Lightning detonation: big star, seven bolts, double shock ring."""
    rnd = seeded("boom", f // 2)
    prims = []
    if f <= 6:
        prims.append(Prim("dot", [(0, 0)], {0: 30, 1: 40, 2: 36, 3: 28, 4: 18, 5: 10, 6: 5}[f]))
    outer = {1: 90, 2: 104, 3: 96, 4: 78, 5: 54, 6: 30}.get(f)
    if outer:
        prims.append(Prim("fill", star(outer, 12, rnd, 0.26), center=(0, 0)))
    for delay, scale in ((0, 1.0), (2, 0.8)):
        k = f - delay
        ring = {1: (40, 12), 2: (64, 9), 3: (82, 6), 4: (94, 4), 5: (100, 2.5)}.get(k)
        if ring:
            prims.append(Prim("stroke", circle(ring[0] * scale, 56) + circle(ring[0] * scale, 56)[:1], ring[1], 0.9,
                              layers=frozenset({"glow", "rim", "mid"})))
    if 1 <= f <= 10:
        prims += radial_bolts(f, "boom", 7, 104 * min(1.0, 0.5 + f * 0.17) * fade(f, 8, 11), 12 * fade(f, 6, 11), f // 2)
    prims += shards(f, "boom", 14, 3, 15, r0=(28, 44), r1=(80, 98))
    return prims


def blink_strike(f: int) -> list[Prim]:
    """Blink departure: a bolt cracks down onto the spot you vanish from."""
    rnd = seeded("blink", f // 2)
    ground = 78.0
    prims = []
    if f == 0:
        prims.append(bolt((0, -104), (0, ground), rnd, 3.5, depth=4, rough=0.25, taper="none"))
    if 1 <= f <= 8:
        width = {1: 17, 2: 19, 3: 15, 4: 13, 5: 10, 6: 7, 7: 5, 8: 3}[f]
        prims.append(bolt((rnd.uniform(-10, 10), -104), (0, ground), rnd, width, depth=4, rough=0.25, taper="none"))
        if f <= 5:
            path = prims[-1].points
            for _ in range(2):
                pivot = path[rnd.randrange(3, len(path) - 4)]
                fa = math.pi / 2 + rnd.choice([-1, 1]) * rnd.uniform(0.6, 1.0)
                prims.append(bolt(pivot, (pivot[0] + math.cos(fa) * 36, pivot[1] + math.sin(fa) * 36), rnd, width * 0.5, depth=2))
    outer = {1: 60, 2: 74, 3: 64, 4: 46, 5: 28}.get(f)
    if outer:
        prims.append(Prim("fill", star(outer, 9, rnd, 0.3, center=(0, ground), squash=0.32), center=(0, ground)))
    prims += shards(f, "blink", 9, 2, 14, r0=(10, 20), r1=(40, 70), arc=(math.pi + 0.3, math.tau - 0.3), origin=(0, ground))
    return prims


def blink_arrive(f: int) -> list[Prim]:
    """Blink arrival: a crackling ring bursts out where you reappear."""
    rnd = seeded("arrive", f // 2)
    prims = []
    if f <= 4:
        prims.append(Prim("dot", [(0, 0)], {0: 16, 1: 22, 2: 18, 3: 11, 4: 5}[f]))
    radius = {1: 26, 2: 46, 3: 62, 4: 74, 5: 82, 6: 88, 7: 92}.get(f)
    if radius:
        prims.append(Prim("stroke", jagged_ring(radius, rnd, 10, rough=0.22), 10 * fade(f, 4, 8), taper="none"))
    outer = {1: 50, 2: 56, 3: 40, 4: 22}.get(f)
    if outer:
        prims.append(Prim("fill", star(outer, 6, rnd, 0.3), center=(0, 0)))
    prims += shards(f, "arrive", 10, 2, 13)
    return prims


def afterimage_crackle(f: int) -> list[Prim]:
    """Blink afterimage (loop): little arcs jumping over a body-sized area."""
    rnd = seeded("after", f)
    prims = []
    for _ in range(3):
        cx, cy = rnd.uniform(-34, 34), rnd.uniform(-86, 86)
        a = rnd.uniform(0, math.tau)
        length = rnd.uniform(26, 44)
        prims.append(bolt((cx, cy), (cx + math.cos(a) * length, cy + math.sin(a) * length), rnd, 6, depth=2, rough=0.55, taper="both"))
    for _ in range(2):
        prims.append(Prim("dot", [(rnd.uniform(-40, 40), rnd.uniform(-92, 92))], rnd.uniform(3, 5)))
    return prims


def thunderclap_ground(f: int) -> list[Prim]:
    """Thunderclap (ground decal, top-down): radial cracks and a crackling ring spreading out."""
    rnd = seeded("clap", min(f, 6) // 2)
    prims = []
    if f <= 3:
        prims.append(Prim("dot", [(0, 0)], {0: 22, 1: 26, 2: 20, 3: 12}[f]))
    reach = {0: 30, 1: 58, 2: 82, 3: 96}.get(f, 104)
    alpha = fade(f, 8, 15)
    if alpha > 0:
        width = 11 * (1.0 if f < 6 else max(0.4, 1 - (f - 5) * 0.12))
        for p in radial_bolts(f, "clap", 9, reach, width, min(f, 6) // 2, alpha, forks=True, start_r=14):
            prims.append(p)
    radius = {2: 64, 3: 80, 4: 90, 5: 96, 6: 98, 7: 100}.get(f)
    if radius:
        prims.append(Prim("stroke", jagged_ring(radius, rnd, 16, rough=0.15), 7 * fade(f, 5, 8)))
    outer = {1: 54, 2: 66, 3: 44, 4: 22}.get(f)
    if outer:
        prims.append(Prim("fill", star(outer, 8, rnd, 0.3), center=(0, 0)))
    return prims


def counter_guard(f: int) -> list[Prim]:
    """Counter Surge window (loop): a crackling hexagon; a sixth of a turn per loop."""
    rnd = seeded("guard", f)
    turn = f / FRAMES * (math.tau / 6)
    corners = [(math.cos(turn + i * math.tau / 6) * 94, math.sin(turn + i * math.tau / 6) * 94) for i in range(6)]
    prims = []
    for a, b in zip(corners, corners[1:] + corners[:1]):
        prims.append(Prim("stroke", jagged(a, b, rnd, depth=2, roughness=0.16), 6.0, taper="both"))
        prims.append(Prim("dot", [a], 5.5))
    inner = [(x * 0.84, y * 0.84) for x, y in corners]
    prims.append(Prim("stroke", inner + inner[:1], 2.5, 0.55, layers=frozenset({"glow", "rim", "mid"})))
    return prims


def counter_cross(f: int) -> list[Prim]:
    """Counter Surge success: a big X-cross flash, the heaviest hit frame in the kit."""
    rnd = seeded("cross", f // 2)
    prims = []
    half = {0: 40, 1: 80, 2: 104, 3: 100, 4: 86, 5: 64, 6: 42, 7: 20}.get(f)
    if half:
        width = {0: 6, 1: 14, 2: 18, 3: 15, 4: 12, 5: 9, 6: 6, 7: 4}[f]
        for angle, h, w in ((math.pi / 4, half, width), (-math.pi / 4, half, width),
                            (0.0, half * 0.55, width * 0.45), (math.pi / 2, half * 0.55, width * 0.45)):
            ux, uy = math.cos(angle), math.sin(angle)
            spike = [clamp_radius(ux * h, uy * h), (-uy * w, ux * w), clamp_radius(-ux * h, -uy * h), (uy * w, -ux * w)]
            prims.append(Prim("fill", spike, center=(0, 0)))
        prims.append(Prim("dot", [(0, 0)], width * 1.6))
    ring = {2: (60, 8), 3: (78, 5.5), 4: (90, 3.5), 5: (98, 2)}.get(f)
    if ring:
        prims.append(Prim("stroke", circle(ring[0], 48) + circle(ring[0], 48)[:1], ring[1], 0.9, layers=frozenset({"glow", "rim", "mid"})))
    if 2 <= f <= 7:
        prims += radial_bolts(f, "cross", 4, 70, 7 * fade(f, 5, 8), f // 2, forks=False, start_r=20)
    prims += shards(f, "cross", 10, 3, 15)
    return prims


def overcharge_sparks(f: int) -> list[Prim]:
    """Overcharge (loop): small sparks popping over the body; each spark lives 4 frames, wrapping."""
    prims = []
    events = seeded("over", "events")
    for i in range(10):
        start = (i * 16 // 10 + events.randrange(0, 2)) % FRAMES
        cx, cy = events.uniform(-56, 56), events.uniform(-80, 80)
        a = events.uniform(0, math.tau)
        age = (f - start) % FRAMES
        if age > 3:
            continue
        rnd = seeded("over", i, age)
        size = [18, 30, 22, 12][age]
        prims.append(Prim("fill", star(size, 4, rnd, 0.28, center=(cx, cy)), center=(cx, cy)))
        if age < 3:
            hop = 26 + age * 10
            prims.append(bolt((cx, cy), (cx + math.cos(a) * hop, cy + math.sin(a) * hop), rnd, 7 - age * 1.5, depth=2, rough=0.5, taper="out"))
    return prims


def rail_charge(f: int) -> list[Prim]:
    """Rail Shot charging (loop): streaks pulled into a pulsing core."""
    prims = []
    streaks = seeded("charge", "streaks")
    for i in range(10):
        angle = streaks.uniform(0, math.tau)
        phase = streaks.random()
        t = (f / FRAMES + phase) % 1.0
        r = 100 - t * 76
        length = 22 * (1 - t * 0.5)
        alpha = min(1.0, t * 4)
        p0 = (math.cos(angle) * r, math.sin(angle) * r)
        p1 = clamp_radius(math.cos(angle) * (r + length), math.sin(angle) * (r + length))
        prims.append(Prim("stroke", [p1, p0], 3.4, alpha, "out", layers=frozenset({"glow", "rim", "mid", "core"})))
    pulse = 18 + 4 * math.sin(f / FRAMES * math.tau * 2)
    rnd = seeded("charge", f)
    prims.append(Prim("fill", circle(pulse, 20, wobble=1.5, rnd=rnd), center=(0, 0)))
    for i in range(3):
        a = rnd.uniform(0, math.tau)
        prims.append(bolt((math.cos(a) * pulse, math.sin(a) * pulse), (math.cos(a) * (pulse + 18), math.sin(a) * (pulse + 18)),
                          rnd, 3.5, depth=2, rough=0.5))
    return prims


def rail_beam(f: int) -> list[Prim]:
    """Rail Shot beam (loop, stretched along the shot): a near-straight core bolt with crawling strands."""
    rnd = seeded("beam", f)
    prims = [Prim("stroke", jagged((-104, 0), (104, 0), rnd, depth=4, roughness=0.1), 15, taper="both")]
    for side in (-1, 1):
        path = jagged((-100, side * 9), (100, side * 9), rnd, depth=4, roughness=0.11)
        prims.append(Prim("stroke", path, 4.5, 0.9, "both"))
    return prims


def rail_muzzle(f: int) -> list[Prim]:
    """Rail Shot muzzle: a forward star and a cone of sparks (fires toward +x)."""
    rnd = seeded("muzzle", f // 2)
    prims = []
    outer = {0: 40, 1: 80, 2: 100, 3: 82, 4: 56, 5: 32, 6: 14}.get(f)
    if outer:
        prims.append(Prim("fill", star(outer, 6, rnd, 0.3, squash=0.6), center=(0, 0)))
        prims.append(Prim("dot", [(0, 0)], outer * 0.28))
    if 1 <= f <= 6:
        for _ in range(3):
            a = rnd.uniform(-0.5, 0.5)
            prims.append(bolt((10, 0), (math.cos(a) * 96, math.sin(a) * 96), rnd, 7 * fade(f, 4, 7), depth=3))
    prims += shards(f, "muzzle", 9, 2, 13, arc=(-0.55, 0.55))
    return prims


def _cloud_lumps() -> list[tuple[float, float, float, float]]:
    """(x, y, radius, phase) puffs: big in the middle, small and ragged at the ends, on a flat base."""
    rnd = seeded("cloud", "lumps")
    lumps = []
    for i in range(17):
        x = -88 + i * 11 + rnd.uniform(-4, 4)
        r = (14 + 22 * (1 - (x / 96) ** 2)) * rnd.uniform(0.8, 1.15)
        lumps.append((x, 26 - r * rnd.uniform(0.75, 1.05), r, rnd.uniform(0, math.tau)))
    # A second, higher row of smaller puffs gives the top a broken, towering edge.
    for i in range(9):
        x = -60 + i * 15 + rnd.uniform(-6, 6)
        r = rnd.uniform(13, 22) * (1 - abs(x) / 150)
        lumps.append((x, -22 - (1 - abs(x) / 75) * 26 + rnd.uniform(-7, 7), r, rnd.uniform(0, math.tau)))
    # A few towering puffs on top, off-centre, so the silhouette is uneven.
    for x, y, r in ((-14, -64, 17), (10, -70, 14), (30, -56, 13)):
        lumps.append((x + rnd.uniform(-4, 4), y, r, rnd.uniform(0, math.tau)))
    return lumps


CLOUD_LUMPS = _cloud_lumps()


def storm_cloud(f: int) -> list[Prim]:
    """Thunderstorm cloud (loop): a heavy, softly shaded storm cloud slowly churning, lit from inside
    every few frames. No outline: the rim layer is the dark underside, mid the body set a little
    higher (so a shadow band shows below), core faint silver tops plus the lightning inside."""
    t = f / FRAMES * math.tau
    prims = []
    soft = 0.85
    for x, y, r, ph in CLOUD_LUMPS:
        rr = r + 2.2 * math.sin(t + ph)
        cx = x + 1.6 * math.sin(t + ph * 1.7)
        prims.append(Prim("fill", circle(rr * 1.18, 22, center=(cx, y + 2)), alpha=0.8, center=(cx, y), scaled=False,
                          outline=False, layers=frozenset({"glow"})))
        prims.append(Prim("fill", circle(rr, 22, center=(cx, y + 5)), center=(cx, y), scaled=False, outline=False,
                          hardness=soft, layers=frozenset({"rim"})))
        prims.append(Prim("fill", circle(rr * 0.88, 22, center=(cx, y - 4)), center=(cx, y), scaled=False, outline=False,
                          hardness=soft, layers=frozenset({"mid"})))
        if y < 14:
            prims.append(Prim("fill", circle(rr * 0.5, 16, center=(cx - rr * 0.22, y - rr * 0.38)), alpha=0.09,
                              center=(cx, y), scaled=False, outline=False, hardness=0.5, layers=frozenset({"core"})))
    # Ragged wisps trailing off both ends of the base.
    for side in (-1, 1):
        wisp = [(side * (70 + k * 8), 30 + k * 2 + 2 * math.sin(t + k)) for k in range(5)]
        prims.append(Prim("stroke", wisp, 9, 0.5, "both", layers=frozenset({"glow"})))
    if f in (3, 4, 10, 13):
        rnd = seeded("cloud", f)
        x0 = rnd.uniform(-50, 30)
        if f in (10, 13):
            # A forked bolt dropping out of the base.
            main = bolt((x0 + 20, 24), (x0 + 20 + rnd.uniform(-20, 20), 100), rnd, 16, depth=3, rough=0.4,
                        layers=frozenset({"core", "glow"}))
            prims.append(main)
            pivot = main.points[len(main.points) // 2]
            prims.append(bolt(pivot, (pivot[0] + rnd.choice([-1, 1]) * 26, pivot[1] + 24), rnd, 8, depth=2,
                              layers=frozenset({"core", "glow"})))
        glow_alpha = 0.45 if f != 4 else 0.25
        for x, y, r, ph in CLOUD_LUMPS:
            if abs(x - x0 - 20) < 55:
                prims.append(Prim("fill", circle(r * 0.8, 18, center=(x, y)), alpha=glow_alpha * (1 - abs(x - x0 - 20) / 55),
                                  center=(x, y), scaled=False, outline=False, hardness=0.0, layers=frozenset({"core"})))
    return prims


def storm_strike(f: int) -> list[Prim]:
    """Thunderstorm strike: a tall forked bolt from the top of the cell to the ground."""
    rnd = seeded("strike", f // 2)
    ground = 88.0
    prims = []
    if f == 0:
        prims.append(bolt((0, -104), (0, ground), rnd, 3, depth=4, rough=0.3, taper="none"))
    if 1 <= f <= 9:
        width = {1: 20, 2: 22, 3: 18, 4: 15, 5: 12, 6: 9, 7: 6, 8: 4, 9: 2.5}[f]
        main = bolt((rnd.uniform(-14, 14), -104), (0, ground), rnd, width, depth=4, rough=0.3, taper="none")
        prims.append(main)
        if f <= 6:
            for _ in range(3):
                pivot = main.points[rnd.randrange(2, len(main.points) // 2)]
                fa = math.pi / 2 + rnd.choice([-1, 1]) * rnd.uniform(0.5, 0.9)
                fl = rnd.uniform(30, 56)
                prims.append(bolt(pivot, (pivot[0] + math.cos(fa) * fl, pivot[1] + math.sin(fa) * fl), rnd, width * 0.45, depth=2))
    outer = {1: 66, 2: 80, 3: 70, 4: 52, 5: 32, 6: 16}.get(f)
    if outer:
        prims.append(Prim("fill", star(outer, 10, rnd, 0.28, center=(0, ground), squash=0.26), center=(0, ground)))
    prims += shards(f, "strike", 10, 3, 15, r0=(8, 18), r1=(44, 80), arc=(math.pi + 0.25, math.tau - 0.25), origin=(0, ground))
    return prims


def storm_marker(f: int) -> list[Prim]:
    """Thunderstorm warning (loop, ground decal): crackling outer ring, rotating dashed inner ring."""
    rnd = seeded("marker", f // 2)
    prims = [Prim("stroke", jagged_ring(92, rnd, 14, rough=0.14), 6.5)]
    turn = f / FRAMES * (math.tau / 8)
    for i in range(8):
        a0 = turn + i * math.tau / 8
        arc = [(math.cos(a0 + t * 0.45) * 62, math.sin(a0 + t * 0.45) * 62) for t in (0, 0.25, 0.5, 0.75, 1.0)]
        prims.append(Prim("stroke", arc, 5.0, 0.9, "both"))
    for a in (0.0, math.pi / 2):
        prims.append(Prim("stroke", [(math.cos(a) * -16, math.sin(a) * -16), (math.cos(a) * 16, math.sin(a) * 16)], 4.0))
    return prims


def static_discharge(f: int) -> list[Prim]:
    """Static discharge (stun): zig-zag rings bursting off the body, bolts running up and down it."""
    prims = []
    for i, (y, delay) in enumerate(((-60, 0), (0, 1), (60, 2))):
        k = f - delay
        if 0 <= k <= 8:
            rnd = seeded("static", i, k // 2)
            rx = 40 + k * 7.5
            path = jagged_ring(rx, rnd, 12, squash=0.3, rough=0.25, center=(0, y))
            prims.append(Prim("stroke", path, 7 * fade(k, 5, 9)))
    if 1 <= f <= 9:
        rnd = seeded("static", "spine", f // 2)
        side = 1 if (f // 2) % 2 else -1
        prims.append(bolt((side * 18, -100), (-side * 14, 100), rnd, 8 * fade(f, 6, 10), depth=4, rough=0.35, taper="both"))
    if f <= 3:
        prims.append(Prim("dot", [(0, 0)], {0: 18, 1: 22, 2: 16, 3: 9}[f]))
    prims += shards(f, "static", 10, 3, 15, r0=(30, 44), r1=(70, 92))
    return prims


def zap_arc(f: int) -> list[Prim]:
    """Any point-to-point zap (LightningArc, stretched along it): a bolt re-struck every frame,
    thinning to nothing. Thick white core so it reads at any length."""
    rnd = seeded("zap", f)
    width = 16 * (1.0 - f / 18.0)
    prims = [Prim("stroke", jagged((-104, 0), (104, 0), rnd, depth=4, roughness=0.18), width, taper="both")]
    if f < 10:
        path = prims[0].points
        pivot = path[rnd.randrange(4, len(path) - 4)]
        side = rnd.choice([-1, 1])
        prims.append(bolt(pivot, (pivot[0] + rnd.uniform(18, 34), pivot[1] + side * rnd.uniform(16, 28)), rnd,
                          width * 0.45, depth=2))
    return prims


def spark_bolt(f: int) -> list[Prim]:
    """Lightning autos' projectile head (loop): a hot core with short arcs snapping off it."""
    rnd = seeded("sparkbolt", f)
    prims = [Prim("dot", [(rnd.uniform(-2, 2), rnd.uniform(-2, 2))], 20 + 3 * math.sin(f / FRAMES * math.tau * 2))]
    prims.append(Prim("fill", star(34, 4, rnd, 0.3), center=(0, 0)))
    for _ in range(4):
        a = rnd.uniform(0, math.tau)
        r = rnd.uniform(46, 70)
        prims.append(bolt((math.cos(a) * 16, math.sin(a) * 16), (math.cos(a) * r, math.sin(a) * r), rnd, 6.5,
                          depth=2, rough=0.5))
    return prims


def jump_zap(f: int) -> list[Prim]:
    """Lightning double jump: bolts kicked down from the feet onto a flat ground spark."""
    rnd = seeded("jump", f // 2)
    feet, ground = -40.0, 70.0
    prims = []
    if f <= 6:
        prims.append(Prim("dot", [(0, feet)], {0: 16, 1: 20, 2: 16, 3: 11, 4: 7, 5: 4, 6: 2}[f]))
    if 1 <= f <= 8:
        width = 12 * fade(f, 4, 9)
        for x in (-58, 0, 58):
            prims.append(bolt((rnd.uniform(-4, 4), feet), (x + rnd.uniform(-10, 10), ground), rnd, width, depth=3, rough=0.18))
    outer = {1: 44, 2: 66, 3: 74, 4: 60, 5: 40, 6: 20}.get(f)
    if outer:
        prims.append(Prim("fill", star(outer, 8, rnd, 0.3, center=(0, ground), squash=0.28), center=(0, ground)))
    prims += shards(f, "jump", 8, 2, 14, r0=(8, 16), r1=(40, 70), arc=(math.pi + 0.3, math.tau - 0.3), origin=(0, ground))
    return prims


EFFECTS = [
    Effect("zap_arc", 0.2, False, zap_arc, note="Any zap between two points (LightningArc), stretched"),
    Effect("spark_bolt", 0.25, True, spark_bolt, note="Spark autos projectile head (loop)"),
    Effect("jump_zap", 0.35, False, jump_zap, note="Lightning double jump under the feet"),
    Effect("spark_snap", 0.3, False, spark_snap, note="Spark 1/2 autos: small fast snap"),
    Effect("finisher_slash", 0.45, False, finisher_slash, note="Bolt Finisher: horizontal slash, speed lines"),
    Effect("ball_orb", 0.6, True, ball_orb, note="Ball Lightning orb (loop)"),
    Effect("ball_detonate", 0.6, False, ball_detonate, note="Ball Lightning detonation"),
    Effect("blink_strike", 0.4, False, blink_strike, note="Blink departure: bolt onto the spot"),
    Effect("blink_arrive", 0.35, False, blink_arrive, note="Blink arrival: crackling ring"),
    Effect("afterimage_crackle", 0.5, True, afterimage_crackle, note="Blink afterimage (loop)"),
    Effect("thunderclap_ground", 0.5, False, thunderclap_ground, note="Thunderclap ground decal (top-down)"),
    Effect("counter_guard", 0.4, True, counter_guard, note="Counter Surge window (loop)"),
    Effect("counter_cross", 0.4, False, counter_cross, note="Counter Surge success X-cross"),
    Effect("overcharge_sparks", 0.5, True, overcharge_sparks, note="Overcharge body sparks (loop)"),
    Effect("rail_charge", 0.5, True, rail_charge, note="Rail Shot charge (loop)"),
    Effect("rail_beam", 0.25, True, rail_beam, note="Rail Shot beam strip (loop, stretched)"),
    Effect("rail_muzzle", 0.25, False, rail_muzzle, note="Rail Shot muzzle flash (fires right)"),
    Effect("storm_cloud", 1.0, True, storm_cloud, tints=CLOUD_TINTS, note="Thunderstorm cloud (loop)"),
    Effect("storm_strike", 0.45, False, storm_strike, note="Thunderstorm strike bolt"),
    Effect("storm_marker", 0.8, True, storm_marker, note="Thunderstorm warning ring (loop, ground)"),
    Effect("static_discharge", 0.6, False, static_discharge, note="Static discharge stun"),
]


# ------------------------------------------------------------------------------------- drawing

def pressures(n: int, taper: str) -> list[float]:
    if taper == "out":
        return [1.0 - 0.75 * i / max(n - 1, 1) for i in range(n)]
    if taper == "both":
        return [0.3 + 0.7 * math.sin(math.pi * i / max(n - 1, 1)) for i in range(n)]
    return [0.85] * n


def draw_prim(pc: PhotoCraft, prim: Prim, layer: str, origin: tuple[float, float]) -> None:
    soft = layer == "glow"
    hardness = 0.0 if soft else (1.0 if prim.hardness is None else prim.hardness)
    alpha = prim.alpha * (0.75 if soft else 1.0)
    if alpha <= 0.01:
        return
    ox, oy = origin
    if prim.kind == "stroke":
        size = max(prim.width * STROKE_WIDTH[layer], 1.4 if layer == "core" else 2.0)
        pts = prim.points + (prim.points[:1] if prim.closed else [])
        pr = pressures(len(pts), prim.taper)
        pc.run("paint.stroke", points=[[round(ox + x, 2), round(oy + y, 2), round(p, 3)] for (x, y), p in zip(pts, pr)],
               size=size, hardness=hardness, opacity=alpha, color="#ffffff", spacing=0.05)
    elif prim.kind == "fill":
        cx, cy = prim.center if prim.center else (0.0, 0.0)
        s = FILL_SCALE[layer] if prim.scaled else 1.0
        pts = [[round(ox + cx + (x - cx) * s, 2), round(oy + cy + (y - cy) * s, 2)] for x, y in prim.points]
        pc.run("paint.stroke", points=pts, fill=True, hardness=hardness, opacity=alpha, color="#ffffff")
        if layer in OUTLINE and prim.outline:
            pc.run("paint.stroke", points=pts + pts[:1], size=OUTLINE[layer], hardness=hardness, opacity=alpha,
                   color="#ffffff", spacing=0.05)
    elif prim.kind == "dot":
        x, y = prim.points[0]
        pc.run("paint.stroke", points=[[round(ox + x, 2), round(oy + y, 2)]], size=max(prim.width * 2 * DOT_SCALE[layer], 1.5),
               hardness=hardness, opacity=alpha, color="#ffffff")


def build(pc: PhotoCraft, effect: Effect, out_dir: Path, prefix: str = "lightning") -> None:
    folder = out_dir / effect.name
    folder.mkdir(parents=True, exist_ok=True)
    pc.call("doc.new", {"width": SIZE, "height": SIZE, "background": "transparent", "name": effect.name})
    frames = [effect.frames(f) for f in range(FRAMES)]
    ids = {}
    for layer in LAYERS:
        ids[layer] = pc.run("layer.new.layer", name=layer)["layer"]
        for f, prims in enumerate(frames):
            origin = ((f % GRID) * CELL + CELL / 2, (f // GRID) * CELL + CELL / 2)
            for prim in prims:
                if layer in prim.layers:
                    draw_prim(pc, prim, layer, origin)
        if layer == "glow":
            pc.run("filter.blur.gaussianBlur", radius=GLOW_BLUR)
        clear_cell_borders(pc)
    for layer in LAYERS:
        for other in LAYERS:
            pc.run("layer.setProps", layer=ids[other], visible=other == layer)
        pc.call("doc.save", {"path": str(folder / f"{prefix}_{effect.name}_{layer}.png")})
    pc.call("doc.close", {})
    print("built", effect.name)


def main() -> None:
    out_dir = Path(sys.argv[1] if len(sys.argv) > 1 else Path(__file__).resolve().parent.parent / "assets/vfx/lightning/abilities").resolve()
    only = set(sys.argv[2:])
    out_dir.mkdir(parents=True, exist_ok=True)
    pc = PhotoCraft(out_dir)
    try:
        for effect in EFFECTS:
            if not only or effect.name in only:
                build(pc, effect, out_dir)
    finally:
        pc.close()
    meta = {e.name: {"seconds": e.seconds, "loop": e.loop, "tints": e.tints, "note": e.note} for e in EFFECTS}
    (out_dir / "effects.json").write_text(json.dumps(meta, indent=1))


if __name__ == "__main__":
    main()
