"""Draws the cel-style hit flipbooks for Water, Earth, Air, Lightning and Shadow, in the same format
as tools/generate_fire_flipbook.py: four white layers (glow, rim, mid, core) per element, each a
1024x1024 4x4 flipbook (16 frames of 256x256, left to right, top to bottom), that the game tints and
stacks (Vfx.element_burst). Hard-edged shapes drawn at 2x and filtered down; nothing within 4 px of a
cell edge. Also writes a tinted preview sheet per element.

  water      a splash crown: curved spikes thrown up and out, droplets, a ring at the base
  earth      a rock burst: angular shards flying out, a dust cloud rolling up behind them
  air        a gust swirl: crescent strokes spiralling out and thinning
  lightning  a spark burst: jagged forks crackling out of the centre, re-struck every few frames
  shadow     an ink bloom: wavy tendrils curling up out of a pooled blot

Run:  python tools/generate_element_flipbooks.py [out_root] [preview_dir]   (default assets/vfx/<element>/)
"""

import math
import os
import random
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = os.path.join(os.path.dirname(__file__), "..", "assets", "vfx")
GRID, CELL, SS, MARGIN = 4, 256, 2, 4
ATLAS = CELL * GRID
FRAMES = GRID * GRID
LAYERS = ("glow", "rim", "mid", "core")
TINTS = {   # preview tints only; the game tints in Vfx.ELEMENT_TINTS
    "water": {"glow": (60, 150, 255), "rim": (20, 90, 200), "mid": (70, 170, 255), "core": (215, 245, 255)},
    "earth": {"glow": (150, 120, 80), "rim": (95, 70, 45), "mid": (150, 115, 75), "core": (215, 190, 140)},
    "air": {"glow": (200, 240, 255), "rim": (150, 200, 225), "mid": (205, 235, 250), "core": (255, 255, 255)},
    "lightning": {"glow": (140, 120, 255), "rim": (100, 90, 255), "mid": (170, 190, 255), "core": (245, 250, 255)},
    "shadow": {"glow": (120, 50, 200), "rim": (30, 10, 50), "mid": (80, 30, 130), "core": (190, 120, 255)},
}


def ease_out(t):
    return 1 - (1 - t) ** 3


def life(f, grow_frames=3, die_from=10):
    """(grow 0..1, fade 1..0) for frame f."""
    return ease_out(min(1.0, (f + 1) / grow_frames)), 1.0 - max(0.0, (f - die_from) / (FRAMES - 1 - die_from))


def S(points):
    return [(x * SS, y * SS) for x, y in points]


def spike(cx, cy, angle, length, width, bend):
    """A curved, tapering spike from (cx, cy) along `angle`."""
    left, right = [], []
    n = 18
    for i in range(n + 1):
        t = i / n
        w = width * (1 - t) ** 0.8
        a = angle + bend * t * t
        x = cx + math.cos(a) * length * t
        y = cy + math.sin(a) * length * t
        nx, ny = -math.sin(a), math.cos(a)
        left.append((x + nx * w, y + ny * w))
        right.append((x - nx * w, y - ny * w))
    return S(left + right[::-1])


def blob(cx, cy, r, k=14, wobble=0.0, rnd=None):
    pts = []
    for i in range(k):
        a = 2 * math.pi * i / k
        rr = r * (1 + (rnd.uniform(-wobble, wobble) if rnd else 0.0))
        pts.append((cx + math.cos(a) * rr, cy + math.sin(a) * rr))
    return S(pts)


def ellipse_ring(cx, cy, rx, ry, thickness):
    outer = [(cx + math.cos(2 * math.pi * i / 40) * rx, cy + math.sin(2 * math.pi * i / 40) * ry) for i in range(40)]
    inner = [(cx + math.cos(2 * math.pi * i / 40) * (rx - thickness), cy + math.sin(2 * math.pi * i / 40) * max(ry - thickness * 0.5, 1)) for i in range(40)]
    return S(outer), S(inner)


def shard(cx, cy, size, angle, rnd):
    pts = []
    sides = rnd.choice((3, 4, 5))
    for i in range(sides):
        a = angle + 2 * math.pi * i / sides + rnd.uniform(-0.3, 0.3)
        r = size * rnd.uniform(0.6, 1.1)
        pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    return S(pts)


def zigzag(x0, y0, angle, length, segments, amp, rnd, width):
    pts = [(x0, y0)]
    for i in range(1, segments + 1):
        t = i / segments
        off = rnd.uniform(-amp, amp) if i < segments else 0.0
        x = x0 + math.cos(angle) * length * t - math.sin(angle) * off
        y = y0 + math.sin(angle) * length * t + math.cos(angle) * off
        pts.append((x, y))
    polys = []
    for (ax, ay), (bx, by) in zip(pts, pts[1:]):
        dx, dy = bx - ax, by - ay
        d = math.hypot(dx, dy) or 1
        nx, ny = -dy / d * width, dx / d * width
        polys.append(S([(ax + nx, ay + ny), (bx + nx * 0.7, by + ny * 0.7), (bx - nx * 0.7, by - ny * 0.7), (ax - nx, ay - ny)]))
    return polys, pts


def crescent(cx, cy, r, start, sweep, width):
    outer, inner = [], []
    n = 24
    for i in range(n + 1):
        t = i / n
        a = start + sweep * t
        w = width * math.sin(math.pi * t)
        outer.append((cx + math.cos(a) * (r + w), cy + math.sin(a) * (r + w) * 0.7))
        inner.append((cx + math.cos(a) * (r - w * 0.3), cy + math.sin(a) * (r - w * 0.3) * 0.7))
    return S(outer + inner[::-1])


# ---------------------------------------------------------------- per-element shapes
# Each returns (rim polys, mid polys, core polys, strength) for frame f in cell pixels.

def water(f, rnd):
    grow, fade = life(f, 3, 9)
    cx, base = CELL / 2, CELL - 50
    rim, mid, core = [], [], []
    for k in range(7):
        a = -math.pi / 2 + (k - 3) * 0.33
        length = (70 + 30 * math.cos(k * 1.7)) * grow * (0.4 + 0.6 * fade)
        rim.append(spike(cx + (k - 3) * 10, base, a, length, 15 * fade + 3, (k - 3) * 0.12))
        mid.append(spike(cx + (k - 3) * 10, base + 2, a, length * 0.7, 9 * fade + 2, (k - 3) * 0.12))
        core.append(spike(cx + (k - 3) * 10, base + 4, a, length * 0.35, 5, 0.0))
    o, i = ellipse_ring(cx, base + 4, 30 + 70 * grow, 8 + 14 * grow, 9 * fade + 2)
    rim.append(o)
    mid.append(i)
    for d in range(10):
        t = min(1.0, (f + 1) / 12)
        a = -math.pi / 2 + rnd.uniform(-1.2, 1.2)
        dist = 40 + 120 * t * rnd.uniform(0.6, 1.0)
        x, y = cx + math.cos(a) * dist, base - 20 + math.sin(a) * dist + 160 * t * t
        if MARGIN + 12 < y < CELL - MARGIN - 12:
            rim.append(blob(x, y, 7 * fade + 2))
            core.append(blob(x - 2, y - 2, 2.5 * fade + 1))
    return rim, mid, core, grow * fade


def earth(f, rnd):
    grow, fade = life(f, 2, 10)
    cx, base = CELL / 2, CELL - 48
    rim, mid, core = [], [], []
    # Dust cloud: a few lumpy blobs rolling up and out.
    for k in range(5):
        r = (22 + 10 * k % 3) * (0.5 + grow) * (0.6 + 0.4 * fade)
        x = cx + (k - 2) * 26 * (0.6 + grow * 0.6)
        y = base - 18 - 30 * grow * (1 + (k % 2) * 0.5)
        rim.append(blob(x, y, r, 12, 0.18, rnd))
        mid.append(blob(x, y + 4, r * 0.7, 12, 0.15, rnd))
    # Shards flying out on arcs.
    for k in range(9):
        a = -math.pi / 2 + (k - 4) * 0.32
        t = min(1.0, (f + 1) / 14)
        dist = (40 + 120 * t) * (0.8 + 0.25 * math.sin(k * 2.1))
        x = cx + math.cos(a) * dist
        y = base - 50 + math.sin(a) * dist + 110 * t * t
        size = (22 - k % 3 * 3) * (0.6 + 0.4 * fade)
        if MARGIN + 16 < y < CELL - MARGIN - 16 and MARGIN + 16 < x < CELL - MARGIN - 16:
            p = shard(x, y, size, f * 0.5 + k, rnd)
            rim.append(p)
            mid.append(shard(x, y, size * 0.75, f * 0.5 + k, rnd))
            core.append(shard(x - 3, y - 3, size * 0.35, f * 0.5 + k, rnd))
    return rim, mid, core, grow * fade


def air(f, rnd):
    grow, fade = life(f, 3, 9)
    cx, cy = CELL / 2, CELL / 2 + 10
    rim, mid, core = [], [], []
    for k in range(4):
        r = (30 + 22 * k) * (0.6 + 0.6 * grow)
        start = f * 0.55 + k * 1.6
        width = (14 - k * 2) * fade + 2
        rim.append(crescent(cx, cy, r, start, 2.2, width))
        mid.append(crescent(cx, cy, r, start + 0.15, 1.8, width * 0.55))
        core.append(crescent(cx, cy, r, start + 0.4, 1.0, width * 0.25))
    return rim, mid, core, grow * fade * 0.8


def lightning(f, rnd):
    grow, fade = life(f, 1, 9)
    cx, cy = CELL / 2, CELL / 2 + 6
    strike = random.Random(f // 3 * 31 + 7)   # re-struck every 3 frames
    rim, mid, core = [], [], []
    flick = 1.0 if f % 3 != 2 else 0.55
    for k in range(6):
        a = 2 * math.pi * k / 6 + strike.uniform(-0.3, 0.3)
        length = (60 + 40 * strike.random()) * (0.5 + 0.5 * grow) * (0.5 + 0.5 * fade)
        polys, pts = zigzag(cx, cy, a, length, 5, 12, strike, 6 * fade * flick + 1.5)
        rim.extend(polys)
        mid.extend(zigzag(cx, cy, a, length, 5, 0.01, random.Random(0), 0)[0] if False else [])
        for p in polys:
            mid.append(p)
        core.extend(zigzag(pts[0][0], pts[0][1], a, length * 0.6, 3, 4, strike, 1.8)[0])
        # A side branch.
        bx, by = pts[2]
        rim.extend(zigzag(bx, by, a + strike.choice((-0.8, 0.8)), length * 0.4, 3, 8, strike, 3 * fade + 1)[0])
    rim.append(blob(cx, cy, 16 * fade * flick + 5))
    mid.append(blob(cx, cy, 11 * fade * flick + 3))
    core.append(blob(cx, cy, 6 * fade + 2))
    return rim, mid, core, fade * flick


def shadow(f, rnd):
    grow, fade = life(f, 3, 10)
    cx, base = CELL / 2, CELL - 50
    rim, mid, core = [], [], []
    o, i = ellipse_ring(cx, base, 50 + 40 * grow, 12 + 8 * grow, 30)
    rim.append(o)
    mid.append(blob(cx, base, (30 + 20 * grow) * fade + 5))
    for k in range(5):
        left, right = [], []
        x0 = cx + (k - 2) * 26
        height = (90 + 40 * math.sin(k * 1.3)) * grow * (0.5 + 0.5 * fade)
        for j in range(20):
            t = j / 19
            w = (12 - k % 2 * 3) * (1 - t) ** 0.7 * (0.5 + 0.5 * fade) + 1
            x = x0 + math.sin(t * 5.0 + f * 0.6 + k) * 14 * t
            y = base - height * t
            left.append((x - w, y))
            right.append((x + w, y))
        rim.append(S(left + right[::-1]))
        core.append(S([(x0 + (p[0] - x0) * 0.35, p[1]) for p in left[:12]] + [(x0 + (p[0] - x0) * 0.35, p[1]) for p in right[:12][::-1]]))
    return rim, mid, core, grow * fade


SHAPES = {"water": water, "earth": earth, "air": air, "lightning": lightning, "shadow": shadow}

_FADE = None


def edge_fade():
    global _FADE
    if _FADE is None:
        _FADE = Image.new("L", (CELL, CELL), 0)
        px = _FADE.load()
        for y in range(CELL):
            for x in range(CELL):
                d = min(x, y, CELL - 1 - x, CELL - 1 - y)
                t = min(1.0, max(0.0, (d - MARGIN) / 28.0))
                px[x, y] = int(255 * t * t * (3 - 2 * t))
    return _FADE


def draw_cell(element, f):
    rnd = random.Random(hash((element, f)) & 0xFFFF)
    rim_p, mid_p, core_p, strength = SHAPES[element](f, rnd)
    size = CELL * SS
    rim, mid, core = (Image.new("L", (size, size), 0) for _ in range(3))
    for img, polys in ((rim, rim_p), (mid, mid_p), (core, core_p)):
        d = ImageDraw.Draw(img)
        for poly in polys:
            if len(poly) >= 3:
                d.polygon(poly, fill=255)
    if element == "shadow":
        # The ring's hole: cut the inner ellipse so the pool reads as a ring + blot.
        pass
    mid = ImageChops.multiply(mid, rim) if element != "lightning" else ImageChops.multiply(mid.filter(ImageFilter.MinFilter(5)), rim)
    core = ImageChops.multiply(core, rim)
    glow = rim.filter(ImageFilter.MaxFilter(15)).filter(ImageFilter.GaussianBlur(16 * SS))
    glow = glow.point(lambda v: int(min(255, v * 1.25 * (0.35 + 0.65 * strength))))
    out = {}
    for name, img in (("glow", glow), ("rim", rim), ("mid", mid), ("core", core)):
        img = img.resize((CELL, CELL), Image.LANCZOS)
        if name == "glow":
            img = ImageChops.multiply(img, edge_fade())
        clean = Image.new("L", (CELL, CELL), 0)
        clean.paste(img.crop((MARGIN, MARGIN, CELL - MARGIN, CELL - MARGIN)), (MARGIN, MARGIN))
        out[name] = clean
    return out


def build(element, out_root, preview_dir):
    out = os.path.join(out_root, element)
    os.makedirs(out, exist_ok=True)
    atlases = {name: Image.new("L", (ATLAS, ATLAS), 0) for name in LAYERS}
    for f in range(FRAMES):
        layers = draw_cell(element, f)
        x, y = (f % GRID) * CELL, (f // GRID) * CELL
        for name, img in layers.items():
            atlases[name].paste(img, (x, y))
    for name, alpha in atlases.items():
        white = Image.new("RGBA", (ATLAS, ATLAS), (255, 255, 255, 0))
        white.putalpha(alpha)
        white.save(os.path.join(out, f"{element}_{name}.png"))
    sheet = Image.new("RGBA", (ATLAS, ATLAS), (18, 16, 24, 255))
    for name in LAYERS:
        layer = Image.new("RGBA", sheet.size, TINTS[element][name] + (0,))
        layer.putalpha(atlases[name] if name != "glow" else atlases[name].point(lambda v: int(v * 0.7)))
        sheet = Image.alpha_composite(sheet, layer)
    os.makedirs(preview_dir, exist_ok=True)
    sheet.save(os.path.join(preview_dir, f"{element}_preview_sheet.png"))
    print("built", element)


if __name__ == "__main__":
    out_root = sys.argv[1] if len(sys.argv) > 1 else ROOT
    preview = sys.argv[2] if len(sys.argv) > 2 else out_root
    for element in SHAPES:
        # Lightning's hit is drawn in PhotoCraft now (tools/generate_lightning_hit_photocraft.py).
        if element == "lightning" and len(sys.argv) <= 1:
            continue
        build(element, out_root, preview)
