"""Finds shimmer in the frames frostbound_motion.gd filmed: python frostbound_motion_check.py <folder of moves> <sheet.jpg>

A pixel that shimmers jumps one way and straight back, so only jumps that come back count (the smaller of the two);
an edge gliding past scores nothing. The sheet shows each move's middle frame beside its heat map, worst spots boxed."""
import glob
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

rows = []
for folder in sorted(glob.glob(sys.argv[1] + "/*/")):
    files = sorted(glob.glob(folder + "*.png"))
    frames = [np.asarray(Image.open(f).convert("L"), np.int16) for f in files]
    total = np.zeros(frames[0].shape, np.float32)
    for a, b, c in zip(frames, frames[1:], frames[2:]):
        up, down = b - a, c - b
        total += np.where(up * down < 0, np.minimum(abs(up), abs(down)), 0)
    total /= len(frames) - 2
    name = os.path.basename(folder.rstrip("/\\"))
    print("%-12s mean %.2f  99%% %.1f  99.9%% %.1f of 255; over 12: %.2f%%" % (name, total.mean(), np.percentile(total, 99), np.percentile(total, 99.9), (total > 12).mean() * 100))
    h, w = total.shape
    cell = 80
    grid = total[:h // cell * cell, :w // cell * cell].reshape(h // cell, cell, w // cell, cell).mean((1, 3))
    shot = Image.open(files[len(files) // 2]).convert("RGB")
    pen = ImageDraw.Draw(shot)
    for at in np.argsort(grid.ravel())[::-1][:6]:
        y, x = divmod(int(at), w // cell)
        pen.rectangle((x * cell, y * cell, (x + 1) * cell, (y + 1) * cell), outline=(255, 255, 0), width=4)
        print("             %.1f at %d,%d" % (grid[y, x], x * cell, y * cell))
    heat = Image.fromarray(np.clip(total * 10, 0, 255).astype(np.uint8)).convert("RGB")
    size = (900, 900 * h // w)
    row = Image.new("RGB", (1800, size[1]))
    row.paste(shot.resize(size), (0, 0))
    row.paste(heat.resize(size), (900, 0))
    rows.append(row)
sheet = Image.new("RGB", (1800, sum(r.height for r in rows)))
y = 0
for row in rows:
    sheet.paste(row, (0, y))
    y += row.height
sheet.save(sys.argv[2], quality=88)
