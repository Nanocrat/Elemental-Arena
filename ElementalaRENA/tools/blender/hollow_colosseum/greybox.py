"""Hollow Colosseum greybox: the second Stone Arena rework. Keeps the approved floor, terrace, stairs,
ramps, gateways, cover and spawns of tools/blender/stone_arena/greybox.py (built by that script) and
adds the roofed mesa: a solid vault with a skylight, four giants, and the floor blocks that move.

Moving pieces are single objects at their RAISED place; Godot (ColosseumFloor) sinks them:
  GB_Move_Platform_01..04, GB_Move_Lane_01..02, GB_Move_Low_01..04 (low walls), GB_Break_Monolith_##.
Extra markers: HAZARD_Brazier_01..04 (where the braziers hang), GIANT_<Element> (their faces).

Run:
  blender -b --factory-startup --python tools/blender/hollow_colosseum/greybox.py -- <project_root> [render_dir]
Writes assets/environments/hollow_colosseum/colosseum_greybox.glb. All numbers are Godot metres.
Brief: Documentation/03 - Gameplay Systems/Stone Arena.md
"""

import importlib.util
import json
import math
import os
import sys

import bmesh
import bpy

_spec = importlib.util.spec_from_file_location(
    "stone_layout", os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "stone_arena", "greybox.py"))
base = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(base)

FLOOR_A, TERRACE_A, TERRACE_Y, BACK_TOP = base.FLOOR_A, base.TERRACE_A, base.TERRACE_Y, base.BACK_TOP
to_blender, on_face, octagon = base.to_blender, base.on_face, base.octagon

# Underside of the roof: (apothem, height) from the outer wall in to the lip of the skylight.
VAULT = ((41.0, 17.0), (36.0, 21.0), (30.0, 23.5), (20.0, 25.5), (11.0, 27.0))
ROOF_TOP = 36.0
SKYLIGHT_A = 11.0
SEATS = ((30.5, 35.0, 8.0), (35.0, 41.0, 11.0))           # two big tiers behind the terrace, out of reach
PLATFORMS = ((13.0, 6.25), (-13.0, 6.25), (13.0, -6.25), (-13.0, -6.25))
PLATFORM_SIZE, PLATFORM_H = 4.5, 2.5
LANES = ((5.0, 0.0), (-5.0, 0.0))
LANE_SIZE, LANE_H = (1.0, 9.0), 3.5
BRAZIERS = ((0.0, 13.5), (0.0, -13.5), (16.5, 0.0), (-16.5, 0.0))
BRAZIER_Y = 7.0
GIANTS = ((0, "Fire"), (2, "Water"), (4, "Earth"), (6, "Air"))   # octagon face -> element
GIANT_A, GIANT_DEPTH, GIANT_WIDE, GIANT_TOP = 34.5, 6.5, 9.0, 21.5

base.COLOURS.update({"GB_Move": (0.35, 0.72, 0.56), "GB_Vault": (0.42, 0.32, 0.28), "GB_Giant": (0.74, 0.6, 0.45)})


def ring_slab(role, k, inner, outer, top, material):
    """Roof piece over octagon face k between two (apothem, underside height) lines."""
    bm = bmesh.new()
    rows = []
    for a, y in (inner, outer):
        pts = octagon(a)
        rows.append([[bm.verts.new(to_blender(*pts[(k + i) % 8][:1], h, pts[(k + i) % 8][1])) for i in (0, 1)] for h in (y, top)])
    (il, ih), (ol, oh) = rows
    for quad in ((il[0], il[1], ol[1], ol[0]), (ih[0], oh[0], oh[1], ih[1]), (il[0], ih[0], ih[1], il[1]),
                 (ol[0], ol[1], oh[1], oh[0]), (il[0], ol[0], oh[0], ih[0]), (il[1], ih[1], oh[1], ol[1])):
        bm.faces.new(quad)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return base._object(base._name(role), bm, material)


def build():
    base.build()
    # Off with the open-air backdrop: seating, statues, obelisks. The low walls become moving pieces.
    for o in list(bpy.data.objects):
        if o.name.startswith("GB_OOB") or (o.name.startswith("GB_Landmark") and int(o.name[-2:]) > 6):
            bpy.data.objects.remove(o)
        elif o.name.startswith("GB_Cover_"):
            o.name = "GB_Move_Low_" + o.name[-2:]

    for k in range(8):
        for a0, a1, top in SEATS:
            base.ring_segment("GB_OOB", k, a0, a1, -1.0, top, "GB_OOB")
        base.ring_segment("GB_OOB", k, 41.0, 44.0, -1.0, ROOF_TOP, "GB_OOB")
        for outer, inner in zip(VAULT, VAULT[1:]):
            ring_slab("GB_Vault", k, inner, outer, ROOF_TOP, "GB_Vault")
    for k, element in GIANTS:
        x, z = on_face(k, GIANT_A, 0.0, 0.0)
        base.box("GB_Giant", x, z, GIANT_DEPTH, GIANT_WIDE, TERRACE_Y, GIANT_TOP, "GB_Giant", math.radians(45 * (k + 1)))
        x, z = on_face(k, GIANT_A - GIANT_DEPTH / 2, 0.0, 0.0)
        base.marker("GIANT_" + element, x, 15.5, z)

    for x, z in PLATFORMS:
        base.box("GB_Move_Platform", x, z, PLATFORM_SIZE, PLATFORM_SIZE, 0.0, PLATFORM_H, "GB_Move")
    for x, z in LANES:
        base.box("GB_Move_Lane", x, z, LANE_SIZE[0], LANE_SIZE[1], 0.0, LANE_H, "GB_Move")
    for i, (x, z) in enumerate(BRAZIERS, start=1):
        base.marker("HAZARD_Brazier_%02d" % i, x, BRAZIER_Y, z)


def export(root):
    out = os.path.join(root, "assets", "environments", "hollow_colosseum", "colosseum_greybox.glb")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True, export_apply=True)
    return out


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    build()
    report = base.validate()
    report["glb"] = export(args[0] if args else os.getcwd())
    if len(args) > 1:
        for o in bpy.data.objects:                          # look inside: no roof in the pictures
            o.hide_render = o.name.startswith("GB_Vault")
        base.render(args[1])
    print("GREYBOX_REPORT " + json.dumps(report))
    if report["problems"]:
        sys.exit(1)
