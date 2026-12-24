"""Hollow Colosseum animals: a bat and a lizard, moved entirely by their shaders.

Run:
  blender -b --factory-startup --python tools/blender/hollow_colosseum/life.py -- <project_root>
Writes assets/environments/hollow_colosseum/colosseum_life.glb with
  Bat     faces -z, wings spread; UV x = 0 at the body .. 1 at the wing tip (which way it folds), UV y = 1 on the
          feet and ears; wingspan 1 m
  Lizard  faces -z, belly at y 0, 1 m from nose to tail tip; UV x = 0 nose .. 1 tail tip, UV y = 1 on the feet
Vertex colours are the paint.
"""

import math
import os
import sys

import bmesh
import bpy
import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "verdant_valley"))
import kit as k  # noqa: E402


def linear(*rgb):
    return tuple(((c + 0.055) / 1.055) ** 2.4 for c in rgb) + (1.0,)


class Shape:
    def __init__(self):
        self.verts, self.faces, self.uv, self.colour = [], [], [], []

    def add(self, verts, faces, uvs, colours):
        start = len(self.verts)
        self.verts += verts
        self.faces += [tuple(start + i for i in f) for f in faces]
        self.uv += uvs
        self.colour += colours if isinstance(colours, list) else [colours] * len(verts)

    def loft(self, path, n, colour_of, uv_of):
        """Closed skin through (z, y, half width, half height) rings."""
        verts, uvs, cols = [], [], []
        for z, y, w, h in path:
            for i in range(n):
                a = math.tau * (i + 0.5) / n
                verts.append((math.cos(a) * w, y + math.sin(a) * h, z))
                uvs.append(uv_of(z))
                cols.append(colour_of(z, math.sin(a)))
        faces = [(r * n + i, r * n + (i + 1) % n, (r + 1) * n + (i + 1) % n, (r + 1) * n + i) for r in range(len(path) - 1) for i in range(n)]
        faces += [tuple(range(n))[::-1], tuple((len(path) - 1) * n + i for i in range(n))]
        self.add(verts, faces, uvs, cols)

    def build(self, name, mat):
        bm = bmesh.new()
        uv, col = bm.loops.layers.uv.new("UVMap"), bm.loops.layers.float_color.new("Col")
        verts = [bm.verts.new(k.to_blender(*v)) for v in self.verts]
        bm.verts.index_update()
        for f in self.faces:
            face = bm.faces.new([verts[i] for i in f])
            for loop in face.loops:
                loop[uv].uv = (self.uv[loop.vert.index][0], 1.0 - self.uv[loop.vert.index][1])      # glTF flips v
                loop[col] = self.colour[loop.vert.index]
        ob = k.new_object(name, bm, mat)
        ob.data.color_attributes.active_color_index = 0
        return ob


def bat():
    s = Shape()
    fur, dark, skin, bone = linear(0.30, 0.20, 0.20), linear(0.17, 0.11, 0.13), linear(0.42, 0.24, 0.24), linear(0.24, 0.14, 0.16)
    s.loft([(0.17, 0.0, 0.012, 0.012), (0.1, 0.0, 0.04, 0.036), (0.0, 0.0, 0.056, 0.052), (-0.07, 0.01, 0.045, 0.044), (-0.11, 0.022, 0.05, 0.046), (-0.16, 0.018, 0.034, 0.03), (-0.19, 0.008, 0.012, 0.012)],
           7, lambda z, up: fur if up > -0.2 else dark, lambda z: (0.0, 0.0))
    for side in (1, -1):
        s.add([(side * 0.02, 0.05, -0.11), (side * 0.055, 0.045, -0.105), (side * 0.055, 0.14, -0.10)], [(0, 1, 2)], [(0, 1)] * 3, skin)
        lead = [(0.045, 0.0, -0.06), (0.17, 0.02, -0.13), (0.30, 0.02, -0.17), (0.50, 0.0, -0.07)]
        trail = [(0.045, 0.0, 0.09), (0.14, 0.0, 0.05), (0.23, 0.0, 0.115), (0.31, 0.0, 0.055), (0.39, 0.0, 0.10), (0.44, 0.0, 0.02)]
        pts = lead + trail
        fan = [(0, 1, 4), (4, 1, 5), (5, 1, 6), (6, 1, 2), (6, 2, 7), (7, 2, 8), (8, 2, 9), (9, 2, 3)]
        s.add([(side * x, y, z) for x, y, z in pts], fan if side > 0 else [f[::-1] for f in fan], [((x - 0.045) / 0.455, 0) for x, _, _ in pts], [bone] * 4 + [skin] * 6)
    return s.build("Bat", "Colo_Bat")


def lizard():
    s = Shape()
    back, stripe, flank, belly = linear(0.13, 0.42, 0.38), linear(0.95, 0.72, 0.28), linear(0.20, 0.55, 0.42), linear(0.86, 0.80, 0.60)

    def paint(z, up):
        if up > 0.9:
            return stripe
        return back if up > 0.3 else flank if up > -0.4 else belly

    s.loft([(-0.38, 0.05, 0.014, 0.010), (-0.35, 0.055, 0.032, 0.024), (-0.30, 0.062, 0.045, 0.034), (-0.25, 0.058, 0.034, 0.028), (-0.18, 0.055, 0.050, 0.034), (-0.08, 0.052, 0.056, 0.036), (0.03, 0.050, 0.046, 0.032),
            (0.10, 0.042, 0.030, 0.026), (0.25, 0.028, 0.020, 0.018), (0.45, 0.016, 0.010, 0.010), (0.62, 0.010, 0.002, 0.003)], 6, paint, lambda z: (z + 0.38, 0.0))
    for side in (1, -1):
        for z, reach, fore in ((-0.17, 0.115, -0.05), (0.01, 0.12, 0.045)):
            root, knee, foot = (side * 0.035, 0.05, z), (side * (reach * 0.72), 0.075, z + fore * 0.4), (side * reach, 0.006, z + fore)
            verts, uvs = [], []
            for (x, y, zz), r, u in ((root, 0.016, 0.0), (knee, 0.012, 0.6), (foot, 0.010, 1.0)):
                verts += [(x, y + r, zz), (x, y - r, zz - r), (x, y - r, zz + r)]
                uvs += [(z + 0.38, u)] * 3
            s.add(verts, [(a + i, a + (i + 1) % 3, a + 3 + (i + 1) % 3, a + 3 + i) for a in (0, 3) for i in range(3)], uvs, flank)
            toes = [(foot[0], 0.010, foot[2])] + [(foot[0] + side * 0.035 * math.cos(q), 0.004, foot[2] + 0.04 * math.sin(q) - 0.01) for q in (-1.2, -0.5, 0.2, 0.9)]
            s.add(toes, [(0, i, i + 1) for i in (1, 2, 3)], [(z + 0.38, 1.0)] * 5, flank)
        c = np.array((side * 0.036, 0.078, -0.325))
        s.add([tuple(c + 0.011 * np.array(d)) for d in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1))],
              [(0, 2, 4), (2, 1, 4), (1, 3, 4), (3, 0, 4), (2, 0, 5), (1, 2, 5), (3, 1, 5), (0, 3, 5)], [(0.05, 0)] * 6, linear(0.05, 0.03, 0.04))
    return s.build("Lizard", "Colo_Lizard")


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    made = [bat(), lizard()]
    k.export(os.path.join(sys.argv[sys.argv.index("--") + 1], "assets", "environments", "hollow_colosseum", "colosseum_life.glb"), made)
    print("LIFE", {o.name: k.triangles([o]) for o in made})
