"""Builds Steel's held and thrown blades as one GLB (D56): a thrown Shard (a kunai-like blade with a
ring pommel) and the Forged Blade greatsword. Flat painted colours (steel, dark steel, wrapped grip,
blue glow on the edges); ToonStyle shades them in game.

Origins (in Godot's axes): the Shard's origin is its guard with the point along -Z (so a flying shard
looks along its velocity); the Greatsword's origin is the middle of its grip with the blade along +Y.
The Anvil (Anvil Drop, 2026-12-19) has its origin in the middle of its base, ~2 m long along X
(horn at +X), 1.3 m tall, 1 m deep (owner-approved 2026-12-19). `--anvil` renders the preview of it.

Run (from the project folder):
  blender -b --factory-startup --python tools/blender/build_steel_props.py -- assets/vfx/steel/steel_props.glb [preview.png] [--anvil]
"""

import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

ARGS = sys.argv[sys.argv.index("--") + 1:]
ANVIL_PREVIEW = "--anvil" in ARGS  # preview shows the anvil instead of the blades
ARGS = [a for a in ARGS if a != "--anvil"]
OUT = ARGS[0]
PREVIEW = ARGS[1] if len(ARGS) > 1 else None

bpy.ops.wm.read_factory_settings(use_empty=True)

COLORS = {
    "Steel": ((0.70, 0.75, 0.82, 1.0), 0.85, 0.35, None),
    "DarkSteel": ((0.22, 0.25, 0.30, 1.0), 0.8, 0.45, None),
    "Grip": ((0.16, 0.11, 0.09, 1.0), 0.0, 0.9, None),
    "EdgeGlow": ((0.62, 0.82, 1.0, 1.0), 0.0, 0.5, 2.5),
    # The anvil's body: darker than the blades so it reads as heavy iron under bright arena light.
    "AnvilIron": ((0.11, 0.12, 0.15, 1.0), 0.6, 0.55, None),
}


def material(name):
    color, metallic, roughness, glow = COLORS[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = color
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if glow:
        bsdf.inputs["Emission Color"].default_value = color
        bsdf.inputs["Emission Strength"].default_value = glow
    return mat


MATS = {name: material(name) for name in COLORS}


def new_object(name, bm):
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def add_materials(obj, names):
    for name in names:
        obj.data.materials.append(MATS[name])


def blade_section(bm, along, half_width, half_thick, z_axis=False):
    """A diamond cross-section ring of 4 verts at `along` on the blade axis."""
    verts = []
    for x, t in ((half_width, 0.0), (0.0, half_thick), (-half_width, 0.0), (0.0, -half_thick)):
        verts.append(bm.verts.new((x, t, along) if z_axis else (x, along, t)))
    return verts


def loft(bm, rings, mat_index=0):
    faces = []
    for a, b in zip(rings, rings[1:]):
        for i in range(4):
            f = bm.faces.new((a[i], a[(i + 1) % 4], b[(i + 1) % 4], b[i]))
            f.material_index = mat_index
            faces.append(f)
    return faces


def cap(bm, ring, point, mat_index=0):
    tip = bm.verts.new(point)
    for i in range(4):
        f = bm.faces.new((ring[i], ring[(i + 1) % 4], tip))
        f.material_index = mat_index


def box(bm, center, size, mat_index):
    result = bmesh.ops.create_cube(bm, size=1.0)
    for v in result["verts"]:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2])) + Vector(center)
    for f in {f for v in result["verts"] for f in v.link_faces}:
        f.material_index = mat_index


def shard():
    """Thrown blade, ~0.6 m: diamond blade along -Z, short grip, ring pommel."""
    bm = bmesh.new()
    rings = [blade_section(bm, z, w, t, True) for z, w, t in ((-0.02, 0.055, 0.014), (-0.18, 0.07, 0.018), (-0.34, 0.05, 0.014))]
    loft(bm, rings, 0)
    cap(bm, rings[-1], (0.0, 0.0, -0.5), 0)
    # Glowing edge: a thin inner diamond poking out of the blade faces reads as a lit edge.
    edge = [blade_section(bm, z, w, t, True) for z, w, t in ((-0.05, 0.062, 0.004), (-0.3, 0.06, 0.004))]
    loft(bm, edge, 3)
    cap(bm, edge[-1], (0.0, 0.0, -0.47), 3)
    box(bm, (0.0, 0.0, 0.0), (0.09, 0.03, 0.03), 1)        # small guard
    box(bm, (0.0, 0.0, 0.08), (0.03, 0.03, 0.14), 2)        # wrapped grip
    # Ring pommel (octagon of boxes keeps it simple and faceted).
    for i in range(8):
        a = i / 8.0 * math.tau
        box(bm, (math.cos(a) * 0.045, 0.0, 0.2 + math.sin(a) * 0.045), (0.022, 0.02, 0.022), 1)
    obj = new_object("Shard", bm)
    add_materials(obj, ["Steel", "DarkSteel", "Grip", "EdgeGlow"])
    return obj


def greatsword():
    """Forged Blade, ~1.75 m: broad diamond blade along +Y, wide guard, long grip, heavy pommel."""
    bm = bmesh.new()
    sections = ((0.2, 0.13, 0.03), (0.7, 0.14, 0.032), (1.2, 0.12, 0.028), (1.45, 0.08, 0.02))
    rings = [blade_section(bm, y, w, t) for y, w, t in sections]
    loft(bm, rings, 0)
    cap(bm, rings[-1], (0.0, 1.62, 0.0), 0)
    edge = [blade_section(bm, y, w + 0.012, 0.005) for y, w, _t in sections[:3]]
    loft(bm, edge, 3)
    # Fuller: a dark groove down the middle of the flat (both sides).
    box(bm, (0.0, 0.7, 0.0), (0.035, 0.9, 0.07), 1)
    box(bm, (0.0, 0.17, 0.0), (0.42, 0.06, 0.08), 1)       # crossguard
    box(bm, (0.19, 0.2, 0.0), (0.06, 0.12, 0.09), 1)       # guard ends flare up
    box(bm, (-0.19, 0.2, 0.0), (0.06, 0.12, 0.09), 1)
    box(bm, (0.0, 0.0, 0.0), (0.045, 0.3, 0.045), 2)        # grip
    box(bm, (0.0, -0.18, 0.0), (0.09, 0.07, 0.09), 1)      # pommel
    obj = new_object("Greatsword", bm)
    add_materials(obj, ["Steel", "DarkSteel", "Grip", "EdgeGlow"])
    return obj


def ring_loft(bm, rings, mat_index):
    """Joins rings of equal vertex count into a closed tube."""
    n = len(rings[0])
    for a, b in zip(rings, rings[1:]):
        for i in range(n):
            f = bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
            f.material_index = mat_index


def anvil():
    """Anvil Drop's anvil, ~2 m: wide footing, pinched waist, heavy face block with a tapered horn
    at +X and a square heel at -X, a glowing rim on the striking face. Built Z-up, origin at the base."""
    bm = bmesh.new()
    box(bm, (0.0, 0.0, 0.12), (1.5, 0.95, 0.24), 1)          # footing slab
    box(bm, (0.0, 0.0, 0.3), (1.15, 0.75, 0.14), 1)          # footing step
    # Waist: a lofted block pinched in the middle (faceted, 4-sided).
    def rect(z, hx, hy):
        return [bm.verts.new((x, y, z)) for x, y in ((hx, hy), (-hx, hy), (-hx, -hy), (hx, -hy))]
    waist = [rect(0.37, 0.5, 0.33), rect(0.6, 0.32, 0.24), rect(0.82, 0.5, 0.33)]
    ring_loft(bm, waist, 0)
    box(bm, (0.0, 0.0, 1.0), (1.3, 0.62, 0.36), 0)           # face block
    box(bm, (-0.75, 0.0, 1.02), (0.25, 0.55, 0.3), 0)        # heel
    box(bm, (0.0, 0.0, 1.19), (1.2, 0.54, 0.03), 3)          # glowing rim on the striking face
    box(bm, (0.0, 0.0, 1.2), (1.12, 0.46, 0.03), 2)          # polished face plate inside the rim
    box(bm, (-0.3, 0.0, 1.22), (0.12, 0.12, 0.02), 1)        # hardy hole
    # Horn: hexagon section tapering to a point at +X.
    sections = ((0.65, 0.26, 1.03), (0.9, 0.2, 1.06), (1.08, 0.12, 1.08))
    rings = []
    for x, r, z in sections:
        rings.append([bm.verts.new((x, math.cos(a) * r, z + math.sin(a) * r * 0.75))
                      for a in (i / 6.0 * math.tau for i in range(6))])
    ring_loft(bm, rings, 0)
    tip = bm.verts.new((1.22, 0.0, 1.1))
    last = rings[-1]
    for i in range(6):
        f = bm.faces.new((last[i], last[(i + 1) % 6], tip))
        f.material_index = 0
    # Glowing seam down each side of the waist.
    box(bm, (0.0, 0.34, 0.6), (0.06, 0.02, 0.4), 3)
    box(bm, (0.0, -0.34, 0.6), (0.06, 0.02, 0.4), 3)
    obj = new_object("Anvil", bm)
    # Slot 0 (body) is iron; slot 2 ("Grip" in the blades) is the polished steel striking face.
    add_materials(obj, ["AnvilIron", "DarkSteel", "Steel", "EdgeGlow"])
    return obj


def finish(obj):
    bpy.context.view_layer.objects.active = obj
    for o in bpy.context.selected_objects:
        o.select_set(False)
    obj.select_set(True)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(obj.data)
    bm.free()
    for poly in obj.data.polygons:
        poly.use_smooth = False


objects = [shard(), greatsword()]
extra = [anvil()]
for o in extra:
    finish(o)
for o in objects:
    finish(o)
    # Built along Blender -Z (shard) / +Y (sword); a quarter turn about X puts them along Blender
    # +Y / +Z, which the Y-up glTF export turns into Godot -Z (shard point) / +Y (sword blade).
    o.rotation_euler = (math.radians(90), 0.0, 0.0)
    bpy.context.view_layer.objects.active = o
    for other in bpy.context.selected_objects:
        other.select_set(False)
    o.select_set(True)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
os.makedirs(os.path.dirname(os.path.abspath(OUT)), exist_ok=True)
objects += extra
for o in objects:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.abspath(OUT), export_format="GLB", use_selection=True,
                          export_apply=True, export_yup=True)
print("Wrote", OUT, "tris:", {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objects})

if PREVIEW:
    objects[0].location = (-0.5, 0.0, 1.2)
    objects[0].rotation_euler = (0.0, 0.0, math.radians(90))
    objects[1].location = (0.3, 0.0, 0.0)
    if ANVIL_PREVIEW:
        # Anvil preview: three-quarter view of the anvil alone, a sword for scale behind it.
        objects[0].hide_render = True
        objects[1].location = (-1.6, 0.6, 0.0)
        extra[0].location = (0.0, 0.0, 0.0)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE"
    scene.render.resolution_x = 900
    scene.render.resolution_y = 900
    world = bpy.data.worlds.new("World")
    world.color = (0.08, 0.08, 0.1)
    scene.world = world
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = 3.6 if ANVIL_PREVIEW else 2.2
    cam = bpy.data.objects.new("Cam", cam_data)
    if ANVIL_PREVIEW:
        cam.location = (3.2, -4.2, 2.6)
        cam.rotation_euler = (math.radians(68), 0.0, math.radians(37))
    else:
        cam.location = (0.0, -4.0, 0.8)
        cam.rotation_euler = (math.radians(90), 0.0, 0.0)
    bpy.context.collection.objects.link(cam)
    scene.camera = cam
    sun_data = bpy.data.lights.new("Sun", "SUN")
    sun_data.energy = 4.0
    sun = bpy.data.objects.new("Sun", sun_data)
    sun.rotation_euler = (math.radians(50), math.radians(-20), math.radians(30))
    bpy.context.collection.objects.link(sun)
    scene.render.filepath = os.path.abspath(PREVIEW)
    bpy.ops.render.render(write_still=True)
    print("Preview", PREVIEW)
