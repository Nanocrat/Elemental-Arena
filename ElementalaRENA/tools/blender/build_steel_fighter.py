"""Builds the Steel fighter's source file (D56) from the Earth fighter: same body, head, rig and
garment shapes, restyled as a steel bender, plus Steel's own piece: a bandolier of throwing blades
across the chest (front and back, under the collar down to the right hip).

- Objects/materials/scripts renamed EF_ -> SF_ / ef_ -> sf_, scene Steel_Fighter.
- Palette: polished steel plates (stone armour), steel-blue tunic, charcoal trousers and cloth,
  silver trim (gold), glowing steel-blue gems, ash-black hair with silver tips, grey-blue eyes.
- Bandolier (SF_Bandolier): strap projected onto the tunic, five blades on the front; weights copied
  from the nearest tunic vertex, so it moves exactly with the torso.

Run (from the project folder):
  blender -b tools/blender/source/earth_fighter.blend --python tools/blender/build_steel_fighter.py -- tools/blender/source/steel_fighter.blend
Then export: blender -b tools/blender/source/steel_fighter.blend --python tools/blender/export_fighter_proto.py -- assets/characters/heroes/prototypes/steel_fighter_proto.glb
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

OUT = sys.argv[sys.argv.index("--") + 1]

scene = bpy.data.scenes["Earth_Fighter"]
scene.name = "Steel_Fighter"
bpy.context.window.scene = scene if bpy.context.window else None

# --- Renames ---------------------------------------------------------------------------
for obj in list(bpy.data.objects):
    if obj.name.startswith("EF_"):
        obj.name = "SF_" + obj.name[3:]
        if obj.data is not None:
            obj.data.name = obj.name
for mat in bpy.data.materials:
    if mat.name.startswith("EF_"):
        mat.name = "SF_" + mat.name[3:]
for text in list(bpy.data.texts):
    if text.name.startswith("ef_"):
        body = text.as_string().replace("EF_", "SF_").replace("ef_", "sf_").replace("Earth_Fighter", "Steel_Fighter")
        text.name = "sf_" + text.name[3:]
        text.clear()
        text.write(body)

# --- Palette ---------------------------------------------------------------------------
def paint(name, rgb, metallic=None, roughness=None, glow=0.0, new_name=None):
    mat = bpy.data.materials[name]
    if new_name:
        mat.name = new_name
    mat.diffuse_color = (*rgb, 1.0)
    bsdf = mat.node_tree.nodes.get("Principled BSDF") if mat.use_nodes else None
    if bsdf is None:
        return mat
    bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
    if metallic is not None:
        bsdf.inputs["Metallic"].default_value = metallic
    if roughness is not None:
        bsdf.inputs["Roughness"].default_value = roughness
    if glow > 0.0:
        bsdf.inputs["Emission Color"].default_value = (*rgb, 1.0)
        bsdf.inputs["Emission Strength"].default_value = glow
    return mat

paint("SF_Armor_Stone", (0.5, 0.55, 0.62), 0.85, 0.35, new_name="SF_Armor_Steel")
paint("SF_Cloth_Forest", (0.06, 0.11, 0.2), 0.0, 0.85, new_name="SF_Cloth_SteelBlue")
paint("SF_Cloth_Olive", (0.05, 0.055, 0.065), 0.0, 0.9, new_name="SF_Cloth_Charcoal")
paint("SF_Cloth_Brown", (0.035, 0.045, 0.07), 0.0, 0.9, new_name="SF_Cloth_Navy")
paint("SF_Metal_Gold", (0.72, 0.78, 0.86), 0.9, 0.3, new_name="SF_Metal_Silver")
paint("SF_Gem_Earth", (0.45, 0.72, 1.0), 0.0, 0.4, glow=2.5, new_name="SF_Gem_Steel")
paint("SF_Leather_Brown", (0.06, 0.045, 0.04), 0.0, 0.85, new_name="SF_Leather_Dark")
paint("SF_Hair_Dark", (0.04, 0.042, 0.05))
paint("SF_Hair_Brown", (0.09, 0.095, 0.11), new_name="SF_Hair_Ash")
paint("SF_Hair_Tip", (0.55, 0.6, 0.68), new_name="SF_Hair_Silver")
paint("SF_Skin", (0.62, 0.42, 0.3))
paint("face_skin_earth", (0.62, 0.42, 0.3), new_name="face_skin_steel")
paint("face_iris_earth", (0.35, 0.52, 0.72), new_name="face_iris_steel")
paint("face_brows_earth", (0.05, 0.05, 0.06), new_name="face_brows_steel")
paint("face_lids_earth", (0.04, 0.04, 0.05), new_name="face_lids_steel")

# --- Bandolier -------------------------------------------------------------------------
top = bpy.data.objects["SF_Top"]
arm = bpy.data.objects["Armature"]
depsgraph = bpy.context.evaluated_depsgraph_get()
top_world = [top.matrix_world @ v.co for v in top.data.vertices]
bvh = BVHTree.FromPolygons(top_world, [p.vertices[:] for p in top.data.polygons])

STRAP_HALF = 0.026
STRAP_LIFT = 0.012

def surface(x, z, front):
    """Point on the tunic surface at (x, z), seen from the front (-Y) or the back (+Y), lifted off it."""
    origin = Vector((x, -1.0 if front else 1.0, z))
    direction = Vector((0.0, 1.0 if front else -1.0, 0.0))
    hit, normal, _, _ = bvh.ray_cast(origin, direction)
    if hit is None:
        return None
    return hit + normal.normalized() * STRAP_LIFT, normal.normalized()

def strap_points(front):
    start, end = Vector((0.13, 0.0, 1.45)), Vector((-0.17, 0.0, 1.04))
    points = []
    for i in range(15):
        t = i / 14.0
        p = start.lerp(end, t)
        hit = surface(p.x, p.z, front)
        if hit:
            points.append(hit)
    return points

bm = bmesh.new()
mats = {"strap": 0, "silver": 1, "blade": 2, "glow": 3}

def ribbon(points):
    rows = []
    for i, (p, n) in enumerate(points):
        nxt = points[min(i + 1, len(points) - 1)][0]
        prv = points[max(i - 1, 0)][0]
        tangent = (nxt - prv).normalized()
        side = tangent.cross(n).normalized() * STRAP_HALF
        rows.append((bm.verts.new(p - side), bm.verts.new(p + side), p, n, tangent))
    for a, b in zip(rows, rows[1:]):
        f = bm.faces.new((a[0], a[1], b[1], b[0]))
        f.material_index = mats["strap"]
    return rows

def box(center, axes, half, mat):
    x, y, z = axes
    corners = []
    for sx in (-1, 1):
        for sy in (-1, 1):
            for sz in (-1, 1):
                corners.append(bm.verts.new(center + x * half[0] * sx + y * half[1] * sy + z * half[2] * sz))
    idx = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    for face in idx:
        f = bm.faces.new([corners[i] for i in face])
        f.material_index = mat

def blade(base, along, out, side):
    """A small throwing blade sheathed in the strap: diamond blade pointing `along`, short grip."""
    length, width, thick = 0.12, 0.022, 0.008
    tip = bm.verts.new(base + along * length + out * 0.004)
    mid = base + along * (length * 0.45)
    ring = [bm.verts.new(mid + side * width + out * 0.004), bm.verts.new(mid + out * (thick + 0.004)),
            bm.verts.new(mid - side * width + out * 0.004), bm.verts.new(mid - out * 0.0)]
    root = [bm.verts.new(base + side * width * 0.6 + out * 0.004), bm.verts.new(base + out * (thick + 0.002)),
            bm.verts.new(base - side * width * 0.6 + out * 0.004), bm.verts.new(base)]
    for i in range(4):
        f = bm.faces.new((ring[i], ring[(i + 1) % 4], tip))
        f.material_index = mats["blade"]
        f = bm.faces.new((root[i], root[(i + 1) % 4], ring[(i + 1) % 4], ring[i]))
        f.material_index = mats["blade"] if i in (0, 1) else mats["glow"]
    box(base - along * 0.03 + out * 0.008, (side, out, along), (0.026, 0.008, 0.006), mats["silver"])   # guard
    box(base - along * 0.065 + out * 0.008, (side, out, along), (0.008, 0.008, 0.03), mats["strap"])    # grip
    box(base - along * 0.1 + out * 0.008, (side, out, along), (0.014, 0.01, 0.008), mats["silver"])     # pommel ring

front = strap_points(True)
back = strap_points(False)
front_rows = ribbon(front)
ribbon(back)
# Five blades on the front strap, hilts down, points up and out across the chest.
for k in range(5):
    p, n, tangent = front_rows[3 + k * 2][2], front_rows[3 + k * 2][3], front_rows[3 + k * 2][4]
    side = tangent.cross(n).normalized()
    up = (-tangent).normalized()
    along = (up * 0.35 + side * -0.94).normalized()       # across the strap, tilted up
    blade(p + n * 0.006 - along * 0.02, along, n, n.cross(along).normalized())
# Silver buckle at the hip end.
p, n, tangent = front_rows[-2][2], front_rows[-2][3], front_rows[-2][4]
box(p + n * 0.006, (tangent.cross(n).normalized(), n, tangent), (0.04, 0.008, 0.032), mats["silver"])

mesh = bpy.data.meshes.new("SF_Bandolier")
bm.normal_update()
bmesh.ops.solidify(bm, geom=[f for f in bm.faces if f.material_index == mats["strap"]], thickness=0.006)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
bm.to_mesh(mesh)
bm.free()
band = bpy.data.objects.new("SF_Bandolier", mesh)
scene.collection.objects.link(band)
blade_mat = bpy.data.materials.new("SF_Blade")
blade_mat.use_nodes = True
bsdf = blade_mat.node_tree.nodes.get("Principled BSDF")
bsdf.inputs["Base Color"].default_value = (0.78, 0.82, 0.88, 1.0)
bsdf.inputs["Metallic"].default_value = 0.9
bsdf.inputs["Roughness"].default_value = 0.3
glow_mat = bpy.data.materials["SF_Gem_Steel"]
for m in (bpy.data.materials["SF_Leather_Dark"], bpy.data.materials["SF_Metal_Silver"], blade_mat, glow_mat):
    mesh.materials.append(m)
for poly in mesh.polygons:
    poly.use_smooth = False

# Weights: copy the nearest tunic vertex's groups (the tunic is already skinned).
group_names = {g.index: g.name for g in top.vertex_groups}
for name in group_names.values():
    band.vertex_groups.new(name=name)
kd_points = top_world
from mathutils.kdtree import KDTree
kd = KDTree(len(kd_points))
for i, co in enumerate(kd_points):
    kd.insert(co, i)
kd.balance()
for v in mesh.vertices:
    _, index, _ = kd.find(v.co)
    for g in top.data.vertices[index].groups:
        band.vertex_groups[group_names[g.group]].add([v.index], g.weight, "REPLACE")
band.parent = arm
band.matrix_parent_inverse = arm.matrix_world.inverted()
modifier = band.modifiers.new("Armature", "ARMATURE")
modifier.object = arm

# UVs like every other part (Smart UV Project), so the export has a UV layer.
for o in bpy.context.view_layer.objects:
    o.select_set(False)
bpy.context.view_layer.objects.active = band
band.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.02)
bpy.ops.object.mode_set(mode="OBJECT")

# Drop the default scene's leftovers from the active scene choice; save.
bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(OUT))
print("SAVED", OUT, "bandolier verts", len(mesh.vertices), "front", len(front), "back", len(back))

# Steel's kasa hat (its own script so it can be re-run on the saved file); saves to the same OUT.
exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "add_steel_hat.py")).read())
