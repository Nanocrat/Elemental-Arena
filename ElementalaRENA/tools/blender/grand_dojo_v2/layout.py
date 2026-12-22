"""Grand Dojo v2 greybox: the gameplay blockout, and the layout numbers every art script imports.

The plan of a real grand dojo: gate, stone axis, porch, hall. In the hall the kamiza (place of honour) is in
the north, a flat fighting floor in the middle, pillared tatami aisles around it, one gallery above them.
All numbers are Godot metres (x east, y up, z south). GB_* meshes become collision, empties become markers.

Run:
  blender -b --factory-startup --python tools/blender/grand_dojo_v2/layout.py -- <project_root>
Writes assets/environments/grand_dojo_v2/dojo_greybox.glb. Brief: Documentation/03 - Gameplay Systems/Grand Dojo.md
"""

import importlib.util
import json
import math
import os
import sys

BAY = 6.0                               # everything lines up with this grid
FLOOR = 20.4                            # fighting floor half size (flush with the hall floor)
NAVE = 21.0                             # pillar line (x and z); the tall middle of the hall
HALL = 30.0                             # hall interior half size
WALL = 1.0
PILLARS_SIDE = (-21.0, -15.0, -9.0, -3.0, 3.0, 9.0, 15.0, 21.0)     # z, at x = +-NAVE
PILLARS_SOUTH = (-15.0, -9.0, 9.0, 15.0)                            # x, at z = +NAVE
PILLARS_NORTH = (-15.0, 15.0)                                       # x, at z = -NAVE
GALLERY_Y, SLAB = 4.5, 0.5
GALLERY_N = -13.0                       # the gallery's north ends, where the stairs arrive
STAIR = (23.5, 27.5, -21.0, -13.0)      # x0, x1, z foot, z top (east; west mirrors)
AISLE_TOP = 9.5                         # outer wall blocks (they end inside the aisle roof)
CEIL_IN, CEIL_OUT = 10.6, 8.3           # the gallery's sloping ceiling: at the pillar line, at the outer wall
HEAD_Y = 9.9                            # underside of the beam that closes the gallery opening
NAVE_TOP = 14.3                         # nave wall height
DAIS = (13.0, -29.9, -23.0, 1.0)        # half width, z back, z front, height
DAIS_STEPS = (7.0, 2.0)                 # half width, run
GUARDIANS = (10.0, -27.6)
GONG_Z = -26.2
DOORS = (-12.0, 0.0, 12.0)              # aisle doors into the training halls
DOOR_W, DOOR_H = 4.0, 3.5
MAIN_DOOR = (6.0, 3.9)                  # half width, height
TRAIN = (31.0, 41.0, -20.0, 20.0, 7.0)  # x0, x1, z0, z1, height
DUMMIES, RACKS = (-5.5, 5.5), (-9.0, 9.0)
COURT_Y = -1.5
COURT = (30.0, 31.0, 67.0)              # half width, z0, z1
PODIUM = (11.0, 35.0)                   # half width, z front
COURT_STAIR = (8.0, 35.0, 39.5)         # half width, z top, z foot
AXIS = 6.0                              # half width of the stone path
LANTERNS = tuple((sx * 8.0, z) for z in (47.0, 53.0, 59.0) for sx in (-1, 1))
POND = (-26.0, -12.0, 46.0, 58.0, 0.35)  # x0, x1, z0, z1, depth
DECK = (12.0, 26.0, 46.0, 58.0)
POSTS = tuple((x, z) for x in (15.5, 19.0, 22.5) for z in (49.5, 54.5))
TREES = ((-25.5, 38.0), (25.5, 38.0), (-25.5, 63.0), (25.5, 63.0))
GATE = 4.0                              # opening half width
PATH = (68.0, 80.0)
TERRACE = (14.0, 80.0, 94.0)
BRAZIERS = ((-18.2, 0.0, -18.2), (18.2, 0.0, -18.2), (-18.2, 0.0, 18.2), (18.2, 0.0, 18.2),
            (-10.5, COURT_Y, 41.5), (10.5, COURT_Y, 41.5))
OPEN_BAY = 3.0                          # railings leave the middle bay of each gallery side open to dive through


def ceil_y(d):
    """Underside of the aisle roof `d` metres out from the hall's centre line."""
    return CEIL_IN + (CEIL_OUT - CEIL_IN) * (d - NAVE) / (HALL - NAVE)


def railing_runs():
    """(axis, fixed, a, b) runs of gallery railing between pillars, shared by collision and art."""
    runs = []
    for side in (-1, 1):
        for a, b in ((GALLERY_N, -9.0), (-9.0, -3.0), (3.0, 9.0), (9.0, 15.0), (15.0, 21.0)):
            runs.append(("z", side * NAVE, a, b))
        for a, b in ((NAVE, STAIR[0]), (STAIR[1], HALL)):
            runs.append(("x", GALLERY_N, *sorted((side * a, side * b))))
    for a, b in ((-21.0, -15.0), (-15.0, -9.0), (-9.0, -OPEN_BAY), (OPEN_BAY, 9.0), (9.0, 15.0), (15.0, 21.0)):
        runs.append(("x", NAVE, a, b))
    return runs


def slab(gb, corners, thick):
    """A sloping plate over four (x, y, z) corners of its underside."""
    import bmesh
    bm = bmesh.new()
    low = [bm.verts.new(gb.to_blender(*c)) for c in corners]
    high = [bm.verts.new(gb.to_blender(x, y + thick, z)) for x, y, z in corners]
    bm.faces.new(low)
    bm.faces.new(high)
    for i in range(4):
        bm.faces.new((low[i], low[(i + 1) % 4], high[(i + 1) % 4], high[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    gb._object(gb._name("GB_Wall"), bm, "GB_Wall")


def pond_ring(shore):
    """The koi pond's outline as (x, z) points: `shore` 1 = water's edge, less = further in."""
    x0, x1, z0, z1, _ = POND
    ring = []
    for i in range(24):
        a = i * math.tau / 24
        wobble = 1.0 + 0.07 * math.sin(a * 3 + 0.6) + 0.05 * math.sin(a * 2 + 2.1)
        r = min(0.88 * wobble, 0.97) * shore
        ring.append(((x0 + x1) / 2 + math.cos(a) * (x1 - x0) / 2 * r, (z0 + z1) / 2 + math.sin(a) * (z1 - z0) / 2 * r))
    return ring


def pond_frame():
    """The square around the pond, one point per pond_ring point: square and ring bridge into flat ground."""
    x0, x1, z0, z1, _ = POND
    frame = []
    for i in range(24):
        a = i * math.tau / 24
        c, s = math.cos(a), math.sin(a)
        k = 1.0 / max(abs(c), abs(s))
        frame.append(((x0 + x1) / 2 + c * k * (x1 - x0) / 2, (z0 + z1) / 2 + s * k * (z1 - z0) / 2))
    return frame


def pond_bed(gb):
    import bmesh
    bm = bmesh.new()
    rings = [[bm.verts.new(gb.to_blender(x, y, z)) for x, z in ring] for ring, y in (
        (pond_frame(), COURT_Y), (pond_ring(1.0), COURT_Y), (pond_ring(0.82), COURT_Y - POND[4]))]
    for a, b in zip(rings, rings[1:]):
        for i in range(24):
            j = (i + 1) % 24
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if rings[-1][0].link_faces[0].normal.z < 0 or sum(f.normal.z for f in bm.faces) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    gb._object("GB_Pond", bm, "GB_Ground")


def build(gb):
    box, ramp, marker = gb.box, gb.ramp, gb.marker

    def pair(role, x0, x1, *rest):
        for s in (-1, 1):
            box(role, *sorted((s * x0, s * x1)), *rest, role)

    H, W = HALL, HALL + WALL
    box("GB_OOB", -90, 90, COURT_Y - 3.0, COURT_Y - 0.9, -90, 110, "GB_OOB", "GB_OOB_Ground")
    box("GB_Floor", -W, W, COURT_Y, 0.0, -W, W, "GB_Floor", "GB_Hall_Floor")
    # Kamiza: dais, steps, guardians.
    dw, dz0, dz1, dy = DAIS
    box("GB_Landmark", -dw, dw, 0.0, dy, dz0, dz1, "GB_Landmark", "GB_Kamiza")
    ramp("GB_Stair", -DAIS_STEPS[0], DAIS_STEPS[0], dz1, dz1 + DAIS_STEPS[1], 0.0, dy, 0.0, "z", "GB_Stair")
    gx, gz = GUARDIANS
    pair("GB_Landmark", gx - 1.25, gx + 1.25, dy, dy + 7.0, gz - 1.25, gz + 1.25)
    marker("INTERACT_Gong_01", 0.0, dy, GONG_Z)
    # Outer walls.
    for s in (-1, 1):
        x0, x1 = sorted((s * H, s * W))
        gb.wall_x(x0, x1, -W, W, AISLE_TOP, DOORS, DOOR_H)
    box("GB_Wall", -W, W, 0.0, 18.0, -W, -H, "GB_Wall")
    pair("GB_Wall", MAIN_DOOR[0], W, 0.0, AISLE_TOP, H, W)
    box("GB_Wall", -MAIN_DOOR[0], MAIN_DOOR[0], MAIN_DOOR[1], AISLE_TOP, H, W, "GB_Wall")
    # The nave's upper walls and the sloping aisle ceilings (mitred at the south corners).
    pair("GB_Wall", NAVE, NAVE + 0.6, HEAD_Y, 18.0, -H, NAVE + 0.6)
    box("GB_Wall", -NAVE, NAVE, HEAD_Y, 18.0, NAVE, NAVE + 0.6, "GB_Wall")
    n, lo, hi = NAVE, ceil_y(H), ceil_y(NAVE)
    for sheet in ([(n, hi, -H), (H, lo, -H), (H, lo, H), (n, hi, n)], [(-n, hi, -H), (-H, lo, -H), (-H, lo, H), (-n, hi, n)],
                  [(-n, hi, n), (n, hi, n), (H, lo, H), (-H, lo, H)]):
        slab(gb, sheet, 0.5)
    # Gallery, its two stairs and its railings.
    y0, y1 = GALLERY_Y - SLAB, GALLERY_Y
    pair("GB_Balcony", NAVE, H, y0, y1, GALLERY_N, H)
    box("GB_Balcony", -NAVE, NAVE, y0, y1, NAVE, H, "GB_Balcony")
    for s in (-1, 1):
        ramp("GB_Stair", *sorted((s * STAIR[0], s * STAIR[1])), STAIR[2], STAIR[3], 0.0, 0.0, y1, "z", "GB_Stair")
    for axis, fixed, a, b in railing_runs():
        lo, hi = fixed - 0.12, fixed + 0.12
        box("GB_Rail", *((lo, hi, y1, y1 + 1.0, a, b) if axis == "z" else (a, b, y1, y1 + 1.0, lo, hi)), "GB_Rail")
    # Pillars.
    spots = [(s * NAVE, z) for s in (-1, 1) for z in PILLARS_SIDE]
    spots += [(x, NAVE) for x in PILLARS_SOUTH] + [(x, -NAVE) for x in PILLARS_NORTH]
    for x, z in spots:
        box("GB_Pillar", x - 0.62, x + 0.62, 0.0, NAVE_TOP, z - 0.62, z + 0.62, "GB_Pillar")
    # Training halls.
    x0, x1, z0, z1, h = TRAIN
    racks = 0
    for s in (-1, 1):
        a, b = sorted((s * x0, s * x1))
        box("GB_Floor", a, b, COURT_Y, 0.0, z0 - WALL, z1 + WALL, "GB_Floor")
        box("GB_Wall", *sorted((s * x1, s * (x1 + WALL))), 0.0, h, z0 - WALL, z1 + WALL, "GB_Wall")
        box("GB_Wall", a, b, 0.0, h, z0 - WALL, z0, "GB_Wall")
        box("GB_Wall", a, b, 0.0, h, z1, z1 + WALL, "GB_Wall")
        box("GB_Wall", a, b, h, h + 0.4, z0 - WALL, z1 + WALL, "GB_Wall")
        for z in DUMMIES:
            box("GB_Cover", s * 36.0 - 0.45, s * 36.0 + 0.45, 0.0, 1.7, z - 0.45, z + 0.45, "GB_Cover")
        for z in RACKS:
            racks += 1
            box("GB_Cover", *sorted((s * 39.2, s * 40.0)), 0.0, 2.0, z - 1.5, z + 1.5, "GB_Cover", "GB_Break_Rack_%02d" % racks)
    # Courtyard: ground around a shallow pond with sloping sides, podium and stair.
    cx, cz0, cz1 = COURT
    px0, px1, pz0, pz1, deep = POND
    g0, g1 = COURT_Y - 0.8, COURT_Y
    box("GB_Ground", px1, cx, g0, g1, cz0, cz1, "GB_Ground")
    box("GB_Ground", -cx, px0, g0, g1, cz0, cz1, "GB_Ground")
    box("GB_Ground", px0, px1, g0, g1, cz0, pz0, "GB_Ground")
    box("GB_Ground", px0, px1, g0, g1, pz1, cz1, "GB_Ground")
    pond_bed(gb)
    box("GB_Landmark", -PODIUM[0], PODIUM[0], COURT_Y, 0.0, W, PODIUM[1], "GB_Landmark", "GB_Podium")
    ramp("GB_Stair", -COURT_STAIR[0], COURT_STAIR[0], COURT_STAIR[1], COURT_STAIR[2], COURT_Y, 0.0, COURT_Y, "z", "GB_Stair")
    pair("GB_Pillar", 7.1, 7.9, 0.0, 4.6, 33.6, 34.4)
    for x, z in LANTERNS:
        box("GB_Cover", x - 0.55, x + 0.55, COURT_Y, COURT_Y + 2.6, z - 0.55, z + 0.55, "GB_Cover")
    for x, z in POSTS:
        box("GB_Cover", x - 0.25, x + 0.25, COURT_Y, COURT_Y + 1.9, z - 0.25, z + 0.25, "GB_Cover")
    for x, z in TREES:
        box("GB_Cover", x - 0.45, x + 0.45, COURT_Y, COURT_Y + 3.0, z - 0.45, z + 0.45, "GB_Cover")
    # Gate, back wall, path and overlook.
    pair("GB_Pillar", GATE, GATE + 1.2, COURT_Y, COURT_Y + 5.5, cz1 - 0.1, cz1 + 1.1)
    pair("GB_Wall", GATE + 1.2, cx, COURT_Y, COURT_Y + 3.0, cz1, cz1 + 1.0)
    box("GB_Ground", -GATE, GATE, g0, g1, cz1, PATH[1], "GB_Ground", "GB_Path_Ground")
    tw, tz0, tz1 = TERRACE
    box("GB_Ground", -tw, tw, g0, g1, tz0, tz1, "GB_Ground", "GB_Terrace_Ground")
    by = (COURT_Y, COURT_Y + 14.0)                     # invisible walls: keep fighters in
    pair("GB_Boundary", cx, cx + 1.0, *by, W, cz1 + 2.0)
    pair("GB_Boundary", GATE, cx, *by, cz1 + 1.0, cz1 + 2.0)
    pair("GB_Boundary", GATE, GATE + 1.0, *by, cz1 + 1.0, tz0)
    pair("GB_Boundary", GATE, tw + 1.0, *by, tz0 - 1.0, tz0)
    pair("GB_Boundary", tw, tw + 1.0, *by, tz0, tz1)
    box("GB_Boundary", -tw - 1.0, tw + 1.0, *by, tz1, tz1 + 1.0, "GB_Boundary")
    for i, (x, y, z) in enumerate(BRAZIERS, 1):
        box("GB_Hazard", x - 0.6, x + 0.6, y, y + 1.2, z - 0.6, z + 0.6, "GB_Hazard", "GB_Brazier_%02d" % i)
        marker("HAZARD_Brazier_%02d" % i, x, y, z)
    # Spawns and the spots the test walks to.
    marker("SPAWN_DUEL_1", 0.0, 0.0, 17.0)
    marker("SPAWN_DUEL_2", 0.0, 0.0, -17.0)
    ffa = [(-14, 0, 14), (14, 0, -14), (14, 0, 14), (-14, 0, -14), (36, 0, 0), (-36, 0, 0), (0, COURT_Y, 50), (0, GALLERY_Y, 27)]
    for i, p in enumerate(ffa, 1):
        marker("SPAWN_FFA_%02d" % i, *p)
    for i, z in enumerate((-12.0, 0.0, 12.0), 1):
        marker("SPAWN_TEAM_A_%02d" % i, -36.0, 0.0, z)
        marker("SPAWN_TEAM_B_%02d" % i, 36.0, 0.0, z)
    for name, p in {"VIEW_Floor_Centre": (0, 0, 0), "VIEW_Dais": (0, dy, -24.0), "VIEW_Gallery_East": (26, GALLERY_Y, 0),
                    "VIEW_Gallery_West": (-26, GALLERY_Y, 0), "VIEW_Gallery_South": (0, GALLERY_Y, 25),
                    "VIEW_Hall_East": (36, 0, -14), "VIEW_Hall_West": (-36, 0, 14), "VIEW_Courtyard": (0, COURT_Y, 45),
                    "VIEW_Pond": (-19, COURT_Y - deep, 52), "VIEW_Gate_Path": (0, COURT_Y, 74), "VIEW_Overlook": (0, COURT_Y, 88)}.items():
        marker(name, *p)


if __name__ == "__main__":
    import bpy

    root = sys.argv[sys.argv.index("--") + 1]
    here = os.path.dirname(os.path.abspath(__file__))
    # The block, ramp and marker tools of the first dojo greybox.
    spec = importlib.util.spec_from_file_location("greybox_tools", os.path.join(here, "..", "grand_dojo", "greybox.py"))
    tools = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(tools)
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    build(tools)
    report = tools.validate()
    out = os.path.join(root, "assets", "environments", "grand_dojo_v2", "dojo_greybox.glb")
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True, export_apply=True)
    print("GREYBOX_REPORT " + json.dumps(report))
    sys.exit(1 if report["problems"] else 0)
