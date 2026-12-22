"""Cinder Caldera textures: painted tileables made with the shared painter (painted_textures.py).

Run (system Python with numpy + Pillow, from the project folder):
  python tools/blender/cinder_caldera/textures.py
Writes assets/materials/textures/cinder_caldera/caldera_<name>.png and a 3x3 seam sheet in
build/cinder_caldera/textures/. caldera_paving.png keeps its gaps in alpha (0 = gap) so the shader can light them.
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

OUT = os.path.join(ROOT, "assets", "materials", "textures", "cinder_caldera")
SHEETS = os.path.join(ROOT, "build", "cinder_caldera", "textures")

# (base, light rim, shadow rim, gap)
BASALT = ((0.300, 0.290, 0.345), (0.45, 0.43, 0.49), (0.21, 0.20, 0.26), (0.10, 0.09, 0.13))
ASH = ((0.475, 0.455, 0.485), (0.58, 0.55, 0.57), (0.38, 0.36, 0.41), (0.28, 0.26, 0.31))


def paving(n, rng, nx=7, ny=8):
    """Tops of basalt columns: worn hexagons with slightly wandering joints. Returns colour and gap mask."""
    ys, xs = np.mgrid[0:n, 0:n].astype(np.float32) + 0.5
    d1, d2 = np.full((n, n), np.inf, np.float32), np.full((n, n), np.inf, np.float32)
    val = np.zeros((n, n), np.float32)
    for j in range(ny):
        for i in range(nx):
            cx = ((i + 0.5 * (j % 2) + 0.25) / nx + rng.uniform(-0.013, 0.013)) * n
            cy = ((j + 0.5) / ny + rng.uniform(-0.013, 0.013)) * n
            dx, dy = np.abs(xs - cx), np.abs(ys - cy)
            d = np.hypot(np.minimum(dx, n - dx), np.minimum(dy, n - dy))
            closer = d < d1
            d2 = np.where(closer, d1, np.minimum(d2, d))
            val = np.where(closer, rng.uniform(-1, 1), val)
            d1 = np.where(closer, d, d1)
    d = (d2 - d1) * 0.5 - 4.0
    gx, gy = paint._rolled_gradient(d)
    lit = -(gx * paint.LIGHT[0] + gy * paint.LIGHT[1])
    out = paint.shade(d, lit, paint.faces(BASALT[0], n, rng, (19, 19), 0.05, val * 0.09), BASALT, 8)
    return np.clip(out, 0, 1), np.clip((d + 1.5) / 3.0, 0, 1)


def ash(n, rng):
    """Settled ash: broad soft patches, faint wind ripples and a few cinders. Quiet on purpose: fights read on it."""
    broad, _ = paint.voronoi(n, 4, 4, rng)
    small, _ = paint.voronoi(n, 11, 11, rng)
    ys, xs = np.mgrid[0:n, 0:n] / n
    wave = ys * 9 + 0.35 * np.sin(xs * math.tau * 2) + 0.18 * np.sin(xs * math.tau * 5 + 1)
    ripple = np.sin(wave * math.tau)
    out = np.asarray(ASH[0])[None, None, :] * (1 + 0.035 * broad + 0.03 * small + 0.022 * ripple)[..., None]
    crest = np.clip(ripple - 0.8, 0, 1) * 5 * (broad > 0)
    out = paint._mix(out, ASH[1], crest * 0.22)
    for _ in range(90):
        cx, cy, size = rng.uniform(0, n), rng.uniform(0, n), rng.uniform(3, 9)
        tone = ASH[3] if rng.random() < 0.7 else ASH[1]
        paint._stamp(out, lambda x, y, s=size: np.abs(x) + np.abs(y) * 1.4 < s, cx, cy, 12,
                     lambda x, y, t=tone: np.broadcast_to(np.asarray(t), x.shape + (3,)))
    return np.clip(out, 0, 1)


def rock(n, rng):
    """Basalt faces: long upright brush planes, a few cross joints. The columns' own shape does the rest."""
    broad, edge = paint.voronoi(n, 6, 3, rng, aspect=0.4)
    small, _ = paint.voronoi(n, 18, 8, rng, aspect=0.4)
    xs = np.arange(n)[None, :] / n
    grain = 0.5 * np.sin(xs * math.tau * 9 + 1) + 0.5 * np.sin(xs * math.tau * 23)
    out = np.asarray(BASALT[0])[None, None, :] * (1 + 0.07 * broad + 0.05 * small + 0.02 * grain)[..., None]
    line = (edge < 1.7) & (broad > 0.05)
    lip = (np.roll(edge, -3, 0) < 1.7) & ~line & (broad > 0.05)
    out[lip] = paint._mix(out[lip], BASALT[1], np.full(lip.sum(), 0.4))
    out[line] = paint._mix(out[line], BASALT[3], np.full(line.sum(), 0.5))
    return np.clip(out, 0, 1)


def main():
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(SHEETS, exist_ok=True)
    rng = np.random.default_rng(31)
    stones, gaps = paving(1024, rng)
    tiles = {"paving": np.concatenate([stones, gaps[..., None]], -1), "ash": ash(1024, rng), "rock": rock(1024, rng)}
    row = []
    for name, arr in tiles.items():
        img = Image.fromarray((arr[::-1] * 255).astype(np.uint8))
        img.save(os.path.join(OUT, "caldera_%s.png" % name))
        row.append(np.tile(np.asarray(img.convert("RGB").resize((220, 220), Image.LANCZOS)), (3, 3, 1)))
    Image.fromarray(np.concatenate(row, 1)).save(os.path.join(SHEETS, "tiling_3x3.png"))
    print("TEXTURES", ", ".join(tiles))


if __name__ == "__main__":
    main()
