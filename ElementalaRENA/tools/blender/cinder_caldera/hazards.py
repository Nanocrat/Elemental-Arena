"""Cinder Caldera hazard models: the lava risen over its banks (also the crust it cools into), a lava bomb's rock
and the plate of crust Water makes.

Run:
  blender -b --factory-startup --python tools/blender/cinder_caldera/hazards.py -- <project_root>
Writes assets/environments/cinder_caldera/caldera_hazards.glb. Materials get their shaders in scripts/arena/cinder_caldera/caldera_art.gd.
"""

import json
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.geometry import delaunay_2d_cdt

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import importlib.util  # noqa: E402

_spec = importlib.util.spec_from_file_location("caldera_art_module", os.path.join(HERE, "art.py"))
art = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(art)
g, k = art.g, art.k

# Same numbers as CinderEruption: just above the dipped banks, so the rising floor cuts a natural shoreline.
LEVEL, REACH = -0.22, 3.6


def along_course(x, z):
    """(metres across, metres along, flow direction, distance) of a point beside the west channel's centre line."""
    best, run = None, 0.0
    last = len(g.COURSE) - 2
    for i, (a, b) in enumerate(zip(g.COURSE, g.COURSE[1:])):
        way = Vector((b[0] - a[0], b[1] - a[1]))
        length = way.length
        way /= length
        t = max(0.0, (x - a[0]) * way.x + (z - a[1]) * way.y)
        if i < last:                                             # past the pool's end the pattern just runs on
            t = min(t, length)
        dx, dz = x - a[0] - way.x * t, z - a[1] - way.y * t
        d = math.hypot(dx, dz)
        if best is None or d < best[3]:
            best = (dz * way.x - dx * way.y, run + t, way, d)
        run += length
    return best


def build_sheet(side, tag):
    """Flat sheet over the channel and its spill. Colour b = 1 over the channel, falling to 0 at the furthest spill."""
    edge = [Vector(p) for p in g.outline(REACH)]
    xs, zs = [p.x for p in edge], [p.y for p in edge]
    grid = [Vector((x, z)) for x in range(math.floor(min(xs)), math.ceil(max(xs)) + 1) for z in range(math.floor(min(zs)), math.ceil(max(zs)) + 1)
            if g.lava_edge(x, z) < REACH - 0.4]
    points, _, faces, *_ = delaunay_2d_cdt(edge + grid, [], [list(range(len(edge)))], 1, 1e-4)
    bm = bmesh.new()
    layer, uv = bm.loops.layers.float_color.new("Col"), bm.loops.layers.uv.new("UVMap")
    verts, colour, place = [], {}, {}
    for p in points:
        v = bm.verts.new(k.to_blender(p.x * side, LEVEL, p.y * side))
        off, run, way, _d = along_course(p.x, p.y)
        colour[v] = (way.x * side * 0.5 + 0.5, way.y * side * 0.5 + 0.5, 1.0 - max(0.0, min(1.0, g.lava_edge(p.x, p.y) / REACH)), 1.0)
        place[v] = (off, run)
        verts.append(v)
    for face in faces:
        f = bm.faces.new([verts[i] for i in face])
        f.normal_update()
        if f.normal.z < 0:
            f.normal_flip()
        for loop in f.loops:
            loop[layer] = colour[loop.vert]
            loop[uv].uv = place[loop.vert]
    ob = k.new_object("HZ_LavaRisen_" + tag, bm, "Caldera_LavaRisen", smooth=True)
    ob.data.color_attributes.active_color_index = 0
    return ob


def build_plate(rng):
    """Water's crossing: a slab of close-set basalt tops, 5.8 m across the lava (x) by 4.2 m, top at the origin."""
    rock = art.Rock()
    r = 0.55
    for j in range(-3, 4):
        for i in range(-4, 5):
            x, z = (i + 0.5 * (j % 2)) * r * art.ROOT3, j * r * 1.5
            if (abs(x) / 3.2) ** 4 + (abs(z) / 2.4) ** 4 > 1.0:
                continue
            rock.add(art.column(x, z, r * 0.98, -0.5, rng.uniform(-0.05, 0.0), math.pi / 6, rng, drum=(3, 4), wobble=0.0, tilt=0.03),
                     rng.uniform(0.2, 0.6), rng.random(), 0.8)
    return rock.build("HZ_Plate")


def build_bomb(rng):
    rock = art.Rock()
    rock.add(art.valley.placed_boulder(rng, 0.0, 0.0, 0.0, 1.0, 1.0, 22), 0.4, 0.4)
    return rock.build("HZ_Bomb")


def main():
    root = sys.argv[sys.argv.index("--") + 1]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rng = np.random.default_rng(41)
    made = [build_sheet(1.0, "W"), build_sheet(-1.0, "E"), build_plate(rng), build_bomb(rng)]
    k.export(os.path.join(root, "assets", "environments", "cinder_caldera", "caldera_hazards.glb"), made)
    for ob in made:
        box = [ob.matrix_world @ Vector(c) for c in ob.bound_box]
        print("HAZARD", ob.name, k.triangles([ob]), [round(max(c[i] for c in box) - min(c[i] for c in box), 2) for i in range(3)], round(min(c.z for c in box), 2))


if __name__ == "__main__":
    main()
