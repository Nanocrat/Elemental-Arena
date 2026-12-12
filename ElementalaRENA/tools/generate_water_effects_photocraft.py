"""Draws Water's ability effects with PhotoCraft, in the same 4-layer 4x4 format as Lightning's and
Fire's (tools/generate_lightning_effects_photocraft.py supplies the client, layer rules and drawing).
Water is droplets (teardrops trailing behind their flight), sheets and crowns of splash, foam and
ripples; ice is hard angular shards, frost mist and glints. No outlines, soft-to-crisp edges.

Output: <out_dir>/<effect>/water_<effect>_<layer>.png and <out_dir>/effects.json.
Usage: python tools/generate_water_effects_photocraft.py [out_dir] [effect ...]  (default assets/vfx/water/abilities)
"""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from generate_lightning_effects_photocraft import (  # noqa: E402
    FRAMES, Effect, Prim, build, circle, clamp_radius, seeded, star)
from generate_fire_effects_photocraft import tongue  # noqa: E402
from generate_lightning_hit_photocraft import PhotoCraft  # noqa: E402

WATER_TINTS = [[0.25, 0.6, 1.0, 0.5], [0.08, 0.35, 0.8, 1.0], [0.3, 0.67, 1.0, 1.0], [0.85, 0.96, 1.0, 1.0]]
ICE_TINTS = [[0.6, 0.85, 1.0, 0.5], [0.3, 0.55, 0.82, 1.0], [0.74, 0.91, 1.0, 1.0], [1.0, 1.0, 1.0, 1.0]]
GLOW = frozenset({"glow"})
BODY = frozenset({"glow", "rim", "mid"})


def soft(prim: Prim, hardness: float = 0.85) -> Prim:
    prim.outline = False
    prim.hardness = hardness
    return prim


def drop(x: float, y: float, vx: float, vy: float, size: float, alpha: float = 1.0, key=None) -> Prim:
    """A water droplet: round head at (x, y), tail streaming back against its velocity."""
    speed = math.hypot(vx, vy)
    length = size * (1.2 + min(speed / 60.0, 1.6))
    angle = math.atan2(-vy, -vx)
    p = tongue(x, y, length, size, angle, seeded("drop", key, round(x), round(y)), 0.1)
    p = soft(p, 0.9)
    p.alpha = alpha
    return p


def ballistic(f: int, key: str, count: int, origin=(0.0, 0.0), arc=(-math.pi, 0.0), speed=(60.0, 110.0),
              gravity: float = 150.0, size=(9.0, 15.0), start: int = 0, end: int = 15) -> list[Prim]:
    """Droplets flung from `origin` that arc and fall, shrinking and fading (one-shot frames start..end)."""
    if f < start or f > end:
        return []
    rnd = seeded(key, "ballistic")
    t = (f - start) / 15.0 * 1.2
    prims = []
    for _ in range(count):
        a = rnd.uniform(*arc)
        v = rnd.uniform(*speed)
        vx, vy = math.cos(a) * v, math.sin(a) * v
        x = origin[0] + vx * t
        y = origin[1] + vy * t + 0.5 * gravity * t * t
        if math.hypot(x, y) > 100:
            continue
        life = (f - start) / max(end - start, 1)
        prims.append(drop(x, y, vx, vy + gravity * t, rnd.uniform(*size) * (1.0 - 0.5 * life), 1.0 - life ** 2, key))
    return prims


def foam(cx: float, cy: float, radius: float, count: int, key, alpha: float = 1.0) -> list[Prim]:
    rnd = seeded("foam", key)
    prims = []
    for _ in range(count):
        a = rnd.uniform(0, math.tau)
        d = rnd.uniform(0, radius)
        x, y = cx + math.cos(a) * d, cy + math.sin(a) * d * 0.7
        r = rnd.uniform(3.0, 6.5)
        prims.append(Prim("fill", circle(r, 12, center=(x, y)), alpha=alpha, center=(x, y), scaled=False, outline=False,
                          hardness=0.7, layers=frozenset({"mid", "core"})))
    return prims


def ripple(radius: float, width: float, alpha: float, squash: float = 1.0, center=(0.0, 0.0), layers=BODY) -> Prim:
    pts = circle(radius, 48, center=center, squash=squash)
    return Prim("stroke", pts + pts[:1], width, alpha, layers=layers, hardness=0.75)


def sparkle(x: float, y: float, size: float, rnd, alpha: float = 1.0) -> Prim:
    return Prim("fill", star(size, 4, rnd, 0.14, center=(x, y), turn=math.pi / 4), alpha=alpha, center=(x, y),
                scaled=False, outline=False, hardness=1.0, layers=frozenset({"glow", "mid", "core"}))


def shard(x: float, y: float, angle: float, length: float, width: float) -> Prim:
    """An angular ice shard (a long kite pointing along `angle`)."""
    ux, uy = math.cos(angle), math.sin(angle)
    px, py = -uy, ux
    pts = [clamp_radius(x + ux * length * 0.65, y + uy * length * 0.65), (x + px * width, y + py * width),
           (x - ux * length * 0.35, y - uy * length * 0.35), (x - px * width * 0.6, y - py * width * 0.6)]
    return Prim("fill", pts, center=(x, y), outline=False, hardness=1.0)


def spray(f: int, key: str, count: int, origin=(0.0, 0.0), arc=(-math.pi, 0.0), reach=(50.0, 96.0),
          start: int = 0, end: int = 12, width=(2.0, 3.4), loop: bool = False) -> list[Prim]:
    """Fine spray: thin streaks shooting out and thinning away (the look of a real splash, not blobs)."""
    rnd = seeded(key, "spray")
    prims = []
    for _ in range(count):
        a = rnd.uniform(*arc)
        r_out = rnd.uniform(*reach)
        if loop:
            p = (f / FRAMES + rnd.random()) % 1.0
        else:
            if f < start or f > end:
                continue
            p = (f - start) / max(end - start, 1)
        head = r_out * (1.0 - (1.0 - p) ** 2)
        tail = head * rnd.uniform(0.45, 0.7)
        bend = rnd.uniform(-0.12, 0.12)
        h = (origin[0] + math.cos(a + bend) * head, origin[1] + math.sin(a + bend) * head + 30 * p * p)
        tl = (origin[0] + math.cos(a) * tail, origin[1] + math.sin(a) * tail)
        prims.append(Prim("stroke", [clamp_radius(*tl), clamp_radius(*h)], rnd.uniform(*width) * (1.0 - 0.5 * p),
                          (1.0 - p) ** 0.8, "out", hardness=0.7, layers=frozenset({"glow", "mid", "core"})))
    return prims


def mist(f: int, key: str, count: int, origin=(0.0, 0.0), spread: float = 30.0, start: int = 1, end: int = 12,
         size: float = 16.0, loop: bool = False) -> list[Prim]:
    """Soft translucent puffs of spray-mist that swell and fade."""
    rnd = seeded(key, "mist")
    prims = []
    for _ in range(count):
        a = rnd.uniform(0, math.tau)
        d = rnd.uniform(0, spread)
        if loop:
            p = (f / FRAMES + rnd.random()) % 1.0
        else:
            if f < start or f > end:
                continue
            p = (f - start) / max(end - start, 1)
        x = origin[0] + math.cos(a) * (d + 20 * p)
        y = origin[1] + math.sin(a) * (d + 20 * p) * 0.7 - 10 * p
        prims.append(Prim("fill", circle(size * (0.6 + 0.8 * p), 18, center=(x, y)), alpha=0.35 * math.sin(math.pi * min(p * 1.4, 1.0)),
                          center=(x, y), scaled=False, outline=False, hardness=0.15, layers=frozenset({"glow", "mid"})))
    return prims


def soft_foam(cx: float, cy: float, half: float, count: int, key, alpha: float = 0.7, size=(4.0, 11.0), squash: float = 0.5) -> list[Prim]:
    """Uneven soft foam: blobs of varied size clumped together with gaps (no row of equal circles)."""
    rnd = seeded("sfoam", key)
    prims = []
    for _ in range(count):
        x = cx + rnd.uniform(-half, half)
        if rnd.random() < 0.35:
            continue
        y = cy + rnd.uniform(-half, half) * squash * 0.4
        r = rnd.uniform(*size)
        prims.append(Prim("fill", circle(r, 14, center=(x, y), wobble=r * 0.2, rnd=rnd), alpha=alpha * rnd.uniform(0.6, 1.0),
                          center=(x, y), scaled=False, outline=False, hardness=0.4, layers=frozenset({"mid", "core"})))
    return prims


# ------------------------------------------------------------------------------------- water

def splash_hit(f: int) -> list[Prim]:
    """Whip and lash hits: a burst of fine spray, a translucent sheet flung out both ways, droplets of
    many sizes and a swelling puff of mist; no hard rings."""
    prims = []
    if f <= 2:
        prims.append(Prim("fill", circle({0: 14, 1: 20, 2: 14}[f], 20), alpha=0.8, center=(0, 0), scaled=False, outline=False,
                          hardness=0.2, layers=frozenset({"glow", "mid", "core"})))
    prims += spray(f, "splash_hit", 34, arc=(-math.pi - 0.3, 0.3), reach=(40, 92), start=0, end=11)
    prims += mist(f, "splash_hit", 5, spread=16, start=1, end=12, size=16)
    prims += ballistic(f, "splash_hit", 18, arc=(-math.pi + 0.2, -0.2), speed=(60, 120), size=(3, 9), start=1, end=14)
    return prims

def whip_spray(f: int) -> list[Prim]:
    """The whip tip as it cracks and sweeps: fine spray, a few drops and a breath of mist."""
    prims = spray(f, "whip_spray", 14, arc=(-math.pi + 0.2, -0.2), reach=(36, 72), start=0, end=10, width=(1.8, 3.0))
    prims += mist(f, "whip_spray", 3, spread=10, start=0, end=10, size=14)
    prims += ballistic(f, "whip_spray", 10, arc=(-math.pi + 0.3, -0.3), speed=(50, 100), size=(3, 8), start=0, end=13)
    return prims

def tidal_crash(f: int) -> list[Prim]:
    """Tidal Crash hit: a splash crown. A thin translucent wall of water rises in a ring, its rim
    breaking into spikes that bead off as droplets, a jet up the middle, spray and mist."""
    prims = []
    base_y = 40.0
    radius = {0: 14, 1: 26, 2: 38, 3: 48, 4: 56, 5: 62, 6: 66, 7: 68, 8: 70}.get(f, 70)
    height = {1: 26, 2: 52, 3: 70, 4: 78, 5: 72, 6: 58, 7: 40, 8: 22, 9: 10}.get(f, 0)
    if height > 4:
        rnd = seeded("crown", f // 2)
        spikes = 14
        for half, alpha in (("back", 0.25), ("front", 0.55)):
            top, bottom = [], []
            for j in range(spikes + 1):
                a = math.pi * j / spikes + (math.pi if half == "back" else 0.0)
                x = math.cos(a) * radius
                y_base = base_y + math.sin(a) * radius * 0.3
                spike = height * (0.55 + 0.55 * abs(math.sin(j * 1.9 + rnd.uniform(0, 0.6)))) * rnd.uniform(0.85, 1.1)
                top.append(clamp_radius(x * 1.06, y_base - spike))
                bottom.append(clamp_radius(x, y_base))
            prims.append(Prim("fill", top + bottom[::-1], alpha=alpha, center=(0, base_y - height * 0.3), outline=False,
                              hardness=0.7, scaled=False, layers=frozenset({"glow", "mid"})))
            if half == "front":
                # The sheet is brightest just under its torn rim.
                band = [(x, y + 6) for x, y in top]
                prims.append(Prim("fill", top + band[::-1], alpha=0.55, center=(0, base_y - height), outline=False,
                                  hardness=0.35, scaled=False, layers=frozenset({"core"})))
            if half == "front" and 3 <= f <= 8:
                for j in range(0, spikes + 1, 2):
                    tx, ty = top[j]
                    lift = (f - 3) * 7
                    prims.append(drop(tx * (1 + 0.04 * (f - 3)), ty - lift, 0.0, -60 + 30 * (f - 3), 5.5, 1.0 - (f - 3) / 7, "bead"))
    jet = {2: 40, 3: 70, 4: 84, 5: 74, 6: 50}.get(f)
    if jet:
        prims.append(soft(tongue(0, base_y - 4, jet, 14, -math.pi / 2, seeded("jet", f), 0.15), 0.7))
    prims += spray(f, "crash", 18, origin=(0, base_y - 10), arc=(-math.pi + 0.3, -0.3), reach=(50, 96), start=1, end=12)
    prims += mist(f, "crash", 6, origin=(0, base_y - 6), spread=40, start=3, end=14, size=18)
    prims += ballistic(f, "crash", 14, origin=(0, base_y - 30), arc=(-math.pi + 0.4, -0.4), speed=(60, 120), gravity=200,
                       size=(3, 8), start=4, end=15)
    return prims

def geyser_column(f: int) -> list[Prim]:
    """Geyser (stands on its ground row): layered translucent sheets of water with churning edges and
    streaks racing up inside, a fountain arcing out of the top, drops running down the sides, foam
    churning at the foot; it holds, then collapses into falling water."""
    t = f / FRAMES * math.tau * 2
    ground = 92.0
    height = {0: 30, 1: 100, 2: 160, 3: 184}.get(f, 184 if f <= 9 else max(0, 184 - (f - 9) * 46))
    prims = []
    if height > 10:
        top = ground - height
        for layer_w, alpha, phase in ((1.25, 0.3, 0.0), (1.0, 0.7, 1.3), (0.55, 0.95, 2.6)):
            left, right = [], []
            for k in range(19):
                y = ground - height * k / 18
                w = (24 + (ground - y) * 0.08) * layer_w
                w += 5 * math.sin(y * 0.11 + t + phase) + 3 * math.sin(y * 0.27 - t * 1.5 + phase)
                sway = 3 * math.sin(y * 0.05 + t * 0.5)
                left.append(clamp_radius(-w + sway, y))
                right.append(clamp_radius(w + sway + 2 * math.sin(y * 0.2 + t), y))
            prims.append(Prim("fill", left + right[::-1], alpha=alpha, center=(0, (ground + top) / 2), scaled=False,
                              outline=False, hardness=0.8, layers=BODY if layer_w > 0.7 else frozenset({"mid", "core"})))
        streaks = seeded("geyser2", "streaks")
        for i in range(8):
            phase = streaks.random()
            p = (f / FRAMES * 2 + phase) % 1.0
            x = streaks.uniform(-14, 14)
            y0 = ground - p * height
            prims.append(Prim("stroke", [clamp_radius(x, y0), clamp_radius(x + streaks.uniform(-2, 2), y0 - height * 0.18)],
                              2.6, 0.75 * math.sin(math.pi * p), "both", hardness=0.6, layers=frozenset({"core"})))
        if f >= 2:
            prims += spray(f % 8 + 2, ("fountain", f // 8), 30, origin=(0, top + 6), arc=(-math.pi - 0.2, 0.2),
                           reach=(46, 96), start=2, end=9, width=(2.6, 4.4))
            prims += ballistic(f, "fount_drops", 14, origin=(0, top + 6), arc=(-math.pi + 0.3, -0.3), speed=(50, 90),
                               gravity=160, size=(4, 9), start=2, end=13)
            prims += mist(f, "gtop", 5, origin=(0, top + 4), spread=24, start=2, end=13, size=18)
            drips = seeded("geyser2", "drips")
            for i in range(6):
                p = (f / FRAMES * 2 + drips.random()) % 1.0
                side = drips.choice([-1, 1])
                y = top + 20 + p * height * 0.8
                if y < ground - 6:
                    x = side * (30 + (ground - y) * 0.09)
                    prims.append(drop(x, y, side * 10, 120, drips.uniform(4, 7), 1 - p, "gdrip"))
    if 1 <= f <= 12:
        prims += soft_foam(0, ground - 4, 46 + f * 2, 24, ("gfoot", f), 0.7 * (1 - max(0, f - 8) / 5), size=(5, 12), squash=0.3)
    prims += ballistic(f, "geyser_fall", 20, origin=(0, -60), arc=(-math.pi + 0.5, -0.5), speed=(30, 70),
                       gravity=180, size=(3, 9), start=9, end=15)
    return prims

def geyser_bubbles(f: int) -> list[Prim]:
    """Geyser warning (loop, ground decal): ripples spreading over bubbling water."""
    prims = []
    for k in range(3):
        p = (f / FRAMES + k / 3) % 1.0
        prims.append(ripple(20 + p * 76, 6 * (1 - p) + 1.5, (1 - p) * 0.9))
    bubbles = seeded("bubbles", "spots")
    for i in range(12):
        start = bubbles.randrange(0, FRAMES)
        x, y = bubbles.uniform(-60, 60), bubbles.uniform(-60, 60)
        age = (f - start) % FRAMES
        if age > 3 or math.hypot(x, y) > 80:
            continue
        r = [4, 7, 9, 6][age]
        prims.append(Prim("stroke", circle(r, 14, center=(x, y)) + circle(r, 14, center=(x, y))[:1], 2.5,
                          1.0 if age < 3 else 0.5, layers=frozenset({"rim", "mid", "core"}), hardness=0.8))
    return prims


def heal_swirl(f: int) -> list[Prim]:
    """Tidal Mend (loop, on the body): ribbons of water winding up around the body, bubbles rising,
    sparkles twinkling."""
    prims = []
    ribbons = seeded("heal", "ribbons")
    for k in range(5):
        offset = ribbons.uniform(0, math.tau)
        p = (k / 5 + f / FRAMES) % 1.0
        fade_in = math.sin(math.pi * p)
        front, back = [], []
        for step in range(10):
            y = 90 - p * 170 - step * 7
            a = offset + p * 5.0 + step * 0.22
            point = clamp_radius(math.cos(a) * 44, y + math.sin(a) * 9)
            (front if math.sin(a) > 0 else back).append(point)
        if len(front) > 1:
            prims.append(Prim("stroke", front, 18 * (0.6 + 0.4 * fade_in), fade_in, "both", hardness=0.85))
        if len(back) > 1:
            prims.append(Prim("stroke", back, 13, fade_in * 0.4, "both", hardness=0.8))
    rise = seeded("heal", "bubbles")
    for i in range(7):
        phase = rise.random()
        p = (f / FRAMES + phase) % 1.0
        x = rise.uniform(-36, 36) + 5 * math.sin(p * 9 + i)
        y = 90 - p * 180
        r = rise.uniform(3, 6)
        prims.append(Prim("stroke", circle(r, 12, center=(x, y)) + circle(r, 12, center=(x, y))[:1], 2.0,
                          math.sin(math.pi * p), layers=frozenset({"rim", "mid", "core"}), hardness=0.8))
    tw = seeded("heal", "sparkles")
    for i in range(6):
        start = (i * FRAMES // 6 + tw.randrange(0, 2)) % FRAMES
        age = (f - start) % FRAMES
        if age <= 3:
            prims.append(sparkle(tw.uniform(-46, 46), tw.uniform(-80, 70), [6, 11, 8, 4][age], tw))
    return prims


def surf_wake(f: int) -> list[Prim]:
    """Tidal Surf (loop, at the feet): a translucent breaking wave, uneven soft foam on its crest, a
    line of foam where it meets the ground, fine spray and mist torn off behind."""
    t = f / FRAMES * math.tau
    ground = 84.0
    def crest_at(x: float, lift: float = 0.0) -> float:
        return ground - 8 - (62 + lift) * math.exp(-((x + 10) / 50) ** 2) - 7 * math.sin(x * 0.09 - t * 2) - 3 * math.sin(x * 0.23 + t)
    for alpha, lift, layers in ((0.4, 10.0, BODY), (0.8, 0.0, BODY)):
        crest = [clamp_radius(-96 + k * 8, crest_at(-96 + k * 8, lift)) for k in range(25)]
        prims_body = Prim("fill", crest + [(96, ground), (-96, ground)], alpha=alpha, center=(0, ground - 10), scaled=False,
                          outline=False, hardness=0.7, layers=layers)
        if lift == 10.0:
            prims = [prims_body]
        else:
            prims.append(prims_body)
    inner = [clamp_radius(-80 + k * 8, ground - (crest_at(-80 + k * 8) - ground) * -0.55) for k in range(21)]
    prims.append(Prim("stroke", inner, 6, 0.5, "both", hardness=0.4, layers=frozenset({"core"})))
    rnd = seeded("wake", "foam")
    for k in range(18):
        x = -60 + k * 6 + rnd.uniform(-3, 3)
        y = crest_at(x)
        if y < ground - 24 and rnd.random() > 0.25:
            r = rnd.uniform(4, 10) * (1 + 0.2 * math.sin(t + k))
            prims.append(Prim("fill", circle(r, 14, center=(x, y + 3), wobble=r * 0.25, rnd=rnd), alpha=rnd.uniform(0.5, 0.85),
                              center=(x, y), scaled=False, outline=False, hardness=0.35, layers=frozenset({"mid", "core"})))
    prims += soft_foam(0, ground - 3, 90, 26, ("wakebase", f % 4), 0.55, size=(3, 8), squash=0.2)
    prims += spray(f, "wake", 16, origin=(-10, ground - 58), arc=(-math.pi + 0.15, -math.pi / 2 - 0.1), reach=(40, 86),
                   width=(1.8, 3.2), loop=True)
    prims += mist(f, "wake", 4, origin=(-40, ground - 50), spread=20, size=16, loop=True)
    return prims

def wave_crest(f: int) -> list[Prim]:
    """Tidal Wave (loop, over the wave's top): a translucent curling lip, uneven soft foam riding it,
    fine spray and mist tearing off upward."""
    t = f / FRAMES * math.tau
    prims = []
    lip = [clamp_radius(-100 + k * 8.3, -10 + 6 * math.sin((-100 + k * 8.3) * 0.07 + t) + 4 * math.sin((-100 + k * 8.3) * 0.19 - t * 2))
           for k in range(25)]
    prims.append(Prim("stroke", lip, 16, 0.45, "both", hardness=0.5, layers=BODY))
    prims.append(Prim("stroke", [(x, y + 5) for x, y in lip], 6, 0.7, "both", hardness=0.7, layers=frozenset({"mid", "core"})))
    rnd = seeded("crest2", "foam")
    for k in range(26):
        idx = rnd.randrange(0, 25)
        x, y = lip[idx]
        if rnd.random() < 0.45 or (idx // 3) % 3 == 0:
            continue
        x += rnd.uniform(-4, 4)
        r = rnd.uniform(3, 10) * (1 + 0.25 * math.sin(t * 2 + k))
        prims.append(Prim("fill", circle(r, 14, center=(x, y - 3 + rnd.uniform(-4, 4)), wobble=r * 0.25, rnd=rnd),
                          alpha=rnd.uniform(0.45, 0.85), center=(x, y), scaled=False, outline=False, hardness=0.35,
                          layers=frozenset({"mid", "core"})))
    for i in range(3):
        cx = -60 + i * 60
        prims += spray(f, ("crest", i), 8, origin=(cx, -16), arc=(-math.pi + 0.6, -0.6), reach=(30, 74), width=(1.8, 3.0), loop=True)
    prims += mist(f, "crest", 5, origin=(0, -24), spread=70, size=18, loop=True)
    return prims

def wet_drips(f: int) -> list[Prim]:
    """Wet (loop, on the body): drops running off and falling, tiny splashes at the feet."""
    ground = 92.0
    prims = []
    drips = seeded("wet", "drips")
    for i in range(9):
        phase = drips.random()
        p = (f / FRAMES + phase) % 1.0
        x = drips.uniform(-34, 34)
        y0 = drips.uniform(-70, 40)
        y = y0 + (ground - y0) * p * p
        if y < ground - 4:
            prims.append(drop(x, y, 0.0, 40 + 120 * p, drips.uniform(6.5, 9.5), 0.95, "wet"))
        elif p > 0.92:
            for side in (-1, 1):
                prims.append(drop(x + side * 6, ground - 5, side * 40, -40, 5.0, 0.8, "wetsplash"))
    return prims


# --------------------------------------------------------------------------------------- ice

def frost_bolt(f: int) -> list[Prim]:
    """Frostbind / Ice Snipe projectile (loop, laid along its flight, tip toward +x): a faceted ice
    spear, a glint running down the shaft, frost streaming off behind with specks of ice."""
    t = f / FRAMES * math.tau
    prims = []
    spear = [(98, 0), (54, -10), (-26, -6), (-44, 0), (-26, 6), (54, 10)]
    prims.append(Prim("fill", spear, center=(30, 0), outline=False, hardness=1.0, scaled=False, layers=BODY))
    prims.append(Prim("fill", [(96, 0), (54, -7), (-20, -4), (-34, 0), (-20, 1), (54, 2)], center=(30, 0), outline=False,
                      hardness=1.0, scaled=False, layers=frozenset({"mid"})))
    prims.append(Prim("fill", [(92, -1), (54, -5), (-10, -3), (54, -2)], center=(40, -2), outline=False, hardness=1.0,
                      scaled=False, layers=frozenset({"core"})))
    gp = (f / FRAMES * 2) % 1.0
    gx = 80 - gp * 110
    prims.append(sparkle(gx, -3, 7 + 3 * math.sin(math.pi * gp), seeded("spearglint", f)))
    trail = seeded("spear", "trail")
    for i in range(8):
        p = (f / FRAMES + trail.random()) % 1.0
        x = -40 - p * 58
        y = trail.uniform(-10, 10) * (1 + p)
        prims.append(Prim("fill", circle(8 + 10 * p, 14, center=(x, y)), alpha=0.45 * (1 - p), center=(x, y), scaled=False,
                          outline=False, hardness=0.15, layers=frozenset({"glow", "mid"})))
    for i in range(6):
        p = (f / FRAMES + trail.random()) % 1.0
        x = -36 - p * 60
        y = trail.uniform(-14, 14) * (0.5 + p)
        prims.append(Prim("dot", [(x, y)], 2.6 * (1 - p) + 1, alpha=1 - p, layers=frozenset({"glow", "mid", "core"})))
    return prims

def ice_burst(f: int) -> list[Prim]:
    """Ice impact (Frostbind, Ice Snipe, Freeze, Shatter): shards bursting out and spinning, a puff of
    frost, glints."""
    prims = []
    if f <= 2:
        prims.append(Prim("fill", star({0: 26, 1: 44, 2: 36}[f], 8, seeded("iceb", f), 0.3), center=(0, 0), outline=False,
                          hardness=1.0))
    ring = {1: (30, 8), 2: (50, 6), 3: (64, 4), 4: (72, 2.5)}.get(f)
    if ring:
        prims.append(ripple(ring[0], ring[1], 0.9))
    rnd = seeded("iceb", "shards")
    t = f / 15.0
    travel = 1.0 - (1.0 - t) ** 2.2
    for _ in range(12):
        a = rnd.uniform(0, math.tau)
        d = rnd.uniform(10, 20) + rnd.uniform(60, 86) * travel
        spin = a + rnd.uniform(-2, 2) * t
        if f <= 13:
            p = shard(math.cos(a) * d, math.sin(a) * d, spin, rnd.uniform(28, 42) * (1 - 0.4 * t), rnd.uniform(7, 12))
            p.alpha = 1.0 if f < 9 else 1.0 - (f - 8) / 6
            prims.append(p)
    if 2 <= f <= 13:
        puffs = seeded("iceb", "frost")
        for _ in range(7):
            a = puffs.uniform(0, math.tau)
            d = 10 + (f - 2) * puffs.uniform(3, 5)
            x, y = math.cos(a) * d, math.sin(a) * d - (f - 2) * 1.5
            prims.append(Prim("fill", circle(10 + (f - 2) * 2, 16, center=(x, y)), alpha=0.5 * (1 - (f - 2) / 12),
                              center=(x, y), scaled=False, outline=False, hardness=0.3, layers=frozenset({"glow", "mid"})))
    if 1 <= f <= 8:
        tw = seeded("iceb", "glints", f)
        for _ in range(3):
            prims.append(sparkle(tw.uniform(-60, 60), tw.uniform(-60, 60), tw.uniform(6, 11), tw))
    return prims


def icicle_frost(f: int) -> list[Prim]:
    """Ice Snipe charging (loop, around the icicle): frost mist swirling in, specks of snow drawn toward it, glints."""
    t = f / FRAMES * math.tau
    prims = []
    for i in range(6):
        a = t / 2 + i * math.tau / 6
        x, y = math.cos(a) * 36, math.sin(a) * 22
        prims.append(Prim("fill", circle(18, 16, center=(x, y)), alpha=0.4, center=(x, y), scaled=False, outline=False,
                          hardness=0.2, layers=frozenset({"glow", "mid"})))
    specks = seeded("icicle", "specks")
    for i in range(10):
        phase = specks.random()
        p = (f / FRAMES + phase) % 1.0
        a = specks.uniform(0, math.tau) + p * 1.5
        d = 90 * (1 - p) + 8
        prims.append(Prim("dot", [(math.cos(a) * d, math.sin(a) * d)], 2.5 + 1.5 * p, alpha=math.sin(math.pi * p),
                          layers=frozenset({"glow", "mid", "core"})))
    tw = seeded("icicle", "glints")
    for i in range(4):
        start = (i * 4 + tw.randrange(0, 2)) % FRAMES
        age = (f - start) % FRAMES
        if age <= 3:
            prims.append(sparkle(tw.uniform(-40, 40), tw.uniform(-30, 30), [5, 9, 6, 3][age], tw))
    return prims


def frost_crust(f: int) -> list[Prim]:
    """Frozen (loop, on the body): ice crystals clustered at the feet, frost mist drifting, glints winking over the body."""
    t = f / FRAMES * math.tau
    ground = 92.0
    prims = []
    crystals = seeded("crust", "crystals")
    for i in range(9):
        x = -44 + i * 11 + crystals.uniform(-3, 3)
        a = -math.pi / 2 + crystals.uniform(-0.5, 0.5)
        prims.append(shard(x, ground - 8, a, crystals.uniform(38, 70), crystals.uniform(8, 13)))
    for i in range(5):
        x = -40 + i * 20 + 6 * math.sin(t + i)
        prims.append(Prim("fill", circle(16, 16, center=(x, ground - 10)), alpha=0.4, center=(x, ground), scaled=False,
                          outline=False, hardness=0.2, layers=frozenset({"glow", "mid"})))
    tw = seeded("crust", "glints")
    for i in range(7):
        start = (i * FRAMES // 7 + tw.randrange(0, 2)) % FRAMES
        age = (f - start) % FRAMES
        if age <= 3:
            prims.append(sparkle(tw.uniform(-40, 40), tw.uniform(-90, 70), [9, 15, 11, 6][age], tw))
    return prims


def water_jump(f: int) -> list[Prim]:
    """Water double jump: a translucent jet kicked down from the feet that bursts into a splash crown
    and fine spray off the ground."""
    feet, ground = -44.0, 74.0
    prims = []
    length = {0: 40, 1: 80, 2: 110, 3: 116, 4: 100, 5: 70, 6: 40}.get(f)
    if length:
        jet = soft(tongue(0, feet, min(length, ground - feet + 6), 30, math.pi / 2, seeded("wj2", f), 0.15), 0.6)
        jet.alpha = 0.8
        prims.append(jet)
    prims += spray(f, "wj2", 18, origin=(0, ground - 6), arc=(-math.pi + 0.2, -0.2), reach=(36, 80), start=2, end=12)
    prims += mist(f, "wj2", 5, origin=(0, ground - 8), spread=30, start=3, end=14, size=16)
    prims += ballistic(f, "wj2", 12, origin=(0, ground - 6), arc=(-math.pi + 0.3, -0.3), speed=(60, 110), size=(3, 8), start=2, end=15)
    return prims

EFFECTS = [
    Effect("splash_hit", 0.35, False, splash_hit, WATER_TINTS, "Whip Crack / Backhand Sweep / Riptide Lash hits"),
    Effect("whip_spray", 0.3, False, whip_spray, WATER_TINTS, "Spray off the whip tip as it cracks"),
    Effect("tidal_crash", 0.5, False, tidal_crash, WATER_TINTS, "Tidal Crash (whip finisher) hit"),
    Effect("geyser_column", 0.9, False, geyser_column, WATER_TINTS, "Geyser eruption"),
    Effect("geyser_bubbles", 0.6, True, geyser_bubbles, WATER_TINTS, "Geyser warning (loop, ground)"),
    Effect("heal_swirl", 0.8, True, heal_swirl, WATER_TINTS, "Tidal Mend (loop, body)"),
    Effect("surf_wake", 0.4, True, surf_wake, WATER_TINTS, "Tidal Surf wave under the feet (loop)"),
    Effect("wave_crest", 0.6, True, wave_crest, WATER_TINTS, "Tidal Wave foaming crest (loop)"),
    Effect("wet_drips", 0.6, True, wet_drips, WATER_TINTS, "Wet status drips (loop, body)"),
    Effect("water_jump", 0.35, False, water_jump, WATER_TINTS, "Water double jump"),
    Effect("frost_bolt", 0.3, True, frost_bolt, ICE_TINTS, "Frostbind / Ice Snipe ice spear (loop, laid along its flight)"),
    Effect("ice_burst", 0.5, False, ice_burst, ICE_TINTS, "Ice impacts, Freeze, Shatter"),
    Effect("icicle_frost", 0.5, True, icicle_frost, ICE_TINTS, "Ice Snipe charging (loop)"),
    Effect("frost_crust", 0.8, True, frost_crust, ICE_TINTS, "Frozen status (loop, body)"),
]


def main() -> None:
    out_dir = Path(sys.argv[1] if len(sys.argv) > 1 else Path(__file__).resolve().parent.parent / "assets/vfx/water/abilities").resolve()
    only = set(sys.argv[2:])
    out_dir.mkdir(parents=True, exist_ok=True)
    pc = PhotoCraft(out_dir)
    try:
        for effect in EFFECTS:
            if not only or effect.name in only:
                build(pc, effect, out_dir, "water")
    finally:
        pc.close()
    meta = {e.name: {"seconds": e.seconds, "loop": e.loop, "tints": e.tints, "note": e.note} for e in EFFECTS}
    (out_dir / "effects.json").write_text(json.dumps(meta, indent=1))


if __name__ == "__main__":
    main()
