"""Builds the gothic castle kit from the castle concept sheet and exports it as one GLB.

Follows Documentation/04 - Technical Reference/Workflows/Blender Workflow.md: every piece is modelled
here, UV-mapped (box projection for tiling materials, unique 0..1 UVs for banners and stained glass),
and textured with stylised painted textures that this script generates with numpy (tileable).

Materials (names are the contract with the game): Stone, Stone_Light, Roof, Floor, Wood, Iron,
Fabric, Banner, Glass, Palette (small coloured bits: books, wax, coal, gold), Glow (flames).
Origins sit on the ground at the piece's centre unless noted (Torch: wall mount; Balcony: slab top
at the wall; Chandelier/Cage: hanging point).

Run (from the project folder):
  blender -b --factory-startup --python tools/blender/build_castle_kit.py -- <out.glb> [preview_dir]
"""

import math
import os
import random
import sys
import tempfile

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

ARGS = sys.argv[sys.argv.index("--") + 1:]
OUT = ARGS[0]
PREVIEW_DIR = ARGS[1] if len(ARGS) > 1 else None
TEX_DIR = os.path.join(PREVIEW_DIR or tempfile.mkdtemp(), "textures")
os.makedirs(TEX_DIR, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)

# ============================================================ painted textures (tileable, sRGB)

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import painted_textures as paint  # noqa: E402  (shared painter; style from ElementalArena_Texture_StarterPack)
from painted_textures import LANCET, LANCET_TOP, arch, lancet_outline  # noqa: E402

PALETTE = [(0.92, 0.86, 0.68), (0.78, 0.6, 0.22), (0.62, 0.12, 0.05), (0.12, 0.08, 0.08),
           (0.42, 0.08, 0.08), (0.36, 0.22, 0.12), (0.16, 0.26, 0.16), (0.14, 0.18, 0.34),
           (0.3, 0.14, 0.32), (0.55, 0.42, 0.16), (0.05, 0.02, 0.03), (0.86, 0.12, 0.12)]
CREAM, GOLD, EMBER, COAL, *LEATHER = range(10)
SHADOW, EYE = 10, 11


def tex_palette(n, rng):
    img = np.zeros((n, n, 3))
    w = n // len(PALETTE)
    for i, c in enumerate(PALETTE):
        img[:, i * w:(i + 1) * w] = c
    return img


def make_textures():
    textures = paint.make_all()
    textures["Palette"] = tex_palette(256, None)
    images = {}
    for name, arr in textures.items():
        n = arr.shape[0]
        img = bpy.data.images.new(name, n, n)
        rgba = np.concatenate([arr, np.ones((n, n, 1))], -1).astype(np.float32)
        img.pixels.foreach_set(rgba.ravel())
        img.filepath_raw = os.path.join(TEX_DIR, name + ".png")
        img.file_format = "PNG"
        img.save()
        images[name] = img
    return images, textures


IMAGES, TEXTURES = make_textures()

# World-space size of one texture repeat for box-projected materials (metres).
TILE = {"Stone": 4.0, "Stone_Light": 4.0, "Floor": 4.0, "Roof": 2.0, "Wood": 1.2, "Iron": 1.0, "Fabric": 1.5,
        "Stone_Moss": 4.0, "Cobble": 4.0, "Rock": 6.0, "Grass": 4.0}


def material(name):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = 0.4 if name == "Glass" else 0.9
    if name in IMAGES:
        tex = nodes.new("ShaderNodeTexImage")
        tex.image = IMAGES[name]
        tex.interpolation = "Closest" if name == "Palette" else "Linear"
        mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        if name == "Glass":
            mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Emission Color"])
            bsdf.inputs["Emission Strength"].default_value = 1.5
    else:  # Glow: plain emissive flame colour
        bsdf.inputs["Base Color"].default_value = (1.0, 0.45, 0.1, 1.0)
        bsdf.inputs["Emission Color"].default_value = (1.0, 0.45, 0.1, 1.0)
        bsdf.inputs["Emission Strength"].default_value = 4.0
        mat.diffuse_color = (1.0, 0.55, 0.15, 1.0)
    return mat


MAT_NAMES = ["Stone", "Stone_Light", "Floor", "Roof", "Wood", "Iron", "Fabric", "Banner", "Glass", "Palette", "Glow",
             "Stone_Moss", "Cobble", "Rock", "Grass"]
MATS = {n: material(n) for n in MAT_NAMES}


def rot(angle, axis="Z"):
    return Matrix.Rotation(angle, 3, axis)


IDENT = Matrix.Identity(3)

# ============================================================ mesh builder


class Builder:
    """Collects faces into one bmesh: material per face, box-projected UVs unless given explicitly."""

    def __init__(self, seed=0):
        self.rng = random.Random(seed)
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.fixed = self.bm.faces.layers.int.new("fixed")  # 1: explicit UVs / winding, leave alone
        self.stack = [(Vector((0, 0, 0)), IDENT)]

    def jitter(self, a):
        return self.rng.uniform(-a, a)

    # --- transform stack (local placement of sub-parts)
    def push(self, origin=Vector((0, 0, 0)), rotation=IDENT):
        o, r = self.stack[-1]
        self.stack.append((o + r @ Vector(origin), r @ rotation))

    def pop(self):
        self.stack.pop()

    def T(self, p):
        o, r = self.stack[-1]
        return o + r @ Vector(p)

    # --- primitives
    def face(self, pts, mat, uvs=None, pal=None, both=False, keep=False):
        verts = [self.bm.verts.new(self.T(p)) for p in pts]
        f = self.bm.faces.new(verts)
        f.material_index = MAT_NAMES.index(mat)
        if pal is not None:
            uvs = [((pal + 0.5) / len(PALETTE), 0.5)] * len(pts)
        if uvs is not None:
            f[self.fixed] = 1 if (both or keep) else 2  # 2: explicit UVs but normals still recalculated
            for loop, uv in zip(f.loops, uvs):
                loop[self.uv].uv = uv
            if both:
                back = self.bm.faces.new([self.bm.verts.new(v.co) for v in reversed(verts)])
                back.material_index = f.material_index
                back[self.fixed] = 1
                for loop, uv in zip(back.loops, reversed(uvs)):
                    loop[self.uv].uv = uv
        return f

    def box(self, center, size, mat, rotation=IDENT, pal=None):
        h = Vector(size) / 2
        c = Vector(center)
        corners = [c + rotation @ Vector((sx * h.x, sy * h.y, sz * h.z)) for sz in (-1, 1) for sy in (-1, 1) for sx in (-1, 1)]
        for q in ((0, 2, 3, 1), (4, 5, 7, 6), (0, 1, 5, 4), (2, 6, 7, 3), (0, 4, 6, 2), (1, 3, 7, 5)):
            self.face([corners[i] for i in q], mat, pal=pal)

    def ring_pts(self, center, radius, sides, phase=0.0):
        c = Vector(center)
        return [c + Vector((math.cos(phase + math.tau * i / sides) * radius, math.sin(phase + math.tau * i / sides) * radius, 0)) for i in range(sides)]

    def loft(self, rings, mat, cap_top=True, cap_bottom=True, pal=None):
        for a, b in zip(rings, rings[1:]):
            n = len(a)
            for i in range(n):
                j = (i + 1) % n
                self.face([a[i], a[j], b[j], b[i]], mat, pal=pal)
        if cap_top:
            self.face(list(rings[-1]), mat, pal=pal)
        if cap_bottom:
            self.face(list(reversed(rings[0])), mat, pal=pal)

    def prism(self, base, radius, height, sides, mat, top_radius=None, phase=0.0, pal=None):
        base = Vector(base)
        top_r = radius if top_radius is None else top_radius
        self.loft([self.ring_pts(base, radius, sides, phase), self.ring_pts(base + Vector((0, 0, height)), top_r, sides, phase)], mat, pal=pal)

    def cone(self, base, radius, height, sides, mat, phase=0.0, tip=(0, 0), pal=None):
        base = Vector(base)
        ring = self.ring_pts(base, radius, sides, phase)
        apex = base + Vector((tip[0], tip[1], height))
        for i in range(sides):
            self.face([ring[i], ring[(i + 1) % sides], apex], mat, pal=pal)
        self.face(list(reversed(ring)), mat, pal=pal)

    def extrude(self, profile, y0, y1, mat):
        """A flat shape in the local x-z plane given thickness along y (walls, arches, gables, wings)."""
        front = [Vector((x, y0, z)) for x, z in profile]
        back = [Vector((x, y1, z)) for x, z in profile]
        self.face(front, mat)
        self.face(list(reversed(back)), mat)
        n = len(profile)
        for i in range(n):
            j = (i + 1) % n
            self.face([front[j], front[i], back[i], back[j]], mat)

    def bar(self, a, b, width, depth, mat, normal=(0, 0, 1), pal=None):
        """A box from point a to point b (rails, chains, legs, frames)."""
        a, b = Vector(a), Vector(b)
        d = (b - a)
        x = d.normalized()
        y = Vector(normal).cross(x)
        if y.length < 1e-4:
            y = Vector((0, 1, 0)).cross(x)
        y.normalize()
        z = x.cross(y)
        self.box((a + b) / 2, (d.length, depth, width), mat, Matrix((x, y, z)).transposed(), pal=pal)

    def path(self, pts, width, depth, mat, normal=(0, 1, 0), closed=False, pal=None):
        pts = list(pts) + ([pts[0]] if closed else [])
        for a, b in zip(pts, pts[1:]):
            self.bar(a, b, width, depth, mat, normal, pal)

    def hull(self, center, size, mat, count=14, seed_jitter=0.15, pal=None):
        tmp = bmesh.new()
        h = Vector(size) / 2
        for _ in range(count):
            d = Vector((self.rng.gauss(0, 1), self.rng.gauss(0, 1), self.rng.gauss(0, 1))).normalized() * self.rng.uniform(0.8, 1.0)
            tmp.verts.new(Vector((d.x * h.x, d.y * h.y, d.z * h.z)))
        bmesh.ops.convex_hull(tmp, input=list(tmp.verts))
        for f in tmp.faces:
            self.face([Vector(center) + v.co for v in f.verts], mat, pal=pal)
        tmp.free()

    # --- composite pieces used across the kit
    def window(self, origin, rotation=IDENT, scale=1.0, frame="Stone_Light"):
        """Stone-framed crimson stained-glass lancet in the local x-z plane, facing -y, bottom at origin."""
        self.push(origin, rotation)
        outline = lancet_outline(scale)
        half = LANCET[0] * scale
        uvs = [((x + half) / (2 * half), z / (LANCET_TOP * scale)) for x, z in outline]
        self.face([(x, -0.02, z) for x, z in outline], "Glass", uvs, keep=True)
        t = 0.16 * max(scale, 0.5)
        pts = [(x, -0.06, z) for x, z in outline]
        self.path(pts, 0.16, t, frame, normal=(0, 1, 0), closed=True)
        self.box((0, -0.12, -0.08), (2 * half + 0.5 * scale, 0.32, 0.16), frame)  # sill
        self.pop()

    def merlons(self, x0, x1, y, z, depth, count, height=0.7, mat="Stone"):
        step = (x1 - x0) / count
        for i in range(count):
            if i % 2 == 0:
                self.box((x0 + step * (i + 0.5), y, z + height / 2), (step, depth, height), mat)

    def banner(self, origin, rotation=IDENT, width=1.1, length=2.6):
        """Crossbar with finials and a swallowtailed crimson banner hanging from origin (top centre)."""
        self.push(origin, rotation)
        self.bar((-width / 2 - 0.2, 0, 0), (width / 2 + 0.2, 0, 0), 0.08, 0.08, "Wood")
        for s in (-1, 1):
            self.cone((s * (width / 2 + 0.2), 0, -0.05), 0.07, 0.2, 4, "Palette", phase=math.pi / 4, pal=GOLD)
        cols, rows = 4, 8
        grid = []
        for r in range(rows + 1):
            line = []
            for c in range(cols + 1):
                x = -width / 2 + width * c / cols
                bottom = -length + 0.45 * (1 - abs(x) / (width / 2))
                z = -0.05 + (bottom + 0.05) * r / rows
                line.append(((x, 0.06 * math.sin(x * 4 + z * 1.3), z), (c / cols, 1 - r / rows)))
            grid.append(line)
        for r in range(rows):
            for c in range(cols):
                quad = [grid[r][c], grid[r + 1][c], grid[r + 1][c + 1], grid[r][c + 1]]
                self.face([p for p, _ in quad], "Banner", [uv for _, uv in quad], both=True)
        self.pop()

    def flame(self, base, size=1.0):
        self.cone(base, 0.05 * size, 0.18 * size, 5, "Glow", tip=(0.01, 0, 0))

    def candle(self, base, height=0.2):
        base = Vector(base)
        self.prism(base, 0.035, height, 6, "Palette", pal=CREAM)
        self.flame(base + Vector((0, 0, height)))

    def object(self, name):
        bmesh.ops.recalc_face_normals(self.bm, faces=[f for f in self.bm.faces if f[self.fixed] != 1])
        # Box projection in object space for tiling materials, scaled to each material's repeat size.
        for f in self.bm.faces:
            if f[self.fixed]:
                continue
            n = f.normal
            axis = max(range(3), key=lambda i: abs(n[i]))
            u_axis, v_axis = {0: (1, 2), 1: (0, 2), 2: (0, 1)}[axis]
            tile = TILE.get(MAT_NAMES[f.material_index], 2.0)
            flip = -1 if (axis == 0 and n.x < 0) or (axis == 1 and n.y > 0) else 1
            for loop in f.loops:
                loop[self.uv].uv = (flip * loop.vert.co[u_axis] / tile, loop.vert.co[v_axis] / tile)
        mesh = bpy.data.meshes.new(name)
        self.bm.to_mesh(mesh)
        self.bm.free()
        used = sorted({p.material_index for p in mesh.polygons})
        remap = {old: new for new, old in enumerate(used)}
        for old in used:
            mesh.materials.append(MATS[MAT_NAMES[old]])
        for p in mesh.polygons:
            p.material_index = remap[p.material_index]
            p.use_smooth = False
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        return obj


# ============================================================ exterior modules

def tower_square(name, seed, k=1.0):
    """Square tower with corner buttresses, turrets, battlements and a slate spire (k scales the whole design)."""
    b = Builder(seed)
    s, h = 4.0 * k, 11.0 * k
    b.box((0, 0, 0.4 * k), (s + 0.8 * k, s + 0.8 * k, 0.8 * k), "Stone_Light")
    b.box((0, 0, h / 2), (s, s, h), "Stone")
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.box((sx * (s / 2 + 0.15 * k), sy * (s / 2 + 0.15 * k), 4.0 * k), (0.8 * k, 0.8 * k, 8.0 * k), "Stone")
            b.box((sx * (s / 2 + 0.1 * k), sy * (s / 2 + 0.1 * k), 9.0 * k), (0.6 * k, 0.6 * k, 2.0 * k), "Stone")
            b.prism((sx * (s / 2 - 0.1 * k), sy * (s / 2 - 0.1 * k), h), 0.45 * k, 1.6 * k, 6, "Stone")
            b.cone((sx * (s / 2 - 0.1 * k), sy * (s / 2 - 0.1 * k), h + 1.6 * k), 0.55 * k, 2.4 * k, 6, "Roof")
    b.box((0, 0, 8.2 * k), (s + 0.4 * k, s + 0.4 * k, 0.3 * k), "Stone_Light")
    b.box((0, 0, h + 0.15 * k), (s + 0.5 * k, s + 0.5 * k, 0.3 * k), "Stone_Light")
    for q in range(4):
        b.push((0, 0, 0), rot(q * math.pi / 2))
        b.merlons(-s / 2, s / 2, -s / 2 - 0.05 * k, h + 0.3 * k, 0.5 * k, 7, 0.7 * k)
        b.window((0, -s / 2, 3.2 * k), scale=0.85 * k)
        b.window((0, -s / 2, 8.6 * k), scale=0.45 * k)
        b.pop()
    b.cone((0, 0, h + 0.3 * k), s * 0.62, 8.5 * k, 4, "Roof", phase=math.pi / 4)
    b.cone((0, 0, h + 8.6 * k), 0.12 * k, 1.2 * k, 4, "Iron", phase=math.pi / 4)
    return b.object(name)


def tower_round(name, seed, k=1.0):
    b = Builder(seed)
    r, h, sides = 2.4 * k, 13.0 * k, 8
    b.prism((0, 0, 0), r + 0.5 * k, 1.0 * k, sides, "Stone_Light", phase=math.pi / 8)
    b.prism((0, 0, 1.0 * k), r, h - 1.0 * k, sides, "Stone", phase=math.pi / 8)
    b.prism((0, 0, 9.0 * k), r + 0.25 * k, 0.35 * k, sides, "Stone_Light", phase=math.pi / 8)
    b.prism((0, 0, h), r + 0.45 * k, 0.4 * k, sides, "Stone_Light", phase=math.pi / 8)
    apothem = r * math.cos(math.pi / sides)
    for q in range(sides):
        a = q * math.tau / sides
        b.push((0, 0, 0), rot(a + math.pi / 2))
        if q % 2 == 0:
            b.window((0, -apothem, 3.5 * k), scale=0.8 * k)
        else:
            b.window((0, -apothem, 10.0 * k), scale=0.4 * k)
        b.pop()
        corner = Vector((math.cos(a + math.pi / 8), math.sin(a + math.pi / 8), 0)) * (r + 0.35 * k)
        b.prism(corner + Vector((0, 0, h + 0.4 * k)), 0.22 * k, 1.2 * k, 4, "Stone", phase=math.pi / 4)
        b.cone(corner + Vector((0, 0, h + 1.6 * k)), 0.3 * k, 1.6 * k, 4, "Roof", phase=math.pi / 4)
    b.cone((0, 0, h + 0.4 * k), r + 0.2 * k, 10.0 * k, sides, "Roof", phase=math.pi / 8)
    b.cone((0, 0, h + 10.3 * k), 0.1 * k, 1.4 * k, 4, "Iron")
    return b.object(name)


def wall(name, seed, kind, half=4.0, h=7.0, t=1.4, windows=(-2.0, 2.0), win_scale=0.9, crenel=True, both_faces=False):
    """Wall segment (2*half wide, h tall, t thick) facing -y: 'plain', 'window' (stained-glass lancets at
    `windows` x positions, on both faces if `both_faces`) or 'gate' (open pointed arch). Details scale with h."""
    b = Builder(seed)
    k = h / 7.0
    if kind == "gate":
        door, spring = 1.5 * k, 2.8 * k
        profile = [(-half, 0), (-door, 0)] + arch(0, spring, door, 1.35, 10) + [(door, 0), (half, 0), (half, h), (-half, h)]
        b.extrude(profile, -t / 2, t / 2, "Stone")
        for face in (-1, 1):
            b.path([(x, face * (t / 2 + 0.12), z) for x, z in arch(0, spring, door + 0.15 * k, 1.35, 10)], 0.24 * k, 0.3 * k, "Stone_Light")
            for s in (-1, 1):
                b.box((s * (door + 0.18 * k), face * (t / 2 + 0.12), spring / 2), (0.36 * k, 0.24, spring), "Stone_Light")
        for s in (-1, 1):
            b.banner((s * (door + 1.25 * k), -t / 2 - 0.08, 6.0 * k), width=1.1 * k, length=2.6 * k)
    else:
        b.extrude([(-half, 0), (half, 0), (half, h), (-half, h)], -t / 2, t / 2, "Stone")
        if kind == "window":
            for x in windows:
                b.window((x, -t / 2, 2.2 * k), scale=win_scale)
                if both_faces:
                    b.window((x, t / 2, 2.2 * k), rot(math.pi), scale=win_scale)
    b.box((0, 0, 0.35 * k), (2 * half, t + 0.5 * k, 0.7 * k), "Stone_Light")
    b.box((0, 0, h - 0.15 * k), (2 * half, t + 0.4 * k, 0.3 * k), "Stone_Light")
    for s in (-1, 1):
        b.box((s * (half - 0.4 * k), -t / 2 - 0.35 * k, 2.6 * k), (0.8 * k, 0.7 * k, 5.2 * k), "Stone")
        b.box((s * (half - 0.4 * k), -t / 2 - 0.2 * k, 5.9 * k), (0.7 * k, 0.4 * k, 1.4 * k), "Stone")
    if crenel:
        for y in (-t / 2 + 0.2, t / 2 - 0.2):
            b.merlons(-half, half, y, h, 0.4, max(3, int(half * 2.25) | 1), 0.8)
    return b.object(name)


def gable(name, seed, half=14.1, rise=9.0, t=2.1):
    """Triangular end wall above the hall walls with a stained-glass rose on both faces and pinnacles."""
    b = Builder(seed)
    b.extrude([(-half, 0), (half, 0), (0, rise)], -t / 2, t / 2, "Stone")
    for face in (-1, 1):
        b.path([(-half - 0.3, face * (t / 2 + 0.1), 0.15), (0, face * (t / 2 + 0.1), rise + 0.3), (half + 0.3, face * (t / 2 + 0.1), 0.15)],
               0.4, 0.5, "Stone_Light")
        centre_z, radius = rise * 0.4, 2.2
        ring = [(math.cos(a) * radius, face * (t / 2 + 0.03), centre_z + math.sin(a) * radius) for a in np.linspace(0, math.tau, 17)[:-1]]
        uvs = [(0.5 + math.cos(a) * 0.4, 0.45 + math.sin(a) * 0.36) for a in np.linspace(0, math.tau, 17)[:-1]]
        if face > 0:
            ring, uvs = ring[::-1], uvs[::-1]
        b.face(ring, "Glass", uvs, keep=True)
        b.path(ring, 0.3, 0.32, "Stone_Light", closed=True)
        for q in range(4):
            a = q * math.pi / 4
            b.bar((math.cos(a) * radius, face * (t / 2 + 0.08), centre_z + math.sin(a) * radius),
                  (-math.cos(a) * radius, face * (t / 2 + 0.08), centre_z - math.sin(a) * radius), 0.16, 0.16, "Stone_Light", normal=(0, 1, 0))
    for x in np.linspace(-half * 0.8, half * 0.8, 5):
        z = rise * (1 - abs(x) / half)
        b.prism((x, 0, z - 0.2), 0.35, 1.0, 4, "Stone", phase=math.pi / 4)
        b.cone((x, 0, z + 0.8), 0.45, 2.2, 4, "Roof", phase=math.pi / 4)
    return b.object(name)


def roof_hall(name, seed, half=14.8, rise=9.0, length=12.0):
    """One 12 m section of the hall's steep slate roof, with a ridge cap and iron cresting."""
    b = Builder(seed)
    profile = [(-half, -0.2), (0, rise), (half, -0.2), (half - 1.0, -0.2), (0, rise - 0.9), (-half + 1.0, -0.2)]
    b.extrude(profile, -length / 2, length / 2, "Roof")
    b.box((0, 0, rise + 0.1), (0.7, length, 0.5), "Stone_Light")
    for y in np.linspace(-length / 2 + 1, length / 2 - 1, 6):
        b.cone((0, y, rise + 0.35), 0.18, 1.0, 4, "Iron", phase=math.pi / 4)
    return b.object(name)


def platform(name, seed, size=4.0, h=3.0):
    """A raised 4 x 4 m stone floor block (terraces, daises); top surface at h."""
    b = Builder(seed)
    b.box((0, 0, (h - 0.1) / 2), (size, size, h - 0.1), "Stone")
    b.box((0, 0, h - 0.05), (size, size, 0.1), "Floor")
    b.box((0, 0, h - 0.35), (size + 0.12, size + 0.12, 0.3), "Stone_Light")
    b.box((0, 0, 0.2), (size + 0.16, size + 0.16, 0.4), "Stone_Light")
    return b.object(name)


def railing(name, seed, length=4.0, h=1.0):
    """A 4 m stone balustrade along x (gallery and terrace edges)."""
    b = Builder(seed)
    for x in np.linspace(-length / 2 + 0.35, length / 2 - 0.35, 9):
        b.prism((x, 0, 0.12), 0.07, h - 0.24, 4, "Stone_Light", phase=math.pi / 4)
    b.box((0, 0, h - 0.07), (length, 0.24, 0.14), "Stone_Light")
    b.box((0, 0, 0.06), (length, 0.24, 0.12), "Stone_Light")
    for s in (-1, 1):
        b.box((s * (length / 2 - 0.12), 0, (h + 0.1) / 2), (0.24, 0.3, h + 0.1), "Stone_Light")
    return b.object(name)


def throne(name, seed):
    b = Builder(seed)
    b.box((0, 0, 0.15), (2.4, 2.0, 0.3), "Stone_Light")
    b.box((0, 0.1, 0.6), (1.3, 1.0, 0.6), "Wood")
    b.box((0, 0.05, 0.96), (1.1, 0.85, 0.12), "Fabric")
    for s in (-1, 1):
        b.box((s * 0.62, 0.1, 1.15), (0.14, 0.9, 0.14), "Wood")
        b.box((s * 0.62, -0.32, 0.95), (0.14, 0.14, 0.4), "Wood")
        b.prism((s * 0.72, 0.55, 0.3), 0.11, 2.6, 4, "Wood", phase=math.pi / 4)
        b.cone((s * 0.72, 0.55, 2.9), 0.15, 0.7, 4, "Palette", phase=math.pi / 4, pal=GOLD)
    b.extrude([(-0.62, 0.9), (0.62, 0.9), (0.62, 2.9), (0.0, 3.7), (-0.62, 2.9)], 0.55, 0.7, "Wood")
    b.extrude([(-0.45, 1.1), (0.45, 1.1), (0.45, 2.7), (0.0, 3.25), (-0.45, 2.7)], 0.5, 0.55, "Fabric")
    b.cone((0, 0.62, 3.65), 0.14, 0.6, 4, "Palette", phase=math.pi / 4, pal=GOLD)
    return b.object(name)


def archway(name, seed):
    b = Builder(seed)
    inner, spring = 2.0, 4.5
    for s in (-1, 1):
        b.box((s * 2.6, 0, 0.3), (1.6, 1.6, 0.6), "Stone_Light")
        b.box((s * 2.6, 0, 3.6), (1.2, 1.2, 6.0), "Stone")
        b.prism((s * 2.6, 0, 7.3), 0.35, 0.8, 4, "Stone", phase=math.pi / 4)
        b.cone((s * 2.6, 0, 8.1), 0.45, 2.6, 4, "Roof", phase=math.pi / 4)
    profile = arch(0, spring, inner, 1.4, 12) + [(inner, 6.6), (3.2, 6.6), (3.2, 7.3), (0, 10.2), (-3.2, 7.3), (-3.2, 6.6), (-inner, 6.6)]
    b.extrude(profile, -0.6, 0.6, "Stone")
    for y in (-0.7, 0.7):
        b.path([(x, y, z) for x, z in arch(0, spring, inner + 0.12, 1.4, 12)], 0.2, 0.28, "Stone_Light")
        b.path([(-3.3, y, 7.3), (0, y, 10.3), (3.3, y, 7.3)], 0.2, 0.3, "Stone_Light")
    rose = [(math.cos(a) * 0.55, -0.64, 8.2 + math.sin(a) * 0.55) for a in np.linspace(0, math.tau, 13)[:-1]]
    b.face(rose, "Glass", [(0.5 + math.cos(a) * 0.15, 0.74 + math.sin(a) * 0.15) for a in np.linspace(0, math.tau, 13)[:-1]], keep=True)
    b.path(rose, 0.12, 0.12, "Stone_Light", closed=True)
    b.cone((0, 0, 10.0), 0.15, 1.2, 4, "Iron", phase=math.pi / 4)
    return b.object(name)


def spire(name, seed):
    b = Builder(seed)
    b.box((0, 0, 0.5), (1.6, 1.6, 1.0), "Stone_Light")
    b.box((0, 0, 2.5), (1.1, 1.1, 3.0), "Stone")
    for k in range(4):
        b.push((0, 0, 0), rot(k * math.pi / 2))
        b.push((0, -0.55, 0))
        b.extrude([(-0.55, 3.9), (0.55, 3.9), (0, 4.9)], -0.1, 0.25, "Stone_Light")
        b.pop()
        b.window((0, -0.56, 1.8), scale=0.3)
        b.pop()
    b.cone((0, 0, 4.0), 0.85, 5.5, 4, "Roof", phase=math.pi / 4)
    b.cone((0, 0, 9.4), 0.12, 0.9, 4, "Iron", phase=math.pi / 4)
    return b.object(name)


def bridge(name, seed):
    b = Builder(seed)
    length, h, spans, pier = 14.0, 4.0, 3, 1.2
    w = (length - (spans + 1) * pier) / spans
    profile = [(-length / 2, 0)]
    for i in range(spans):
        x0 = -length / 2 + pier + i * (w + pier)
        profile += [(x0, 0)] + arch(x0 + w / 2, 1.6, w / 2, 1.3, 10) + [(x0 + w, 0)]
    profile += [(length / 2, 0), (length / 2, h), (-length / 2, h)]
    b.extrude(profile, -2.0, 2.0, "Stone")
    for i in range(spans):
        x0 = -length / 2 + pier + i * (w + pier)
        for y in (-2.08, 2.08):
            b.path([(x, y, z) for x, z in arch(x0 + w / 2, 1.6, w / 2 + 0.1, 1.3, 10)], 0.16, 0.25, "Stone_Light")
    for i in range(spans + 1):
        x = -length / 2 + pier / 2 + i * (w + pier)
        for s in (-1, 1):
            b.cone((x, s * 2.0, 0), 0.75, 2.6, 3, "Stone", phase=s * math.pi / 2)
    for y in (-1.8, 1.8):
        b.box((0, y, h + 0.5), (length, 0.4, 1.0), "Stone_Light")
        b.merlons(-length / 2, length / 2, y, h + 1.0, 0.45, 15, 0.35, "Stone_Light")
    b.box((0, 0, h + 0.03), (length, 3.2, 0.06), "Floor")
    return b.object(name)


def stairs(name, seed, width=4.0):
    """Ten steps rising 3 m over 4.5 m along +x from the origin, with solid side walls."""
    b = Builder(seed)
    steps, rise, run = 10, 0.3, 0.45
    for i in range(steps):
        b.box((run * (i + 0.5), 0, rise * (i + 1) / 2), (run, width, rise * (i + 1)), "Floor")
    total, top = run * steps, rise * steps
    for s in (-1, 1):
        b.extrude([(0, 0), (total + 0.4, 0), (total + 0.4, top + 0.9), (0.4, 0.9)], s * width / 2, s * (width / 2 + 0.4), "Stone")
        b.box((0.2, s * (width / 2 + 0.2), 1.1), (0.55, 0.55, 0.5), "Stone_Light")
    return b.object(name)


def balcony(name, seed):
    """Origin: top of the slab where it meets the wall; it projects toward -y."""
    b = Builder(seed)
    w, d = 4.0, 1.8
    b.box((0, -d / 2, -0.15), (w, d, 0.3), "Stone_Light")
    b.box((0, -d / 2, 0.01), (w - 0.2, d - 0.2, 0.02), "Floor")
    for x in (-1.5, 0.0, 1.5):
        b.push((x, 0, 0), rot(-math.pi / 2))  # local x runs out from the wall (-y)
        b.extrude([(0.0, -0.3), (d - 0.2, -0.3), (0.0, -1.8)], -0.25, 0.25, "Stone")
        b.pop()
    for i, x in enumerate(np.linspace(-w / 2 + 0.15, w / 2 - 0.15, 11)):
        b.prism((x, -d + 0.15, 0), 0.07, 0.85, 4, "Stone_Light", phase=math.pi / 4)
    for s in (-1, 1):
        for y in np.linspace(-d + 0.15, -0.3, 4):
            b.prism((s * (w / 2 - 0.15), y, 0), 0.07, 0.85, 4, "Stone_Light", phase=math.pi / 4)
        b.box((s * (w / 2 - 0.15), -d / 2, 0.92), (0.2, d, 0.14), "Stone_Light")
    b.box((0, -d + 0.15, 0.92), (w, 0.2, 0.14), "Stone_Light")
    return b.object(name)


def statue(name, seed):
    b = Builder(seed)
    b.box((0, 0, 0.3), (1.4, 1.4, 0.6), "Stone_Light")
    b.box((0, 0, 0.8), (1.1, 1.1, 0.4), "Stone_Light")
    base = 1.0
    profile = [(0.0, 0.5), (0.5, 0.46), (1.1, 0.38), (1.55, 0.44), (1.85, 0.36), (2.0, 0.3), (2.3, 0.29), (2.55, 0.17), (2.7, 0.02)]
    rings = [b.ring_pts((0, 0.02 * z, base + z), r, 10, math.pi / 10) for z, r in profile]
    b.loft(rings, "Stone_Light")
    b.box((0, -0.24, base + 2.2), (0.3, 0.12, 0.34), "Palette", pal=SHADOW)
    b.box((0, -0.36, base + 1.35), (0.62, 0.3, 0.32), "Stone_Light")
    b.box((0, -0.5, base + 1.36), (0.2, 0.1, 0.2), "Stone_Light")
    return b.object(name)


def banner_object(name, seed):
    b = Builder(seed)
    b.banner((0, 0, 3.0))
    return b.object(name)


def hall_pillar(name, seed):
    b = Builder(seed)
    b.box((0, 0, 0.3), (1.6, 1.6, 0.6), "Stone_Light")
    b.prism((0, 0, 0.6), 0.6, 7.4, 8, "Stone", phase=math.pi / 8)
    for k in range(4):
        a = k * math.pi / 2
        b.prism((math.cos(a) * 0.6, math.sin(a) * 0.6, 0.6), 0.2, 7.4, 6, "Stone_Light")
    b.prism((0, 0, 8.0), 0.85, 0.5, 8, "Stone_Light", top_radius=1.1, phase=math.pi / 8)
    b.box((0, 0, 8.65), (2.0, 2.0, 0.3), "Stone_Light")
    return b.object(name)


def floor_tile(name, seed):
    b = Builder(seed)
    b.box((0, 0, -0.2), (4.0, 4.0, 0.4), "Floor")
    return b.object(name)


def carpet(name, seed):
    b = Builder(seed)
    b.box((0, 0, 0.015), (2.0, 6.0, 0.03), "Fabric")
    for s in (-1, 1):
        b.box((s * 0.9, 0, 0.032), (0.08, 6.0, 0.006), "Palette", pal=GOLD)
    return b.object(name)


# ============================================================ interior props

def chandelier(name, seed):
    """Origin at the hanging point; the ring hangs 1.6 m below."""
    b = Builder(seed)
    ring_z, r = -1.6, 0.85
    ring = [(math.cos(a) * r, math.sin(a) * r, ring_z) for a in np.linspace(0, math.tau, 13)[:-1]]
    b.path(ring, 0.08, 0.08, "Iron", normal=(0, 0, 1), closed=True)
    inner = [(math.cos(a) * 0.35, math.sin(a) * 0.35, ring_z + 0.1) for a in np.linspace(0, math.tau, 9)[:-1]]
    b.path(inner, 0.06, 0.06, "Iron", normal=(0, 0, 1), closed=True)
    for k in range(6):
        a = k * math.tau / 6
        p = Vector((math.cos(a) * r, math.sin(a) * r, ring_z))
        b.prism(p + Vector((0, 0, 0.0)), 0.07, 0.06, 6, "Iron")
        b.candle(p + Vector((0, 0, 0.06)), 0.22)
        b.bar(p * 0.4 + Vector((0, 0, ring_z * 0.6 + 0.04)), p, 0.04, 0.04, "Iron")
        b.cone(p - Vector((0, 0, 0.0)), 0.05, -0.22, 4, "Iron")
    for k in range(3):
        a = k * math.tau / 3 + 0.5
        b.bar((math.cos(a) * r, math.sin(a) * r, ring_z), (0, 0, -0.3), 0.03, 0.03, "Iron")
    b.bar((0, 0, -0.3), (0, 0, 0), 0.05, 0.05, "Iron")
    b.prism((0, 0, ring_z - 0.25), 0.12, 0.35, 6, "Iron", top_radius=0.05)
    return b.object(name)


def torch(name, seed):
    """Origin at the wall mount; the torch leans out toward -y."""
    b = Builder(seed)
    b.box((0, 0.0, 0.0), (0.16, 0.05, 0.34), "Iron")
    b.bar((0, -0.02, -0.08), (0, -0.25, 0.08), 0.05, 0.05, "Iron")
    tilt = rot(-0.3, "X")
    b.push((0, -0.28, -0.25), tilt)
    b.prism((0, 0, 0), 0.04, 0.6, 6, "Wood")
    b.prism((0, 0, 0.5), 0.06, 0.18, 6, "Iron", top_radius=0.1)
    b.cone((0, 0, 0.66), 0.09, 0.4, 6, "Glow", tip=(0.0, -0.03))
    b.pop()
    return b.object(name)


def candle_stand(name, seed):
    b = Builder(seed)
    b.prism((0, 0, 0), 0.25, 0.06, 8, "Iron", top_radius=0.18)
    b.prism((0, 0, 0.06), 0.035, 1.2, 6, "Iron")
    b.prism((0, 0, 0.6), 0.07, 0.08, 6, "Iron")
    for s in (-1, 1):
        b.path([(0, 0, 1.05), (s * 0.18, 0, 1.0), (s * 0.3, 0, 1.12)], 0.035, 0.035, "Iron", normal=(0, 1, 0))
        b.prism((s * 0.3, 0, 1.12), 0.06, 0.05, 6, "Iron")
        b.candle((s * 0.3, 0, 1.17), 0.22)
    b.prism((0, 0, 1.26), 0.06, 0.05, 6, "Iron")
    b.candle((0, 0, 1.31), 0.26)
    return b.object(name)


def brazier(name, seed):
    b = Builder(seed)
    for k in range(3):
        a = k * math.tau / 3
        b.bar((math.cos(a) * 0.45, math.sin(a) * 0.45, 0), (math.cos(a) * 0.25, math.sin(a) * 0.25, 0.75), 0.06, 0.06, "Iron")
    b.prism((0, 0, 0.7), 0.25, 0.32, 8, "Iron", top_radius=0.48)
    b.prism((0, 0, 1.0), 0.49, 0.06, 8, "Iron")
    for k in range(6):
        a = k * math.tau / 6
        b.hull((math.cos(a) * 0.2, math.sin(a) * 0.2, 1.02), (0.22, 0.22, 0.14), "Palette", 8, pal=EMBER if k % 2 else COAL)
    for k, (x, y, s) in enumerate(((0, 0, 2.6), (0.15, 0.08, 1.8), (-0.14, -0.1, 2.0), (0.02, -0.18, 1.5))):
        b.cone((x, y, 1.02), 0.09 * s, 0.25 * s, 5, "Glow", phase=k)
    return b.object(name)


def table(name, seed):
    b = Builder(seed)
    for k in range(3):
        b.box((0, (k - 1) * 0.34, 0.85), (2.2, 0.32, 0.08), "Wood")
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.box((sx * 0.95, sy * 0.38, 0.41), (0.12, 0.12, 0.82), "Wood")
        b.box((sx * 0.95, 0, 0.2), (0.08, 0.76, 0.08), "Wood")
    b.box((0, 0, 0.2), (1.9, 0.08, 0.08), "Wood")
    return b.object(name)


def chair(name, seed):
    b = Builder(seed)
    b.box((0, 0, 0.48), (0.55, 0.52, 0.06), "Wood")
    b.box((0, -0.02, 0.53), (0.48, 0.44, 0.05), "Fabric")
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.box((sx * 0.23, sy * 0.22, 0.24), (0.06, 0.06, 0.48), "Wood")
    b.extrude([(-0.27, 0.5), (0.27, 0.5), (0.27, 1.25), (0.0, 1.5), (-0.27, 1.25)], 0.22, 0.27, "Wood")
    b.extrude([(-0.17, 0.75), (0.17, 0.75), (0.17, 1.15), (0.0, 1.3), (-0.17, 1.15)], 0.2, 0.22, "Fabric")
    b.cone((0, 0.245, 1.5), 0.04, 0.12, 4, "Palette", pal=GOLD)
    return b.object(name)


def bookshelf(name, seed):
    b = Builder(seed)
    w, d, h = 1.6, 0.45, 2.2
    for s in (-1, 1):
        b.box((s * (w / 2 - 0.05), 0, h / 2), (0.1, d, h), "Wood")
    b.box((0, d / 2 - 0.02, h / 2), (w, 0.04, h), "Wood")
    b.box((0, 0, h + 0.05), (w + 0.12, d + 0.06, 0.1), "Wood")
    shelves = [0.08, 0.55, 1.02, 1.49, 1.96]
    for z in shelves:
        b.box((0, 0, z), (w - 0.1, d - 0.02, 0.05), "Wood")
    for z in shelves[:-1]:
        x = -w / 2 + 0.12
        while x < w / 2 - 0.2:
            bw = b.rng.uniform(0.05, 0.1)
            bh = b.rng.uniform(0.26, 0.38)
            lean = 0.0
            if b.rng.random() < 0.08:
                x += 0.06
                continue
            if b.rng.random() < 0.06:
                lean = 0.3
            b.box((x + bw / 2, -0.02, z + 0.025 + bh / 2 * math.cos(lean)), (bw, 0.3, bh), "Palette", rot(lean, "Y"), pal=b.rng.choice(LEATHER))
            x += bw + 0.008
    return b.object(name)


def barrel(name, seed):
    b = Builder(seed)
    sides, levels, height = 12, 6, 1.1
    rings = [b.ring_pts((0, 0, height * k / levels), 0.4 + 0.08 * math.sin(math.pi * k / levels), sides) for k in range(levels + 1)]
    b.loft(rings, "Wood")
    for t in (0.1, 0.38, 0.62, 0.9):
        r = 0.4 + 0.08 * math.sin(math.pi * t) + 0.02
        b.loft([b.ring_pts((0, 0, height * t - 0.04), r, sides), b.ring_pts((0, 0, height * t + 0.04), r, sides)], "Iron", False, False)
    return b.object(name)


def crate(name, seed):
    b = Builder(seed)
    s = 1.0
    b.box((0, 0, s / 2), (s - 0.04, s - 0.04, s - 0.04), "Wood")
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.box((sx * (s / 2 - 0.06), sy * (s / 2 - 0.06), s / 2), (0.14, 0.14, s), "Wood")
            for z in (0.07, s - 0.07):
                b.box((sx * (s / 2 - 0.06), sy * (s / 2 - 0.06), z), (0.18, 0.18, 0.16), "Iron")
    for k in range(4):
        b.push((0, 0, 0), rot(k * math.pi / 2))
        b.bar((-s / 2 + 0.12, -s / 2 - 0.01, 0.12), (s / 2 - 0.12, -s / 2 - 0.01, s - 0.12), 0.05, 0.12, "Wood", normal=(0, 1, 0))
        b.pop()
    return b.object(name)


def chest(name, seed):
    b = Builder(seed)
    w, d, h = 1.2, 0.7, 0.5
    b.box((0, 0, h / 2), (w, d, h), "Wood")
    b.push((0, 0, h), rot(math.pi / 2))
    lid = [(math.cos(a) * d / 2, math.sin(a) * d / 2 * 0.8) for a in np.linspace(0, math.pi, 9)]
    b.extrude(lid, -w / 2, w / 2, "Wood")
    for x in (-w / 2 + 0.12, 0.0, w / 2 - 0.12):
        b.path([(math.cos(a) * (d / 2 + 0.02), x, math.sin(a) * (d / 2 * 0.8 + 0.02)) for a in np.linspace(0, math.pi, 9)], 0.08, 0.04, "Iron", normal=(0, 1, 0))
    b.pop()
    for x in (-w / 2 + 0.12, w / 2 - 0.12):
        b.box((x, 0, h / 2), (0.08, d + 0.03, h), "Iron")
    b.box((0, -d / 2 - 0.02, h - 0.05), (0.16, 0.04, 0.2), "Palette", pal=GOLD)
    return b.object(name)


# ============================================================ decor

def cage(name, seed):
    """Origin at the hanging hook; the cage hangs below it."""
    b = Builder(seed)
    bottom, top, r = -2.2, -1.2, 0.42
    for z in (bottom, top):
        b.path([(math.cos(a) * r, math.sin(a) * r, z) for a in np.linspace(0, math.tau, 11)[:-1]], 0.05, 0.05, "Iron", normal=(0, 0, 1), closed=True)
    b.prism((0, 0, bottom - 0.04), r, 0.04, 10, "Iron")
    for k in range(10):
        a = k * math.tau / 10
        p = (math.cos(a) * r, math.sin(a) * r)
        b.bar((p[0], p[1], bottom), (p[0], p[1], top), 0.03, 0.03, "Iron")
        b.bar((p[0], p[1], top), (p[0] * 0.15, p[1] * 0.15, top + 0.45), 0.03, 0.03, "Iron")
    b.prism((0, 0, top + 0.42), 0.08, 0.1, 6, "Iron")
    b.path([(0, 0, top + 0.5), (0, 0, 0)], 0.03, 0.03, "Iron")
    b.path([(math.cos(a) * 0.08, 0, math.sin(a) * 0.08 + 0.05) for a in np.linspace(0, math.tau, 7)[:-1]], 0.025, 0.025, "Iron", closed=True)
    return b.object(name)


def stained_window(name, seed):
    b = Builder(seed)
    b.window((0, 0, 0.3), scale=1.0)
    b.box((0, -0.05, 0.12), (2.0, 0.5, 0.24), "Stone_Light")
    return b.object(name)


def gargoyle(name, seed):
    b = Builder(seed)
    b.box((0, 0, 0.3), (1.0, 1.0, 0.6), "Stone_Light")
    b.hull((0, 0.05, 1.05), (0.8, 0.95, 0.9), "Stone", 18)
    b.hull((0, -0.42, 1.55), (0.55, 0.55, 0.5), "Stone", 16)
    b.hull((0, -0.68, 1.45), (0.3, 0.3, 0.22), "Stone", 10)
    for s in (-1, 1):
        b.cone((s * 0.18, -0.4, 1.72), 0.07, 0.35, 4, "Stone", tip=(s * 0.12, 0.12))
        b.box((s * 0.13, -0.68, 1.6), (0.07, 0.03, 0.04), "Glow")
        b.box((s * 0.22, -0.4, 0.78), (0.18, 0.4, 0.3), "Stone")
        b.box((s * 0.3, 0.2, 0.72), (0.22, 0.45, 0.25), "Stone")
        b.push((s * 0.3, 0.15, 1.3))
        wing = [(0.0, 0.0), (0.7, 0.35), (1.05, 1.15), (0.75, 0.85), (0.55, 1.05), (0.35, 0.7), (0.1, 0.55)]
        b.extrude([(s * x, z) for x, z in wing], -0.04, 0.04, "Stone")
        b.pop()
    b.path([(0, 0.45, 0.85), (0.15, 0.6, 0.65), (0.3, 0.45, 0.62)], 0.08, 0.08, "Stone")
    return b.object(name)


def pedestal(name, seed):
    b = Builder(seed)
    b.box((0, 0, 0.2), (1.1, 1.1, 0.4), "Stone_Light")
    b.box((0, 0, 0.5), (0.85, 0.85, 0.2), "Stone_Light")
    sides = 8
    low = b.ring_pts((0, 0, 0.6), 0.32, sides, math.pi / 8)
    top = [p + Vector((0, 0, 1.6 - b.rng.uniform(0, 0.6))) for p in b.ring_pts((0, 0, 0.0), 0.32, sides, math.pi / 8)]
    top = [Vector((p.x, p.y, 0.6 + p.z)) for p in top]
    b.loft([low, top], "Stone")
    b.hull((0.55, -0.45, 0.12), (0.4, 0.35, 0.25), "Stone", 10)
    return b.object(name)


def rubble(name, seed):
    b = Builder(seed)
    for k in range(9):
        a = b.rng.uniform(0, math.tau)
        d = b.rng.uniform(0, 0.9)
        s = b.rng.uniform(0.25, 0.6)
        b.hull((math.cos(a) * d, math.sin(a) * d, s * 0.3), (s * 1.3, s, s * 0.8), "Stone", 10)
    b.box((0.3, 0.2, 0.18), (0.9, 0.45, 0.36), "Stone_Light", rot(0.5) @ rot(0.2, "X"))
    return b.object(name)


EXTERIOR = [
    tower_square("Tower_Square", 1), tower_round("Tower_Round", 2), wall("Wall_Gate", 3, "gate"),
    wall("Wall_Window", 4, "window"), wall("Wall_Plain", 5, "plain"), archway("Archway", 6), spire("Spire", 7),
]
EXTERIOR_2 = [
    bridge("Bridge", 8), stairs("Stairs", 9), balcony("Balcony", 10), statue("Statue", 11),
    banner_object("Banner", 12), hall_pillar("Hall_Pillar", 13), floor_tile("Floor_Tile", 14), carpet("Carpet", 15),
]
INTERIOR = [
    chandelier("Chandelier", 21), torch("Torch", 22), candle_stand("Candle_Stand", 23), brazier("Brazier", 24),
    table("Table", 25), chair("Chair", 26), bookshelf("Bookshelf", 27), barrel("Barrel", 28), crate("Crate", 29), chest("Chest", 30),
]
HALL = [
    wall("Hall_Gate", 41, "gate", half=6.0, h=10.5, t=2.1, crenel=False),
    wall("Hall_Wall_Window", 42, "window", half=6.0, h=10.5, t=2.1, windows=(-3.0, 3.0), win_scale=1.8, crenel=False, both_faces=True),
    wall("Hall_Back", 43, "window", half=14.1, h=10.5, t=2.1, windows=(-8.0, 0.0, 8.0), win_scale=1.8, crenel=False, both_faces=True),
    gable("Gable", 44), roof_hall("Roof_Hall", 45), platform("Platform", 46), railing("Railing", 47),
    stairs("Stairs_Wide", 48, width=8.0), throne("Throne", 49),
    tower_square("Tower_Square_Large", 50, k=1.5), tower_round("Tower_Round_Large", 51, k=1.5),
]
DECOR = [cage("Cage", 31), stained_window("Stained_Window", 32), gargoyle("Gargoyle", 33), pedestal("Pedestal", 34), rubble("Rubble", 35)]
# ============================================================ ruins (the castle's old outer works)

def jagged_ring(b, centre, radius, sides, phase, low, high):
    """A ring of points whose heights vary between low and high: a snapped-off top."""
    return [p + Vector((0, 0, b.rng.uniform(low, high))) for p in b.ring_pts(centre, radius, sides, phase)]


def column(b, at, height, broken=False, capital=True):
    """Plinth, moulded base and an eight-sided weathered shaft; optionally snapped off."""
    at = Vector(at)
    b.box(at + Vector((0, 0, 0.2)), (1.4, 1.4, 0.4), "Stone_Light")
    b.prism(at + Vector((0, 0, 0.4)), 0.62, 0.3, 8, "Stone_Light", top_radius=0.5, phase=math.pi / 8)
    bottom = b.ring_pts(at + Vector((0, 0, 0.7)), 0.46, 8, math.pi / 8)
    if broken:
        top = jagged_ring(b, at + Vector((0, 0, 0.7)), 0.43, 8, math.pi / 8, height * 0.7, height)
        b.loft([bottom, top], "Stone_Moss")
        return
    top = b.ring_pts(at + Vector((0, 0, 0.7 + height)), 0.41, 8, math.pi / 8)
    b.loft([bottom, top], "Stone_Moss", cap_top=not capital)
    if capital:
        b.prism(at + Vector((0, 0, 0.7 + height)), 0.41, 0.35, 8, "Stone_Light", top_radius=0.66, phase=math.pi / 8)
        b.box(at + Vector((0, 0, 0.7 + height + 0.5)), (1.45, 1.45, 0.3), "Stone_Light")


def ruin_column(name, seed, kind):
    b = Builder(seed)
    if kind == "full":
        column(b, (0, 0, 0), 4.6)
    elif kind == "broken":
        column(b, (0, 0, 0), 2.8, broken=True)
        b.hull((0.9, -0.6, 0.2), (0.7, 0.6, 0.45), "Stone_Moss", 12)
        b.hull((-0.8, 0.8, 0.12), (0.4, 0.35, 0.28), "Stone_Moss", 10)
    elif kind == "stump":
        column(b, (0, 0, 0), 1.0, broken=True)
    else:  # fallen: drums lying where they toppled, capital last
        b.box((0, 0, 0.2), (1.4, 1.4, 0.4), "Stone_Light")
        b.push((0.9, 0, 0.42), rot(math.pi / 2, "Y"))
        for k, length in enumerate((1.5, 1.3, 1.4)):
            b.push((0, b.jitter(0.12), 0.3 + k * 1.55), rot(b.jitter(0.15), "X"))
            b.prism((0, 0, 0), 0.44, length, 8, "Stone_Moss", phase=math.pi / 8)
            b.pop()
        b.pop()
        b.push((6.0, 0.3, 0.33), rot(0.4) @ rot(0.25, "X"))
        b.box((0, 0, 0), (1.45, 1.45, 0.3), "Stone_Light")
        b.pop()
    return b.object(name)


def ruin_pillar_square(name, seed, height, broken):
    """Square pillar from the ruined ring: plinth, block shaft, cap or snapped top."""
    b = Builder(seed)
    b.box((0, 0, 0.15), (1.4, 1.4, 0.3), "Stone_Light")
    if broken:
        bottom = b.ring_pts((0, 0, 0.3), 0.5 * math.sqrt(2), 4, math.pi / 4)
        top = jagged_ring(b, (0, 0, 0.3), 0.48 * math.sqrt(2), 4, math.pi / 4, height * 0.7, height)
        b.loft([bottom, top], "Stone_Moss")
    else:
        b.box((0, 0, 0.3 + height / 2), (1.0, 1.0, height), "Stone_Moss")
        b.box((0, 0, 0.3 + height + 0.15), (1.3, 1.3, 0.3), "Stone_Light")
        b.cone((0, 0, 0.3 + height + 0.3), 0.55, 1.0, 4, "Stone_Light", phase=math.pi / 4)
    return b.object(name)


def ruin_arch(name, seed):
    """Two pillars on a plinth; the tall one still springs half a pointed arch, the other snapped."""
    b = Builder(seed)
    b.box((0, 0, 0.15), (7.0, 2.4, 0.3), "Cobble")
    b.box((-2.4, 0, 0.3 + 2.9), (1.2, 1.2, 5.8), "Stone_Moss")
    b.box((-2.4, 0, 6.25), (1.5, 1.5, 0.3), "Stone_Light")
    bottom = b.ring_pts((2.4, 0, 0.3), 0.6 * math.sqrt(2), 4, math.pi / 4)
    b.loft([bottom, jagged_ring(b, (2.4, 0, 0.3), 0.58 * math.sqrt(2), 4, math.pi / 4, 2.2, 3.1)], "Stone_Moss")
    outer = arch(0, 6.4, 2.4 + 0.5, 1.5, 12)
    inner = arch(0, 6.4, 2.4 - 0.4, 1.5, 12)
    keep = 7  # stones from the tall pillar up past the apex; the rest has fallen
    profile = outer[:keep] + inner[:keep][::-1]
    b.extrude(profile, -0.5, 0.5, "Stone_Moss")
    b.box((3.6, 1.5, 0.45), (2.6, 0.9, 0.9), "Stone_Moss", rot(0.4) @ rot(0.08, "Y"))
    b.hull((1.0, -1.8, 0.3), (1.1, 0.8, 0.6), "Stone_Moss", 12)
    return b.object(name)


def ruin_wall(name, seed):
    """A 10 m broken wall with a doorway and a ragged top: cover and a wall-run face."""
    b = Builder(seed)
    b.box((0, 0, 0.2), (10.0, 1.6, 0.4), "Stone_Light")
    profile = [(-5.0, 0.4), (-0.9, 0.4), (-0.9, 2.65), (0.9, 2.65), (0.9, 0.4), (5.0, 0.4)]
    for x in np.linspace(5.0, -5.0, 11):
        profile.append((x, 0.4 + b.rng.uniform(2.2, 4.2) * (1 - abs(x) / 12)))
    b.extrude(profile, -0.5, 0.5, "Stone_Moss")
    b.box((0, 0, 2.9), (2.6, 1.1, 0.5), "Stone_Light")
    b.box((-5.6, 0, 1.6), (1.2, 1.6, 3.2), "Stone_Moss")
    b.hull((2.5, 1.8, 0.35), (1.6, 1.0, 0.7), "Stone_Moss", 12)
    b.hull((-2.0, -1.7, 0.3), (1.0, 1.0, 0.6), "Stone_Moss", 12)
    return b.object(name)


def ruin_dais(name, seed):
    """Round cobbled platform with a stone step ring (centre of the pillar circle)."""
    b = Builder(seed)
    b.prism((0, 0, 0), 5.3, 0.3, 20, "Stone_Light")
    b.prism((0, 0, 0.3), 5.0, 0.3, 20, "Stone_Light")
    top = b.ring_pts((0, 0, 0.61), 4.8, 20)
    b.face(top, "Cobble")
    return b.object(name)


def lake_bridge(name, seed, length=34.0, hump=2.0, deck=4.2):
    """The Valley's lake crossing: a humpbacked deck on pointed arches rising out of the water,
    cutwater piers, parapets with coping and pinnacle posts, and a cobbled walkway.
    Runs along x; origin at the centre with both deck ends at height 0."""
    b = Builder(seed)
    half = length / 2

    def top(x):
        return hump * math.sin(math.pi * (x + half) / length)

    xs = np.linspace(-half, half, 25)
    openings = (-12.0, -6.0, 0.0, 6.0, 12.0)
    bottom, span_half, rise_k = -3.0, 1.5, 1.3
    rise = math.sqrt((span_half * rise_k) ** 2 - (span_half * rise_k - span_half) ** 2)
    profile = [(-half, bottom)]
    for cx in openings:
        spring = top(cx) - 0.75 - rise
        profile += [(cx - span_half, bottom)] + arch(cx, spring, span_half, rise_k, 10) + [(cx + span_half, bottom)]
    profile += [(half, bottom)] + [(x, top(x)) for x in xs[::-1]]
    body = deck / 2 + 0.4
    b.extrude(profile, -body, body, "Stone_Moss")
    for cx in openings:
        spring = top(cx) - 0.75 - rise
        for y in (-body - 0.1, body + 0.1):
            b.path([(x, y, z) for x, z in arch(cx, spring, span_half + 0.15, rise_k, 10)], 0.2, 0.3, "Stone_Light")
    # Cobbled walkway following the hump.
    for x0, x1 in zip(xs, xs[1:]):
        b.face([(x0, -deck / 2, top(x0) + 0.02), (x1, -deck / 2, top(x1) + 0.02), (x1, deck / 2, top(x1) + 0.02), (x0, deck / 2, top(x0) + 0.02)],
               "Cobble", [(x0 / 4, -deck / 8), (x1 / 4, -deck / 8), (x1 / 4, deck / 8), (x0 / 4, deck / 8)], keep=True)
    # Parapets with coping.
    for side in (-1, 1):
        y0, y1 = side * deck / 2, side * body
        b.extrude([(x, top(x)) for x in xs] + [(x, top(x) + 1.0) for x in xs[::-1]], min(y0, y1), max(y0, y1), "Stone_Moss")
        b.path([(x, side * (deck / 2 + 0.2), top(x) + 1.07) for x in xs], 0.14, 0.6, "Stone_Light", normal=(0, 0, 1))
        # Pinnacle posts over each pier and taller gate posts at both ends.
        for x in [-half + 0.4] + [c + 3.0 for c in openings[:-1]] + [half - 0.4]:
            tall = abs(x) > half - 1
            size = 0.75 if tall else 0.6
            b.box((x, side * (deck / 2 + 0.2), top(x) + 0.9), (size, size, 1.8), "Stone_Light")
            b.cone((x, side * (deck / 2 + 0.2), top(x) + 1.8), size * 0.62, 2.2 if tall else 1.4, 4, "Roof", phase=math.pi / 4)
    # Pointed cutwaters breaking the water at every pier.
    for x in [c + 3.0 for c in openings[:-1]]:
        for side in (-1, 1):
            b.cone((x, side * body, bottom), 1.0, top(x) - bottom - 0.9, 3, "Stone_Moss", phase=side * math.pi / 2)
    return b.object(name)


RUINS = [
    ruin_column("Ruin_Column", 61, "full"), ruin_column("Ruin_Column_Broken", 62, "broken"),
    ruin_column("Ruin_Column_Stump", 63, "stump"), ruin_column("Ruin_Column_Fallen", 64, "fallen"),
    ruin_pillar_square("Ruin_Pillar_Tall", 65, 4.6, False), ruin_pillar_square("Ruin_Pillar_Broken", 66, 3.2, True),
    ruin_pillar_square("Ruin_Pillar_Short", 67, 1.8, True),
    ruin_arch("Ruin_Arch", 68), ruin_wall("Ruin_Wall", 69), ruin_dais("Ruin_Dais", 70),
    lake_bridge("Lake_Bridge", 71),
]

# ============================================================ valley nature (textured rocks, reeds) and the giant statue

def rock_hull(b, center, size, moss=0.6, rotation=IDENT, boxy=False, layers=None, count=16):
    """A chiselled rock: convex hull of jittered points (ellipsoid, chamfered box or stacked outlines).
    Faces looking up get mossy grass, the rest painted rock."""
    tmp = bmesh.new()
    h = Vector(size) / 2
    if layers:
        for z, width in layers:
            for i in range(6):
                a = math.tau * (i + b.jitter(0.3)) / 6
                r = width * b.rng.uniform(0.75, 1.0)
                tmp.verts.new(Vector((math.cos(a) * r * h.x, math.sin(a) * r * h.y, (z - 0.5 + b.jitter(0.06)) * size[2])))
    elif boxy:
        for sx in (-1, 1):
            for sy in (-1, 1):
                for sz in (-1, 1):
                    for axis in range(3):
                        q = Vector((sx, sy, sz))
                        q[axis] *= b.rng.uniform(0.4, 0.85)
                        q += Vector((b.jitter(0.12), b.jitter(0.12), b.jitter(0.12)))
                        tmp.verts.new(Vector((q.x * h.x, q.y * h.y, q.z * h.z)))
    else:
        for _ in range(count):
            d = Vector((b.rng.gauss(0, 1), b.rng.gauss(0, 1), b.rng.gauss(0, 1))).normalized() * b.rng.uniform(0.8, 1.0)
            tmp.verts.new(Vector((d.x * h.x, d.y * h.y, d.z * h.z)))
    bmesh.ops.convex_hull(tmp, input=list(tmp.verts))
    tmp.normal_update()
    for f in tmp.faces:
        mat = "Grass" if (rotation @ f.normal).z > 0.62 and b.rng.random() < moss else "Rock"
        b.face([Vector(center) + rotation @ v.co for v in f.verts], mat)
    tmp.free()


def rock_piece(name, seed, kind):
    b = Builder(seed)
    if kind == "large":
        rock_hull(b, (0, 0, 1.0), (3.4, 2.8, 2.4), 0.7, rot(0.3), boxy=True)
        rock_hull(b, (1.9, -0.9, 0.45), (1.5, 1.3, 1.0), 0.5, rot(-0.5), boxy=True)
        rock_hull(b, (-1.8, -0.6, 0.3), (1.1, 1.0, 0.7), 0.4)
    elif kind == "boulder":
        rock_hull(b, (0, 0, 0.55), (1.8, 1.5, 1.3), 0.6, rot(0.2), boxy=True)
    elif kind == "small":
        rock_hull(b, (0, 0, 0.22), (0.8, 0.65, 0.5), 0.4, count=12)
    elif kind == "outcrop":  # unit block centred on its origin; the valley stretches it to each collision box
        rock_hull(b, (0, 0, 0), (1, 1, 1), 0.6, boxy=True)
    elif kind == "standing":
        rock_hull(b, (0, 0, 1.3), (1.25, 0.85, 2.8), 0.3, rot(0.06, "Y") @ rot(0.4), layers=((0.0, 1.0), (0.35, 1.0), (0.75, 0.8), (1.0, 0.45)))
    else:  # slab
        rock_hull(b, (0, 0, 0.2), (2.9, 1.5, 0.5), 0.5, rot(0.03, "X"), layers=((0.0, 0.95), (0.6, 1.0), (1.0, 0.85)))
    return b.object(name)


def reeds(name, seed):
    """A clump of reeds and bulrushes for the lake shore (decoration, no collision)."""
    b = Builder(seed)
    for _ in range(12):
        x, y = b.jitter(0.5), b.jitter(0.5)
        b.cone((x, y, 0), 0.05, b.rng.uniform(1.0, 1.8), 4, "Grass", tip=(b.jitter(0.35), b.jitter(0.35)))
    for _ in range(4):
        x, y = b.jitter(0.35), b.jitter(0.35)
        top = b.rng.uniform(1.4, 1.9)
        b.bar((x, y, 0), (x, y, top), 0.03, 0.03, "Grass")
        b.prism((x, y, top - 0.35), 0.06, 0.3, 6, "Palette", pal=LEATHER[1])
    return b.object(name)


def giant_statue(name, seed):
    """A 17 m hooded guardian, hands resting on a greatsword planted before it, on a stepped plinth.
    Origin at the plinth's base; it faces -y (+z in Godot)."""
    b = Builder(seed)
    b.box((0, 0, 0.5), (8.4, 8.4, 1.0), "Stone_Light")
    b.box((0, 0, 2.0), (6.6, 6.6, 2.0), "Stone_Moss")
    b.box((0, 0, 2.9), (7.0, 7.0, 0.35), "Stone_Light")
    b.box((0, 0, 3.3), (5.6, 5.6, 0.5), "Stone_Light")
    base = 3.55
    robe = [(0.0, 2.5), (1.5, 2.3), (4.0, 1.9), (6.5, 1.75)]
    upper = [(6.5, 1.75), (8.3, 1.95), (9.0, 2.05), (9.6, 1.35), (10.4, 1.3), (11.4, 1.38), (12.4, 1.1), (13.1, 0.6), (13.5, 0.04)]
    for part, mat in ((robe, "Rock"), (upper, "Rock")):  # carved from one block, not masonry
        b.loft([b.ring_pts((0, 0.03 * z, base + z), r, 10, math.pi / 10) for z, r in part], mat,
               cap_top=part is upper, cap_bottom=part is robe)
    # Shadowed face inside the hood, with two ember eyes.
    b.box((0, -1.08, base + 10.9), (1.3, 0.5, 1.3), "Palette", pal=SHADOW)
    for sx in (-1, 1):
        b.box((sx * 0.28, -1.34, base + 11.05), (0.22, 0.06, 0.1), "Glow")
    # A crimson tabard down the front.
    b.extrude([(-0.9, base + 9.0), (0.9, base + 9.0), (0.75, base + 1.2), (0.0, base + 0.6), (-0.75, base + 1.2)], -2.05, -1.9, "Fabric")
    # Arms reaching down to hands crossed on the sword's pommel.
    for sx in (-1, 1):
        shoulder, elbow, hand = (sx * 1.75, -0.2, base + 8.9), (sx * 1.55, -1.2, base + 6.6), (sx * 0.32, -2.1, base + 6.15)
        b.bar(shoulder, elbow, 0.85, 0.85, "Rock")
        b.bar(elbow, hand, 0.65, 0.65, "Rock")
        b.prism(Vector(elbow) - Vector((0, 0, 0.1)), 0.55, 0.5, 8, "Rock", top_radius=0.42)
        rock_hull(b, hand, (0.55, 0.5, 0.45), 0.0, count=10)
    # The greatsword: pommel, grip, crossguard and a blade planted in the plinth.
    sword_y = -2.15
    b.prism((0, sword_y, base + 6.45), 0.2, 0.3, 6, "Rock")
    b.bar((0, sword_y, base + 6.45), (0, sword_y, base + 5.3), 0.18, 0.18, "Rock")
    b.box((0, sword_y, base + 5.2), (2.6, 0.32, 0.3), "Rock")
    b.extrude([(-0.4, base + 5.05), (0.4, base + 5.05), (0.32, base + 1.0), (0.0, base - 0.1), (-0.32, base + 1.0)], sword_y - 0.1, sword_y + 0.1, "Rock")
    # Weathering: moss-topped rubble fallen at the plinth's foot.
    rock_hull(b, (3.6, -3.4, 0.4), (1.4, 1.2, 0.9), 0.7, boxy=True)
    rock_hull(b, (-3.8, -2.6, 0.3), (1.0, 0.9, 0.6), 0.6)
    return b.object(name)


NATURE = [
    rock_piece("Rock_Boulder_Large", 81, "large"), rock_piece("Rock_Boulder", 82, "boulder"), rock_piece("Rock_Small", 83, "small"),
    rock_piece("Rock_Outcrop", 84, "outcrop"), rock_piece("Standing_Stone", 85, "standing"), rock_piece("Stone_Slab", 86, "slab"),
    reeds("Reeds", 87), giant_statue("Giant_Statue", 88),
]

ALL = EXTERIOR + EXTERIOR_2 + INTERIOR + DECOR + HALL + RUINS + NATURE

# ============================================================ preview sheets


def world_bounds(objs):
    bpy.context.view_layer.update()
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    return Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts))), Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))


# Pieces shown from another side so their main feature faces the camera.
PREVIEW_YAW = {"Stairs": 62, "Balcony": -20}


def render_row(objs, filename, gap=1.2):
    scene = bpy.context.scene
    for o in ALL:
        o.hide_render = o not in objs
    cursor = 0.0
    for o in objs:
        o.rotation_euler.z = math.radians(PREVIEW_YAW.get(o.name, -28))
        o.location = (0, 0, 0)
        lo, hi = world_bounds([o])
        o.location = (cursor - lo.x, -(lo.y + hi.y) / 2, -lo.z)
        cursor += (hi.x - lo.x) + gap
    lo, hi = world_bounds(objs)
    centre = (lo + hi) / 2
    for o in objs:
        o.location.x -= centre.x
    width, height = hi.x - lo.x, hi.z - lo.z
    scene.render.resolution_x = 2000
    scene.render.resolution_y = int(min(1100, max(520, 2000 * (height + 2) / (width + 2) * 1.05)))
    cam = scene.camera
    cam.data.type = "ORTHO"
    aspect = scene.render.resolution_x / scene.render.resolution_y
    cam.data.ortho_scale = max(width * 1.06, (height * 1.1 + 2) * aspect)
    cam.rotation_euler = (math.radians(74), 0, 0)
    forward = cam.rotation_euler.to_matrix() @ Vector((0, 0, -1))
    cam.location = Vector((0, 0, height / 2 + 0.2)) - forward * 200
    scene.render.filepath = os.path.join(PREVIEW_DIR, filename)
    bpy.ops.render.render(write_still=True)
    for o in objs:
        o.location = (0, 0, 0)
        o.rotation_euler.z = 0
    for o in ALL:
        o.hide_render = False


if PREVIEW_DIR:
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    shading = scene.display.shading
    shading.light = "STUDIO"
    shading.color_type = "TEXTURE"
    shading.show_shadows = True
    shading.shadow_intensity = 0.55
    shading.show_cavity = True
    shading.show_object_outline = True
    shading.show_specular_highlight = False
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.exposure = 1.1
    scene.world = bpy.data.worlds.new("w")
    scene.world.color = (0.05, 0.04, 0.06)
    ground_b = Builder(0)
    ground_b.box((0, 0, -0.05), (400, 400, 0.1), "Palette", pal=COAL)
    ground = ground_b.object("_ground")
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.data.clip_end = 1000
    render_row(EXTERIOR, "castle_exterior.png", 2.0)
    render_row(EXTERIOR_2, "castle_exterior_2.png", 1.5)
    render_row(INTERIOR, "castle_interior_props.png", 0.5)
    render_row(DECOR, "castle_decor.png", 0.6)
    render_row(HALL, "castle_hall_pieces.png", 2.0)
    render_row(RUINS, "ruins_pillars.png", 1.5)
    render_row(NATURE, "valley_nature.png", 1.5)
    bpy.data.objects.remove(ground)
    # Texture swatches.
    names = ["Stone", "Stone_Light", "Floor", "Roof", "Wood", "Fabric", "Banner", "Glass"]
    swatch = np.concatenate([TEXTURES[k][::TEXTURES[k].shape[0] // 256, ::TEXTURES[k].shape[0] // 256] for k in names], 1)
    img = bpy.data.images.new("swatches", swatch.shape[1], swatch.shape[0])
    img.pixels.foreach_set(np.concatenate([swatch, np.ones(swatch.shape[:2] + (1,))], -1).astype(np.float32).ravel())
    img.filepath_raw = os.path.join(PREVIEW_DIR, "castle_textures.png")
    img.file_format = "PNG"
    img.save()

bpy.ops.object.select_all(action="DESELECT")
for obj in ALL:
    obj.select_set(True)
os.makedirs(os.path.dirname(OUT) or ".", exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_animations=False)
print("EXPORTED", OUT, [o.name for o in ALL])
