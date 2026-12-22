"""Frostbound Harbour greybox: the gameplay blockout of the reworked harbour at real size.

A frozen basin with a ship snapped in two across the middle, a quay north, a breakwater south and four sheets of
thin ice, each over a basin with walkable edges so it can be opened later. All coordinates are in layout.py, which
describes one half; build_half() makes it and its half turn. Flat-coloured GB_* meshes, plus empties Godot reads
as markers: SPAWN_*, VIEW_* reachability probes, ANCHOR_##, FLOE_##, CLIFF_## (foot of the boundary). The sheets
are the meshes GB_ThinIce_<pair>_<1 or 2>; Godot takes their place and size from the mesh itself.

Numbers are in GODOT coordinates (x east, y up, z south, metres). Mesh helpers come from the valley's greybox.

Run:
  blender -b --factory-startup --python tools/blender/frostbound_harbour/greybox.py -- <project_root> [render_dir]
Brief: Documentation/03 - Gameplay Systems/Frostbound Harbour.md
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

HERE = os.path.dirname(os.path.abspath(__file__))


def _load(name, *path):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, *path))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


vg = _load("valley_greybox", "..", "verdant_valley", "greybox.py")
lay = _load("harbour_layout", "layout.py")
# Linear colours, near the palette in the brief so light and dark already read right.
vg.COLOURS.update({"GB_Floor": (0.09, 0.15, 0.185), "GB_Wall": (0.24, 0.31, 0.4), "GB_Bed": (0.01, 0.025, 0.035), "GB_Snow": (0.45, 0.48, 0.57),
                   "GB_ThinIce": (0.29, 0.48, 0.54), "GB_Terrace": (0.2, 0.19, 0.19), "GB_Stair": (0.36, 0.28, 0.18), "GB_Cover": (0.5, 0.6, 0.68),
                   "GB_Landmark": (0.12, 0.065, 0.035), "GB_Rail": (0.18, 0.1, 0.06), "GB_Hazard": (0.42, 0.12, 0.05)})

CLIFF_RUN, CLIFF_TOP, PLATEAU = 2.5, 16.0, 14.0
GRID_HALF, GRID_STEP, RIM_POINTS = 46, 2, 28
ICE_THICK = 0.3
FOOT = -0.05                                                           # ramps start just under the ice
MAST_TOP = 9.5


def sheet_place(name, half):
    x, z, rx, rz = lay.SHEETS[name]
    return (x, z, rx, rz) if half == 1 else (-x, -z, rx, rz)


ALL_SHEETS = [sheet_place(name, half) for name in lay.SHEETS for half in (1, 2)]


def depth(x, z):
    """(metres of basin at a point, True on its sloping edge)"""
    for cx, cz, rx, rz in ALL_SHEETS:
        outer = math.hypot((x - cx) / rx, (z - cz) / rz)
        inner = math.hypot((x - cx) / (rx - lay.SHELF_RUN), (z - cz) / (rz - lay.SHELF_RUN))
        if inner <= 1.0:
            return lay.BED, False
        if outer < 1.0:
            return lay.BED * (1.0 - outer) / (inner - outer), True
    return 0.0, False


def to_edge(x, z):
    """Metres (roughly) from the nearest basin's outer or inner ring."""
    return min(abs(math.hypot((x - cx) / a, (z - cz) / b) - 1.0) * min(a, b)
               for cx, cz, rx, rz in ALL_SHEETS for a, b in ((rx, rz), (rx - lay.SHELF_RUN, rz - lay.SHELF_RUN)))


def build_terrain():
    points, edges = [], []
    for sheet in ALL_SHEETS:
        for grow in (0.0, -lay.SHELF_RUN):
            first = len(points)
            points += lay.ellipse(sheet, RIM_POINTS, grow)
            edges += [(first + i, first + (i + 1) % RIM_POINTS) for i in range(RIM_POINTS)]
    n = GRID_HALF // GRID_STEP
    for i in range(-n, n + 1):
        for j in range(-n, n + 1):
            x, z = i * GRID_STEP, j * GRID_STEP
            if to_edge(x, z) > 0.6 and not depth(x, z)[1]:
                points.append((x, z))
    verts, _, faces, *_ = delaunay_2d_cdt([Vector(p) for p in points], edges, [], 0, 1e-4)
    bm = bmesh.new()
    made = [bm.verts.new(vg.to_blender(v.x, -depth(v.x, v.y)[0], v.y)) for v in verts]
    for face in faces:
        f = bm.faces.new([made[i] for i in face])
        f.normal_update()
        if f.normal.z < 0.0:
            f.normal_flip()
        f.material_index = 1 if f.calc_center_median().z < -0.05 else 0
    vg._object("GB_Terrain", bm, "GB_Floor", "GB_Bed")


def build_cliffs(rim):
    """Ice cliffs along one open run of rim corners: flat faces to wall-run, a snowy plateau behind."""
    bm = bmesh.new()
    rows = []
    for x, z in rim:
        r = math.hypot(x, z)
        top = CLIFF_TOP + 4.0 * noise.noise(Vector((x * 0.08, z * 0.08, 9.0)))
        rows.append([bm.verts.new(vg.to_blender(x + x / r * out, y, z + z / r * out)) for out, y in
                     ((-0.2, -2.0), (CLIFF_RUN, top), (CLIFF_RUN + PLATEAU, top + 1.5))])
    for a, b in zip(rows, rows[1:]):
        for k in (0, 1):
            f = bm.faces.new((a[k], b[k], b[k + 1], a[k + 1]))
            f.material_index = k
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    for f in bm.faces:
        f.normal_update()
        c = f.calc_center_median()
        if f.normal.dot(Vector((-c.x, -c.y, 30.0))) < 0.0:
            f.normal_flip()
    vg._object("GB_Cliff", bm, "GB_Wall", "GB_Snow")


def build_half(half):
    place = (lambda pts: list(pts)) if half == 1 else lay.twin

    def solid(role, pts, tops, material, base=-1.6):
        vg.prism(role, place(pts), base, tops, material)

    def mark(name, p, y=0.0):
        (x, z), = place([p])
        vg.marker(name, x, y, z)

    def rail(a, b, off_a, off_b, y_a, y_b):
        """Raised edge along the ship from `a` to `b` metres out, its outer face `off` metres off the keel."""
        t = [math.copysign(abs(o) - vg.RAIL_T, o) for o in (off_a, off_b)]
        solid("GB_Rail", [lay.keel(a, off_a), lay.keel(b, off_b), lay.keel(b, t[1]), lay.keel(a, t[0])],
              [y_a + vg.RAIL_H, y_b + vg.RAIL_H, y_b + vg.RAIL_H, y_a + vg.RAIL_H], "GB_Rail")

    # The ship: the snapped deck dips to the ice, then a level deck. Rails open at the gangplank and one gap to jump off.
    top, w = lay.DECK_Y, lay.HULL_HALF
    knee, taper, end = lay.HULL_FROM + lay.DECK_RAMP_RUN, 27.0, lay.HULL_TO
    solid("GB_DeckRamp", lay.DECK_RAMP, [FOOT, top, top, FOOT], "GB_Stair")
    solid("GB_Deck", [lay.keel(knee, w), lay.keel(taper, w), lay.keel(end, 2), lay.keel(end, -2), lay.keel(taper, -w), lay.keel(knee, -w)], top, "GB_Landmark")
    plank0, plank1 = lay.PLANK_AT - lay.PLANK_W / 2, lay.PLANK_AT + lay.PLANK_W / 2
    for side in (w, -w):
        rail(lay.HULL_FROM, knee, side, side, FOOT, top)
        rail(taper, end, side, math.copysign(2, side), top, top)
    rail(knee, lay.DECK_GAP[0], w, w, top, top)
    rail(lay.DECK_GAP[1], taper, w, w, top, top)
    rail(knee, plank0, -w, -w, top, top)
    solid("GB_Rail", [lay.keel(end - vg.RAIL_T, 2), lay.keel(end, 2), lay.keel(end, -2), lay.keel(end - vg.RAIL_T, -2)], top + vg.RAIL_H, "GB_Rail")
    solid("GB_Gangplank", lay.PLANK, [top, top, FOOT, FOOT], "GB_Stair")
    for a, b in ((plank0, plank0 + vg.RAIL_T), (plank1 - vg.RAIL_T, plank1)):
        solid("GB_Rail", [lay.keel(a, -w), lay.keel(b, -w), lay.keel(b, -w - lay.PLANK_RUN), lay.keel(a, -w - lay.PLANK_RUN)],
              [top + vg.RAIL_H] * 2 + [FOOT + vg.RAIL_H] * 2, "GB_Rail")

    # Cargo boom and its hanging anchor (it hangs still until the hazards stage).
    (mx, mz), (ax, az) = lay.MAST_AT, lay.ANCHOR_AT
    pivot = lay.REST_GAP + lay.CHAIN
    solid("GB_Mast", vg.ring(mx, mz, 0.35, 6), MAST_TOP, "GB_Landmark", top - 0.5)
    length = math.hypot(ax - mx, az - mz)
    nx, nz = (az - mz) / length * 0.2, -(ax - mx) / length * 0.2
    solid("GB_Boom", [(mx - nx, mz - nz), (ax - nx, az - nz), (ax + nx, az + nz), (mx + nx, mz + nz)], pivot + 0.4, "GB_Landmark", pivot)
    solid("GB_Chain", vg.ring(ax, az, 0.08, 4), pivot + 0.1, "GB_Hazard", lay.REST_GAP + 2.0)
    solid("GB_Anchor", vg.ring(ax, az, lay.ANCHOR_HALF), lay.REST_GAP + 2.2, "GB_Hazard", lay.REST_GAP)
    mark("ANCHOR_%02d" % half, (ax, az), lay.REST_GAP)

    # Quay (north) or breakwater (south), the wall behind it under a roof too steep to stand on, stairs and ramp.
    x0, x1, z0, z1, y = lay.QUAY
    solid("GB_Quay", lay.QUAY_BLOCK, y, "GB_Terrace")
    front, back = lay.QUAY_WALL
    west, east = lay.RIM[0][0] - 4.0, lay.RIM[1][0] + 4.0            # runs on behind the cliffs, so no gap shows
    solid("GB_QuayWall", lay.rect(west, east, z0 - 3.0, z0), [back, back, front, front], "GB_Wall")
    solid("GB_QuayWall", lay.rect(x1, x1 + lay.QUAY_RAMP[2], z0, lay.QUAY_RAMP[0]), [front, front, y + 1.0, y + 1.0], "GB_Wall")   # no dead corner behind the ramp
    sx0, sx1, run = lay.QUAY_STAIRS
    for role, a, b, lift, material in (("GB_Stairs", sx0, sx1, 0.0, "GB_Stair"), ("GB_Rail", sx0, sx0 + vg.RAIL_T, vg.RAIL_H, "GB_Terrace"),
                                       ("GB_Rail", sx1 - vg.RAIL_T, sx1, vg.RAIL_H, "GB_Terrace")):
        solid(role, lay.rect(a, b, z1, z1 + run), [y + lift, y + lift, FOOT + lift, FOOT + lift], material)
    rz0, rz1, run = lay.QUAY_RAMP
    for role, a, b, lift, material in (("GB_QuayRamp", rz0, rz1, 0.0, "GB_Stair"), ("GB_Rail", rz1 - vg.RAIL_T, rz1, vg.RAIL_H, "GB_Terrace")):
        solid(role, lay.rect(x1, x1 + run, a, b), [y + lift, FOOT + lift, FOOT + lift, y + lift], material)

    for role, (x, z, hx, hz, h) in (("GB_LowRidge", lay.WAIST), ("GB_TallRidge", lay.TALL)):
        solid(role, lay.rect(x - hx, x + hx, z - hz, z + hz), h, "GB_Cover")

    for name in lay.SHEETS:
        pts = lay.ellipse(lay.SHEETS[name], RIM_POINTS)
        ob = vg.prism("GB_ThinIce_tmp", place(pts), -ICE_THICK, 0.0, "GB_ThinIce")
        ob.name = ob.data.name = "GB_ThinIce_%s_%d" % (name, half)
        for i, (x, z, _) in enumerate(lay.FLOES[name], start=1):
            mark("FLOE_%s_%d_%02d" % (name, half, i), (x, z), -0.1)

    south, tag = (1 if half == 1 else -1), "E" if half == 1 else "W"
    for i, p in enumerate(lay.FFA[half - 1::2]):
        vg.marker("SPAWN_FFA_%02d" % (2 * i + half), p[0], 0.0, p[1])
    for i, p in enumerate(lay.TEAM_A if south > 0 else lay.TEAM_B, start=1):
        vg.marker("SPAWN_TEAM_%s_%02d" % ("A" if south > 0 else "B", i), p[0], 0.0, p[1])
    vg.marker("SPAWN_DUEL_%d" % half, lay.DUEL[half - 1][0], 0.0, lay.DUEL[half - 1][1])
    stair_x, ramp_z = (sx0 + sx1) / 2, (rz0 + rz1) / 2
    for name, p, h in (("DeckFoot", lay.keel(lay.HULL_FROM - 1.5, 0), 0.0), ("DeckKnee", lay.keel(knee + 0.8, -0.5), top), ("Deck", lay.keel(lay.PLANK_AT, 0), top),
                       ("PlankTop", lay.keel(lay.PLANK_AT, -w + 0.6), top), ("PlankFoot", lay.keel(lay.PLANK_AT, -w - lay.PLANK_RUN - 1.5), 0.0),
                       ("ShipEnd", lay.keel(end + 3.5, 0), 0.0), ("Quay", ((x0 + x1) / 2, z1 - 3.0), y),
                       ("StairsTop", (stair_x, z1 - 1.0), y), ("StairsFoot", (stair_x, z1 + lay.QUAY_STAIRS[2] + 1.5), 0.0),
                       ("RampTop", (x1 - 1.0, ramp_z), y), ("RampFoot", (x1 + run + 1.5, ramp_z), 0.0)):
        mark("VIEW_%s_%s" % (name, tag), p, h)


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    build_terrain()
    build_cliffs(lay.RIM[1:6])
    build_cliffs(lay.RIM[6:] + lay.RIM[:1])
    build_half(1)
    build_half(2)
    x, z = lay.LIGHTHOUSE
    vg.prism("GB_Lighthouse", vg.ring(x, z, 2.2), 8.0, 32.0, "GB_Terrace")
    vg.prism("GB_LighthouseLamp", vg.ring(x, z, 1.5), 32.0, 34.5, "GB_Hazard")
    for i, (x, z) in enumerate(lay.RIM, start=1):
        vg.marker("CLIFF_%02d" % i, x, 0.0, z)
    vg.marker("VIEW_Middle", 0.0, 0.0, 0.0)


def open_edges(ob):
    """Edges with a face on one side only: cracks, unless they are the outside border."""
    uses = {}
    for poly in ob.data.polygons:
        for key in poly.edge_keys:
            uses[key] = uses.get(key, 0) + 1
    border = GRID_HALF - 0.01
    return [key for key, n in uses.items() if n != 2 and not all(
        max(abs(ob.data.vertices[v].co.x), abs(ob.data.vertices[v].co.y)) > border for v in key)]


def validate():
    """No cracks, spawns clear of thin ice and walls, every marker has its half-turn partner at the same height."""
    empties = {o.name: o.location.copy() for o in bpy.data.objects if o.type == "EMPTY"}
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    problems = ["cracks in %s: %d" % (o.name, len(open_edges(o))) for o in meshes if not o.name.startswith("GB_Cliff") and open_edges(o)]
    expected = {"SPAWN_DUEL_": 2, "SPAWN_FFA_": 8, "SPAWN_TEAM_": 6, "CLIFF_": 10, "ANCHOR_": 2, "FLOE_": 6, "VIEW_": 23}
    problems += ["%s: %d markers, not %d" % (p, sum(n.startswith(p) for n in empties), n_) for p, n_ in expected.items()
                 if sum(n.startswith(p) for n in empties) != n_]
    if sum(o.name.startswith("GB_ThinIce_") for o in meshes) != 4:
        problems.append("not four thin sheets")
    for name, at in empties.items():
        x, z = at.x, -at.y
        if name.startswith("SPAWN_") and (min(lay.to_poly((x, z), lay.ellipse(s)) for s in ALL_SHEETS) < 4.0 or lay.edge_distance((x, z), lay.RIM) < 1.5
                                          or not lay.inside((x, z), lay.RIM)):
            problems.append("spawn " + name)
        if not any((other - Vector((-at.x, -at.y, at.z))).length < 0.01 for other in empties.values()):
            problems.append("no partner for " + name)
    return {"meshes": len(meshes), "tris": sum(len(p.vertices) - 2 for o in meshes for p in o.data.polygons),
            "markers": len(empties), "problems": problems}


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    build()
    report = validate()
    out = os.path.join(args[0] if args else os.getcwd(), "assets", "environments", "frostbound_harbour", "harbour_greybox.glb")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True, export_apply=True)
    report["glb"] = out
    if len(args) > 1:
        vg.render(args[1])
    print("GREYBOX_REPORT " + json.dumps(report))
    if report["problems"]:
        sys.exit(1)
