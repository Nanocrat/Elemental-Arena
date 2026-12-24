"""The four stone giants that carry the Hollow Colosseum's roof.

Bodies, cloaks and heads are sculpted from rounded masses, welded into one skin and cut into broad facets
(`Flesh`); armour, feathers and jewellery are flat-faced plates (`Carving.hull`). Each has its own pose:
Fire leans on a flame-edged sword and holds the roof with one hand, Water tips a jar, Earth carries the
mountain on his shoulders, Air spreads feathered wings. Local frame: x right, y up, +z towards the
arena, feet at y 0, palms at y PALM_Y; metres.

Preview: blender -b --factory-startup --python tools/blender/hollow_colosseum/giants.py -- <out.png>
"""

import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "verdant_valley"))
import kit as k  # noqa: E402

PALM_Y = 16.4
STONE, DARK, GLOW, BRONZE = "Colo_Giant", "Colo_Slate", "Colo_Glow", "Colo_Bronze"


class Carving:
    """Collects convex blocks as (material, bmesh, colour); colour r = tone, g = random, b = grime."""

    def __init__(self, seed):
        self.rng = np.random.default_rng(seed)
        self.parts = []

    def hull(self, points, tone=0.5, mat=STONE, bevel=0.07, mirror=False, move=None, grime=0.0):
        for side in ((1, -1) if mirror else (1,)):
            bm = bmesh.new()
            for p in points:
                x, y, z = p
                q = Vector((x * side, y, z))
                bm.verts.new(q if move is None else move(q))
            bmesh.ops.convex_hull(bm, input=bm.verts)
            loose = [v for v in bm.verts if not v.link_faces]
            bmesh.ops.delete(bm, geom=loose, context="VERTS")
            bmesh.ops.dissolve_limit(bm, angle_limit=0.02, verts=bm.verts, edges=bm.edges)
            if bevel:
                bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
            bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            self.parts.append((mat, bm, (tone + self.rng.uniform(-0.05, 0.05), self.rng.random(), grime, 1.0)))

    def box(self, lo, hi, taper=1.0, **options):
        """Axis box from lo to hi; the top is scaled by `taper` about its middle."""
        cx, cz = (lo[0] + hi[0]) / 2, (lo[2] + hi[2]) / 2
        low = [(x, lo[1], z) for x in (lo[0], hi[0]) for z in (lo[2], hi[2])]
        high = [(cx + (x - cx) * taper, hi[1], cz + (z - cz) * taper) for x, _, z in low]
        self.hull(low + high, **options)

    def limb(self, a, b, ra, rb, sides=7, squash=1.0, **options):
        a, b = Vector(a), Vector(b)
        axis = (b - a).normalized()
        u = axis.cross(Vector((0, 0, 1)) if abs(axis.z) < 0.9 else Vector((0, 1, 0))).normalized()
        v = axis.cross(u)
        pts = []
        for c, r in ((a, ra), (b, rb)):
            for i in range(sides):
                t = math.tau * (i + 0.5) / sides
                pts.append(tuple(c + u * math.cos(t) * r + v * math.sin(t) * r * squash))
        self.hull(pts, **options)

# ------------------------------------------------------------------ flesh: rounded forms welded into one carved skin

class Flesh:
    """Muscle, bone and cloth masses that are welded into one stone skin and then cut into broad facets."""

    def __init__(self):
        self.bm = bmesh.new()

    def points(self, pts):
        """Adds the convex hull of some points."""
        part = bmesh.new()
        for p in pts:
            part.verts.new(p)
        bmesh.ops.convex_hull(part, input=part.verts)
        loose = [v for v in part.verts if not v.link_faces]
        bmesh.ops.delete(part, geom=loose, context="VERTS")
        bmesh.ops.recalc_face_normals(part, faces=part.faces)
        table = {v: self.bm.verts.new(v.co) for v in part.verts}
        for f in part.faces:
            self.bm.faces.new([table[v] for v in f.verts])
        part.free()

    @staticmethod
    def shell(c, r, rows=5, cols=10):
        r = (r, r, r) if np.isscalar(r) else r
        return [(c[0] + r[0] * math.sin(math.pi * i / rows) * math.cos(math.tau * j / cols), c[1] + r[1] * math.cos(math.pi * i / rows),
                 c[2] + r[2] * math.sin(math.pi * i / rows) * math.sin(math.tau * j / cols)) for i in range(rows + 1) for j in range(cols if 0 < i < rows else 1)]

    def ball(self, c, r):
        self.points(self.shell(c, r))

    def bone(self, a, b, ra, rb):
        self.points(self.shell(a, ra) + self.shell(b, rb))

    def chain(self, *stops):
        """Capsules through (x, y, z, radius) stops."""
        for a, b in zip(stops, stops[1:]):
            self.bone(a[:3], b[:3], a[3], b[3])

    def skin(self, voxel, faces, smooth=2):
        """The welded, faceted skin as a bmesh (still in the giant's own frame)."""
        me = bpy.data.meshes.new("skin")
        self.bm.to_mesh(me)
        self.bm.free()
        ob = bpy.data.objects.new("skin", me)
        bpy.context.scene.collection.objects.link(ob)
        m = ob.modifiers.new("remesh", "REMESH")
        m.mode, m.voxel_size = "VOXEL", voxel
        m = ob.modifiers.new("smooth", "SMOOTH")
        m.factor, m.iterations = 0.5, smooth
        k.apply_modifiers(ob)
        m = ob.modifiers.new("reduce", "DECIMATE")
        m.ratio = min(1.0, faces / max(1, sum(len(p.vertices) - 2 for p in ob.data.polygons)))
        k.apply_modifiers(ob)
        out = bmesh.new()
        out.from_mesh(ob.data)
        bpy.data.objects.remove(ob)
        return out


def sculpt(c, flesh, voxel, faces, tone=0.5, mat=STONE, smooth=2):
    c.parts.append((mat, flesh.skin(voxel, faces, smooth), (tone, c.rng.random(), 0.0, 1.0)))


def hand_up(f, x, y, z, side, spread=0.0):
    """An open hand pressed flat against the load; the wrist comes in from below at (x, y)."""
    f.points([(x + sx * w, y + h, z + d) for sx in (-1, 1) for w, h, d in ((0.62, -0.75, -0.45), (0.62, -0.75, 0.4), (1.05, 0.12, -0.85), (1.05, 0.12, 0.75), (1.05, 0.42, -0.85), (1.05, 0.42, 0.75))])
    for i in range(4):
        u = x + (i - 1.5) * 0.56
        long = (1.75, 2.05, 2.0, 1.6)[i if side > 0 else 3 - i]
        f.chain((u, y + 0.2, z + 0.6, 0.29), (u + (i - 1.5) * spread, y + 0.32, z + 0.6 + long * 0.55, 0.27), (u + (i - 1.5) * spread * 1.6, y + 0.02, z + 0.62 + long, 0.22))
    f.chain((x - side * 0.85, y - 0.25, z + 0.2, 0.33), (x - side * 1.45, y + 0.02, z + 0.85, 0.27), (x - side * 1.55, y + 0.18, z + 1.4, 0.22))


def fist(f, x, y, z, side):
    """A hand closed round something upright at (x, y, z)."""
    f.points([(x + sx * 0.8, y + sy * 0.78, z + sz) for sx in (-1, 1) for sy in (-1, 1) for sz in (-0.75, 0.45)])
    for i in range(4):
        h = y + 0.6 - i * 0.4
        f.chain((x + side * 0.72, h, z + 0.1, 0.24), (x + side * 0.42, h, z + 0.78, 0.25), (x - side * 0.4, h, z + 0.74, 0.22))
    f.chain((x - side * 0.7, y + 0.7, z + 0.1, 0.28), (x - side * 0.15, y + 0.95, z + 0.75, 0.24))


def torso(f, bulk=1.0, low=5.9):
    """Bare chest, stomach and back between the hips and the neck."""
    b = bulk
    f.points(f.shell((0, low + 0.5, -0.1), (2.15 * b, 1.0, 1.35)) + f.shell((0, 8.1, -0.1), (2.0 * b, 1.0, 1.3)))
    f.points(f.shell((0, 8.3, -0.15), (2.1 * b, 0.9, 1.3)) + f.shell((0, 10.3, -0.3), (2.95 * b, 1.35, 1.55)))
    for s in (1, -1):
        f.points(f.shell((s * 1.3 * b, 9.95, 0.85), (1.32 * b, 0.95, 0.8)) + f.shell((s * 1.95 * b, 10.35, 0.55), (0.95 * b, 0.75, 0.75)))        # chest
        f.points(f.shell((s * 2.3 * b, 9.0, -0.35), (0.72 * b, 1.7, 1.15)))                                                                          # flank
        for row, y in enumerate((6.65, 7.5, 8.35)):                                                                                                    # stomach
            f.ball((s * 0.55 * b, y, 1.02 + 0.06 * row), (0.55 * b, 0.46, 0.28))
        f.points(f.shell((s * 1.75 * b, 7.4, 0.55), (0.5, 1.1, 0.6)))
        f.chain((s * 0.35, 11.0, 0.95, 0.2), (s * 2.5 * b, 11.35, 0.35, 0.24))                                                                       # collar bone
        f.points(f.shell((s * 0.7, 11.9, -0.45), (0.6, 0.6, 0.7)) + f.shell((s * 2.7 * b, 11.2, -0.45), (0.7, 0.45, 0.75)))                          # neck muscle


def arm(f, shoulder, elbow, wrist, bulk=1.0):
    s, e, w = (np.array(p, float) for p in (shoulder, elbow, wrist))
    f.points(f.shell(s, (1.28 * bulk, 1.15 * bulk, 1.2 * bulk)) + f.shell(s + (e - s) * 0.35, 0.95 * bulk))                                          # shoulder cap
    f.bone(s, e, 1.0 * bulk, 0.74 * bulk)
    f.bone(s + (e - s) * 0.42 + np.array([0, 0, 0.42]), s + (e - s) * 0.75 + np.array([0, 0, 0.32]), 0.66 * bulk, 0.5 * bulk)                         # biceps
    f.ball(e + np.array([0, 0, -0.15]), 0.78 * bulk)
    f.points(f.shell(e + (w - e) * 0.05, 0.72 * bulk) + f.shell(e + (w - e) * 0.38, 0.88 * bulk) + f.shell(w, 0.52 * bulk))                          # forearm


def ring(c, a, b, r, tone=0.45, mat=DARK, sides=10, squash=1.0):
    c.limb(a, b, r, r * 0.97, sides=sides, tone=tone, mat=mat, bevel=0.05, squash=squash)


def bands(c, elbow, wrist, spots, r, mat=DARK):
    e, w = (np.array(p, float) for p in (elbow, wrist))
    for t in spots:
        ring(c, tuple(e + (w - e) * t), tuple(e + (w - e) * (t + 0.09)), r, mat=mat)


def robe(c, rows, folds, depth, tone=0.42, cols=72, twist=0.0, open_front=0.0, seed=0.0, mat=STONE):
    """A skirt of stone cloth: (y, half width, half depth, z) rows with folds that deepen towards the hem."""
    bm = bmesh.new()
    grid = []
    for i, (y, wide, deep, z) in enumerate(rows):
        t = 1 - i / (len(rows) - 1)                              # 1 at the hem
        line = []
        for j in range(cols):
            a = math.tau * j / cols
            wave = math.sin(a * folds + twist * t * 3 + seed) + 0.45 * math.sin(a * folds * 1.7 + seed * 2.1 - twist * t)
            crease = (abs(wave) ** 0.6 * math.copysign(1, wave)) * depth * (0.25 + 0.75 * t)
            r = 1 + crease
            line.append(bm.verts.new((math.cos(a) * wide * r, y + (0.12 * wave * t if i == 0 else 0), z + math.sin(a) * deep * r)))
        grid.append(line)
    for a, b in zip(grid, grid[1:]):
        for j in range(cols):
            n = (j + 1) % cols
            if (j % 2) == 0:
                bm.faces.new((a[j], a[n], b[n])), bm.faces.new((a[j], b[n], b[j]))
            else:
                bm.faces.new((a[j], a[n], b[j])), bm.faces.new((a[n], b[n], b[j]))
    bm.faces.new(grid[-1])
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    c.parts.append((mat, bm, (tone, c.rng.random(), 0.1, 1.0)))


def gem(c, x, y, z, r=0.5):
    c.limb((x, y, z - 0.45), (x, y, z), r * 1.85, r * 1.55, sides=8, tone=0.55, mat=BRONZE)
    c.limb((x, y, z - 0.05), (x, y, z + 0.14), r, r * 0.8, sides=6, tone=0.5, mat=GLOW, bevel=0.03)


def belt(c, wide, deep, y=5.85, tall=0.85, mat=DARK):
    c.hull([(x * s, h, z) for h in (y, y + tall) for x, z in ((wide, deep * 0.45), (wide * 0.6, deep), (wide, -deep * 0.5), (wide * 0.6, -deep)) for s in (1, -1)], mat=mat, tone=0.4, bevel=0.1)
    for h in (y - 0.08, y + tall - 0.1):
        c.hull([(x * s * 1.04, h + d, z * 1.05) for d in (0, 0.2) for x, z in ((wide, deep * 0.45), (wide * 0.6, deep), (wide, -deep * 0.5), (wide * 0.6, -deep)) for s in (1, -1)], mat=BRONZE, tone=0.55, bevel=0.03)
    gem(c, 0, y + tall / 2, deep + 0.35)


def leg(f, hip, knee, ankle, toe_out=0.0, bulk=1.0):
    h, n, a = (np.array(p, float) for p in (hip, knee, ankle))
    f.bone(h, n, 1.35 * bulk, 0.95 * bulk)
    f.ball(n + np.array([0, 0.05, 0.25]), 0.85 * bulk)
    f.points(f.shell(n, 0.85 * bulk) + f.shell(n + (a - n) * 0.35 + np.array([0, 0, -0.25]), 0.98 * bulk) + f.shell(a, 0.58 * bulk))
    f.points([(a[0] + x + toe_out * d, y, a[2] + d) for x in (-0.72, 0.72) for y, d in ((0, -0.8), (0, 2.0), (0.42, 2.0), (1.0, 0.2), (0.9, -0.7))])
    for i in range(4):
        x = a[0] + (i - 1.5) * 0.4 + toe_out * 2
        f.chain((x, 0.32, a[2] + 1.7, 0.27), (x + toe_out * 0.3, 0.22, a[2] + 2.35 - 0.1 * abs(i - 1), 0.23))


def kilt_plates(c, count, top, foot, tone=0.5, wide=(2.3, 3.0), deep=(1.45, 2.1), mat=DARK, gap=0.0):
    """Hanging armour strips round the hips, each with a bronze stud."""
    for i in range(count):
        a = math.tau * (i + 0.5) / count
        if gap and abs(math.sin(a) - 1) < gap:
            continue
        ca, sa = math.cos(a), math.sin(a)
        half = math.pi / count * 0.9
        drop = foot + 0.35 * (i % 2)
        pts = []
        for y, w, d in ((top, wide[0], deep[0]), (drop + 0.5, wide[1], deep[1])):
            for e in (-half, half):
                for out in (0.0, 0.22):
                    pts.append((math.cos(a + e) * (w + out), y, math.sin(a + e) * (d + out)))
        pts.append((ca * (wide[1] + 0.12), drop, sa * (deep[1] + 0.12)))
        c.hull(pts, tone=tone + 0.05 * (i % 2), mat=mat, bevel=0.05)
        c.hull([(ca * (wide[1] + out) + -sa * u, drop + 0.85 + v, sa * (deep[1] + out) + ca * u) for u, v, out in ((-0.2, 0, 0.12), (0.2, 0, 0.12), (0, 0.24, 0.12), (0, -0.24, 0.12), (0, 0, 0.36))], mat=BRONZE, tone=0.65, bevel=0.0)


def pauldron(c, x, y, z, side, layers=3, size=1.0, mat=DARK, flare=0.0):
    """Overlapping shoulder plates with a bronze lip."""
    for i in range(layers):
        d = i * 0.52 * size
        out = side * (0.25 + i * 0.34) * size
        pts, lip = [], []
        for j in range(5):
            a = math.pi * (j / 4 - 0.5)                          # round the shoulder, front to back
            r = (1.55 + 0.12 * i) * size
            for h, w in ((0.95, 0.35), (0.35, 0.92), (-0.35, 1.0)):
                pts.append((x + out + side * math.cos(a) * r * w, y - d + h * size + flare * i, z - math.sin(a) * r * 0.95 * w))
            lip += [(x + out + side * math.cos(a) * r * w, y - d + h * size + flare * i, z - math.sin(a) * r * 0.95 * w) for h, w in ((-0.24, 1.05), (-0.42, 1.06))]
        c.hull(pts + [(x + out - side * 0.5 * size, y - d + 0.7 * size, z)], mat=mat, tone=0.46 + 0.06 * i, bevel=0.07)
        c.hull(lip, mat=BRONZE, tone=0.6, bevel=0.03)


# ------------------------------------------------------------------ the four of them

def fire(c):
    """The Warden of Fire: legs braced, one hand under the roof, the other on a great sword."""
    f = Flesh()
    torso(f, 1.0)
    leg(f, (1.25, 5.6, 0), (1.85, 3.2, 0.55), (2.05, 0.9, -0.1), 0.12)
    leg(f, (-1.25, 5.6, 0), (-1.75, 3.2, 0.35), (-2.0, 0.9, -0.3), -0.14)
    up, down = ((-3.0, 11.0, -0.2), (-4.75, 13.0, 0.45), (-4.25, 15.2, 0.15)), ((3.0, 10.7, -0.2), (4.15, 8.2, 0.35), (3.3, 6.9, 2.45))
    arm(f, *up)
    arm(f, *down)
    hand_up(f, -4.25, 15.9, 0.1, -1)
    fist(f, 3.0, 6.75, 2.95, 1)
    f.chain((0, 11.2, -0.1, 1.05), (0, 12.4, 0.3, 0.9))
    sculpt(c, f, 0.13, 4600)
    # Sword: point on the stone, flame-shaped edge.
    edge = ((0.0, 0.0), (0.0, 0.36), (1.0, 0.62), (1.9, 0.46), (2.8, 0.72), (3.7, 0.54), (4.5, 0.74), (5.3, 0.6))
    for (y0, w0), (y1, w1) in zip(edge[1:], edge[2:]):
        for s in (1, -1):
            c.hull([(3.0 + s * w, y, 2.95 + d) for y, w in ((y0, w0), (y1, w1)) for w, d in ((w, 0.0), (0.0, 0.24), (0.0, -0.24))], mat=DARK, tone=0.62 if s > 0 else 0.5, bevel=0.0)
    c.hull([(3.0 + x, y, 2.95 + z) for x, y in ((-1.75, 5.95), (1.75, 5.95), (-1.5, 5.6), (1.5, 5.6), (-0.5, 5.2), (0.5, 5.2), (0, 5.7)) for z in (-0.26, 0.26)], mat=BRONZE, tone=0.6, bevel=0.06)
    c.limb((3.0, 5.8, 2.95), (3.0, 8.3, 2.95), 0.27, 0.25, sides=8, mat=DARK, tone=0.4)
    c.limb((3.0, 8.2, 2.95), (3.0, 8.9, 2.95), 0.5, 0.36, sides=6, mat=BRONZE, tone=0.65)
    # War gear.
    robe(c, [(3.3, 2.75, 1.95, 0), (4.4, 2.5, 1.75, 0), (6.0, 2.2, 1.5, 0)], 11, 0.07, tone=0.34)
    kilt_plates(c, 12, 5.95, 3.55)
    c.hull([(x, y, z) for x, y, z in ((-0.85, 5.9, 1.75), (0.85, 5.9, 1.75), (-1.05, 2.5, 2.3), (1.05, 2.5, 2.3), (0, 1.75, 2.35), (-0.85, 5.9, 1.45), (0.85, 5.9, 1.45), (0, 2.5, 2.05))], mat=STONE, tone=0.68, bevel=0.06)
    for w, y0, tall in ((0.62, 2.75, 1.9), (0.34, 2.85, 1.15)):           # a flame on the front cloth
        c.hull([(x, y, z) for x, y, z in ((-w, y0 + 0.35, 2.2), (w, y0 + 0.35, 2.2), (0, y0 - 0.2, 2.25), (0.12, y0 + tall, 2.0), (0, y0 + 0.5, 2.55))], mat=BRONZE if w > 0.5 else GLOW, tone=0.6, bevel=0.0)
    belt(c, 2.3, 1.55)
    pauldron(c, 3.0, 11.2, -0.2, 1, 4, 1.05)
    pauldron(c, -2.8, 11.35, -0.25, -1, 2, 0.9, flare=0.25)
    c.hull([(x, y, z) for x, y, z in ((2.9, 11.75, 0.7), (2.6, 11.3, 1.15), (-1.75, 7.1, 1.6), (-2.2, 7.45, 1.2), (2.9, 11.75, 0.4), (-2.2, 7.4, 0.9), (0.2, 9.2, 2.0), (0.6, 9.9, 1.95))], mat=DARK, tone=0.36, bevel=0.05)
    bands(c, up[1], up[2], (0.35, 0.55, 0.75), 1.0, BRONZE)
    bands(c, down[1], down[2], (0.3, 0.55), 1.02, BRONZE)
    for s in (1, -1):                                            # greaves
        x = s * 1.95
        c.hull([(x + u, y, z) for u, y, z in ((-0.75, 3.75, 0.75), (0.75, 3.75, 0.75), (0, 4.15, 1.2), (-0.62, 1.2, 0.3), (0.62, 1.2, 0.3), (0, 1.0, 0.85), (0, 3.2, 1.55), (-0.8, 3.0, 0.2), (0.8, 3.0, 0.2))], mat=DARK, tone=0.5, bevel=0.06)
    return (0.0, 13.05, 0.75), 12


def water(c):
    """The Warden of Water: an old sea-king in a heavy robe, tipping a jar that never runs dry."""
    f = Flesh()
    torso(f, 0.98)
    up, down = ((-2.9, 11.0, -0.2), (-4.7, 12.9, 0.4), (-4.25, 15.2, 0.15)), ((2.9, 10.9, -0.1), (4.75, 9.2, -0.2), (3.75, 8.1, 1.6))
    arm(f, *up)
    arm(f, *down, bulk=0.96)
    hand_up(f, -4.25, 15.9, 0.1, -1)
    f.points([(3.45 + x, 8.0 + y, 2.15 + z) for x in (-0.75, 0.75) for y in (-0.35, 0.3) for z in (-0.6, 0.8)])
    for i in range(4):                                           # fingers up the jar's side
        f.chain((2.95 + 0.36 * i, 8.0, 2.7, 0.25), (2.8 + 0.4 * i, 8.35, 3.25, 0.23), (2.8 + 0.4 * i, 8.85, 3.4, 0.2))
    f.chain((0, 11.2, -0.1, 1.05), (0, 12.4, 0.3, 0.9))
    sculpt(c, f, 0.13, 3900)
    # Robe: falls in long folds that sweep round like a current.
    robe(c, [(0.0, 3.95, 2.35, 0.1), (0.9, 3.7, 2.2, 0.05), (2.2, 3.25, 1.95, 0.0), (3.6, 2.85, 1.75, 0.0), (5.0, 2.45, 1.6, 0.0), (6.6, 2.25, 1.5, 0.0)], 10, 0.13, tone=0.42, cols=96, twist=0.9)
    robe(c, [(2.6, 3.35, 2.1, 0.0), (3.4, 3.05, 1.95, 0.0), (4.7, 2.65, 1.75, 0.0), (6.4, 2.3, 1.6, 0.0)], 8, 0.10, tone=0.60, cols=80, twist=-1.2, seed=1.3)
    # A wave-edged mantle over the raised shoulder and across the chest.
    m = Flesh()
    m.points(m.shell((-2.6, 11.5, -0.5), (1.5, 0.9, 1.5)) + m.shell((-0.9, 10.7, 0.9), (0.9, 0.7, 0.8)))
    m.points(m.shell((-0.9, 10.7, 0.95), (1.0, 0.75, 0.75)) + m.shell((1.5, 8.6, 1.35), (0.95, 0.7, 0.55)))
    m.points(m.shell((1.5, 8.6, 1.3), (0.95, 0.7, 0.55)) + m.shell((2.3, 6.7, 0.7), (0.7, 0.8, 0.8)))
    m.points(m.shell((-2.6, 11.4, -0.7), (1.4, 0.8, 1.2)) + m.shell((-1.6, 6.8, -1.6), (1.4, 0.8, 0.5)))
    for i in range(4):
        m.chain((-2.3 + i * 0.3, 11.9 - i * 0.25, 0.7, 0.24), (-0.6 + i * 0.3, 10.9 - i * 0.35, 1.62, 0.24), (1.4 + i * 0.25, 9.0 - i * 0.35, 1.82, 0.2), (2.5, 7.3 - i * 0.2, 1.2, 0.18))
    sculpt(c, m, 0.12, 1500, tone=0.66)
    belt(c, 2.35, 1.6)
    bands(c, up[1], up[2], (0.32, 0.52, 0.72), 1.0, BRONZE)
    bands(c, down[1], down[2], (0.35, 0.6), 0.97, BRONZE)
    # The jar on his palm: belly, neck and lip, tipped towards the arena.
    tip = Matrix.Translation(Vector((3.25, 9.3, 1.35))) @ Matrix.Rotation(math.radians(22), 4, "Y") @ Matrix.Rotation(math.radians(98), 4, "X")
    prev = None
    for y, r, mat in ((-0.35, 0.55, BRONZE), (0.35, 1.2, DARK), (1.25, 1.35, DARK), (2.0, 0.85, DARK), (2.3, 0.6, BRONZE), (2.6, 0.86, BRONZE)):
        ringp = [(r * math.cos(math.tau * i / 10), y, r * math.sin(math.tau * i / 10)) for i in range(10)]
        if prev is not None:
            c.hull(prev + ringp, mat=mat, tone=0.55, bevel=0.04, move=lambda p: tip @ p)
        prev = ringp
    c.hull([(r * math.cos(math.tau * i / 10), y, r * math.sin(math.tau * i / 10)) for i in range(10) for r, y in ((0.7, 2.45), (0.66, 2.66))], mat=DARK, tone=0.0, bevel=0.0, move=lambda p: tip @ p)
    return (0.0, 13.0, 0.75), 13


def earth(c):
    """The Warden of Earth: squat and broad, the mountain resting straight on his shoulders."""
    f = Flesh()
    torso(f, 1.24)
    leg(f, (1.7, 5.4, 0), (2.75, 3.3, 1.05), (2.6, 0.9, -0.2), 0.16, 1.2)
    leg(f, (-1.7, 5.4, 0), (-2.75, 3.3, 1.05), (-2.6, 0.9, -0.2), -0.16, 1.2)
    arms = [((s * 3.6, 10.7, 0.0), (s * 5.6, 11.3, 1.3), (s * 4.75, 13.45, 1.1)) for s in (1, -1)]
    for a in arms:
        arm(f, *a, bulk=1.2)
    for s in (1, -1):                                            # fingers over the block's front edge
        f.points([(s * 4.65 + x, 13.75 + y, 1.05 + z) for x in (-0.95, 0.95) for y in (-0.5, 0.45) for z in (-0.7, 0.95)])
        for i in range(4):
            x = s * 4.65 + (i - 1.5) * 0.52
            f.chain((x, 14.0, 1.75, 0.29), (x, 14.75, 2.22, 0.28), (x, 15.3, 2.05, 0.24))
    f.chain((0, 10.9, 0.2, 1.35), (0, 11.4, 0.9, 1.15))
    sculpt(c, f, 0.14, 4700, tone=0.46)
    robe(c, [(2.9, 3.35, 2.25, 0.1), (4.2, 3.1, 2.0, 0.05), (6.0, 2.75, 1.75, 0)], 9, 0.06, tone=0.32)
    # Slabs of rock for armour.
    for i in range(9):
        a = math.pi * (i / 8)
        ca, sa = math.cos(a), math.sin(a)
        c.hull([(ca * (r + o) - sa * u, y, sa * (r * 0.68 + o) + ca * u) for r, y, u in ((2.7, 6.0, -0.5), (2.7, 6.0, 0.5), (3.35, 3.4 + 0.5 * (i % 2), -0.56), (3.3, 3.1 + 0.6 * (i % 3), 0.5)) for o in (0.05, 0.5)], mat=DARK, tone=0.42 + 0.08 * (i % 3), bevel=0.12)
    belt(c, 2.85, 1.85, tall=1.1)
    for s in (1, -1):
        for i, (x, y, w) in enumerate(((3.1, 12.45, 1.55), (4.35, 12.35, 1.5), (3.9, 9.3, 1.25))):
            c.hull([(s * x + dx * w, y + dy, 0.25 + dz * w) for dx, dy, dz in ((-1, -0.35, -0.9), (0.95, -0.6, -0.8), (0.9, -0.7, 0.75), (-0.9, -0.3, 0.85), (-0.7, 0.55, -0.6), (0.55, 0.3, -0.6), (0.6, 0.25, 0.5), (-0.6, 0.6, 0.5))], mat=DARK, tone=0.44 + 0.07 * i, bevel=0.14)
        x = s * 2.7
        c.hull([(x + u, y, z) for u, y, z in ((-1.0, 3.9, 1.1), (1.0, 3.9, 1.1), (0, 4.6, 1.6), (-0.85, 1.3, 0.4), (0.85, 1.3, 0.4), (0, 1.1, 1.1), (0, 3.3, 2.3), (-1.05, 3.0, 0.4), (1.05, 3.0, 0.4))], mat=DARK, tone=0.5, bevel=0.12)
    for a in arms:
        bands(c, a[1], a[2], (0.42, 0.62), 1.2, BRONZE)
    # The load: three beds of roof stone on his neck and hands.
    for y0, y1, w, d0, d1, tone in ((14.05, 15.2, 5.9, -2.6, 1.75, 0.5), (15.2, 16.7, 5.2, -2.4, 1.35, 0.58), (16.7, 19.2, 4.6, -2.2, 1.0, 0.46)):
        cuts = [-w, -w * 0.38, w * 0.3, w]
        for a, b in zip(cuts, cuts[1:]):
            c.hull([(x, y, z + c.rng.uniform(-0.1, 0.1)) for x in (a + 0.03, b - 0.03) for y in (y0, y1 - 0.03) for z in (d0, d1)], mat=DARK, tone=tone, bevel=0.16)
    return (0.0, 11.85, 1.55), 17


def air(c):
    """The Warden of Air: a hooded monk, light under the load, great feathered wings spread behind."""
    f = Flesh()
    torso(f, 0.86)
    arms = [((s * 2.55, 11.0, -0.2), (s * 3.95, 13.2, 0.55), (s * 3.75, 15.3, 0.2)) for s in (1, -1)]
    for a in arms:
        arm(f, *a, bulk=0.86)
    for s in (1, -1):
        hand_up(f, s * 3.75, 15.9, 0.1, s, 0.12)
    f.chain((0, 11.2, -0.1, 0.95), (0, 12.4, 0.3, 0.8))
    sculpt(c, f, 0.12, 3900, tone=0.54)
    # Robe blown to one side.
    robe(c, [(0.0, 3.7, 2.2, 0.15), (0.7, 3.35, 2.05, 0.1), (2.0, 2.75, 1.8, 0.0), (3.6, 2.3, 1.55, 0.0), (5.2, 2.0, 1.4, 0.0), (6.6, 1.95, 1.35, 0.0)], 12, 0.12, tone=0.52, cols=96, twist=1.8, seed=0.7)
    m = Flesh()                                                  # stole: crossed over the chest, two ends falling
    for s in (1, -1):
        m.points(m.shell((s * 1.9, 11.35, 0.4), (0.8, 0.4, 0.7)) + m.shell((s * 0.35, 9.4, 1.55), (0.7, 0.5, 0.3)))
        m.points(m.shell((s * 0.35, 9.4, 1.5), (0.7, 0.5, 0.3)) + m.shell((-s * 0.85, 6.6, 1.35), (0.55, 0.6, 0.3)))
        fall = ((s * 0.75, 5.9, 1.62), (s * 0.95, 4.2, 1.98), (s * 0.85, 2.5, 2.3), (s * 1.35, 0.9, 2.75))
        for a, b in zip(fall, fall[1:]):
            m.points([(q[0] + u, q[1], q[2] + d) for q in (a, b) for u in (-0.62, 0.62) for d in (-0.3, 0.14)])
    sculpt(c, m, 0.11, 1500, tone=0.70)
    belt(c, 2.05, 1.42, tall=0.7)
    for a in arms:
        bands(c, a[1], a[2], (0.4, 0.62), 0.87, BRONZE)
    # Wings: three rows of long carved feathers from the shoulder blades; the left one has lost its tip.
    for s in (1, -1):
        c.limb((s * 1.4, 10.6, -1.5), (s * 5.2, 13.4, -1.9), 0.62, 0.45, sides=7, tone=0.6)
        c.limb((s * 5.2, 13.4, -1.9), (s * 7.2, 12.6, -2.0), 0.5, 0.3, sides=7, tone=0.6)
        for row, (n, long, w, dz, tone) in enumerate(((11, 6.4, 0.62, -0.25, 0.42), (9, 4.0, 0.58, 0.0, 0.56), (7, 2.2, 0.52, 0.22, 0.70))):
            for i in range(n):
                t = i / (n - 1)
                if s < 0 and row == 0 and t > 0.78:
                    continue
                root = np.array([1.7 + 5.3 * t, 10.9 + 2.5 * math.sin(t * 2.3) - 0.2 * row, -1.85 + dz])
                a = math.radians(-88 + 78 * t ** 1.25)
                d = np.array([math.cos(a), math.sin(a), 0.0])
                n2 = np.array([-d[1], d[0], 0.0])
                reach = long * (0.72 + 0.34 * math.sin(math.pi * (0.25 + 0.6 * t)))
                pts = []
                for u, half, lift in ((0.0, 0.55, 0.0), (0.55, 1.0, 0.04), (0.85, 0.8, 0.0), (1.0, 0.12, -0.05)):
                    p = root + d * reach * u
                    pts += [tuple(p + n2 * w * half + np.array([0, 0, lift - 0.07])), tuple(p - n2 * w * half + np.array([0, 0, lift - 0.07])), tuple(p + np.array([0, 0, lift + 0.16]))]
                c.hull([(x * s, y, z) for x, y, z in pts], tone=tone + 0.05 * (i % 2), bevel=0.0)
    return (0.0, 13.0, 0.7), 11


POSES = {"Fire": fire, "Water": water, "Earth": earth, "Air": air}


def shade(parts, reach=3.2):
    """Dark in the hollows: vertex colour alpha = how much of the open air within `reach` metres each corner sees."""
    from mathutils.bvhtree import BVHTree
    verts, faces = [], []
    for mat, bm, _ in parts:
        bm.verts.ensure_lookup_table()
        start = len(verts)
        bm.verts.index_update()
        verts += [v.co.copy() for v in bm.verts]
        faces += [[start + v.index for v in f.verts] for f in bm.faces]
    tree = BVHTree.FromPolygons(verts, faces)
    rng = np.random.default_rng(4)
    ways = rng.normal(size=(20, 3))
    ways = [Vector(w / np.linalg.norm(w)) for w in ways]
    for _, bm, colour in parts:
        layer = bm.loops.layers.float_color.new("Shade")
        bm.normal_update()
        open_at = {}
        for v in bm.verts:
            n = v.normal
            seen = total = 0.0
            for w in ways:
                facing = w.dot(n)
                if facing < 0:
                    w, facing = -w, -facing
                total += facing
                if tree.ray_cast(v.co + n * 0.05 + w * 0.03, w, reach)[0] is None:
                    seen += facing
            open_at[v] = 1.0 - seen / max(total, 1e-6)
        for f in bm.faces:
            for loop in f.loops:
                hollow = open_at[loop.vert]
                loop[layer] = (colour[0], colour[1], colour[2], 1.0 - max(0.0, hollow - 0.1) / 0.9)


def head(c, element, centre, bow):
    """A calm, heavy face tipped down towards the fighters."""
    turn = Matrix.Translation(Vector(centre)) @ Matrix.Rotation(math.radians(bow), 4, "X")
    whole = Flesh()                                              # everything of bare stone is carved from one block

    def at(q):
        return turn @ q

    def h(points, mirror=False, mat=STONE, **options):
        if mat != STONE:
            c.hull(points, move=at, mirror=mirror, mat=mat, **options)
            return
        for side in ((1, -1) if mirror else (1,)):
            whole.points([at(Vector((x * side, y, z))) for x, y, z in points])

    s2 = (1, -1)
    whole.points([at(Vector(p)) for p in whole.shell((0, 0.62, 0.95), (0.4, 0.42, 0.36))])
    # Skull and jaw: behind the face plane, so eyes sit in shadow under the brow.
    h([(x * s, y, z) for x, y, z in ((1.12, 1.5, 0.75), (1.3, 0.3, 0.6), (1.2, 0.4, -1.3), (0.9, 1.9, -1.0), (0.75, 1.95, 0.4), (1.0, -0.9, -0.9), (1.1, -0.6, 0.45)) for s in s2], tone=0.45)
    h([(x * s, y, z) for x, y, z in ((1.12, -0.35, 0.6), (0.95, -1.25, 0.75), (0.42, -1.85, 1.12), (0.42, -1.45, 1.3), (0.8, -0.6, 1.02), (0.9, -1.0, -0.4)) for s in s2], tone=0.52)
    h([(x * s, y, z) for x, y, z in ((0.95, 0.72, 0.95), (0.9, 1.45, 0.88), (0.3, 1.6, 1.0), (0.3, 0.75, 1.2)) for s in s2], tone=0.58)      # forehead
    h([(0.1, 0.42, 1.36), (0.1, 0.78, 1.38), (1.12, 0.72, 0.92), (1.12, 0.98, 0.88), (0.6, 0.5, 1.3), (0.6, 0.82, 1.24), (0.3, 0.6, 0.8), (1.1, 0.8, 0.5)], tone=0.64, mirror=True, bevel=0.04)      # brow
    h([(x * s, y, z) for x, y, z in ((0.17, 0.55, 1.3), (0.15, 0.6, 0.9), (0.22, -0.2, 1.62), (0.34, -0.42, 1.25), (0.3, -0.38, 1.0), (0.12, -0.42, 1.6)) for s in s2], tone=0.66, bevel=0.035)      # nose
    h([(0.42, -0.02, 1.12), (0.98, 0.18, 0.92), (1.14, -0.1, 0.6), (0.85, -0.62, 0.9), (0.42, -0.45, 1.15), (0.8, -0.1, 1.2)], tone=0.6, mirror=True, bevel=0.04)      # cheekbones
    h([(x * s, y, z) for x, y, z in ((0.5, -0.78, 1.16), (0.0, -0.66, 1.4), (0.0, -0.88, 1.42), (0.46, -0.9, 1.15), (0.3, -0.8, 0.8)) for s in s2], tone=0.55, bevel=0.025)      # lips
    h([(x * s, y, z) for x, y, z in ((0.4, -0.95, 1.14), (0.0, -0.95, 1.36), (0.0, -1.17, 1.34), (0.32, -1.16, 1.15), (0.2, -1.0, 0.8)) for s in s2], tone=0.6, bevel=0.025)
    h([(0.28, 0.12, 1.02), (0.28, 0.33, 1.08), (0.84, 0.2, 0.98), (0.84, 0.38, 0.98), (0.55, 0.06, 1.1), (0.55, 0.4, 1.12), (0.5, 0.2, 0.7)], tone=0.5, mirror=True, mat=GLOW, bevel=0.0)      # eyes
    h([(1.2, 0.45, 0.2), (1.2, -0.4, 0.15), (1.42, 0.6, -0.15), (1.42, -0.2, -0.1), (1.2, 0.4, -0.3), (1.2, -0.45, -0.2)], tone=0.5, mirror=True, bevel=0.04)      # ears

    if element == "Fire":
        for x, y, z, tall, lean in ((0.0, 1.55, 0.35, 2.3, 0.0), (0.48, 1.5, 0.3, 1.75, 0.35), (0.92, 1.25, 0.2, 1.3, 0.65), (0.25, 1.5, -0.5, 1.9, 0.15), (0.8, 1.2, -0.6, 1.4, 0.55), (1.15, 0.6, -0.4, 1.15, 0.8)):
            h([(x - 0.33, y - 0.5, z - 0.35), (x + 0.33, y - 0.5, z - 0.35), (x - 0.33, y - 0.5, z + 0.4), (x + 0.33, y - 0.5, z + 0.4), (x - 0.25 + lean * 0.3, y + tall * 0.4, z + 0.15),
               (x + 0.35 + lean * 0.3, y + tall * 0.35, z), (x + lean, y + tall, z - 0.45)], tone=0.42 + 0.1 * (x % 0.5), mirror=x > 0.05, bevel=0.04)
        h([(x * s, y, z) for x, y, z in ((1.22, 1.15, 0.85), (1.22, 1.5, 0.75), (0.0, 1.45, 1.2), (0.0, 1.05, 1.28), (1.3, 1.2, -0.2)) for s in s2], mat=DARK, tone=0.5)
        for x in (0.0, 0.42):
            h([(x - 0.24, -1.35, 0.95), (x + 0.24, -1.35, 0.95), (x - 0.2, -1.45, 1.35), (x + 0.2, -1.45, 1.35), (x * 0.7, -2.5 + x * 0.9, 1.3)], tone=0.42, mirror=x > 0, bevel=0.03)
    elif element == "Water":
        for i, (x, w) in enumerate(((0.0, 0.42), (0.55, 0.36), (0.98, 0.3))):            # beard in long falling waves
            drop = 4.5 - 1.1 * i
            h([(x - w, -0.95 + 0.4 * i, 1.0 - 0.3 * i), (x + w, -0.95 + 0.4 * i, 0.95 - 0.35 * i), (x, -1.2, 1.55 - 0.35 * i), (x - w * 0.8, -drop * 0.6, 1.5 - 0.2 * i), (x + w * 1.05, -drop * 0.6, 1.4 - 0.25 * i), (x + 0.12, -drop, 1.15 - 0.1 * i)], tone=0.58 - 0.08 * i, mirror=i > 0, bevel=0.05)
        for i in range(4):                                                               # hair swept back like a breaker
            h([(0.05 + 0.32 * i, 1.75 - 0.18 * i, 0.95 - 0.12 * i), (0.4 + 0.32 * i, 1.5 - 0.22 * i, 0.9 - 0.15 * i), (0.1 + 0.36 * i, 2.35 - 0.25 * i, -0.2), (0.5 + 0.36 * i, 2.0 - 0.3 * i, -0.3), (0.3 + 0.4 * i, 1.0 - 0.6 * i, -1.7), (0.6 + 0.4 * i, 0.4 - 0.6 * i, -1.6)], tone=0.4 + 0.07 * (i % 2), mirror=True, bevel=0.05)
        h([(1.12, 0.9, 0.55), (1.5, 0.7, 0.1), (1.2, 0.9, -0.6), (1.35, -1.6, 0.35), (1.7, -1.4, -0.1), (1.4, -2.3, 0.0)], tone=0.42, mirror=True)
    elif element == "Earth":
        h([(x * s, y, z) for x, y, z in ((1.36, 1.0, 1.05), (1.36, 1.0, -1.35), (1.55, 1.75, 1.15), (1.55, 1.75, -1.45)) for s in s2], mat=DARK, tone=0.45, bevel=0.08)
        for x, tall, w in ((0.0, 1.75, 0.6), (0.98, 1.1, 0.5)):                          # crown of three peaks
            for z in (0.55, -0.7):
                h([(x - w, 1.7, z - 0.6), (x + w, 1.7, z - 0.6), (x - w, 1.7, z + 0.6), (x + w, 1.7, z + 0.6), (x - 0.12, 1.75 + tall, z - 0.1), (x + 0.16, 1.7 + tall * 0.93, z + 0.12)], tone=0.6 if z > 0 else 0.4, mirror=x > 0, bevel=0.05)
        h([(x * s, y, z) for x, y, z in ((1.12, -0.55, 0.85), (0.6, -1.15, 1.35), (1.15, -2.3, 0.95), (0.72, -2.55, 1.25), (1.0, -0.6, 0.2), (0.9, -2.3, 0.4)) for s in s2], tone=0.42, bevel=0.07)
        for x in (0.0, 0.56):
            h([(x - 0.22, -1.25, 1.3), (x + 0.22, -1.25, 1.28), (x - 0.24, -2.65 + x * 0.3, 1.25), (x + 0.24, -2.65 + x * 0.3, 1.2), (x, -1.9, 1.52)], tone=0.6, mirror=x > 0, bevel=0.04)
    else:
        h([(x * s, y, z) for x, y, z in ((1.45, 0.9, 1.0), (0.75, 2.05, 1.12), (0.0, 2.45, 1.05), (1.35, 0.9, -1.4), (0.6, 2.2, -1.5), (0.0, 1.6, 0.9), (0.95, 1.2, 0.8)) for s in s2], tone=0.46, bevel=0.07)      # hood
        h([(1.2, 1.0, 1.1), (1.6, 0.9, 0.7), (1.3, -1.7, 1.0), (1.75, -1.9, 0.5), (1.3, 1.0, -0.8), (1.5, -1.9, -0.6)], tone=0.4, mirror=True, bevel=0.07)
        for i in range(4):                                                               # a wing of feathers each side
            h([(1.35, 0.75 + 0.28 * i, 0.55 - 0.1 * i), (1.42, 1.15 + 0.3 * i, 0.5 - 0.1 * i), (1.6, 0.95 + 0.3 * i, 0.2 - 0.1 * i), (2.25 + 0.12 * i, 1.6 + 0.62 * i, -0.65 - 0.12 * i), (2.0 + 0.1 * i, 1.95 + 0.62 * i, -0.75 - 0.12 * i)], tone=0.66 - 0.05 * i, mirror=True, bevel=0.03)
        h([(x * s, y, z) for x, y, z in ((0.28, 1.75, 1.18), (0.0, 2.15, 1.2), (0.0, 1.35, 1.25), (0.0, 1.75, 1.32)) for s in s2], mat=GLOW, bevel=0.02)
    sculpt(c, whole, 0.05, 3000, tone=0.6, smooth=1)


def carve(element, seed=3):
    c = Carving(seed)
    head(c, element, *POSES[element](c))
    shade(c.parts)
    return c.parts


def merge(name, parts, mat):
    """Joins (bmesh, colour) parts into one flat-shaded object; a part's own "Shade" corner colours win."""
    out = bmesh.new()
    layer = out.loops.layers.float_color.new("Col")
    for bm, colour in parts:
        own = bm.loops.layers.float_color.get("Shade")
        table = {v: out.verts.new(v.co) for v in bm.verts}
        for f in bm.faces:
            corners = [table[v] for v in f.verts]
            if out.faces.get(corners):                           # reducing a skin can leave the same face twice
                continue
            nf = out.faces.new(corners)
            for new, old in zip(nf.loops, f.loops):
                new[layer] = old[own] if own else colour
        bm.free()
    ob = k.new_object(name, out, mat)
    ob.data.color_attributes.active_color_index = 0
    return ob


def to_mesh(parts, name, matrix):
    """One object per material, placed by `matrix` (Godot frame)."""
    made = []
    swap = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))      # Godot (x, y, z) -> Blender (x, -z, y)
    for mat in (STONE, DARK, BRONZE, GLOW):
        chosen = [(bm, colour) for m, bm, colour in parts if m == mat]
        for bm, _ in chosen:
            bm.transform(swap @ matrix)
        if chosen:
            made.append(merge("%s_%s" % (name, mat[5:]), chosen, mat))
    return made


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    made = []
    for i, element in enumerate(("Fire", "Water", "Earth", "Air")):
        made += to_mesh(carve(element), "Giant_" + element, Matrix.Translation((i * 16.0, 0, 0)))
    colours = {STONE: (0.67, 0.53, 0.38, 1), DARK: (0.33, 0.37, 0.37, 1), GLOW: (0.3, 1.0, 0.6, 1), BRONZE: (0.6, 0.42, 0.2, 1)}
    for name, c in colours.items():
        k.material(name).diffuse_color = c
    print("TRIS", k.triangles(made) // 4, "each")
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    s = scene.display.shading
    s.light, s.color_type, s.show_shadows, s.show_cavity, s.show_object_outline = "STUDIO", "MATERIAL", True, True, True
    s.shadow_intensity = 0.5
    scene.render.resolution_x, scene.render.resolution_y = 2000, 1400
    out = sys.argv[sys.argv.index("--") + 1]
    shots = {"all": ((24, 3, 56), (24, 8.4, 0), 32)}
    shots.update({e.lower(): ((16 * i + 4, 4.0, 24), (16 * i, 8.6, 0), 36) for i, e in enumerate(("Fire", "Water", "Earth", "Air"))})
    for shot, (loc, target, lens) in shots.items():
        cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
        cam.data.lens = lens
        scene.collection.objects.link(cam)
        cam.location = k.to_blender(*loc)
        cam.rotation_euler = (k.to_blender(*target) - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.camera = cam
        scene.render.filepath = out.replace(".png", "_%s.png" % shot)
        bpy.ops.render.render(write_still=True)
