"""Hollow Colosseum textures: quiet painted stone. The joints are modelled, so these carry only the grain:
broad flat facets, chisel strokes, pits and a few cracks.

Run (system Python with numpy + Pillow, from the project folder):
  python tools/blender/hollow_colosseum/textures.py
Writes assets/materials/textures/hollow_colosseum/colosseum_<name>.png and a 3x3 seam sheet in
build/stone_arena/rework/textures/.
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

OUT = os.path.join(ROOT, "assets", "materials", "textures", "hollow_colosseum")
SHEETS = os.path.join(ROOT, "build", "stone_arena", "rework", "textures")

# (base, light, dark)
FLOOR = ((0.585, 0.575, 0.545), (0.68, 0.665, 0.625), (0.47, 0.465, 0.455))
SANDSTONE = ((0.72, 0.625, 0.485), (0.86, 0.77, 0.61), (0.53, 0.44, 0.345))
SLATE = ((0.36, 0.385, 0.365), (0.50, 0.53, 0.49), (0.245, 0.265, 0.26))
ROCK = ((0.60, 0.40, 0.30), (0.78, 0.56, 0.40), (0.43, 0.27, 0.22))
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


def main():
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(SHEETS, exist_ok=True)
    rng = np.random.default_rng(12)
    tiles = {
        "floor": stone(1024, FLOOR, rng, facet=0.03, small=0.018, marks=90, slant=0.7, strength=0.22, cracks=0.2),
        "sandstone": stone(1024, SANDSTONE, rng, facet=0.05, small=0.03, marks=330, slant=1.05, strength=0.38, cracks=0.3),
        "slate": stone(1024, SLATE, rng, cells=(6, 6), facet=0.10, small=0.05, marks=120, slant=0.5, strength=0.4, cracks=0.6),
        "rock": stone(1024, ROCK, rng, cells=(3, 5), facet=0.06, small=0.02, marks=70, slant=1.5, strength=0.35, cracks=0.5),      # the shader lays the beds over it by height
        "bronze": stone(512, BRONZE, rng, cells=(5, 5), facet=0.12, small=0.06, marks=110, slant=0.2, strength=0.3, cracks=0.0),
    }
    row = []
    for name, arr in tiles.items():
        img = Image.fromarray((arr[::-1] * 255).astype(np.uint8))
        img.save(os.path.join(OUT, "colosseum_%s.png" % name))
        row.append(np.tile(np.asarray(img.resize((200, 200), Image.LANCZOS)), (3, 3, 1)))
    Image.fromarray(np.concatenate(row, 1)).save(os.path.join(SHEETS, "tiling_3x3.png"))
    print("TEXTURES", ", ".join(tiles))


if __name__ == "__main__":
    main()
