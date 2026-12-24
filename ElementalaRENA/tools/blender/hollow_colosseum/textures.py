"""Hollow Colosseum textures: quiet painted stone. The joints of walls and benches are modelled, so their
tiles carry only the grain: broad flat facets, chisel strokes, pits and a few cracks. The fighting floor is
one painted map of all its stones (floor_plan.json from art.py): worn edges, chips, sand in the joints and
the carved ring with the four elements.

Run after art.py (system Python with numpy + Pillow, from the project folder):
  python tools/blender/hollow_colosseum/textures.py
Writes assets/materials/textures/hollow_colosseum/colosseum_<name>.png and a 3x3 seam sheet in
build/stone_arena/rework/textures/.
"""

import json
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, os.path.dirname(HERE))
import painted_textures as paint  # noqa: E402

OUT = os.path.join(ROOT, "assets", "materials", "textures", "hollow_colosseum")
SHEETS = os.path.join(ROOT, "build", "stone_arena", "rework", "textures")

# (base, light, dark)
FLOOR = ((0.585, 0.575, 0.545), (0.68, 0.665, 0.625), (0.47, 0.465, 0.455))
SANDSTONE = ((0.72, 0.625, 0.485), (0.86, 0.77, 0.61), (0.53, 0.44, 0.345))
SLATE = ((0.36, 0.385, 0.365), (0.50, 0.53, 0.49), (0.245, 0.265, 0.26))
ROCK = ((0.60, 0.42, 0.33), (0.78, 0.58, 0.44), (0.40, 0.27, 0.25))
SAND = np.array((0.620, 0.555, 0.440), np.float32)
MOSS = np.array((0.400, 0.440, 0.280), np.float32)
BRONZE = ((0.52, 0.35, 0.18), (0.80, 0.58, 0.30), (0.30, 0.20, 0.13))


def strokes(out, n, rng, count, length, slant, tones, strength):
    """Short chisel marks: a dark groove with a lit lip, all leaning about the same way. Wraps round."""
    for _ in range(count):
        x, y = rng.uniform(0, n, 2)
        a = slant + rng.normal(0, 0.22)
        for t in np.arange(0, rng.uniform(0.5, 1.4) * length):
            fade = math.sin(math.pi * min(1.0, t / length)) * strength
            col, row = int(x + math.cos(a) * t) % n, int(y + math.sin(a) * t) % n
            out[row, col] = out[row, col] * (1 - fade) + np.asarray(tones[2]) * fade
            lip = (row - 2) % n
            out[lip, col] = out[lip, col] * (1 - fade * 0.7) + np.asarray(tones[1]) * fade * 0.7


def stone(n, tones, rng, cells=(5, 4), facet=0.05, small=0.035, marks=260, slant=1.1, strength=0.4, cracks=0.35):
    broad, edge = paint.voronoi(n, cells[0], cells[1], rng, aspect=0.8)
    fine, fine_edge = paint.voronoi(n, cells[0] * 4, cells[1] * 4, rng)
    out = np.asarray(tones[0])[None, None, :] * (1 + facet * broad + small * fine)[..., None]
    out = paint._mix(out, tones[1], np.clip(broad, 0, 1) * 0.22)
    strokes(out, n, rng, marks, n * 0.045, slant, tones, strength)
    line = (edge < 1.6) & (np.abs(broad) > 1 - cracks)
    lip = (np.roll(edge, -3, 0) < 1.6) & (np.abs(broad) > 1 - cracks) & ~line
    out[lip] = paint._mix(out[lip], tones[1], np.full(lip.sum(), 0.5))
    out[line] = paint._mix(out[line], tones[2], np.full(line.sum(), 0.7))
    pits = (fine_edge < 1.2) & (fine > 0.86)
    out[pits] = paint._mix(out[pits], tones[2], np.full(pits.sum(), 0.4))
    return np.clip(out, 0, 1)


def beds(n, tones, rng):
    """Living rock: wavy level beds of uneven thickness, broken by a few upright joints."""
    broad, _ = paint.voronoi(n, 3, 5, rng, aspect=0.6)
    fine, _ = paint.voronoi(n, 9, 22, rng, aspect=0.45)
    ys, xs = np.mgrid[0:n, 0:n] / n
    level = ys + 0.012 * np.sin(math.tau * (xs * 2 + 0.2)) + 0.007 * np.sin(math.tau * (xs * 5 + ys * 1)) + 0.010 * broad
    cuts = np.sort(rng.random(26))
    index = np.searchsorted(cuts, level % 1.0)
    tone = rng.uniform(-1, 1, 27)
    tone[26] = tone[0]
    out = np.asarray(tones[0])[None, None, :] * (1 + 0.085 * tone[index] + 0.045 * fine + 0.03 * broad)[..., None]
    low = np.concatenate(([cuts[-1] - 1], cuts))[index]
    into = (level % 1.0 - low) * n
    out = paint._mix(out, tones[2], np.where(into < 2.5, 0.45, 0.0))
    out = paint._mix(out, tones[1], np.where((into >= 2.5) & (into < 6), 0.30, 0.0))
    strokes(out, n, rng, 160, n * 0.05, 0.0, tones, 0.25)
    return np.clip(out, 0, 1)


# ------------------------------------------------------------------ the fighting floor

SIZE, HALF = 4096, 22.0
PX = SIZE / (2 * HALF)                                           # pixels per metre


def clouds(n, cells, rng, octaves=3):
    """Smooth random field 0..1, n x n."""
    out = np.zeros((n, n), np.float32)
    for o in range(octaves):
        c = cells * 2 ** o
        grid = Image.fromarray(rng.random((c + 3, c + 3)).astype(np.float32))
        out += np.asarray(grid.resize((n, n), Image.BICUBIC)) * 0.5 ** o
    out -= out.min()
    return out / out.max()


def polygon_mask(size, polygons, scale):
    """Antialiased mask (0..1) of polygons given in pixels."""
    img = Image.new("L", (size * scale, size * scale), 0)
    draw = ImageDraw.Draw(img)
    for p, fill in polygons:
        draw.polygon([(x * scale, y * scale) for x, y in p], fill=fill)
    return np.asarray(img.resize((size, size), Image.LANCZOS), np.float32) / 255


def glyphs():
    """The four signs in a -1..1 square, y down."""
    wave = lambda y: [[(-0.8, y), (-0.42, y - 0.34), (0.0, y), (0.42, y - 0.34), (0.8, y), (0.8, y + 0.2), (0.42, y - 0.12), (0.0, y + 0.2), (-0.42, y - 0.12), (-0.8, y + 0.2)]]
    return {"Fire": [[(0.05, -0.85), (0.62, 0.1), (0.45, 0.62), (0.0, 0.8), (-0.45, 0.62), (-0.62, 0.1), (-0.3, -0.25), (-0.18, 0.02)]],
            "Water": wave(-0.42) + wave(0.1) + wave(0.62),
            "Earth": [[(-0.82, 0.62), (0.0, -0.78), (0.82, 0.62), (0.42, 0.62), (0.0, -0.1), (-0.42, 0.62)], [(-0.24, 0.62), (0.0, 0.2), (0.24, 0.62)]],
            "Air": [[(-0.8, y), (0.42 + 0.14 * i, y), (0.72 - 0.05 * i, y - 0.3), (0.86 - 0.05 * i, y - 0.2), (0.6 + 0.12 * i, y + 0.18), (-0.62, y + 0.18)] for i, y in enumerate((-0.42, 0.05, 0.52))]}


def carving():
    """What is cut into the stone (1 = cut): a ring of peaks round the middle and a medallion towards each giant."""
    mid = SIZE / 2
    P = []

    def ring(cx, cy, r0, r1, n=160):
        P.append(([(cx + math.cos(math.tau * i / n) * r1 * PX, cy + math.sin(math.tau * i / n) * r1 * PX) for i in range(n)], 255))
        P.append(([(cx + math.cos(math.tau * i / n) * r0 * PX, cy + math.sin(math.tau * i / n) * r0 * PX) for i in range(n)], 0))

    ring(mid, mid, 9.02, 9.12)
    ring(mid, mid, 8.80, 8.86)
    ring(mid, mid, 7.42, 7.52)
    for i in range(48):                                          # peaks standing on the inner line, tips outwards
        a = math.tau * (i + 0.5) / 48
        at = lambda r, d: (mid + math.cos(a + d) * r * PX, mid + math.sin(a + d) * r * PX)
        P.append(([at(7.72, -0.050), at(7.72, 0.050), at(8.58, 0.0)], 255))
        P.append(([at(7.80, -0.026), at(7.80, 0.026), at(8.24, 0.0)], 0))
    for (sx, sz), name in (((1, 1), "Fire"), ((-1, 1), "Water"), ((-1, -1), "Earth"), ((1, -1), "Air")):
        cx, cy = mid + sx * 7.62 * PX, mid + sz * 7.62 * PX
        P.append(([(cx + math.cos(math.tau * i / 90) * 1.62 * PX, cy + math.sin(math.tau * i / 90) * 1.62 * PX) for i in range(90)], 0))
        ring(cx, cy, 1.44, 1.52, 90)
        ring(cx, cy, 1.24, 1.28, 90)
        for poly in glyphs()[name]:
            P.append(([(cx + x * 0.98 * PX, cy + y * 0.98 * PX) for x, y in poly], 255))
        for d in (-0.16, 0.16):                                  # a pair of lines on towards the giant
            ux, uz = sx / math.sqrt(2), sz / math.sqrt(2)
            for r0, r1 in ((12.45, 18.4),):
                P.append(([(mid + (ux * r - uz * (d + w)) * PX, mid + (uz * r + ux * (d + w)) * PX) for r, w in ((r0, -0.03), (r1, -0.03), (r1, 0.03), (r0, 0.03))], 255))
    return polygon_mask(SIZE, P, 2)


def floor_map(rng):
    with open(os.path.join(HERE, "floor_plan.json")) as f:
        plan = json.load(f)
    out = np.empty((SIZE, SIZE, 3), np.float32)
    out[:] = np.asarray(SLATE[2], np.float32) * 0.62             # the joints
    vor = [np.tile(v.astype(np.float32), (2, 2)) for v in paint.voronoi(SIZE // 2, 12, 12, rng)]
    small = np.tile(paint.voronoi(SIZE // 2, 52, 52, rng)[0].astype(np.float32), (2, 2))
    fray, drift, blotch = clouds(SIZE, 260, rng, 2), clouds(SIZE, 26, rng), clouds(SIZE, 7, rng)
    open_joint = np.ones((SIZE, SIZE), np.float32)               # 1 in a joint, falling to 0 inside the stones
    light = np.array((-0.6, -0.8))
    for stone_ in plan:
        p = (np.array(stone_["points"]) + HALF) * PX
        lo, hi = np.maximum(np.floor(p.min(0)).astype(int) - 2, 0), np.minimum(np.ceil(p.max(0)).astype(int) + 3, SIZE)
        if (hi <= lo).any():
            continue
        box = (slice(lo[1], hi[1]), slice(lo[0], hi[0]))
        ys, xs = np.mgrid[box].astype(np.float32) + 0.5
        centre = p.mean(0)
        d = np.full(xs.shape, 1e6, np.float32)
        lit = np.zeros(xs.shape, np.float32)
        lines = []
        for a, b in zip(p, np.roll(p, -1, 0)):
            n = np.array((b[1] - a[1], a[0] - b[0]))
            length = np.hypot(*n)
            if length < 1:
                continue
            n = n / length * (1 if np.dot(a - centre, n) > 0 else -1)
            lines.append((a, b, n))
            e = (a[0] - xs) * n[0] + (a[1] - ys) * n[1]
            closer = e < d
            d[closer], lit[closer] = e[closer], np.dot(n, light)
        inside_ = d > 0
        f = fray[box]
        edge = d - (f - 0.35) * 5.0
        tones = [np.asarray(t, np.float32) for t in (SLATE if stone_["slate"] else FLOOR)]
        tint = rng.uniform(-0.012, 0.012)
        tone = 1 + (stone_["tone"] - 0.5) * (0.42 if stone_["slate"] else 0.46) + 0.035 * vor[0][box] + 0.022 * small[box] + 0.05 * (blotch[box] - 0.5)
        c = tones[0] * np.array((1 + tint, 1, 1 - tint), np.float32) * tone[..., None]

        def blend(to, amount):
            np.copyto(c, c + (np.asarray(to, np.float32) - c) * amount[..., None])

        blend(tones[1], np.clip(1 - edge / 26, 0, 1) ** 2 * 0.28 * (0.4 + f))                    # rubbed pale towards the edges
        for _ in range(rng.poisson(1.7)):                                                       # knocked-off corners and edges
            if rng.random() < 0.6:
                at = p[rng.integers(len(p))]
                n = at - centre
            else:
                a, b, n = lines[rng.integers(len(lines))]
                at = a + (b - a) * rng.uniform(0.2, 0.8)
                turn = rng.uniform(-0.35, 0.35)
                n = np.array((n[0] * math.cos(turn) - n[1] * math.sin(turn), n[0] * math.sin(turn) + n[1] * math.cos(turn)))
            n = n / (np.hypot(*n) + 1e-6)
            deep = rng.uniform(5, 17)
            wide = deep * rng.uniform(1.2, 2.6)
            across = np.abs((xs - at[0]) * -n[1] + (ys - at[1]) * n[0])
            cut = (xs - at[0]) * n[0] + (ys - at[1]) * n[1] + deep * (1 - across / wide) + (f - 0.5) * 7
            cut[across > wide * 1.3] = -9
            blend(tones[2] * 0.9, np.clip(cut / 1.5, 0, 1) * 0.72)
            blend(tones[1], np.where((cut > -3) & (cut < 0), 0.45, 0.0).astype(np.float32))
        if rng.random() < 0.26 and min(hi - lo) > 90:                                            # a crack from edge to edge
            i, j = rng.choice(len(lines), 2, replace=False)
            q = [lines[i][0] + (lines[i][1] - lines[i][0]) * rng.uniform(0.2, 0.8), None, None, lines[j][0] + (lines[j][1] - lines[j][0]) * rng.uniform(0.2, 0.8)]
            for m, t in ((1, 0.36), (2, 0.7)):
                q[m] = q[0] + (q[3] - q[0]) * t + rng.normal(0, 0.07, 2) * np.hypot(*(q[3] - q[0]))
            near = np.min([paint.seg_dist(xs, ys, a, b) for a, b in zip(q, q[1:])], 0) + (f - 0.4) * 2.5
            under = np.min([paint.seg_dist(xs - 1.6, ys - 2.2, a, b) for a, b in zip(q, q[1:])], 0) + (f - 0.4) * 2.5
            blend(tones[1], np.clip(2.0 - under, 0, 1) * 0.4)
            blend(tones[2] * 0.6, np.clip(2.1 - near, 0, 1) * 0.9)
        rim = np.clip(1 - np.abs(edge - 4.2) / 2.6, 0, 1)
        blend(tones[1] * 1.04, rim * np.clip(lit, 0, 1) * 0.75)
        blend(tones[2], rim * np.clip(-lit, 0, 1) * 0.55)
        solid = np.clip(edge - 1.4, 0, 1) * inside_
        out[box][inside_] = np.asarray(SLATE[2], np.float32) * 0.62
        out[box] += (c - out[box]) * solid[..., None]
        open_joint[box] = np.where(inside_, np.clip(1 - edge / 7, 0, 1), open_joint[box])
    # Carving: cut faces a little darker, one lip in shade and one in light; worn away where the drift noise is high.
    mask = carving() * np.clip(1.35 - 0.9 * drift, 0.25, 1)
    dark, bright = np.asarray(FLOOR[2], np.float32), np.asarray(FLOOR[1], np.float32)
    out += (dark - out) * (mask * 0.5)[..., None]
    out += (dark * 0.8 - out) * (np.clip(mask - np.roll(mask, (3, 2), (0, 1)), 0, 1) * 0.6)[..., None]
    out += (bright * 1.05 - out) * (np.clip(np.roll(mask, (3, 2), (0, 1)) - mask, 0, 1) * 0.6)[..., None]
    # Sand: in the joints, blown up against the kerb, thin elsewhere. Moss in the joints where the light falls.
    ys, xs = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    x, z = np.abs((xs + 0.5) / PX - HALF), np.abs((ys + 0.5) / PX - HALF)
    del xs, ys
    apothem = np.maximum(np.maximum(x, z), (x + z) * 0.70711)
    away = np.hypot(x, z)
    outer = np.clip((apothem - 13.5) / 8.0, 0, 1)
    sand = np.clip(open_joint * (0.05 + 1.15 * drift) + outer * (drift * 1.5 - 0.72) + (fray - 0.5) * 0.35 - 0.36, 0, 1)
    sand = np.clip(sand * 2.2, 0, 1) * 0.62
    out += (SAND * (0.94 + 0.12 * fray[..., None]) - out) * sand[..., None]
    moss = open_joint * np.clip((blotch - 0.44) * 5, 0, 1) * np.clip((15.0 - away) / 5, 0, 1) * np.clip((away - 4.5) / 2, 0, 1)
    out += (MOSS * (0.85 + 0.3 * fray[..., None]) - out) * (moss * 0.5)[..., None]
    return np.clip(out, 0, 1)


def main():
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(SHEETS, exist_ok=True)
    rng = np.random.default_rng(12)
    tiles = {
        "grain": stone(1024, ((0.5,) * 3, (0.60,) * 3, (0.38,) * 3), rng, cells=(9, 8), facet=0.05, small=0.05, marks=420, slant=0.7, strength=0.4, cracks=0.0),      # close-up grain over the floor map
        "sandstone": stone(1024, SANDSTONE, rng, facet=0.05, small=0.03, marks=330, slant=1.05, strength=0.38, cracks=0.10),
        "slate": stone(1024, SLATE, rng, cells=(6, 6), facet=0.10, small=0.05, marks=120, slant=0.5, strength=0.4, cracks=0.16),
        "rock": beds(1024, ROCK, rng),
        "bronze": stone(512, BRONZE, rng, cells=(5, 5), facet=0.12, small=0.06, marks=110, slant=0.2, strength=0.3, cracks=0.0),
    }
    Image.fromarray((floor_map(np.random.default_rng(5)) * 255).astype(np.uint8)).save(os.path.join(OUT, "colosseum_floor.png"))
    row = []
    for name, arr in tiles.items():
        img = Image.fromarray((arr[::-1] * 255).astype(np.uint8))
        img.save(os.path.join(OUT, "colosseum_%s.png" % name))
        row.append(np.tile(np.asarray(img.resize((200, 200), Image.LANCZOS)), (3, 3, 1)))
    Image.fromarray(np.concatenate(row, 1)).save(os.path.join(SHEETS, "tiling_3x3.png"))
    print("TEXTURES", ", ".join(tiles))


if __name__ == "__main__":
    main()
