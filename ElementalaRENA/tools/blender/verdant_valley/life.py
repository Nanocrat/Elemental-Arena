"""Verdant Valley's small wildlife: a butterfly and a river fish, both animated by their shaders.

Run:
  blender -b --factory-startup --python tools/blender/verdant_valley/life.py -- <project_root>
Writes assets/environments/verdant_valley/verdant_life.glb (LIFE_Butterfly, LIFE_Fish) and
build/verdant_valley/life.png. Both face -z in Godot. Drawn larger than life so they read at fighting distance.
"""

import json
import math
import os
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bird as b  # noqa: E402
import kit as k  # noqa: E402

DARK, WHITE = b.linear((0.13, 0.10, 0.14)), b.linear((1.0, 0.98, 0.94))
ORANGE, EMBER, PEARL, FIN = (b.linear(c) for c in ((0.98, 0.50, 0.14), (0.86, 0.28, 0.10), (1.0, 0.95, 0.86), (1.0, 0.78, 0.50)))


def butterfly():
    """Wings lie flat at rest; the shader folds them about the body (x = 0). White parts take the instance's tint."""
    m = b.Mesh()
    fore = ((0.0, -0.045), (0.05, -0.115), (0.115, -0.145), (0.15, -0.115), (0.14, -0.06), (0.10, -0.012), (0.0, 0.012))
    hind = ((0.0, -0.01), (0.095, -0.012), (0.122, 0.035), (0.108, 0.085), (0.07, 0.118), (0.038, 0.085), (0.0, 0.035))
    for s in (-1, 1):
        for outline, lift, spot in ((fore, 0.004, (0.112, -0.105)), (hind, 0.0, (0.085, 0.07))):
            edge = np.array([(x * s, lift, z) for x, z in outline])
            heart = np.array([outline[3][0] * 0.42 * s, lift, (outline[0][1] + outline[3][1]) * 0.5])
            inner = heart + (edge - heart) * 0.74
            n = len(edge)
            m.add([heart], [], WHITE, "all")
            start = len(m.verts) - 1
            m.add(list(inner) + list(inner) + list(edge), [(i + n, i + n + 1, i + 2 * n + 1, i + 2 * n) for i in range(n - 1)], [WHITE] * n + [DARK] * 2 * n, "all")
            m.faces += [(start, start + 1 + i, start + 1 + (i + 1) % n) for i in range(n)]
            at = np.array([spot[0] * s, lift + 0.002, spot[1]])
            m.add([at + 0.011 * np.array([math.cos(a), 0, math.sin(a)]) for a in np.linspace(0, math.tau, 6)[:-1]], [(0, 1, 2, 3, 4)], WHITE, "all")
    m.rings([[(math.cos(math.tau * i / 5) * r, math.sin(math.tau * i / 5) * r, z) for i in range(5)] for z, r in ((0.075, 0.002), (0.02, 0.008), (-0.04, 0.011), (-0.075, 0.008), (-0.09, 0.002))], DARK, "all")
    return m


def fish():
    """A golden valley carp about 0.6 m long; the shader swings it from the head back."""
    m = b.Mesh()
    n = 10
    path = ((-0.30, 0.0, 0.006, 0.008), (-0.265, 0.002, 0.034, 0.036), (-0.19, 0.006, 0.054, 0.064), (-0.08, 0.008, 0.06, 0.08), (0.05, 0.004, 0.047, 0.066), (0.16, 0.0, 0.024, 0.036), (0.215, 0.0, 0.01, 0.024))
    cols = []
    for z, *_ in path:
        for i in range(n):
            up = math.sin(math.tau * i / n)
            cols.append(PEARL if up < -0.35 else EMBER if up > 0.75 and -0.2 < z < 0.1 else PEARL if -0.06 < z < 0.06 and up < 0.6 else ORANGE)
    m.rings([[(math.cos(math.tau * i / n) * w, y + math.sin(math.tau * i / n) * h, z) for i in range(n)] for z, y, w, h in path], cols, "all")
    m.add([(0, 0.02, 0.19), (0, -0.02, 0.19), (0, 0.105, 0.33), (0, 0.0, 0.27), (0, -0.095, 0.32)], [(0, 2, 3), (0, 3, 1), (1, 3, 4)], [ORANGE, ORANGE, FIN, FIN, FIN], "all")
    m.add([(0, 0.08, -0.12), (0, 0.145, -0.03), (0, 0.11, 0.08), (0, 0.06, 0.09)], [(0, 1, 2, 3)], [ORANGE, FIN, FIN, ORANGE], "all")
    for s in (-1, 1):
        m.add([(s * 0.045, -0.03, -0.16), (s * 0.13, -0.05, -0.07), (s * 0.10, -0.05, -0.03), (s * 0.05, -0.04, -0.10)], [(0, 1, 2, 3)], [ORANGE, FIN, FIN, ORANGE], "all")
        eye = np.array([s * 0.046, 0.02, -0.235])
        m.add([eye + 0.011 * np.array(d) for d in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1))],
              [(0, 2, 4), (2, 1, 4), (1, 3, 4), (3, 0, 4), (2, 0, 5), (1, 2, 5), (3, 1, 5), (0, 3, 5)], DARK, "all")
    return m


def build(m, name, mat):
    me = bpy.data.meshes.new(name)
    me.from_pydata([k.to_blender(*v) for v in m.verts], [], m.faces)
    me.materials.append(k.material(mat))
    me.materials[0].use_backface_culling = False
    idx = np.empty(len(me.loops), np.int32)
    me.loops.foreach_get("vertex_index", idx)
    k.colour_corners(me, np.asarray(m.colours, np.float32)[idx])
    me.uv_layers.new(name="UVMap")
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def main():
    root = sys.argv[sys.argv.index("--") + 1]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    parts = [build(butterfly(), "LIFE_Butterfly", "Verdant_Butterfly"), build(fish(), "LIFE_Fish", "Verdant_Fish")]
    parts[1].data.shade_smooth()
    k.export(os.path.join(root, "assets", "environments", "verdant_valley", "verdant_life.glb"), parts)
    parts[0].location = k.to_blender(-0.35, 0, 0)
    parts[1].location = k.to_blender(0.25, 0, 0)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.color_type, scene.display.shading.light = "VERTEX", "STUDIO"
    scene.render.resolution_x, scene.render.resolution_y = 900, 500
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.location = k.to_blender(0.7, 0.9, -0.9)
    cam.rotation_euler = (k.to_blender(0, 0, 0) - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = os.path.join(root, "build", "verdant_valley", "life.png")
    bpy.ops.render.render(write_still=True)
    print("LIFE_REPORT " + json.dumps({p.name: k.triangles([p]) for p in parts}))


main()
