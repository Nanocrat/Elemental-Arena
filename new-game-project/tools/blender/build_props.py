"""Builds the autumn environment set from the concept sheet (trees, rocks, crates and props) as one GLB.

Each asset is one object whose vertex-colour layer "Col" carries the colour and shading (lit from above,
darker underneath), so it reads under flat/toon lighting. Materials only name the surface
(Bark, Leaves, Stone, Wood, Metal, Glow). Origins sit on the ground.

Run (from the project folder):
  blender -b --factory-startup --python tools/blender/build_props.py -- <out.glb> [preview_dir]
"""

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

ARGS = sys.argv[sys.argv.index("--") + 1:]
OUT = ARGS[0]
PREVIEW_DIR = ARGS[1] if len(ARGS) > 1 else None

bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    attr = nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Col"
    mat.node_tree.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.95
    if name == "Glow":
        mat.node_tree.links.new(attr.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = 3.0
    return mat


MAT_NAMES = ["Bark", "Leaves", "Stone", "Wood", "Metal", "Glow"]
MATS = [material(n) for n in MAT_NAMES]


def C(r, g, b):
    return Vector((r, g, b))


IDENT = Matrix.Identity(3)


def rot(angle, axis):
    return Matrix.Rotation(angle, 3, axis)


class Builder:
    """Collects faces into one bmesh with per-corner colours and a material per face."""

    def __init__(self, seed):
        self.rng = random.Random(seed)
        self.bm = bmesh.new()
        self.col = self.bm.loops.layers.color.new("Col")

    def jitter(self, amount):
        return self.rng.uniform(-amount, amount)

    def face(self, points, colours, mat):
        verts = [self.bm.verts.new(p) for p in points]
        f = self.bm.faces.new(verts)
        f.material_index = MAT_NAMES.index(mat)
        for loop, c in zip(f.loops, colours):
            loop[self.col] = (c[0], c[1], c[2], 1.0)
        return f

    def ring(self, center, radius, sides, phase=0.0, wobble=0.0, droop=0.0):
        pts = []
        for i in range(sides):
            a = phase + math.tau * i / sides
            r = radius * (1.0 + self.jitter(wobble))
            pts.append(Vector((center.x + math.cos(a) * r, center.y + math.sin(a) * r, center.z - self.rng.uniform(0.0, droop))))
        return pts

    def tube(self, rings, colours, mat, cap_top=True, cap_bottom=False):
        """Connects consecutive rings (same vertex count) with quads."""
        for k in range(len(rings) - 1):
            a, b = rings[k], rings[k + 1]
            n = len(a)
            for i in range(n):
                j = (i + 1) % n
                self.face([a[i], a[j], b[j], b[i]], [colours[k], colours[k], colours[k + 1], colours[k + 1]], mat)
        if cap_top:
            self.face(list(rings[-1]), [colours[-1]] * len(rings[-1]), mat)
        if cap_bottom:
            self.face(list(reversed(rings[0])), [colours[0]] * len(rings[0]), mat)

    def cone(self, base_center, radius, height, sides, base_colour, tip_colour, under_colour, wobble=0.18, droop=0.35, lean=Vector((0, 0, 0)), star=False):
        base = self.ring(base_center, radius, sides, self.rng.uniform(0, math.tau), wobble, droop)
        if star:
            # Every other rim point pulled in and up: a ragged, drooping skirt of needle tips.
            base = [p if i % 2 == 0 else base_center.lerp(p, 0.62) + Vector((0, 0, droop * 0.8)) for i, p in enumerate(base)]
        tip = base_center + Vector((0, 0, height)) + lean
        for i in range(sides):
            j = (i + 1) % sides
            self.face([base[i], base[j], tip], [base_colour, base_colour, tip_colour], "Leaves")
        self.face(list(reversed(base)), [under_colour] * sides, "Leaves")

    def blob(self, center, radius, base_colour, top_colour, under_colour, squash=0.8, noise=0.16):
        """A faceted lump, dark underneath and light on top."""
        tmp = bmesh.new()
        bmesh.ops.create_icosphere(tmp, subdivisions=1, radius=radius)
        for v in tmp.verts:
            v.co.z *= squash
            v.co += Vector((self.jitter(noise), self.jitter(noise), self.jitter(noise))) * radius
        for f in tmp.faces:
            colours = []
            for v in f.verts:
                t = max(0.0, min(1.0, (v.co.z / (radius * squash)) * 0.5 + 0.5))
                colours.append(under_colour.lerp(base_colour, min(1.0, t * 2.0)) if t < 0.5 else base_colour.lerp(top_colour, (t - 0.5) * 2.0))
            self.face([center + v.co for v in f.verts], colours, "Leaves")
        tmp.free()

    def box(self, center, size, colour, mat, rotation=IDENT, vary=0.07):
        c = colour * (1.0 + self.jitter(vary))
        h = size / 2
        corners = [center + rotation @ Vector((sx * h.x, sy * h.y, sz * h.z)) for sz in (-1, 1) for sy in (-1, 1) for sx in (-1, 1)]
        for q in ((0, 2, 3, 1), (4, 5, 7, 6), (0, 1, 5, 4), (2, 6, 7, 3), (0, 4, 6, 2), (1, 3, 7, 5)):
            self.face([corners[i] for i in q], [c] * 4, mat)

    def hull(self, center, size, colour, mat="Stone", count=16, boxy=False, moss=0.0, rotation=IDENT, layers=None, rough=0.18):
        """A chiselled rock: the convex hull of jittered points inside an ellipsoid (or a chamfered box).

        layers: optional [(height 0..1, width 0..1), ...] stacks irregular outlines instead, for tapered stones.
        """
        tmp = bmesh.new()
        h = size / 2
        if layers:
            for z, width in layers:
                n = 6
                for i in range(n):
                    a = math.tau * (i + self.jitter(0.3)) / n
                    r = width * self.rng.uniform(0.75, 1.0)
                    x, y = math.cos(a) * r * h.x, math.sin(a) * r * h.y
                    tmp.verts.new(Vector((x, y, (z - 0.5 + self.jitter(0.06) + (x / h.x) * 0.12 * z) * size.z)))  # slight slanted top
        elif boxy:
            for sx in (-1, 1):
                for sy in (-1, 1):
                    for sz in (-1, 1):
                        for axis in range(3):
                            p = Vector((sx, sy, sz))
                            p[axis] *= self.rng.uniform(0.35, 0.85)
                            p += Vector((self.jitter(rough), self.jitter(rough), self.jitter(rough)))
                            tmp.verts.new(Vector((p.x * h.x, p.y * h.y, p.z * h.z)))
        else:
            for _ in range(count):
                d = Vector((self.rng.gauss(0, 1), self.rng.gauss(0, 1), self.rng.gauss(0, 1))).normalized() * self.rng.uniform(0.8, 1.0)
                tmp.verts.new(Vector((d.x * h.x, d.y * h.y, d.z * h.z)))
        bmesh.ops.convex_hull(tmp, input=list(tmp.verts))
        tmp.normal_update()
        for f in tmp.faces:
            c = colour * self.rng.uniform(0.9, 1.08)
            if moss and f.normal.z > 0.55 and self.rng.random() < moss:
                c = MOSS * self.rng.uniform(0.9, 1.1)
            self.face([center + rotation @ v.co for v in f.verts], [c] * len(f.verts), mat)
        tmp.free()

    def object(self, name):
        bmesh.ops.remove_doubles(self.bm, verts=self.bm.verts, dist=0.0001)
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        # Bake a top-down light into the colours so the set reads under flat toon lighting; glow stays full.
        glow = MAT_NAMES.index("Glow")
        for f in self.bm.faces:
            if f.material_index == glow:
                continue
            k = 0.8 + 0.25 * f.normal.z + 0.05 * f.normal.x
            for loop in f.loops:
                r, g, b, a = loop[self.col]
                loop[self.col] = (r * k, g * k, b * k, a)
        mesh = bpy.data.meshes.new(name)
        self.bm.to_mesh(mesh)
        self.bm.free()
        for mat in MATS:
            mesh.materials.append(mat)
        for poly in mesh.polygons:
            poly.use_smooth = False
        colours = mesh.color_attributes.get("Col")
        mesh.color_attributes.active_color = colours
        mesh.color_attributes.render_color_index = mesh.color_attributes.active_color_index
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        return obj


# Palette from the concept sheet.
BARK_DARK = C(0.13, 0.09, 0.08)
BARK_LIGHT = C(0.30, 0.20, 0.15)
STONE = C(0.42, 0.42, 0.46)
MOSS = C(0.27, 0.34, 0.19)
WOOD = C(0.46, 0.29, 0.17)
WOOD_DARK = C(0.30, 0.18, 0.11)
METAL = C(0.15, 0.15, 0.17)
GLOW = C(1.0, 0.62, 0.22)


# ---------------------------------------------------------------- trees

def trunk(b, height, base_radius, top_radius, sides=7, bend=Vector((0, 0, 0)), segments=4):
    rings, colours = [], []
    for k in range(segments + 1):
        t = k / segments
        center = Vector((0, 0, height * t)) + bend * (t * t)
        rings.append(b.ring(center, base_radius + (top_radius - base_radius) * t, sides, 0.0, 0.08 if 0 < k < segments else 0.0))
        colours.append(BARK_DARK.lerp(BARK_LIGHT, t))
    rings[0] = [p + (p - Vector((0, 0, p.z))).normalized() * base_radius * 0.4 for p in rings[0]]  # flared roots
    b.tube(rings, colours, "Bark")
    return Vector((0, 0, height)) + bend


def limb(b, start, end, r0, r1, sides=5):
    """A tapered branch whose rings face along it, so angled limbs keep their thickness."""
    d = (end - start).normalized()
    u = d.orthogonal().normalized()
    v = d.cross(u)
    rings = [[c + (u * math.cos(math.tau * i / sides) + v * math.sin(math.tau * i / sides)) * r for i in range(sides)] for c, r in ((start, r0), (end, r1))]
    b.tube(rings, [BARK_DARK, BARK_LIGHT], "Bark")


def cluster(b, center, radius, count, spread, base, top, under):
    for _ in range(count):
        offset = Vector((b.jitter(1), b.jitter(1), b.jitter(0.6))) * spread
        shade = b.jitter(0.05)
        b.blob(center + offset, radius * b.rng.uniform(0.6, 0.9), base + C(shade, shade * 0.4, shade * 0.4),
               top + C(shade, shade * 0.4, 0), under, squash=0.72, noise=0.22)


def broadleaf(name, seed, scale, base, top, under):
    """Rounded dome crown on a thick bent trunk that forks into limbs reaching up into it."""
    b = Builder(seed)
    s = scale
    crown_base = trunk(b, 2.8 * s, 0.42 * s, 0.28 * s, bend=Vector((b.jitter(0.4), b.jitter(0.4), 0)) * s)
    centre = crown_base + Vector((0, 0, 2.0 * s))
    rx, rz = 2.5 * s, 1.7 * s
    limbs = 5
    for k in range(limbs):
        a = math.tau * k / limbs + b.jitter(0.4)
        mid = crown_base + Vector((math.cos(a) * 0.9, math.sin(a) * 0.9, 0.9)) * s
        limb(b, crown_base - Vector((0, 0, 0.4 * s)), mid, 0.22 * s, 0.13 * s)
        for fork in (-0.45, 0.45):
            end = centre + Vector((math.cos(a + fork) * rx * 0.75, math.sin(a + fork) * rx * 0.75, b.rng.uniform(-0.6, 0.2) * rz))
            limb(b, mid, end, 0.13 * s, 0.05 * s, sides=4)
    # Clumps spread over the dome's surface (lower rim pulled in), plus a few inside to fill gaps.
    for k in range(22):
        a = b.rng.uniform(0, math.tau)
        elev = b.rng.uniform(-0.35, 1.0) * math.pi / 2
        p = Vector((math.cos(a) * math.cos(elev) * rx, math.sin(a) * math.cos(elev) * rx, math.sin(elev) * rz))
        cluster(b, centre + p * 0.85, 0.95 * s, 1, 0.0, base, top, under)
    cluster(b, centre, 1.4 * s, 5, 1.0 * s, base, top, under)
    return b.object(name)


def pine(name, seed, height, tiers, width, green, top_green):
    b = Builder(seed)
    trunk(b, height * 0.45, 0.24, 0.12, sides=6)
    for tier in range(tiers):
        t = tier / max(tiers - 1, 1)
        radius = width * (1.0 - t * 0.75) * b.rng.uniform(0.92, 1.08)
        colour = green.lerp(top_green, t)
        b.cone(Vector((b.jitter(0.08), b.jitter(0.08), height * 0.16 + t * height * 0.66)), radius, height * (0.3 - t * 0.1), 9 if tier < tiers - 1 else 7,
               colour * 0.85, colour.lerp(C(0.4, 0.55, 0.35), 0.2), colour * 0.4,
               wobble=0.25, droop=radius * 0.35, lean=Vector((b.jitter(0.12), b.jitter(0.12), 0)), star=True)
    return b.object(name)


def tall_golden(name, seed):
    """Slender trunk with small alternating clumps stacked up its length."""
    b = Builder(seed)
    top = trunk(b, 8.0, 0.22, 0.07, sides=6, bend=Vector((0.35, 0.1, 0)), segments=5)
    base, light, under = C(0.72, 0.45, 0.1), C(0.96, 0.72, 0.28), C(0.3, 0.17, 0.04)
    clumps = 9
    for k in range(clumps):
        t = k / (clumps - 1)
        z = 3.4 + t * 4.6
        a = k * 2.3
        reach = 0.75 * (1.0 - t * 0.6)
        on_trunk = Vector((0.35 * (z / 8.0) ** 2, 0.1 * (z / 8.0) ** 2, z))
        end = on_trunk + Vector((math.cos(a) * reach, math.sin(a) * reach, 0.4))
        limb(b, on_trunk, end, 0.06, 0.03)
        cluster(b, end, 0.8 - t * 0.3, 4, 0.5, base, light, under)
    cluster(b, top + Vector((0, 0, 0.3)), 0.55, 2, 0.25, base, light, under)
    return b.object(name)


# ---------------------------------------------------------------- rocks

def boulder_cluster(name, seed):
    b = Builder(seed)
    b.hull(Vector((0, 0, 0.8)), Vector((2.6, 2.1, 1.9)), STONE, boxy=True, moss=0.6, rotation=rot(0.3, "Z"))
    b.hull(Vector((1.5, -0.6, 0.35)), Vector((1.2, 1.0, 0.8)), STONE * 0.95, boxy=True, moss=0.4, rotation=rot(-0.4, "Z"))
    b.hull(Vector((-1.4, -0.4, 0.25)), Vector((0.9, 0.8, 0.55)), STONE, count=12)
    return b.object(name)


def standing_stone(name, seed):
    b = Builder(seed)
    b.hull(Vector((0, 0, 1.3)), Vector((1.25, 0.85, 2.8)), STONE, moss=0.3, rotation=rot(0.06, "Y") @ rot(0.4, "Z"),
           layers=((0.0, 1.0), (0.35, 1.0), (0.75, 0.8), (1.0, 0.45)))
    return b.object(name)


def slab(name, seed):
    b = Builder(seed)
    b.hull(Vector((0, 0, 0.2)), Vector((2.9, 1.5, 0.5)), STONE * 1.05, moss=0.35, rotation=rot(0.03, "X"),
           layers=((0.0, 0.95), (0.6, 1.0), (1.0, 0.85)))
    b.hull(Vector((1.7, 0.5, 0.12)), Vector((0.7, 0.5, 0.28)), STONE, count=10)  # broken-off corner
    return b.object(name)


def outcrop(name, seed):
    """A unit-sized, roughly box-shaped chiselled block centred on its origin.

    The valley scales it to each hill outcrop's collision box, so it stays close to a box (small jitter).
    """
    b = Builder(seed)
    b.hull(Vector((0, 0, 0)), Vector((1, 1, 1)), STONE, boxy=True, moss=0.5, rough=0.06)
    return b.object(name)


def rock(name, seed, size):
    b = Builder(seed)
    b.hull(Vector((0, 0, size.z * 0.4)), size, STONE, count=14, moss=0.35, rotation=rot(seed, "Z"))
    return b.object(name)


# ---------------------------------------------------------------- props

def crate(b, origin, s=1.0, yaw=0.0, broken=False):
    """Plank sides between corner posts, one diagonal brace per face, iron corner caps."""
    R = rot(yaw, "Z")

    def part(local, size, colour, mat="Wood", lrot=IDENT):
        b.box(origin + R @ local, size, colour, mat, R @ lrot)

    t, post, half = 0.07 * s, 0.13 * s, s / 2
    inner = s - 2 * post
    for sx in (-1, 1):
        for sy in (-1, 1):
            height = s * (0.7 if broken and sx > 0 and sy < 0 else 1.0)
            part(Vector((sx * (half - post / 2), sy * (half - post / 2), height / 2)), Vector((post, post, height)), WOOD_DARK)
    # Faces: (normal axis, sign). The front (-y) of a broken crate keeps only its bottom plank.
    for axis, sign in ((0, -1), (0, 1), (1, -1), (1, 1)):
        front = axis == 1 and sign == -1
        for k in range(3):
            if broken and front and k > 0:
                continue
            z = s * (k + 0.5) / 3
            offset = sign * (half - post / 2)
            if axis == 0:
                part(Vector((offset, 0, z)), Vector((t, inner, s / 3 - 0.03 * s)), WOOD)
            else:
                part(Vector((0, offset, z)), Vector((inner, t, s / 3 - 0.03 * s)), WOOD)
        if broken and front:
            continue
        angle = math.atan2(s - 0.1 * s, inner)
        length = math.hypot(inner, s - 0.1 * s)
        out = sign * (half - post / 2 + t)
        if axis == 1:
            part(Vector((0, out, s / 2)), Vector((length, t, 0.12 * s)), WOOD_DARK, lrot=rot(-angle * sign, "Y"))
        else:
            part(Vector((out, 0, s / 2)), Vector((length, t, 0.12 * s)), WOOD_DARK, lrot=rot(math.pi / 2, "Z") @ rot(-angle * sign, "Y"))
    if not broken:
        for k in range(3):
            part(Vector((0, (k - 1) * s / 3, s + t / 2)), Vector((s, s / 3 - 0.03 * s, t)), WOOD)
    cap = post * 1.3
    for sx in (-1, 1):
        for sy in (-1, 1):
            for top in (False, True):
                if broken and top and (sx > 0 or sy < 0):
                    continue
                z = s + t - cap / 2 if top else cap / 2
                part(Vector((sx * (half - post / 2), sy * (half - post / 2), z)), Vector((cap, cap, cap)), METAL, "Metal")
    if broken:
        # Loose planks fallen off the front.
        part(Vector((0.1 * s, -half - 0.35 * s, t / 2)), Vector((inner, s / 3 - 0.03 * s, t)), WOOD, lrot=rot(0.35, "Z"))
        part(Vector((-0.3 * s, -half - 0.25 * s, 0.12 * s)), Vector((inner * 0.8, s / 3 - 0.03 * s, t)), WOOD, lrot=rot(-0.5, "Z") @ rot(0.25, "X"))


def crate_object(name, seed, broken=False):
    b = Builder(seed)
    crate(b, Vector((0, 0, 0)), 1.0, 0.0, broken)
    return b.object(name)


def crate_stack(name, seed):
    b = Builder(seed)
    crate(b, Vector((-0.56, 0, 0)), 1.0, 0.04)
    crate(b, Vector((0.56, 0.05, 0)), 1.0, -0.08)
    crate(b, Vector((-0.05, 0.02, 1.07)), 0.95, 0.18)
    return b.object(name)


def barrel(name, seed):
    b = Builder(seed)
    sides, levels, height = 12, 6, 1.2

    def radius(t):
        return 0.42 + 0.08 * math.sin(math.pi * t)

    rings = [b.ring(Vector((0, 0, height * k / levels)), radius(k / levels), sides) for k in range(levels + 1)]
    for k in range(levels):
        for i in range(sides):
            j = (i + 1) % sides
            c = WOOD * (1.0 if i % 2 else 0.88)
            b.face([rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i]], [c] * 4, "Wood")
    b.face(list(rings[-1]), [WOOD_DARK] * sides, "Wood")
    b.face(list(reversed(rings[0])), [WOOD_DARK] * sides, "Wood")
    for t in (0.1, 0.36, 0.64, 0.9):
        r = radius(t) + 0.025
        b.tube([b.ring(Vector((0, 0, height * t - 0.04)), r, sides), b.ring(Vector((0, 0, height * t + 0.04)), r, sides)], [METAL, METAL], "Metal", cap_top=False)
    return b.object(name)


def wheel(b, center, radius):
    segments = 14
    for i in range(segments):
        a = math.tau * (i + 0.5) / segments
        tangent_len = 2 * radius * math.sin(math.pi / segments) + 0.04
        pos = center + Vector((math.cos(a) * radius, 0, math.sin(a) * radius))
        b.box(pos, Vector((tangent_len, 0.1, 0.11)), WOOD_DARK, "Wood", rot(-(a + math.pi / 2), "Y"))
    for i in range(6):
        a = math.tau * i / 6
        b.box(center + Vector((math.cos(a), 0, math.sin(a))) * (radius / 2), Vector((radius, 0.06, 0.06)), WOOD, "Wood", rot(-a, "Y"))
    b.box(center, Vector((0.2, 0.16, 0.2)), METAL, "Metal")


def cart(name, seed):
    b = Builder(seed)
    length, width, floor = 2.2, 1.2, 0.8
    for k in range(5):
        b.box(Vector((0, (k - 2) * width / 5, floor)), Vector((length, width / 5 - 0.03, 0.07)), WOOD, "Wood")
    for side in (-1, 1):
        for k in range(2):
            b.box(Vector((0, side * width / 2, floor + 0.15 + k * 0.2)), Vector((length, 0.06, 0.17)), WOOD, "Wood")
        b.box(Vector((side * length / 2, 0, floor + 0.25)), Vector((0.06, width, 0.4)), WOOD, "Wood")
        for end in (-1, 1):
            b.box(Vector((end * (length / 2 - 0.05), side * width / 2, floor + 0.2)), Vector((0.09, 0.09, 0.55)), WOOD_DARK, "Wood")
    b.box(Vector((0, 0, 0.6)), Vector((0.12, width + 0.5, 0.12)), WOOD_DARK, "Wood")
    for side in (-1, 1):
        wheel(b, Vector((0, side * (width / 2 + 0.2), 0.6)), 0.55)
        # Handle shaft from the bed down to the ground in front.
        start, end = Vector((length / 2, side * 0.38, floor)), Vector((length / 2 + 1.3, side * 0.3, 0.25))
        d = end - start
        b.box((start + end) / 2, Vector((d.length, 0.08, 0.08)), WOOD_DARK, "Wood", rot(math.atan2(-d.z, d.x), "Y"))
    b.box(Vector((-length / 2 + 0.1, 0, 0.4)), Vector((0.08, 0.08, 0.8)), WOOD_DARK, "Wood")  # rear prop leg
    return b.object(name)


def lantern_post(name, seed):
    b = Builder(seed)
    b.hull(Vector((0, 0, 0.12)), Vector((0.6, 0.6, 0.35)), STONE, boxy=True)
    b.box(Vector((0, 0, 1.7)), Vector((0.22, 0.22, 3.4)), WOOD_DARK, "Wood")
    b.box(Vector((0.55, 0, 3.2)), Vector((1.3, 0.16, 0.16)), WOOD_DARK, "Wood")
    b.box(Vector((0.3, 0, 2.85)), Vector((0.75, 0.1, 0.1)), WOOD_DARK, "Wood", rot(-math.radians(-45), "Y"))
    lx, top = 1.0, 2.6
    b.box(Vector((lx, 0, 3.0)), Vector((0.03, 0.03, 0.32)), METAL, "Metal")  # chain
    b.box(Vector((lx, 0, top + 0.18)), Vector((0.3, 0.3, 0.08)), METAL, "Metal")
    b.box(Vector((lx, 0, top + 0.26)), Vector((0.16, 0.16, 0.08)), METAL, "Metal")
    b.box(Vector((lx, 0, top - 0.24)), Vector((0.26, 0.26, 0.06)), METAL, "Metal")
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.box(Vector((lx + sx * 0.11, sy * 0.11, top - 0.03)), Vector((0.035, 0.035, 0.4)), METAL, "Metal")
    b.box(Vector((lx, 0, top - 0.03)), Vector((0.17, 0.17, 0.34)), GLOW, "Glow", vary=0.0)
    return b.object(name)


def broken_pillar(name, seed):
    b = Builder(seed)
    b.box(Vector((0, 0, 0.18)), Vector((1.3, 1.3, 0.36)), STONE * 0.9, "Stone")
    b.box(Vector((0, 0, 0.48)), Vector((1.05, 1.05, 0.24)), STONE, "Stone")
    sides, radius = 8, 0.38
    rings = [b.ring(Vector((0, 0, 0.6)), radius, sides, math.pi / 8), b.ring(Vector((0, 0, 1.4)), radius * 0.97, sides, math.pi / 8)]
    top = b.ring(Vector((0, 0, 2.3)), radius * 0.95, sides, math.pi / 8)
    rings.append([Vector((p.x, p.y, p.z - b.rng.uniform(0.0, 0.7))) for p in top])  # snapped-off top
    b.tube(rings, [STONE, STONE, STONE * 1.1], "Stone")
    b.hull(Vector((1.0, -0.5, 0.25)), Vector((0.9, 0.7, 0.5)), STONE, boxy=True, moss=0.4, rotation=rot(0.7, "Z") @ rot(0.4, "X"))
    for k, (x, y) in enumerate(((-0.85, -0.6), (0.7, 0.6), (-0.6, 0.8))):
        b.hull(Vector((x, y, 0.1)), Vector((0.3, 0.28, 0.22)), STONE, count=10)
    return b.object(name)


TREES = [
    broadleaf("Broadleaf_Red", 5, 1.0, C(0.55, 0.07, 0.09), C(0.85, 0.2, 0.2), C(0.2, 0.03, 0.05)),
    pine("Pine_Dark", 11, 10.0, 7, 2.3, C(0.07, 0.18, 0.14), C(0.13, 0.3, 0.2)),
    broadleaf("Broadleaf_Red_Small", 9, 0.6, C(0.62, 0.08, 0.14), C(0.9, 0.26, 0.3), C(0.22, 0.03, 0.06)),
    tall_golden("Tall_Golden", 13),
]
ROCKS = [
    boulder_cluster("Boulder_Cluster", 21),
    standing_stone("Standing_Stone", 22),
    slab("Stone_Slab", 23),
    rock("Rock_Medium", 24, Vector((1.3, 1.1, 0.85))),
    rock("Rock_Small", 25, Vector((0.6, 0.5, 0.4))),
    outcrop("Rock_Outcrop", 26),
]
PROPS = [
    crate_stack("Crate_Stack", 31),
    crate_object("Crate", 32),
    barrel("Barrel", 33),
    crate_object("Crate_Broken", 34, broken=True),
    cart("Cart", 35),
    lantern_post("Lantern_Post", 36),
    broken_pillar("Broken_Pillar", 37),
]
ALL = TREES + ROCKS + PROPS


def render_row(objs, filename, spacing, focus_z, distance, height, resolution=(1600, 700)):
    """Lines the objects up along X, turned three-quarters to the camera, renders, then puts them back."""
    scene = bpy.context.scene
    scene.render.resolution_x, scene.render.resolution_y = resolution
    for k, obj in enumerate(objs):
        obj.location.x = (k - (len(objs) - 1) / 2) * spacing
        obj.rotation_euler.z = math.radians(-30)
    cam = scene.camera
    cam.location = Vector((0, -distance, height))
    cam.rotation_euler = (Vector((0, 0, focus_z)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = os.path.join(PREVIEW_DIR, filename)
    hidden = [o for o in ALL if o not in objs]
    for o in hidden:
        o.hide_render = True
    bpy.ops.render.render(write_still=True)
    for o in ALL:
        o.hide_render = False
        o.location.x = 0.0
        o.rotation_euler.z = 0.0


if PREVIEW_DIR:
    os.makedirs(PREVIEW_DIR, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "VERTEX"
    scene.display.shading.show_shadows = True
    scene.display.shading.shadow_intensity = 0.6
    scene.display.shading.show_cavity = True
    scene.display.shading.show_object_outline = True
    scene.display.shading.show_specular_highlight = False
    scene.view_settings.view_transform = "Standard"
    scene.world = bpy.data.worlds.new("w")
    scene.world.color = (0.035, 0.032, 0.04)
    ground = Builder(0)
    ground.box(Vector((0, 0, -0.05)), Vector((60, 30, 0.1)), C(0.24, 0.23, 0.26), "Stone", vary=0.0)
    ground = ground.object("_ground")
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.data.lens = 40
    render_row(TREES, "env_trees.png", 7.0, 4.5, 30, 8)
    render_row(ROCKS, "env_rocks.png", 3.6, 0.7, 21, 5)
    render_row(PROPS, "env_props.png", 3.0, 1.4, 24, 5)
    bpy.data.objects.remove(ground)

bpy.ops.object.select_all(action="DESELECT")
for obj in ALL:
    obj.select_set(True)
os.makedirs(os.path.dirname(OUT) or ".", exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_animations=False)
print("EXPORTED", OUT, [o.name for o in ALL])
