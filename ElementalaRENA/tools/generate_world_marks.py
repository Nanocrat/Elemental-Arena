"""Draws the ground marks hits leave behind (ElementFx.mark): one white 512x512 texture per element
with alpha, tinted in game by a Decal's modulate, in the same hard-edged cel style as the hit
flipbooks. Shapes are drawn at 2x and filtered down; nothing touches the image edge.

  fire       a scorch: a ragged blot with a few licks of flame burnt outward
  water      a puddle: overlapping blobs with a highlight ring and loose droplets
  earth      cracks: jagged fractures branching out from a crater ring
  air        a scuff: crescent gust strokes swept around the centre
  lightning  a burn star: thin forks burnt outward from a small scorch
  shadow     an ink splat: a blot with drips and spatters
  steel      blade gouges: a few long straight cuts crossing a small dent, with chips

Run:  python tools/generate_world_marks.py [out_dir] [preview_path]
      (default assets/vfx/marks/ and build/vfx_preview/world_marks.png)
"""

import math
import os
import random
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

HERE = os.path.dirname(__file__)
OUT = os.path.join(HERE, "..", "assets", "vfx", "marks")
PREVIEW = os.path.join(HERE, "..", "build", "vfx_preview", "world_marks.png")
SIZE, SS = 512, 2
BIG = SIZE * SS
C = BIG / 2
# Preview tints only; the game tints in ElementFx.MARK_COLORS.
TINTS = {"fire": (40, 22, 14), "water": (90, 170, 230), "earth": (70, 52, 36),
         "air": (225, 240, 245), "lightning": (45, 38, 70), "shadow": (45, 15, 70), "steel": (36, 40, 50)}


def blob(draw, cx, cy, radius, rng, points=22, wobble=0.22, fill=255):
    pts = []
    for i in range(points):
        a = math.tau * i / points
        r = radius * (1 + rng.uniform(-wobble, wobble))
        pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    draw.polygon(pts, fill=fill)


def jag(draw, x, y, angle, length, width, rng, fill=255, branch=2):
    """A jagged crack or fork from (x, y), thinning to a point, with side branches."""
    steps = 7
    px, py = x, y
    for i in range(steps):
        t = (i + 1) / steps
        a = angle + rng.uniform(-0.45, 0.45)
        nx, ny = px + math.cos(a) * length / steps, py + math.sin(a) * length / steps
        w = max(2, int(width * (1 - t) + 2))
        draw.line([(px, py), (nx, ny)], fill=fill, width=w)
        if branch > 0 and rng.random() < 0.28:
            jag(draw, nx, ny, a + rng.choice((-1, 1)) * rng.uniform(0.5, 0.9), length * (1 - t) * 0.6, w * 0.7, rng, fill, branch - 1)
        px, py = nx, ny


def fire(draw, rng):
    blob(draw, C, C, BIG * 0.27, rng, 26, 0.18)
    for i in range(9):
        a = math.tau * i / 9 + rng.uniform(-0.2, 0.2)
        r0, r1 = BIG * 0.24, BIG * rng.uniform(0.36, 0.44)
        w = BIG * 0.05
        tip = (C + math.cos(a) * r1, C + math.sin(a) * r1)
        side = a + math.pi / 2
        draw.polygon([(C + math.cos(a) * r0 + math.cos(side) * w, C + math.sin(a) * r0 + math.sin(side) * w), tip,
                      (C + math.cos(a) * r0 - math.cos(side) * w, C + math.sin(a) * r0 - math.sin(side) * w)], fill=255)
    # Paler burnt-out core.
    blob(draw, C, C, BIG * 0.12, rng, 18, 0.2, fill=150)


def water(draw, rng):
    for _ in range(6):
        blob(draw, C + rng.uniform(-1, 1) * BIG * 0.1, C + rng.uniform(-1, 1) * BIG * 0.1, BIG * rng.uniform(0.15, 0.22), rng, 20, 0.12, fill=170)
    r = BIG * 0.2
    draw.arc([C - r, C - r, C + r, C + r], 200, 320, fill=255, width=int(BIG * 0.02))
    for _ in range(14):
        a, d = rng.uniform(0, math.tau), BIG * rng.uniform(0.32, 0.44)
        s = BIG * rng.uniform(0.012, 0.03)
        x, y = C + math.cos(a) * d, C + math.sin(a) * d
        draw.ellipse([x - s, y - s, x + s, y + s], fill=200)


def earth(draw, rng):
    r = BIG * 0.12
    draw.ellipse([C - r, C - r, C + r, C + r], outline=255, width=int(BIG * 0.025))
    blob(draw, C, C, BIG * 0.08, rng, 12, 0.3, fill=200)
    for i in range(8):
        a = math.tau * i / 8 + rng.uniform(-0.25, 0.25)
        jag(draw, C + math.cos(a) * r, C + math.sin(a) * r, a, BIG * rng.uniform(0.24, 0.34), BIG * 0.022, rng)


def air(draw, rng):
    for i in range(5):
        r = BIG * (0.14 + i * 0.06)
        start = rng.uniform(0, 360)
        sweep = rng.uniform(70, 130)
        draw.arc([C - r, C - r, C + r, C + r], start, start + sweep, fill=255, width=int(BIG * (0.03 - i * 0.004)))
        draw.arc([C - r, C - r, C + r, C + r], start + 180, start + 180 + sweep * 0.7, fill=210, width=int(BIG * (0.022 - i * 0.003)))


def lightning(draw, rng):
    blob(draw, C, C, BIG * 0.1, rng, 16, 0.25)
    for i in range(7):
        a = math.tau * i / 7 + rng.uniform(-0.3, 0.3)
        jag(draw, C, C, a, BIG * rng.uniform(0.3, 0.42), BIG * 0.014, rng, branch=3)


def shadow(draw, rng):
    """Ink: a heavy splat with long curling drips, satellite blots and fine spatter."""
    blob(draw, C, C, BIG * 0.2, rng, 30, 0.3)
    for _ in range(5):
        a, d = rng.uniform(0, math.tau), BIG * rng.uniform(0.08, 0.16)
        blob(draw, C + math.cos(a) * d, C + math.sin(a) * d, BIG * rng.uniform(0.07, 0.11), rng, 16, 0.3)
    for i in range(9):
        a = math.tau * i / 9 + rng.uniform(-0.25, 0.25)
        x, y = C + math.cos(a) * BIG * 0.16, C + math.sin(a) * BIG * 0.16
        length = BIG * rng.uniform(0.14, 0.27)
        w = BIG * rng.uniform(0.018, 0.034)
        bend = rng.uniform(-0.05, 0.05)
        steps = 10
        for k in range(steps):
            t = (k + 1) / steps
            a += bend
            nx, ny = x + math.cos(a) * length / steps, y + math.sin(a) * length / steps
            draw.line([(x, y), (nx, ny)], fill=255, width=max(2, int(w * (1 - 0.6 * t))))
            x, y = nx, ny
        s = w * rng.uniform(0.8, 1.3)
        draw.ellipse([x - s, y - s, x + s, y + s], fill=255)
    for _ in range(26):
        a, d = rng.uniform(0, math.tau), BIG * rng.uniform(0.26, 0.47)
        s = BIG * rng.uniform(0.005, 0.018)
        x, y = C + math.cos(a) * d, C + math.sin(a) * d
        draw.ellipse([x - s, y - s, x + s, y + s], fill=255)


def steel(draw, rng):
    blob(draw, C, C, BIG * 0.06, rng, 10, 0.2, fill=220)
    for i in range(4):
        a = math.pi * i / 4 + rng.uniform(-0.2, 0.2)
        half = BIG * rng.uniform(0.28, 0.38)
        dx, dy = math.cos(a), math.sin(a)
        ox, oy = -dy * BIG * rng.uniform(-0.05, 0.05), dx * BIG * rng.uniform(-0.05, 0.05)
        w = BIG * rng.uniform(0.012, 0.022)
        # A tapered cut: wide in the middle, pointed at both ends.
        draw.polygon([(C + ox - dx * half, C + oy - dy * half), (C + ox - dy * w, C + oy + dx * w),
                      (C + ox + dx * half, C + oy + dy * half), (C + ox + dy * w, C + oy - dx * w)], fill=255)
    for _ in range(10):
        a, d = rng.uniform(0, math.tau), BIG * rng.uniform(0.12, 0.3)
        s = BIG * rng.uniform(0.006, 0.014)
        x, y = C + math.cos(a) * d, C + math.sin(a) * d
        draw.polygon([(x, y - s), (x + s, y), (x, y + s), (x - s, y)], fill=230)


DRAW = {"fire": fire, "water": water, "earth": earth, "air": air, "lightning": lightning, "shadow": shadow, "steel": steel}


def fire_painted(rng):
    """Fire's scorch is painted in colour (the game leaves it untinted): near-black char with a
    browner burnt rim, glowing ember cracks through it; plus a glow map with only the cracks."""
    alpha = Image.new("L", (BIG, BIG), 0)
    fire(ImageDraw.Draw(alpha), rng)
    alpha = alpha.point(lambda v: 255 if v >= 150 else v)  # the painted version keeps an opaque heart
    ash = Image.new("L", (BIG, BIG), 0)
    blob(ImageDraw.Draw(ash), C, C, BIG * 0.12, random.Random(7), 18, 0.2)
    ash = ash.filter(ImageFilter.GaussianBlur(BIG * 0.03))
    alpha = ImageChops.lighter(alpha, ash).filter(ImageFilter.GaussianBlur(1.2))
    rim = alpha.filter(ImageFilter.GaussianBlur(BIG * 0.008))
    char = Image.new("RGB", (BIG, BIG), (20, 11, 7))
    brown = Image.new("RGB", (BIG, BIG), (62, 34, 18))
    # A thin browner band where the burn fades out, char-black inside, grey ash at the heart.
    edge = Image.eval(rim, lambda v: max(0, 255 - abs(v - 110) * 3) if v < 240 else 0)
    color = Image.composite(brown, char, edge)
    color = Image.composite(Image.new("RGB", (BIG, BIG), (58, 52, 48)), color, ash.point(lambda v: int(v * 0.8)))
    cracks = Image.new("L", (BIG, BIG), 0)
    crack_draw = ImageDraw.Draw(cracks)
    for i in range(7):
        a = math.tau * i / 7 + rng.uniform(-0.3, 0.3)
        jag(crack_draw, C + math.cos(a) * BIG * 0.03, C + math.sin(a) * BIG * 0.03, a, BIG * rng.uniform(0.2, 0.3), BIG * 0.012, rng)
    cracks = ImageChops.multiply(cracks, alpha)
    hot = cracks.filter(ImageFilter.GaussianBlur(BIG * 0.004))
    halo = cracks.filter(ImageFilter.GaussianBlur(BIG * 0.012))
    ember = Image.new("RGB", (BIG, BIG), (255, 112, 26))
    core = Image.new("RGB", (BIG, BIG), (255, 226, 140))
    color = Image.composite(ember, color, halo.point(lambda v: min(255, v * 2)))
    color = Image.composite(core, color, hot.point(lambda v: 255 if v > 120 else 0))
    glow = Image.composite(core, Image.composite(ember, Image.new("RGB", (BIG, BIG), 0), halo.point(lambda v: min(255, v * 3))),
                           hot.point(lambda v: 255 if v > 120 else 0))
    return color, alpha, glow


def make(element):
    rng = random.Random(sum(map(ord, element)))
    color, glow = None, None
    if element == "fire":
        color, alpha, glow = fire_painted(rng)
        color = color.resize((SIZE, SIZE), Image.LANCZOS)
        glow = glow.resize((SIZE, SIZE), Image.LANCZOS)
    else:
        alpha = Image.new("L", (BIG, BIG), 0)
        DRAW[element](ImageDraw.Draw(alpha), rng)
        alpha = alpha.filter(ImageFilter.GaussianBlur(1.2))
    alpha = alpha.resize((SIZE, SIZE), Image.LANCZOS)
    # Clear the outer border so the decal never shows a hard edge.
    mask = Image.new("L", (SIZE, SIZE), 0)
    ImageDraw.Draw(mask).ellipse([6, 6, SIZE - 6, SIZE - 6], fill=255)
    alpha = Image.composite(alpha, Image.new("L", (SIZE, SIZE), 0), mask)
    image = Image.new("RGBA", (SIZE, SIZE), (255, 255, 255, 0)) if color is None else color.convert("RGBA")
    image.putalpha(alpha)
    return image, glow


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else OUT
    preview = sys.argv[2] if len(sys.argv) > 2 else PREVIEW
    os.makedirs(out, exist_ok=True)
    os.makedirs(os.path.dirname(preview), exist_ok=True)
    sheet = Image.new("RGBA", (SIZE * 4, SIZE * 2), (128, 122, 108, 255))
    for i, element in enumerate(DRAW):
        image, glow = make(element)
        image.save(os.path.join(out, f"{element}_mark.png"))
        if glow is not None:
            glow.save(os.path.join(out, f"{element}_mark_glow.png"))
            tinted = image
        else:
            tinted = Image.new("RGBA", (SIZE, SIZE), TINTS[element] + (255,))
            tinted.putalpha(image.getchannel("A"))
        sheet.alpha_composite(tinted, ((i % 4) * SIZE, (i // 4) * SIZE))
    sheet.convert("RGB").save(preview)
    print("wrote", out, "and", preview)


if __name__ == "__main__":
    main()
