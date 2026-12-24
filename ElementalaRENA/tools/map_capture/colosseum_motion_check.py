"""Finds shimmer in a filmed camera move: python colosseum_motion_check.py <folder with 000.png...> <heatmap.png>

A pixel that shimmers jumps one way and straight back. For each run of three frames the check keeps only jumps
that come back (opposite signs, the smaller of the two); an edge gliding past moves one way and scores nothing."""
import glob
import sys

import numpy as np
from PIL import Image

files = sorted(glob.glob(sys.argv[1] + "/*.png"))
frames = [np.asarray(Image.open(f).convert("L"), np.int16) for f in files]
total = np.zeros(frames[0].shape, np.float32)
for a, b, c in zip(frames, frames[1:], frames[2:]):
    up, down = b - a, c - b
    total += np.where(up * down < 0, np.minimum(abs(up), abs(down)), 0)
total /= len(frames) - 2
print("%s: mean %.2f, 99%% %.2f, 99.9%% %.1f of 255; pixels over 12: %.3f%%" % (sys.argv[1], total.mean(), np.percentile(total, 99), np.percentile(total, 99.9), (total > 12).mean() * 100))
Image.fromarray(np.clip(total * 10, 0, 255).astype(np.uint8)).save(sys.argv[2])
