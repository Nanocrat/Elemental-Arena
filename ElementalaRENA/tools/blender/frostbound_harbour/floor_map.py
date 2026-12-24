"""Frostbound Harbour's floor map: one painting of the whole harbour floor, for everything a tiling texture can't do.
r = the long fractures (over 0.5 the seam itself, under it the plane slanting down beside it), g = snow the wind has streaked over the ice, b = lamplight lying on it, a = how clear and dark
the ice is there. One texel is 4.7 cm; the map covers 96 x 96 m about 0,0 (u along x, v along z).

Run (system Python with numpy + Pillow + scipy): python tools/blender/frostbound_harbour/floor_map.py
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt, gaussian_filter, zoom

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import layout as lay  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(ROOT, "assets", "materials", "textures", "frostbound_harbour", "frostbound_floor_map.png")
N, SPAN = 2048, 96.0
SCALE = N / SPAN
SHEETS = [(s * x, s * z, rx, rz) for x, z, rx, rz in lay.SHEETS.values() for s in (1, -1)]


def px(p, k=1):
    return ((p[0] + SPAN / 2) * SCALE * k, (p[1] + SPAN / 2) * SCALE * k)


def fbm(rng, stretch, cells, octaves=4):
    """Soft noise, 0-1; `stretch` = how much longer its shapes are along x."""
    out = np.zeros((N, N))
    for o in range(octaves):
        c = cells * 2 ** o
        grid = rng.random((c + 3, max(3, round(c / stretch)) + 3))
        big = zoom(grid, (N / (grid.shape[0] - 3), N / (grid.shape[1] - 3)), order=3)[:N, :N]
        out += big * 0.5 ** o
    out -= out.min()
    return out / out.max()


def in_sheet(p, grow=0.0):
    return any(math.hypot((p[0] - x) / (rx + grow), (p[1] - z) / (rz + grow)) < 1 for x, z, rx, rz in SHEETS)


def crack(draw, rng, at, heading, length, width, k, depth=0):
    """A fracture that wanders, thins and throws off branches; stops at the thin ice."""
    p, gone = np.array(at, float), 0.0
    turn = 0.0
    while gone < length:
        step = rng.uniform(0.9, 3.2)
        kink = rng.normal(0, 0.20)                                     # straight runs and sharp kinks, never a curve
        heading += kink - turn * 0.6
        turn = kink
        q = p + step * np.array((math.cos(heading), math.sin(heading)))
        if in_sheet(q, 0.2) or not lay.inside(tuple(q), lay.RIM):
            return
        w = width * (1 - 0.75 * gone / length)
        draw.line([px(p, k), px(q, k)], fill=int(130 + 125 * min(1, w / 0.10)), width=max(1, round(w * SCALE * k)))
        if depth < 2 and rng.random() < 0.22:
            crack(draw, rng, q, heading + rng.choice((-1, 1)) * rng.uniform(0.5, 1.1), length * rng.uniform(0.15, 0.4), w * 0.6, k, depth + 1)
        p, gone = q, gone + step


def fractures(rng):
    k = 2
    img = Image.new("L", (N * k, N * k))
    draw = ImageDraw.Draw(img)
    for s in (1, -1):
        turned = 0 if s > 0 else math.pi
        for off, spread in ((-1.6, -0.62), (1.8, 0.34)):  # from the break in the hull across the middle
            p = lay.keel(12.2, off)
            crack(draw, rng, (s * p[0], s * p[1]), math.pi - lay.KEEL * -1 + spread + turned, rng.uniform(12, 20), 0.10, k)
        for name, (x, z, rx, rz) in lay.SHEETS.items():                # rays from the thin ice
            for i in range(5 if name == "A" else 4):
                a = math.tau * (i + rng.uniform(-0.3, 0.3)) / (5 if name == "A" else 4)
                p = (s * (x + (rx + 0.3) * math.cos(a)), s * (z + (rz + 0.3) * math.sin(a)))
                crack(draw, rng, p, a + turned + rng.uniform(-0.3, 0.3), rng.uniform(2.5, 8), 0.055, k)
        for x, z, a in ((7, -6, 2.2), (-14, -23, 0.7), (30, -8, 1.9)):   # pressure lines
            crack(draw, rng, (s * x, s * z), a + turned, rng.uniform(9, 18), 0.08, k)
    return np.asarray(img.resize((N, N), Image.LANCZOS), float) / 255


def main():
    rng = np.random.default_rng(83)
    ys, xs = np.mgrid[0:N, 0:N]
    x, z = xs / SCALE - SPAN / 2, ys / SCALE - SPAN / 2
    line = fractures(rng)
    plane = np.zeros((N, N))
    for metres in np.linspace(0.05, 1.3, 16):                          # going down to one side, fainter with depth
        d = int(metres * SCALE)
        plane = np.maximum(plane, np.roll(line, (d, int(d * 0.6)), (0, 1)) * (1 - metres / 1.4))
    line = np.maximum(np.clip(gaussian_filter(line, 0.8) * 1.5, 0, 1), 0.48 * np.clip(gaussian_filter(plane, 1.6) * 1.3, 0, 1))

    img = Image.new("L", (N, N))
    draw = ImageDraw.Draw(img)
    draw.polygon([px(p) for p in lay.RIM], fill=255)
    inside = np.asarray(img) > 0
    to_rim = distance_transform_edt(inside) / SCALE
    img = Image.new("L", (N, N))
    draw = ImageDraw.Draw(img)
    for poly in (lay.HULL, lay.PLANK, lay.QUAY_BLOCK, lay.STAIRS, lay.RAMP, lay.box(lay.WAIST), lay.box(lay.TALL)):
        for p in (poly, lay.twin(poly)):
            draw.polygon([px(q) for q in p], fill=255)
    solid = np.asarray(img) > 0
    to_solid = distance_transform_edt(~solid) / SCALE

    # Snow the wind combed out: thick at the foot of the walls, tails in the lee of hulls and ridges, thin threads between.
    streak = fbm(rng, 6.0, 26, 4) * 0.45 + fbm(rng, 16.0, 150, 3) * 0.55
    lee = np.zeros((N, N))
    for sign in (1, -1):
        for metres in np.linspace(0.5, 7.0, 14):
            lee = np.maximum(lee, np.roll(solid, int(sign * metres * SCALE), 1) * (1 - metres / 8.0))
    lee = gaussian_filter(lee, 9) * (to_solid > 0)
    amount = np.maximum(np.clip(1 - to_rim / 7.5, 0, 1) ** 1.6, lee * 0.50)
    amount = np.maximum(amount, np.clip(1 - to_solid / 1.6, 0, 1) * 0.42)
    snow = np.clip((streak - (0.80 - 0.60 * amount)) / 0.24, 0, 1) * np.clip(amount * 2.2, 0, 1)
    for cx, cz, rx, rz in SHEETS:
        snow *= np.clip((np.hypot((x - cx) / rx, (z - cz) / rz) - 1.02) * 6, 0, 1)

    # Lamplight: pools in front of the quay's windows, under the ship's lanterns, along the breakwater's line of lights.
    warm = np.zeros((N, N))

    def pool(cx, cz, wide, deep, strength):
        warm[:] = 1 - (1 - warm) * (1 - strength * np.exp(-((x - cx) / wide) ** 2 - ((z - cz) / deep) ** 2))
    for cx, strength in ((-15, 0.5), (-9.4, 0.55), (-3.5, 0.75), (1.0, 0.6), (7.0, 0.5)):
        pool(cx, -23.5, 3.4, 6.0, strength)
    for cx in (-7.0, 1.0, 9.0, 17.0):
        pool(cx, 24.5, 4.0, 4.6, 0.36)
    for s in (1, -1):
        end = lay.keel(lay.HULL_TO + 2.4, 0)
        pool(s * end[0], s * end[1], 3.4, 3.4, 0.40 if s > 0 else 0.85)
        mast = lay.keel(18.4, 6.0)
        pool(s * mast[0], s * mast[1], 3.0, 3.0, 0.30)
    warm *= 0.86 + 0.28 * fbm(rng, 1.0, 24, 3)

    # Clouded and clear ice: broad patches with torn edges, clearer in the middle where the wind keeps it swept.
    clear = fbm(rng, 1.5, 9, 5)
    ridge = 1 - np.abs(fbm(rng, 1.0, 7, 4) * 2 - 1)
    clear = np.clip((clear * 0.72 + ridge * 0.34 - 0.36) / 0.36, 0, 1)

    out = np.stack([line, snow, warm, 0.06 + 0.94 * clear], -1)
    out[~inside & (distance_transform_edt(~inside) / SCALE > 3), 0] = 0
    Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8)).save(OUT)
    print("FLOOR MAP", [round(float(c), 3) for c in out[inside].mean(0)])


if __name__ == "__main__":
    main()
