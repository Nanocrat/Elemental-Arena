"""Frostbound Harbour textures: painted tileables made with the shared painter (painted_textures.py).

Run (system Python with numpy + Pillow, from the project folder):
  python tools/blender/frostbound_harbour/textures.py
Writes assets/materials/textures/frostbound_harbour/frostbound_<name>.png and a 3x3 seam sheet in
build/frostbound_harbour/textures/. Two are masks, not colours: frostbound_ice.png keeps its white cracks in alpha
(0 = crack), and frostbound_deep.png is what lies inside the ice (r = bubbles, g = deep cracks, b = cloudiness).
The shaders' noise map is the valley's (verdant_noise.png).
"""

import math
import os
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, os.path.dirname(HERE))
import painted_textures as paint  # noqa: E402

OUT = os.path.join(ROOT, "assets", "materials", "textures", "frostbound_harbour")
SHEETS = os.path.join(ROOT, "build", "frostbound_harbour", "textures")

# (base, light rim, shadow rim, gap), sRGB. Bases are the brief's palette.
ICE = ((0.298, 0.384, 0.427), (0.40, 0.49, 0.53), (0.23, 0.30, 0.35), (0.16, 0.22, 0.27))
CLIFF = ((0.455, 0.530, 0.600), (0.62, 0.69, 0.74), (0.33, 0.41, 0.50), (0.25, 0.33, 0.43))
SNOW = ((0.706, 0.722, 0.776), (0.80, 0.81, 0.85), (0.60, 0.62, 0.70), (0.52, 0.55, 0.65))
OAK = ((0.330, 0.225, 0.170), (0.50, 0.37, 0.29), (0.20, 0.13, 0.105), (0.085, 0.06, 0.06))
STONE = ((0.375, 0.375, 0.425), (0.53, 0.53, 0.57), (0.25, 0.25, 0.31), (0.16, 0.16, 0.21))
IRON = ((0.245, 0.265, 0.300), (0.44, 0.46, 0.50), (0.14, 0.15, 0.18), (0.08, 0.09, 0.11))


def cracks(n, rng, cells, share, width):
    """Wandering crack lines between big panes, only along some of them: 1 on the line, fading over `width` px."""
    keep, edge = paint.voronoi(n, cells, cells, rng)
    ys, xs = np.mgrid[0:n, 0:n] / n
    wander = 6 * np.sin(math.tau * (3 * xs + 2 * ys)) + 4 * np.sin(math.tau * (5 * ys - 4 * xs) + 1.3)
    rows = (np.arange(n)[:, None] + np.round(wander).astype(int)) % n
    cols = (np.arange(n)[None, :] + np.round(np.roll(wander, n // 3, 0)).astype(int)) % n
    edge, keep = edge[rows, cols], keep[rows, cols]
    return np.clip(1 - edge / width, 0, 1) * (keep > 1 - 2 * share)


def ice(n, rng):
    """Thick harbour ice: broad quiet panes, scoured patches, a few long cracks. Returns colour and crack mask."""
    broad, _ = paint.voronoi(n, 4, 4, rng)
    small, _ = paint.voronoi(n, 13, 13, rng)
    out = np.asarray(ICE[0])[None, None, :] * (1 + 0.05 * broad + 0.028 * small)[..., None]
    for _ in range(46):                                           # scour marks: short straight strokes
        cx, cy, angle, length = rng.uniform(0, n), rng.uniform(0, n), rng.uniform(0.2, 0.9), rng.uniform(20, 60)
        c, s = math.cos(angle), math.sin(angle)
        paint._stamp(out, lambda x, y, c=c, s=s, q=length: (np.abs(x * c + y * s) < q) & (np.abs(y * c - x * s) < 0.9), cx, cy, 64,
                     lambda x, y: np.broadcast_to(np.asarray(ICE[1]) * 0.92, x.shape + (3,)))
    line = np.maximum(cracks(n, rng, 3, 0.55, 3.2), cracks(n, rng, 7, 0.16, 2.0) * 0.7)
    return np.clip(out, 0, 1), 1 - line


def deep(n, rng):
    """Inside the ice: strings of trapped bubbles, blurred cracks, milky clouds."""
    out = np.zeros((n, n, 3))
    for _ in range(34):
        cx, cy = rng.uniform(0, n, 2)
        for _ in range(rng.integers(4, 11)):
            size = rng.uniform(2.5, 11)
            x0, y0 = cx + rng.normal(0, 34), cy + rng.normal(0, 34)
            paint._stamp(out, lambda x, y, r=size: np.hypot(x, y) < r, x0, y0, 14,
                         lambda x, y, r=size: np.stack([np.where(np.hypot(x, y) > r - 2.2, 1.0, np.where((x < 0) & (y > 0), 0.75, 0.4))] + [np.zeros_like(x)] * 2, -1))
    soft = cracks(n, rng, 4, 0.6, 9.0)
    broad, _ = paint.voronoi(n, 5, 5, rng)
    small, _ = paint.voronoi(n, 15, 15, rng)
    out[..., 1] = soft
    out[..., 2] = np.clip(0.5 + 0.32 * broad + 0.18 * small, 0, 1)
    return out


def cliff(n, rng):
    """Glacier faces: tall flat facets crossed by slanting year bands."""
    broad, edge = paint.voronoi(n, 5, 4, rng, aspect=0.6)
    small, _ = paint.voronoi(n, 15, 9, rng, aspect=0.6)
    ys, xs = np.mgrid[0:n, 0:n] / n
    band = np.sin(math.tau * (ys * 4 + 0.16 * np.sin(math.tau * xs) + 0.05 * np.sin(math.tau * 3 * xs + 1)) + 0.7 * broad)
    out = np.asarray(CLIFF[0])[None, None, :] * (1 + 0.085 * broad + 0.05 * small)[..., None]
    out = paint._mix(out, CLIFF[2], np.clip(band - 0.78, 0, 1) * 2.0 * 0.45)
    out = paint._mix(out, CLIFF[1], np.clip(-band - 0.85, 0, 1) * 3.0 * 0.3)
    line = (edge < 1.8) & (broad > 0.1)
    lip = (np.roll(edge, -3, 0) < 1.8) & ~line & (broad > 0.1)
    out[lip] = paint._mix(out[lip], CLIFF[1], np.full(lip.sum(), 0.6))
    out[line] = paint._mix(out[line], CLIFF[3], np.full(line.sum(), 0.6))
    return np.clip(out, 0, 1)


def snow(n, rng):
    """Wind-packed snow in shade: soft patches and a few drift crests."""
    broad, _ = paint.voronoi(n, 4, 4, rng)
    small, _ = paint.voronoi(n, 10, 10, rng)
    ys, xs = np.mgrid[0:n, 0:n] / n
    wave = np.sin(math.tau * (ys * 7 + 0.3 * np.sin(math.tau * 2 * xs) + 0.12 * np.sin(math.tau * 5 * xs + 2)))
    out = np.asarray(SNOW[0])[None, None, :] * (1 + 0.03 * broad + 0.02 * small)[..., None]
    out = paint._mix(out, SNOW[1], np.clip(wave - 0.75, 0, 1) * 4 * (broad > 0) * 0.45)
    out = paint._mix(out, SNOW[2], np.clip(-wave - 0.75, 0, 1) * 4 * (broad > 0) * 0.35)
    return np.clip(out, 0, 1)


def main():
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(SHEETS, exist_ok=True)
    rng = np.random.default_rng(47)
    floor, lines = ice(1024, rng)
    tiles = {"ice": np.concatenate([floor, lines[..., None]], -1), "deep": deep(1024, rng), "cliff": cliff(1024, rng), "snow": snow(512, rng),
             "planks": paint.planks(1024, 6, OAK, rng, gap=7, rim=6, splits=4), "timber": paint.planks(512, 1, OAK, rng, gap=0, rim=5, splits=2),
             "stone": paint.blocks(1024, 6, (150, 300), STONE, rng, chamfer=16, rim=8, mortar=8, cells=(9, 9), facet=0.07, tile_var=0.08, cracks=0.25),
             "iron": paint.iron(512, IRON, rng)}
    row = []
    for name, arr in tiles.items():
        img = Image.fromarray((np.clip(arr, 0, 1)[::-1] * 255).astype(np.uint8))
        img.save(os.path.join(OUT, "frostbound_%s.png" % name))
        row.append(np.tile(np.asarray(img.convert("RGB").resize((200, 200), Image.LANCZOS)), (3, 3, 1)))
    Image.fromarray(np.concatenate([np.concatenate(row[:4], 1), np.concatenate(row[4:], 1)])).save(os.path.join(SHEETS, "tiling_3x3.png"))
    print("TEXTURES", ", ".join(tiles))


if __name__ == "__main__":
    main()
