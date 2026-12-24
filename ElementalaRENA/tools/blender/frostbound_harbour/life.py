"""Frostbound Harbour's animals, moved by shaders/frostbound/animal.gdshader and fish.gdshader.

Run:
  blender -b --factory-startup --python tools/blender/frostbound_harbour/life.py -- <project_root>
Writes assets/environments/frostbound_harbour/frostbound_life.glb. All face -z with their feet or belly at y 0; vertex
colours are the paint; UV x = 0 nose .. 1 tail; UV y = 1 where it moves most:
  LF_Seal 1.7 m   LF_Fox 0.95 m (UV y on the paws)   LF_Guillemot 0.36 m (UV y on the wing tips, wings spread)
  LF_Fish 0.3 m, flat   LF_SealHole and LF_SealHoleRim: a breathing hole, 0.95 m across
"""
import importlib.util
import math
import os
import sys

import bmesh
import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("harbour_hazards", os.path.join(HERE, "hazards.py"))
hz = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(hz)
a = hz.a
k = a.k


def paint(*rgb):
    return tuple(((c + 0.055) / 1.055) ** 2.4 for c in rgb) + (1.0,)


class Shape:
    def __init__(self):
        self.faces = []                                                # (points, uvs, colour)

    def tri(self, pts, uvs, col, middle=None, out=None):
        pts = [np.asarray(p, float) for p in pts]
        normal = np.cross(pts[1] - pts[0], pts[2] - pts[0])
        look = np.asarray(out, float) if out is not None else sum(pts) / len(pts) - np.asarray(middle, float)
        if np.dot(normal, look) < 0:
            pts, uvs = pts[::-1], uvs[::-1]
        self.faces.append((pts, uvs, col))

    def loft(self, path, n, colour_of, nose, length):
        """Closed skin through (z, y, half width, half height) rings."""
        rows = [[np.array((math.cos(math.tau * (i + 0.5) / n) * w, y + math.sin(math.tau * (i + 0.5) / n) * h, z)) for i in range(n)] for z, y, w, h in path]
        for r, (p, q) in enumerate(zip(rows, rows[1:])):
            mid = (sum(p) + sum(q)) / (2 * n)
            for i in range(n):
                j = (i + 1) % n
                quad = [p[i], p[j], q[j], q[i]]
                up = (sum(quad) / 4 - mid)[1] / max(path[r][3], 0.001)
                self.tri(quad, [((v[2] - nose) / length, 0.0) for v in quad], colour_of(path[r][0], up), middle=mid)
        for row, way in ((rows[0], -1), (rows[-1], 1)):
            self.tri(row, [((v[2] - nose) / length, 0.0) for v in row], colour_of(row[0][2], 0.0), out=(0, 0, way))

    def slab(self, pts, thick, uvs, col):
        """A thin fin, wing, ear: both sides of a flat outline."""
        pts = [np.asarray(p, float) for p in pts]
        n = np.cross(pts[1] - pts[0], pts[2] - pts[0])
        n = n / np.linalg.norm(n) * thick / 2
        self.tri([p + n for p in pts], list(uvs), col, out=n)
        self.tri([p - n for p in pts], list(uvs), col, out=-n)

    def build(self, name, mat):
        bm = bmesh.new()
        uv, col = bm.loops.layers.uv.new("UVMap"), bm.loops.layers.float_color.new("Col")
        for pts, uvs, colour in self.faces:
            face = bm.faces.new([bm.verts.new(k.to_blender(*p)) for p in pts])
            for loop, at in zip(face.loops, uvs):
                loop[uv].uv = (at[0], 1.0 - at[1])
                loop[col] = colour
        ob = k.new_object(name, bm, mat)
        ob.data.color_attributes.active_color_index = 0
        return ob


def seal():
    s = Shape()
    back, side, belly, dark = paint(0.62, 0.64, 0.70), paint(0.76, 0.76, 0.79), paint(0.92, 0.90, 0.87), paint(0.07, 0.07, 0.09)
    rng = np.random.default_rng(4)

    def fur(_z, up):
        if up > 0.45:
            return paint(0.30, 0.32, 0.38) if rng.random() < 0.3 else back
        return side if up > -0.35 else belly
    s.loft([(-0.86, 0.335, 0.030, 0.026), (-0.83, 0.345, 0.075, 0.062), (-0.74, 0.375, 0.115, 0.108), (-0.62, 0.365, 0.128, 0.125), (-0.48, 0.300, 0.165, 0.160), (-0.28, 0.225, 0.235, 0.215), (0.00, 0.205, 0.270, 0.205),
            (0.28, 0.165, 0.225, 0.165), (0.52, 0.115, 0.145, 0.112), (0.68, 0.075, 0.075, 0.066), (0.74, 0.060, 0.050, 0.036)], 9, fur, -0.86, 1.72)
    for x in (1, -1):
        s.slab([(x * 0.03, 0.06, 0.70), (x * 0.06, 0.09, 0.86), (x * 0.20, 0.11, 0.90), (x * 0.10, 0.04, 0.72)], 0.03, [(0.9, 0), (1, 1), (1, 1), (0.92, 0)], side)
        s.slab([(x * 0.17, 0.10, -0.34), (x * 0.36, 0.015, -0.26), (x * 0.35, 0.015, -0.12), (x * 0.20, 0.08, -0.20)], 0.03, [(0.3, 0), (0.35, 1), (0.42, 1), (0.38, 0)], back)
        c = np.array((x * 0.088, 0.405, -0.79))
        for d in ((1, 1), (1, -1), (-1, 1), (-1, -1)):
            tip = c + (x * 0.020, 0, -0.010)
            s.tri([tip, c + (0, d[0] * 0.028, 0), c + (0, 0, d[1] * 0.028)], [(0.04, 0)] * 3, dark, middle=c - (x * 0.05, 0, 0))
    s.loft([(-0.885, 0.352, 0.022, 0.016), (-0.850, 0.356, 0.030, 0.022)], 5, lambda z, u: dark, -0.86, 1.72)
    return s.build("LF_Seal", "Frost_Animal")


def fox():
    s = Shape()
    white, shade, dark = paint(0.93, 0.93, 0.96), paint(0.74, 0.77, 0.86), paint(0.09, 0.09, 0.12)
    fur = lambda z, up: white if up > -0.2 else shade
    s.loft([(-0.44, 0.40, 0.020, 0.018), (-0.38, 0.41, 0.040, 0.036), (-0.32, 0.435, 0.078, 0.070), (-0.25, 0.435, 0.088, 0.082), (-0.19, 0.39, 0.085, 0.095), (-0.10, 0.325, 0.105, 0.115), (0.06, 0.315, 0.100, 0.105),
            (0.20, 0.325, 0.102, 0.110), (0.27, 0.335, 0.060, 0.070)], 8, fur, -0.44, 0.96)
    s.loft([(0.24, 0.345, 0.035, 0.035), (0.33, 0.330, 0.085, 0.080), (0.43, 0.300, 0.095, 0.088), (0.50, 0.280, 0.050, 0.048), (0.54, 0.275, 0.008, 0.008)], 7, fur, -0.44, 0.96)
    s.loft([(-0.456, 0.404, 0.013, 0.011), (-0.436, 0.404, 0.017, 0.014)], 5, lambda z, u: dark, -0.44, 0.96)
    for x in (1, -1):
        s.slab([(x * 0.025, 0.49, -0.255), (x * 0.085, 0.475, -0.245), (x * 0.070, 0.575, -0.245)], 0.02, [(0.2, 0)] * 3, white)
        c = np.array((x * 0.058, 0.450, -0.345))
        s.tri([c + (0, 0.016, 0), c + (x * 0.010, -0.008, 0.02), c + (-x * 0.006, -0.008, -0.022)], [(0.1, 0)] * 3, dark, out=(x, 0.4, -0.6))
        for z in (-0.13, 0.19):
            top, knee, paw = np.array((x * 0.060, 0.29, z)), np.array((x * 0.064, 0.15, z + (0.02 if z > 0 else -0.01))), np.array((x * 0.064, 0.0, z))
            rows = []
            for p, r, v in ((top, 0.044, 0.0), (knee, 0.026, 0.5), (paw, 0.030, 1.0)):
                rows.append(([p + (math.cos(math.tau * i / 5) * r, 0, math.sin(math.tau * i / 5) * r) for i in range(5)], v))
            for (p, v0), (q, v1) in zip(rows, rows[1:]):
                mid = (sum(p) + sum(q)) / 10
                for i in range(5):
                    j = (i + 1) % 5
                    u = (z + 0.44) / 0.96
                    s.tri([p[i], p[j], q[j], q[i]], [(u, v0), (u, v0), (u, v1), (u, v1)], shade if x * z > 0 else white, middle=mid)
    return s.build("LF_Fox", "Frost_Animal")


def guillemot():
    s = Shape()
    black, patch_, red = paint(0.085, 0.085, 0.11), paint(0.92, 0.92, 0.94), paint(0.80, 0.16, 0.10)
    s.loft([(-0.185, 0.165, 0.006, 0.006), (-0.135, 0.170, 0.012, 0.012), (-0.120, 0.172, 0.030, 0.030), (-0.085, 0.170, 0.036, 0.036), (-0.045, 0.135, 0.044, 0.046), (0.03, 0.105, 0.058, 0.055), (0.10, 0.095, 0.042, 0.036), (0.165, 0.095, 0.014, 0.008)],
           7, lambda z, up: black, -0.185, 0.36)
    for x in (1, -1):
        s.slab([(x * 0.04, 0.125, -0.045), (x * 0.16, 0.128, -0.065), (x * 0.15, 0.126, 0.02), (x * 0.045, 0.122, 0.055)], 0.008, [(0.4, 0), (0.4, 0.55), (0.55, 0.5), (0.6, 0)], patch_)
        s.slab([(x * 0.16, 0.128, -0.065), (x * 0.285, 0.128, 0.005), (x * 0.15, 0.126, 0.02)], 0.008, [(0.4, 0.55), (0.5, 1.0), (0.55, 0.5)], black)
        s.slab([(x * 0.022, 0.06, 0.035), (x * 0.030, 0.0, 0.045), (x * 0.040, 0.0, -0.01), (x * 0.012, 0.0, -0.01)], 0.008, [(0.6, 0)] * 4, red)
    return s.build("LF_Guillemot", "Frost_Animal")


def fish():
    s = Shape()
    silver, back = paint(0.70, 0.80, 0.86), paint(0.30, 0.44, 0.52)
    line = [(-0.15, 0.0), (-0.08, 0.034), (0.02, 0.040), (0.09, 0.012), (0.15, 0.045)]
    for x in (1, -1):
        for (z0, w0), (z1, w1) in zip(line, line[1:]):
            s.tri([(0, 0, z0), (x * w0, 0, z0), (x * w1, 0, z1), (0, 0, z1)] if w0 else [(0, 0, z0), (x * w1, 0, z1), (0, 0, z1)],
                  [((z + 0.15) / 0.3, 0) for z in ((z0, z0, z1, z1) if w0 else (z0, z1, z1))], silver if x > 0 else back, out=(0, 1, 0))
    return s.build("LF_Fish", "Frost_Fish")


def seal_hole(rng):
    bag, n = a.Bag(1.0, rng), 14
    ring = [(0.95 * math.cos(math.tau * i / n), 0.015, 0.8 * math.sin(math.tau * i / n)) for i in range(n)]
    for i in range(n):
        tri = [(0, 0.015, 0), ring[i], ring[(i + 1) % n]]
        bag.face(tri, "Frost_Water", [(0.0, 0, 0, 1), (0.86, 0, 0, 1), (0.86, 0, 0, 1)], out=(0, 1, 0), uv=[(p[0], p[2]) for p in tri])
    rim = a.Bag(1.0, rng)
    for i in range(13):
        t = math.tau * (i + rng.uniform(-0.3, 0.3)) / 13
        hz.plate(rim, rng, (1.0 * math.cos(t), 0.05, 0.85 * math.sin(t)), rng.uniform(0.18, 0.34), 0.12, rng.uniform(-0.25, 0.1), t, 5, rng.uniform(0.6, 0.9), 0.6)
    return [bag.build("LF_SealHole"), rim.build("LF_SealHoleRim")]


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    k._mats.clear()
    made = [seal(), fox(), guillemot(), fish()] + seal_hole(np.random.default_rng(5))
    k.export(os.path.join(sys.argv[sys.argv.index("--") + 1], "assets", "environments", "frostbound_harbour", "frostbound_life.glb"), made)
    print("LIFE_REPORT", {o.name: k.triangles([o]) for o in made})
