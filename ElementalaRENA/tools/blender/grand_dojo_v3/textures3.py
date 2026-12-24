"""Grand Dojo v3 textures: worn floor boards, the kamiza's two pine murals, ink screens and a few new surfaces.

Run (system Python with numpy + Pillow, from the project folder):
  python tools/blender/grand_dojo_v3/textures3.py [name ...]
Writes assets/materials/textures/grand_dojo_v3/dojo_<name>.png and a sheet in build/grand_dojo_rework/.
Everything not painted here still comes from ../grand_dojo_v2/textures.py. Original designs, no references traced.
"""

import importlib.util
import math
import os
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(ROOT, "assets", "materials", "textures", "grand_dojo_v3")
spec = importlib.util.spec_from_file_location("dojo_v2_textures", os.path.join(HERE, "..", "grand_dojo_v2", "textures.py"))
v2 = importlib.util.module_from_spec(spec)
spec.loader.exec_module(v2)
soft, hexc = v2.soft, v2.hexc


# ------------------------------------------------------------------ boards

def floor_boards(n, count, base, rng, joints=2, seam_depth=0.46):
    """Old polished boards: each its own honey or walnut tone, long grain with a few cathedral arches, hairline seams."""
    width = n / count
    ys, xs = np.mgrid[0:n, 0:n].astype(np.float32)
    k = (xs // width).astype(int)
    at = xs - k * width
    cut = np.sort(rng.uniform(0, n, (count, joints)), 1)
    cut[:, 1:] = np.maximum(cut[:, 1:], cut[:, :-1] + n * 0.2)
    piece = (ys[..., None] > cut[k]).sum(-1) % joints
    near = np.abs((ys[..., None] - cut[k] + n / 2) % n - n / 2).min(-1)
    pick = lambda lo, hi: rng.uniform(lo, hi, (count, joints))[k, piece]
    tone, warm = pick(-1, 1), pick(-1, 1)
    streak = v2.grain(n, rng, 0.6)
    fine = soft(n, 420, 7, rng)
    # cathedral grain: nested arches down the middle of about every third board
    arch = pick(0, 1) < 0.34
    mid = at - width * (0.5 + 0.16 * pick(-1, 1))
    long = (ys + pick(0, 1) * n) / n * math.tau * 2
    rings = np.sin((mid * mid / (width * 1.5) + np.sin(long) * 26 + ys * 0.055) * 0.30)
    value = 1 + 0.115 * tone + 0.055 * streak + 0.030 * fine + np.where(arch, 0.045 * np.clip(rings, -0.3, 1), 0)
    value -= 0.05 * np.clip(np.abs(at / width - 0.5) * 2 - 0.55, 0, 1)                       # edges a little darker than the crown
    colour = np.asarray(hexc(base))[None, None] * value[..., None]
    colour = colour * (1 + np.array([0.035, 0.0, -0.06])[None, None] * warm[..., None])
    d = np.minimum(np.minimum(at, width - at), near)
    lip = np.clip(1 - np.abs(at - 4.6) / 2.6, 0, 1) * 0.10
    seam = np.clip(1 - (d - 0.7) / 1.5, 0, 1)
    return np.clip(colour * (1 + lip)[..., None] * (1 - seam_depth * seam)[..., None], 0, 1)


def emblem(n, rng):
    """v2's inlay on the new boards: maple strips let into the floor, a fine dark line round them."""
    big = n * 2
    mask = np.asarray(Image.fromarray((v2.emblem_disc(big) * 255).astype(np.uint8)).resize((n, n), Image.LANCZOS)) / 255.0
    ground = floor_boards(n, 42, "8E6843", rng, 2)
    light = floor_boards(n, 42, "AC8857", rng, 2)
    edge = np.clip(np.hypot(*np.gradient(mask)) * 1.6, 0, 1)
    out = ground * (1 - mask[..., None]) + light * mask[..., None]
    return np.clip(out * (1 - 0.34 * edge[..., None]), 0, 1)


def plaster(n, rng):
    """Hand-trowelled lime plaster: soft clouds, faint sweeping trowel marks, a few hairline cracks."""
    v = soft(n, 4, 4, rng) * 0.5 + soft(n, 11, 8, rng) * 0.35 + soft(n, 34, 90, rng) * 0.16
    img = Image.new("L", (n, n), 0)
    draw = ImageDraw.Draw(img)
    for _ in range(90):
        x, y, r, a = rng.uniform(0, n), rng.uniform(0, n), rng.uniform(60, 190), rng.uniform(0, 360)
        for ox in (-n, 0, n):
            for oy in (-n, 0, n):
                draw.arc([x + ox - r, y + oy - r * 0.6, x + ox + r, y + oy + r * 0.6], a, a + rng.uniform(35, 80), fill=int(rng.uniform(40, 120)), width=int(rng.uniform(2, 9)))
    marks = np.asarray(img.filter(ImageFilter.GaussianBlur(2.0))) / 255.0
    out = np.asarray(hexc("E2D5BC"))[None, None] * (1 + 0.040 * v + 0.05 * marks)[..., None]
    return np.clip(out * (1 + np.array([0.012, 0, -0.025]) * soft(n, 3, 3, rng)[..., None]), 0, 1)


def granite(n, rng, base="87857F", speck=0.10):
    """Weathered carved stone: clouding, crystals, rain streaks along v, pale lichen spots."""
    v = soft(n, 5, 5, rng) * 0.07 + soft(n, 30, 6, rng) * 0.05 + soft(n, 130, 130, rng) * speck * 0.6
    grit = rng.normal(0, 1, (n, n))
    out = np.asarray(hexc(base))[None, None] * (1 + v + 0.028 * grit)[..., None]
    ys, xs = np.mgrid[0:n, 0:n].astype(float)
    for _ in range(26):
        cx, cy, r = rng.uniform(0, n), rng.uniform(0, n), rng.uniform(0.008, 0.03) * n
        d = np.hypot((xs - cx + n / 2) % n - n / 2, (ys - cy + n / 2) % n - n / 2) + soft(n, 24, 24, rng) * r * 0.7
        spot = np.clip((r - d) / 3, 0, 1)[..., None] * 0.35
        out = out * (1 - spot) + np.asarray(hexc("B3B08F")) * spot
    return np.clip(out, 0, 1)


def straw(n, rng):
    """Bound rice straw along v."""
    v = soft(n, 110, 4, rng) * 0.5 + soft(n, 48, 3, rng) * 0.5
    return np.clip(np.asarray(hexc("C2A566"))[None, None] * (1 + 0.26 * v)[..., None], 0, 1)


def bamboo(n, rng):
    """A culm along v: joints every quarter, light just above each."""
    ys, xs = np.mgrid[0:n, 0:n].astype(float)
    at = (ys % (n / 4)) / (n / 4)
    v = 1 + 0.05 * soft(n, 40, 2, rng) + 0.10 * np.exp(-((at - 0.07) / 0.05) ** 2) - 0.55 * np.exp(-((at - 0.015) / 0.012) ** 2) - 0.10 * at
    return np.clip(np.asarray(hexc("7E9446"))[None, None] * v[..., None], 0, 1)


def moss(n, rng):
    """Garden moss: velvety, low contrast."""
    v = soft(n, 6, 6, rng) * 0.10 + soft(n, 40, 40, rng) * 0.10 + soft(n, 170, 170, rng) * 0.16
    out = np.asarray(hexc("6C8236"))[None, None] * (1 + v)[..., None]
    warm = np.clip(soft(n, 5, 5, rng), 0, 1)[..., None] * 0.35
    return np.clip(out * (1 - warm) + np.asarray(hexc("94903E")) * (1 + v)[..., None] * warm, 0, 1)


# ------------------------------------------------------------------ painted walls

class Painting:
    """A wall painting in metres (x right, y up). Colours are laid on in layers through supersampled masks."""

    def __init__(self, w, h, size, rng):
        self.w, self.h, self.size, self.rng = w, h, size, rng
        self.big = (size[0] * 2, size[1] * 2)
        self.sx, self.sy = self.big[0] / w, self.big[1] / h
        self.art = np.zeros((size[1], size[0], 3))
        self.x = (np.arange(size[0]) + 0.5) / size[0] * w
        self.y = (1 - (np.arange(size[1]) + 0.5) / size[1]) * h

    def px(self, q):
        return (q[0] * self.sx, (self.h - q[1]) * self.sy)

    def mask(self, draw_with, blur=0.0):
        img = Image.new("L", self.big, 0)
        draw_with(ImageDraw.Draw(img))
        img = img.resize(self.size, Image.LANCZOS)
        if blur:
            img = img.filter(ImageFilter.GaussianBlur(blur))
        return np.asarray(img, np.float32) / 255.0

    def lay(self, mask, colour, strength=1.0):
        a = (mask * strength)[..., None]
        self.art = self.art * (1 - a) + np.asarray(hexc(colour) if isinstance(colour, str) else colour) * a

    def noise(self, gx, gy):
        n = 1024
        s = soft(n, gx, gy, self.rng)
        return np.asarray(Image.fromarray(s.astype(np.float32)).resize(self.size, Image.BILINEAR))


def gold_ground(p):
    """Squares of gold leaf, each a touch different, overlapping in thin bright lines; aged towards the edges."""
    rng, s = p.rng, 0.53
    nx, ny = int(p.w / s) + 2, int(p.h / s) + 2
    ix, iy = np.floor(p.x / s).astype(int), np.floor(p.y / s).astype(int)
    tone = rng.uniform(-1, 1, (ny, nx))[iy][:, ix]
    lap = np.maximum(((p.x % s) < 0.022)[None, :], ((p.y % s) < 0.022)[:, None])
    v = 1 + 0.030 * tone + 0.05 * lap + 0.05 * p.noise(5, 5) + 0.03 * p.noise(60, 60)
    edge = np.minimum(np.minimum(p.x, p.w - p.x)[None, :], np.minimum(p.y, p.h - p.y)[:, None])
    v = v * (0.84 + 0.16 * np.clip(edge / 1.4, 0, 1))
    p.art = np.asarray(hexc("CDAE72"))[None, None] * v[..., None]


def ridge_line(p, seed_offset, base, rise, rough):
    rng = np.random.default_rng(seed_offset)
    out = np.full(len(p.x), base, float)
    for k, amp in enumerate((1.0, 0.55, 0.28, 0.14, 0.07)):
        f, a = 0.55 * 2 ** k, rng.uniform(0, math.tau, 2)
        wave = np.sin(p.x * f + a[0]) * 0.6 + np.sin(p.x * f * 1.37 + a[1]) * 0.4
        out += rise * amp * (1 - np.abs(wave) * 1.6 if k < 2 else wave * rough)
    return out


def ink_mountain(p, seed, base, rise, colour, strength, fade):
    """A ridge washed in from its crest and lost in mist `fade` metres below it, with a few dry-brush spurs."""
    top = ridge_line(p, seed, base, rise, 0.8)
    under = top[None, :] - p.y[:, None]
    body = np.clip(under / 0.05, 0, 1) * np.clip(1 - under / fade, 0, 1) ** 1.3
    crest = np.exp(-(np.clip(under, 0, 9) / 0.10) ** 2) * (under > -0.02)
    spur = np.clip(p.noise(46, 6) - 0.15, 0, 1) * np.clip(1 - under / (fade * 0.6), 0, 1) * (under > 0)
    p.lay(np.clip(body * (0.72 + 0.28 * p.noise(12, 12)), 0, 1), colour, strength)
    p.lay(np.clip(crest * 0.8 + spur * 0.45, 0, 1), "3B3A3E", strength * 0.7)


def cloud_band(p, y, x0, x1, puff, colour="E0C78E", strength=0.92):
    """A gold mist bank with a scalloped upper edge and a thin embossed outline."""
    rng = p.rng

    def shape(grow):
        def go(draw):
            r = np.random.default_rng(int(y * 1000) + int(x0 * 77))
            x = x0
            while x < x1:
                w = r.uniform(0.55, 1.25) * puff
                h = w * r.uniform(0.32, 0.48) * math.sin(math.pi * np.clip((x - x0 + w) / (x1 - x0 + 2 * w), 0.05, 0.95)) ** 0.5
                a, b = p.px((x - w - grow, y + h + grow)), p.px((x + w + grow, y - h * 0.7 - grow))
                draw.ellipse([*a, *b], fill=255)
                x += w * 0.95
        return go
    p.lay(p.mask(shape(0.028)), "9C7C44", strength * 0.55)
    p.lay(p.mask(shape(0.0)), colour, strength)
    del rng


def stroke(path, steps=18):
    """Smooth (x, y, radius) path as an array."""
    q = [np.asarray(v, float) for v in path]
    q = [2 * q[0] - q[1]] + q + [2 * q[-1] - q[-2]]
    out = []
    for i in range(1, len(q) - 2):
        a, b, c, d = q[i - 1:i + 3]
        for t in np.arange(steps) / steps:
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return np.array(out + [q[-2]])


def limb(p, path, rough=0.12):
    """One brushed limb: dark contour, brown body lit on one side, plates of bark drawn as broken arcs."""
    s = stroke(path)
    s[:, 2] *= np.clip((1 - np.linspace(0, 1, len(s))) / 0.14, 0.12, 1)      # limbs end in a point
    rng = p.rng
    d = np.gradient(s[:, :2], axis=0)
    n = np.stack([-d[:, 1], d[:, 0]], 1) / (np.linalg.norm(d, axis=1, keepdims=True) + 1e-9)
    wob = [np.interp(np.arange(len(s)), np.arange(0, len(s) + 6, 6), rng.uniform(1 - rough, 1 + rough, len(np.arange(0, len(s) + 6, 6)))) for _ in range(2)]

    def outline(grow, shift=0.0):
        left = s[:, :2] + n * (s[:, 2] * wob[0] + grow)[:, None] + shift
        right = s[:, :2] - n * (s[:, 2] * wob[1] + grow)[:, None] + shift
        return [p.px(q) for q in np.concatenate([left, right[::-1]])]

    p.lay(p.mask(lambda dr: dr.polygon(outline(0.018), fill=255)), "2B2422", 0.95)
    body = p.mask(lambda dr: dr.polygon(outline(0.0), fill=255))
    p.lay(body, "5C4535")
    lit = p.mask(lambda dr: dr.polygon([p.px(q) for q in np.concatenate([s[:, :2] + n * (s[:, 2] * wob[0] * 0.92)[:, None], s[::-1, :2] + n[::-1] * (s[::-1, 2] * 0.12)[:, None]])], fill=255), 2.0)
    p.lay(np.minimum(lit, body), "94704C", 0.75)

    def plates(draw):
        for i in range(0, len(s), 2):
            r = s[i, 2]
            for _ in range(max(1, int(r * 9))):
                c = s[i, :2] + n[i] * r * rng.uniform(-0.8, 0.8) + rng.uniform(-0.04, 0.04, 2)
                k = r * rng.uniform(0.18, 0.34)
                x, y = p.px(c)
                a = rng.uniform(0, 360)
                draw.arc([x - k * p.sx, y - k * p.sy, x + k * p.sx, y + k * p.sy], a, a + rng.uniform(90, 200), fill=230, width=3)
    p.lay(np.minimum(p.mask(plates), body), "2B2422", 0.62)


def needles(p, x, y, w, h):
    """One cloud of pine: a malachite mound with fans of fine ink needles standing on it."""
    rng = p.rng
    lobes = [(x + (i - 2) * w * 0.36 + rng.uniform(-0.03, 0.03), y + h * (0.10, 0.34, 0.46, 0.32, 0.08)[i], w * 0.33, h * (0.34, 0.44, 0.5, 0.42, 0.32)[i]) for i in range(5)]

    def mound(grow):
        def go(draw):
            for a, b, r, q in lobes:
                draw.pieslice([*p.px((a - r - grow, b + q + grow)), *p.px((a + r + grow, b - q - grow))], 180, 360, fill=255)
                draw.ellipse([*p.px((a - r - grow, b + q * 0.32 + grow)), *p.px((a + r + grow, b - q * 0.32 - grow))], fill=255)
        return go
    p.lay(p.mask(mound(0.02)), "1F2B22", 0.92)
    body = p.mask(mound(0.0))
    up = np.clip((p.y[:, None] - (y - h * 0.3)) / (h * 1.3), 0, 1) * np.ones(len(p.x))[None, :]
    p.lay(body, "31523E")
    p.lay(body * up ** 1.2, "6E9068", 0.9)

    def fans(kind):
        def go(draw):
            for a, b, r, q in lobes:
                for _ in range(int(46 * w)):
                    u = rng.uniform(-0.95, 0.95)
                    foot = (a + u * r, b + rng.uniform(-0.25, 0.75) * q * math.sqrt(max(0.0, 1 - u * u)))
                    lean = u * 0.9 + rng.uniform(-0.15, 0.15)
                    for t in np.linspace(-0.62, 0.62, 7):
                        length = 0.17 * rng.uniform(0.8, 1.15)
                        tip = (foot[0] + math.sin(lean + t) * length, foot[1] + math.cos(lean + t) * length)
                        draw.line([p.px(foot), p.px(tip)], fill=255 if kind else 215, width=2)
        return go
    grown = p.mask(mound(0.10))
    p.lay(np.minimum(p.mask(fans(0)), grown), "1C2B24", 0.8)
    p.lay(np.minimum(p.mask(fans(1)), body), "9DB582", 0.34)


def crane(p, x, y, s, way=1, beat=0.0):
    """A crane in flight, `s` metres of wingspan."""
    at = lambda q: p.px((x + q[0] * s * way, y + q[1] * s))
    body = [(-0.30, 0.02), (-0.12, 0.07), (0.10, 0.06), (0.24, 0.10), (0.44, 0.145), (0.45, 0.13), (0.26, 0.055), (0.10, -0.03), (-0.12, -0.05), (-0.28, -0.02)]
    near = [(0.10, 0.03), (0.16, 0.24 + beat), (0.05, 0.42 + beat), (-0.20, 0.56 + beat), (-0.30, 0.50 + beat), (-0.20, 0.30 + beat), (-0.12, 0.05)]
    far = [(0.12, 0.05), (0.30, 0.22 + beat), (0.34, 0.38 + beat), (0.24, 0.50 + beat), (0.12, 0.36 + beat), (0.02, 0.06)]
    tips = [[(-0.30, 0.50 + beat), (-0.20, 0.56 + beat), (0.05, 0.42 + beat), (-0.06, 0.40 + beat), (-0.20, 0.40 + beat)], [(0.24, 0.50 + beat), (0.34, 0.38 + beat), (0.26, 0.38 + beat)]]
    legs = [(-0.26, 0.0), (-0.62, -0.035), (-0.62, -0.05), (-0.26, -0.02)]
    for shape, colour in ((far, "D9D6CB"), (legs, "3A3432"), (body, "F2EEE2"), (near, "F7F4EA")):
        p.lay(p.mask(lambda d: d.line([at(q) for q in shape + shape[:1]], fill=255, width=5, joint="curve")), "3A3432", 0.75)
        p.lay(p.mask(lambda d: d.polygon([at(q) for q in shape], fill=255)), colour)
    for shape in tips:
        p.lay(p.mask(lambda d: d.polygon([at(q) for q in shape], fill=255)), "2A2A30", 0.92)
    p.lay(p.mask(lambda d: d.polygon([at(q) for q in ((0.22, 0.09), (0.40, 0.14), (0.41, 0.125), (0.26, 0.06))], fill=255)), "2A2A30", 0.9)
    p.lay(p.mask(lambda d: d.ellipse([*p.px((x + 0.405 * s * way - 0.02 * s, y + 0.155 * s)), *p.px((x + 0.405 * s * way + 0.02 * s, y + 0.128 * s))], fill=255)), "A5332A")
    p.lay(p.mask(lambda d: d.polygon([at(q) for q in ((0.43, 0.147), (0.55, 0.15), (0.43, 0.132))], fill=255)), "6E6248")


def mural(side, rng):
    """One wing of the kamiza wall, 14.84 x 7.96 m. x runs from the shrine outwards, so both wings grow away from it."""
    p = Painting(14.84, 7.96, (2048, 1024), rng)
    gold_ground(p)
    if side == "west":                                             # a pale moon, near range, old pine reaching far out
        p.lay(p.mask(lambda d: d.ellipse([*p.px((9.3, 7.3)), *p.px((11.5, 5.1))], fill=255), 1.0), "EFE3C0", 0.85)
        ink_mountain(p, 5, 3.9, 1.1, "7C8790", 0.55, 2.6)
        ink_mountain(p, 6, 2.7, 0.9, "566870", 0.72, 2.2)
        cloud_band(p, 3.0, 5.6, 15.4, 1.0)
        cloud_band(p, 6.7, -0.6, 3.4, 0.8)
        ink_mountain(p, 9, 1.5, 0.55, "3F5358", 0.8, 1.5)
        limbs = [[(0.6, -0.4, 0.52), (1.1, 1.0, 0.43), (0.7, 2.3, 0.38), (1.5, 3.5, 0.33), (2.9, 4.2, 0.27), (4.4, 4.0, 0.21), (5.9, 4.5, 0.15), (7.5, 4.3, 0.09), (8.6, 4.6, 0.04)],
                 [(1.45, 3.4, 0.27), (1.2, 4.6, 0.21), (1.9, 5.7, 0.15), (3.1, 6.3, 0.08)], [(0.75, 2.2, 0.24), (2.3, 2.0, 0.17), (3.6, 2.4, 0.10), (4.5, 2.2, 0.05)],
                 [(5.6, 4.4, 0.13), (6.4, 5.4, 0.09), (7.4, 5.8, 0.05)]]
        pads = [(0.9, 5.4, 1.5, 0.8), (2.2, 6.25, 1.9, 1.0), (3.6, 6.5, 1.5, 0.75), (3.4, 4.75, 1.6, 0.8), (4.9, 4.65, 1.7, 0.85), (6.4, 5.6, 1.7, 0.8), (7.7, 5.95, 1.4, 0.65),
                (6.7, 4.7, 1.4, 0.65), (8.2, 4.75, 1.7, 0.75), (9.2, 4.55, 1.1, 0.5), (3.0, 2.6, 1.5, 0.75), (4.5, 2.4, 1.5, 0.65), (0.3, 3.5, 1.2, 0.7)]
    else:                                                          # high range, three cranes, a leaning pine
        ink_mountain(p, 21, 5.0, 1.5, "8A939A", 0.5, 3.2)
        ink_mountain(p, 24, 3.4, 1.2, "5F7178", 0.68, 2.6)
        cloud_band(p, 3.6, 6.5, 15.6, 1.1)
        ink_mountain(p, 28, 1.7, 0.7, "3F5358", 0.82, 1.7)
        limbs = [[(0.4, -0.4, 0.50), (0.9, 0.9, 0.42), (1.9, 2.1, 0.36), (1.8, 3.4, 0.30), (0.9, 4.6, 0.24), (1.3, 5.8, 0.17), (2.5, 6.6, 0.09)],
                 [(1.9, 2.9, 0.27), (3.3, 3.4, 0.20), (4.8, 3.1, 0.15), (6.2, 3.5, 0.10), (7.4, 3.3, 0.05)], [(1.1, 1.2, 0.24), (2.6, 1.3, 0.15), (3.9, 1.7, 0.08)],
                 [(1.2, 5.2, 0.16), (2.6, 5.3, 0.11), (3.9, 5.0, 0.05)]]
        pads = [(0.7, 6.2, 1.4, 0.75), (2.1, 6.85, 1.8, 0.8), (0.4, 4.9, 1.2, 0.7), (3.1, 5.5, 1.5, 0.75), (4.3, 5.15, 1.4, 0.6), (3.2, 3.85, 1.6, 0.8), (4.7, 3.55, 1.6, 0.75),
                (6.0, 3.95, 1.5, 0.7), (7.3, 3.55, 1.5, 0.6), (2.8, 1.65, 1.4, 0.7), (4.0, 1.95, 1.3, 0.6)]
    for path in limbs:
        limb(p, path)
    for q in sorted(pads, key=lambda v: -v[1]):
        needles(p, *q)
    if side == "east":
        crane(p, 8.4, 6.0, 1.9, 1, 0.0), crane(p, 10.6, 5.2, 1.6, 1, -0.10), crane(p, 12.4, 6.3, 1.35, 1, 0.04)
        cloud_band(p, 0.75, 4.6, 15.6, 1.2), cloud_band(p, 0.35, -0.8, 5.6, 0.9)
    else:
        cloud_band(p, 0.7, 5.0, 15.6, 1.2), cloud_band(p, 0.35, -0.8, 6.0, 0.9)
    return np.clip(p.art, 0, 1)[::-1]                             # row 0 is the bottom


def ink_bamboo(kind, rng, w=4.0, h=2.0):
    """A paper screen in ink: bamboo in the wind, or reeds and a far shore. Pale on purpose."""
    p = Painting(w, h, (1024, 512), rng)
    p.art = np.asarray(hexc("E6DBC2"))[None, None] * (1 + 0.02 * p.noise(5, 4) + 0.015 * p.noise(80, 80))[..., None]
    if kind == "reeds":
        ink_mountain(p, 41, 1.25, 0.16, "8C9296", 0.42, 0.6)
        ink_mountain(p, 43, 0.95, 0.10, "6F777A", 0.45, 0.35)
        for i in range(30):
            x, tall, lean = rng.uniform(0, 1.7) if i % 4 else rng.uniform(2.8, 3.9), rng.uniform(0.5, 1.5), rng.uniform(0.1, 0.5)
            q = stroke([(x, -0.05, 0.010), (x + lean * 0.25, tall * 0.55, 0.008), (x + lean, tall, 0.003)], 8)
            p.lay(p.mask(lambda d: d.line([p.px(v) for v in q], fill=255, width=5, joint="curve")), "3E3C3A", rng.uniform(0.35, 0.8))
    else:
        for x, lean, r, tone in ((0.55, 0.22, 0.045, 0.85), (0.95, 0.30, 0.032, 0.6), (1.35, 0.12, 0.050, 0.9), (3.35, -0.2, 0.042, 0.75), (3.7, -0.1, 0.030, 0.5)):
            for k in range(6):
                a, b = k * 0.42 - 0.1, (k + 1) * 0.42 - 0.125
                shift = lambda y: x + lean * (y / 2) ** 1.5 if y > 0 else x
                quad = [(shift(a) - r, a), (shift(a) + r, a), (shift(b) + r * 0.95, b), (shift(b) - r * 0.95, b)]
                m = p.mask(lambda d: d.polygon([p.px(q) for q in quad], fill=255), 0.6)
                p.lay(m, "4A4A48", tone * 0.75)
                p.lay(p.mask(lambda d: d.line([p.px((shift(b) - r * 1.2, b + 0.012)), p.px((shift(b) + r * 1.2, b + 0.012))], fill=255, width=6)), "2C2B2B", tone)
            for _ in range(8):
                y = rng.uniform(0.7, 1.9)
                foot = np.array([x + lean * (y / 2) ** 1.5, y])
                for j in range(int(rng.integers(3, 6))):
                    ang, length = -0.5 - 0.42 * j + rng.uniform(-0.15, 0.15), rng.uniform(0.22, 0.42)
                    way = np.array([math.cos(ang) * (1 if x < 2.5 or j % 2 else -1), math.sin(ang)])
                    side = np.array([-way[1], way[0]]) * length * 0.075
                    leaf = [foot, foot + way * length * 0.35 + side, foot + way * length, foot + way * length * 0.35 - side]
                    p.lay(p.mask(lambda d: d.polygon([p.px(q) for q in leaf], fill=255)), "2F302E", tone * rng.uniform(0.55, 1.0))
    seal = p.mask(lambda d: d.rectangle([*p.px((w - 0.42, 0.42)), *p.px((w - 0.28, 0.28))], fill=255))
    p.lay(seal, "A83C2E", 0.85)
    return np.clip(p.art, 0, 1)[::-1]


def forest(n, rng):
    """Autumn woods from far off: rounded crowns lit from above, in drifts of green, gold and maple red."""
    out = np.zeros((n, n, 3)) + np.asarray(hexc("39461F"))
    ys, xs = np.mgrid[0:n, 0:n].astype(np.float32)
    drift = soft(n, 4, 4, rng) * 0.7 + soft(n, 9, 9, rng) * 0.4
    tones = [np.asarray(hexc(c)) for c in ("5C7A33", "6F8436", "8D8E3A", "B08A38", "B5652E", "A8452A")]
    count = 2600
    pts = np.stack([rng.uniform(0, n, count), np.sort(rng.uniform(0, n, count))[::-1], rng.uniform(12, 25, count)], 1)      # far ones first, near ones over them
    for cx, cy, r in pts:
        d = drift[int(cy) % n, int(cx) % n] + rng.uniform(-0.35, 0.35)
        c = tones[int(np.clip((d + 0.75) * 3.6, 0, 5))] * rng.uniform(0.86, 1.12)
        for ox in ((0, n, -n) if cx < 40 or cx > n - 40 else (0,)):
            for oy in ((0, n, -n) if cy < 40 or cy > n - 40 else (0,)):
                x0, x1, y0, y1 = int(cx + ox - r - 2), int(cx + ox + r + 3), int(cy + oy - r - 2), int(cy + oy + r + 3)
                x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, n), min(y1, n)
                if x0 >= x1 or y0 >= y1:
                    continue
                dx, dy = xs[y0:y1, x0:x1] - cx - ox, ys[y0:y1, x0:x1] - cy - oy
                ang = np.arctan2(dy, dx)
                rad = r * (1 + 0.10 * np.sin(ang * 5 + cx) + 0.06 * np.sin(ang * 9 + cy))
                hit = np.hypot(dx, dy) < rad
                lit = np.where(dy + dx * 0.4 > r * 0.18, 1.18, np.where(dy + dx * 0.4 > -r * 0.38, 0.92, 0.62))
                out[y0:y1, x0:x1][hit] = (c[None, None] * lit[..., None])[hit]
    return np.clip(out, 0, 1)


def leaf_card(kind, rng, n=256):
    """Cut-out foliage for cards (RGBA): long bamboo leaves hanging from a twig, or a spray of pine needles."""
    s = 4
    img = Image.new("RGBA", (n * s, n * s), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    if kind == "bamboo":
        for i in range(26):
            x, y = rng.uniform(0.2, 0.8), rng.uniform(0.04, 0.55)
            a, length = math.pi / 2 + rng.uniform(-1.0, 1.0), rng.uniform(0.28, 0.44)
            way, side = np.array([math.cos(a), math.sin(a)]), np.array([-math.sin(a), math.cos(a)])
            shade = rng.uniform(0.62, 1.15)
            c = [int(np.clip(v * 255 * shade, 0, 255)) for v in hexc("8DAA4A")]
            pts = [way * t * length + side * w * length * 0.085 for t, w in ((0, 0), (0.12, 0.8), (0.35, 1), (0.7, 0.55), (1, 0), (0.7, -0.55), (0.35, -1), (0.12, -0.8))]
            draw.polygon([((x + q[0]) * n * s, (y + q[1]) * n * s) for q in pts], fill=(*c, 255))
            draw.line([(x * n * s, y * n * s), ((x + way[0] * length * 0.9) * n * s, (y + way[1] * length * 0.9) * n * s)], fill=(*[int(v * 0.78) for v in c], 255), width=5)
    else:
        for i in range(9):
            cx, cy = rng.uniform(0.25, 0.75), rng.uniform(0.35, 0.8)
            shade = rng.uniform(0.6, 1.2)
            c = [int(np.clip(v * 255 * shade, 0, 255)) for v in hexc("55773F")]
            for a in np.linspace(-1.5, 1.5, 21) + rng.uniform(-0.05, 0.05, 21):
                r = rng.uniform(0.20, 0.30)
                draw.line([(cx * n * s, cy * n * s), ((cx + math.sin(a) * r) * n * s, (cy - math.cos(a) * r) * n * s)], fill=(*c, 255), width=17)
    small = np.asarray(img.resize((n, n), Image.LANCZOS)).astype(float) / 255
    solid = small[..., 3:] > 0.02
    colour = np.where(solid, small[..., :3] / np.maximum(small[..., 3:], 0.02), np.asarray(hexc("6F8A3C" if kind == "bamboo" else "48663A")))      # no dark fringe
    return np.concatenate([np.clip(colour, 0, 1), small[..., 3:]], 2)[::-1]


def strip(n, stops):
    """A palette picture: u picks the colour (used for things whose hue is chosen per piece)."""
    x = np.linspace(0, 1, n)
    out = np.stack([np.interp(x, [a for a, _ in stops], [hexc(c)[i] for _, c in stops]) for i in range(3)], 1)
    return np.repeat(out[None], n, 0)


def recipes():
    return {
        "bamboo_leaf": lambda rng: leaf_card("bamboo", rng),
        "pine_leaf": lambda rng: leaf_card("pine", rng),
        "leaf": lambda rng: strip(64, [(0.0, "8E2A1E"), (0.3, "B8452A"), (0.6, "CF7A2E"), (0.8, "D3A23C"), (0.92, "5C7A3A"), (1.0, "36553A")]),
        "lily": lambda rng: strip(64, [(0.0, "F0DDE0"), (0.2, "E9B9C4"), (0.3, "7E9A4A"), (0.5, "5E8442"), (1.0, "46703C")]),
        "floor": lambda rng: floor_boards(2048, 18, "8E6843", rng),
        "emblem": lambda rng: emblem(2048, rng),
        "deck": lambda rng: floor_boards(1024, 9, "744E31", rng, 1),
        "plaster": lambda rng: plaster(1024, rng),
        "granite": lambda rng: granite(512, rng),
        "statue": lambda rng: granite(512, rng, "77766F", 0.07),
        "straw": lambda rng: straw(256, rng),
        "bamboo": lambda rng: bamboo(256, rng),
        "moss2": lambda rng: moss(512, rng),
        "forest": lambda rng: forest(1024, rng),
        "silk": lambda rng: v2.plaster(256, "B9A98A", rng, 0.05),
        "gilt": lambda rng: np.clip(np.asarray(hexc("C49A4C"))[None, None] * (1 + 0.08 * soft(256, 6, 6, rng) + 0.05 * soft(256, 50, 50, rng))[..., None], 0, 1),
        "ink_reeds": lambda rng: ink_bamboo("reeds", rng),
        "ink_bamboo": lambda rng: ink_bamboo("bamboo", rng),
        "mural_west": lambda rng: mural("west", rng),
        "mural_east": lambda rng: mural("east", rng),
    }


def save(name):
    arr = recipes()[name](np.random.default_rng(sum(map(ord, name)) + 3))
    Image.fromarray((arr[::-1] * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT, "dojo_%s.png" % name))        # row 0 is the bottom


def sheet(names):
    out = Image.new("RGB", (4 * 480, ((len(names) + 3) // 4) * 260), (30, 30, 34))
    for i, name in enumerate(names):
        img = Image.open(os.path.join(OUT, "dojo_%s.png" % name)).convert("RGB")
        if img.width == img.height:
            small = img.resize((236, 236), Image.LANCZOS)
            for k in range(2):
                out.paste(small, (i % 4 * 480 + k * 236, i // 4 * 260))
        else:
            out.paste(img.resize((472, 236), Image.LANCZOS), (i % 4 * 480, i // 4 * 260))
    out.save(os.path.join(ROOT, "build", "grand_dojo_rework", "textures_v3_sheet.png"))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    everything = list(recipes())
    with ProcessPoolExecutor(4) as pool:
        list(pool.map(save, sys.argv[1:] or everything))
    sheet(everything)
    print("DOJO_V3_TEXTURES", len(sys.argv[1:] or everything))
