"""Builds the four original elemental fighters (plus a rival colour variant of each) from scratch.

There is no body under the clothes: the costume *is* the surface, so nothing can clip through it.
Every part is lofted from cross-section rings placed along the game's skeleton, and each vertex is
weighted to its nearest bones (restricted per part) so joints bend smoothly. Cloth panels (tunic
flaps, capes, ponytails) get hand-built weight gradients.

Run (from the project folder):
  blender -b --factory-startup --python tools/blender/build_heroes.py -- <skeleton_source.gltf> <out_dir> [element ...]
Writes <out_dir>/<element>_hero.glb and <element>_rival.glb. All designs are original.
"""

import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector
from mathutils.geometry import intersect_point_line

ARGS = sys.argv[sys.argv.index("--") + 1:]
SKELETON_PATH, OUT_DIR = ARGS[0], ARGS[1]
ONLY = set(ARGS[2:])

X, Y, Z = (1, 0, 0), (0, 1, 0), (0, 0, 1)

# ------------------------------------------------------------------ skeleton

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SKELETON_PATH)
ARMATURE = next(o for o in bpy.context.scene.objects if o.type == "ARMATURE")
ARMATURE.name = "Armature"
for obj in list(bpy.context.scene.objects):
    if obj.type == "MESH":
        bpy.data.objects.remove(obj, do_unlink=True)
BONES = {b.name: b for b in ARMATURE.data.bones}


def H(name):
    return Vector(BONES[name].head_local)


def T(name):
    return Vector(BONES[name].tail_local)


HIP = H("pelvis").z
CHEST = H("spine_03").z
NECK = H("neck_01").z
BODY_Y = H("pelvis").y * 0.6  # torso centre line; the character faces -Y

# ------------------------------------------------------------------ materials

_MATERIALS = {}


def mat(color, roughness=0.8, metallic=0.0, glow=None):
    key = (tuple(round(c, 3) for c in color), roughness, metallic, glow)
    if key in _MATERIALS:
        return _MATERIALS[key]
    m = bpy.data.materials.new(f"M{len(_MATERIALS)}")
    m.use_nodes = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if glow is not None:
        bsdf.inputs["Emission Color"].default_value = (*glow, 1.0)
        bsdf.inputs["Emission Strength"].default_value = 2.5
    m.diffuse_color = (*color, 1.0)
    _MATERIALS[key] = m
    return m


def metal(color):
    return mat(color, 0.35, 0.85)


def gem(color):
    return mat(color, 0.3, 0.0, glow=color)


WHITE_EYE = mat((0.9, 0.88, 0.85), 0.4)
PUPIL = mat((0.03, 0.02, 0.02), 0.3)

# ------------------------------------------------------------------ geometry

PARTS = []      # (object, allowed bones)
GRADIENTS = []  # (object, callable(vertex co) -> {bone: weight}) applied after skinning


class Ring:
    def __init__(self, center, a, b, material, squash_back=0.0, lift=None):
        self.center = Vector(center)
        self.a, self.b = a, b
        self.mat = material
        self.squash_back = squash_back  # flattens the +Y (back) half of torso rings
        self.lift = lift


def loft(name, rings, side, allowed, sides=12, cap_start=False, cap_end=False):
    bm = bmesh.new()
    materials = []
    for ring in rings:
        if ring.mat not in materials:
            materials.append(ring.mat)
    loops = []
    for i, ring in enumerate(rings):
        tangent = (rings[min(i + 1, len(rings) - 1)].center - rings[max(i - 1, 0)].center).normalized()
        right = (Vector(side) - tangent * tangent.dot(Vector(side))).normalized()
        forward = tangent.cross(right).normalized()
        loop = []
        for s in range(sides):
            theta = 2.0 * math.pi * s / sides
            sb = math.sin(theta)
            b = ring.b * (1.0 - ring.squash_back * sb if sb > 0 else 1.0)
            point = ring.center + right * ring.a * math.cos(theta) + forward * b * sb
            if ring.lift is not None:
                point += ring.lift(theta)
            loop.append(bm.verts.new(point))
        loops.append(loop)
    for i in range(len(loops) - 1):
        index = materials.index(rings[i].mat)
        for s in range(sides):
            f = bm.faces.new((loops[i][s], loops[i][(s + 1) % sides], loops[i + 1][(s + 1) % sides], loops[i + 1][s]))
            f.material_index = index
    for cap, loop, ring, other in ((cap_start, loops[0], rings[0], rings[1]), (cap_end, loops[-1], rings[-1], rings[-2])):
        if not cap:
            continue
        centre = bm.verts.new(ring.center + (ring.center - other.center).normalized() * 0.005)
        for s in range(sides):
            f = bm.faces.new((loop[s], loop[(s + 1) % sides], centre))
            f.material_index = materials.index(ring.mat)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _object(name, bm, materials, allowed)


def _object(name, bm, materials, allowed):
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for m in materials:
        mesh.materials.append(m)
    for polygon in mesh.polygons:
        polygon.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = ARMATURE
    PARTS.append((obj, allowed))
    return obj


def prim(name, kind, location, scale, material, allowed, rotation=(0, 0, 0), segments=10):
    bm = bmesh.new()
    if kind == "sphere":
        bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=max(4, segments // 2 + 1), radius=1.0)
    elif kind == "cone":
        bmesh.ops.create_cone(bm, cap_ends=True, segments=segments, radius1=1.0, radius2=0.0, depth=1.0)
    else:
        bmesh.ops.create_cube(bm, size=2.0)
    matrix = Matrix.Translation(Vector(location)) @ Euler(rotation).to_matrix().to_4x4() @ Matrix.Diagonal((*scale, 1.0))
    bmesh.ops.transform(bm, matrix=matrix, verts=bm.verts)
    return _object(name, bm, [material], allowed)


def panel(name, top_points, length, width_top, width_bottom, material, hem, gradient, outward, sag=0.0, rows=5):
    """Cloth panel hanging from a line (flaps, capes). `outward` is the direction the panel bows."""
    bm = bmesh.new()
    cols = 4
    grid = []
    centre_top = top_points
    for r in range(rows + 1):
        t = r / rows
        row = []
        width = width_top + (width_bottom - width_top) * t
        for c in range(cols + 1):
            u = c / cols - 0.5
            p = centre_top + Vector((u * width, 0, -length * t)) + Vector(outward) * (sag * t + 0.012 * math.sin(math.pi * (u + 0.5)))
            row.append(bm.verts.new(p))
        grid.append(row)
    materials = [material, hem]
    for r in range(rows):
        for c in range(cols):
            f = bm.faces.new((grid[r][c], grid[r][c + 1], grid[r + 1][c + 1], grid[r + 1][c]))
            f.material_index = 1 if r == rows - 1 else 0
    obj = _object(name, bm, materials, [])
    GRADIENTS.append((obj, gradient))
    return obj


# ------------------------------------------------------------------ body parts

def torso(p, d):
    w = d.get("width", 1.0)
    bulk = d.get("bulk", 1.0)
    rings = [
        Ring((0, BODY_Y, HIP - 0.04), 0.155 * w, 0.11 * bulk, p["pants"]),
        Ring((0, BODY_Y, HIP + 0.01), 0.165 * w, 0.115 * bulk, p["pants"]),
        Ring((0, BODY_Y, HIP + 0.045), 0.17 * w * d.get("belt_size", 1.0), 0.12 * bulk * d.get("belt_size", 1.0), p["belt"]),
        Ring((0, BODY_Y, HIP + 0.09), 0.167 * w * d.get("belt_size", 1.0), 0.118 * bulk * d.get("belt_size", 1.0), p["belt"]),
        Ring((0, BODY_Y - 0.005, HIP + 0.105), 0.152 * w, 0.108 * bulk, p["top"]),
        Ring((0, BODY_Y - 0.01, 1.15), 0.15 * w, 0.108 * bulk, p["top"]),
        Ring((0, BODY_Y - 0.012, 1.24), 0.178 * w, 0.124 * bulk, p["top"], squash_back=0.15),
        Ring((0, BODY_Y - 0.012, CHEST), 0.205 * w, 0.134 * bulk, p["top"], squash_back=0.22),
        Ring((0, BODY_Y - 0.004, 1.40), 0.222 * w, 0.13 * bulk, p["top"], squash_back=0.28),
        Ring((0, BODY_Y + 0.008, 1.465), 0.205 * w, 0.115 * bulk, p["yoke"]),
        Ring((0, BODY_Y + 0.015, 1.505), 0.13 * w, 0.092 * bulk, p["yoke"]),
        Ring((0, BODY_Y + 0.02, NECK + 0.01), 0.072 * d.get("neck", 1.0), 0.066 * d.get("neck", 1.0), p["skin"]),
    ]
    loft("Torso", rings, X, ["pelvis", "spine_01", "spine_02", "spine_03", "clavicle_l", "clavicle_r", "neck_01"], sides=16, cap_start=True)


def head(p, d):
    n0, h0 = H("neck_01"), H("Head")
    neck = d.get("neck", 1.0)
    loft("Neck", [Ring(n0 + Vector((0, -0.005, -0.03)), 0.07 * neck, 0.066 * neck, p["skin"]),
                  Ring(n0.lerp(h0, 0.5), 0.062 * neck, 0.06 * neck, p["skin"]),
                  Ring(h0 + Vector((0, 0, 0.015)), 0.064 * neck, 0.064 * neck, p["skin"])], Z, ["neck_01", "Head", "spine_03"], sides=10)
    c = Vector((0, h0.y - 0.008, h0.z - 0.012))

    def chin(theta):
        return Vector((0, -0.012 * max(0.0, -math.sin(theta)), 0))
    hair_line = d.get("hair_line", 0.145)
    top = p["hair"] if d.get("hair_cap", True) else p["skin"]
    rings = [
        Ring(c + Vector((0, 0.0, 0.012)), 0.058, 0.06, p["skin"]),
        Ring(c + Vector((0, -0.006, 0.042)), 0.088, 0.096, p["skin"], lift=chin),
        Ring(c + Vector((0, -0.004, 0.082)), 0.1, 0.108, p["skin"]),
        Ring(c + Vector((0, 0.0, 0.117)), 0.104, 0.112, p["skin"]),
        Ring(c + Vector((0, 0.004, hair_line)), 0.1, 0.108, top),
        Ring(c + Vector((0, 0.008, 0.18)), 0.082, 0.092, top),
        Ring(c + Vector((0, 0.01, 0.2)), 0.045, 0.055, top),
    ]
    loft("Head", rings, X, ["Head"], sides=14, cap_end=True)
    front = c.y - 0.108
    eye_z = c.z + 0.105
    for side in (-1, 1):
        prim(f"EyeWhite{side}", "sphere", (0.034 * side, front + 0.012, eye_z), (0.019, 0.008, 0.013), WHITE_EYE, ["Head"], segments=10)
        prim(f"Iris{side}", "sphere", (0.033 * side, front + 0.006, eye_z - 0.001), (0.009, 0.004, 0.0105), p.get("iris", PUPIL), ["Head"], segments=10)
        prim(f"Pupil{side}", "sphere", (0.033 * side, front + 0.0035, eye_z - 0.001), (0.004, 0.002, 0.005), PUPIL, ["Head"], segments=8)
        prim(f"Brow{side}", "cube", (0.036 * side, front + 0.006, eye_z + 0.024), (0.024, 0.006, 0.0055), p["brows"], ["Head"],
             rotation=(0, d.get("brow_angle", -0.28) * side, 0))
    prim("Nose", "cone", (0, front - 0.006, c.z + 0.088), (0.013, 0.013, 0.035), p["skin"], ["Head"], rotation=(-1.35, 0, 0), segments=6)
    prim("Mouth", "cube", (0, front + 0.006, c.z + 0.055), (0.018, 0.004, 0.003), mat((0.3, 0.12, 0.1)), ["Head"])
    for side in (-1, 1):
        prim(f"Ear{side}", "sphere", (0.102 * side, c.y + 0.005, c.z + 0.1), (0.012, 0.022, 0.03), p["skin"], ["Head"], segments=8)
    HAIRSTYLES[d["hair"]](p, d, c, front)


# --- hairstyles ---

def hair_spiky(p, d, c, front):
    for i, (dx, dz, dy, tilt, size) in enumerate([(-0.06, 0.17, 0.03, -0.35, 0.05), (0.0, 0.2, 0.02, 0.0, 0.055), (0.06, 0.17, 0.03, 0.35, 0.05),
                                                   (-0.035, 0.15, 0.08, -0.2, 0.045), (0.035, 0.15, 0.08, 0.2, 0.045), (0.0, 0.12, 0.1, 0.0, 0.05),
                                                   (-0.08, 0.12, 0.05, -0.6, 0.035), (0.08, 0.12, 0.05, 0.6, 0.035)]):
        prim(f"Spike{i}", "cone", (dx, c.y + dy, c.z + dz), (size, size, 0.15), p["hair"], ["Head"], rotation=(-2.2, tilt, 0), segments=6)
    headband(p, c, front, gem_mat=p.get("gem"))


def hair_ponytail(p, d, c, front):
    # Swept-back hair with a long tail down the back; the tail follows the neck and upper back.
    prim("HairBack", "sphere", (0, c.y + 0.03, c.z + 0.12), (0.108, 0.098, 0.1), p["hair"], ["Head"], segments=12)
    start = Vector((0, c.y + 0.11, c.z + 0.14))
    points = [start, start + Vector((0, 0.04, -0.06)), start + Vector((0, 0.06, -0.16)), start + Vector((0, 0.065, -0.28)), start + Vector((0, 0.06, -0.38))]
    radii = [0.03, 0.034, 0.03, 0.022, 0.008]
    tail = loft("Ponytail", [Ring(pt, r, r, p["hair"]) for pt, r in zip(points, radii)], X, [], sides=8, cap_end=True)
    top_z = start.z

    def gradient(co):
        t = max(0.0, min(1.0, (top_z - co.z) / 0.38))
        return {"Head": 1.0 - t, "neck_01": t * 0.5, "spine_03": t * 0.5}
    GRADIENTS.append((tail, gradient))
    prim("HairTie", "sphere", tuple(start + Vector((0, 0.01, -0.01))), (0.034, 0.02, 0.022), p["accent"], ["Head"], segments=8)
    for side in (-1, 1):  # front locks framing the face
        loft(f"Lock{side}", [Ring((0.085 * side, front + 0.03, c.z + 0.15), 0.014, 0.014, p["hair"]),
                             Ring((0.095 * side, front + 0.035, c.z + 0.07), 0.012, 0.012, p["hair"]),
                             Ring((0.09 * side, front + 0.04, c.z + 0.02), 0.004, 0.004, p["hair"])], Y, ["Head"], sides=6, cap_end=True)


def hair_cropped_beard(p, d, c, front):
    prim("Crop", "sphere", (0, c.y + 0.012, c.z + 0.14), (0.106, 0.112, 0.085), p["hair"], ["Head"], segments=12)

    # Beard: a jaw ring that wraps the chin and lower cheeks.
    loft("Beard", [Ring(c + Vector((0, -0.01, 0.07)), 0.103, 0.108, p["hair"]),
                   Ring(c + Vector((0, -0.016, 0.04)), 0.094, 0.104, p["hair"]),
                   Ring(c + Vector((0, -0.028, 0.012)), 0.072, 0.088, p["hair"]),
                   Ring(c + Vector((0, -0.045, -0.012)), 0.036, 0.04, p["hair"])], X, ["Head"], sides=14, cap_end=True)
    prim("Moustache", "cube", (0, front - 0.004, c.z + 0.068), (0.03, 0.008, 0.007), p["hair"], ["Head"])
    headband(p, c, front, gem_mat=None, height=0.128)


def hair_topknot(p, d, c, front):
    prim("HairCap", "sphere", (0, c.y + 0.02, c.z + 0.135), (0.1, 0.1, 0.075), p["hair"], ["Head"], segments=12)
    prim("Bun", "sphere", (0, c.y + 0.04, c.z + 0.215), (0.045, 0.045, 0.04), p["hair"], ["Head"], segments=10)
    prim("BunTie", "sphere", (0, c.y + 0.04, c.z + 0.19), (0.04, 0.04, 0.012), p["accent"], ["Head"], segments=10)
    prim("Bead", "sphere", (0, front + 0.002, c.z + 0.155), (0.012, 0.008, 0.012), p["gem"], ["Head"], segments=8)


HAIRSTYLES = {"spiky": hair_spiky, "ponytail": hair_ponytail, "cropped_beard": hair_cropped_beard, "topknot": hair_topknot}


def headband(p, c, front, gem_mat, height=0.135):
    loft("Headband", [Ring(c + Vector((0, 0.0, height - 0.008)), 0.107, 0.115, p["band"]),
                      Ring(c + Vector((0, 0.002, height + 0.01)), 0.105, 0.113, p["band"])], X, ["Head"], sides=14)
    if gem_mat is not None:
        prim("BandGem", "sphere", (0, front - 0.007, c.z + height), (0.014, 0.008, 0.016), gem_mat, ["Head"], segments=8)


def arm(p, d, side):
    s = "l" if side > 0 else "r"
    up, low, hand = H(f"upperarm_{s}"), H(f"lowerarm_{s}"), H(f"hand_{s}")
    thick = d.get("arm", 1.0)
    sleeve = d["sleeve"]  # "short", "long", "flared", "none"
    top, upper, fore = p["sleeve"], p["sleeve"], p["skin"]
    if sleeve == "none":
        upper = p["skin"]
    rings = [Ring(Vector((up.x * 0.72, up.y - 0.005, up.z + 0.005)), 0.074 * thick, 0.07 * thick, p["yoke"]),
             Ring(up + Vector((0.02 * side, 0, 0.005)), 0.072 * thick, 0.066 * thick, p["yoke"] if sleeve != "none" else p["skin"]),
             Ring(up.lerp(low, 0.3), 0.06 * thick, 0.058 * thick, top if sleeve != "none" else p["skin"])]
    if sleeve == "short" or sleeve == "none":
        rings += [Ring(up.lerp(low, 0.42), 0.056 * thick, 0.054 * thick, p["skin"]),
                  Ring(up.lerp(low, 0.75), 0.051 * thick, 0.05 * thick, p["skin"]),
                  Ring(low, 0.045 * thick, 0.046 * thick, p["skin"]),
                  Ring(low.lerp(hand, 0.3), 0.048 * thick, 0.047 * thick, p["skin"]),
                  Ring(low.lerp(hand, 0.55), 0.044 * thick, 0.041 * thick, p["wrist"]),
                  Ring(low.lerp(hand, 0.85), 0.039 * thick, 0.035 * thick, p["wrist"]),
                  Ring(hand + Vector((-0.004 * side, 0, 0)), 0.035 * thick, 0.031 * thick, p["wrist"])]
    elif sleeve == "long":
        rings += [Ring(up.lerp(low, 0.75), 0.056, 0.055, upper), Ring(low, 0.052, 0.052, upper),
                  Ring(low.lerp(hand, 0.5), 0.054, 0.052, upper), Ring(low.lerp(hand, 0.82), 0.06, 0.056, p["cuff"]),
                  Ring(hand + Vector((-0.015 * side, 0, 0)), 0.062, 0.058, p["cuff"]),
                  Ring(hand + Vector((-0.012 * side, 0, 0)), 0.034, 0.03, p["skin"])]
    else:  # flared: loose sleeve widening toward the wrist
        rings += [Ring(up.lerp(low, 0.75), 0.06, 0.058, upper), Ring(low, 0.062, 0.06, upper),
                  Ring(low.lerp(hand, 0.45), 0.072, 0.068, upper), Ring(low.lerp(hand, 0.85), 0.084, 0.078, p["cuff"]),
                  Ring(hand + Vector((-0.02 * side, 0, 0)), 0.086, 0.08, p["cuff"]),
                  Ring(hand + Vector((-0.018 * side, 0, 0)), 0.034, 0.03, p["skin"])]
    loft(f"Arm_{s}", rings, Z, [f"clavicle_{s}", f"upperarm_{s}", f"lowerarm_{s}", f"hand_{s}"], sides=10)
    tip = hand + (T(f"hand_{s}") - hand).normalized() * 0.13
    loft(f"Hand_{s}", [Ring(hand + Vector((-0.01 * side, 0, 0)), 0.028, 0.036, p["skin"]),
                       Ring(hand.lerp(tip, 0.3), 0.03, 0.05, p["skin"]),
                       Ring(hand.lerp(tip, 0.7), 0.026, 0.05, p["skin"]),
                       Ring(hand.lerp(tip, 0.92), 0.02, 0.042, p["skin"]),
                       Ring(tip, 0.012, 0.028, p["skin"])], Z, [f"hand_{s}"], sides=8, cap_end=True)
    thumb = H(f"thumb_01_{s}")
    thumb_tip = T(f"thumb_01_{s}") + (T(f"thumb_01_{s}") - thumb) * 0.9
    loft(f"Thumb_{s}", [Ring(thumb - (thumb_tip - thumb) * 0.3, 0.02, 0.02, p["skin"]), Ring(thumb.lerp(thumb_tip, 0.5), 0.018, 0.018, p["skin"]),
                        Ring(thumb_tip, 0.013, 0.013, p["skin"])], Z, [f"hand_{s}"], sides=8, cap_end=True)
    for extra in d.get("arm_extras", []):
        extra(p, s, side, up, low, hand)


def leg(p, d, side):
    s = "l" if side > 0 else "r"
    hip, knee, ankle = H(f"thigh_{s}"), H(f"calf_{s}"), H(f"foot_{s}")
    loose = d.get("pants_loose", 1.0)
    boot_top = d.get("boot_top", 0.0)  # 0 = ankle boots, 1 = boots up to the knee
    wrap = p.get("legwrap")
    rings = [Ring(hip + Vector((0, 0, 0.03)), 0.09, 0.095, p["pants"]),
             Ring(hip.lerp(knee, 0.15), 0.094 * loose, 0.098 * loose, p["pants"]),
             Ring(hip.lerp(knee, 0.55), 0.082 * loose, 0.086 * loose, p["pants"]),
             Ring(knee, 0.07 * loose, 0.072 * loose, p["pants"])]
    lower = [(0.35, 0.078 * loose, p["pants"]), (0.6, 0.072 * loose, p["pants"]), (0.68, 0.058, wrap or p["pants"]), (0.88, 0.05, wrap or p["pants"])]
    if boot_top > 0:
        lower = [(0.12, 0.072, p["boots"]), (0.2, 0.074, p["boots"]), (0.5, 0.066, p["boots"]), (0.85, 0.058, p["boots"])]
    for t, r, m in lower:
        rings.append(Ring(knee.lerp(ankle, t), r, r * 1.03, m))
    rings.append(Ring(ankle + Vector((0, 0, 0.02)), 0.05, 0.052, p["boots"]))
    loft(f"Leg_{s}", rings, X, ["pelvis", f"thigh_{s}", f"calf_{s}", f"foot_{s}"], sides=12)
    ball, toe = H(f"ball_{s}"), T(f"ball_{s}")
    foot = loft(f"Foot_{s}", [Ring(Vector((ankle.x, ankle.y + 0.045, 0.06)), 0.046, 0.05, p["boots"]),
                              Ring(Vector((ankle.x, ankle.y, 0.055)), 0.051, 0.056, p["boots"]),
                              Ring(Vector((ball.x, ball.y + 0.02, 0.04)), 0.049, 0.04, p["boots"]),
                              Ring(Vector((toe.x, toe.y + 0.02, 0.032)), 0.041, 0.028, p["boots"]),
                              Ring(Vector((toe.x, toe.y, 0.03)), 0.02, 0.016, p["boots"])], X,
                [f"foot_{s}", f"ball_{s}", f"calf_{s}"], sides=10, cap_start=True, cap_end=True)
    for v in foot.data.vertices:
        v.co.z = max(v.co.z, 0.0)


def flaps(p, d):
    """Tunic/robe panels. Split panels follow their own leg; a centre panel shares both."""
    length = d.get("flap_length", 0.29)
    top = HIP + 0.05
    for name, y_sign in (("Front", -1), ("Back", 1)):
        y = BODY_Y + y_sign * 0.12 * d.get("bulk", 1.0)
        if d.get("split_flaps"):
            for side in (-1, 1):
                s = "l" if side > 0 else "r"

                def gradient(co, s=s, top=top):
                    t = max(0.0, min(1.0, (top - co.z) / length))
                    return {"pelvis": 1.0 - 0.75 * t, f"thigh_{s}": 0.75 * t}
                panel(f"Flap{name}{side}", Vector((0.065 * side, y, top)), length, 0.11, 0.13, p["flap"], p["hem"], gradient,
                      (0, y_sign, 0), sag=0.03)
        else:
            def gradient(co, top=top):
                t = max(0.0, min(1.0, (top - co.z) / length))
                return {"pelvis": 1.0 - 0.6 * t, "thigh_l": 0.3 * t, "thigh_r": 0.3 * t}
            panel(f"Flap{name}", Vector((0, y, top)), length, 0.15, 0.19, p["flap"], p["hem"], gradient, (0, y_sign, 0), sag=0.025)


def cape(p, length, width):
    top = 1.46
    y = BODY_Y + 0.12

    def gradient(co):
        t = max(0.0, min(1.0, (top - co.z) / length))
        return {"spine_03": 1.0 - 0.6 * t, "spine_02": 0.45 * t, "spine_01": 0.15 * t}
    panel("Cape", Vector((0, y, top)), length, width, width * 1.35, p["cape"], p["hem"], gradient, (0, 1, 0), sag=0.06, rows=7)


# ------------------------------------------------------------------ element designs

def fire_extras(p):
    up = H("upperarm_l")
    prim("Pauldron", "sphere", (up.x + 0.01, up.y - 0.005, up.z + 0.055), (0.095, 0.09, 0.055), p["metal"], ["clavicle_l", "upperarm_l"],
         rotation=(0, -0.45, 0), segments=12)
    prim("PauldronGem", "sphere", (up.x + 0.03, up.y - 0.06, up.z + 0.07), (0.016, 0.01, 0.016), p["gem"], ["clavicle_l", "upperarm_l"], segments=8)
    path = [Vector((0.15, BODY_Y - 0.075, 1.45)), Vector((0.07, BODY_Y - 0.14, 1.36)), Vector((-0.02, BODY_Y - 0.145, 1.27)),
            Vector((-0.09, BODY_Y - 0.132, 1.18)), Vector((-0.13, BODY_Y - 0.116, 1.08))]
    loft("ChestSash", [Ring(pt, 0.028, 0.006, p["metal"]) for pt in path], Y, ["spine_02", "spine_03", "spine_01", "clavicle_l"], sides=6)
    buckle(p)


def water_extras(p):
    # White over-fold collar crossing the chest, a hip pouch and a shell pendant.
    for side in (-1, 1):
        path = [Vector((0.07 * side, BODY_Y - 0.05, 1.5)), Vector((0.045 * side, BODY_Y - 0.125, 1.42)), Vector((0.0, BODY_Y - 0.138, 1.32))]
        loft(f"Collar{side}", [Ring(pt, 0.032, 0.007, p["accent"]) for pt in path], Y, ["spine_03", "spine_02", "neck_01"], sides=6)
    prim("Pouch", "sphere", (-0.17, BODY_Y - 0.02, HIP + 0.0), (0.045, 0.035, 0.055), p["belt"], ["pelvis", "thigh_r"], segments=10)
    prim("Pendant", "sphere", (0, BODY_Y - 0.142, 1.31), (0.018, 0.008, 0.022), p["gem"], ["spine_03", "spine_02"], segments=8)


def earth_extras(p):
    for side in (-1, 1):
        s = "l" if side > 0 else "r"
        up = H(f"upperarm_{s}")
        prim(f"StonePlate{s}", "cube", (up.x + 0.015 * side, up.y, up.z + 0.06), (0.08, 0.075, 0.022), p["metal"], [f"clavicle_{s}", f"upperarm_{s}"],
             rotation=(0, -0.22 * side, 0.0))
        prim(f"StoneStud{s}", "sphere", (up.x + 0.03 * side, up.y - 0.05, up.z + 0.07), (0.014, 0.008, 0.014), p["gem"], [f"clavicle_{s}", f"upperarm_{s}"], segments=8)
    buckle(p, size=1.5)


def air_extras(p):
    cape(p, 0.42, 0.24)
    # Scarf around the neck with a tail blowing back.
    loft("Scarf", [Ring((0, BODY_Y + 0.02, NECK + 0.0), 0.088, 0.083, p["accent"]),
                   Ring((0, BODY_Y + 0.02, NECK + 0.03), 0.082, 0.078, p["accent"])], X, ["neck_01", "spine_03"], sides=14)
    tail_top = Vector((0.04, BODY_Y + 0.1, NECK - 0.0))
    tail = loft("ScarfTail", [Ring(tail_top, 0.03, 0.008, p["accent"]), Ring(tail_top + Vector((0.03, 0.05, -0.12)), 0.032, 0.008, p["accent"]),
                              Ring(tail_top + Vector((0.05, 0.08, -0.24)), 0.026, 0.008, p["accent"])], X, [], sides=6, cap_end=True)
    GRADIENTS.append((tail, lambda co: {"neck_01": 0.4, "spine_03": 0.6}))


def lightning_extras(p):
    # A zigzag bolt sash across the chest, banded forearms and a gem at the collar.
    path = [Vector((0.15, BODY_Y - 0.075, 1.46)), Vector((0.05, BODY_Y - 0.14, 1.38)), Vector((0.1, BODY_Y - 0.145, 1.3)),
            Vector((-0.03, BODY_Y - 0.14, 1.22)), Vector((0.02, BODY_Y - 0.13, 1.14)), Vector((-0.12, BODY_Y - 0.116, 1.07))]
    loft("BoltSash", [Ring(pt, 0.026, 0.006, p["accent"]) for pt in path], Y, ["spine_02", "spine_03", "spine_01", "clavicle_l"], sides=6)
    for side in (-1, 1):
        s = "l" if side > 0 else "r"
        up, low, hand = H(f"upperarm_{s}"), H(f"lowerarm_{s}"), H(f"hand_{s}")
        for k, t in enumerate((0.35, 0.65)):
            loft(f"ForearmBand_{s}{k}", [Ring(low.lerp(hand, t - 0.05), 0.05, 0.048, p["accent"]), Ring(low.lerp(hand, t + 0.05), 0.048, 0.046, p["accent"])],
                 Z, [f"lowerarm_{s}"], sides=8)
    prim("CollarGem", "sphere", (0, BODY_Y - 0.11, 1.47), (0.02, 0.01, 0.024), p["gem"], ["spine_03", "neck_01"], segments=8)
    buckle(p)


def buckle(p, size=1.0):
    prim("Buckle", "cube", (0, BODY_Y - 0.122 * size ** 0.3, HIP + 0.068), (0.035 * size, 0.008, 0.028 * size), p["metal"], ["pelvis"])
    prim("BuckleGem", "sphere", (0, BODY_Y - 0.132 * size ** 0.3, HIP + 0.068), (0.013 * size, 0.006, 0.013 * size), p["gem"], ["pelvis"], segments=8)


def earth_bracers(p, s, side, up, low, hand):
    loft(f"Bracer_{s}", [Ring(low.lerp(hand, 0.25), 0.06, 0.058, p["metal"]), Ring(low.lerp(hand, 0.8), 0.054, 0.05, p["metal"])], Z,
         [f"lowerarm_{s}", f"hand_{s}"], sides=8, cap_start=False)
    loft(f"ArmBand_{s}", [Ring(up.lerp(low, 0.45), 0.062, 0.06, p["belt"]), Ring(up.lerp(low, 0.58), 0.06, 0.058, p["belt"])], Z, [f"upperarm_{s}"], sides=10)


SKIN_TONES = {"warm": (0.75, 0.47, 0.32), "tan": (0.6, 0.38, 0.25), "deep": (0.4, 0.24, 0.15), "light": (0.82, 0.6, 0.47)}


def palette(skin, **colors):
    p = {"skin": mat(SKIN_TONES[skin], 0.65)}
    for key, value in colors.items():
        p[key] = value
    return p


DESIGNS = {
    "fire": {
        "design": {"hair": "spiky", "sleeve": "short", "flap_length": 0.29, "brow_angle": -0.3},
        "hero": dict(skin="warm", top=mat((0.45, 0.04, 0.03), 0.75), yoke=mat((0.27, 0.02, 0.02)), sleeve=mat((0.45, 0.04, 0.03)),
                     pants=mat((0.05, 0.035, 0.035), 0.85), belt=metal((0.82, 0.52, 0.1)), metal=metal((0.82, 0.52, 0.1)),
                     wrist=mat((0.14, 0.1, 0.08), 0.9), boots=mat((0.11, 0.07, 0.05), 0.65), legwrap=mat((0.9, 0.33, 0.04)),
                     flap=mat((0.45, 0.04, 0.03), 0.75), hem=metal((0.82, 0.52, 0.1)), hair=mat((0.04, 0.03, 0.03), 0.6),
                     brows=mat((0.04, 0.03, 0.03)), band=mat((0.27, 0.02, 0.02)), gem=gem((1.0, 0.42, 0.05)), iris=mat((0.35, 0.16, 0.05), 0.3)),
        "rival": dict(skin="tan", top=mat((0.08, 0.06, 0.06), 0.75), yoke=mat((0.45, 0.04, 0.03)), sleeve=mat((0.08, 0.06, 0.06)),
                      pants=mat((0.3, 0.04, 0.03), 0.85), belt=metal((0.75, 0.75, 0.78)), metal=metal((0.75, 0.75, 0.78)),
                      wrist=mat((0.45, 0.04, 0.03), 0.9), boots=mat((0.05, 0.04, 0.04), 0.65), legwrap=mat((0.08, 0.06, 0.06)),
                      flap=mat((0.08, 0.06, 0.06), 0.75), hem=mat((0.6, 0.06, 0.04)), hair=mat((0.6, 0.62, 0.65), 0.6),
                      brows=mat((0.5, 0.5, 0.52)), band=mat((0.6, 0.06, 0.04)), gem=gem((1.0, 0.25, 0.05)), iris=mat((0.2, 0.05, 0.02), 0.3)),
        "extras": fire_extras,
    },
    "water": {
        "design": {"hair": "ponytail", "sleeve": "long", "flap_length": 0.42, "split_flaps": True, "brow_angle": -0.12},
        "hero": dict(skin="light", top=mat((0.08, 0.32, 0.55), 0.7), yoke=mat((0.05, 0.18, 0.38)), sleeve=mat((0.08, 0.32, 0.55)),
                     cuff=mat((0.88, 0.9, 0.93), 0.8), pants=mat((0.03, 0.08, 0.2), 0.85), belt=mat((0.88, 0.9, 0.93), 0.8),
                     metal=metal((0.75, 0.8, 0.85)), wrist=mat((0.88, 0.9, 0.93)), boots=mat((0.03, 0.08, 0.2), 0.6),
                     flap=mat((0.08, 0.32, 0.55), 0.7), hem=mat((0.88, 0.9, 0.93), 0.8), hair=mat((0.12, 0.07, 0.04), 0.55),
                     brows=mat((0.12, 0.07, 0.04)), accent=mat((0.88, 0.9, 0.93), 0.8), gem=gem((0.3, 0.8, 1.0)), iris=mat((0.08, 0.25, 0.45), 0.3)),
        "rival": dict(skin="deep", top=mat((0.02, 0.22, 0.25), 0.7), yoke=mat((0.01, 0.1, 0.12)), sleeve=mat((0.02, 0.22, 0.25)),
                      cuff=mat((0.55, 0.75, 0.8), 0.8), pants=mat((0.01, 0.06, 0.08), 0.85), belt=mat((0.55, 0.75, 0.8), 0.8),
                      metal=metal((0.75, 0.8, 0.85)), wrist=mat((0.55, 0.75, 0.8)), boots=mat((0.01, 0.06, 0.08), 0.6),
                      flap=mat((0.02, 0.22, 0.25), 0.7), hem=mat((0.55, 0.75, 0.8), 0.8), hair=mat((0.02, 0.02, 0.03), 0.55),
                      brows=mat((0.02, 0.02, 0.03)), accent=mat((0.55, 0.75, 0.8), 0.8), gem=gem((0.2, 1.0, 0.85)), iris=mat((0.1, 0.06, 0.04), 0.3)),
        "extras": water_extras,
    },
    "earth": {
        "design": {"hair": "cropped_beard", "sleeve": "none", "width": 1.09, "bulk": 1.08, "arm": 1.12, "neck": 1.15, "belt_size": 1.06,
                   "flap_length": 0.24, "boot_top": 1.0, "pants_loose": 1.08, "brow_angle": -0.38, "arm_extras": [earth_bracers]},
        "hero": dict(skin="tan", top=mat((0.17, 0.28, 0.1), 0.85), yoke=mat((0.3, 0.19, 0.09), 0.7), sleeve=mat((0.17, 0.28, 0.1)),
                     pants=mat((0.42, 0.33, 0.2), 0.9), belt=mat((0.3, 0.19, 0.09), 0.7), metal=mat((0.42, 0.41, 0.38), 0.6, 0.2),
                     wrist=mat((0.3, 0.19, 0.09), 0.7), boots=mat((0.24, 0.15, 0.08), 0.7), flap=mat((0.3, 0.19, 0.09), 0.7),
                     hem=mat((0.17, 0.28, 0.1), 0.85), hair=mat((0.16, 0.1, 0.05), 0.7), brows=mat((0.16, 0.1, 0.05)),
                     band=mat((0.17, 0.28, 0.1)), gem=gem((0.45, 1.0, 0.3)), iris=mat((0.2, 0.25, 0.08), 0.3)),
        "rival": dict(skin="deep", top=mat((0.35, 0.15, 0.06), 0.85), yoke=mat((0.15, 0.1, 0.06), 0.7), sleeve=mat((0.35, 0.15, 0.06)),
                      pants=mat((0.2, 0.16, 0.1), 0.9), belt=mat((0.15, 0.1, 0.06), 0.7), metal=mat((0.3, 0.28, 0.26), 0.6, 0.2),
                      wrist=mat((0.15, 0.1, 0.06), 0.7), boots=mat((0.1, 0.07, 0.05), 0.7), flap=mat((0.15, 0.1, 0.06), 0.7),
                      hem=mat((0.35, 0.15, 0.06), 0.85), hair=mat((0.03, 0.03, 0.03), 0.7), brows=mat((0.03, 0.03, 0.03)),
                      band=mat((0.35, 0.15, 0.06)), gem=gem((1.0, 0.6, 0.2)), iris=mat((0.1, 0.06, 0.04), 0.3)),
        "extras": earth_extras,
    },
    "lightning": {
        "design": {"hair": "spiky", "sleeve": "none", "width": 0.97, "flap_length": 0.33, "split_flaps": True, "brow_angle": -0.32},
        "hero": dict(skin="light", top=mat((0.07, 0.07, 0.2), 0.7), yoke=mat((0.95, 0.8, 0.15), 0.6), sleeve=mat((0.07, 0.07, 0.2)),
                     pants=mat((0.04, 0.04, 0.09), 0.85), belt=mat((0.95, 0.8, 0.15), 0.6), metal=metal((0.85, 0.85, 0.95)),
                     wrist=mat((0.95, 0.8, 0.15), 0.6), boots=mat((0.05, 0.05, 0.08), 0.6), legwrap=mat((0.95, 0.8, 0.15), 0.6),
                     flap=mat((0.07, 0.07, 0.2), 0.7), hem=mat((0.95, 0.8, 0.15), 0.6), hair=mat((0.85, 0.87, 0.95), 0.5),
                     brows=mat((0.55, 0.57, 0.65)), band=mat((0.95, 0.8, 0.15), 0.6), accent=mat((0.98, 0.85, 0.2), 0.5),
                     gem=gem((0.65, 0.5, 1.0)), iris=mat((0.35, 0.28, 0.6), 0.3)),
        "rival": dict(skin="deep", top=mat((0.03, 0.03, 0.035), 0.7), yoke=mat((0.1, 0.75, 0.7), 0.6), sleeve=mat((0.03, 0.03, 0.035)),
                      pants=mat((0.06, 0.08, 0.1), 0.85), belt=mat((0.1, 0.75, 0.7), 0.6), metal=metal((0.7, 0.75, 0.8)),
                      wrist=mat((0.1, 0.75, 0.7), 0.6), boots=mat((0.03, 0.03, 0.035), 0.6), legwrap=mat((0.1, 0.75, 0.7), 0.6),
                      flap=mat((0.03, 0.03, 0.035), 0.7), hem=mat((0.1, 0.75, 0.7), 0.6), hair=mat((0.92, 0.93, 0.95), 0.5),
                      brows=mat((0.7, 0.7, 0.72)), band=mat((0.1, 0.75, 0.7), 0.6), accent=mat((0.2, 0.95, 0.85), 0.5),
                      gem=gem((0.3, 1.0, 0.9)), iris=mat((0.1, 0.3, 0.3), 0.3)),
        "extras": lightning_extras,
    },
    "air": {
        "design": {"hair": "topknot", "sleeve": "flared", "pants_loose": 1.18, "flap_length": 0.0, "brow_angle": -0.05, "width": 0.96},
        "hero": dict(skin="light", top=mat((0.85, 0.56, 0.12), 0.8), yoke=mat((0.75, 0.3, 0.06), 0.75), sleeve=mat((0.85, 0.56, 0.12)),
                     cuff=mat((0.75, 0.3, 0.06), 0.75), pants=mat((0.75, 0.3, 0.06), 0.8), belt=mat((0.9, 0.85, 0.7), 0.85),
                     metal=metal((0.8, 0.7, 0.4)), wrist=mat((0.9, 0.85, 0.7)), boots=mat((0.9, 0.85, 0.7), 0.8), legwrap=mat((0.9, 0.85, 0.7), 0.85),
                     flap=mat((0.85, 0.56, 0.12)), hem=mat((0.75, 0.3, 0.06)), cape=mat((0.75, 0.3, 0.06), 0.75),
                     hair=mat((0.05, 0.04, 0.03), 0.6), brows=mat((0.05, 0.04, 0.03)), accent=mat((0.9, 0.85, 0.7), 0.85),
                     gem=gem((0.5, 0.85, 1.0)), iris=mat((0.25, 0.18, 0.1), 0.3)),
        "rival": dict(skin="tan", top=mat((0.75, 0.72, 0.62), 0.8), yoke=mat((0.25, 0.3, 0.45), 0.75), sleeve=mat((0.75, 0.72, 0.62)),
                      cuff=mat((0.25, 0.3, 0.45), 0.75), pants=mat((0.25, 0.3, 0.45), 0.8), belt=mat((0.85, 0.55, 0.15), 0.85),
                      metal=metal((0.8, 0.7, 0.4)), wrist=mat((0.85, 0.55, 0.15)), boots=mat((0.2, 0.15, 0.1), 0.8), legwrap=mat((0.85, 0.55, 0.15), 0.85),
                      flap=mat((0.75, 0.72, 0.62)), hem=mat((0.25, 0.3, 0.45)), cape=mat((0.25, 0.3, 0.45), 0.75),
                      hair=mat((0.55, 0.3, 0.12), 0.6), brows=mat((0.4, 0.22, 0.1)), accent=mat((0.85, 0.55, 0.15), 0.85),
                      gem=gem((0.6, 1.0, 0.9)), iris=mat((0.1, 0.25, 0.3), 0.3)),
        "extras": air_extras,
    },
}


# ------------------------------------------------------------------ build + skin + export

def segment_distance(point, bone):
    head, tail = Vector(bone.head_local), Vector(bone.tail_local)
    _, t = intersect_point_line(point, head, tail)
    t = max(0.0, min(1.0, t))
    return (point - head.lerp(tail, t)).length


def skin_part(obj, allowed):
    for name in BONES:
        obj.vertex_groups.new(name=name)
    bones = [BONES[n] for n in allowed if n in BONES]
    if not bones:
        return
    for v in obj.data.vertices:
        nearest = sorted((segment_distance(v.co, b), b.name) for b in bones)[:3]
        weights = [(1.0 / max(dist, 0.004) ** 5, name) for dist, name in nearest]
        total = sum(w for w, _ in weights)
        for w, name in weights:
            if w / total > 0.02:
                obj.vertex_groups[name].add([v.index], w / total, "REPLACE")


def apply_gradient(obj, gradient):
    for v in obj.data.vertices:
        for name, weight in gradient(v.co).items():
            if weight > 0.001:
                obj.vertex_groups[name].add([v.index], weight, "REPLACE")


def build(element, variant):
    PARTS.clear()
    GRADIENTS.clear()
    spec = DESIGNS[element]
    d = spec["design"]
    p = palette(**spec[variant])
    p.setdefault("cuff", p["sleeve"])
    p.setdefault("cape", p["top"])
    p.setdefault("accent", p["metal"])
    p.setdefault("band", p["yoke"])
    torso(p, d)
    head(p, d)
    for side in (1, -1):
        arm(p, d, side)
        leg(p, d, side)
    if d.get("flap_length", 0.0) > 0.0:
        flaps(p, d)
    spec["extras"](p)
    for obj, allowed in PARTS:
        skin_part(obj, allowed)
    for obj, gradient in GRADIENTS:
        apply_gradient(obj, gradient)
    bpy.ops.object.select_all(action="DESELECT")
    for obj, _ in PARTS:
        obj.select_set(True)
        mod = obj.modifiers.new("Armature", "ARMATURE")
        mod.object = ARMATURE
    bpy.context.view_layer.objects.active = PARTS[0][0]
    bpy.ops.object.join()
    model = bpy.context.view_layer.objects.active
    model.name = f"{element.capitalize()}{variant.capitalize()}"
    bpy.ops.object.select_all(action="DESELECT")
    ARMATURE.select_set(True)
    model.select_set(True)
    path = os.path.join(OUT_DIR, f"{element}_{variant}.glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_animations=False)
    print("EXPORTED", path, "verts", len(model.data.vertices))
    bpy.data.objects.remove(model, do_unlink=True)


os.makedirs(OUT_DIR, exist_ok=True)
for element in DESIGNS:
    if ONLY and element not in ONLY:
        continue
    for variant in ("hero", "rival"):
        build(element, variant)
