"""Verdant Valley plants: one copy of each, scattered in Godot by VerdantArt (MultiMesh).

Run:
  blender -b --factory-startup --python tools/blender/verdant_valley/plants.py -- <project_root>
Writes assets/environments/verdant_valley/verdant_plants.glb. Vertex colour r = light (0 low, 1 top),
g = random; Verdant_Flower meshes carry their real colour instead. UV v = height for blades.
"""

import json
import math
import os
import sys

import bmesh
import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit as k  # noqa: E402

UP = (0.0, 1.0, 0.0)


def linear(*rgb):
    return tuple(((c + 0.055) / 1.055) ** 2.4 if c > 0.04 else c / 12.92 for c in rgb) + (1.0,)


class Blades:
    """Bent, tapering ribbons (grass, stems, reeds, petals)."""

    def __init__(self):
        self.verts, self.faces, self.uvs, self.colours, self.normals = [], [], [], [], []

    def ribbon(self, points, widths, across, colour, normal=UP):
        """A strip through `points`; `across` is the width direction."""
        start = len(self.verts)
        n = len(points)
        for i, (p, w) in enumerate(zip(points, widths)):
            for side in (-0.5, 0.5):
                self.verts.append(np.asarray(p, float) + np.asarray(across, float) * w * side)
                self.uvs.append((side + 0.5, i / (n - 1)))
                self.colours.append(colour if len(colour) == 4 else (*colour, 1.0))
                self.normals.append(normal)
        for i in range(n - 1):
            a = start + i * 2
            self.faces.append((a, a + 1, a + 3, a + 2))

    def grass(self, rng, x, z, height, width, lean, seg=3):
        a = rng.uniform(0, math.tau)
        d = np.array([math.cos(a), 0, math.sin(a)])
        side = np.array([-d[2], 0, d[0]])
        pts = [np.array([x, 0, z]) + d * lean * height * (i / seg) ** 2 + np.array([0, height * (i / seg) * (1 - 0.15 * lean * i / seg), 0]) for i in range(seg + 1)]
        self.ribbon(pts, [width * (1 - (i / seg) ** 1.6 * 0.94) for i in range(seg + 1)], side, (1.0, rng.random(), 0.0))

    def build(self, name, mat):
        me = bpy.data.meshes.new(name)
        me.from_pydata([k.to_blender(*v) for v in self.verts], [], self.faces)
        me.materials.append(k.material(mat))
        idx = np.empty(len(me.loops), np.int32)
        me.loops.foreach_get("vertex_index", idx)
        me.uv_layers.new(name="UVMap").data.foreach_set("uv", np.asarray(self.uvs, np.float32)[idx].ravel())
        k.colour_corners(me, np.asarray(self.colours, np.float32)[idx])
        me.shade_smooth()
        me.normals_split_custom_set_from_vertices([k.to_blender(*n).normalized() for n in self.normals])
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


def tuft(rng, name, blades, height, spread, width):
    b = Blades()
    for _ in range(blades):
        a, r = rng.uniform(0, math.tau), spread * math.sqrt(rng.random())
        b.grass(rng, math.cos(a) * r, math.sin(a) * r, height * rng.uniform(0.6, 1.1), width * rng.uniform(0.8, 1.2), rng.uniform(0.2, 0.65), 2)
    return b.build(name, "Verdant_Grass")


def flower(rng, name, petals, petal, centre, heads, size, height):
    """A clump of small flowers on thin stems with a few leaves at the foot."""
    b = Blades()
    green = linear(0.36, 0.52, 0.2)
    for _ in range(heads):
        a, r = rng.uniform(0, math.tau), rng.uniform(0.03, 0.24)
        x, z, h = math.cos(a) * r, math.sin(a) * r, height * rng.uniform(0.7, 1.15)
        lean = np.array([rng.uniform(-0.06, 0.06), 0, rng.uniform(-0.06, 0.06)])
        top = np.array([x, h, z]) + lean
        b.ribbon([(x, 0, z), np.array([x, h * 0.55, z]) + lean * 0.3, top], [0.014, 0.011, 0.009], (1, 0, 0), green)
        turn = rng.uniform(0, 1)
        for i in range(petals):
            t = turn + math.tau * i / petals
            d, s = np.array([math.cos(t), 0, math.sin(t)]), np.array([-math.sin(t), 0, math.cos(t)])
            tone = rng.uniform(0.88, 1.06)
            b.ribbon([top, top + d * size * 0.6 + np.array([0, size * 0.16, 0]), top + d * size + np.array([0, size * 0.05, 0])],
                     [size * 0.25, size * 0.72, size * 0.3], s, tuple(c * tone for c in petal[:3]))
        for t in (0.0, math.pi / 2):
            d, s = np.array([math.cos(t), 0, math.sin(t)]), np.array([-math.sin(t), 0, math.cos(t)])
            up = np.array([0, size * 0.14, 0])
            b.ribbon([top + up - d * size * 0.2, top + up * 1.5, top + up + d * size * 0.2], [size * 0.2, size * 0.36, size * 0.2], s, centre)
    for _ in range(5):
        a = rng.uniform(0, math.tau)
        d, s = np.array([math.cos(a), 0, math.sin(a)]), np.array([-math.sin(a), 0, math.cos(a)])
        length = rng.uniform(0.12, 0.22)
        b.ribbon([(0, 0.01, 0), d * length * 0.6 + np.array([0, 0.09, 0]), d * length + np.array([0, 0.05, 0])], [0.03, 0.05, 0.008], s, green)
    return b.build(name, "Verdant_Flower")


def fern(rng):
    """Seven arching fronds; each is one bent card of the fern texture."""
    cards = k.Cards()
    for i in range(7):
        a = math.tau * i / 7 + rng.uniform(-0.2, 0.2)
        d, s = np.array([math.cos(a), 0, math.sin(a)]), np.array([-math.sin(a), 0, math.cos(a)])
        length, width = rng.uniform(0.75, 1.05), 0.36
        pts = [d * length * r + np.array([0, h * length, 0]) for r, h in ((0.02, 0.0), (0.3, 0.42), (0.68, 0.55), (1.0, 0.38))]
        for j in range(3):
            p, q = pts[j], pts[j + 1]
            n = np.cross(s, q - p)
            n = n if n[1] > 0 else -n
            n = n / np.linalg.norm(n) * 0.4 + np.array([0, 0.6, 0])
            cards.quad((p + q) / 2, s * width / 2, (q - p) / 2, n / np.linalg.norm(n), (0.35 + 0.2 * j, 0.2 * i % 1, 0, 1), (0, 1 - (3 - j) / 3, 1, 1 - (2 - j) / 3),
                       colour_top=(0.55 + 0.2 * j, 0.2 * i % 1, 0, 1))
    return cards.build("Fern", "Verdant_Fern")


def reeds(rng):
    b = Blades()
    for _ in range(16):
        a, r = rng.uniform(0, math.tau), 0.3 * math.sqrt(rng.random())
        b.grass(rng, math.cos(a) * r, math.sin(a) * r, rng.uniform(0.8, 1.35), 0.05, rng.uniform(0.1, 0.35), 4)
    return b.build("Reeds", "Verdant_Grass")


def tree(rng, name, height, spread, blobs):
    """A valley tree with its trunk at the origin; `blobs` are leaf masses (angle, reach, y, radius)."""
    limbs = [k.spline([(0, -0.4, 0, 0.62), (0, 0.5, 0, 0.42), (0.15, height * 0.35, 0.05, 0.33), (-0.1, height * 0.62, 0, 0.24), (0, height * 0.85, 0, 0.1)], 4)]
    masses = []
    for a, reach, y, radius in blobs:
        tip = (math.cos(a) * reach * spread, y * height, math.sin(a) * reach * spread)
        masses.append((*tip, radius))
        if reach > 0.2:
            base = (0.0, tip[1] * 0.62, 0.0)
            limbs.append(k.spline([(*base, 0.2), (tip[0] * 0.5, tip[1] * 0.78, tip[2] * 0.5, 0.14), (*tip, 0.05)], 3))
    for a in (0.4, 2.3, 4.4):                                    # root flare
        limbs.append(k.spline([(0, 0.7, 0, 0.3), (math.cos(a) * 0.5, 0.18, math.sin(a) * 0.5, 0.2), (math.cos(a) * 1.0, -0.2, math.sin(a) * 1.0, 0.08)], 3))
    wood = k.fuse([k.tube(q, 8, rng, 0.05) for q in limbs], name + "_Wood", 0.09, 3, 900)
    k.limb_uv(wood, limbs, 1.6)
    wood.data.shade_smooth()
    leaves, core = k.foliage(masses, rng, 34.0, 1.15, name + "_Leaves")
    return [wood, leaves, core]


def bush(rng):
    leaves, core = k.foliage([(0, 0.35, 0, 0.62), (0.5, 0.25, 0.2, 0.45), (-0.42, 0.22, -0.25, 0.42)], rng, 95.0, 0.55, "Bush_Leaves")
    return [leaves, core]


def main():
    root = sys.argv[sys.argv.index("--") + 1]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rng = np.random.default_rng(5)
    white, yellow = linear(0.97, 0.95, 0.88), linear(0.98, 0.76, 0.2)
    objects = [
        tuft(rng, "Grass", 9, 0.38, 0.24, 0.045), tuft(rng, "TallGrass", 11, 0.85, 0.28, 0.05), reeds(rng), fern(rng),
        flower(rng, "Daisy", 8, white, yellow, 5, 0.055, 0.32),
        flower(rng, "Bluebell", 5, linear(0.42, 0.45, 0.9), linear(0.96, 0.85, 0.4), 6, 0.05, 0.36),
        flower(rng, "Poppy", 5, linear(0.93, 0.36, 0.24), linear(0.25, 0.16, 0.14), 4, 0.075, 0.4),
        *tree(rng, "TreeRound", 6.6, 1.9, ((0, 0.0, 0.98, 1.7), (0.4, 1.0, 0.76, 1.45), (1.9, 0.95, 0.82, 1.4), (3.2, 1.05, 0.74, 1.5), (4.7, 0.95, 0.8, 1.4))),
        *tree(rng, "TreeTall", 9.5, 1.5, ((0, 0.0, 1.02, 1.3), (1.0, 0.8, 0.84, 1.35), (3.1, 0.85, 0.78, 1.45), (5.0, 0.9, 0.7, 1.5), (2.0, 1.0, 0.6, 1.3), (4.1, 0.9, 0.55, 1.2))),
        *bush(rng),
    ]
    k.export(os.path.join(root, "assets", "environments", "verdant_valley", "verdant_plants.glb"), objects)
    print("PLANTS_REPORT " + json.dumps({o.name: k.triangles([o]) for o in objects}))


main()
