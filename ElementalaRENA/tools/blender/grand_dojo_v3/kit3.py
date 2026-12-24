"""Shared by the Grand Dojo v3 art scripts: v2's modules (the approved layout and building) plus what v3 adds.

- `load_v2()` gives v2's hall, court and props modules; v3 replaces single functions in them and calls the rest.
- Plaster panels get a soft darker rim, so big white walls read as framed panels instead of blank paper.
- `shade(part)` bakes the shade between carved parts into the vertex tone (rays against the part itself).
- `finish(part, name, hooks)` also writes UV2 = (metres below its hook, phase) for everything that swings.
"""

import importlib.util
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
V2 = os.path.join(HERE, "..", "grand_dojo_v2")
sys.path.insert(0, V2)
sys.path.insert(0, HERE)
import mesh as m  # noqa: E402

Part = m.Part
m.TILE.update({"Straw": 0.9, "Moss2": 5.0, "MuralWest": 1.0, "MuralEast": 1.0, "InkReeds": 1.0, "InkBamboo": 1.0, "Statue": 2.0, "Gilt": 1.0, "Bamboo": 1.0,
               "Lily": 1.0, "Leaf": 1.0, "Shoreline": 3.0, "Silk": 1.0})
_box = Part.box


def _soft_plaster(self, mat, x0, x1, y0, y1, z0, z1, bevel=0.0, tone=None, skip="", grain=None):
    """Plaster panels: the face is split into a rim and a middle; the rim darkens towards the frame."""
    if mat != "Plaster":
        return _box(self, mat, x0, x1, y0, y1, z0, z1, bevel, tone, skip, grain)
    lo, hi = np.minimum((x0, y0, z0), (x1, y1, z1)).astype(float), np.maximum((x0, y0, z0), (x1, y1, z1)).astype(float)
    size = hi - lo
    n = int(np.argmin(size))
    a, c = [i for i in range(3) if i != n]
    t = 1.0 if tone is None else tone
    rim = min(0.42, size[a] * 0.3, size[c] * 0.3)
    for side in (0, 1):
        if ("-+"[side] + "xyz"[n]) in skip:
            continue
        us, vs = (lo[a], lo[a] + rim, hi[a] - rim, hi[a]), (lo[c], lo[c] + rim, hi[c] - rim, hi[c])
        polys, tones = [], []
        for i in range(3):
            for j in range(3):
                q, k = [], []
                for di, dj in ((0, 0), (1, 0), (1, 1), (0, 1)):
                    p = np.empty(3)
                    p[n], p[a], p[c] = (lo, hi)[side][n], us[i + di], vs[j + dj]
                    q.append(p)
                    edge = (i + di in (0, 3)) + (j + dj in (0, 3))
                    top = 0.05 if vs[j + dj] == hi[c] and c == 1 else 0.0
                    k.append(t * ((1.03, 0.84, 0.76)[edge] - top))
                polys.append(q), tones.append(k)
        out = (lo + hi) / 2
        out = out - np.eye(3)[n] * (1 if side else -1) * 5
        flip = [np.dot(m._normal(np.array(q)), np.mean(q, 0) - out) < 0 for q in polys]
        polys = [q[::-1] if f else q for q, f in zip(polys, flip)]
        tones = [k[::-1] if f else k for k, f in zip(tones, flip)]
        self.polys(mat, polys, tone=np.concatenate(tones))
    return self


Part.box = _soft_plaster


def load_source(name, path):
    """Imports one of v2's scripts that runs itself at the end (`main()`), without running it."""
    text = open(path, encoding="utf-8").read().replace("\r\n", "\n")
    assert text.rstrip().endswith("\nmain()"), path
    module = importlib.util.module_from_spec(importlib.util.spec_from_loader(name, None))
    module.__file__ = path
    exec(compile(text.rstrip()[:-len("main()")], path, "exec"), module.__dict__)
    return module


def _directions(count):
    out = []
    for i in range(count):
        z = 1 - (i + 0.5) / count
        a = i * 2.399963
        r = math.sqrt(1 - z * z)
        out.append((math.cos(a) * r, math.sin(a) * r, z))
    return out


def shade(part, reach=0.7, depth=0.5, rays=20, skip=("Glow", "Paper"), light=0.10):
    """Bakes soft contact shade and a little light from above into the tone of every corner."""
    points, polys, base = [], [], 0
    for mat, chunks in part.chunks.items():
        for p, _, _, counts in chunks:
            points.append(p)
            at = base
            for c in counts:
                polys.append(tuple(range(at, at + c)))
                at += c
            base = at
    tree = BVHTree.FromPolygons([Vector(q) for q in np.concatenate(points)], polys, epsilon=0.0)
    dirs = _directions(rays)
    known = {}
    for mat, chunks in part.chunks.items():
        if mat in skip:
            continue
        for k, (p, uv, tone, counts) in enumerate(chunks):
            tone = np.array(np.broadcast_to(tone, len(p)), float)
            at = 0
            for c in counts:
                poly = p[at:at + c]
                n = m._normal(poly)
                mid = poly.mean(0)
                w = Vector(n)
                u = w.orthogonal().normalized()
                v = w.cross(u)
                for i in range(c):
                    q = poly[i] * 0.93 + mid * 0.07
                    key = (*np.round(poly[i], 2), *np.round(n, 1))
                    if key not in known:
                        start = Vector(q) + w * 0.012
                        hit = 0.0
                        for a, b, z in dirs:
                            got = tree.ray_cast(start, u * a + v * b + w * z, reach)
                            if got[0] is not None:
                                hit += 1.0 - got[3] / reach * 0.6
                        known[key] = 1.0 - depth * min(1.0, hit / rays * 1.5)
                    tone[at + i] *= known[key] * (1.0 + light * n[1])
                at += c
            chunks[k] = (p, uv, tone, counts)
    return part


def finish(part, name, hooks=()):
    """v2's finish plus UV2 for hanging things. `hooks` = (x, y of the hook, z, reach, phase)."""
    ob = part.finish(name)
    if hooks:
        p = np.concatenate([p for chunks in part.chunks.values() for p, _, _, _ in chunks])
        swing = np.zeros((len(p), 2))
        for x, y, z, reach, phase in hooks:
            near = (np.hypot(p[:, 0] - x, p[:, 2] - z) < reach) & (p[:, 1] < y) & (swing[:, 1] == 0)
            swing[near, 0] = y - p[near, 1]
            swing[near, 1] = phase
        swing[:, 1] = 1.0 - swing[:, 1]                            # glTF flips v; leave the game with 0 = doesn't swing
        layer = ob.data.uv_layers.new(name="Swing")
        layer.data.foreach_set("uv", swing.astype(np.float32).ravel())
    return ob


def export(path):
    for ob in bpy.data.objects:
        if ob.type == "MESH" and len(ob.data.color_attributes):
            ob.data.color_attributes.active_color = ob.data.color_attributes[0]
            ob.data.color_attributes.render_color_index = 0
            ob.data.uv_layers.active_index = 0
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_apply=True, export_vertex_color="ACTIVE",
                              export_all_vertex_colors=False)
