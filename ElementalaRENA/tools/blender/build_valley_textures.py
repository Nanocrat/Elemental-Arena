"""Writes the Valley's terrain textures (grass, dirt, rock) as tileable PNGs for the terrain and
mountain shaders. Same painter and style as the castle kit (painted_textures.py).

Run (from the project folder):
  blender -b --factory-startup --python tools/blender/build_valley_textures.py -- assets/environments/terrain
"""
import os
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import painted_textures as paint  # noqa: E402

out_dir = os.path.abspath(sys.argv[sys.argv.index("--") + 1])
os.makedirs(out_dir, exist_ok=True)
textures = paint.make_all()
for name in ("Grass", "Dirt", "Rock"):
    arr = textures[name]
    img = bpy.data.images.new(name, arr.shape[1], arr.shape[0])
    img.pixels.foreach_set(np.concatenate([arr, np.ones(arr.shape[:2] + (1,))], -1).astype(np.float32).ravel())
    img.filepath_raw = os.path.join(out_dir, name.lower() + ".png")
    img.file_format = "PNG"
    img.save()
print("VALLEY TEXTURES", out_dir)
