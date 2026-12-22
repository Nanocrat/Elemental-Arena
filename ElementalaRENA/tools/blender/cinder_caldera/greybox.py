"""Cinder Caldera greybox: the gameplay blockout of the reworked caldera at real size.

A crater with an open middle floor, a lava channel down each side and a raised terrace beyond each. One half
is described here; both() builds it and its half turn, so the sides are equal. Flat-coloured GB_* meshes, plus
empties Godot reads as markers: SPAWN_*, VIEW_* reachability probes, VENT_##, COLUMN_##, ARCH_##, CLIFF_## and
LAVA_W_## / LAVA_E_## (the channels' centre lines, lavafall first).

All numbers are in GODOT coordinates (x east, y up, z south, metres). Mesh helpers come from the valley's greybox.

Run:
  blender -b --factory-startup --python tools/blender/cinder_caldera/greybox.py -- <project_root> [render_dir]
Brief: Documentation/03 - Gameplay Systems/Cinder Caldera.md
"""

import importlib.util
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector, noise
from mathutils.geometry import delaunay_2d_cdt

_spec = importlib.util.spec_from_file_location(
    "valley_greybox", os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "verdant_valley", "greybox.py"))
vg = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(vg)
vg.COLOURS.update({"GB_Floor": (0.42, 0.39, 0.44), "GB_Wall": (0.23, 0.21, 0.28), "GB_Bed": (0.2, 0.1, 0.08), "GB_Terrace": (0.5, 0.46, 0.52),
                   "GB_Stair": (0.62, 0.56, 0.5), "GB_Cover": (0.33, 0.3, 0.38), "GB_Landmark": (0.18, 0.16, 0.22),
                   "GB_Lava": (0.85, 0.22, 0.07), "GB_Vent": (0.55, 0.75, 0.72), "GB_Hazard": (0.5, 0.36, 0.2)})

# ------------------------------------------------------------------ layout (west half)
RADII = (38.0, 39.5, 37.5, 38.5, 39.0, 37.5, 39.0)      # crater corners, repeated for the other half
CLIFF_FOOT = [(RADII[i % 7] * math.cos(math.tau * i / 14), RADII[i % 7] * math.sin(math.tau * i / 14)) for i in range(14)]
CLIFF_RUN, CLIFF_TOP, PLATEAU = 2.5, 19.0, 14.0
GRID_HALF, GRID_STEP = 46, 2
LAVA_Y, BED_Y = -0.75, -1.3
LAVA_HALF, POOL_HALF, POOL_BLEND = 2.5, 3.5, 6.0        # the channel widens into its pool over the last metres
BANK = 0.6                                             # sheer: nobody walks in or out
SPILL, SPILL_DIP = 3.0, 0.3                            # the strip an eruption floods lies a little lower
COURSE_POINTS = [(-25.0, -43.0), (-23.0, -37.0), (-21.0, -29.0), (-17.0, -20.0), (-15.0, -8.0), (-15.0, 4.0), (-17.0, 12.0), (-19.0, 16.0)]
TERRACE_Y = 3.5
RAMP = (-28.0, -23.3, 12.0, 21.5)                      # x0, x1, top z, foot z
ARCH = (-9.0, -4.0, 1.9)                               # foot x, z, half width; it ends flush with the terrace edge
COLUMNS = ((-10.5, -13.0), (-10.5, 3.0))
COLUMN_R, COLUMN_H = 1.1, 9.0
VENTS = ((-8.0, 9.0), (-10.0, -20.0))
ROCKS = ((-4.5, -7.0, 1.5, 1.2), (-4.0, 11.0, 1.5, 1.2), (-25.0, -4.0, 1.5, 1.2))
SPIRE = (0.0, -46.0, 6.0, 36.0)
FFA = ((0.0, 17.0), (-26.0, -12.0), (-26.0, 4.0), (-14.0, 27.0))
TEAM = ((0.0, 22.0), (-6.0, 24.0), (6.0, 24.0))
VIEWS = {"Terrace": (-29.0, 0.0), "Overlook": (-31.0, 16.0), "RampFoot": (-25.6, 23.5), "Fall": (-13.0, -28.0), "PoolSide": (-13.0, 19.0)}


def catmull(points, steps=6):
    out = []
    for i in range(1, len(points) - 2):
        p = [Vector(q) for q in points[i - 1:i + 3]]
        for k in range(steps):
            t = k / steps
            v = 0.5 * (2 * p[1] + (p[2] - p[0]) * t + (2 * p[0] - 5 * p[1] + 4 * p[2] - p[3]) * t * t
                       + (3 * p[1] - p[0] - 3 * p[2] + p[3]) * t ** 3)
            out.append((v.x, v.y))
    return out + [points[-2]]


COURSE = catmull(COURSE_POINTS + [(-20.5, 19.0)])


def turned(points, side):
    return [(x * side, z * side) for x, z in points]


def lava_half(x, z):
    """Half width of the west channel at a point of its centre line."""
    end = COURSE[-1]
    return POOL_HALF - (POOL_HALF - LAVA_HALF) * min(1.0, math.hypot(x - end[0], z - end[1]) / POOL_BLEND)


def lava_edge(x, z):
    """Metres from the nearest lava edge, negative inside (either channel)."""
    best = 1e9
    for px, pz in ((x, z), (-x, -z)):
        d, i, t = vg.closest_on(COURSE, px, pz)
        a, b = COURSE[i], COURSE[i + 1]
        best = min(best, d - lava_half(a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
    return best


def sides(grow):
    """The west channel's two edges, pushed out by `grow`: (middle side, terrace side), lavafall first."""
    inner, outer = [], []
    for i, (x, z) in enumerate(COURSE):
        ax, az = COURSE[max(i - 1, 0)]
        bx, bz = COURSE[min(i + 1, len(COURSE) - 1)]
        length = math.hypot(bx - ax, bz - az)
        nx, nz = (bz - az) / length, -(bx - ax) / length
        w = lava_half(x, z) + grow
        inner.append((x + nx * w, z + nz * w))
        outer.append((x - nx * w, z - nz * w))
    return inner, outer


def outline(grow):
    inner, outer = sides(grow)
    cx, cz = COURSE[-1]
    start = math.atan2(inner[-1][1] - cz, inner[-1][0] - cx)
    w = POOL_HALF + grow
    cap = [(cx + w * math.cos(start + math.pi * k / 10), cz + w * math.sin(start + math.pi * k / 10)) for k in range(1, 10)]
    return inner + cap + outer[::-1]


def height(x, z):
    edge = lava_edge(x, z)
    if edge <= 0.3:                                              # between the bed's outline and the bank's
        return BED_Y
    h = (noise.noise(Vector((x * 0.07, z * 0.07, 5.0))) + noise.noise(Vector((-x * 0.07, -z * 0.07, 5.0)))) * 0.2
    h *= min(1.0, math.hypot(x, z) / 16.0)                       # calm centre
    t = max(0.0, min(1.0, (edge - (SPILL - 0.8)) / 1.4))
    return h * t - SPILL_DIP * (1.0 - t)


# ------------------------------------------------------------------ build

def terrain(step, reach=1e9):
    """Floor points and triangles round the channels' real edges, so the banks are clean lines and not grid steps."""
    points, edges = [], []
    for side in (1.0, -1.0):
        for grow in (0.0, BANK):
            loop = turned(outline(grow), side)
            first = len(points)
            points += loop
            edges += [(first + i, first + (i + 1) % len(loop)) for i in range(len(loop))]
    n = GRID_HALF // step
    for i in range(-n, n + 1):
        for j in range(-n, n + 1):
            x, z = i * step, j * step
            if math.hypot(x, z) < reach and not -0.7 < lava_edge(x, z) < BANK + 0.7:
                points.append((x, z))
    verts, _, faces, *_ = delaunay_2d_cdt([Vector(p) for p in points], edges, [], 0, 1e-4)
    return verts, faces


def build_terrain():
    verts, faces = terrain(GRID_STEP)
    bm = bmesh.new()
    made = [bm.verts.new(vg.to_blender(v.x, height(v.x, v.y), v.y)) for v in verts]
    for face in faces:
        f = bm.faces.new([made[i] for i in face])
        f.normal_update()
        if f.normal.z < 0.0:
            f.normal_flip()
            f.normal_update()
        f.material_index = 1 if f.normal.z < 0.72 else (2 if f.calc_center_median().z < LAVA_Y - 0.3 else 0)
    vg._object("GB_Terrain", bm, "GB_Floor", "GB_Wall", "GB_Bed")


def build_cliffs():
    bm = bmesh.new()
    rows = []
    for i, (x, z) in enumerate(CLIFF_FOOT):
        r = math.hypot(x, z)
        nx, nz = x / r, z / r
        top = CLIFF_TOP + 3.0 * noise.noise(Vector((x * 0.08, z * 0.08, 9.0)))
        rows.append([bm.verts.new(vg.to_blender(x + nx * out, y, z + nz * out)) for out, y in
                     ((-0.2, -2.0), (CLIFF_RUN, top), (CLIFF_RUN + PLATEAU, top + 1.5))])
    for a, b in zip(rows, rows[1:] + rows[:1]):
        for k in (0, 1):
            f = bm.faces.new((a[k], b[k], b[k + 1], a[k + 1]))
            f.material_index = k
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    for f in bm.faces:
        f.normal_update()
        c = f.calc_center_median()
        if f.normal.dot(Vector((-c.x, -c.y, 30.0))) < 0.0:
            f.normal_flip()
    vg._object("GB_Cliff", bm, "GB_Wall", "GB_Terrace")


def slope(role, corners, tops, material="GB_Stair", base=-2.0):
    vg.prism(role, corners, base, tops, material)


def rail(corners, tops):
    slope("GB_Rail", corners, [t + vg.RAIL_H for t in tops], "GB_Cover")


def terrace_shape():
    """Outline of the west terrace, along the lava first; its ramp is not included."""
    x0, x1, z_top, z_foot = RAMP
    edge = [p for p in sides(0.3)[1] if p[1] < z_top and math.hypot(*p) < 41.5]
    wall = [(42.0 * math.cos(math.radians(a)), 42.0 * math.sin(math.radians(a))) for a in (155, 165, 175, 185, 195, 205, 215, 225)]
    return edge, edge + [(edge[-1][0], z_top), (x1, z_top), (x0, z_top), (x0, z_foot), (-36.5, z_foot)] + wall


def build_terrace(side):
    x0, x1, z_top, z_foot = RAMP
    vg.prism("GB_Terrace", turned(terrace_shape()[1], side), -2.0, TERRACE_Y, "GB_Terrace")
    foot = height((x0 + x1) / 2, z_foot) - 0.05
    for a, b, call in ((x0, x1, slope), (x1 - vg.RAIL_T, x1, None)):
        corners = turned([(a, z_top), (b, z_top), (b, z_foot), (a, z_foot)], side)
        tops = [TERRACE_Y, TERRACE_Y, foot, foot]
        if call:
            slope("GB_Ramp", corners, tops)
        else:
            rail(corners, tops)


def arch_top():
    """Where the arch meets the terrace: its innermost edge within the arch's width."""
    _, z, half = ARCH
    return max(x for x, pz in sides(0.3)[1] if abs(pz - z) < half + 1.0)


def build_arch(side):
    """A sloped slab over the lava with a solid foot on the middle floor and a rail each side."""
    foot_x, z, half = ARCH
    top_x = arch_top()
    foot = height(foot_x, z) - 0.05

    def deck(x):
        return foot + (TERRACE_Y - foot) * (x - foot_x) / (top_x - foot_x)
    for name, z0, z1, lift, under, material in (("GB_Arch", z - half, z + half, 0.0, 0.5, "GB_Stair"),
                                                ("GB_Rail", z - half, z - half + vg.RAIL_T, vg.RAIL_H, 0.0, "GB_Cover"),
                                                ("GB_Rail", z + half - vg.RAIL_T, z + half, vg.RAIL_H, 0.0, "GB_Cover")):
        bm = bmesh.new()
        rows = []
        for x in (foot_x, foot_x - 1.6, top_x, top_x - 0.8)[:4 if name == "GB_Arch" else 3]:
            low = -1.0 if x > foot_x - 1.7 and name == "GB_Arch" else min(deck(x), TERRACE_Y - 0.01) - under
            rows.append([bm.verts.new(vg.to_blender(x * side, y, zz * side)) for y, zz in
                         ((low, z0), (min(deck(x), TERRACE_Y - 0.01) + lift, z0), (min(deck(x), TERRACE_Y - 0.01) + lift, z1), (low, z1))])
        for a, b in zip(rows, rows[1:]):
            for k in range(4):
                bm.faces.new((a[k], a[(k + 1) % 4], b[(k + 1) % 4], b[k]))
        bm.faces.new(rows[0])
        bm.faces.new(rows[-1])
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        vg._object(name, bm, material)


def build_fall(side):
    """The lavafall: a sheet leaning with the cliff face it runs down, just proud of it."""
    a, b = CLIFF_FOOT[9], CLIFF_FOOT[10]
    length = math.hypot(b[0] - a[0], b[1] - a[1])
    dx, dz = (b[0] - a[0]) / length, (b[1] - a[1]) / length
    top = 15.0
    bm = bmesh.new()
    loops = []
    for out in (0.6, -1.0):                                      # front, back (metres into the crater)
        loops.append([bm.verts.new(vg.to_blender((a[0] + dx * s - dz * (out - lean)) * side, y, (a[1] + dz * s + dx * (out - lean)) * side))
                      for s, y, lean in ((0.2, BED_Y, 0.0), (4.8, BED_Y, 0.0), (4.3, top, CLIFF_RUN * top / CLIFF_TOP), (0.7, top, CLIFF_RUN * top / CLIFF_TOP))])
    bm.faces.new(loops[0])
    bm.faces.new(loops[1][::-1])
    for i in range(4):
        bm.faces.new((loops[0][i], loops[0][(i + 1) % 4], loops[1][(i + 1) % 4], loops[1][i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    vg._object("GB_LavaFall", bm, "GB_Lava")


def build_half(side, tag, first):
    build_terrace(side)
    build_arch(side)
    bm = bmesh.new()
    face = bm.faces.new([bm.verts.new(vg.to_blender(x, LAVA_Y, z)) for x, z in turned(outline(0.25), side)])
    face.normal_update()
    if face.normal.z < 0.0:
        face.normal_flip()
    bmesh.ops.triangulate(bm, faces=[face])
    vg._object("GB_Lava", bm, "GB_Lava")
    build_fall(side)
    for i, (x, z) in enumerate(turned(COLUMNS, side)):
        vg.prism("GB_Column", vg.ring(x, z, COLUMN_R, 6), -1.0, COLUMN_H, "GB_Hazard")
        vg.marker("COLUMN_%02d" % (first + i), x, height(x, z), z)
    for i, (x, z) in enumerate(turned(VENTS, side)):
        vg.prism("GB_Vent", vg.ring(x, z, 1.4, 8), -0.6, height(x, z) + 0.08, "GB_Vent")
        vg.marker("VENT_%02d" % (first + i), x, height(x, z) + 0.08, z)
    for x, z, r, h in ROCKS:
        x, z = x * side, z * side
        vg.rock("GB_Rock", x, z, r, h, "GB_Cover", TERRACE_Y if abs(x) > 20.0 else height(x, z))

    def high(x, z):
        return TERRACE_Y if abs(x) > 24.0 and in_terrace(x * side, z * side) else height(x, z)
    for name, (x, z) in VIEWS.items():
        x, z = x * side, z * side
        vg.marker("VIEW_%s_%s" % (name, tag), x, high(x, z), z)
    foot_x, z, _ = ARCH
    vg.marker("ARCH_%s" % tag, (foot_x + arch_top()) / 2 * side, (TERRACE_Y - 0.35) / 2, z * side)
    for i, (x, z) in enumerate(turned(FFA, side)):
        vg.marker("SPAWN_FFA_%02d" % (i * 2 + (1 if side > 0 else 2)), x, high(x, z), z)
    for i, (x, z) in enumerate(turned(TEAM, side), start=1):
        vg.marker("SPAWN_TEAM_%s_%02d" % ("A" if side > 0 else "B", i), x, height(x, z), z)
    vg.marker("SPAWN_DUEL_%d" % (1 if side > 0 else 2), 0.0, height(0.0, 17.0), 17.0 * side)
    for i, (x, z) in enumerate(turned(COURSE, side), start=1):
        vg.marker("LAVA_%s_%02d" % (tag, i), x, LAVA_Y, z)


def in_terrace(x, z):
    """True on the west terrace (its ramp not included)."""
    return z < RAMP[2] or (x < RAMP[0] and z < RAMP[3])


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    build_terrain()
    build_cliffs()
    build_half(1.0, "W", 1)
    build_half(-1.0, "E", 3)
    x, z, r, top = SPIRE
    vg.prism("GB_Spire", vg.ring(x, z, r, 6), 8.0, top, "GB_Landmark")
    vg.prism("GB_SpireGlow", vg.ring(x, z, r * 0.6, 6), top, top + 0.6, "GB_Lava")
    for i, (x, z) in enumerate(CLIFF_FOOT, start=1):
        vg.marker("CLIFF_%02d" % i, x, 0.0, z)
    vg.marker("VIEW_Middle", 0.0, height(0.0, 0.0), 0.0)


def validate():
    """Spawns clear of lava and walls, and every marker has its half-turn partner at the same height."""
    empties = {o.name: o.location.copy() for o in bpy.data.objects if o.type == "EMPTY"}
    problems = []
    for name, at in empties.items():
        x, z = at.x, -at.y
        if name.startswith("SPAWN_") and (lava_edge(x, z) < 4.0 or vg.closest_on(CLIFF_FOOT, x, z, True)[0] < 1.5):
            problems.append("spawn " + name)
        if name.startswith(("SPAWN_FFA", "VENT", "COLUMN", "VIEW", "LAVA")) and not any(
                (other - Vector((-at.x, -at.y, at.z))).length < 0.01 for other in empties.values()):
            problems.append("no partner for " + name)
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    return {"meshes": len(meshes), "tris": sum(len(p.vertices) - 2 for o in meshes for p in o.data.polygons),
            "markers": len(empties), "problems": problems}


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    build()
    report = validate()
    out = os.path.join(args[0] if args else os.getcwd(), "assets", "environments", "cinder_caldera", "caldera_greybox.glb")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True, export_apply=True)
    report["glb"] = out
    if len(args) > 1:
        vg.render(args[1])
    print("GREYBOX_REPORT " + json.dumps(report))
    if report["problems"]:
        sys.exit(1)
