"""Paints the ability icons (assets/ui/icons/<element>/<ability resource name>.png).

Each icon is a bold symbol of what the ability does, drawn from simple vector motifs (flames,
waves, rocks, wind, bolts...) and finished in the game's toon look: a bright gradient fill from
near-white to the element's colour, a dark ink outline, a soft inner shade and an element glow.
Backgrounds are transparent; the HUD draws the slot frame. All designs are original.

Run:  python tools/generate_ability_icons.py [element or icon ...]   (needs Pillow; no element = all)
"""

import math
import os

from PIL import Image, ImageChops, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "ui", "icons")
S = 768           # working size (supersampled)
FINAL = 256       # exported size
C = S / 2

ELEMENTS = {
    "fire": ((255, 120, 40), (255, 214, 120)),
    "water": ((60, 170, 255), (190, 236, 255)),
    "earth": ((196, 140, 80), (240, 214, 170)),
    "air": ((170, 225, 240), (245, 252, 255)),
    "lightning": ((165, 140, 255), (236, 228, 255)),
    "shadow": ((128, 54, 214), (222, 204, 255)),
    "steel": ((92, 124, 168), (206, 220, 238)),
}
INK = (14, 12, 24, 255)

# ------------------------------------------------------------------ vector helpers


def P(x, y):
    """Point from unit coordinates (-1..1, y down) to pixels."""
    return (C + x * C * 0.8, C + y * C * 0.8)


def arc(cx, cy, r, a0, a1, n=48, ry=None):
    ry = r if ry is None else ry
    return [P(cx + math.cos(a0 + (a1 - a0) * i / n) * r, cy + math.sin(a0 + (a1 - a0) * i / n) * ry) for i in range(n + 1)]


def bezier(p0, p1, p2, p3, n=40):
    pts = []
    for i in range(n + 1):
        t = i / n
        u = 1 - t
        x = u ** 3 * p0[0] + 3 * u * u * t * p1[0] + 3 * u * t * t * p2[0] + t ** 3 * p3[0]
        y = u ** 3 * p0[1] + 3 * u * u * t * p1[1] + 3 * u * t * t * p2[1] + t ** 3 * p3[1]
        pts.append((x, y))
    return pts


def taper(path, w0, w1, round_end=True):
    """Polygon around a unit-space path, width w0 at the start to w1 at the end (unit widths)."""
    left, right = [], []
    n = len(path)
    for i, (x, y) in enumerate(path):
        a = path[max(i - 1, 0)]
        b = path[min(i + 1, n - 1)]
        dx, dy = b[0] - a[0], b[1] - a[1]
        length = math.hypot(dx, dy) or 1.0
        nx, ny = -dy / length, dx / length
        w = (w0 + (w1 - w0) * i / max(n - 1, 1)) * 0.5
        left.append(P(x + nx * w, y + ny * w))
        right.append(P(x - nx * w, y - ny * w))
    return left + right[::-1]


def flame(cx, cy, w, h, lean=0.0, n=40):
    """Teardrop flame: round base at (cx, cy), tip h above, leaning sideways."""
    pts = []
    for i in range(n + 1):
        t = i / n
        a = math.pi * 2 * t
        # Base circle blending into a pointed tip.
        y = math.sin(a)
        x = math.cos(a)
        if y < 0:  # upper half stretches into the tip
            k = -y
            px = cx + x * w * (1 - k) ** 1.2 + lean * k ** 2
            py = cy + y * h
        else:
            px = cx + x * w
            py = cy + y * w * 0.9
        pts.append(P(px, py))
    return pts


def flame_at(cx, cy, w, h, angle, n=40):
    """A flame whose base is at (cx, cy) and whose tip points along `angle` (0 = right, -pi/2 = up)."""
    pts = flame(0.0, 0.0, w, h, 0.0, n)
    out = []
    rot = angle + math.pi / 2
    for (px, py) in pts:
        ux, uy = (px - C) / (C * 0.8), (py - C) / (C * 0.8)
        rx = ux * math.cos(rot) - uy * math.sin(rot)
        ry = ux * math.sin(rot) + uy * math.cos(rot)
        out.append(P(cx + rx, cy + ry))
    return out


def bolt(points, width):
    return taper(points, width, width * 0.5)


def star(cx, cy, r_out, r_in, spikes, rot=0.0):
    pts = []
    for i in range(spikes * 2):
        r = r_out if i % 2 == 0 else r_in
        a = rot + math.pi * i / spikes
        pts.append(P(cx + math.cos(a) * r, cy + math.sin(a) * r))
    return pts


def rock(cx, cy, r, seed, sides=7):
    import random
    rnd = random.Random(seed)
    return [P(cx + math.cos(2 * math.pi * i / sides + rnd.uniform(-0.2, 0.2)) * r * rnd.uniform(0.78, 1.05),
              cy + math.sin(2 * math.pi * i / sides + rnd.uniform(-0.2, 0.2)) * r * rnd.uniform(0.78, 1.05)) for i in range(sides)]


def ring(draw, cx, cy, r, w):
    a = P(cx - r, cy - r)
    b = P(cx + r, cy + r)
    draw.ellipse([a, b], fill=255)
    a = P(cx - r + w, cy - r + w)
    b = P(cx + r - w, cy + r - w)
    draw.ellipse([a, b], fill=0)


def disc(draw, cx, cy, r, value=255):
    draw.ellipse([P(cx - r, cy - r), P(cx + r, cy + r)], fill=value)


# ------------------------------------------------------------------ rendering


class Icon:
    """Two layers: `main` (the symbol, gradient-filled) and `accent` (details in solid colour)."""

    def __init__(self):
        self.main = Image.new("L", (S, S), 0)
        self.accent = Image.new("L", (S, S), 0)
        self.cut = Image.new("L", (S, S), 0)
        self.m = ImageDraw.Draw(self.main)
        self.a = ImageDraw.Draw(self.accent)
        self.c = ImageDraw.Draw(self.cut)


def _grow(mask, px):
    return mask.filter(ImageFilter.MaxFilter(px * 2 + 1)) if px > 0 else mask


def _gradient(color_low, color_high):
    grad = Image.new("RGBA", (S, S))
    top = (255, 255, 255)
    for y in range(S):
        t = y / S
        if t < 0.45:
            k = t / 0.45
            c = tuple(int(top[i] + (color_high[i] - top[i]) * k) for i in range(3))
        else:
            k = (t - 0.45) / 0.55
            c = tuple(int(color_high[i] + (color_low[i] - color_high[i]) * k) for i in range(3))
        ImageDraw.Draw(grad).line([(0, y), (S, y)], fill=c + (255,))
    return grad


def render(icon, element, path):
    low, high = ELEMENTS[element]
    main = ImageChops.subtract(icon.main, icon.cut)
    accent = icon.accent  # cut-outs shape the main symbol only
    union = ImageChops.lighter(main, accent)
    out = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    # Element glow behind everything.
    glow = _grow(union, 22).filter(ImageFilter.GaussianBlur(38))
    glow_layer = Image.new("RGBA", (S, S), low + (0,))
    glow_layer.putalpha(glow.point(lambda v: int(v * 0.85)))
    out = Image.alpha_composite(out, glow_layer)
    # Ink outline.
    outline = _grow(union, 16)
    ink = Image.new("RGBA", (S, S), INK)
    ink.putalpha(outline)
    out = Image.alpha_composite(out, ink)
    # Main symbol: light gradient with a soft shade along its lower-right inside edge.
    fill = _gradient(low, high)
    shade = ImageChops.subtract(main, ImageChops.offset(main, -18, -18)).filter(ImageFilter.GaussianBlur(10))
    dark = Image.new("RGBA", (S, S), (int(low[0] * 0.45), int(low[1] * 0.45), int(low[2] * 0.55), 255))
    dark.putalpha(shade.point(lambda v: int(v * 0.7)))
    fill.putalpha(main)
    out = Image.alpha_composite(out, fill)
    shade_masked = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    shade_masked.paste(dark, (0, 0), ImageChops.multiply(shade, main))
    out = Image.alpha_composite(out, shade_masked)
    # Gloss: a bright sliver along the upper-left inside edge.
    gloss = ImageChops.subtract(main, ImageChops.offset(main, 10, 10)).filter(ImageFilter.GaussianBlur(4))
    white = Image.new("RGBA", (S, S), (255, 255, 255, 255))
    white.putalpha(ImageChops.multiply(gloss, main).point(lambda v: int(v * 0.8)))
    out = Image.alpha_composite(out, white)
    # Accent details: saturated element colour with their own thin ink edge.
    if accent.getbbox():
        edge = _grow(accent, 8)
        ink2 = Image.new("RGBA", (S, S), INK)
        ink2.putalpha(ImageChops.subtract(edge, main))
        out = Image.alpha_composite(out, ink2)
        tint = Image.new("RGBA", (S, S), tuple(min(255, int(c * 1.05)) for c in low) + (255,))
        tint.putalpha(accent)
        out = Image.alpha_composite(out, tint)
    out = out.resize((FINAL, FINAL), Image.LANCZOS)
    out.save(path)


# ------------------------------------------------------------------ motifs


def speed_lines(d, x0, x1, ys, w=0.06):
    for y in ys:
        d.polygon(taper([(x0, y), (x1, y)], 0.0, w), fill=255)


def chevron(d, cx, cy, s, thick):
    d.polygon([P(cx - s, cy - s), P(cx - s + thick, cy - s), P(cx + thick, cy), P(cx - s + thick, cy + s), P(cx - s, cy + s), P(cx, cy)], fill=255)


def up_arrow(d, cx, cy, s):
    d.polygon([P(cx, cy - s), P(cx + s * 0.8, cy - s * 0.1), P(cx + s * 0.3, cy - s * 0.1), P(cx + s * 0.3, cy + s),
               P(cx - s * 0.3, cy + s), P(cx - s * 0.3, cy - s * 0.1), P(cx - s * 0.8, cy - s * 0.1)], fill=255)


def wave_crest(d, cx, cy, s, cut=None):
    """A curling wave breaking to the left."""
    outer = bezier((cx + s, cy + s * 0.6), (cx + s, cy - s * 0.9), (cx - s * 0.3, cy - s * 1.2), (cx - s * 0.9, cy - s * 0.3))
    curl = bezier((cx - s * 0.9, cy - s * 0.3), (cx - s * 0.55, cy - s * 0.75), (cx - s * 0.1, cy - s * 0.35), (cx - s * 0.35, cy - s * 0.05))
    inner = bezier((cx - s * 0.35, cy - s * 0.05), (cx + s * 0.1, cy - s * 0.4), (cx + s * 0.45, cy - s * 0.1), (cx + s * 0.25, cy + s * 0.6))
    pts = [P(*p) for p in outer + curl + inner]
    pts.append(P(cx - s, cy + s * 0.6))
    d.polygon(pts, fill=255)


def tornado(d, cx, cy, s, rows=6):
    for i in range(rows):
        t = i / (rows - 1)
        y = cy - s + t * 2 * s
        w = s * (1.0 - t * 0.78)
        x = cx + math.sin(t * 3.0) * s * 0.18
        d.polygon(taper([(x - w, y), (x - w * 0.3, y - s * 0.09), (x + w * 0.4, y - s * 0.08), (x + w, y)], s * 0.16, s * 0.08), fill=255)


def swirl(d, cx, cy, r, arms=3, width=0.18, turn=1.0, inward=False):
    for k in range(arms):
        base = 2 * math.pi * k / arms
        path = []
        for i in range(30):
            t = i / 29
            rr = r * (0.15 + 0.85 * t)
            a = base + turn * t * 2.2
            path.append((cx + math.cos(a) * rr, cy + math.sin(a) * rr))
        if inward:
            path = path[::-1]
        d.polygon(taper(path, width * 0.2, width) if not inward else taper(path, width, width * 0.2), fill=255)


def cloud(d, cx, cy, s):
    for ox, oy, r in ((-0.55, 0.1, 0.42), (0.0, -0.18, 0.55), (0.55, 0.05, 0.45), (0.2, 0.25, 0.4), (-0.25, 0.28, 0.38)):
        disc(d, cx + ox * s, cy + oy * s, r * s)


def shield_shape(cx, cy, s):
    top = [P(cx - s, cy - s * 0.85), P(cx, cy - s * 1.05), P(cx + s, cy - s * 0.85)]
    side = bezier((cx + s, cy - s * 0.85), (cx + s, cy + s * 0.3), (cx + s * 0.45, cy + s * 0.85), (cx, cy + s * 1.1))
    side2 = bezier((cx, cy + s * 1.1), (cx - s * 0.45, cy + s * 0.85), (cx - s, cy + s * 0.3), (cx - s, cy - s * 0.85))
    return top + [P(*p) for p in side] + [P(*p) for p in side2]


def snowflake(d, cx, cy, r, w):
    for k in range(6):
        a = math.pi / 3 * k + math.pi / 2
        tip = (cx + math.cos(a) * r, cy + math.sin(a) * r)
        d.polygon(taper([(cx, cy), tip], w, w * 0.5), fill=255)
        for f in (0.55, 0.8):
            base = (cx + math.cos(a) * r * f, cy + math.sin(a) * r * f)
            for side in (-1, 1):
                b = a + side * 0.75
                d.polygon(taper([base, (base[0] + math.cos(b) * r * 0.28, base[1] + math.sin(b) * r * 0.28)], w * 0.8, w * 0.35), fill=255)
    disc(d, cx, cy, w * 1.1)


def crack(d, points, w):
    d.polygon(taper(points, w, w * 0.15), fill=255)


def zigzag(x0, y0, x1, y1, n, amp, seed=0):
    import random
    rnd = random.Random(seed)
    pts = []
    for i in range(n + 1):
        t = i / n
        x = x0 + (x1 - x0) * t
        y = y0 + (y1 - y0) * t
        if 0 < i < n:
            dx, dy = -(y1 - y0), (x1 - x0)
            l = math.hypot(dx, dy)
            off = (amp if i % 2 else -amp) * rnd.uniform(0.6, 1.2)
            x += dx / l * off
            y += dy / l * off
        pts.append((x, y))
    return pts


def bolt_shape(cx, cy, s, lean=0.0):
    return [P(cx - 0.15 * s + lean, cy - s), P(cx + 0.5 * s + lean, cy - s), P(cx + 0.1 * s, cy - 0.15 * s), P(cx + 0.55 * s, cy - 0.15 * s),
            P(cx - 0.35 * s - lean, cy + s), P(cx - 0.05 * s, cy + 0.1 * s), P(cx - 0.5 * s, cy + 0.1 * s)]


# ------------------------------------------------------------------ the icons


def fire_dragons_breath(i):
    # A fan of fire roaring out to the right from a hot core.
    for angle, w, h in ((-0.42, 0.3, 1.25), (0.0, 0.42, 1.55), (0.42, 0.3, 1.25)):
        i.m.polygon(flame_at(-0.62, 0.05, w, h, angle), fill=255)
    for angle in (-0.2, 0.2):
        i.c.polygon(flame_at(-0.5, 0.05, 0.1, 0.75, angle), fill=255)
    disc(i.a, -0.62, 0.05, 0.2)
    for x, y in ((0.75, -0.62), (0.88, 0.5)):
        i.a.polygon(flame_at(x, y, 0.08, 0.2, -math.pi / 2), fill=255)


def fire_flame_dash(i):
    # A fireball streaking right, trailing speed lines.
    i.m.polygon(flame_at(0.55, 0.0, 0.42, 1.35, math.pi), fill=255)
    i.c.polygon(flame_at(0.5, 0.0, 0.2, 0.7, math.pi), fill=255)
    disc(i.a, 0.5, 0.0, 0.16)
    speed_lines(i.m, -0.98, -0.45, (-0.55, 0.55), 0.1)


def fire_inferno_nova(i):
    swirl(i.m, 0.0, 0.0, 0.95, arms=4, width=0.34, turn=1.2)
    i.a.polygon(flame(0.0, 0.18, 0.24, 0.55, 0.05), fill=255)


def fire_blaze_jump(i):
    up_arrow(i.m, 0.0, -0.15, 0.75)
    i.m.polygon(flame(-0.55, 0.65, 0.22, 0.5, -0.15), fill=255)
    i.m.polygon(flame(0.55, 0.65, 0.22, 0.5, 0.15), fill=255)
    i.a.ellipse([P(-0.85, 0.72), P(0.85, 0.98)], fill=255)
    i.c.polygon([P(-0.12, 0.05), P(0.12, 0.05), P(0.12, 0.6), P(-0.12, 0.6)], fill=255)


def fire_meteor(i):
    i.m.polygon(taper(bezier((-0.95, -0.95), (-0.5, -0.6), (-0.1, -0.2), (0.25, 0.25), n=30), 0.05, 0.8), fill=255)
    i.a.polygon(rock(0.35, 0.38, 0.42, 5, 8), fill=255)
    for k, (x, y) in enumerate(((0.15, 0.25), (0.48, 0.45), (0.3, 0.6))):
        i.c.polygon(rock(x, y, 0.08, k + 20, 5), fill=255)


def fire_heat_vent(i):
    # Heat dumped as a ring of flame bursting outward from a hot core.
    i.m.polygon(star(0.0, 0.0, 0.98, 0.62, 10, 0.0), fill=255)
    i.m.ellipse([P(-0.55, -0.55), P(0.55, 0.55)], fill=0)
    i.a.ellipse([P(-0.46, -0.46), P(0.46, 0.46)], fill=255)
    i.a.ellipse([P(-0.3, -0.3), P(0.3, 0.3)], fill=0)
    disc(i.c, 0.0, 0.0, 0.2)


def fire_sunfall(i):
    i.m.polygon(star(0.0, -0.25, 0.95, 0.62, 12, 0.1), fill=255)
    i.c.ellipse([P(-0.5, -0.75), P(0.5, 0.25)], fill=255)
    disc(i.a, 0.0, -0.25, 0.42)
    for x in (-0.4, 0.0, 0.4):
        i.m.polygon(taper([(x, 0.35), (x * 1.2, 0.98)], 0.2, 0.02), fill=255)


def fire_blazing_orb(i):
    i.m.polygon(flame(0.0, 0.25, 0.68, 1.15, 0.0), fill=255)
    i.c.polygon(flame(0.0, 0.3, 0.5, 0.85, 0.0), fill=255)
    disc(i.a, 0.0, 0.3, 0.42)
    i.c.ellipse([P(-0.22, 0.08), P(0.02, 0.32)], fill=255)


def water_riptide_lash(i):
    path = bezier((-0.9, 0.7), (-0.6, -1.0), (0.2, 1.0), (0.9, -0.6), n=50)
    i.m.polygon(taper(path, 0.42, 0.06), fill=255)
    for x, y, r in ((0.55, 0.35, 0.12), (0.8, 0.1, 0.08), (0.35, 0.65, 0.07)):
        i.a.polygon(flame(x, y, r, r * 2.2, 0.0), fill=255)


def water_tidal_surf(i):
    wave_crest(i.m, 0.15, 0.1, 0.8)
    speed_lines(i.a, 0.55, 1.0, (0.55, 0.78), 0.12)
    i.a.ellipse([P(-0.95, 0.68), P(0.95, 0.95)], fill=255)


def water_geyser(i):
    i.m.polygon([P(-0.28, 0.95), P(0.28, 0.95), P(0.2, -0.3), P(-0.2, -0.3)], fill=255)
    cloud(i.m, 0.0, -0.5, 0.62)
    for x, y in ((-0.75, -0.15), (0.78, -0.2), (-0.55, 0.3), (0.6, 0.35)):
        i.a.polygon(flame(x, y, 0.1, 0.22, 0.0), fill=255)
    i.a.ellipse([P(-0.8, 0.8), P(0.8, 1.0)], fill=255)


def water_frostbind(i):
    snowflake(i.m, 0.0, 0.0, 0.95, 0.17)
    i.a.polygon(star(0.0, 0.0, 0.32, 0.16, 6, math.pi / 6), fill=255)


def water_tidal_mend(i):
    i.m.polygon(flame(0.0, 0.28, 0.68, 1.15, 0.0), fill=255)
    i.a.polygon([P(-0.12, -0.05), P(0.12, -0.05), P(0.12, 0.2), P(0.37, 0.2), P(0.37, 0.44), P(0.12, 0.44), P(0.12, 0.69), P(-0.12, 0.69),
                 P(-0.12, 0.44), P(-0.37, 0.44), P(-0.37, 0.2), P(-0.12, 0.2)], fill=255)


def water_tidal_wave(i):
    wave_crest(i.m, 0.05, 0.05, 1.0)
    wave_crest(i.a, 0.55, 0.45, 0.45)
    i.c.ellipse([P(-0.45, -0.45), P(-0.05, -0.05)], fill=255)


def water_tide_guard(i):
    i.m.polygon(shield_shape(0.0, 0.0, 0.85), fill=255)
    i.c.polygon(shield_shape(0.0, 0.02, 0.66), fill=255)
    for y in (-0.25, 0.1, 0.45):
        i.a.polygon(taper([(x * 0.1, y + math.sin(x * 0.9) * 0.08) for x in range(-5, 6)], 0.14, 0.14), fill=255)


def earth_stone_wall(i):
    rows = ((-0.75, [(-0.95, -0.05), (0.05, 0.95)]), (-0.22, [(-0.95, -0.5), (-0.45, 0.45), (0.5, 0.95)]),
            (0.31, [(-0.95, -0.05), (0.05, 0.95)]), (0.84, [(-0.95, -0.5), (-0.45, 0.45), (0.5, 0.95)]))
    for y, bricks in rows:
        for x0, x1 in bricks:
            i.m.polygon([P(x0 + 0.03, y - 0.24), P(x1 - 0.03, y - 0.24), P(x1 - 0.03, y + 0.24), P(x0 + 0.03, y + 0.24)], fill=255)
    i.a.polygon(rock(0.55, -0.85, 0.16, 3, 5), fill=255)


def earth_ground_shatter(i):
    for r, w in ((0.95, 0.12), (0.65, 0.12), (0.35, 0.12)):
        i.m.polygon([P(math.cos(a / 24 * 2 * math.pi) * r, 0.25 + math.sin(a / 24 * 2 * math.pi) * r * 0.42) for a in range(24)], fill=255)
        i.c.polygon([P(math.cos(a / 24 * 2 * math.pi) * (r - w), 0.25 + math.sin(a / 24 * 2 * math.pi) * (r - w) * 0.42) for a in range(24)], fill=255)
    disc(i.a, 0.0, 0.25, 0.14)
    for k, (x, y) in enumerate(((-0.4, -0.55), (0.35, -0.75), (0.0, -0.35))):
        i.a.polygon(rock(x, y, 0.16, k + 7, 5), fill=255)


def earth_seismic_slam(i):
    i.m.polygon([P(-0.95, 0.55), P(0.95, 0.55), P(0.95, 0.95), P(-0.95, 0.95)], fill=255)
    for k, (x, h, lean) in enumerate(((-0.55, 0.75, -0.2), (0.0, 1.15, 0.0), (0.55, 0.85, 0.2))):
        i.a.polygon([P(x - 0.2, 0.6), P(x + lean, 0.6 - h), P(x + 0.2, 0.6)], fill=255)
    for side in (-1, 1):
        for r in (0.3, 0.5):
            i.m.polygon(taper(bezier((side * 0.25, 0.45 - r), (side * (0.25 + r), 0.45 - r), (side * (0.3 + r), 0.3), (side * (0.3 + r), 0.45), n=12), 0.06, 0.06), fill=255)


def earth_pillar_leap(i):
    i.m.polygon([P(-0.35, 0.95), P(0.35, 0.95), P(0.3, -0.15), P(-0.3, -0.15)], fill=255)
    i.m.polygon([P(-0.42, -0.15), P(0.42, -0.15), P(0.42, -0.32), P(-0.42, -0.32)], fill=255)
    up_arrow(i.a, 0.0, -0.72, 0.3)
    for y in (0.15, 0.5):
        i.c.polygon([P(-0.36, y), P(0.36, y), P(0.36, y + 0.05), P(-0.36, y + 0.05)], fill=255)


def earth_stone_command(i):
    """A wall slab with arrows both ways: shove it away or drag it back."""
    for y, bricks in ((-0.55, [(-0.3, 0.3)]), (-0.05, [(-0.3, 0.3)]), (0.45, [(-0.3, 0.3)])):
        for x0, x1 in bricks:
            i.m.polygon([P(x0, y - 0.22), P(x1, y - 0.22), P(x1, y + 0.22), P(x0, y + 0.22)], fill=255)
    i.a.polygon([P(0.45, -0.25), P(0.75, -0.25), P(0.75, -0.42), P(0.98, -0.1), P(0.75, 0.22), P(0.75, 0.05), P(0.45, 0.05)], fill=255)
    i.a.polygon([P(-0.45, 0.25), P(-0.75, 0.25), P(-0.75, 0.42), P(-0.98, 0.1), P(-0.75, -0.22), P(-0.75, -0.05), P(-0.45, -0.05)], fill=255)
    speed_lines(i.c, 0.5, 0.95, (0.45, 0.65), 0.05)


def earth_landslide(i):
    i.m.polygon([P(-0.95, 0.95), P(-0.95, 0.4), P(0.95, -0.55), P(0.95, 0.95)], fill=255)
    for k, (x, y, r) in enumerate(((-0.45, 0.0, 0.26), (0.05, -0.38, 0.22), (0.5, -0.78, 0.17), (-0.05, 0.25, 0.2))):
        i.a.polygon(rock(x, y, r, k + 11, 7), fill=255)
    speed_lines(i.c, 0.2, 0.9, (0.3, 0.55), 0.06)


def earth_fault_line(i):
    i.m.polygon([P(-0.95, 0.15), P(0.95, -0.15), P(0.95, 0.95), P(-0.95, 0.95)], fill=255)
    crack(i.c, zigzag(-0.95, 0.4, 0.95, 0.2, 7, 0.14, 2), 0.16)
    for k, (x, y, h) in enumerate(((-0.6, 0.0, 0.7), (-0.05, -0.12, 1.0), (0.5, -0.25, 0.75))):
        i.a.polygon([P(x - 0.18, y + 0.15), P(x + 0.05, y - h), P(x + 0.2, y + 0.12)], fill=255)


def earth_boulder_shield(i):
    i.m.polygon(rock(0.0, 0.05, 0.92, 31, 9), fill=255)
    crack(i.c, zigzag(-0.45, -0.55, 0.15, 0.6, 4, 0.12, 4), 0.09)
    crack(i.c, zigzag(0.6, -0.3, 0.05, 0.05, 3, 0.08, 9), 0.07)
    i.a.polygon(shield_shape(0.48, 0.48, 0.3), fill=255)


def air_gale_burst(i):
    for r in (0.95, 0.68, 0.42):
        i.m.polygon(taper([(math.cos(a / 20 * 2.2 - 1.1) * r, math.sin(a / 20 * 2.2 - 1.1) * r) for a in range(21)], 0.04, 0.16), fill=255)
        i.m.polygon(taper([(-math.cos(a / 20 * 2.2 - 1.1) * r, math.sin(a / 20 * 2.2 - 1.1) * r) for a in range(21)], 0.04, 0.16), fill=255)
    disc(i.a, 0.0, 0.0, 0.2)


def air_gust_dash(i):
    for k, y in enumerate((-0.45, 0.0, 0.45)):
        path = [(-0.95 + k * 0.1, y), (0.0, y - 0.05), (0.45, y - 0.25), (0.25, y - 0.42)]
        i.m.polygon(taper(bezier(*path, n=24), 0.04, 0.18), fill=255)
    chevron(i.a, 0.55, 0.25, 0.3, 0.17)


def air_cyclone(i):
    tornado(i.m, 0.0, -0.05, 0.9)
    i.a.ellipse([P(-0.6, 0.78), P(0.6, 0.98)], fill=255)


def air_updraft(i):
    for x in (-0.55, 0.0, 0.55):
        path = [(x, 0.95), (x + 0.2, 0.4), (x - 0.2, -0.1), (x, -0.6)]
        i.m.polygon(taper(bezier(*path, n=24), 0.04, 0.16), fill=255)
    up_arrow(i.a, 0.0, -0.62, 0.32)


def air_wind_barrier(i):
    i.m.polygon(arc(0.0, 0.45, 0.95, math.pi, 2 * math.pi, 40) + [P(0.95, 0.6), P(-0.95, 0.6)], fill=255)
    i.c.polygon(arc(0.0, 0.45, 0.72, math.pi, 2 * math.pi, 40) + [P(0.72, 0.6), P(-0.72, 0.6)], fill=255)
    for r in (0.55, 0.35):
        i.a.polygon(taper([(math.cos(math.pi + a / 20 * math.pi * 0.7) * r, 0.45 + math.sin(math.pi + a / 20 * math.pi * 0.7) * r) for a in range(21)], 0.03, 0.12), fill=255)
    i.m.polygon([P(-0.95, 0.6), P(0.95, 0.6), P(0.95, 0.75), P(-0.95, 0.75)], fill=255)


def air_eye_of_the_storm(i):
    swirl(i.m, 0.0, 0.0, 0.98, arms=3, width=0.26, turn=1.3)
    i.c.ellipse([P(-0.52, -0.28), P(0.52, 0.28)], fill=255)
    i.a.polygon(arc(0.0, 0.0, 0.48, 0, math.pi, 24, ry=0.24) + arc(0.0, 0.0, 0.48, math.pi, 2 * math.pi, 24, ry=0.24), fill=255)
    i.a.ellipse([P(-0.13, -0.13), P(0.13, 0.13)], fill=0)


def air_vacuum(i):
    swirl(i.m, 0.0, 0.0, 0.95, arms=3, width=0.22, turn=-1.4, inward=True)
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        x, y = math.cos(a) * 0.82, math.sin(a) * 0.82
        tx, ty = math.cos(a) * 0.45, math.sin(a) * 0.45
        i.a.polygon(taper([(x, y), (tx, ty)], 0.16, 0.0), fill=255)
    disc(i.a, 0.0, 0.0, 0.16)


def lightning_ball(i):
    disc(i.m, 0.0, 0.0, 0.62)
    i.c.ellipse([P(-0.42, -0.42), P(0.42, 0.42)], fill=255)
    disc(i.a, 0.0, 0.0, 0.3)
    for k in range(5):
        a = k * 2 * math.pi / 5 + 0.3
        i.m.polygon(taper(zigzag(math.cos(a) * 0.55, math.sin(a) * 0.55, math.cos(a) * 0.98, math.sin(a) * 0.98, 3, 0.07, k), 0.12, 0.03), fill=255)


def lightning_blink(i):
    for k, (x, alpha) in enumerate(((-0.6, 90), (-0.2, 160))):
        i.m.polygon(bolt_shape(x, 0.0, 0.55), fill=alpha)
    i.a.polygon(bolt_shape(0.4, 0.0, 0.75), fill=255)
    speed_lines(i.m, -0.98, -0.65, (-0.6, 0.6), 0.06)


def lightning_thunderclap(i):
    # A thunder burst: a bolt with shock rings bursting out on both sides.
    for side in (-1, 1):
        for r in (0.6, 0.88):
            i.m.polygon(taper([(side * math.cos(a / 16 * 1.6 - 0.8) * r, math.sin(a / 16 * 1.6 - 0.8) * r) for a in range(17)], 0.14, 0.14), fill=255)
    i.a.polygon(bolt_shape(0.0, 0.0, 0.8), fill=255)


def lightning_counter(i):
    i.m.polygon(shield_shape(0.0, 0.0, 0.85), fill=255)
    i.c.polygon(shield_shape(0.0, 0.02, 0.66), fill=255)
    i.a.polygon(bolt_shape(0.0, 0.05, 0.6), fill=255)
    for side in (-1, 1):
        i.m.polygon(taper([(side * 0.9, -0.85), (side * 1.0, -1.0)], 0.12, 0.02), fill=255)


def lightning_overcharge(i):
    ring(i.m, 0.0, 0.0, 0.95, 0.16)
    i.a.polygon(bolt_shape(0.0, 0.0, 0.62), fill=255)
    for k in range(3):
        y = -0.15 + k * 0.0
    for x in (-0.62, 0.62):
        up_arrow(i.m, x, 0.0, 0.2)


def lightning_thunderstorm(i):
    cloud(i.m, 0.0, -0.45, 0.85)
    for x, s in ((-0.45, 0.4), (0.15, 0.55), (0.6, 0.35)):
        i.a.polygon(bolt_shape(x, 0.42, s), fill=255)


def lightning_rail_shot(i):
    # A piercing beam through three charge rings.
    i.m.polygon([P(-0.98, -0.16), P(0.7, -0.1), P(0.98, 0.0), P(0.7, 0.1), P(-0.98, 0.16)], fill=255)
    for x, r in ((-0.55, 0.5), (-0.05, 0.42), (0.4, 0.34)):
        i.a.ellipse([P(x - r * 0.35, -r), P(x + r * 0.35, r)], fill=255)
        i.a.ellipse([P(x - r * 0.35 + 0.09, -r + 0.09), P(x + r * 0.35 - 0.09, r - 0.09)], fill=0)
    i.c.polygon([P(-0.98, -0.04), P(0.8, -0.02), P(0.8, 0.02), P(-0.98, 0.04)], fill=255)


def crescent(cx, cy, r, a0, a1, w, n=40):
    """A crescent blade along an arc: pointed at both ends, `w` thick in the middle (unit units)."""
    outer, inner = [], []
    for k in range(n + 1):
        t = k / n
        a = a0 + (a1 - a0) * t
        half = w * math.sin(math.pi * t) * 0.5
        outer.append(P(cx + math.cos(a) * (r + half), cy + math.sin(a) * (r + half)))
        inner.append(P(cx + math.cos(a) * (r - half), cy + math.sin(a) * (r - half)))
    return outer + inner[::-1]


def figure(d, cx, cy, s, value=255):
    """A simple standing silhouette (head, shoulders, tapering body)."""
    disc(d, cx, cy - s * 0.78, s * 0.2, value)
    d.polygon([P(cx - s * 0.42, cy - s * 0.45), P(cx + s * 0.42, cy - s * 0.45), P(cx + s * 0.26, cy + s * 0.25),
               P(cx + s * 0.32, cy + s), P(cx - s * 0.32, cy + s), P(cx - s * 0.26, cy + s * 0.25)], fill=value)


def shadow_dusk_blades(i):
    # A volley of three crescent blades flying up and to the right.
    r, ang = 0.4, 0.8                                   # all blades face up-right
    for k, (bx, by) in enumerate(((-0.5, 0.5), (0.05, -0.02), (0.58, -0.52))):
        cx, cy = bx - math.sin(ang) * r, by + math.cos(ang) * r
        layer = i.a if k == 1 else i.m
        layer.polygon(crescent(cx, cy, r, -math.pi / 2 + ang - 1.2, -math.pi / 2 + ang + 1.2, 0.2), fill=255)


def shadow_meld(i):
    # A dark pool spreading on the ground, wisps rising out of it.
    i.m.ellipse([P(-0.95, 0.25), P(0.95, 0.85)], fill=255)
    i.c.ellipse([P(-0.65, 0.38), P(0.65, 0.72)], fill=255)
    i.a.ellipse([P(-0.55, 0.45), P(0.55, 0.66)], fill=255)
    for x, h in ((-0.45, 0.65), (0.0, 0.95), (0.45, 0.7)):
        path = bezier((x, 0.4), (x - 0.2, 0.1), (x + 0.2, -0.2), (x, 0.4 - h))
        i.m.polygon(taper(path, 0.16, 0.0), fill=255)


def shadow_grasping_dark(i):
    # Clawing tendrils bursting up from a shadow on the ground.
    i.a.ellipse([P(-0.9, 0.6), P(0.9, 0.95)], fill=255)
    for x, lean, h in ((-0.5, -0.35, 1.2), (0.0, 0.15, 1.65), (0.5, 0.4, 1.25)):
        path = bezier((x, 0.78), (x + lean * 0.2, 0.3), (x - lean, 0.78 - h * 0.6), (x + lean * 0.5, 0.78 - h))
        i.m.polygon(taper(path, 0.24, 0.0), fill=255)


def shadow_dread_mark(i):
    # A branded eye inside a sigil ring.
    ring(i.m, 0.0, 0.0, 0.95, 0.14)
    eye = bezier((-0.72, 0.0), (-0.3, -0.55), (0.3, -0.55), (0.72, 0.0)) + bezier((0.72, 0.0), (0.3, 0.55), (-0.3, 0.55), (-0.72, 0.0))
    i.m.polygon([P(*p) for p in eye], fill=255)
    i.c.ellipse([P(-0.27, -0.27), P(0.27, 0.27)], fill=255)
    i.a.ellipse([P(-0.17, -0.17), P(0.17, 0.17)], fill=255)
    for a in (math.pi / 4, 3 * math.pi / 4, 5 * math.pi / 4, 7 * math.pi / 4):
        i.m.polygon(taper([(math.cos(a) * 0.98, math.sin(a) * 0.98), (math.cos(a) * 0.72, math.sin(a) * 0.72)], 0.16, 0.0), fill=255)


def shadow_double(i):
    # The bender and his shadow, with the swap between them.
    figure(i.m, -0.42, 0.05, 0.85, 120)
    figure(i.m, 0.42, 0.05, 0.85)
    path = [(-0.3 + 0.6 * k / 20, -0.85 - math.sin(math.pi * k / 20) * 0.12) for k in range(21)]
    i.a.polygon(taper(path, 0.1, 0.1), fill=255)
    i.a.polygon([P(0.42, -0.98), P(0.42, -0.72), P(0.6, -0.85)], fill=255)


def shadow_hungering_dark(i):
    # A fanged maw swallowing incoming shots.
    ring(i.m, 0.2, 0.0, 0.78, 0.2)
    for k in range(8):
        a = 2 * math.pi * k / 8 + 0.2
        bx, by = 0.2 + math.cos(a) * 0.6, math.sin(a) * 0.6
        tx, ty = 0.2 + math.cos(a) * 0.32, math.sin(a) * 0.32
        side = 0.13
        i.m.polygon([P(bx - math.sin(a) * side, by + math.cos(a) * side), P(bx + math.sin(a) * side, by - math.cos(a) * side), P(tx, ty)], fill=255)
    for y in (-0.35, 0.0, 0.35):
        i.a.polygon(taper([(-0.98, y), (-0.45, y * 0.6)], 0.0, 0.13), fill=255)
        disc(i.a, -0.42, y * 0.6, 0.09)


def shadow_nightfall(i):
    # An eclipse: a dark moon crossing a blazing corona.
    i.m.polygon(star(0.0, 0.0, 0.98, 0.7, 12, 0.13), fill=255)
    i.c.ellipse([P(-0.62, -0.62), P(0.62, 0.62)], fill=255)
    i.a.polygon(crescent(0.0, 0.0, 0.46, math.pi * 0.55, math.pi * 1.45, 0.2), fill=255)


def placed(points, x, y, angle):
    """Unit points drawn along +x, turned to `angle` and moved to (x, y), as pixels."""
    ca, sa = math.cos(angle), math.sin(angle)
    return [P(x + px * ca - py * sa, y + px * sa + py * ca) for px, py in points]


def throwing_blade(i, x, y, angle, s, handle=None):
    """Steel's thrown blade, the tip `s` ahead of (x, y): leaf blade, short grip, ring at the end."""
    handle = handle or i.a
    i.m.polygon(placed([(0.0, -0.07 * s), (0.3 * s, -0.17 * s), (s, 0.0), (0.3 * s, 0.17 * s), (0.0, 0.07 * s)], x, y, angle), fill=255)
    handle.polygon(placed([(0.0, -0.055 * s), (0.0, 0.055 * s), (-0.3 * s, 0.055 * s), (-0.3 * s, -0.055 * s)], x, y, angle), fill=255)
    cx, cy = x - math.cos(angle) * 0.4 * s, y - math.sin(angle) * 0.4 * s
    ring(handle, cx, cy, 0.14 * s, 0.07 * s)


def greatsword(i, x, y, angle, s):
    """His greatsword, the guard at (x, y) and the point `s` ahead."""
    w = 0.13 * s
    i.m.polygon(placed([(0.0, -w), (0.82 * s, -w), (s, w), (0.0, w)], x, y, angle), fill=255)
    i.c.polygon(placed([(0.1 * s, -0.02 * s), (0.72 * s, -0.02 * s), (0.72 * s, 0.025 * s), (0.1 * s, 0.025 * s)], x, y, angle), fill=255)
    i.a.polygon(placed([(-0.05 * s, -0.27 * s), (0.05 * s, -0.27 * s), (0.05 * s, 0.27 * s), (-0.05 * s, 0.27 * s)], x, y, angle), fill=255)
    i.a.polygon(placed([(-0.4 * s, -0.045 * s), (0.0, -0.045 * s), (0.0, 0.045 * s), (-0.4 * s, 0.045 * s)], x, y, angle), fill=255)
    disc(i.a, x - math.cos(angle) * 0.42 * s, y - math.sin(angle) * 0.42 * s, 0.085 * s)


def steel_shrapnel_fan(i):
    # Five blades leaving one hand in a fan.
    for k in (-2, 2, -1, 1, 0):
        a = -math.pi / 2 + k * 0.42
        i.m.polygon(placed([(0.0, -0.08), (0.24, -0.17), (0.8, 0.0), (0.24, 0.17), (0.0, 0.08)], math.cos(a) * 0.74, 0.72 + math.sin(a) * 0.74, a), fill=255)
        i.a.polygon(taper([(math.cos(a) * 0.36, 0.72 + math.sin(a) * 0.36), (math.cos(a) * 0.72, 0.72 + math.sin(a) * 0.72)], 0.05, 0.11), fill=255)
    disc(i.a, 0.0, 0.72, 0.2)


def steel_wrecking_swing(i):
    # Curled into a spinning ball, rolling right.
    disc(i.m, 0.28, 0.0, 0.7)
    for k in range(3):
        i.c.polygon(crescent(0.28 + math.cos(k * 2.094) * 0.3, math.sin(k * 2.094) * 0.3, 0.36, k * 2.094 + 0.2, k * 2.094 + 2.7, 0.15), fill=255)
    disc(i.a, 0.28, 0.0, 0.17)
    speed_lines(i.m, -1.0, -0.52, (-0.42, 0.0, 0.42), 0.13)
    i.a.polygon(taper([(-0.75, 0.88), (0.95, 0.88)], 0.03, 0.12), fill=255)


def steel_razor_orbit(i):
    # Four blades chasing each other round him.
    for k in range(4):
        a = math.pi / 2 * k + 0.3
        throwing_blade(i, math.cos(a) * 0.74, math.sin(a) * 0.74, a + math.pi / 2 + 0.3, 0.72)
    ring(i.a, 0.0, 0.0, 0.34, 0.1)
    disc(i.a, 0.0, 0.0, 0.12)


def steel_anvil_drop(i):
    i.m.polygon([P(*p) for p in [(-0.95, -0.42), (-0.42, -0.42), (-0.42, -0.52), (0.78, -0.52), (0.78, -0.2)]
                 + bezier((0.78, -0.2), (0.4, -0.1), (0.26, 0.08), (0.28, 0.24), 12)
                 + [(0.56, 0.4), (0.56, 0.6), (-0.46, 0.6), (-0.46, 0.4), (-0.18, 0.24)]
                 + bezier((-0.18, 0.24), (-0.16, 0.05), (-0.5, -0.06), (-0.95, -0.42), 12)], fill=255)
    i.a.ellipse([P(-0.85, 0.72), P(0.95, 0.96)], fill=255)
    for x, y in ((-0.3, -0.98), (0.18, -1.05), (0.66, -0.98)):
        i.a.polygon(taper([(x, y), (x, -0.66)], 0.02, 0.13), fill=255)


def steel_tether(i):
    # An enemy lashed to a pillar.
    i.m.polygon([P(0.42, -0.78), P(0.82, -0.78), P(0.82, 0.78), P(0.42, 0.78)], fill=255)
    for y0, y1 in ((-0.98, -0.76), (0.76, 0.98)):
        i.m.polygon([P(0.28, y0), P(0.96, y0), P(0.96, y1), P(0.28, y1)], fill=255)
    figure(i.m, -0.5, 0.1, 0.78)
    for y in (0.0, 0.24):
        i.a.polygon(taper([(-0.84, y + 0.06), (-0.16, y - 0.06)], 0.12, 0.12), fill=255)
        i.a.polygon(taper([(0.34, y - 0.2), (0.9, y - 0.32)], 0.12, 0.12), fill=255)
    i.a.polygon(taper(bezier((-0.2, 0.06), (0.0, 0.3), (0.2, 0.22), (0.4, -0.08), 30), 0.12, 0.12), fill=255)


def steel_sword_throw(i):
    # The greatsword hurled up and away, still turning over.
    greatsword(i, -0.28, 0.28, -math.pi / 4, 1.62)
    i.m.polygon(crescent(-0.1, 0.1, 0.92, math.pi * 0.86, math.pi * 1.42, 0.12), fill=255)
    i.m.polygon(crescent(-0.1, 0.1, 0.92, -math.pi * 0.14, math.pi * 0.42, 0.12), fill=255)


def steel_forge_wheel(i):
    # The ring of blades closing in on whoever stands inside.
    for k in range(8):
        a = 2 * math.pi * k / 8 - math.pi / 2
        throwing_blade(i, math.cos(a) * 0.84, math.sin(a) * 0.84, a + math.pi, 0.5)
    for k in range(8):
        a = 2 * math.pi * (k + 0.5) / 8 - math.pi / 2
        i.m.polygon([P(math.cos(b) * q, math.sin(b) * q) for b, q in [(a - 0.2 + 0.04 * j, 0.9) for j in range(11)] + [(a + 0.2 - 0.04 * j, 0.8) for j in range(11)]], fill=255)
    i.a.polygon(star(0.0, 0.0, 0.28, 0.12, 4, 0.0), fill=255)


# ------------------------------------------------------------------ signature moves (D89)


def fire_paper_sun(i):
    # A small sun struck into the air, its bounces behind it.
    i.m.ellipse([P(-0.02, -0.92), P(0.86, -0.04)], fill=255)
    i.c.ellipse([P(0.2, -0.7), P(0.64, -0.26)], fill=255)
    for k in range(8):
        a = 2 * math.pi * k / 8 + 0.2
        i.a.polygon(taper([(0.42 + math.cos(a) * 0.5, -0.48 + math.sin(a) * 0.5), (0.42 + math.cos(a) * 0.74, -0.48 + math.sin(a) * 0.74)], 0.15, 0.0), fill=255)
    i.m.polygon(taper(bezier((-0.95, 0.75), (-0.8, 0.0), (-0.45, 0.0), (-0.32, 0.72)), 0.05, 0.13), fill=255)
    i.m.polygon(taper(bezier((-0.32, 0.72), (-0.2, 0.0), (0.0, -0.1), (0.2, 0.1)), 0.13, 0.2), fill=255)


def water_moon_pool(i):
    # A crescent moon standing over its pool.
    i.m.polygon(crescent(0.05, -0.32, 0.6, math.pi * 0.25, math.pi * 1.55, 0.34), fill=255)
    for y, w in ((0.5, 0.92), (0.72, 0.66), (0.92, 0.36)):
        i.a.polygon(taper([(math.cos(0.15 + (math.pi - 0.3) * k / 30) * w, y - 0.1 + math.sin(0.15 + (math.pi - 0.3) * k / 30) * 0.14) for k in range(31)], 0.1, 0.1), fill=255)


def earth_stone_rider(i):
    # A rider low on a slab, dust thrown up behind.
    figure(i.m, 0.12, -0.2, 0.75)
    i.m.polygon([P(-0.62, 0.44), P(0.72, 0.28), P(0.98, 0.46), P(0.7, 0.72), P(-0.5, 0.82), P(-0.74, 0.64)], fill=255)
    for x, y, r in ((-0.86, 0.36, 0.13), (-0.94, 0.72, 0.1), (-0.7, 0.1, 0.09)):
        i.a.ellipse([P(x - r, y - r), P(x + r, y + r)], fill=255)


def air_walk_circle(i):
    # Three-quarters of a circle round a still figure, ending in an arrow at its back.
    figure(i.m, 0.0, 0.05, 0.62, 150)
    i.m.polygon(taper([(math.cos(math.pi * (0.62 + 1.36 * k / 48)) * 0.86, 0.05 + math.sin(math.pi * (0.62 + 1.36 * k / 48)) * 0.86) for k in range(49)], 0.03, 0.2), fill=255)
    i.a.polygon([P(0.6, -0.02), P(1.08, -0.06), P(0.86, 0.36)], fill=255)


def lightning_closed_circuit(i):
    # A loop of jagged wire closing on a spark.
    points = []
    for k in range(15):
        a = 2 * math.pi * k / 16 - math.pi * 0.4
        r = 0.9 if k % 2 else 0.68
        points.append((math.cos(a) * r, math.sin(a) * r))
    i.m.polygon(taper(points, 0.13, 0.13), fill=255)
    i.a.polygon(star(0.0, 0.0, 0.44, 0.15, 4, 0.0), fill=255)
    i.m.ellipse([P(points[0][0] - 0.16, points[0][1] - 0.16), P(points[0][0] + 0.16, points[0][1] + 0.16)], fill=255)


def shadow_stitch(i):
    # A needle through a shadow, its thread looping back out.
    i.m.ellipse([P(-0.95, 0.42), P(0.75, 0.94)], fill=255)
    i.a.polygon(taper([(0.86, -0.95), (-0.2, 0.72)], 0.2, 0.0), fill=255)
    i.c.polygon(taper([(0.76, -0.79), (0.62, -0.57)], 0.05, 0.05), fill=255)
    i.m.polygon(taper(bezier((0.68, -0.68), (-0.2, -1.1), (-1.1, -0.4), (-0.35, 0.05)) + bezier((-0.35, 0.05), (0.1, 0.3), (-0.5, 0.35), (-0.6, 0.6)), 0.09, 0.09), fill=255)


def steel_called_home(i):
    # Standing blades, and the way back they are about to take.
    for x, s in ((-0.7, 0.62), (-0.1, 0.74), (0.55, 0.86)):
        throwing_blade(i, x, 0.35, math.pi / 2, s)
    i.a.polygon(taper(bezier((0.85, -0.35), (0.5, -1.0), (-0.3, -1.0), (-0.66, -0.52)), 0.05, 0.15), fill=255)
    i.a.polygon([P(-0.92, -0.62), P(-0.42, -0.6), P(-0.8, -0.18)], fill=255)


# ------------------------------------------------------------------ the second kit (D90)


def uarc(cx, cy, r, a0, a1, n=48, ry=None):
    """Like arc(), in unit coordinates, for taper()."""
    ry = r if ry is None else ry
    return [(cx + math.cos(a0 + (a1 - a0) * i / n) * r, cy + math.sin(a0 + (a1 - a0) * i / n) * ry) for i in range(n + 1)]


def mirrored(points):
    return [(2 * C - x, y) for (x, y) in points]


def arrow(d, x0, y0, x1, y1, w=0.16, head=0.3):
    a = math.atan2(y1 - y0, x1 - x0)
    bx, by = x1 - math.cos(a) * head, y1 - math.sin(a) * head
    d.polygon(taper([(x0, y0), (bx, by)], w * 0.5, w), fill=255)
    d.polygon([P(x1, y1), P(bx - math.sin(a) * head * 0.7, by + math.cos(a) * head * 0.7), P(bx + math.sin(a) * head * 0.7, by - math.cos(a) * head * 0.7)], fill=255)


def hand(d, x, y, s, angle=0.0, spread=1.0):
    """An open hand from the wrist at (x, y), fingers along -y turned by `angle`."""
    def put(points):
        return [(x + (px * math.cos(angle) - py * math.sin(angle)) * s, y + (px * math.sin(angle) + py * math.cos(angle)) * s) for (px, py) in points]
    d.polygon([P(*q) for q in put([(-0.2, 0.1), (-0.3, -0.42), (0.3, -0.42), (0.2, 0.1)])], fill=255)
    for k, length in enumerate((0.5, 0.62, 0.58, 0.44)):
        fx = -0.24 + 0.16 * k
        d.polygon(taper(put([(fx, -0.36), (fx + (k - 1.5) * 0.09 * spread, -0.42 - length)]), 0.15 * s, 0.09 * s), fill=255)
    d.polygon(taper(put([(0.22, -0.12), (0.52, -0.44)]), 0.17 * s, 0.1 * s), fill=255)


def feather(d, cut, x, y, angle, s):
    tip = (x + math.cos(angle) * s, y + math.sin(angle) * s)
    side = (math.cos(angle + math.pi / 2) * s * 0.26, math.sin(angle + math.pi / 2) * s * 0.26)
    mid = ((x + tip[0]) / 2, (y + tip[1]) / 2)
    left = bezier((x, y), (mid[0] + side[0], mid[1] + side[1]), (mid[0] + side[0], mid[1] + side[1]), tip)
    right = bezier(tip, (mid[0] - side[0], mid[1] - side[1]), (mid[0] - side[0], mid[1] - side[1]), (x, y))
    d.polygon([P(*q) for q in left + right], fill=255)
    cut.polygon(taper([(x, y), mid], 0.045, 0.02), fill=255)


def crane(d, x, y, s):
    for shape in ([(0, 0.12), (-0.95, -0.55), (-0.25, -0.15)], [(0, 0.12), (0.95, -0.55), (0.25, -0.15)], [(-0.16, 0.0), (0, 0.42), (0.16, 0.0)], [(-0.07, 0.0), (0.0, -0.75), (0.07, 0.0)], [(-0.04, -0.72), (0.0, -0.62), (0.24, -0.58)]):
        d.polygon([P(x + a * s, y + b * s) for a, b in shape], fill=255)


def fire_ember_rush(i):
    for k, (y, r) in enumerate(((-0.55, 0.2), (0.0, 0.3), (0.55, 0.2))):
        i.m.polygon(flame_at(0.35 - 0.12 * abs(k - 1), y, r, 1.05, math.pi), fill=255)
        i.a.polygon(star(0.55 - 0.12 * abs(k - 1), y, r * 1.1, r * 0.45, 5, 0.3), fill=255)


def fire_coal_step(i):
    for x, y, s in ((-0.55, 0.5, 0.75), (0.35, -0.2, 1.0)):
        i.m.ellipse([P(x - 0.2 * s, y - 0.42 * s), P(x + 0.2 * s, y + 0.12 * s)], fill=255)
        i.m.ellipse([P(x - 0.14 * s, y + 0.18 * s), P(x + 0.14 * s, y + 0.46 * s)], fill=255)
        i.a.polygon(flame(x, y - 0.42 * s, 0.17 * s, 0.5 * s, 0.1), fill=255)


def fire_kiln(i):
    ring(i.m, 0.0, 0.0, 0.92, 0.17)
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        arrow(i.m, math.cos(a) * 0.78, math.sin(a) * 0.78, math.cos(a) * 0.36, math.sin(a) * 0.36, 0.14, 0.2)
    i.a.polygon(flame(0.0, 0.12, 0.2, 0.42), fill=255)


def fire_backdraft(i):
    for y in (-0.6, 0.0, 0.6):
        i.a.polygon(taper(bezier((-0.95, y * 1.3), (-0.6, y), (-0.45, y * 0.5), (-0.2, y * 0.2)), 0.05, 0.14), fill=255)
    for angle, h in ((-0.55, 0.85), (0.0, 1.15), (0.55, 0.85)):
        i.m.polygon(flame_at(-0.05, 0.0, 0.24, h, angle), fill=255)


def fire_comet_kick(i):
    i.m.polygon(flame_at(0.3, 0.3, 0.42, 1.45, math.pi * 1.25), fill=255)
    i.a.polygon(star(0.36, 0.36, 0.34, 0.2, 7), fill=255)
    for x, y in ((0.75, -0.35), (-0.35, 0.75)):
        i.m.polygon(flame_at(x, y, 0.13, 0.5, math.pi * 1.25), fill=255)


def fire_phoenix_descent(i):
    for k in range(4):
        wing = taper(bezier((0.05, -0.05 + 0.1 * k), (0.4, -0.5 + 0.2 * k), (0.75, -0.75 + 0.3 * k), (1.0 - 0.1 * k, -0.95 + 0.42 * k)), 0.24, 0.02)
        i.m.polygon(wing, fill=255)
        i.m.polygon(mirrored(wing), fill=255)
    i.a.polygon(flame_at(0.0, 0.2, 0.18, 0.75, math.pi / 2), fill=255)
    i.a.polygon(star(0.0, -0.2, 0.24, 0.12, 5, -math.pi / 2), fill=255)


def water_undertow(i):
    wave_crest(i.m, 0.05, -0.15, 0.85, i.c)
    i.a.polygon(taper(bezier((0.85, 0.62), (0.3, 0.95), (-0.3, 0.95), (-0.62, 0.72)), 0.06, 0.15), fill=255)
    i.a.polygon([P(-0.92, 0.6), P(-0.5, 0.45), P(-0.55, 0.92)], fill=255)


def water_slipstream(i):
    wave_crest(i.m, 0.1, 0.25, 0.9, i.c)
    speed_lines(i.a, -0.95, -0.2, (-0.75, -0.5, -0.25))
    arrow(i.a, 0.0, -0.45, 0.75, -0.8, 0.13, 0.26)


def water_needle_rain(i):
    for x, y, s in ((-0.7, -0.45, 0.8), (-0.35, 0.2, 1.0), (0.05, -0.35, 1.15), (0.42, 0.25, 1.0), (0.75, -0.4, 0.8)):
        i.m.polygon([P(x - 0.11 * s, y - 0.45 * s), P(x + 0.11 * s, y - 0.45 * s), P(x, y + 0.55 * s)], fill=255)
    i.a.polygon(taper(uarc(0.0, 0.88, 0.8, math.pi, math.pi * 2, ry=0.12), 0.07, 0.07), fill=255)


def water_mirror_of_ice(i):
    i.m.polygon([P(-0.55, -0.7), P(0.0, -0.98), P(0.55, -0.7), P(0.62, 0.5), P(0.0, 0.95), P(-0.62, 0.5)], fill=255)
    i.c.polygon(taper([(-0.3, -0.4), (0.12, -0.72)], 0.06, 0.06), fill=255)
    i.c.polygon(taper([(-0.32, 0.0), (0.36, -0.52)], 0.09, 0.09), fill=255)
    i.a.polygon(taper([(-0.98, 0.75), (0.0, 0.2), (0.95, 0.75)], 0.07, 0.13), fill=255)
    i.a.polygon([P(0.98, 0.92), P(0.62, 0.8), P(0.9, 0.5)], fill=255)


def water_glacier_lance(i):
    i.m.polygon([P(0.95, -0.95), P(0.45, -0.1), P(-0.78, 0.92), P(-0.92, 0.78), P(0.1, -0.45)], fill=255)
    i.c.polygon(taper([(0.7, -0.7), (-0.5, 0.5)], 0.05, 0.02), fill=255)
    for x, y in ((-0.5, -0.45), (0.45, 0.5)):
        snowflake(i.a, x, y, 0.3, 0.07)


def water_ninth_wave(i):
    for k, (x, y, s) in enumerate(((-0.35, -0.42, 0.55), (-0.1, 0.0, 0.7), (0.1, 0.42, 0.85))):
        wave_crest(i.m if k != 1 else i.a, x, y, s, i.c)


def earth_monolith(i):
    i.m.polygon([P(-0.36, 0.6), P(-0.3, -0.75), P(0.05, -0.98), P(0.34, -0.66), P(0.4, 0.6)], fill=255)
    crack(i.c, [(0.05, -0.8), (-0.08, -0.35), (0.1, 0.0), (-0.05, 0.4)], 0.06)
    for k, x in enumerate((-0.72, -0.42, 0.46, 0.76)):
        i.a.polygon(rock(x, 0.74, 0.22, k + 3), fill=255)


def earth_mole_road(i):
    i.m.polygon(taper(bezier((-0.9, -0.1), (-0.6, 0.95), (0.3, 0.95), (0.42, 0.0)), 0.16, 0.3), fill=255)
    i.m.polygon([P(0.42, -0.75), P(0.05, 0.05), P(0.8, 0.05)], fill=255)
    for k, (x, y) in enumerate(((-0.05, -0.45), (0.85, -0.5), (0.1, -0.85), (0.75, -0.9))):
        i.a.polygon(rock(x, y, 0.13, k + 9), fill=255)


def earth_quake_drum(i):
    for k, r in enumerate((0.95, 0.66, 0.36)):
        i.m.polygon(taper(uarc(0.0, 0.35, r, 0, math.pi * 2, ry=r * 0.45), 0.1, 0.1), fill=255)
    arrow(i.a, 0.0, -0.95, 0.0, 0.3, 0.26, 0.38)


def earth_iron_bark(i):
    i.m.polygon(shield_shape(0.0, 0.0, 0.92), fill=255)
    for path in ([(-0.7, -0.25), (-0.1, -0.1), (0.2, -0.8)], [(-0.1, -0.1), (0.05, 0.85)], [(-0.02, 0.35), (0.6, 0.05)], [(-0.05, 0.3), (-0.55, 0.35)]):
        crack(i.c, path, 0.07)
    i.a.polygon(rock(0.0, -0.05, 0.2, 5), fill=255)


def earth_grindstone(i):
    ring(i.m, 0.1, -0.1, 0.72, 0.5)
    for k in range(8):
        a = k * math.pi / 4
        i.c.polygon(taper([(0.1 + math.cos(a) * 0.36, -0.1 + math.sin(a) * 0.36), (0.1 + math.cos(a + 0.25) * 0.66, -0.1 + math.sin(a + 0.25) * 0.66)], 0.045, 0.045), fill=255)
    speed_lines(i.a, -0.95, -0.35, (0.6, 0.8))
    i.a.polygon(taper([(-0.3, 0.82), (0.95, 0.82)], 0.1, 0.1), fill=255)


def earth_mountains_hands(i):
    hand(i.m, -0.78, 0.55, 0.95, math.pi / 5)
    hand(i.m, 0.78, 0.55, 0.95, -math.pi / 5)
    i.a.polygon(star(0.0, -0.45, 0.36, 0.14, 8), fill=255)
    i.a.polygon(taper([(-0.95, 0.85), (0.95, 0.85)], 0.14, 0.14), fill=255)


def air_wind_plate(i):
    ring(i.m, 0.15, 0.0, 0.72, 0.16)
    swirl(i.a, 0.15, 0.0, 0.5, 3, 0.16, 0.8)
    speed_lines(i.m, -0.98, -0.62, (-0.35, 0.0, 0.35))


def air_thermal(i):
    for x, s in ((-0.5, 0.75), (0.5, 0.75)):
        i.m.polygon(taper(bezier((x, 0.95), (x - 0.35, 0.4), (x + 0.35, 0.0), (x, -0.45)), 0.2, 0.06), fill=255)
    arrow(i.a, 0.0, 0.8, 0.0, -0.95, 0.2, 0.42)


def air_bell_jar(i):
    i.m.polygon(taper([(-0.72, 0.7), (-0.72, -0.1), (-0.5, -0.62), (0.0, -0.82), (0.5, -0.62), (0.72, -0.1), (0.72, 0.7)], 0.13, 0.13), fill=255)
    i.m.polygon(taper([(-0.92, 0.8), (0.92, 0.8)], 0.18, 0.18), fill=255)
    tornado(i.a, 0.0, 0.05, 0.5, 5)


def air_tailwind(i):
    arrow(i.a, -0.05, -0.45, -0.95, -0.45, 0.2, 0.4)
    for y in (0.1, 0.42, 0.74):
        i.m.polygon(taper(bezier((-0.7, y), (0.0, y - 0.15), (0.4, y + 0.15), (0.95, y - 0.05)), 0.06, 0.2), fill=255)
    i.m.polygon(taper(uarc(0.45, -0.5, 0.3, math.pi * 0.6, math.pi * 2.3), 0.1, 0.05), fill=255)


def air_needle_of_wind(i):
    i.m.polygon(taper([(-0.95, 0.95), (0.95, -0.95)], 0.22, 0.0), fill=255)
    for t, r in ((-0.35, 0.36), (0.05, 0.27), (0.4, 0.18)):
        i.a.polygon(taper(uarc(t, -t, r, -0.4, math.pi * 1.35), 0.09, 0.03), fill=255)


def air_thousand_cranes(i):
    crane(i.m, 0.1, 0.2, 0.85)
    crane(i.a, -0.6, -0.6, 0.36)
    crane(i.a, 0.65, -0.68, 0.3)
    crane(i.a, -0.65, 0.7, 0.28)


def lightning_magnet_pair(i):
    for x in (-0.75, 0.75):
        i.m.polygon(taper([(x, -0.85), (x, 0.95)], 0.24, 0.16), fill=255)
        i.m.ellipse([P(x - 0.2, -0.98), P(x + 0.2, -0.58)], fill=255)
    i.a.polygon(taper([(-0.62, -0.5), (-0.25, -0.1), (-0.1, -0.5), (0.2, -0.05), (0.32, -0.45), (0.62, -0.15)], 0.13, 0.13), fill=255)
    arrow(i.a, -0.5, 0.45, -0.05, 0.45, 0.1, 0.2)
    arrow(i.a, 0.5, 0.45, 0.05, 0.45, 0.1, 0.2)


def lightning_flicker(i):
    for k, x in enumerate((-0.62, -0.2)):
        i.a.polygon(taper([(x + 0.1, -0.7), (x - 0.14, 0.05), (x + 0.08, 0.02), (x - 0.12, 0.7)], 0.07 + 0.04 * k, 0.03), fill=255)
    i.m.polygon(bolt_shape(0.42, 0.0, 0.9), fill=255)


def lightning_stormcage(i):
    for k in range(5):
        x = -0.8 + 0.4 * k
        i.m.polygon(taper([(x, -0.62 - 0.22 * math.sin(math.pi * k / 4)), (x, 0.8)], 0.14, 0.1), fill=255)
    i.a.polygon(taper([(-0.9, -0.2), (-0.55, -0.42), (-0.25, -0.1), (0.1, -0.4), (0.45, -0.1), (0.9, -0.35)], 0.12, 0.12), fill=255)
    i.a.polygon(taper([(-0.9, 0.42), (-0.5, 0.2), (-0.15, 0.5), (0.25, 0.2), (0.55, 0.5), (0.9, 0.25)], 0.12, 0.12), fill=255)


def lightning_double_time(i):
    ring(i.m, 0.0, 0.0, 0.92, 0.16)
    i.m.polygon(taper([(0.0, 0.0), (0.0, -0.62)], 0.14, 0.07), fill=255)
    i.m.polygon(taper([(0.0, 0.0), (0.42, 0.26)], 0.14, 0.07), fill=255)
    for x in (-0.62, -0.36):
        i.a.polygon([P(x, 0.12), P(x + 0.26, 0.34), P(x, 0.56), P(x + 0.06, 0.34)], fill=255)


def lightning_thunder_needle(i):
    i.m.polygon(taper([(-0.9, 0.9), (0.95, -0.95)], 0.3, 0.0), fill=255)
    for t in (-0.4, 0.05):
        i.a.polygon(taper([(t - 0.42, -t - 0.3), (t - 0.12, -t - 0.22), (t + 0.02, -t), (t + 0.22, -t + 0.14), (t + 0.3, -t + 0.44)], 0.09, 0.05), fill=255)


def lightning_heavens_zipper(i):
    i.m.polygon(taper([(0.0, -0.98), (0.0, 0.1)], 0.08, 0.08), fill=255)
    for k in range(5):
        y = -0.88 + 0.2 * k
        i.a.polygon([P(-0.42, y - 0.06), P(-0.04, y), P(-0.42, y + 0.08)], fill=255)
        i.a.polygon([P(0.42, y + 0.04), P(0.04, y + 0.1), P(0.42, y + 0.18)], fill=255)
    i.m.polygon(bolt_shape(0.0, 0.5, 0.52), fill=255)


def shadow_crow_feathers(i):
    for k in range(5):
        a = -math.pi / 2 + (k - 2) * 0.42
        feather(i.m if k % 2 == 0 else i.a, i.c, math.cos(a) * 0.12, 0.85 + math.sin(a) * 0.12, a, 1.55 - 0.12 * abs(k - 2))


def shadow_back_of_the_moon(i):
    i.m.polygon(crescent(-0.05, 0.0, 0.9, math.pi * 0.55, math.pi * 1.6, 0.5), fill=255)
    for k in range(3):
        i.a.polygon(taper(bezier((0.0 + 0.25 * k, -0.62), (-0.1 + 0.25 * k, -0.2), (0.0 + 0.25 * k, 0.25), (0.25 + 0.25 * k, 0.62)), 0.05, 0.13), fill=255)


def shadow_grave_hands(i):
    hand(i.m, 0.0, 0.62, 1.05, 0.0, 1.6)
    hand(i.m, -0.68, 0.72, 0.6, -0.25, 1.6)
    hand(i.m, 0.68, 0.72, 0.6, 0.25, 1.6)
    i.a.ellipse([P(-0.95, 0.66), P(0.95, 0.96)], fill=255)


def shadow_second_skin(i):
    figure(i.m, 0.32, 0.0, 0.85)
    figure(i.a, -0.42, 0.0, 0.72)
    i.c.polygon(taper([(-0.62, -0.25), (-0.3, 0.05), (-0.55, 0.4)], 0.06, 0.06), fill=255)


def shadow_long_arm(i):
    i.m.polygon(taper(bezier((-0.95, 0.85), (-0.7, 0.2), (-0.35, 0.65), (0.1, 0.12)), 0.32, 0.2), fill=255)
    hand(i.m, 0.05, 0.18, 0.92, math.pi / 4, 1.5)
    for y in (-0.8, -0.55):
        i.a.polygon(taper([(-0.8 - (y + 0.8), y), (-0.15 - (y + 0.8), y)], 0.03, 0.09), fill=255)


def shadow_last_light(i):
    i.m.polygon(star(0.0, 0.0, 0.98, 0.7, 14), fill=255)
    i.c.ellipse([P(-0.62, -0.62), P(0.62, 0.62)], fill=255)
    for a in (-0.7, 0.35, 1.4):
        i.a.polygon(taper([(-math.cos(a) * 0.55, -math.sin(a) * 0.55), (math.cos(a) * 0.55, math.sin(a) * 0.55)], 0.13, 0.0), fill=255)


def steel_wheel_cut(i):
    for k in range(3):
        a = k * math.tau / 3
        i.a.polygon(crescent(0.0, 0.0, 0.95, a, a + 1.5, 0.26), fill=255)
    greatsword(i, 0.0, 0.0, -math.pi / 4, 0.75)


def steel_vault(i):
    throwing_blade(i, 0.0, 0.4, math.pi / 2, 0.95)
    i.a.polygon(taper(bezier((-0.92, 0.75), (-0.75, -1.05), (0.75, -1.05), (0.84, 0.3)), 0.06, 0.16), fill=255)
    i.a.polygon([P(0.6, 0.25), P(1.0, 0.2), P(0.84, 0.7)], fill=255)


def steel_iron_harvest(i):
    greatsword(i, 0.0, 0.0, -math.pi / 2, 0.95)
    for y in (-0.45, 0.35):
        arrow(i.a, -0.98, y, -0.34, y * 0.7, 0.13, 0.26)
        arrow(i.a, 0.98, y, 0.34, y * 0.7, 0.13, 0.26)


def steel_splinter(i):
    for k in range(7):
        a = k * math.tau / 7 - math.pi / 2
        x, y = math.cos(a) * 0.62, math.sin(a) * 0.62
        side = (math.cos(a + math.pi / 2) * 0.12, math.sin(a + math.pi / 2) * 0.12)
        tip = (math.cos(a) * 0.98, math.sin(a) * 0.98)
        base = (math.cos(a) * 0.4, math.sin(a) * 0.4)
        i.m.polygon([P(*tip), P(x + side[0], y + side[1]), P(*base), P(x - side[0], y - side[1])], fill=255)
    i.a.polygon(star(0.0, 0.0, 0.24, 0.1, 4), fill=255)


def steel_long_blade(i):
    i.a.polygon(crescent(-0.6, 0.7, 1.5, -math.pi * 0.5, -0.05, 0.34), fill=255)
    greatsword(i, 0.0, 0.0, -math.pi / 4, 1.12)


def steel_thousand_swords(i):
    for x, y, s in ((-0.75, -0.35, 0.5), (0.75, -0.35, 0.5), (-0.42, -0.6, 0.42), (0.42, -0.6, 0.42)):
        throwing_blade(i, x, y, math.pi / 2, s)
    greatsword(i, 0.0, 0.05, math.pi / 2, 1.0)
    i.a.polygon(taper([(-0.9, 0.9), (0.9, 0.9)], 0.1, 0.1), fill=255)


# --- Air ultimates (D93)


def fire_x_air(i):
    for dx, w in ((-0.34, 0.2), (0.0, 0.34), (0.34, 0.2)):
        i.m.polygon(taper([(0.75 + dx * 0.6, -0.95 + abs(dx)), (0.1 + dx * 0.5, 0.0 + dx * 0.4)], 0.02, w), fill=255)
    disc(i.m, -0.12, 0.3, 0.44)
    disc(i.a, -0.12, 0.3, 0.22)
    i.a.polygon(taper([(-0.9, 0.92), (0.7, 0.92)], 0.1, 0.1), fill=255)


def water_x_air(i):
    for k in range(3):
        ring(i.m, 0.0, -0.62 + k * 0.1, 0.8 - k * 0.24, 0.08)
    i.m.polygon(taper([(0.0, -0.5), (0.0, 0.75)], 0.46, 0.7), fill=255)
    for x in (-0.65, 0.65):
        i.a.polygon(taper([(0.0, 0.85), (x, 0.65), (x * 1.35, 0.3)], 0.16, 0.03), fill=255)


def earth_x_air(i):
    i.m.polygon([P(*p) for p in ((-0.85, -0.7), (-0.3, -0.92), (0.35, -0.85), (0.85, -0.6), (0.45, 0.0), (0.05, 0.62), (-0.4, 0.05))], fill=255)
    i.a.polygon([P(*p) for p in ((-0.3, -0.92), (0.35, -0.85), (0.1, -0.35))], fill=255)
    for x in (-0.7, 0.0, 0.7):
        i.m.polygon(taper([(x, 0.95), (x * 0.7, 0.72)], 0.14, 0.04), fill=255)


def air_x_air(i):
    tornado(i.m, 0.0, 0.0, 0.95)
    i.a.polygon(taper([(-0.95, 0.9), (0.95, 0.9)], 0.1, 0.1), fill=255)


def lightning_x_air(i):
    for k in range(8):
        a = k * math.tau / 8
        c, d = math.cos(a), math.sin(a)
        i.m.polygon(taper([(c * 0.3, d * 0.3), (c * 0.58 - d * 0.12, d * 0.58 + c * 0.12), (c * 0.62 + d * 0.06, d * 0.62 - c * 0.06), (c * 0.98, d * 0.98)], 0.15, 0.03), fill=255)
    disc(i.m, 0.0, 0.0, 0.36)
    disc(i.a, 0.0, 0.0, 0.2)


def shadow_x_air(i):
    i.m.polygon(taper([(-0.8, -0.85), (0.8, -0.85)], 0.2, 0.2), fill=255)
    for x, y in ((-0.6, 0.2), (-0.2, -0.15), (0.2, -0.15), (0.6, 0.2)):
        i.m.polygon(taper([(x, -0.8), (x * 0.9, y)], 0.06, 0.06), fill=255)
    disc(i.a, 0.0, 0.02, 0.18)
    i.m.polygon(taper([(-0.55, 0.22), (0.0, 0.34), (0.55, 0.22)], 0.12, 0.12), fill=255)
    i.m.polygon(taper([(0.0, 0.25), (0.0, 0.62)], 0.26, 0.2), fill=255)
    for x in (-0.22, 0.22):
        i.m.polygon(taper([(0.0, 0.58), (x, 0.96)], 0.12, 0.07), fill=255)


def steel_x_air(i):
    greatsword(i, 0.0, 0.0, math.pi / 2, 1.1)
    for x in (-1, 1):
        i.m.polygon(taper([(x * 0.34, -0.85), (x * 0.5, -0.1), (x * 0.95, 0.55)], 0.05, 0.16), fill=255)
    i.a.polygon(taper([(-0.9, 0.92), (0.9, 0.92)], 0.1, 0.1), fill=255)


ICONS = {
    "fire": [fire_ember_rush, fire_coal_step, fire_kiln, fire_backdraft, fire_paper_sun, fire_comet_kick, fire_phoenix_descent, fire_x_air],
    "water": [water_undertow, water_slipstream, water_needle_rain, water_mirror_of_ice, water_moon_pool, water_glacier_lance, water_ninth_wave, water_x_air],
    "earth": [earth_monolith, earth_mole_road, earth_quake_drum, earth_iron_bark, earth_grindstone, earth_stone_rider, earth_mountains_hands, earth_x_air],
    "air": [air_wind_plate, air_thermal, air_bell_jar, air_tailwind, air_walk_circle, air_needle_of_wind, air_thousand_cranes, air_x_air],
    "lightning": [lightning_magnet_pair, lightning_flicker, lightning_stormcage, lightning_closed_circuit, lightning_double_time, lightning_thunder_needle, lightning_heavens_zipper, lightning_x_air],
    "shadow": [shadow_crow_feathers, shadow_back_of_the_moon, shadow_grave_hands, shadow_stitch, shadow_second_skin, shadow_long_arm, shadow_last_light, shadow_x_air],
    "steel": [steel_wheel_cut, steel_vault, steel_iron_harvest, steel_splinter, steel_called_home, steel_long_blade, steel_thousand_swords, steel_x_air],
}

if __name__ == "__main__":
    import sys
    os.makedirs(OUT, exist_ok=True)
    only = sys.argv[1:]
    for element, painters in ICONS.items():
        for painter in painters:
            if only and element not in only and painter.__name__ not in only:
                continue
            icon = Icon()
            painter(icon)
            render(icon, element, os.path.join(OUT, element, painter.__name__ + ".png"))
            print("painted", painter.__name__)
