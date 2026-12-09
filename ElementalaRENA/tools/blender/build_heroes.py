"""Characters v2: builds the five original elemental fighters (plus a rival colour variant of each).

There is no body under the clothes: the costume *is* the surface, so nothing can clip through it.
Every part is lofted from cross-section rings placed along the game's skeleton, and each vertex is
weighted to its nearest bones (restricted per part) so joints bend smoothly. Cloth panels (tunic
flaps, capes, coat tails, sash ends) get hand-built weight gradients.

v2 look: heroic stylised proportions (bigger head, broad shoulders, tapered waist, chunky boots),
real hands with four jointed fingers and a thumb on the finger bones, big readable toon eyes,
strand-built hair, and a distinct silhouette per element.

Materials whose names start with "face" (eyes, brows, lids, mouth, nose) are skipped by the
in-game ink outline so the small facial features stay crisp instead of turning into blobs.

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
HEAD_SCALE = 1.2  # stylised: a bigger head reads better at game-camera distance

# ------------------------------------------------------------------ materials

_MATERIALS = {}


def mat(color, roughness=0.8, metallic=0.0, glow=None, name=None):
    key = (tuple(round(c, 3) for c in color), roughness, metallic, glow, name)
    if key in _MATERIALS:
        return _MATERIALS[key]
    m = bpy.data.materials.new(name or f"M{len(_MATERIALS)}")
    m.use_nodes = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if glow is not None:
        bsdf.inputs["Emission Color"].default_value = (*glow, 1.0)
        # Soft glow: higher values bloom into stars under the in-game toon lighting.
        bsdf.inputs["Emission Strength"].default_value = 0.7
    m.diffuse_color = (*color, 1.0)
    _MATERIALS[key] = m
    return m


def metal(color):
    return mat(color, 0.35, 0.85)


def gem(color):
    return mat(color, 0.3, 0.0, glow=color)


def face(color, name, glow=None):
    return mat(color, 0.5, 0.0, glow=glow, name=f"face_{name}")


EYE_WHITE = face((0.95, 0.94, 0.92), "eye")
PUPIL = face((0.02, 0.02, 0.03), "pupil")
HIGHLIGHT = face((1.0, 1.0, 1.0), "glint", glow=(1.0, 1.0, 1.0))
MOUTH = face((0.2, 0.06, 0.06), "mouth")

# ------------------------------------------------------------------ geometry

PARTS = []      # (object, allowed bones)
GRADIENTS = []  # (object, callable(vertex co) -> {bone: weight}) applied after skinning


class Ring:
    def __init__(self, center, a, b, material, squash_back=0.0, lift=None, wobble=None):
        self.center = Vector(center)
        self.a, self.b = a, b
        self.mat = material
        self.squash_back = squash_back  # flattens the +Y (back) half of torso rings
        self.lift = lift
        self.wobble = wobble  # (amount, lobes): bumpy rings for fur trims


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
            scale = 1.0
            if ring.wobble is not None:
                scale += ring.wobble[0] * math.cos(ring.wobble[1] * theta)
            b = ring.b * (1.0 - ring.squash_back * sb if sb > 0 else 1.0)
            point = ring.center + (right * ring.a * math.cos(theta) + forward * b * sb) * scale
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
        centre = bm.verts.new(ring.center + (ring.center - other.center).normalized() * min(ring.a, ring.b) * 0.5)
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


def prim(name, kind, location, scale, material, allowed, rotation=(0, 0, 0), segments=12):
    bm = bmesh.new()
    if kind == "sphere":
        bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=max(4, segments // 2 + 1), radius=1.0)
    elif kind == "cone":
        bmesh.ops.create_cone(bm, cap_ends=True, segments=segments, radius1=1.0, radius2=0.0, depth=1.0)
    elif kind == "cylinder":
        bmesh.ops.create_cone(bm, cap_ends=True, segments=segments, radius1=1.0, radius2=1.0, depth=1.0)
    else:
        bmesh.ops.create_cube(bm, size=2.0)
    matrix = Matrix.Translation(Vector(location)) @ Euler(rotation).to_matrix().to_4x4() @ Matrix.Diagonal((*scale, 1.0))
    bmesh.ops.transform(bm, matrix=matrix, verts=bm.verts)
    return _object(name, bm, [material], allowed)


def strand(name, points, radius, material, allowed, sides=6, flat=1.0, side=X):
    """A tapered tube along points: hair clumps, sash tails, spikes."""
    count = len(points)
    rings = []
    for i, point in enumerate(points):
        t = i / (count - 1)
        r = radius * (1.0 - 0.85 * t ** 1.3)
        rings.append(Ring(point, r, r * flat, material))
    return loft(name, rings, side, allowed, sides=sides, cap_start=True, cap_end=True)


def panel(name, top, length, width_top, width_bottom, material, hem, gradient, outward, sag=0.0, rows=5, cols=4, flare=0.0):
    """Cloth panel hanging from a line (flaps, capes, coat tails). `outward` is the direction it bows."""
    bm = bmesh.new()
    grid = []
    for r in range(rows + 1):
        t = r / rows
        row = []
        width = width_top + (width_bottom - width_top) * t
        for c in range(cols + 1):
            u = c / cols - 0.5
            bow = sag * t + 0.012 * math.sin(math.pi * (u + 0.5)) + flare * t * t * abs(u) * 2.0
            p = top + Vector((u * width, 0, -length * t)) + Vector(outward) * bow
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


def band(name, center, a, b, height, material, allowed, side=Z, sides=16, wobble=None, squash_back=0.0):
    """A short ring of cloth/metal around something (collars, cuffs, armbands, fur trims)."""
    c = Vector(center)
    axis = Vector(side)
    return loft(name, [Ring(c - axis * height * 0.5, a, b, material, squash_back=squash_back, wobble=wobble),
                       Ring(c + axis * height * 0.5, a * 0.98, b * 0.98, material, squash_back=squash_back, wobble=wobble)],
                X if side == Z else Z, allowed, sides=sides)


# ------------------------------------------------------------------ body parts

def chest_lift(amount):
    # Pushes the front of a chest ring forward a little (pecs / a rounded chest).
    return lambda theta: Vector((0, -amount * max(0.0, -math.sin(theta)) ** 2, 0))


def torso(p, d):
    w = d.get("width", 1.0)
    bulk = d.get("bulk", 1.0)
    waist = d.get("waist", 1.0)
    chest = d.get("chest", 1.0)
    belt = d.get("belt_size", 1.0)
    rings = [
        Ring((0, BODY_Y, HIP - 0.05), 0.15 * w, 0.108 * bulk, p["pants"]),
        Ring((0, BODY_Y, HIP + 0.0), 0.168 * w, 0.118 * bulk, p["pants"]),
        Ring((0, BODY_Y, HIP + 0.04), 0.168 * w * belt, 0.122 * bulk * belt, p["belt"]),
        Ring((0, BODY_Y, HIP + 0.1), 0.162 * w * belt * waist, 0.118 * bulk * belt, p["belt"]),
        Ring((0, BODY_Y - 0.004, HIP + 0.112), 0.146 * w * waist, 0.106 * bulk, p["top"]),
        Ring((0, BODY_Y - 0.008, 1.16), 0.148 * w * waist, 0.106 * bulk, p["top"]),
        Ring((0, BODY_Y - 0.012, 1.24), 0.178 * w * chest, 0.122 * bulk, p["top"], squash_back=0.12, lift=chest_lift(0.006)),
        Ring((0, BODY_Y - 0.014, CHEST), 0.212 * w * chest, 0.136 * bulk, p["top"], squash_back=0.2, lift=chest_lift(0.014)),
        Ring((0, BODY_Y - 0.008, 1.385), 0.232 * w * chest, 0.136 * bulk, p["top"], squash_back=0.26, lift=chest_lift(0.012)),
        Ring((0, BODY_Y + 0.004, 1.45), 0.226 * w * chest, 0.118 * bulk, p["yoke"], squash_back=0.2),
        Ring((0, BODY_Y + 0.014, 1.495), 0.16 * w, 0.094 * bulk, p["yoke"]),
        Ring((0, BODY_Y + 0.02, NECK + 0.01), 0.076 * d.get("neck", 1.0), 0.07 * d.get("neck", 1.0), p["skin"]),
    ]
    loft("Torso", rings, X, ["pelvis", "spine_01", "spine_02", "spine_03", "clavicle_l", "clavicle_r", "neck_01"], sides=24, cap_start=True)


def head(p, d):
    n0, h0 = H("neck_01"), H("Head")
    neck = d.get("neck", 1.0)
    loft("Neck", [Ring(n0 + Vector((0, -0.005, -0.03)), 0.074 * neck, 0.07 * neck, p["skin"]),
                  Ring(n0.lerp(h0, 0.5), 0.064 * neck, 0.062 * neck, p["skin"]),
                  Ring(h0 + Vector((0, 0, 0.02)), 0.062 * neck, 0.062 * neck, p["skin"])], Z, ["neck_01", "Head", "spine_03"], sides=12)
    first = len(PARTS)
    c = Vector((0, h0.y - 0.008, h0.z - 0.012))
    jaw = d.get("jaw", 1.0)

    def chin(theta):
        return Vector((0, -0.014 * max(0.0, -math.sin(theta)) ** 1.5, 0))
    hair_line = d.get("hair_line", 0.15)
    top = p["hair"] if d.get("hair_cap", True) else p["skin"]
    rings = [
        Ring(c + Vector((0, -0.012, -0.004)), 0.03 * jaw, 0.034, p["skin"]),
        Ring(c + Vector((0, -0.008, 0.018)), 0.07 * jaw, 0.082, p["skin"], lift=chin),
        Ring(c + Vector((0, -0.005, 0.05)), 0.09 * jaw, 0.1, p["skin"], lift=chin),
        Ring(c + Vector((0, -0.003, 0.085)), 0.099, 0.108, p["skin"]),
        Ring(c + Vector((0, 0.0, 0.12)), 0.103, 0.112, p["skin"]),
        Ring(c + Vector((0, 0.004, hair_line)), 0.101, 0.11, top),
        Ring(c + Vector((0, 0.008, 0.182)), 0.086, 0.096, top),
        Ring(c + Vector((0, 0.01, 0.205)), 0.05, 0.06, top),
    ]
    loft("Head", rings, X, ["Head"], sides=20, cap_end=True, cap_start=True)
    front = c.y - 0.108
    eye_z = c.z + 0.098
    tilt = d.get("eye_tilt", 0.12)
    skin_face = face(SKIN_TONES[d["skin"]], f"skin_{d['skin']}")
    for side in (-1, 1):
        ex = 0.037 * side
        prim(f"EyeWhite{side}", "sphere", (ex, front + 0.011, eye_z), (0.022, 0.008, 0.0165), EYE_WHITE, ["Head"],
             rotation=(0, tilt * side, 0), segments=12)
        prim(f"Iris{side}", "sphere", (ex - 0.002 * side, front + 0.0055, eye_z - 0.001), (0.0115, 0.0045, 0.0145), p["iris"], ["Head"], segments=12)
        prim(f"Pupil{side}", "sphere", (ex - 0.002 * side, front + 0.0028, eye_z - 0.0015), (0.0055, 0.0025, 0.0075), PUPIL, ["Head"], segments=8)
        prim(f"Glint{side}", "sphere", (ex + 0.003 * side, front + 0.0012, eye_z + 0.005), (0.0032, 0.0016, 0.0032), HIGHLIGHT, ["Head"], segments=6)
        # Upper lash line: a dark lid over the top of the eye gives the drawn look.
        prim(f"Lid{side}", "cube", (ex, front + 0.006, eye_z + 0.0145), (0.0235, 0.0055, 0.0032), p["lids"], ["Head"],
             rotation=(0, tilt * side * 1.2, 0))
        prim(f"Brow{side}", "cube", (ex + 0.002 * side, front + 0.004, eye_z + 0.033), (0.026, 0.007, 0.0065), p["brows"], ["Head"],
             rotation=(0, d.get("brow_angle", -0.28) * side, 0))
    prim("Nose", "cone", (0, front - 0.004, c.z + 0.074), (0.012, 0.012, 0.03), skin_face, ["Head"], rotation=(-1.3, 0, 0), segments=6)
    mouth_w = d.get("mouth", 0.018)
    prim("Mouth", "cube", (0, front - 0.0075 - d.get("mouth_forward", 0.0), c.z + 0.046), (mouth_w, 0.004, 0.0022), MOUTH, ["Head"], rotation=(0.25, 0, 0))
    for side in (-1, 1):
        prim(f"Ear{side}", "sphere", (0.103 * side, c.y + 0.006, c.z + 0.092), (0.013, 0.024, 0.032), p["skin"], ["Head"], segments=10)
    HAIRSTYLES[d["hair"]](p, d, c, front)
    # Stylised proportions: grow everything on the head around the chin.
    pivot = Vector((0, c.y, c.z))
    for obj, _ in PARTS[first:]:
        for v in obj.data.vertices:
            v.co = pivot + (v.co - pivot) * HEAD_SCALE
    return pivot


def head_point(c, offset):
    return c + Vector(offset)


# --- hairstyles (all built in head space before the head scale-up) ---

def hair_cap(p, c, scale=(0.108, 0.116, 0.088), z=0.142, y=0.012):
    prim("HairCap", "sphere", (0, c.y + y, c.z + z), scale, p["hair"], ["Head"], segments=16)


def spikes(p, c, specs, prefix):
    for i, (base, direction, length, radius) in enumerate(specs):
        b = c + Vector(base)
        dv = Vector(direction).normalized()
        bend = Vector((0, 0.25, -0.15)) * length  # tips sweep back a little
        points = [b, b + dv * length * 0.45, b + dv * length * 0.8 + bend * 0.4, b + dv * length + bend]
        strand(f"{prefix}{i}", points, radius, p["hair"], ["Head"], sides=7)


def hair_spiky(p, d, c, front):
    hair_cap(p, c)
    specs = []
    for side in (-1, 1):
        specs += [((0.045 * side, -0.06, 0.16), (0.45 * side, -0.55, 1.0), 0.11, 0.027),
                  ((0.065 * side, 0.0, 0.17), (0.75 * side, 0.1, 1.0), 0.1, 0.034),
                  ((0.07 * side, 0.07, 0.13), (0.7 * side, 0.9, 0.4), 0.1, 0.032),
                  ((0.088 * side, -0.02, 0.12), (1.0 * side, -0.1, 0.35), 0.07, 0.026)]
    specs += [((0.0, -0.07, 0.17), (0.0, -0.6, 1.0), 0.11, 0.034), ((0.0, 0.02, 0.2), (0.0, 0.3, 1.0), 0.12, 0.04),
              ((0.0, 0.09, 0.15), (0.0, 1.0, 0.45), 0.11, 0.036), ((0.0, 0.1, 0.08), (0.0, 1.0, -0.2), 0.08, 0.03)]
    spikes(p, c, specs, "Spike")
    headband(p, c, front, gem_mat=p.get("gem"))


def hair_swept(p, d, c, front):
    """Lightning: white hair swept hard back into long points, with one bang over the brow."""
    hair_cap(p, c, scale=(0.109, 0.118, 0.09))
    specs = []
    for side in (-1, 1):
        specs += [((0.05 * side, -0.05, 0.17), (0.3 * side, 1.0, 0.75), 0.15, 0.034),
                  ((0.08 * side, 0.0, 0.15), (0.55 * side, 1.0, 0.35), 0.15, 0.032),
                  ((0.09 * side, 0.04, 0.1), (0.7 * side, 1.0, 0.0), 0.12, 0.028)]
    specs += [((0.0, -0.06, 0.19), (0.0, 0.8, 1.0), 0.17, 0.04), ((0.0, 0.03, 0.19), (0.0, 1.0, 0.5), 0.17, 0.04),
              ((0.0, 0.08, 0.12), (0.0, 1.0, 0.0), 0.14, 0.036)]
    spikes(p, c, specs, "Swept")
    b = c + Vector((0.03, -0.1, 0.16))
    strand("Bang", [b, b + Vector((-0.02, -0.02, -0.03)), b + Vector((-0.04, -0.02, -0.06)), b + Vector((-0.05, -0.012, -0.075))],
           0.022, p["hair"], ["Head"], sides=7, flat=0.6)
    circlet(p, c, front)


def hair_ponytail(p, d, c, front):
    # Swept-back hair with a long tail down the back; the tail follows the neck and upper back.
    hair_cap(p, c, scale=(0.109, 0.116, 0.1), z=0.122, y=0.02)
    start = Vector((0, c.y + 0.11, c.z + 0.14))
    points = [start, start + Vector((0, 0.045, -0.06)), start + Vector((0, 0.065, -0.16)), start + Vector((0, 0.07, -0.28)),
              start + Vector((0, 0.06, -0.4)), start + Vector((0, 0.05, -0.47))]
    radii = [0.034, 0.04, 0.036, 0.028, 0.016, 0.006]
    tail = loft("Ponytail", [Ring(pt, r, r * 0.85, p["hair"]) for pt, r in zip(points, radii)], X, [], sides=10, cap_end=True)
    top_z = start.z
    pivot_z = c.z

    def gradient(co):
        # Vertices were scaled with the head; undo that to measure how far down the tail they are.
        z = pivot_z + (co.z - pivot_z) / HEAD_SCALE
        t = max(0.0, min(1.0, (top_z - z) / 0.42))
        return {"Head": 1.0 - t, "neck_01": t * 0.5, "spine_03": t * 0.5}
    GRADIENTS.append((tail, gradient))
    prim("HairTie", "sphere", tuple(start + Vector((0, 0.012, -0.012))), (0.036, 0.022, 0.024), p["accent"], ["Head"], segments=10)
    for side in (-1, 1):  # front loops framing the face, each with a bead
        a = Vector((0.07 * side, front + 0.025, c.z + 0.17))
        points = [a, a + Vector((0.025 * side, -0.005, -0.06)), a + Vector((0.032 * side, -0.004, -0.12)), a + Vector((0.026 * side, 0.0, -0.16))]
        strand(f"Lock{side}", points, 0.016, p["hair"], ["Head"], sides=7)
        prim(f"LockBead{side}", "sphere", tuple(points[2] + Vector((0.002 * side, 0, 0))), (0.011, 0.011, 0.014), p["accent"], ["Head"], segments=8)
    for i, dx in enumerate((-0.05, -0.015, 0.025, 0.055)):  # soft bangs
        b = Vector((dx, front + 0.02, c.z + 0.19))
        strand(f"Fringe{i}", [b, b + Vector((dx * 0.25, -0.02, -0.035)), b + Vector((dx * 0.4, -0.022, -0.055))], 0.018, p["hair"], ["Head"], sides=6, flat=0.55)


def hair_cropped_beard(p, d, c, front):
    hair_cap(p, c, scale=(0.107, 0.114, 0.08), z=0.145)
    # Beard: a jaw ring that wraps the chin and lower cheeks, with a pointed tip.
    # The top ring tucks its front back into the cheeks so the beard starts below the eyes.
    def tuck(amount):
        return lambda theta: Vector((0, amount * max(0.0, -math.sin(theta)) ** 2, 0))
    loft("Beard", [Ring(c + Vector((0, -0.004, 0.052)), 0.104, 0.112, p["hair"], lift=tuck(0.045)),
                   Ring(c + Vector((0, -0.014, 0.03)), 0.1, 0.116, p["hair"], lift=tuck(0.008)),
                   Ring(c + Vector((0, -0.03, 0.012)), 0.084, 0.1, p["hair"]),
                   Ring(c + Vector((0, -0.046, -0.018)), 0.048, 0.054, p["hair"]),
                   Ring(c + Vector((0, -0.05, -0.04)), 0.014, 0.016, p["hair"])], X, ["Head"], sides=16, cap_end=True)
    for side in (-1, 1):
        a = Vector((0.006 * side, front - 0.006, c.z + 0.062))
        strand(f"Moustache{side}", [a, a + Vector((0.022 * side, 0.002, -0.004)), a + Vector((0.038 * side, 0.01, -0.016))], 0.009, p["hair"], ["Head"], sides=6)
    headband(p, c, front, gem_mat=None, height=0.13)


def hair_topknot(p, d, c, front):
    hair_cap(p, c, scale=(0.104, 0.11, 0.07), z=0.15)
    prim("Bun", "sphere", (0, c.y + 0.03, c.z + 0.225), (0.05, 0.05, 0.045), p["hair"], ["Head"], segments=12)
    prim("BunTie", "cylinder", (0, c.y + 0.03, c.z + 0.195), (0.034, 0.034, 0.02), p["accent"], ["Head"], segments=12)
    b = c + Vector((0, 0.03, 0.26))
    strand("BunTail", [b, b + Vector((0, 0.04, 0.0)), b + Vector((0, 0.08, -0.04)), b + Vector((0, 0.09, -0.09))], 0.018, p["hair"], ["Head"], sides=6)
    prim("Bead", "sphere", (0, front + 0.002, c.z + 0.158), (0.012, 0.008, 0.012), p["gem"], ["Head"], segments=8)


HAIRSTYLES = {"spiky": hair_spiky, "swept": hair_swept, "ponytail": hair_ponytail, "cropped_beard": hair_cropped_beard, "topknot": hair_topknot}


def headband(p, c, front, gem_mat, height=0.138):
    loft("Headband", [Ring(c + Vector((0, 0.0, height - 0.01)), 0.108, 0.117, p["band"]),
                      Ring(c + Vector((0, 0.002, height + 0.012)), 0.106, 0.115, p["band"])], X, ["Head"], sides=20)
    if gem_mat is not None:
        prim("BandGem", "sphere", (0, front - 0.008, c.z + height), (0.016, 0.009, 0.018), gem_mat, ["Head"], segments=10)
    for side in (-1, 1):  # knot tails at the back
        a = Vector((0.02 * side, c.y + 0.11, c.z + height))
        strand(f"BandTail{side}", [a, a + Vector((0.025 * side, 0.04, -0.04)), a + Vector((0.035 * side, 0.06, -0.1))], 0.014, p["band"], ["Head"], sides=5, flat=0.4)


def circlet(p, c, front):
    loft("Circlet", [Ring(c + Vector((0, 0.002, 0.128)), 0.107, 0.116, p["metal"]),
                     Ring(c + Vector((0, 0.003, 0.14)), 0.106, 0.115, p["metal"])], X, ["Head"], sides=20)
    a = Vector((0, front - 0.008, c.z + 0.136))
    # A small bolt on the brow: three offset bars.
    for i, (dx, dz, rot) in enumerate(((-0.006, 0.012, 0.6), (0.004, 0.0, -0.6), (-0.004, -0.012, 0.6))):
        prim(f"CircletBolt{i}", "cube", tuple(a + Vector((dx, 0, dz))), (0.012, 0.004, 0.004), p["gem"], ["Head"], rotation=(0, rot, 0))


def arm(p, d, side):
    s = "l" if side > 0 else "r"
    up, low, hand = H(f"upperarm_{s}"), H(f"lowerarm_{s}"), H(f"hand_{s}")
    thick = d.get("arm", 1.0)
    sleeve = d["sleeve"]  # "short", "long", "flared", "none"
    top, upper = p["sleeve"], p["sleeve"]
    shoulder = p["yoke"] if sleeve != "none" else p["skin"]
    if sleeve == "none":
        upper = p["skin"]
    # Deltoid: rounds the shoulder so the arm doesn't look bolted on.
    prim(f"Deltoid_{s}", "sphere", (up.x + 0.004 * side, up.y - 0.004, up.z + 0.0), (0.078 * thick, 0.072 * thick, 0.07 * thick),
         shoulder, [f"clavicle_{s}", f"upperarm_{s}"], segments=14)
    rings = [Ring(Vector((up.x * 0.75, up.y - 0.005, up.z + 0.004)), 0.076 * thick, 0.072 * thick, shoulder),
             Ring(up + Vector((0.03 * side, 0, 0.0)), 0.074 * thick, 0.07 * thick, shoulder),
             Ring(up.lerp(low, 0.3), 0.066 * thick, 0.062 * thick, top if sleeve != "none" else p["skin"])]
    wrap = p.get("armwrap", p["wrist"])
    if sleeve == "short" or sleeve == "none":
        rings += [Ring(up.lerp(low, 0.42), 0.06 * thick, 0.057 * thick, p["skin"]),
                  Ring(up.lerp(low, 0.75), 0.052 * thick, 0.05 * thick, p["skin"]),
                  Ring(low, 0.047 * thick, 0.047 * thick, p["skin"]),
                  Ring(low.lerp(hand, 0.25), 0.054 * thick, 0.05 * thick, p["skin"]),
                  Ring(low.lerp(hand, 0.5), 0.05 * thick, 0.046 * thick, wrap),
                  Ring(low.lerp(hand, 0.85), 0.042 * thick, 0.037 * thick, wrap),
                  Ring(hand + Vector((-0.004 * side, 0, 0)), 0.037 * thick, 0.032 * thick, wrap)]
    elif sleeve == "long":
        rings += [Ring(up.lerp(low, 0.75), 0.058, 0.056, upper), Ring(low, 0.054, 0.053, upper),
                  Ring(low.lerp(hand, 0.5), 0.056, 0.053, upper), Ring(low.lerp(hand, 0.8), 0.064, 0.058, p["cuff"]),
                  Ring(hand + Vector((-0.016 * side, 0, 0)), 0.066, 0.06, p["cuff"]),
                  Ring(hand + Vector((-0.012 * side, 0, 0)), 0.036, 0.032, p["skin"])]
    else:  # flared: loose sleeve widening toward the wrist
        rings += [Ring(up.lerp(low, 0.75), 0.064, 0.06, upper), Ring(low, 0.066, 0.062, upper),
                  Ring(low.lerp(hand, 0.45), 0.078, 0.072, upper), Ring(low.lerp(hand, 0.85), 0.094, 0.084, p["cuff"]),
                  Ring(hand + Vector((-0.02 * side, 0, 0)), 0.096, 0.086, p["cuff"]),
                  Ring(hand + Vector((-0.018 * side, 0, 0)), 0.036, 0.032, p["skin"])]
    loft(f"Arm_{s}", rings, Z, [f"clavicle_{s}", f"upperarm_{s}", f"lowerarm_{s}", f"hand_{s}"], sides=16)
    hand_parts(p, d, s, side)
    for extra in d.get("arm_extras", []):
        extra(p, s, side, up, low, hand)


def hand_parts(p, d, s, side):
    """Palm plus four jointed fingers and a thumb, each skinned to its own finger bones."""
    glove = p.get("glove", p["skin"])
    fingers = p.get("fingers", p["skin"])
    hand = H(f"hand_{s}")
    knuckle_x = H(f"middle_01_{s}").x
    mid_y = (H(f"index_01_{s}").y + H(f"pinky_01_{s}").y) * 0.5
    z = H(f"middle_01_{s}").z
    xs = [hand.x - 0.004 * side, hand.x + (knuckle_x - hand.x) * 0.35, hand.x + (knuckle_x - hand.x) * 0.75, knuckle_x + 0.004 * side]
    sizes = [(0.036, 0.03), (0.05, 0.032), (0.056, 0.028), (0.054, 0.022)]
    rings = [Ring(Vector((x, hand.y + (mid_y - hand.y) * min(1.0, i / 2), hand.z + (z - hand.z) * i / 3)), a, b, glove)
             for i, (x, (a, b)) in enumerate(zip(xs, sizes))]
    loft(f"Palm_{s}", rings, Y, [f"hand_{s}", f"index_01_{s}", f"middle_01_{s}", f"ring_01_{s}", f"pinky_01_{s}"], sides=10,
         cap_start=True, cap_end=True)
    for finger, girth in (("index", 1.0), ("middle", 1.05), ("ring", 0.98), ("pinky", 0.85)):
        names = [f"{finger}_01_{s}", f"{finger}_02_{s}", f"{finger}_03_{s}", f"{finger}_04_leaf_{s}"]
        points = [H(names[0]) - (T(names[0]) - H(names[0])) * 0.35] + [H(n) for n in names[1:]] + [T(names[-1]) - (T(names[-1]) - H(names[-1])) * 0.3]
        radii = [0.0155, 0.0148, 0.0136, 0.0124, 0.01]
        rings = [Ring(pt, r * girth, r * girth * 0.88, fingers) for pt, r in zip(points, radii)]
        loft(f"Finger_{finger}_{s}", rings, Y, [n for n in names[:3]], sides=7, cap_end=True)
    names = [f"thumb_01_{s}", f"thumb_02_{s}", f"thumb_03_{s}", f"thumb_04_leaf_{s}"]
    base = H(names[0])
    # Thumb tucked in toward the palm (the rest pose splays it a long way out).
    tuck = Vector((0.0, 0.018, 0.012))
    points = [base + Vector((-0.016 * side, 0.02, 0.012)), H(names[1]) + tuck * 0.6, H(names[2]) + tuck, H(names[3]) + tuck * 1.3,
              T(names[3]) - (T(names[3]) - H(names[3])) * 0.45 + tuck * 1.5]
    radii = [0.024, 0.019, 0.0165, 0.014, 0.0105]
    loft(f"Thumb_{s}", [Ring(pt, r, r * 0.9, fingers if i > 0 else glove) for i, (pt, r) in enumerate(zip(points, radii))], Y,
         [f"hand_{s}", names[0], names[1], names[2]], sides=7, cap_end=True)


def leg(p, d, side):
    s = "l" if side > 0 else "r"
    hip, knee, ankle = H(f"thigh_{s}"), H(f"calf_{s}"), H(f"foot_{s}")
    loose = d.get("pants_loose", 1.0)
    thigh = d.get("thigh", 1.0)
    boot_top = d.get("boot_top", 0.0)  # 0 = ankle boots, 1 = boots up to the knee
    wrap = p.get("legwrap")
    rings = [Ring(hip + Vector((0, 0, 0.03)), 0.092 * thigh, 0.097 * thigh, p["pants"]),
             Ring(hip.lerp(knee, 0.15), 0.098 * loose * thigh, 0.1 * loose * thigh, p["pants"]),
             Ring(hip.lerp(knee, 0.55), 0.084 * loose * thigh, 0.088 * loose * thigh, p["pants"]),
             Ring(knee, 0.072 * loose, 0.074 * loose, p["pants"])]
    lower = [(0.3, 0.08 * loose, p["pants"]), (0.58, 0.074 * loose, p["pants"]), (0.68, 0.06, wrap or p["pants"]), (0.88, 0.052, wrap or p["pants"])]
    if boot_top > 0:
        lower = [(0.1, 0.078, p["boots"]), (0.16, 0.08, p["boots"]), (0.5, 0.07, p["boots"]), (0.85, 0.062, p["boots"])]
    for t, r, m in lower:
        rings.append(Ring(knee.lerp(ankle, t), r, r * 1.03, m))
    rings.append(Ring(ankle + Vector((0, 0, 0.025)), 0.056, 0.058, p["boots"]))
    loft(f"Leg_{s}", rings, X, ["pelvis", f"thigh_{s}", f"calf_{s}", f"foot_{s}"], sides=16)
    if boot_top > 0:
        band(f"BootCuff_{s}", knee.lerp(ankle, 0.1) + Vector((0, 0, 0.01)), 0.086, 0.088, 0.035, p.get("boot_trim", p["boots"]), [f"calf_{s}", f"thigh_{s}"])
    ball, toe = H(f"ball_{s}"), T(f"ball_{s}")
    foot = loft(f"Foot_{s}", [Ring(Vector((ankle.x, ankle.y + 0.05, 0.064)), 0.05, 0.054, p["boots"]),
                              Ring(Vector((ankle.x, ankle.y, 0.06)), 0.056, 0.06, p["boots"]),
                              Ring(Vector((ball.x, ball.y + 0.02, 0.045)), 0.054, 0.044, p["boots"]),
                              Ring(Vector((toe.x, toe.y + 0.02, 0.036)), 0.046, 0.031, p["boots"]),
                              Ring(Vector((toe.x, toe.y - 0.004, 0.032)), 0.024, 0.018, p["boots"])], X,
                [f"foot_{s}", f"ball_{s}", f"calf_{s}"], sides=12, cap_start=True, cap_end=True)
    for v in foot.data.vertices:
        v.co.z = max(v.co.z, 0.012)
    sole = loft(f"Sole_{s}", [Ring(Vector((ankle.x, ankle.y + 0.05, 0.0)), 0.052, 0.03, p.get("sole", p["belt"])),
                              Ring(Vector((ankle.x, ankle.y, 0.0)), 0.058, 0.05, p.get("sole", p["belt"])),
                              Ring(Vector((toe.x, toe.y + 0.02, 0.0)), 0.05, 0.034, p.get("sole", p["belt"])),
                              Ring(Vector((toe.x, toe.y - 0.006, 0.0)), 0.024, 0.016, p.get("sole", p["belt"]))], Y,
                [f"foot_{s}", f"ball_{s}"], sides=10, cap_start=True, cap_end=True)
    for v in sole.data.vertices:  # flatten into a 2 cm slab
        v.co.z = 0.0 if v.co.z < 0.0 else 0.02


def flaps(p, d):
    """Tunic/robe panels. Split panels follow their own leg; a centre panel shares both."""
    front_length = d.get("flap_length", 0.29)
    back_length = d.get("flap_back", front_length)
    top = HIP + 0.05
    for name, y_sign, length in (("Front", -1, front_length), ("Back", 1, back_length)):
        if length <= 0.0:
            continue
        y = BODY_Y + y_sign * 0.124 * d.get("bulk", 1.0)
        if d.get("split_flaps"):
            for side in (-1, 1):
                s = "l" if side > 0 else "r"

                def gradient(co, s=s, top=top, length=length):
                    t = max(0.0, min(1.0, (top - co.z) / length))
                    return {"pelvis": 1.0 - 0.8 * t, f"thigh_{s}": 0.8 * t}
                panel(f"Flap{name}{side}", Vector((0.07 * side, y, top)), length, 0.12, 0.15, p["flap"], p["hem"], gradient,
                      (0.25 * side, y_sign, 0), sag=0.035, rows=6, flare=0.02)
        else:
            def gradient(co, top=top, length=length):
                t = max(0.0, min(1.0, (top - co.z) / length))
                return {"pelvis": 1.0 - 0.6 * t, "thigh_l": 0.3 * t, "thigh_r": 0.3 * t}
            panel(f"Flap{name}", Vector((0, y, top)), length, 0.16, 0.2, p["flap"], p["hem"], gradient, (0, y_sign, 0), sag=0.03, rows=6)


def cape(p, length, width):
    top = 1.47
    y = BODY_Y + 0.13

    def gradient(co):
        t = max(0.0, min(1.0, (top - co.z) / length))
        return {"spine_03": 1.0 - 0.6 * t, "spine_02": 0.45 * t, "spine_01": 0.15 * t}
    panel("Cape", Vector((0, y, top)), length, width, width * 1.45, p["cape"], p["hem"], gradient, (0, 1, 0), sag=0.07, rows=8, cols=6, flare=0.03)


def sash_tails(p, x, length, material):
    """Two cloth tails hanging from a knot on the hip."""
    top = HIP + 0.06
    s = "l" if x > 0 else "r"
    prim("SashKnot", "sphere", (x, BODY_Y - 0.1, top), (0.04, 0.03, 0.036), material, ["pelvis"], segments=10)
    for i, (dx, extra) in enumerate(((-0.018, 0.0), (0.022, -0.07))):
        def gradient(co, length=length + extra):
            t = max(0.0, min(1.0, (top - co.z) / length))
            return {"pelvis": 1.0 - 0.7 * t, f"thigh_{s}": 0.7 * t}
        panel(f"SashTail{i}", Vector((x + dx, BODY_Y - 0.118, top - 0.02)), length + extra, 0.045, 0.06, material, material, gradient,
              (0.2 if x > 0 else -0.2, -1, 0), sag=0.02, rows=5, cols=2)


# ------------------------------------------------------------------ element designs

def fire_extras(p):
    up = H("upperarm_l")
    # Layered gold pauldron with three flame points.
    prim("Pauldron", "sphere", (up.x + 0.02, up.y - 0.004, up.z + 0.06), (0.105, 0.098, 0.06), p["metal"], ["clavicle_l", "upperarm_l"],
         rotation=(0, -0.45, 0), segments=16)
    prim("PauldronLower", "sphere", (up.x + 0.06, up.y - 0.004, up.z + 0.02), (0.08, 0.085, 0.04), p["yoke"], ["upperarm_l"],
         rotation=(0, -0.8, 0), segments=14)
    for i, (dy, tilt, size) in enumerate(((-0.045, 0.25, 0.75), (0.0, 0.0, 1.0), (0.045, -0.25, 0.75))):
        base = Vector((up.x + 0.0, up.y + dy, up.z + 0.1))
        strand(f"Flame{i}", [base, base + Vector((-0.01, tilt * 0.05, 0.04 * size)), base + Vector((-0.03, tilt * 0.08, 0.08 * size))],
               0.022 * size, p["metal"], ["clavicle_l", "upperarm_l"], sides=6)
    prim("PauldronGem", "sphere", (up.x + 0.05, up.y - 0.09, up.z + 0.06), (0.018, 0.01, 0.018), p["gem"], ["clavicle_l", "upperarm_l"], segments=10)
    band("Collar", (0, BODY_Y + 0.02, NECK + 0.015), 0.088, 0.084, 0.05, p["yoke"], ["neck_01", "spine_03"])
    path = [Vector((0.16, BODY_Y - 0.08, 1.45)), Vector((0.07, BODY_Y - 0.15, 1.36)), Vector((-0.02, BODY_Y - 0.152, 1.27)),
            Vector((-0.09, BODY_Y - 0.138, 1.18)), Vector((-0.135, BODY_Y - 0.12, 1.08))]
    loft("ChestStrap", [Ring(pt, 0.03, 0.007, p["metal"]) for pt in path], Y, ["spine_02", "spine_03", "spine_01", "clavicle_l"], sides=6)
    sash_tails(p, -0.12, 0.34, p["sash"])
    buckle(p)


def water_extras(p):
    # White fur collar, crossing over-fold, hip pouch and a shell pendant.
    band("FurCollar", (0, BODY_Y + 0.016, 1.5), 0.13, 0.1, 0.045, p["accent"], ["spine_03", "neck_01", "clavicle_l", "clavicle_r"], wobble=(0.06, 9))
    for side in (-1, 1):
        path = [Vector((0.07 * side, BODY_Y - 0.06, 1.48)), Vector((0.045 * side, BODY_Y - 0.135, 1.4)), Vector((0.0, BODY_Y - 0.148, 1.3))]
        loft(f"Fold{side}", [Ring(pt, 0.034, 0.007, p["accent"]) for pt in path], Y, ["spine_03", "spine_02", "neck_01"], sides=6)
        s = "l" if side > 0 else "r"
        low, hand = H(f"lowerarm_{s}"), H(f"hand_{s}")
        band(f"FurCuff_{s}", low.lerp(hand, 0.78), 0.07, 0.064, 0.04, p["accent"], [f"lowerarm_{s}", f"hand_{s}"], side=X, wobble=(0.07, 8))
    prim("Pouch", "sphere", (-0.175, BODY_Y - 0.02, HIP + 0.0), (0.048, 0.038, 0.058), p["belt"], ["pelvis", "thigh_r"], segments=12)
    prim("PouchFlap", "sphere", (-0.18, BODY_Y - 0.036, HIP + 0.03), (0.046, 0.03, 0.022), p["accent"], ["pelvis", "thigh_r"], segments=10)
    prim("Pendant", "sphere", (0, BODY_Y - 0.152, 1.3), (0.02, 0.009, 0.024), p["gem"], ["spine_03", "spine_02"], segments=10)


def earth_extras(p):
    for side in (-1, 1):
        s = "l" if side > 0 else "r"
        up = H(f"upperarm_{s}")
        for k, (dz, dx, size, rot) in enumerate(((0.075, 0.0, 1.0, 0.25), (0.04, 0.05, 0.85, 0.55))):
            prim(f"Slab{s}{k}", "cube", (up.x + (0.02 + dx) * side, up.y, up.z + dz), (0.085 * size, 0.082 * size, 0.024),
                 p["metal"], [f"clavicle_{s}", f"upperarm_{s}"], rotation=(0, -rot * side, 0.0))
        prim(f"StoneStud{s}", "sphere", (up.x + 0.035 * side, up.y - 0.07, up.z + 0.09), (0.015, 0.009, 0.015), p["gem"], [f"clavicle_{s}", f"upperarm_{s}"], segments=8)
    path = [Vector((-0.17, BODY_Y - 0.08, 1.46)), Vector((-0.08, BODY_Y - 0.152, 1.37)), Vector((0.02, BODY_Y - 0.158, 1.27)),
            Vector((0.1, BODY_Y - 0.142, 1.17)), Vector((0.15, BODY_Y - 0.12, 1.08))]
    loft("ChestStrap", [Ring(pt, 0.036, 0.009, p["belt"]) for pt in path], Y, ["spine_02", "spine_03", "spine_01", "clavicle_r"], sides=6)
    prim("StrapPlate", "cube", (0.02, BODY_Y - 0.165, 1.27), (0.035, 0.008, 0.03), p["metal"], ["spine_02", "spine_03"], rotation=(0, 0.6, 0))
    buckle(p, size=1.6)


def air_extras(p):
    cape(p, 0.5, 0.26)
    # Scarf around the neck with a tail blowing back.
    loft("Scarf", [Ring((0, BODY_Y + 0.02, NECK - 0.005), 0.094, 0.088, p["accent"]),
                   Ring((0, BODY_Y + 0.02, NECK + 0.035), 0.086, 0.082, p["accent"])], X, ["neck_01", "spine_03"], sides=16)
    tail_top = Vector((0.04, BODY_Y + 0.1, NECK - 0.0))
    tail = loft("ScarfTail", [Ring(tail_top, 0.032, 0.009, p["accent"]), Ring(tail_top + Vector((0.03, 0.06, -0.12)), 0.034, 0.009, p["accent"]),
                              Ring(tail_top + Vector((0.06, 0.1, -0.26)), 0.028, 0.009, p["accent"])], X, [], sides=6, cap_end=True)
    GRADIENTS.append((tail, lambda co: {"neck_01": 0.4, "spine_03": 0.6}))
    # Crossover robe front: a V of trim from each shoulder to the opposite hip.
    for side in (-1, 1):
        path = [Vector((0.08 * side, BODY_Y - 0.07, 1.47)), Vector((0.03 * side, BODY_Y - 0.148, 1.36)), Vector((-0.04 * side, BODY_Y - 0.15, 1.24)),
                Vector((-0.1 * side, BODY_Y - 0.128, 1.12))]
        loft(f"RobeTrim{side}", [Ring(pt, 0.026, 0.007, p["hem"]) for pt in path], Y, ["spine_03", "spine_02", "spine_01"], sides=6)
    sash_tails(p, 0.11, 0.22, p["accent"])
    prim("Pendant", "sphere", (0, BODY_Y - 0.155, 1.33), (0.018, 0.009, 0.018), p["gem"], ["spine_03"], segments=10)


def lightning_extras(p):
    # High stand collar, zigzag trim, banded forearms, a and long coat tails.
    band("Collar", (0, BODY_Y + 0.02, NECK + 0.02), 0.09, 0.086, 0.06, p["yoke"], ["neck_01", "spine_03"])
    path = [Vector((0.16, BODY_Y - 0.08, 1.46)), Vector((0.05, BODY_Y - 0.15, 1.38)), Vector((0.1, BODY_Y - 0.155, 1.3)),
            Vector((-0.03, BODY_Y - 0.15, 1.22)), Vector((0.02, BODY_Y - 0.138, 1.14)), Vector((-0.12, BODY_Y - 0.12, 1.07))]
    loft("BoltSash", [Ring(pt, 0.028, 0.007, p["accent"]) for pt in path], Y, ["spine_02", "spine_03", "spine_01", "clavicle_l"], sides=6)
    for side in (-1, 1):
        s = "l" if side > 0 else "r"
        low, hand = H(f"lowerarm_{s}"), H(f"hand_{s}")
        for k, t in enumerate((0.3, 0.55)):
            band(f"ForearmBand_{s}{k}", low.lerp(hand, t), 0.056, 0.052, 0.04, p["accent"], [f"lowerarm_{s}"], side=X)
    prim("CollarGem", "sphere", (0, BODY_Y - 0.12, 1.47), (0.02, 0.01, 0.024), p["gem"], ["spine_03", "neck_01"], segments=10)
    buckle(p)


def buckle(p, size=1.0):
    prim("Buckle", "cube", (0, BODY_Y - 0.126 * size ** 0.3, HIP + 0.07), (0.036 * size, 0.009, 0.03 * size), p["metal"], ["pelvis"])
    prim("BuckleGem", "sphere", (0, BODY_Y - 0.136 * size ** 0.3, HIP + 0.07), (0.014 * size, 0.007, 0.014 * size), p["gem"], ["pelvis"], segments=10)


def earth_bracers(p, s, side, up, low, hand):
    loft(f"Bracer_{s}", [Ring(low.lerp(hand, 0.2), 0.066, 0.064, p["metal"]), Ring(low.lerp(hand, 0.5), 0.068, 0.064, p["metal"]),
                         Ring(low.lerp(hand, 0.85), 0.058, 0.054, p["metal"])], Z, [f"lowerarm_{s}", f"hand_{s}"], sides=8)
    band(f"ArmBand_{s}", up.lerp(low, 0.5), 0.068, 0.066, 0.03, p["belt"], [f"upperarm_{s}"], side=X)


def fire_wraps(p, s, side, up, low, hand):
    band(f"ArmRing_{s}", up.lerp(low, 0.55), 0.062, 0.06, 0.02, p["metal"], [f"upperarm_{s}"], side=X)


SKIN_TONES = {"warm": (0.75, 0.47, 0.32), "tan": (0.6, 0.38, 0.25), "deep": (0.4, 0.24, 0.15), "light": (0.82, 0.6, 0.47)}


def palette(skin, **colors):
    p = {"skin": mat(SKIN_TONES[skin], 0.65), "skin_name": skin}
    for key, value in colors.items():
        p[key] = value
    return p


DESIGNS = {
    "fire": {
        "design": {"hair": "spiky", "sleeve": "short", "flap_length": 0.3, "brow_angle": -0.34, "eye_tilt": 0.2, "chest": 1.06, "waist": 0.94,
                   "arm_extras": [fire_wraps]},
        "hero": dict(skin="warm", top=mat((0.5, 0.05, 0.035), 0.75), yoke=mat((0.27, 0.02, 0.02)), sleeve=mat((0.5, 0.05, 0.035)),
                     pants=mat((0.06, 0.04, 0.04), 0.85), belt=mat((0.12, 0.07, 0.05), 0.7), metal=metal((0.85, 0.55, 0.12)),
                     wrist=mat((0.14, 0.1, 0.08), 0.9), armwrap=mat((0.85, 0.78, 0.65), 0.9), boots=mat((0.11, 0.07, 0.05), 0.65),
                     legwrap=mat((0.9, 0.33, 0.04)), flap=mat((0.5, 0.05, 0.035), 0.75), hem=metal((0.85, 0.55, 0.12)),
                     hair=mat((0.05, 0.035, 0.035), 0.6), brows=face((0.05, 0.035, 0.035), "brows_dark"), lids=face((0.05, 0.03, 0.03), "lids_dark"),
                     band=mat((0.27, 0.02, 0.02)), sash=mat((0.95, 0.42, 0.05), 0.8), gem=gem((1.0, 0.42, 0.05)),
                     iris=face((0.75, 0.42, 0.05), "iris_amber"), sole=mat((0.05, 0.035, 0.03))),
        "rival": dict(skin="tan", top=mat((0.08, 0.06, 0.06), 0.75), yoke=mat((0.45, 0.04, 0.03)), sleeve=mat((0.08, 0.06, 0.06)),
                      pants=mat((0.3, 0.04, 0.03), 0.85), belt=mat((0.06, 0.05, 0.05), 0.7), metal=metal((0.75, 0.75, 0.78)),
                      wrist=mat((0.45, 0.04, 0.03), 0.9), armwrap=mat((0.2, 0.18, 0.18), 0.9), boots=mat((0.05, 0.04, 0.04), 0.65),
                      legwrap=mat((0.08, 0.06, 0.06)), flap=mat((0.08, 0.06, 0.06), 0.75), hem=mat((0.6, 0.06, 0.04)),
                      hair=mat((0.6, 0.62, 0.65), 0.6), brows=face((0.5, 0.5, 0.52), "brows_grey"), lids=face((0.08, 0.05, 0.05), "lids_dark2"),
                      band=mat((0.6, 0.06, 0.04)), sash=mat((0.6, 0.06, 0.04), 0.8), gem=gem((1.0, 0.25, 0.05)),
                      iris=face((0.55, 0.08, 0.04), "iris_red"), sole=mat((0.02, 0.02, 0.02))),
        "extras": fire_extras,
    },
    "water": {
        "design": {"hair": "ponytail", "sleeve": "long", "flap_length": 0.44, "split_flaps": True, "brow_angle": -0.1, "eye_tilt": 0.05,
                   "width": 0.95, "chest": 0.96, "waist": 0.9, "jaw": 0.92, "mouth": 0.016},
        "hero": dict(skin="light", top=mat((0.08, 0.32, 0.55), 0.7), yoke=mat((0.05, 0.18, 0.38)), sleeve=mat((0.08, 0.32, 0.55)),
                     cuff=mat((0.05, 0.18, 0.38), 0.8), pants=mat((0.03, 0.08, 0.2), 0.85), belt=mat((0.88, 0.9, 0.93), 0.8),
                     metal=metal((0.75, 0.8, 0.85)), wrist=mat((0.88, 0.9, 0.93)), boots=mat((0.03, 0.08, 0.2), 0.6),
                     flap=mat((0.08, 0.32, 0.55), 0.7), hem=mat((0.88, 0.9, 0.93), 0.8), hair=mat((0.12, 0.07, 0.04), 0.55),
                     brows=face((0.12, 0.07, 0.04), "brows_brown"), lids=face((0.06, 0.04, 0.03), "lids_brown"),
                     accent=mat((0.9, 0.92, 0.95), 0.85), gem=gem((0.3, 0.8, 1.0)), iris=face((0.12, 0.42, 0.75), "iris_blue"),
                     sole=mat((0.88, 0.9, 0.93), 0.8)),
        "rival": dict(skin="deep", top=mat((0.02, 0.22, 0.25), 0.7), yoke=mat((0.01, 0.1, 0.12)), sleeve=mat((0.02, 0.22, 0.25)),
                      cuff=mat((0.01, 0.1, 0.12), 0.8), pants=mat((0.01, 0.06, 0.08), 0.85), belt=mat((0.55, 0.75, 0.8), 0.8),
                      metal=metal((0.75, 0.8, 0.85)), wrist=mat((0.55, 0.75, 0.8)), boots=mat((0.01, 0.06, 0.08), 0.6),
                      flap=mat((0.02, 0.22, 0.25), 0.7), hem=mat((0.55, 0.75, 0.8), 0.8), hair=mat((0.02, 0.02, 0.03), 0.55),
                      brows=face((0.02, 0.02, 0.03), "brows_black"), lids=face((0.02, 0.02, 0.03), "lids_black"),
                      accent=mat((0.6, 0.8, 0.85), 0.85), gem=gem((0.2, 1.0, 0.85)), iris=face((0.1, 0.55, 0.5), "iris_teal"),
                      sole=mat((0.55, 0.75, 0.8), 0.8)),
        "extras": water_extras,
    },
    "earth": {
        "design": {"hair": "cropped_beard", "sleeve": "none", "width": 1.12, "bulk": 1.1, "arm": 1.18, "neck": 1.2, "belt_size": 1.08,
                   "chest": 1.08, "thigh": 1.1, "jaw": 1.08, "flap_length": 0.26, "boot_top": 1.0, "pants_loose": 1.1, "brow_angle": -0.42,
                   "eye_tilt": 0.0, "mouth": 0.02, "mouth_forward": 0.022, "arm_extras": [earth_bracers]},
        "hero": dict(skin="tan", top=mat((0.17, 0.3, 0.1), 0.85), yoke=mat((0.3, 0.19, 0.09), 0.7), sleeve=mat((0.17, 0.3, 0.1)),
                     pants=mat((0.42, 0.33, 0.2), 0.9), belt=mat((0.3, 0.19, 0.09), 0.7), metal=mat((0.45, 0.43, 0.4), 0.6, 0.15),
                     wrist=mat((0.3, 0.19, 0.09), 0.7), boots=mat((0.24, 0.15, 0.08), 0.7), boot_trim=mat((0.17, 0.3, 0.1), 0.85),
                     flap=mat((0.3, 0.19, 0.09), 0.7), hem=mat((0.17, 0.3, 0.1), 0.85), hair=mat((0.16, 0.1, 0.05), 0.7),
                     brows=face((0.16, 0.1, 0.05), "brows_earth"), lids=face((0.08, 0.05, 0.03), "lids_earth"),
                     band=mat((0.17, 0.3, 0.1)), gem=gem((0.45, 1.0, 0.3)), iris=face((0.3, 0.42, 0.12), "iris_green"),
                     sole=mat((0.12, 0.08, 0.05))),
        "rival": dict(skin="deep", top=mat((0.35, 0.15, 0.06), 0.85), yoke=mat((0.15, 0.1, 0.06), 0.7), sleeve=mat((0.35, 0.15, 0.06)),
                      pants=mat((0.2, 0.16, 0.1), 0.9), belt=mat((0.15, 0.1, 0.06), 0.7), metal=mat((0.3, 0.28, 0.26), 0.6, 0.15),
                      wrist=mat((0.15, 0.1, 0.06), 0.7), boots=mat((0.1, 0.07, 0.05), 0.7), boot_trim=mat((0.35, 0.15, 0.06), 0.85),
                      flap=mat((0.15, 0.1, 0.06), 0.7), hem=mat((0.35, 0.15, 0.06), 0.85), hair=mat((0.03, 0.03, 0.03), 0.7),
                      brows=face((0.03, 0.03, 0.03), "brows_black2"), lids=face((0.03, 0.03, 0.03), "lids_black2"),
                      band=mat((0.35, 0.15, 0.06)), gem=gem((1.0, 0.6, 0.2)), iris=face((0.35, 0.2, 0.08), "iris_brown"),
                      sole=mat((0.05, 0.04, 0.03))),
        "extras": earth_extras,
    },
    "lightning": {
        "design": {"hair": "swept", "sleeve": "none", "width": 0.97, "waist": 0.9, "flap_length": 0.2, "flap_back": 0.58, "split_flaps": True,
                   "brow_angle": -0.36, "eye_tilt": 0.24, "boot_top": 1.0},
        "hero": dict(skin="light", top=mat((0.07, 0.07, 0.2), 0.7), yoke=mat((0.95, 0.8, 0.15), 0.6), sleeve=mat((0.07, 0.07, 0.2)),
                     pants=mat((0.04, 0.04, 0.09), 0.85), belt=mat((0.95, 0.8, 0.15), 0.6), metal=metal((0.85, 0.85, 0.95)),
                     wrist=mat((0.07, 0.07, 0.2), 0.7), boots=mat((0.05, 0.05, 0.08), 0.6), boot_trim=mat((0.95, 0.8, 0.15), 0.6),
                     legwrap=mat((0.95, 0.8, 0.15), 0.6), flap=mat((0.07, 0.07, 0.2), 0.7), hem=mat((0.95, 0.8, 0.15), 0.6),
                     hair=mat((0.74, 0.77, 0.86), 0.7), brows=face((0.6, 0.62, 0.7), "brows_white"), lids=face((0.12, 0.1, 0.2), "lids_violet"),
                     band=mat((0.95, 0.8, 0.15), 0.6), accent=mat((0.98, 0.85, 0.2), 0.5), glove=mat((0.07, 0.07, 0.2), 0.7),
                     gem=gem((0.65, 0.5, 1.0)), iris=face((0.55, 0.42, 0.95), "iris_violet"), sole=mat((0.95, 0.8, 0.15), 0.6)),
        "rival": dict(skin="deep", top=mat((0.03, 0.03, 0.035), 0.7), yoke=mat((0.1, 0.75, 0.7), 0.6), sleeve=mat((0.03, 0.03, 0.035)),
                      pants=mat((0.06, 0.08, 0.1), 0.85), belt=mat((0.1, 0.75, 0.7), 0.6), metal=metal((0.7, 0.75, 0.8)),
                      wrist=mat((0.03, 0.03, 0.035), 0.7), boots=mat((0.03, 0.03, 0.035), 0.6), boot_trim=mat((0.1, 0.75, 0.7), 0.6),
                      legwrap=mat((0.1, 0.75, 0.7), 0.6), flap=mat((0.03, 0.03, 0.035), 0.7), hem=mat((0.1, 0.75, 0.7), 0.6),
                      hair=mat((0.76, 0.78, 0.8), 0.7), brows=face((0.7, 0.7, 0.72), "brows_white2"), lids=face((0.03, 0.06, 0.06), "lids_teal"),
                      band=mat((0.1, 0.75, 0.7), 0.6), accent=mat((0.2, 0.95, 0.85), 0.5), glove=mat((0.03, 0.03, 0.035), 0.7),
                      gem=gem((0.3, 1.0, 0.9)), iris=face((0.15, 0.7, 0.65), "iris_cyan"), sole=mat((0.1, 0.75, 0.7), 0.6)),
        "extras": lightning_extras,
    },
    "air": {
        "design": {"hair": "topknot", "sleeve": "flared", "pants_loose": 1.24, "flap_length": 0.0, "brow_angle": -0.05, "eye_tilt": 0.02,
                   "width": 0.95, "waist": 0.95, "jaw": 0.95, "mouth": 0.016},
        "hero": dict(skin="light", top=mat((0.88, 0.58, 0.12), 0.8), yoke=mat((0.75, 0.3, 0.06), 0.75), sleeve=mat((0.88, 0.58, 0.12)),
                     cuff=mat((0.75, 0.3, 0.06), 0.75), pants=mat((0.75, 0.3, 0.06), 0.8), belt=mat((0.9, 0.85, 0.7), 0.85),
                     metal=metal((0.8, 0.7, 0.4)), wrist=mat((0.9, 0.85, 0.7)), boots=mat((0.9, 0.85, 0.7), 0.8), legwrap=mat((0.9, 0.85, 0.7), 0.85),
                     flap=mat((0.88, 0.58, 0.12)), hem=mat((0.75, 0.3, 0.06)), cape=mat((0.75, 0.3, 0.06), 0.75),
                     hair=mat((0.05, 0.04, 0.03), 0.6), brows=face((0.05, 0.04, 0.03), "brows_air"), lids=face((0.05, 0.04, 0.03), "lids_air"),
                     accent=mat((0.92, 0.88, 0.74), 0.85), gem=gem((0.5, 0.85, 1.0)), iris=face((0.45, 0.32, 0.18), "iris_hazel"),
                     sole=mat((0.45, 0.3, 0.15))),
        "rival": dict(skin="tan", top=mat((0.75, 0.72, 0.62), 0.8), yoke=mat((0.25, 0.3, 0.45), 0.75), sleeve=mat((0.75, 0.72, 0.62)),
                      cuff=mat((0.25, 0.3, 0.45), 0.75), pants=mat((0.25, 0.3, 0.45), 0.8), belt=mat((0.85, 0.55, 0.15), 0.85),
                      metal=metal((0.8, 0.7, 0.4)), wrist=mat((0.85, 0.55, 0.15)), boots=mat((0.2, 0.15, 0.1), 0.8), legwrap=mat((0.85, 0.55, 0.15), 0.85),
                      flap=mat((0.75, 0.72, 0.62)), hem=mat((0.25, 0.3, 0.45)), cape=mat((0.25, 0.3, 0.45), 0.75),
                      hair=mat((0.55, 0.3, 0.12), 0.6), brows=face((0.4, 0.22, 0.1), "brows_auburn"), lids=face((0.2, 0.1, 0.05), "lids_auburn"),
                      accent=mat((0.85, 0.55, 0.15), 0.85), gem=gem((0.6, 1.0, 0.9)), iris=face((0.15, 0.4, 0.45), "iris_sea"),
                      sole=mat((0.1, 0.08, 0.06))),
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
    d = dict(spec["design"])
    p = palette(**spec[variant])
    d["skin"] = p["skin_name"]
    p.setdefault("cuff", p["sleeve"])
    p.setdefault("cape", p["top"])
    p.setdefault("accent", p["metal"])
    p.setdefault("band", p["yoke"])
    p.setdefault("sash", p["accent"])
    torso(p, d)
    head(p, d)
    for side in (1, -1):
        arm(p, d, side)
        leg(p, d, side)
    if d.get("flap_length", 0.0) > 0.0 or d.get("flap_back", 0.0) > 0.0:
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
