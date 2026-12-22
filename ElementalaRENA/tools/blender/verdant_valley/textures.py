"""Verdant Valley textures: painted tileables (shared painter painted_textures.py) and leaf cut-outs.

Run (system Python with numpy + Pillow, from the project folder):
  python tools/blender/verdant_valley/textures.py
Writes assets/materials/textures/verdant_valley/verdant_<name>.png and a 3x3 seam sheet in
build/verdant_valley/textures/.
"""

import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, os.path.dirname(HERE))
import painted_textures as paint  # noqa: E402

OUT = os.path.join(ROOT, "assets", "materials", "textures", "verdant_valley")
SHEETS = os.path.join(ROOT, "build", "verdant_valley", "textures")

# (base, light rim, shadow rim, gap)
ROCK = ((0.56, 0.53, 0.47), (0.80, 0.75, 0.64), (0.37, 0.36, 0.37), (0.27, 0.26, 0.28))
BARK = ((0.50, 0.38, 0.27), (0.70, 0.55, 0.38), (0.36, 0.26, 0.20), (0.27, 0.19, 0.16))
MEADOW = ((0.40, 0.57, 0.20), (0.56, 0.71, 0.27), (0.29, 0.45, 0.16), (0.2, 0.3, 0.1))
PATH = ((0.60, 0.48, 0.33), (0.76, 0.63, 0.44), (0.44, 0.34, 0.24), (0.36, 0.27, 0.2))
PEBBLE = ((0.52, 0.51, 0.49), (0.76, 0.73, 0.66), (0.33, 0.33, 0.36), (0.24, 0.22, 0.2))


def cliff_rock(n, rng):
    """Broad brushed planes with level strata; quiet, because the cliff's own facets do the work."""
    broad, edge = paint.voronoi(n, 5, 3, rng, aspect=0.45)
    small, _ = paint.voronoi(n, 16, 9, rng, aspect=0.5)
    ys = np.arange(n)[:, None] / n
    xs = np.arange(n)[None, :] / n
    wave = ys + 0.012 * np.sin(xs * math.tau * 2) + 0.006 * np.sin(xs * math.tau * 5)
    strata = sum(a * np.sin(wave * math.tau * k + p) for a, k, p in ((0.5, 5, 0.0), (0.3, 11, 1.0), (0.2, 19, 2.0)))
    out = np.asarray(ROCK[0])[None, None, :] * (1 + 0.045 * broad + 0.04 * small + 0.04 * strata)[..., None]
    warm = np.clip(broad, 0, 1) * 0.2
    out = paint._mix(out, ROCK[1], warm * 0.5)
    line = (edge < 1.8) & (broad > -0.2)
    lip = (np.roll(edge, -3, 0) < 1.8) & ~line
    out[lip] = paint._mix(out[lip], ROCK[1], np.full(lip.sum(), 0.45))
    out[line] = paint._mix(out[line], ROCK[3], np.full(line.sum(), 0.55))
    return np.clip(out, 0, 1)


def bark(n, rng):
    """Long interlocking plates running up the limb, deep grooves between them."""
    val, edge = paint.voronoi(n, 13, 5, rng, aspect=0.32)
    ys, xs = np.mgrid[0:n, 0:n]
    bend = (10 * np.sin(ys / n * math.tau * 2) + 5 * np.sin(ys / n * math.tau * 5 + 1)).astype(int)
    val, edge = val[ys, (xs + bend) % n], edge[ys, (xs + bend) % n]
    d = edge * 0.5 - 4.0
    gx, gy = paint._rolled_gradient(d)
    lit = -(gx * paint.LIGHT[0] + gy * paint.LIGHT[1])
    out = paint.shade(d, lit, paint.faces(BARK[0], n, rng, (24, 7), 0.09, val * 0.1), BARK, 9)
    for _ in range(70):                                          # grain strokes along the limb
        x, y0, length = rng.uniform(0, n), rng.uniform(0, n), rng.uniform(n * 0.08, n * 0.25)
        tone = BARK[2] if rng.random() < 0.6 else BARK[1]
        for t in np.arange(0, length):
            row = int(y0 + t) % n
            col = int(x + 4 * math.sin(t / 40.0)) % n
            if d[row, col] > 8:
                out[row, [col, (col + 1) % n]] = paint._mix(out[row, [col, (col + 1) % n]], tone, np.full(2, 0.45))
    return np.clip(out, 0, 1)


# ------------------------------------------------------------------ cut-outs (drawn at 2x, then reduced)

def _leaf(draw, x, y, angle, length, width, colour, lobes=0):
    """One painted leaf from its stalk: two half tones and a pale midrib."""
    ca, sa = math.cos(angle), math.sin(angle)

    def at(u, v):
        return (x + ca * u - sa * v, y + sa * u + ca * v)

    halves = []
    for side in (1, -1):
        pts = [at(0, 0)]
        for i in range(1, 15):
            t = i / 14
            w = width * math.sin(math.pi * t ** 0.8) ** 0.85
            if lobes:
                w *= 0.8 + 0.22 * abs(math.sin(t * math.pi * lobes))
            pts.append(at(length * t, side * w))
        halves.append(pts)
    # the half facing up the image is the lit one
    lit = 0 if ca < 0 else 1
    for i, pts in enumerate(halves):
        k = 1.14 if i == lit else 0.9
        draw.polygon(pts, fill=tuple(int(min(255, c * k)) for c in colour) + (255,))
    rib = tuple(int(min(255, c * 1.35 + 8)) for c in colour) + (255,)
    draw.line([at(0, 0), at(length * 0.86, 0)], fill=rib, width=max(2, int(width * 0.09)))


def _finish(img, size, fallback):
    img = img.resize(size, Image.LANCZOS)
    arr = np.asarray(img).astype(np.float32)
    clear = arr[..., 3:] / 255.0
    arr[..., :3] = arr[..., :3] * np.minimum(1, clear * 4) + np.asarray(fallback) * (1 - np.minimum(1, clear * 4))
    return Image.fromarray(arr.astype(np.uint8), "RGBA")


def _mixc(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def leaf_cluster(rng, dark=(70, 108, 40), light=(146, 186, 66)):
    s = 2048
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    # Small twigs scattered over a ragged disc, all leaves roughly drooping one way: no star shape.
    spots = []
    for i in range(210):
        r = math.sqrt((i + 0.5) / 210) * s * 0.40
        a = i * 2.399963 + rng.uniform(-0.3, 0.3)
        r *= 1 + 0.12 * math.sin(a * 5 + 1) + 0.08 * math.sin(a * 9)
        spots.append((s / 2 + math.cos(a) * r, s / 2 + math.sin(a) * r, r / (s * 0.40)))
    rng.shuffle(spots)
    for i, (x, y, edge) in enumerate(spots):
        t = i / len(spots)                                       # later leaves lie on top and are lighter
        outward = math.atan2(y - s / 2, x - s / 2)
        a = outward if edge > 0.8 else math.pi / 2 + rng.uniform(-1.3, 1.3)
        a += rng.uniform(-0.5, 0.5)
        length = s * rng.uniform(0.085, 0.125)
        tone = min(1, max(0, 0.75 * t + 0.35 * (1 - y / s) + rng.uniform(-0.15, 0.15)))
        _leaf(draw, x - math.cos(a) * length / 2, y - math.sin(a) * length / 2, a, length, length * 0.3, _mixc(dark, light, tone), lobes=3)
    return _finish(img, (1024, 1024), dark)


def fern(rng):
    w, h = 1024, 2048
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    dark, light = (58, 104, 40), (128, 176, 62)
    for i in range(24):
        t = i / 23
        y = h * (0.97 - 0.9 * t)
        size = w * 0.46 * math.sin(math.pi * (0.16 + 0.8 * t)) ** 0.9
        for side in (0, math.pi):
            a = -0.42 if side == 0 else math.pi + 0.42
            _leaf(draw, w / 2, y, a + rng.uniform(-0.06, 0.06), max(size, 50), max(size, 50) * 0.1 + 8, _mixc(dark, light, t * 0.8 + rng.uniform(0, 0.2)), lobes=5)
    draw.line([(w / 2, h), (w / 2, h * 0.05)], fill=(156, 178, 88, 255), width=12)
    return _finish(img, (512, 1024), dark)


def ivy(rng):
    w, h = 1024, 2048
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    dark, light = (50, 92, 44), (108, 156, 62)
    for strand in range(4):
        x0 = w * (0.2 + 0.2 * strand)
        reach = h * rng.uniform(0.62, 0.97)
        pts = [(x0 + 40 * math.sin(t * 7 + strand * 2), t * reach) for t in np.linspace(0, 1, 30)]
        draw.line(pts, fill=(92, 80, 54, 255), width=9)
        for i, (x, y) in enumerate(pts):
            size = 135 * (1.0 - 0.45 * y / reach) * rng.uniform(0.8, 1.15)
            a = math.pi / 2 + (0.95 if i % 2 else -0.95) + rng.uniform(-0.35, 0.35)
            _leaf(draw, x, y, a, size, size * 0.42, _mixc(dark, light, rng.uniform(0.1, 1.0)), lobes=2)
    return _finish(img, (512, 1024), dark)


def noise_map(n, rng):
    """Data texture for the shaders: r = water web (cell edges), g = soft clouds, b = fine speckle."""
    def soft(cells):
        grid = rng.random((cells, cells))
        at = np.arange(n) / n * cells
        i = at.astype(int)
        f = (at - i) ** 2 * (3 - 2 * (at - i))
        a = grid[i % cells] * (1 - f[:, None]) + grid[(i + 1) % cells] * f[:, None]
        return a[:, i % cells] * (1 - f) + a[:, (i + 1) % cells] * f

    ys, xs = np.mgrid[0:n, 0:n]
    _, edge = paint.voronoi(n, 7, 7, rng)
    bend = (8 * np.sin(ys / n * math.tau * 3)).astype(int)
    edge = edge[ys, (xs + bend) % n]
    web = np.clip(1 - edge / (n * 0.03), 0, 1)
    clouds = sum(soft(4 * 2 ** o) * 0.55 ** o for o in range(5))
    clouds = (clouds - clouds.min()) / (clouds.max() - clouds.min())
    speck = sum(soft(24 * 2 ** o) * 0.6 ** o for o in range(3))
    speck = (speck - speck.min()) / (speck.max() - speck.min())
    return np.stack([web, clouds, speck], -1)


def main():
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(SHEETS, exist_ok=True)
    rng = np.random.default_rng(20)
    paint.ROCK = PEBBLE                                         # the shared path painter tints its pebbles with ROCK
    tiles = {
        "rock": cliff_rock(1024, rng),
        "bark": bark(1024, rng),
        "meadow": paint.grass(1024, MEADOW, rng, tufts=170),
        "path": paint.dirt(1024, PATH, rng, pebbles=45),
        "pebbles": paint.cobbles(1024, PEBBLE, rng, cells=11, gap=6, rim=6, fill=(0.4, 0.36, 0.29)),
    }
    cards = {"leaves": leaf_cluster(rng), "fern": fern(rng), "ivy": ivy(rng), "blossom": leaf_cluster(rng, (206, 128, 142), (250, 214, 212))}
    Image.fromarray((noise_map(512, rng) * 255).astype(np.uint8)).save(os.path.join(OUT, "verdant_noise.png"))
    row = []
    for name, arr in tiles.items():
        img = Image.fromarray((arr[::-1] * 255).astype(np.uint8))
        img.save(os.path.join(OUT, "verdant_%s.png" % name))
        small = np.asarray(img.resize((170, 170), Image.LANCZOS))
        row.append(np.tile(small, (3, 3, 1)))
    Image.fromarray(np.concatenate(row, 1)).save(os.path.join(SHEETS, "tiling_3x3.png"))
    sheet = Image.new("RGB", (2150, 620), (150, 170, 190))
    x = 10
    for name, img in cards.items():
        img.save(os.path.join(OUT, "verdant_%s.png" % name))
        thumb = img.resize((int(600 * img.width / img.height), 600), Image.LANCZOS)
        sheet.paste(thumb, (x, 10), thumb)
        x += thumb.width + 20
    sheet.save(os.path.join(SHEETS, "cutouts.png"))
    print("TEXTURES", ", ".join(list(tiles) + list(cards)))


if __name__ == "__main__":
    main()
