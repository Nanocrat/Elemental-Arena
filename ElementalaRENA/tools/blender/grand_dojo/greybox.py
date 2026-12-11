"""Grand Dojo greybox: the gameplay blockout of the whole map at real size (stage 3).

Flat-coloured blocks per surface role (GB_* materials), plus empties Godot reads as markers:
  SPAWN_DUEL_1/2, SPAWN_FFA_01..08, SPAWN_TEAM_A_01..03, SPAWN_TEAM_B_01..03,
  HAZARD_Brazier_##, INTERACT_Gong_01, and VIEW_* points used by dojo_test for reachability.
Breakable racks are meshes named GB_Break_Rack_## so the props stage can swap them.

All layout numbers are in GODOT coordinates (x east, y up, z south, metres) and converted to
Blender (x, -z, y) in one place, so the brief, the builder and the test share one frame.

Run:
  blender -b --factory-startup --python tools/blender/grand_dojo/greybox.py -- <project_root> [render_dir]
Writes assets/environments/grand_dojo/dojo_greybox.glb and, with render_dir, preview PNGs.
Brief: Documentation/03 - Gameplay Systems/Grand Dojo.md
"""

import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

# ------------------------------------------------------------------ layout (Godot coordinates)
HALL_X = 32.0            # hall interior half width
HALL_N, HALL_S = -38.0, 30.0
WALL_T = 1.0
HALL_H = 16.0
FLOOR = 22.0             # central fighting floor half size
FLOOR_Y = 1.0
DAIS = (-12.0, 12.0, -32.0, -27.0)
DAIS_Y = 1.5
T1_Y, T2_Y, SLAB = 4.5, 9.0, 0.5
BAL_IN = 26.0            # inner edge of the side balconies
T1_N_IN = -32.0          # inner edge of the north balcony
T2 = (-14.0, 14.0, HALL_N, -34.0)
HALL_DOORS = (-14.0, 0.0, 14.0)
DOOR_W, DOOR_H = 4.0, 3.5
TRAIN = (33.0, 43.0, -26.0, 18.0)   # east training hall interior (x0, x1, z0, z1); west mirrors
TRAIN_H = 7.0
MAIN_DOOR_HALF, MAIN_DOOR_H = 6.0, 8.0
COURT = (-30.0, 30.0, 31.0, 67.0)    # v2 (owner 2026-12-10): a bit bigger, with a rear gate exit
COURT_Y = -1.5
GATE_HALF = 4.0                       # rear gate opening half width (also the path's half width)
PATH_Z = (68.0, 80.0)                 # stone path from the rear gate to the overlook
TERRACE = (-14.0, 14.0, 80.0, 94.0)   # overlook terrace (x0, x1, z0, z1)
POND = (-19.0, 61.8, 4.0)             # courtyard pond: centre x, z and mean radius (shallow, walkable)
PLATFORM = (-10.0, 10.0, 39.5, 56.0)  # wooden practice platform (visual), lanterns at its corners
COURT_LANTERNS = ((-11.3, 38.8), (11.3, 38.8), (-11.3, 56.7), (11.3, 56.7))
COURT_TREES = ((-26.0, 37.5), (26.0, 37.5), (-27.0, 54.5), (26.0, 63.0))   # clear of walls, lanterns and the pond
BOUNDARY_H = 10.0                     # invisible boundary walls (the greybox is hidden in game)

COLOURS = {
    "GB_Floor": (0.46, 0.34, 0.25), "GB_Arena": (0.66, 0.5, 0.33), "GB_Wall": (0.78, 0.74, 0.68),
    "GB_Stair": (0.42, 0.55, 0.72), "GB_Balcony": (0.62, 0.56, 0.44), "GB_Pillar": (0.62, 0.18, 0.14),
    "GB_Rail": (0.75, 0.32, 0.22), "GB_Cover": (0.34, 0.6, 0.4), "GB_Hazard": (1.0, 0.5, 0.1),
    "GB_Landmark": (0.5, 0.5, 0.62), "GB_Ground": (0.52, 0.52, 0.46), "GB_OOB": (0.3, 0.3, 0.33),
    "GB_Boundary": (0.85, 0.2, 0.75),
}

_mats = {}
_count = {}


def to_blender(x, y, z):
    return Vector((x, -z, y))


def mat(name):
    if name not in _mats:
        m = bpy.data.materials.new(name)
        c = COLOURS[name]
        m.use_nodes = True
        m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*c, 1.0)
        m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.9
        m.diffuse_color = (*c, 1.0)
        _mats[name] = m
    return _mats[name]


def _name(role):
    _count[role] = _count.get(role, 0) + 1
    return "%s_%02d" % (role, _count[role])


def _object(name, bm, material):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat(material))
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def box(role, x0, x1, y0, y1, z0, z1, material, name=None):
    """Axis-aligned block from Godot min/max corners."""
    bm = bmesh.new()
    lo, hi = to_blender(min(x0, x1), min(y0, y1), max(z0, z1)), to_blender(max(x0, x1), max(y0, y1), min(z0, z1))
    vs = [bm.verts.new((x, y, z)) for z in (lo.z, hi.z) for y in (lo.y, hi.y) for x in (lo.x, hi.x)]
    for f in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
        bm.faces.new([vs[i] for i in f])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _object(name or _name(role), bm, material)


def ramp(role, x0, x1, z0, z1, y_base, y_low, y_high, axis, material):
    """Solid wedge: the top rises from y_low at the min end to y_high at the max end along `axis`
    ('x' or 'z'; pass y_low > y_high to descend). Greybox stairs are ramps (final art adds steps
    over a hidden slope collider)."""
    bm = bmesh.new()
    def top(x, z):
        t = (x - x0) / (x1 - x0) if axis == "x" else (z - z0) / (z1 - z0)
        return y_low + (y_high - y_low) * t
    corners = [(x0, z0), (x1, z0), (x1, z1), (x0, z1)]
    bottom = [bm.verts.new(to_blender(x, y_base, z)) for x, z in corners]
    upper = [bm.verts.new(to_blender(x, max(top(x, z), y_base + 0.01), z)) for x, z in corners]
    bm.faces.new(bottom[::-1])
    bm.faces.new(upper)
    for i in range(4):
        j = (i + 1) % 4
        bm.faces.new((bottom[i], bottom[j], upper[j], upper[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _object(_name(role), bm, material)


def marker(name, x, y, z):
    e = bpy.data.objects.new(name, None)
    e.empty_display_type = "ARROWS"
    e.location = to_blender(x, y, z)
    bpy.context.scene.collection.objects.link(e)
    return e


def wall_x(x0, x1, z0, z1, h, doors, door_h):
    """Wall along z (fixed x range) with door gaps centred at `doors` (z values)."""
    edges = [z0]
    for d in sorted(doors):
        edges += [d - DOOR_W / 2, d + DOOR_W / 2]
    edges.append(z1)
    for i in range(0, len(edges), 2):
        box("GB_Wall", x0, x1, 0.0, h, edges[i], edges[i + 1], "GB_Wall")
    for d in doors:
        box("GB_Wall", x0, x1, door_h, h, d - DOOR_W / 2, d + DOOR_W / 2, "GB_Wall")


def railing_run(fixed, lo, hi, along, y, skips=(), segment=6.0, gap=2.0):
    """Railing segments (1 m) along x or z with gaps; `skips` are (a, b) ranges left open."""
    a = lo
    while a < hi - 0.5:
        b = min(a + segment, hi)
        open_ = any(not (b <= s0 or a >= s1) for s0, s1 in skips)
        if not open_:
            if along == "z":
                box("GB_Rail", fixed, fixed + 0.25 * (1 if fixed > 0 else -1), y, y + 1.0, a, b, "GB_Rail")
            else:
                box("GB_Rail", a, b, y, y + 1.0, fixed, fixed - 0.25 * (1 if fixed < 0 else -1), "GB_Rail")
        a = b + gap


# ------------------------------------------------------------------ build

def build():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)

    # Out-of-bounds ground and the hall slab.
    box("GB_OOB", -90, 90, COURT_Y - 0.5, COURT_Y, -90, 110, "GB_OOB", "GB_OOB_Ground")
    box("GB_Floor", -HALL_X - WALL_T, HALL_X + WALL_T, COURT_Y, 0.0, HALL_N - WALL_T, HALL_S + WALL_T, "GB_Floor", "GB_Hall_Floor")

    # Central fighting floor (+1 m). v3 (owner: floor stairs too close to the others): a 6 m ramp at
    # the front, 4 m ramps east and west (further from the balcony stairs), and to the north a walkway
    # straight onto the altar dais instead of a ramp back to back with the dais stair.
    box("GB_Arena", -FLOOR, FLOOR, 0.0, FLOOR_Y, -FLOOR, FLOOR, "GB_Arena", "GB_Arena_Floor")
    ramp("GB_Stair", -3, 3, FLOOR, FLOOR + 3, 0.0, FLOOR_Y, 0.0, "z", "GB_Stair")
    ramp("GB_Stair", FLOOR, FLOOR + 3, -2, 2, 0.0, FLOOR_Y, 0.0, "x", "GB_Stair")
    ramp("GB_Stair", -FLOOR - 3, -FLOOR, -2, 2, 0.0, 0.0, FLOOR_Y, "x", "GB_Stair")
    box("GB_Arena", -5.0, 5.0, 0.0, FLOOR_Y, DAIS[3] + 2.0, -FLOOR, "GB_Arena", "GB_Dais_Walkway")

    # Altar dais, its stair, two guardian statues and the gong.
    dx0, dx1, dz0, dz1 = DAIS
    box("GB_Landmark", dx0, dx1, 0.0, DAIS_Y, dz0, dz1, "GB_Landmark", "GB_Altar_Dais")
    ramp("GB_Stair", -5, 5, dz1, dz1 + 2.0, 0.0, DAIS_Y, FLOOR_Y, "z", "GB_Stair")   # walkway -> dais
    for sx in (-9.0, 9.0):
        box("GB_Landmark", sx - 1.25, sx + 1.25, DAIS_Y, DAIS_Y + 7.0, -31.0, -28.5, "GB_Landmark", "GB_Statue_%s" % ("W" if sx < 0 else "E"))
    marker("INTERACT_Gong_01", 0.0, DAIS_Y, -30.5)

    # Hall shell: side walls with three doors into each training hall, north wall, south wall with the main door.
    for side in (-1, 1):
        x0, x1 = sorted((side * HALL_X, side * (HALL_X + WALL_T)))
        wall_x(x0, x1, HALL_N - WALL_T, HALL_S + WALL_T, HALL_H, HALL_DOORS, DOOR_H)
    box("GB_Wall", -HALL_X - WALL_T, HALL_X + WALL_T, 0.0, HALL_H, HALL_N - WALL_T, HALL_N, "GB_Wall", "GB_Wall_North")
    for x0, x1 in ((-HALL_X - WALL_T, -MAIN_DOOR_HALF), (MAIN_DOOR_HALF, HALL_X + WALL_T)):
        box("GB_Wall", x0, x1, 0.0, HALL_H, HALL_S, HALL_S + WALL_T, "GB_Wall")
    box("GB_Wall", -MAIN_DOOR_HALF, MAIN_DOOR_HALF, MAIN_DOOR_H, HALL_H, HALL_S, HALL_S + WALL_T, "GB_Wall", "GB_Wall_MainDoor_Lintel")

    # Balcony tier 1 (+4.5): east, west and north, U-shaped.
    for side in (-1, 1):
        x0, x1 = sorted((side * BAL_IN, side * HALL_X))
        box("GB_Balcony", x0, x1, T1_Y - SLAB, T1_Y, HALL_N, HALL_S, "GB_Balcony", "GB_Balcony_T1_%s" % ("W" if side < 0 else "E"))
    box("GB_Balcony", -BAL_IN, BAL_IN, T1_Y - SLAB, T1_Y, HALL_N, T1_N_IN, "GB_Balcony", "GB_Balcony_T1_N")

    # Stairs up to tier 1: two per side in the aisle, rising away from the hall's middle, each
    # ending on a landing that steps sideways onto the balcony through a railing gap.
    landings = []
    for side in (-1, 1):
        sx0, sx1 = sorted((side * 23.0, side * BAL_IN))
        for direction in (-1, 1):
            z_lo, z_hi = sorted((direction * 8.0, direction * 16.0))
            ramp("GB_Stair", sx0, sx1, z_lo, z_hi, 0.0, 0.0 if direction > 0 else T1_Y, T1_Y if direction > 0 else 0.0, "z", "GB_Stair")
            l0, l1 = sorted((direction * 16.0, direction * 19.0))
            box("GB_Stair", sx0, sx1, T1_Y - SLAB, T1_Y, l0, l1, "GB_Stair")
            landings.append((l0, l1))

    # Tier 2 (+9) perch over the north balcony, stairs up from tier 1 at both ends.
    tx0, tx1, tz0, tz1 = T2
    box("GB_Balcony", tx0, tx1, T2_Y - SLAB, T2_Y, tz0, tz1, "GB_Balcony", "GB_Balcony_T2")
    ramp("GB_Stair", tx1, 22.0, HALL_N, -35.0, T1_Y, T2_Y, T1_Y, "x", "GB_Stair")
    ramp("GB_Stair", -22.0, tx0, HALL_N, -35.0, T1_Y, T1_Y, T2_Y, "x", "GB_Stair")

    # Railings with gaps (owner: fighters can dive off).
    for side in (-1, 1):
        railing_run(side * BAL_IN, T1_N_IN, HALL_S, "z", T1_Y, skips=landings)
    railing_run(T1_N_IN, -BAL_IN, BAL_IN, "x", T1_Y)
    railing_run(tz1, tx0, tx1, "x", T2_Y)

    # Pillars along the balcony edges (cover in the aisles, the hall's rhythm).
    for side in (-1, 1):
        px = side * 27.0
        for pz in (-34.0, -26.0, -10.0, -2.0, 6.0, 26.0):
            box("GB_Pillar", px - 0.6, px + 0.6, 0.0, HALL_H, pz - 0.6, pz + 0.6, "GB_Pillar")

    # Training halls (east and west), each with dummies and two breakable racks.
    racks = 0
    for side in (-1, 1):
        x0, x1 = sorted((side * TRAIN[0], side * TRAIN[1]))
        z0, z1 = TRAIN[2], TRAIN[3]
        outer = x1 if side > 0 else x0
        box("GB_Floor", x0, x1, COURT_Y, 0.0, z0 - WALL_T, z1 + WALL_T, "GB_Floor")
        box("GB_Wall", outer, outer + side * WALL_T, 0.0, TRAIN_H, z0 - WALL_T, z1 + WALL_T, "GB_Wall")
        box("GB_Wall", x0, x1, 0.0, TRAIN_H, z0 - WALL_T, z0, "GB_Wall")
        box("GB_Wall", x0, x1, 0.0, TRAIN_H, z1, z1 + WALL_T, "GB_Wall")
        box("GB_Wall", x0, x1 + (WALL_T if side > 0 else 0), TRAIN_H, TRAIN_H + 0.5, z0 - WALL_T, z1 + WALL_T, "GB_Wall")
        cx = side * 38.0
        for dz in (-20.0, -6.0, 8.0):
            box("GB_Cover", cx - 0.5, cx + 0.5, 0.0, 1.7, dz - 0.5, dz + 0.5, "GB_Cover")
        for rz in (-13.0, 2.0):
            racks += 1
            rx = side * 41.0
            box("GB_Cover", rx - 0.4, rx + 0.4, 0.0, 2.0, rz - 1.5, rz + 1.5, "GB_Cover", "GB_Break_Rack_%02d" % racks)

    # Courtyard (playable): podium, front stair down, stone lanterns, a gate landmark, low wall.
    cx0, cx1, cz0, cz1 = COURT
    box("GB_Ground", cx0, cx1, COURT_Y - 0.5, COURT_Y, cz0, cz1, "GB_Ground", "GB_Court_Ground")
    box("GB_Landmark", -10.0, 10.0, COURT_Y, 0.0, HALL_S + WALL_T, 34.0, "GB_Landmark", "GB_Court_Podium")
    ramp("GB_Stair", -8.0, 8.0, 34.0, 38.5, COURT_Y, 0.0, COURT_Y, "z", "GB_Stair")
    for lx, lz in COURT_LANTERNS:
        box("GB_Cover", lx - 0.6, lx + 0.6, COURT_Y, COURT_Y + 2.5, lz - 0.6, lz + 0.6, "GB_Cover")
    # Rear gate in the back wall: pillars and beam, low wall either side.
    for gx in (-GATE_HALF - 0.6, GATE_HALF + 0.6):
        box("GB_Pillar", gx - 0.6, gx + 0.6, COURT_Y, COURT_Y + 8.0, cz1, cz1 + 1.0, "GB_Pillar")
    box("GB_Pillar", -GATE_HALF - 1.8, GATE_HALF + 1.8, COURT_Y + 7.0, COURT_Y + 8.0, cz1 - 0.1, cz1 + 1.1, "GB_Pillar", "GB_Court_Gate_Beam")
    for x0, x1 in ((cx0, -GATE_HALF - 1.2), (GATE_HALF + 1.2, cx1)):
        box("GB_Wall", x0, x1, COURT_Y, COURT_Y + 2.5, cz1, cz1 + 1.0, "GB_Wall")
    # Training posts and tree trunks: cover in the courtyard (the pond is shallow and walkable).
    for tx in (17.0, 20.5, 24.0):
        for tz in (55.0, 60.5):
            box("GB_Cover", tx - 0.3, tx + 0.3, COURT_Y, COURT_Y + 1.8, tz - 0.3, tz + 0.3, "GB_Cover")
    for tx, tz in COURT_TREES:
        box("GB_Cover", tx - 0.45, tx + 0.45, COURT_Y, COURT_Y + 3.0, tz - 0.45, tz + 0.45, "GB_Cover")
    # Beyond the gate: the path and the overlook terrace.
    box("GB_Ground", -GATE_HALF, GATE_HALF, COURT_Y - 0.5, COURT_Y, PATH_Z[0] - 1.0, PATH_Z[1], "GB_Ground", "GB_Path_Ground")
    tx0, tx1, tz0, tz1 = TERRACE
    box("GB_Ground", tx0, tx1, COURT_Y - 0.5, COURT_Y, tz0, tz1, "GB_Ground", "GB_Terrace_Ground")
    # Invisible boundary walls (the low walls and railings are jumpable; these keep fighters in).
    by0, by1 = COURT_Y, COURT_Y + BOUNDARY_H
    for x0, x1, z0, z1 in ((cx0 - 1.0, cx0, cz0, cz1 + 2.0), (cx1, cx1 + 1.0, cz0, cz1 + 2.0),
                           (cx0, -GATE_HALF, cz1 + 1.0, cz1 + 2.0), (GATE_HALF, cx1, cz1 + 1.0, cz1 + 2.0),
                           (-GATE_HALF - 1.0, -GATE_HALF, cz1 + 1.0, tz0), (GATE_HALF, GATE_HALF + 1.0, cz1 + 1.0, tz0),
                           (tx0 - 1.0, -GATE_HALF, tz0 - 1.0, tz0), (GATE_HALF, tx1 + 1.0, tz0 - 1.0, tz0),
                           (tx0 - 1.0, tx0, tz0, tz1), (tx1, tx1 + 1.0, tz0, tz1), (tx0 - 1.0, tx1 + 1.0, tz1, tz1 + 1.0)):
        box("GB_Boundary", x0, x1, by0, by1, z0, z1, "GB_Boundary")
    # Hazards (braziers: fire zones) on the floor corners and in the courtyard.
    for i, (hx, hy, hz) in enumerate(((-19, FLOOR_Y, -19), (19, FLOOR_Y, -19), (-19, FLOOR_Y, 19), (19, FLOOR_Y, 19),
                                       (-16, COURT_Y, 47), (16, COURT_Y, 47)), 1):
        box("GB_Hazard", hx - 0.6, hx + 0.6, hy, hy + 1.2, hz - 0.6, hz + 0.6, "GB_Hazard", "GB_Brazier_%02d" % i)
        marker("HAZARD_Brazier_%02d" % i, hx, hy, hz)

    # Spawns. Duel matches the other maps (player south at z +17, rival north).
    marker("SPAWN_DUEL_1", 0.0, FLOOR_Y, 17.0)
    marker("SPAWN_DUEL_2", 0.0, FLOOR_Y, -17.0)
    ffa = [(-16, FLOOR_Y, 16), (16, FLOOR_Y, -16), (16, FLOOR_Y, 16), (-16, FLOOR_Y, -16),
           (38, 0.0, -3), (-38, 0.0, 3), (0, COURT_Y, 47), (0, T1_Y, -35)]
    for i, p in enumerate(ffa, 1):
        marker("SPAWN_FFA_%02d" % i, *p)
    for i, z in enumerate((-12.0, 0.0, 12.0), 1):
        marker("SPAWN_TEAM_A_%02d" % i, -38.0, 0.0, z)
        marker("SPAWN_TEAM_B_%02d" % i, 38.0, 0.0, z)

    # Reachability probes for dojo_test (one per traversal goal).
    for name, p in {"VIEW_Floor_Centre": (0, FLOOR_Y, 0), "VIEW_Dais": (0, DAIS_Y, -29.5),
                    "VIEW_T1_East": (29, T1_Y, 0), "VIEW_T1_West": (-29, T1_Y, 0), "VIEW_T1_North": (0, T1_Y, -33.5),
                    "VIEW_T2": (0, T2_Y, -36), "VIEW_Hall_East": (38, 0.0, -14), "VIEW_Hall_West": (-38, 0.0, 14),
                    "VIEW_Courtyard": (0, COURT_Y, 50), "VIEW_Gate_Path": (0, COURT_Y, 74),
                    "VIEW_Overlook": (0, COURT_Y, 88)}.items():
        marker(name, *p)


# ------------------------------------------------------------------ validate, export, preview

def validate():
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    bad = []
    for o in meshes:
        if not o.name.startswith("GB_"):
            bad.append("name " + o.name)
        if not o.data.materials or not o.data.materials[0].name.startswith("GB_"):
            bad.append("material " + o.name)
        if any(abs(s - 1.0) > 1e-6 for s in o.scale):
            bad.append("scale " + o.name)
    tris = sum(len(p.vertices) - 2 for o in meshes for p in o.data.polygons)
    markers = sorted(o.name for o in bpy.data.objects if o.type == "EMPTY")
    return {"meshes": len(meshes), "tris": tris, "markers": len(markers), "problems": bad}


def export(root):
    out = os.path.join(root, "assets", "environments", "grand_dojo", "dojo_greybox.glb")
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True, export_apply=True,
                              use_selection=False, export_extras=False)
    return out


def _camera(name, loc, target, ortho=0.0, lens=24.0):
    cam = bpy.data.cameras.new(name)
    if ortho:
        cam.type = "ORTHO"
        cam.ortho_scale = ortho
    else:
        cam.lens = lens
    cam.clip_end = 500.0
    ob = bpy.data.objects.new(name, cam)
    bpy.context.scene.collection.objects.link(ob)
    ob.location = to_blender(*loc)
    if ortho:  # straight down, north (Godot -z) at the top of the image
        ob.rotation_euler = (0.0, 0.0, 0.0)
    else:
        ob.rotation_euler = (to_blender(*target) - ob.location).to_track_quat("-Z", "Y").to_euler()
    return ob


def render(out_dir):
    os.makedirs(out_dir, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    shading = scene.display.shading
    shading.light = "STUDIO"
    shading.color_type = "MATERIAL"
    shading.show_shadows = True
    shading.show_cavity = True
    shading.show_object_outline = True
    scene.render.resolution_x, scene.render.resolution_y = 1600, 1000
    shots = {
        "top": ((0, 160, 10), (0, 0, 10), 150.0),
        "overview": ((70, 60, 75), (0, 0, 0), 0.0),
        "eye_floor": ((0, 2.6, 20), (0, 3, -20), 0.0),
        "from_balcony": ((29, 6.1, 26), (-5, 1, -10), 0.0),
        "courtyard": ((0, 4, 66), (0, 1, 30), 0.0),
    }
    written = []
    for name, (loc, target, ortho) in shots.items():
        cam = _camera("CAM_" + name, loc, target, ortho)
        scene.camera = cam
        scene.render.filepath = os.path.join(out_dir, "greybox_%s.png" % name)
        bpy.ops.render.render(write_still=True)
        written.append(scene.render.filepath)
        bpy.data.objects.remove(cam)
    return written


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    project = args[0] if args else os.getcwd()
    build()
    report = validate()
    report["glb"] = export(project)
    if len(args) > 1:
        report["renders"] = render(args[1])
    print("GREYBOX_REPORT " + json.dumps(report))
    if report["problems"]:
        sys.exit(1)
