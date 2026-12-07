"""Draws the anime fire flipbook used by Fire's hit and ability effects.

Output (assets/vfx/fire/): four white layers that the game tints and stacks:
  fire_glow.png  soft bloom around the flame
  fire_rim.png   the flame's full silhouette (outer band, tinted deep red-orange)
  fire_mid.png   the inner body (tinted orange)
  fire_core.png  the hot heart near the base (tinted pale yellow / white)
Each is a 1024x1024 4x4 flipbook (16 frames of 256x256), read left to right, top to bottom:
ignite (0-2), roar and flicker (3-11), break apart into wisps (12-15). Shapes are hard-edged
cel tongues (anime style), drawn at 2x and filtered down. Nothing is drawn within 4 px of any
cell edge. Also writes a tinted preview sheet and an animated GIF to the given preview folder.

Run:  python tools/generate_fire_flipbook.py [out_dir] [preview_dir]   (defaults: assets/vfx/fire)
"""

import math
import os
import random
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "vfx", "fire")
GRID = 4
CELL = 256
ATLAS = CELL * GRID
SS = 2                       # supersampling factor
MARGIN = 4                   # px kept empty at every cell edge
FRAMES = GRID * GRID

TINTS = {
    "glow": (255, 110, 30),
    "rim": (230, 60, 20),
    "mid": (255, 150, 35),
    "core": (255, 240, 190),
}


def ease_out(t):
    return 1 - (1 - t) ** 3


def tongue(cx, base_y, width, height, lean, curl, n=36):
    """A cel flame tongue: round base, S-curved body, sharp tip. Coordinates in cell pixels (x SS)."""
    left, right = [], []
    for i in range(n + 1):
        t = i / n
        # Width profile: full at the bottom, pinching to a point at the tip.
        w = width * (math.sin(math.pi * (0.5 + 0.5 * t)) ** 0.9) * (1 - t) ** 0.35
        y = base_y - height * t
        # The body bends sideways (lean) and flicks back near the tip (curl).
        x = cx + lean * height * t ** 1.6 + curl * height * math.sin(t * math.pi) * 0.12
        left.append((x - w, y))
        right.append((x + w, y))
    # Round bottom.
    bottom = [(cx + math.cos(a) * width, base_y + math.sin(a) * width * 0.55) for a in [math.pi * k / 12 for k in range(13)]]
    return [(p[0] * SS, p[1] * SS) for p in left + [right[-1]] + right[::-1][1:] + bottom[::-1]]


def wisp(cx, cy, size, angle):
    """A detached flame flick: a small teardrop pointing along `angle`."""
    pts = []
    for k in range(20):
        a = 2 * math.pi * k / 20
        r = size * (0.55 + 0.45 * math.cos(a)) if math.cos(a) < 0 else size * 0.55
        tip = max(0.0, math.cos(a)) ** 3 * size * 1.6
        x = math.cos(a) * (r + tip)
        y = math.sin(a) * size * 0.55
        rx = x * math.cos(angle) - y * math.sin(angle)
        ry = x * math.sin(angle) + y * math.cos(angle)
        pts.append(((cx + rx) * SS, (cy + ry) * SS))
    return pts


def frame_shapes(f, rnd):
    """Returns (outer tongues, inner tongues, core tongues, wisps) for frame f."""
    t = f / (FRAMES - 1)
    grow = ease_out(min(1.0, f / 3.0))                  # ignite
    fade = 1.0 - max(0.0, (f - 11) / 4.0)               # break apart at the end
    base_y = CELL - 40
    cx = CELL / 2
    flicker = lambda k: math.sin(f * 1.7 + k * 2.3) * 0.5 + math.sin(f * 0.9 + k * 1.1) * 0.5
    outer, inner, core, wisps = [], [], [], []
    # Five tongues: a tall centre one and shorter ones fanning out.
    specs = [(0.0, 1.0, 46), (-0.36, 0.72, 34), (0.36, 0.76, 34), (-0.62, 0.48, 24), (0.62, 0.5, 24)]
    for k, (offset, tall, width) in enumerate(specs):
        h = (150 + 28 * flicker(k)) * tall * grow * (0.35 + 0.65 * fade)
        w = width * (0.6 + 0.4 * grow) * (0.55 + 0.45 * fade)
        lean = offset * 0.55 + 0.12 * flicker(k + 3)
        curl = 0.6 * flicker(k + 7)
        x = cx + offset * 95 * (0.7 + 0.3 * grow)
        outer.append(tongue(x, base_y, w, h, lean, curl))
        inner.append(tongue(x, base_y + 4, w * 0.62, h * 0.72, lean, curl))
        if k < 3:
            core.append(tongue(x, base_y + 6, w * 0.34, h * 0.42, lean * 0.8, curl * 0.5))
    # Wisps breaking off the tips and floating up, more of them as it dies.
    count = 2 + (4 if f >= 11 else 0)
    for i in range(count):
        rise = ((f * 0.13 + i * 0.37) % 1.0)
        wx = cx + rnd.uniform(-60, 60) * (0.5 + rise)
        wy = base_y - 110 - rise * 80 - (20 if f >= 11 else 0)
        size = (9 + rnd.uniform(0, 7)) * (1.0 - rise * 0.6) * (0.6 + 0.4 * fade)
        wisps.append(wisp(wx, wy, size, -math.pi / 2 + rnd.uniform(-0.5, 0.5)))
    # Ember sparks while it roars.
    return outer, inner, core, wisps, grow * fade


_FADE = None


def _edge_fade():
    """1 in the middle of a cell, easing to 0 at the margin (over ~28 px)."""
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


def draw_cell(f):
    rnd = random.Random(1000 + f)
    size = CELL * SS
    outer, inner, core, wisps, strength = frame_shapes(f, rnd)
    rim = Image.new("L", (size, size), 0)
    mid = Image.new("L", (size, size), 0)
    hot = Image.new("L", (size, size), 0)
    dr, dm, dh = ImageDraw.Draw(rim), ImageDraw.Draw(mid), ImageDraw.Draw(hot)
    for poly in outer + wisps:
        dr.polygon(poly, fill=255)
    for poly in inner:
        dm.polygon(poly, fill=255)
    for poly in wisps:  # wisps get a small mid core too
        xs = [p[0] for p in poly]
        ys = [p[1] for p in poly]
        cxw, cyw = sum(xs) / len(xs), sum(ys) / len(ys)
        dm.polygon([(cxw + (x - cxw) * 0.5, cyw + (y - cyw) * 0.5) for x, y in poly], fill=255)
    for poly in core:
        dh.polygon(poly, fill=255)
    # Hard cel edges: mid never pokes outside the rim, core never outside the mid.
    mid = ImageChops.multiply(mid, rim)
    hot = ImageChops.multiply(hot, mid)
    # Glow: the silhouette, grown and blurred, scaled by how alive the fire is.
    glow = rim.filter(ImageFilter.MaxFilter(17)).filter(ImageFilter.GaussianBlur(18 * SS))
    glow = glow.point(lambda v: int(min(255, v * 1.25 * (0.4 + 0.6 * strength))))
    layers = {}
    for name, img in (("glow", glow), ("rim", rim), ("mid", mid), ("core", hot)):
        img = img.resize((CELL, CELL), Image.LANCZOS)
        if name == "glow":
            # Fade the bloom out well before the cell edge, so it never ends in a hard line.
            img = ImageChops.multiply(img, _edge_fade())
        # Clear the margin so nothing bleeds into the neighbouring frame.
        clean = Image.new("L", (CELL, CELL), 0)
        clean.paste(img.crop((MARGIN, MARGIN, CELL - MARGIN, CELL - MARGIN)), (MARGIN, MARGIN))
        layers[name] = clean
    return layers


def main():
    global OUT
    OUT = sys.argv[1] if len(sys.argv) > 1 else OUT
    preview_dir = sys.argv[2] if len(sys.argv) > 2 else OUT
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(preview_dir, exist_ok=True)
    atlases = {name: Image.new("L", (ATLAS, ATLAS), 0) for name in TINTS}
    frames = []
    for f in range(FRAMES):
        layers = draw_cell(f)
        x, y = (f % GRID) * CELL, (f // GRID) * CELL
        for name, img in layers.items():
            atlases[name].paste(img, (x, y))
        frames.append(layers)
    for name, alpha in atlases.items():
        white = Image.new("RGBA", (ATLAS, ATLAS), (255, 255, 255, 0))
        white.putalpha(alpha)
        white.save(os.path.join(OUT, f"fire_{name}.png"))
    # Verify the margins.
    for name, alpha in atlases.items():
        for f in range(FRAMES):
            x, y = (f % GRID) * CELL, (f // GRID) * CELL
            cell = alpha.crop((x, y, x + CELL, y + CELL))
            inner = Image.new("L", (CELL, CELL), 0)
            inner.paste(cell.crop((MARGIN, MARGIN, CELL - MARGIN, CELL - MARGIN)), (MARGIN, MARGIN))
            if ImageChops.difference(cell, inner).getbbox() is not None:
                raise SystemExit(f"margin violated: {name} frame {f}")
    print("margins ok")
    # Tinted preview: the four layers stacked additively (glow under, core on top) on dark.
    def tinted(layers, background):
        out = Image.new("RGBA", layers["rim"].size, background)
        for name in ("glow", "rim", "mid", "core"):
            layer = Image.new("RGBA", out.size, TINTS[name] + (0,))
            layer.putalpha(layers[name] if name != "glow" else layers[name].point(lambda v: int(v * 0.7)))
            out = Image.alpha_composite(out, layer)
        return out
    sheet = tinted(atlases, (18, 16, 24, 255))
    sheet.save(os.path.join(preview_dir, "fire_preview_sheet.png"))
    gif = [tinted(fr, (18, 16, 24, 255)).convert("P", palette=Image.ADAPTIVE) for fr in frames]
    gif[0].save(os.path.join(preview_dir, "fire_preview.gif"), save_all=True, append_images=gif[1:], duration=60, loop=0)
    # Each white layer side by side (frame 6) so the separation is visible.
    strip = Image.new("RGBA", (CELL * 4, CELL), (18, 16, 24, 255))
    for i, name in enumerate(("glow", "rim", "mid", "core")):
        white = Image.new("RGBA", (CELL, CELL), (255, 255, 255, 0))
        white.putalpha(frames[6][name])
        strip.alpha_composite(white, (i * CELL, 0))
    strip.save(os.path.join(preview_dir, "fire_preview_layers.png"))


if __name__ == "__main__":
    main()
