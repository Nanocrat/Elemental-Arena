"""Stone Arena greybox: the gameplay blockout of the reworked map at real size (stage 3).

An octagonal sunken floor inside a raised terrace ring, cut into a mesa quarry. Flat-coloured
blocks per surface role (GB_* materials), plus empties Godot reads as markers:
  SPAWN_DUEL_1/2, SPAWN_FFA_01..08, SPAWN_TEAM_A_01..03 (south gate), SPAWN_TEAM_B_01..03 (north
  gate), and VIEW_* reachability probes used by stone_test.
The standing stones are meshes named GB_Break_Monolith_## (breakable, they regrow in game).

All layout numbers are in GODOT coordinates (x east, y up, z south, metres) and converted to
Blender (x, -z, y) in one place, so the brief, the builder and the test share one frame.
The octagon's flats face the axes: face k has its outward normal at 45 * (k + 1) degrees
measured from +x towards +z (k 1 = south, 3 = west, 5 = north, 7 = east; even k are diagonals).

Run:
  blender -b --factory-startup --python tools/blender/stone_arena/greybox.py -- <project_root> [render_dir]
Writes assets/environments/stone_arena/stone_greybox.glb and, with render_dir, preview PNGs.
Brief: Documentation/03 - Gameplay Systems/Stone Arena.md
"""

import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

# ------------------------------------------------------------------ layout (Godot coordinates)
FLOOR_A = 22.0           # fighting floor apothem (44 m across the flats), top at y 0
TERRACE_A = 29.5         # terrace outer apothem
TERRACE_Y = 2.5          # terrace top: one jump clears it (a jump peaks at ~3.1 m, so 3 m only grazes)
BASE_Y = -1.0            # underside of floor and terrace
BACK_T, BACK_TOP = 1.0, 8.0           # back wall behind the terrace (the art draws the seating face here)
SEAT_TIERS = ((30.5, 33.5, 9.5), (33.5, 36.5, 11.0), (36.5, 39.5, 12.5))   # OOB seating (a0, a1, top)
STAIR_HALF, STAIR_LEN = 5.0, 7.0      # N/S gate stairs: 10 m wide, terrace edge -> 7 m into the floor
RAMP_HALF, RAMP_DEPTH = 4.5, 4.0      # diagonal ramps run along the wall: 9 m long, 4 m wide
PARAPET_H, PARAPET_T = 1.0, 0.5
PARAPET_SEG, PARAPET_GAP = 4.0, 2.0
SIDE_RAIL_T = 0.4                      # 1 m rail on the open sides of stairs and ramps (on the slope, so a
                                       # stair or ramp is only entered from its foot: no knee-high ledge
                                       # for fighters or the AI to snag on)
GATE_Z = 23.5                          # gateway pylons stand just behind the stair head
GATE_PYLON_X, GATE_PYLON_W, GATE_TOP = 6.5, 1.6, 10.0
MONOLITHS = ((10.0, -1.7), (10.0, 1.7), (-10.0, -1.7), (-10.0, 1.7))      # centres; 1.6 x 3.5 x 2.2 m
MONOLITH_SIZE = (1.6, 3.5, 2.2)
LOW_WALLS = ((7.0, 12.0), (-7.0, 12.0), (7.0, -12.0), (-7.0, -12.0))     # centres; 5 x 1.2 x 0.8 m
LOW_WALL_SIZE = (5.0, 1.2, 0.8)
OBELISK_A, OBELISK_W, OBELISK_H = 27.5, 1.4, 4.5   # elemental obelisks on the diagonal terraces
STATUE_X = 44.0                        # seated guardian statues, E and W, beyond the seating
BOUNDARY_A = TERRACE_A + 0.5          # Godot adds a tall invisible octagon here (StoneArenaBuilder)

COLOURS = {
    "GB_Floor": (0.62, 0.6, 0.55), "GB_Arena": (0.66, 0.5, 0.33), "GB_Wall": (0.78, 0.74, 0.68),
    "GB_Stair": (0.42, 0.55, 0.72), "GB_Terrace": (0.6, 0.48, 0.36), "GB_Rail": (0.75, 0.32, 0.22),
    "GB_Cover": (0.34, 0.6, 0.4), "GB_Landmark": (0.5, 0.5, 0.62), "GB_OOB": (0.3, 0.3, 0.33),
}

_mats = {}
_count = {}
COS = math.cos(math.radians(22.5))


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


def prism(role, points, y_base, tops, material):
    """Solid from a convex Godot xz polygon (counter-clockwise or not); `tops` is one top height or
    one per point (sloped tops make ramps and stairs - final art adds steps over the slope)."""
    if not isinstance(tops, (list, tuple)):
        tops = [tops] * len(points)
    bm = bmesh.new()
    bottom = [bm.verts.new(to_blender(x, y_base, z)) for x, z in points]
    upper = [bm.verts.new(to_blender(x, max(t, y_base + 0.01), z)) for (x, z), t in zip(points, tops)]
    bm.faces.new(bottom)
    bm.faces.new(upper[::-1])
    n = len(points)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((bottom[i], bottom[j], upper[j], upper[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _object(_name(role), bm, material)


def box(role, cx, cz, sx, sz, y0, y1, material, yaw=0.0):
    """Block centred on (cx, cz), size sx by sz, turned `yaw` radians about y."""
    c, s = math.cos(yaw), math.sin(yaw)
    pts = [(cx + u * c - v * s, cz + u * s + v * c) for u, v in
           ((-sx / 2, -sz / 2), (sx / 2, -sz / 2), (sx / 2, sz / 2), (-sx / 2, sz / 2))]
    return prism(role, pts, y0, y1, material)


def marker(name, x, y, z):
    e = bpy.data.objects.new(name, None)
    e.empty_display_type = "ARROWS"
    e.location = to_blender(x, y, z)
    bpy.context.scene.collection.objects.link(e)
    return e


def octagon(apothem):
    """Vertices (Godot xz) of an octagon whose flats face the axes; vertex k sits between faces k-1 and k."""
    r = apothem / COS
    return [(r * math.cos(math.radians(22.5 + 45 * k)), r * math.sin(math.radians(22.5 + 45 * k))) for k in range(8)]


def face_frame(k, apothem):
    """Centre, outward normal and tangent (Godot xz) of octagon face k at `apothem`."""
    ang = math.radians(45 * (k + 1))
    n = (math.cos(ang), math.sin(ang))
    t = (-n[1], n[0])
    return (n[0] * apothem, n[1] * apothem), n, t


def on_face(k, apothem, u, v):
    """Point on face k: `u` along the face from its centre, `v` outward from the face line."""
    c, n, t = face_frame(k, apothem)
    return (c[0] + t[0] * u + n[0] * v, c[1] + t[1] * u + n[1] * v)


def ring_segment(role, k, a0, a1, y0, top, material):
    inner, outer = octagon(a0), octagon(a1)
    return prism(role, [inner[k], inner[(k + 1) % 8], outer[(k + 1) % 8], outer[k]], y0, top, material)


# ------------------------------------------------------------------ build

def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    half_face = FLOOR_A * math.tan(math.radians(22.5))   # half length of a floor face (~9.1 m)

    # Fighting floor and the terrace ring (its inner faces are the 2.5 m retaining walls).
    prism("GB_Floor", octagon(FLOOR_A), BASE_Y, 0.0, "GB_Floor")
    for k in range(8):
        ring_segment("GB_Terrace", k, FLOOR_A, TERRACE_A, BASE_Y, TERRACE_Y, "GB_Terrace")
        ring_segment("GB_Wall", k, TERRACE_A, TERRACE_A + BACK_T, BASE_Y, BACK_TOP, "GB_Wall")
        for a0, a1, top in SEAT_TIERS:
            ring_segment("GB_OOB", k, a0, a1, BASE_Y, top, "GB_OOB")

    # Gate stairs N (face 5) and S (face 1): terrace edge down into the floor.
    for k in (1, 5):
        pts = [on_face(k, FLOOR_A, -STAIR_HALF, 0.0), on_face(k, FLOOR_A, STAIR_HALF, 0.0),
               on_face(k, FLOOR_A, STAIR_HALF, -STAIR_LEN), on_face(k, FLOOR_A, -STAIR_HALF, -STAIR_LEN)]
        prism("GB_Stair", pts, 0.0, [TERRACE_Y, TERRACE_Y, 0.0, 0.0], "GB_Stair")
        for u0, u1 in ((-STAIR_HALF, -STAIR_HALF + SIDE_RAIL_T), (STAIR_HALF - SIDE_RAIL_T, STAIR_HALF)):
            rail = [on_face(k, FLOOR_A, u0, 0.0), on_face(k, FLOOR_A, u1, 0.0),
                    on_face(k, FLOOR_A, u1, -STAIR_LEN), on_face(k, FLOOR_A, u0, -STAIR_LEN)]
            top = TERRACE_Y + PARAPET_H
            prism("GB_Rail", rail, 0.0, [top, top, PARAPET_H, PARAPET_H], "GB_Rail")

    # Diagonal ramps run along the retaining wall, rising with +u (same handedness on every face,
    # so the map is the same under a quarter turn).
    for k in (0, 2, 4, 6):
        pts = [on_face(k, FLOOR_A, -RAMP_HALF, 0.0), on_face(k, FLOOR_A, RAMP_HALF, 0.0),
               on_face(k, FLOOR_A, RAMP_HALF, -RAMP_DEPTH), on_face(k, FLOOR_A, -RAMP_HALF, -RAMP_DEPTH)]
        prism("GB_Stair", pts, 0.0, [0.0, TERRACE_Y, TERRACE_Y, 0.0], "GB_Stair")
        rail = [on_face(k, FLOOR_A, -RAMP_HALF, -RAMP_DEPTH + SIDE_RAIL_T), on_face(k, FLOOR_A, RAMP_HALF, -RAMP_DEPTH + SIDE_RAIL_T),
                on_face(k, FLOOR_A, RAMP_HALF, -RAMP_DEPTH), on_face(k, FLOOR_A, -RAMP_HALF, -RAMP_DEPTH)]
        prism("GB_Rail", rail, 0.0, [PARAPET_H, TERRACE_Y + PARAPET_H, TERRACE_Y + PARAPET_H, PARAPET_H], "GB_Rail")

    # Parapet on the terrace's inner edge: 4 m pieces with 2 m gaps, open at stair and ramp heads.
    for k in range(8):
        u = -half_face + 0.6
        while u + PARAPET_SEG <= half_face - 0.6 + 1e-6:
            u0, u1 = u, u + PARAPET_SEG
            u += PARAPET_SEG + PARAPET_GAP
            if k in (1, 5) and u1 > -STAIR_HALF - 0.5 and u0 < STAIR_HALF + 0.5:
                continue
            if k % 2 == 0 and u1 > 0.0:       # ramp head lands on the +u half of each diagonal
                continue
            pts = [on_face(k, FLOOR_A, u0, 0.0), on_face(k, FLOOR_A, u1, 0.0),
                   on_face(k, FLOOR_A, u1, PARAPET_T), on_face(k, FLOOR_A, u0, PARAPET_T)]
            prism("GB_Rail", pts, TERRACE_Y, TERRACE_Y + PARAPET_H, "GB_Rail")

    # Team gateways: two pylons and a lintel behind each stair head.
    for side in (-1.0, 1.0):
        z = side * GATE_Z
        for x in (-GATE_PYLON_X, GATE_PYLON_X):
            box("GB_Landmark", x, z, GATE_PYLON_W, GATE_PYLON_W, TERRACE_Y, GATE_TOP, "GB_Landmark")
        box("GB_Landmark", 0.0, z, 2 * GATE_PYLON_X + GATE_PYLON_W, GATE_PYLON_W, GATE_TOP - 1.4, GATE_TOP, "GB_Landmark")

    # Cover: monolith pairs either side of centre, low walls near each base.
    for x, z in MONOLITHS:   # breakable; they regrow (StoneArenaBuilder)
        box("GB_Break_Monolith", x, z, MONOLITH_SIZE[0], MONOLITH_SIZE[2], 0.0, MONOLITH_SIZE[1], "GB_Cover")
    for x, z in LOW_WALLS:
        box("GB_Cover", x, z, LOW_WALL_SIZE[0], LOW_WALL_SIZE[2], 0.0, LOW_WALL_SIZE[1], "GB_Cover")

    # Elemental obelisks on the diagonal terraces (outer half, clear of the ramp heads).
    for k in (0, 2, 4, 6):
        x, z = on_face(k, OBELISK_A, -2.5, 0.0)
        box("GB_Landmark", x, z, OBELISK_W, OBELISK_W, TERRACE_Y, TERRACE_Y + OBELISK_H, "GB_Landmark", math.radians(45 * (k + 1)))

    # Seated guardian statues carved into the E and W cliffs (backdrop).
    for side in (-1.0, 1.0):
        box("GB_Landmark", side * STATUE_X, 0.0, 6.0, 9.0, BASE_Y, 22.0, "GB_Landmark")

    # Markers. Duel spawns stay where the legacy arena had them (online test, training).
    marker("SPAWN_DUEL_1", 0.0, 0.0, 9.0)
    marker("SPAWN_DUEL_2", 0.0, 0.0, -9.0)
    for i, x in enumerate((-3.0, 0.0, 3.0), start=1):
        marker("SPAWN_TEAM_A_%02d" % i, x, TERRACE_Y, 26.5)
        marker("SPAWN_TEAM_B_%02d" % i, x, TERRACE_Y, -26.5)
    ffa = [(-11.0, 0.0, 11.0), (11.0, 0.0, -11.0), (11.0, 0.0, 11.0), (-11.0, 0.0, -11.0),
           (0.0, TERRACE_Y, 26.5), (0.0, TERRACE_Y, -26.5), (26.5, TERRACE_Y, 0.0), (-26.5, TERRACE_Y, 0.0)]
    for i, p in enumerate(ffa, start=1):
        marker("SPAWN_FFA_%02d" % i, *p)
    probes = {"VIEW_Floor_Centre": (0.0, 0.0, 0.0), "VIEW_Terrace_N": (0.0, TERRACE_Y, -26.5),
              "VIEW_Terrace_S": (0.0, TERRACE_Y, 26.5), "VIEW_Terrace_E": (26.5, TERRACE_Y, 0.0),
              "VIEW_Terrace_W": (-26.5, TERRACE_Y, 0.0)}
    for k, label in ((0, "SE"), (2, "SW"), (4, "NW"), (6, "NE")):
        x, z = on_face(k, (FLOOR_A + TERRACE_A) * 0.5, 0.0, 0.0)
        probes["VIEW_Terrace_" + label] = (x, TERRACE_Y, z)
    for name, p in probes.items():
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
    out_dir = os.path.join(root, "assets", "environments", "stone_arena")
    os.makedirs(out_dir, exist_ok=True)
    out = os.path.join(out_dir, "stone_greybox.glb")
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
        "top": ((0, 120, 0), (0, 0, 0), 100.0),
        "overview": ((42, 34, 46), (0, 0, 0), 0.0),
        "eye_floor": ((0, 1.7, 16), (0, 2, -20), 0.0),
        "from_gate": ((0, 5.0, 27.5), (0, 0, -5), 0.0),
        "terrace": ((-17, 4.7, 21), (8, 3.5, -22), 0.0),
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
