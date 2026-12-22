"""Everything that grows (or stands) around the Grand Dojo: maples, garden rocks, the mountain it sits on, far ranges.

Run:
  blender -b --factory-startup --python tools/blender/grand_dojo_v2/garden.py -- <project_root>
Writes assets/environments/grand_dojo_v2/dojo_garden.glb. Uses the Verdant Valley's modelling kit; the shrubs, ferns
and wild trees themselves are the valley's own plants. Empties PUT_<Plant>_<n> say where DojoArt plants them.
"""

import json
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector, noise

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "verdant_valley"))
import art as valley  # noqa: E402
import kit as k  # noqa: E402
import layout as L  # noqa: E402
from court import BEDS, CX, Z1  # noqa: E402
from court import Y as CY  # noqa: E402

_count = {}


def put(kind, x, y, z, size=1.0, yaw=0.0):
    _count[kind] = _count.get(kind, 0) + 1
    e = bpy.data.objects.new("PUT_%s_%03d" % (kind, _count[kind]), None)
    e.location = k.to_blender(x, y, z)
    e.rotation_euler = (0, 0, math.radians(yaw))
    e.scale = (size,) * 3
    bpy.context.scene.collection.objects.link(e)


def maple(rng):
    """A garden maple, 7 m high and wide: a leaning double trunk and flat leaf pads in layers."""
    pads = ((0.2, 0.6, 6.6, 1.5), (1.3, 1.9, 5.9, 1.45), (2.6, 1.7, 6.1, 1.4), (3.9, 2.1, 5.5, 1.45), (5.2, 1.8, 5.8, 1.4),
            (0.6, 3.1, 4.7, 1.3), (1.9, 3.3, 4.3, 1.25), (3.2, 3.2, 4.6, 1.3), (4.5, 3.4, 4.1, 1.25), (5.7, 3.0, 4.5, 1.2))
    trunk = k.spline([(0, -0.3, 0, 0.5), (0.05, 0.5, 0, 0.34), (0.3, 1.7, 0.1, 0.27), (0.1, 3.1, 0.25, 0.22), (0.0, 4.6, 0.1, 0.15), (0.1, 6.0, 0, 0.06)], 4)
    limbs = [trunk, k.spline([(0.2, 1.3, 0.05, 0.22), (-0.6, 2.5, -0.3, 0.17), (-1.1, 3.6, -0.5, 0.1), (-1.5, 4.6, -0.6, 0.04)], 4)]
    for a in (0.3, 2.2, 4.1):
        limbs.append(k.spline([(0, 0.5, 0, 0.26), (math.cos(a) * 0.5, 0.12, math.sin(a) * 0.5, 0.16), (math.cos(a) * 1.0, -0.15, math.sin(a) * 1.0, 0.06)], 3))
    masses = []
    for a, reach, y, r in pads:
        x, z = math.cos(a) * reach, math.sin(a) * reach
        masses.append((x, y, z, r))
        if reach > 1:
            limbs.append(k.spline([(0.1, y * 0.55, 0.12, 0.13), (x * 0.45, y * 0.82, z * 0.45, 0.085), (x * 0.95, y - 0.25, z * 0.95, 0.03)], 3))
    wood = k.fuse([k.tube(q, 8, rng, 0.05) for q in limbs], "Maple_Wood", 0.075, 3, 1500)
    k.limb_uv(wood, limbs, 1.5)
    wood.data.shade_smooth()
    leaves, core = k.foliage(masses, rng, 36.0, 1.15, "Maple_Leaves", crown=(0, 4.2, 0))
    for ob in (leaves, core):                                      # flat pads instead of balls
        for v in ob.data.vertices:
            near = min(masses, key=lambda m: (m[0] - v.co.x) ** 2 + (m[2] + v.co.y) ** 2 + (m[1] - v.co.z) ** 2)
            v.co.z = near[1] + (v.co.z - near[1]) * 0.62
    core.data.materials[0].name = "Dojo_MapleCore"
    leaves.data.materials[0].name = "Dojo_Maple"
    return [wood, leaves, core]


def rocks(rng):
    """Garden stones: round the pond, one group on each moss bed and two in the raked gravel."""
    parts, tones = [], []

    def stone(x, z, r, h, flat=0.0):
        bm = k.boulder(rng, 16, flat)
        bm.transform(Matrix.Translation(k.to_blender(x, CY + 3.0 - 0.12, z)) @ Matrix.Rotation(rng.uniform(0, 6.28), 4, "Z") @ Matrix.Diagonal(Vector((r, r * rng.uniform(0.7, 1.0), h, 1.0))))
        parts.append(bm)
        tones.append((rng.uniform(0.35, 0.85), rng.random(), 0.0, 1.0))

    ring = L.pond_ring(1.03)
    for i in range(24):
        x, z = ring[i]
        if rng.random() < 0.78:
            r = rng.uniform(0.35, 0.62) * (1.45 if x < -21 else 1.0)
            stone(x + rng.uniform(-0.1, 0.1), z + rng.uniform(-0.1, 0.1), r, r * rng.uniform(0.45, 0.8), 0.55 if x > -21 else 0.0)
    stone(-24.3, 47.6, 1.0, 1.7), stone(-25.4, 48.6, 0.7, 1.0), stone(-20.4, 54.2, 0.5, 0.5)
    for (x, z) in L.TREES:
        s = 1 if x > 0 else -1
        stone(x + s * 1.9, z + 1.2, 0.7, 0.85), stone(x + s * 1.2, z + 1.9, 0.4, 0.4), stone(x - s * 1.6, z - 1.3, 0.45, 0.35, 0.6)
    for x, z, r, h in ((-17.5, 38.8, 0.75, 1.25), (-16.5, 39.5, 0.5, 0.5), (18.0, 38.6, 0.8, 1.0), (19.1, 39.2, 0.45, 0.6), (17.3, 39.6, 0.35, 0.3)):
        stone(x, z, r, h)
    ob = k.merge("ART_DecoSolid_Rocks", parts, "Verdant_Rock", tones)
    ob.location.z = -3.0
    return ob


def land_y(x, z):
    """The mountain top: level round the compound, climbing behind it, falling away in front of the overlook."""
    out = max(abs(x) - 44.0, -38.0 - z, z - 69.5, 0.0)
    n = noise.noise(Vector((x * 0.03, z * 0.03, 4.0))) + 0.4 * noise.noise(Vector((x * 0.09, z * 0.09, 9.0)))
    base = CY - 0.25
    if out <= 0:
        return base - 0.1
    north = max(0.0, -36.0 - z)
    south = max(0.0, z - 69.5)
    side = max(0.0, abs(x) - 50.0)
    ease = min(1.0, out / 14.0)
    y = base + 0.62 * north ** 1.02 - 0.95 * south ** 1.05 + (0.32 * side if z < 40 else 0.32 * side * max(0.0, 1 - (z - 40) / 40)) + n * 3.2 * ease
    return max(y, -70.0 + n * 6)


def land():
    xs = np.concatenate([np.arange(-190, -44, 7.0), [-44, 44], np.arange(51, 191, 7.0)])
    xs = np.unique(np.concatenate([xs, np.arange(-44, 45, 8.0)]))
    zs = np.unique(np.concatenate([np.arange(-150, -38, 7.0), np.arange(-38, 70, 9.0), np.arange(69.5, 260, 5.5)]))
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    col = bm.loops.layers.float_color.new("Col")
    grid = [[bm.verts.new(k.to_blender(x, land_y(x, z), z)) for z in zs] for x in xs]
    for i in range(len(xs) - 1):
        for j in range(len(zs) - 1):
            f = bm.faces.new((grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j]))
            f.normal_update()
            if f.normal.z < 0:
                f.normal_flip()
            for loop in f.loops:
                loop[uv].uv = (loop.vert.co.x / 7.0, loop.vert.co.y / 7.0)
                loop[col] = (0.44, 0.44, 0.44, 1.0)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    ob = k.new_object("ART_Land_NoShadow", bm, "Dojo_Moss", smooth=True)
    return ob


def plant(rng):
    for i, (x, z) in enumerate(L.TREES):
        put("Maple", x, CY, z, 1.0, 97 * i)
        cx, cz = np.mean(BEDS[i], 0)
        for n in range(46):                                        # ferns, tufts and clipped shrubs on the moss
            a, r = rng.uniform(0, math.tau), math.sqrt(rng.random()) * 0.95
            edge = BEDS[i][int(a / math.tau * len(BEDS[i])) % len(BEDS[i])]
            px, pz = cx + (edge[0] - cx) * r, cz + (edge[1] - cz) * r
            if math.hypot(px - x, pz - z) < 0.9:
                continue
            kind = "Fern" if n % 4 == 0 else "Grass"
            put(kind, px, CY + 0.02, pz, rng.uniform(0.55, 0.95), rng.uniform(0, 360))
        s = 1 if x > 0 else -1
        put("Bush", x + s * 2.4, CY, z - 0.9, 1.25, rng.uniform(0, 360)), put("Bush", x - s * 0.6, CY, z + (2.0 if z < 50 else -2.1), 0.95, rng.uniform(0, 360))
    ring = L.pond_ring(1.0)
    for i in list(range(8, 16)) + [20, 3]:
        x, z = ring[i]
        put("Reeds", x + 0.35, CY - 0.25, z, rng.uniform(0.6, 0.95), rng.uniform(0, 360))
    for x, z, s in ((-26.6, 47.2, 1.2), (-27.4, 51.0, 1.4), (-26.9, 55.6, 1.15), (-14.0, 59.3, 0.9), (13.5, 44.2, 0.8), (27.6, 47.0, 1.3), (27.7, 53.5, 1.2), (27.6, 58.0, 1.0),
                    (-10.6, 65.6, 1.1), (10.6, 65.6, 1.1), (-14.5, 65.8, 0.85), (14.5, 65.8, 0.85), (-13.4, 33.2, 1.1), (13.4, 33.2, 1.1), (-16.4, 32.9, 0.85), (16.4, 32.9, 0.85)):
        put("Bush", x, CY, z, s, rng.uniform(0, 360))
    placed = []
    tries = 0
    while len(placed) < 330 and tries < 20000:                      # the forest around the walls and down the slope
        tries += 1
        x, z = rng.uniform(-120, 120), rng.uniform(-110, 165)
        if abs(x) < 47 and -42 < z < 73 or abs(x) < 20 and 70 < z < 104:
            continue
        near = max(abs(x) - 44, -40 - z, z - 95, 0)
        if rng.random() > math.exp(-near / 70) or any((x - a) ** 2 + (z - b) ** 2 < 26 for a, b in placed):
            continue
        placed.append((x, z))
        put("Maple" if rng.random() < 0.34 else "Tree", x, land_y(x, z) - 0.3, z, rng.uniform(1.1, 1.75), rng.uniform(0, 360))


def main():
    root = sys.argv[sys.argv.index("--") + 1]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rng = np.random.default_rng(23)
    objects = [*maple(rng), rocks(rng), land()]
    far = valley.build_far(rng)
    for ob in far:
        ob.scale = (1.55, 1.55, 1.25)
        ob.location = k.to_blender(0, -34.0, 40)
    plant(rng)
    objects += far + [o for o in bpy.data.objects if o.name.startswith("PUT_")]
    k.export(os.path.join(root, "assets", "environments", "grand_dojo_v2", "dojo_garden.glb"), objects)
    print("GARDEN_REPORT " + json.dumps({o.name: k.triangles([o]) for o in objects if o.type == "MESH"}), _count)


main()
