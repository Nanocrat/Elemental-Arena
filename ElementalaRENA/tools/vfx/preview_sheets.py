"""Composites paint sheets the way shaders/vfx/vfx_paint.gdshader does, over the arena floor colour.

  python tools/vfx/preview_sheets.py out.png name:ramp [name:ramp ...] [--dir sheets_dir] [--cell 256] [--every 2]
"""
import argparse
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bake_sheets import OUT, SHEETS, smooth

# Ramp stops: (position, r, g, b) in sRGB; dark = backing, halo = glow colour.
RAMPS = {
    "fire": ([(0, 0.30, 0.03, 0.02), (0.22, 0.72, 0.09, 0.02), (0.45, 1.0, 0.33, 0.03), (0.68, 1.0, 0.68, 0.14), (0.86, 1.0, 0.93, 0.55), (1, 1, 1, 0.92)],
             (0.10, 0.02, 0.02), 0.75, (1.0, 0.32, 0.05), 0.55),
    "smoke": ([(0, 0.07, 0.055, 0.06), (0.4, 0.17, 0.14, 0.14), (0.7, 0.31, 0.26, 0.25), (1, 0.52, 0.45, 0.41)], (0.05, 0.04, 0.05), 0.4, (0, 0, 0), 0.0),
    "ink": ([(0, 0.012, 0.006, 0.03), (0.3, 0.05, 0.02, 0.10), (0.5, 0.30, 0.09, 0.62), (0.72, 0.60, 0.30, 1.0), (1, 0.96, 0.90, 1.0)],
            (0.01, 0.0, 0.03), 0.8, (0.30, 0.06, 0.62), 0.30),
    "water": ([(0, 0.02, 0.10, 0.36), (0.28, 0.04, 0.30, 0.72), (0.5, 0.12, 0.56, 0.92), (0.72, 0.52, 0.86, 1.0), (1, 1, 1, 1)], (0.01, 0.05, 0.20), 0.7, (0.15, 0.55, 1.0), 0.35),
    "ice": ([(0, 0.10, 0.26, 0.56), (0.3, 0.30, 0.60, 0.88), (0.6, 0.66, 0.90, 1.0), (1, 1, 1, 1)], (0.04, 0.12, 0.32), 0.7, (0.5, 0.8, 1.0), 0.4),
    "earth": ([(0, 0.10, 0.06, 0.04), (0.3, 0.27, 0.17, 0.10), (0.6, 0.52, 0.36, 0.22), (1, 0.86, 0.72, 0.50)], (0.06, 0.03, 0.02), 0.8, (0.4, 0.3, 0.2), 0.0),
    "air": ([(0, 0.20, 0.42, 0.44), (0.35, 0.50, 0.76, 0.73), (0.65, 0.80, 0.94, 0.89), (1, 1, 1, 1)], (0.07, 0.20, 0.22), 0.6, (0.6, 0.95, 0.85), 0.15),
    "lightning": ([(0, 0.12, 0.06, 0.50), (0.35, 0.36, 0.30, 1.0), (0.65, 0.70, 0.78, 1.0), (1, 1, 1, 1)], (0.05, 0.02, 0.20), 0.6, (0.40, 0.32, 1.0), 0.75),
    "white": ([(0, 0.55, 0.62, 0.75), (0.5, 0.93, 0.95, 1.0), (1, 1, 1, 1)], (0.10, 0.10, 0.16), 0.35, (0.8, 0.88, 1.0), 0.35),
}


def ramp(name, v):
    st = np.array(RAMPS[name][0])
    return np.stack([np.interp(v, st[:, 0], st[:, c] ** 2.2) for c in (1, 2, 3)], -1)


def shade(cell, name, bg):
    _, dark, dark_a, halo, halo_k = RAMPS[name]
    f = cell[..., 0]
    cov = smooth(0.46, 0.54, f)[..., None]
    back = smooth(0.24, 0.40, f)[..., None] * dark_a
    body = ramp(name, cell[..., 1])
    a = np.maximum(cov, back)
    rgb = body * cov + np.array(dark) ** 2.2 * np.maximum(back - cov, 0) + np.array(halo) ** 2.2 * cell[..., 3:4] * halo_k * (1 - cov)
    return rgb + bg * (1 - a)


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("out")
    ap.add_argument("items", nargs="+")
    ap.add_argument("--dir", default=OUT)
    ap.add_argument("--cell", type=int, default=256)
    ap.add_argument("--every", type=int, default=2)
    a = ap.parse_args()
    rows = []
    for item in a.items:
        name, rp = item.split(":")
        cols, nrows = SHEETS[name][1:3]
        im = np.asarray(Image.open(os.path.join(a.dir, name + ".png")).convert("RGBA")) / 255.0
        ch, cw = im.shape[0] // nrows, im.shape[1] // cols
        cells = [im[(i // cols) * ch:(i // cols + 1) * ch, (i % cols) * cw:(i % cols + 1) * cw] for i in range(cols * nrows)]
        cells = cells[::(a.every if cols * nrows <= 16 else a.every * 2)][:8]
        shaded = []
        for i, c in enumerate(cells):
            bg = np.array([0.62, 0.55, 0.56] if i % 2 == 0 else [0.20, 0.19, 0.24]) ** 2.2
            c = np.asarray(np.stack([np.asarray(Image.fromarray(c[..., k].astype(np.float32)).resize((a.cell, a.cell * ch // cw), Image.BICUBIC)) for k in range(4)], -1))
            shaded.append(shade(np.clip(c, 0, 1), rp, bg))
        rows.append(np.concatenate(shaded, 1))
    img = np.clip(np.concatenate(rows, 0), 0, 1) ** (1 / 2.2)
    Image.fromarray((img * 255).astype(np.uint8)).save(a.out)
