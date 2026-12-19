"""Adds Steel's hat (SF_Hat) to the Steel fighter's source file: a wide, faceted steel kasa
(conical hat) in dark gunmetal with raised silver ribs, a silver rim band and an apex cap, dark lining underneath.
Rigid on the Head bone, so it follows every animation exactly. Re-running replaces the old hat.

Run (from the project folder):
  blender -b tools/blender/source/steel_fighter.blend --python tools/blender/add_steel_hat.py -- tools/blender/source/steel_fighter.blend
build_steel_fighter.py runs this at its end, so a full rebuild keeps the hat.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

OUT = sys.argv[sys.argv.index("--") + 1]
scene = bpy.data.scenes["Steel_Fighter"]
arm = bpy.data.objects["Armature"]

old = bpy.data.objects.get("SF_Hat")
if old is not None:
    bpy.data.objects.remove(old, do_unlink=True)

SEGMENTS = 16          # faceted, matches the angular low-poly look
CENTER = Vector((0.0, 0.03, 0.0))
BRIM_Z = 1.765         # brim edge height: shades the brow, eyes still read
BRIM_R = 0.34
APEX_Z = 2.06
SHELL = 0.012          # steel thickness
TILT = math.radians(6.0)    # front edge dipped a touch, like the reference

def cone_point(r_frac: float, angle: float, lift: float = 0.0) -> Vector:
    """Point on the cone at fraction r_frac of the brim radius (0 = apex), lifted along +Z."""
    r = BRIM_R * r_frac
    z = APEX_Z + (BRIM_Z - APEX_Z) * r_frac + lift
    return Vector((math.cos(angle) * r, math.sin(angle) * r, z))

bm = bmesh.new()
mats = {"steel": 0, "silver": 1, "lining": 2}
# Concentric rings from apex to brim (a slight convex bow, like a woven kasa).
RINGS = [0.0, 0.16, 0.4, 0.7, 1.0]
BOW = [0.0, 0.012, 0.018, 0.012, 0.0]
outer = []
for frac, bow in zip(RINGS, BOW):
    if frac == 0.0:
        outer.append([bm.verts.new(cone_point(0.0, 0.0))])
        continue
    outer.append([bm.verts.new(cone_point(frac, 2 * math.pi * i / SEGMENTS + math.pi / SEGMENTS, bow))
                  for i in range(SEGMENTS)])
for i in range(SEGMENTS):
    j = (i + 1) % SEGMENTS
    f = bm.faces.new((outer[0][0], outer[1][i], outer[1][j]))
    f.material_index = mats["silver"]               # apex cap
    for k in range(1, len(outer) - 1):
        f = bm.faces.new((outer[k][i], outer[k + 1][i], outer[k + 1][j], outer[k][j]))
        f.material_index = mats["steel"]
# Shell thickness; the inner side becomes the dark lining.
bm.normal_update()
before = set(bm.faces)
bmesh.ops.solidify(bm, geom=list(bm.faces), thickness=SHELL)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
for f in bm.faces:
    if f not in before:
        f.material_index = mats["lining"] if f.normal.z < -0.2 else mats["silver"]

# Raised ribs on every other seam (reads as the woven spokes of the reference).
def rib(angle: float) -> None:
    """A triangular ridge following the bowed cone along one seam, from the apex cap to the brim."""
    side = Vector((-math.sin(angle), math.cos(angle), 0.0)) * 0.008
    rows = []
    for frac, bow in zip(RINGS[1:], BOW[1:]):
        p = cone_point(min(frac, 0.98), angle, bow - 0.002)    # base sinks just into the shell
        rows.append([bm.verts.new(p + side), bm.verts.new(p + Vector((0, 0, 0.014))), bm.verts.new(p - side)])
    for a, b in zip(rows, rows[1:]):
        for f in (bm.faces.new((a[0], b[0], b[1], a[1])), bm.faces.new((a[1], b[1], b[2], a[2]))):
            f.material_index = mats["silver"]
    for f in (bm.faces.new(rows[0]), bm.faces.new(list(reversed(rows[-1])))):
        f.material_index = mats["silver"]
for i in range(0, SEGMENTS, 2):
    rib(2 * math.pi * i / SEGMENTS + math.pi / SEGMENTS)

# Silver band round the brim edge.
band_in, band_out = [], []
for i in range(SEGMENTS):
    ang = 2 * math.pi * i / SEGMENTS + math.pi / SEGMENTS
    band_in.append(bm.verts.new(cone_point(1.0, ang, 0.004) * Vector((1.0, 1.0, 1.0))))
    p = cone_point(1.035, ang, -0.002)
    band_out.append(bm.verts.new(p))
band_low = [bm.verts.new(v.co + Vector((0, 0, -0.018))) for v in band_out]
for i in range(SEGMENTS):
    j = (i + 1) % SEGMENTS
    for quad in ((band_in[i], band_out[i], band_out[j], band_in[j]),
                 (band_out[i], band_low[i], band_low[j], band_out[j])):
        f = bm.faces.new(quad)
        f.material_index = mats["silver"]

# Place on the head: tilt forward, shift to the head centre.
tilt = Vector((1.0, 0.0, 0.0))
pivot = Vector((0.0, 0.0, BRIM_Z))
from mathutils import Matrix
rot = Matrix.Translation(pivot) @ Matrix.Rotation(TILT, 4, tilt) @ Matrix.Translation(-pivot)
bmesh.ops.transform(bm, matrix=Matrix.Translation(CENTER) @ rot, verts=bm.verts)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

mesh = bpy.data.meshes.new("SF_Hat")
bm.to_mesh(mesh)
bm.free()
hat = bpy.data.objects.new("SF_Hat", mesh)
scene.collection.objects.link(hat)
# Dark gunmetal like the black kasa references; plain steel shades near-white under ToonStyle.
gunmetal = bpy.data.materials.get("SF_Hat_Gunmetal") or bpy.data.materials["SF_Armor_Steel"].copy()
gunmetal.name = "SF_Hat_Gunmetal"
gunmetal.diffuse_color = (0.045, 0.05, 0.062, 1.0)
bsdf = gunmetal.node_tree.nodes.get("Principled BSDF")
bsdf.inputs["Base Color"].default_value = (0.045, 0.05, 0.062, 1.0)
bsdf.inputs["Metallic"].default_value = 0.45   # less glint: the cone faces the sun
bsdf.inputs["Roughness"].default_value = 0.6
for m in (gunmetal, bpy.data.materials["SF_Metal_Silver"], bpy.data.materials["SF_Cloth_Navy"]):
    mesh.materials.append(m)
for poly in mesh.polygons:
    poly.use_smooth = False

# Rigid on the head.
group = hat.vertex_groups.new(name="Head")
group.add(list(range(len(mesh.vertices))), 1.0, "REPLACE")
hat.parent = arm
hat.matrix_parent_inverse = arm.matrix_world.inverted()
modifier = hat.modifiers.new("Armature", "ARMATURE")
modifier.object = arm

for o in bpy.context.view_layer.objects:
    o.select_set(False)
bpy.context.view_layer.objects.active = hat
hat.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.02)
bpy.ops.object.mode_set(mode="OBJECT")

# Clearance check: how far hair pokes above the hat's inner surface (should be <= 0).
def inner_z(x: float, y: float) -> float:
    p = Vector((x, y, 0.0)) - CENTER
    r = p.length / BRIM_R
    return APEX_Z + (BRIM_Z - APEX_Z) * r - SHELL + math.sin(TILT) * p.y
poke = -1.0
for name in ("SF_HairLocks", "SF_HairCap", "SF_Head"):
    o = bpy.data.objects[name]
    for v in o.data.vertices:
        w = o.matrix_world @ v.co
        if (Vector((w.x, w.y, 0)) - CENTER).length < BRIM_R:
            poke = max(poke, w.z - inner_z(w.x, w.y))
print("HAT verts", len(mesh.vertices), "max hair poke above inner shell (m):", round(poke, 4))

bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(OUT))
print("SAVED", OUT)
