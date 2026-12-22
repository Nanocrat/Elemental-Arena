"""Hollow Colosseum art: the visible world over the hidden greybox (it imports the greybox's layout, so
they line up). Materials are named only; shaders and textures are assigned in Godot (ColosseumArt).

Run:
  blender -b --factory-startup --python tools/blender/hollow_colosseum/art.py -- <project_root>
Writes assets/environments/hollow_colosseum/colosseum_art.glb. Names Godot relies on:
  ART_Monolith_##, ART_Low_##, ART_Platform_##, ART_Lane_## (ride on the moving blocks), ART_Seam_<Kind>_##
  (glow before a move), ART_Brazier_## and ART_Chain_##, GIANT_<Element>_*, RIMTREE_##, ART_Rock (casts
  the roof's shadow). Vertex colour: r = tone, g = random, b = grime.
"""

import importlib.util
import json
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector, noise

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("colosseum_layout", os.path.join(HERE, "greybox.py"))
g = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(g)
sys.path.insert(0, HERE)
import giants  # noqa: E402
import kit as k  # noqa: E402  (tools/blender/verdant_valley/kit.py, found through giants.py)

SAND, SLATE, FLOOR, ROCK, BRONZE, GLOW, SEAM, CLOTH, COAL = ("Colo_Sandstone", "Colo_Slate", "Colo_Floor", "Colo_Rock",
                                                            "Colo_Bronze", "Colo_Glow", "Colo_Seam", "Colo_Cloth", "Colo_Coal")
SWAP = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))          # Godot (x, y, z) -> Blender
TAN = math.tan(math.radians(22.5))
SEAM_W = 0.22
rng = np.random.default_rng(8)


class Bag:
    """Pieces for one object: (material, bmesh in Blender space, colour)."""

    def __init__(self):
        self.parts = []

    def add(self, mat, bm, tone=0.5, grime=0.0):
        self.parts.append((mat, bm, (min(1.0, max(0.0, tone + rng.uniform(-0.09, 0.09))), rng.random(), grime, 1.0)))

    def block(self, mat, centre, size, yaw=0.0, tone=0.5, bevel=0.05, jitter=0.008, tilt=0.0, grime=0.0):
        self.add(mat, k.chunk(centre, size, yaw, rng, bevel=bevel, jitter=jitter, tilt=tilt), tone, grime)

    def hull(self, mat, points, tone=0.5, bevel=0.04, grime=0.0):
        c = giants.Carving(int(rng.integers(1 << 30)))
        c.hull(points, bevel=bevel)
        bm = c.parts[0][1]
        bm.transform(SWAP)
        self.add(mat, bm, tone, grime)

    def emit(self, name):
        by_mat = {}
        for mat, bm, colour in self.parts:
            by_mat.setdefault(mat, []).append((bm, colour))
        made = [k.merge(name + m, [b for b, _ in v], m, [c for _, c in v]) for m, v in by_mat.items()]
        return k.join(made, name)


# ------------------------------------------------------------------ flat polygons (Godot xz, convex)

def area(p):
    return 0.5 * sum(p[i][0] * p[(i + 1) % len(p)][1] - p[(i + 1) % len(p)][0] * p[i][1] for i in range(len(p)))


def ccw(p):
    return list(p) if area(p) > 0 else list(p)[::-1]


def clip(p, a, b, keep_left=True):
    """The part of convex polygon p left (or right) of the line a -> b."""
    s = 1.0 if keep_left else -1.0
    side = [s * ((b[0] - a[0]) * (q[1] - a[1]) - (b[1] - a[1]) * (q[0] - a[0])) for q in p]
    out = []
    for i in range(len(p)):
        j = (i + 1) % len(p)
        if side[i] >= 0:
            out.append(p[i])
        if side[i] * side[j] < 0:
            t = side[i] / (side[i] - side[j])
            out.append((p[i][0] + (p[j][0] - p[i][0]) * t, p[i][1] + (p[j][1] - p[i][1]) * t))
    return out


def inside(p, frame):
    frame = ccw(frame)
    for i in range(len(frame)):
        p = clip(p, frame[i], frame[(i + 1) % len(frame)])
        if len(p) < 3:
            return []
    return p


def subtract(p, hole):
    """Convex pieces of p outside the convex hole."""
    if len(inside(p, hole)) < 3:                                 # untouched stones stay whole
        return [p]
    hole, out = ccw(hole), []
    for i in range(len(hole)):
        a, b = hole[i], hole[(i + 1) % len(hole)]
        rest = clip(p, a, b, False)
        if len(rest) > 2 and abs(area(rest)) > 0.02:
            out.append(rest)
        p = clip(p, a, b)
        if len(p) < 3:
            break
    return out


def shrink(p, d):
    p, n, lines, out = ccw(p), len(p), [], []
    for i in range(n):
        (ax, az), (bx, bz) = p[i], p[(i + 1) % n]
        length = math.hypot(bx - ax, bz - az)
        if length < 1e-4:
            continue
        nx, nz = -(bz - az) / length, (bx - ax) / length
        lines.append(((ax + nx * d, az + nz * d), (bx + nx * d, bz + nz * d)))
    q = list(p)
    for a, b in lines:
        q = clip(q, a, b)
        if len(q) < 3:
            return []
    return q


def rect(cx, cz, sx, sz, grow=0.0):
    x, z = sx / 2 + grow, sz / 2 + grow
    return [(cx - x, cz - z), (cx + x, cz - z), (cx + x, cz + z), (cx - x, cz + z)]


def slab(bag, mat, p, y, tone, gap=0.022, bevel=0.035, deep=0.09):
    """One paving stone with a worn edge; its top is exactly at y, so it matches the collision."""
    outer, top = shrink(p, gap), shrink(p, gap + bevel)
    if len(top) < 3 or abs(area(top)) < 0.05:
        return
    bm = bmesh.new()
    pts = [(x, h, z) for poly, h in ((outer, y - deep), (outer, y - bevel * 0.7), (top, y)) for x, z in poly]
    for q in pts:
        bm.verts.new(k.to_blender(*q))
    bmesh.ops.convex_hull(bm, input=bm.verts)
    bmesh.ops.dissolve_limit(bm, angle_limit=0.01, verts=bm.verts, edges=bm.edges)
    low = [f for f in bm.faces if f.normal.z < -0.9]
    bmesh.ops.delete(bm, geom=low, context="FACES")
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if sum(f.normal.z for f in bm.faces) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bag.add(mat, bm, tone)


def movers():
    """kind -> list of (centre x, centre z, size x, size z, height)."""
    b = g.base
    return {"Monolith": [(x, z, b.MONOLITH_SIZE[0], b.MONOLITH_SIZE[2], b.MONOLITH_SIZE[1]) for x, z in b.MONOLITHS],
            "Low": [(x, z, b.LOW_WALL_SIZE[0], b.LOW_WALL_SIZE[2], b.LOW_WALL_SIZE[1]) for x, z in b.LOW_WALLS],
            "Platform": [(x, z, g.PLATFORM_SIZE, g.PLATFORM_SIZE, g.PLATFORM_H) for x, z in g.PLATFORMS],
            "Lane": [(x, z, g.LANE_SIZE[0], g.LANE_SIZE[1], g.LANE_H) for x, z in g.LANES]}


def yaw_of(face):
    _, _, t = g.base.face_frame(face, 1.0)
    return math.atan2(t[1], t[0])


def split(a, b, lo, hi):
    """Cuts a..b into pieces of lo..hi metres."""
    count = max(1, round((b - a) / rng.uniform(lo, hi)))
    cuts = np.linspace(a, b, count + 1)
    cuts[1:-1] += rng.uniform(-0.16, 0.16, count - 1) * (b - a) / count
    return list(zip(cuts, cuts[1:]))


def face_block(bag, mat, face, front, u0, u1, y0, y1, depth, gap=0.02, **options):
    """A block on octagon face `face` whose front stands at apothem `front`, facing the middle."""
    x, z = g.on_face(face, front, (u0 + u1) / 2, depth / 2)
    bag.block(mat, (x, (y0 + y1) / 2, z), (u1 - u0 - gap, y1 - y0 - gap, depth), yaw_of(face), **options)


def face_hull(bag, mat, face, points, **options):
    """Hull from (u along the face, height, apothem) points."""
    out = []
    for u, y, a in points:
        x, z = g.on_face(face, a, u, 0.0)
        out.append((x, y, z))
    bag.hull(mat, out, **options)


# ------------------------------------------------------------------ floor and terrace

def build_floor():
    bag = Bag()
    holes = [rect(x, z, sx, sz, SEAM_W) for rows in movers().values() for x, z, sx, sz, _ in rows]
    for face in (1, 5):
        holes.append([g.on_face(face, 22.0, u, v) for u, v in ((-5, 0.5), (5, 0.5), (5, -7), (-5, -7))])
    for face in (0, 2, 4, 6):
        holes.append([g.on_face(face, 22.0, u, v) for u, v in ((-4.5, 0.5), (4.5, 0.5), (4.5, -4), (-4.5, -4))])
    half = 6.9                                                    # the ring sits in a square of its own, cut to fit it
    square = rect(0, 0, half * 2, half * 2)

    def lay(p, mat, tone, cuts):
        pieces = [p]
        for hole in cuts:
            pieces = [q for piece in pieces for q in subtract(piece, hole)]
        for piece in pieces:
            slab(bag, mat, piece, 0.0, tone)

    # The field: broad flagstones in running bond.
    z = -22.0
    while z < 22.0:
        deep = rng.uniform(1.7, 2.3)
        x = -22.0 - rng.uniform(0, 2)
        while x < 22.0:
            w = rng.uniform(2.1, 3.7)
            p = inside([(x, z), (x + w, z), (x + w, z + deep), (x, z + deep)], g.octagon(20.7))
            if p:
                lay(p, FLOOR, rng.uniform(0.4, 0.6), holes + [square])
            x += w
        z += deep
    # A dark kerb round the edge frames the fighting floor.
    for face in range(8):
        for u0, u1 in split(-9.2, 9.2, 2.2, 3.0):
            p = inside([g.on_face(face, 20.7, u0, 0.0), g.on_face(face, 20.7, u1, 0.0), g.on_face(face, 22.0, u1, 0.0), g.on_face(face, 22.0, u0, 0.0)],
                       [(0, 0), g.octagon(23)[face], g.octagon(23)[(face + 1) % 8]])
            if p:
                lay(p, SLATE, 0.56, holes)
    # The centre: a slate ring (King of the Hill's circle) round a star of eight wedges.
    def at(r, i, n):
        return (r * math.cos(math.tau * i / n), r * math.sin(math.tau * i / n))
    for i in range(16):
        lay([at(4.05, i, 16), at(5.3, i, 16), at(5.3, i + 1, 16), at(4.05, i + 1, 16)], SLATE, 0.62, holes)
        wide = [at(4.05, i, 16), at(4.05, i + 1, 16), at(1.25, i + 1, 16), at(1.25, i, 16)]
        slab(bag, FLOOR, wide, 0.0, 0.72 if i % 2 else 0.42)
    slab(bag, SLATE, [at(1.25, i, 16) for i in range(16)], 0.0, 0.6)
    for quarter in range(4):
        c, d = math.cos(math.pi / 2 * quarter), math.sin(math.pi / 2 * quarter)
        for (a0, a1), rim in (((-2, 0), [(half, 0), (half, -half)]), ((0, 2), [(half, half), (half, 0)])):
            p = [at(5.3, i, 16) for i in range(a0, a1 + 1)] + rim
            # The arc side is hollow, so each stone is cut in two convex halves at the arc's middle.
            mid, corner = p[1], (half, math.copysign(half, a0 + a1))
            near = [p[0], mid, corner] if a0 < 0 else [mid, p[2], corner]
            far = [mid, p[2], (half, 0), corner] if a0 < 0 else [p[0], mid, corner, (half, 0)]
            for piece in (near, far):
                lay(ccw([(x * c - z * d, x * d + z * c) for x, z in piece]), FLOOR, rng.uniform(0.42, 0.6), holes)
    # Dark bed under the joints.
    bed = bmesh.new()
    bed.faces.new([bed.verts.new(k.to_blender(x, -0.085, z)) for x, z in g.octagon(22.0)][::-1])
    bmesh.ops.recalc_face_normals(bed, faces=bed.faces)
    if list(bed.faces)[0].normal.z < 0:
        bmesh.ops.reverse_faces(bed, faces=bed.faces)
    # ... but not over the sunk blocks: they lie just under the floor, above this bed.
    bag.add(SLATE, bed, 0.12, 0.8)
    for face in range(8):
        half0, half1 = 22.65 * TAN, 29.5 * TAN
        wedge = [(0, 0), g.octagon(40)[face], g.octagon(40)[(face + 1) % 8]]
        for row in range(3):
            a0, a1 = 22.65 + row * 2.29, 22.65 + (row + 1) * 2.29
            for u0, u1 in split(-half1, half1, 2.4, 3.8):
                p = inside([g.on_face(face, a0, u0, 0), g.on_face(face, a0, u1, 0), g.on_face(face, a1, u1, 0), g.on_face(face, a1, u0, 0)], wedge)
                if p:
                    slab(bag, SAND, p, g.TERRACE_Y, rng.uniform(0.38, 0.6))
    for face in (1, 5):                                          # the landing where the gate stairs arrive
        for u0, u1 in split(-4.62, 4.62, 2.0, 3.0):
            slab(bag, SAND, [g.on_face(face, 22.0, u0, 0), g.on_face(face, 22.0, u1, 0), g.on_face(face, 22.65, u1, 0), g.on_face(face, 22.65, u0, 0)], g.TERRACE_Y, 0.5)
    # Dark backing behind every joint: under the terrace, behind its front and behind the back wall.
    def band(a0, y0, a1, y1):
        bm = bmesh.new()
        low, high = ([bm.verts.new(k.to_blender(x, y, z)) for x, z in g.octagon(a)] for a, y in ((a0, y0), (a1, y1)))
        for i in range(8):
            bm.faces.new((low[i], low[(i + 1) % 8], high[(i + 1) % 8], high[i]))
        bm.normal_update()
        f = list(bm.faces)[0]
        inward = -f.calc_center_median()
        if (f.normal.z if y0 == y1 else f.normal.x * inward.x + f.normal.y * inward.y) < 0:
            bmesh.ops.reverse_faces(bm, faces=bm.faces)
        bag.add(SLATE, bm, 0.15, 0.8)
    band(22.2, g.TERRACE_Y - 0.085, 31.4, g.TERRACE_Y - 0.085)
    band(22.35, -0.1, 22.35, g.TERRACE_Y - 0.06)
    end = 31.1 * TAN
    for face in range(8):                                        # the back wall's, open where the giants stand
        for u0, u1 in ([(-end, end)] if face % 2 else [(-end, -5.0), (5.0, end)]):
            face_block(bag, SLATE, face, 31.1, u0, u1, 2.3, 8.0, 0.1, gap=0.0, bevel=0.0, jitter=0.0, tone=0.15, grime=0.8)
    return bag.emit("ART_Floor")


def build_seams():
    made = []
    for kind, rows in movers().items():
        for i, (x, z, sx, sz, _) in enumerate(rows, start=1):
            inner, outer = rect(x, z, sx, sz, 0.005), rect(x, z, sx, sz, SEAM_W + 0.02)
            bm = bmesh.new()
            a = [bm.verts.new(k.to_blender(px, -0.02, pz)) for px, pz in inner]
            b = [bm.verts.new(k.to_blender(px, -0.02, pz)) for px, pz in outer]
            for j in range(4):
                bm.faces.new((a[j], a[(j + 1) % 4], b[(j + 1) % 4], b[j]))
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            if list(bm.faces)[0].normal.z < 0:
                bmesh.ops.reverse_faces(bm, faces=bm.faces)
            made.append(k.new_object("ART_Seam_%s_%02d" % (kind, i), bm, SEAM))
    return made


# ------------------------------------------------------------------ walls, stairs, rails, gates

def rail(bag, ob):
    """Dresses a greybox rail (four base points, sloped or level top) as blocks under a slate cap."""
    v = [(p.co.x, p.co.z, -p.co.y) for p in ob.data.vertices]
    base, top = v[:4], v[4:]
    if math.dist((base[0][0], base[0][2]), (base[1][0], base[1][2])) < math.dist((base[1][0], base[1][2]), (base[2][0], base[2][2])):
        base, top = base[1:] + base[:1], top[1:] + top[:1]       # edge 0-1 is now a long side, 3-2 the other

    def at(t, across, y, grow=0.0):
        """Point t along, across 0..1, at height y (a function of the top there)."""
        e = grow / max(0.01, math.dist((base[0][0], base[0][2]), (base[3][0], base[3][2])))
        s = -e if across == 0 else 1 + e
        near = [base[0][i] + (base[1][i] - base[0][i]) * t for i in (0, 1, 2)]
        far = [base[3][i] + (base[2][i] - base[3][i]) * t for i in (0, 1, 2)]
        high = top[0][1] + (top[1][1] - top[0][1]) * t
        return (near[0] + (far[0] - near[0]) * s, y(high, near[1]), near[2] + (far[2] - near[2]) * s)

    length = math.dist((base[0][0], base[0][2]), (base[1][0], base[1][2]))
    for lo, hi, size, mat, tone, grow in ((lambda h, b: b, lambda h, b: h - 0.2, (1.1, 1.8), SAND, 0.5, -0.03), (lambda h, b: h - 0.22, lambda h, b: h, (1.6, 2.4), SLATE, 0.6, 0.07)):
        for u0, u1 in split(0.0, length, *size):
            t0, t1 = (u0 + 0.012) / length, (u1 - 0.012) / length
            bag.hull(mat, [at(t, s, y, grow) for t in (t0, t1) for s in (0, 1) for y in (lo, hi)], tone=tone, bevel=0.045)


def build_walls():
    bag = Bag()
    half = g.FLOOR_A * TAN
    for face in range(8):
        # Retaining wall under the terrace: two courses of big ashlar, carved chevrons, slate coping.
        for y0, y1, size in ((-0.05, 1.12, (2.2, 3.4)), (1.12, 2.2, (1.8, 2.9))):
            for u0, u1 in split(-half, half, *size):
                if face in (1, 5) and abs(u0 + u1) / 2 < 4.4:
                    continue
                face_block(bag, SAND, face, g.FLOOR_A - 0.02, u0, u1, y0, y1, 0.8, bevel=0.07, tone=rng.uniform(0.36, 0.58), grime=0.55 if y0 < 0 else 0.1)
        for u0, u1 in split(-half - 0.2, half + 0.2, 1.8, 2.6):
            if face in (1, 5) and abs(u0 + u1) / 2 < 4.6:
                continue
            face_block(bag, SLATE, face, g.FLOOR_A - 0.07, u0, u1, 2.18, 2.5, 0.75, bevel=0.05, tone=0.6)
        for i in range(int(2 * half / 0.9)):
            u = -half + 0.55 + i * 0.9
            if face in (1, 5) and abs(u) < 5.3:
                continue
            face_hull(bag, SLATE, face, [(u - 0.3, 1.74, 22.05), (u + 0.3, 1.74, 22.05), (u, 2.12, 22.05), (u - 0.24, 1.78, 21.93), (u + 0.24, 1.78, 21.93), (u, 2.05, 21.93)], tone=0.5, bevel=0.0)

    # Back wall of the terrace: plinth, piers with deep bays between them, heavy cornice.
    a, end = g.TERRACE_A, g.TERRACE_A * TAN
    bays, banners = [], []
    for face in range(8):
        open_u = 5.0 if face % 2 == 0 else 0.0                   # the giants' pedestals fill the diagonals' middle
        spans = [(-end, -open_u), (open_u, end)] if open_u else [(-end, end)]
        for lo, hi in spans:
            count = max(1, round((hi - lo) / 4.1))
            step = (hi - lo) / count
            for u0, u1 in split(lo, hi, 2.4, 3.4):
                face_block(bag, SLATE, face, a - 0.03, u0, u1, 2.45, 3.05, 1.2, bevel=0.07, tone=0.5, grime=0.4)
            for u0, u1 in split(lo, hi, 2.6, 3.8):
                face_block(bag, SAND, face, a - 0.28, u0, u1, 7.25, 7.75, 1.6, bevel=0.08, tone=0.58)
                face_block(bag, SLATE, face, a - 0.45, u0, u1, 7.75, 8.15, 2.0, bevel=0.08, tone=0.6)
            for i in range(count + 1):
                u = lo + i * step
                w = 0.62
                for y0, y1 in ((3.05, 4.5), (4.5, 5.9), (5.9, 7.25)):
                    face_block(bag, SAND, face, a, max(u - w, lo), min(u + w, hi), y0, y1, 1.0, bevel=0.08, tone=rng.uniform(0.42, 0.6))
                face_hull(bag, SLATE, face, [(u - 0.4, 6.3, a + 0.05), (u + 0.4, 6.3, a + 0.05), (u - 0.4, 6.95, a + 0.05), (u + 0.4, 6.95, a + 0.05), (u, 6.1, a + 0.05), (u, 6.3, a - 0.1), (u - 0.25, 6.85, a - 0.1), (u + 0.25, 6.85, a - 0.1)], tone=0.52, bevel=0.0)
            for i in range(count):
                u0, u1 = lo + i * step + 0.6, lo + (i + 1) * step - 0.6
                for y0, y1 in ((3.05, 4.4), (4.4, 5.8), (5.8, 7.25)):
                    for v0, v1 in split(u0, u1, 1.2, 2.0):
                        face_block(bag, SAND, face, a + 0.62, v0, v1, y0, y1, 0.5, bevel=0.06, tone=rng.uniform(0.2, 0.36), grime=0.45)
                bays.append((face, (u0 + u1) / 2, len(bays)))
            for i in range(int((hi - lo) / 0.75)):               # dentils under the cornice
                u = lo + 0.4 + i * 0.75
                face_block(bag, SAND, face, a - 0.18, u - 0.17, u + 0.17, 6.98, 7.27, 0.5, bevel=0.03, tone=0.62)
    for face, u, i in bays:
        if i % 2 == 0:
            banners.append((face, u))
        else:                                                    # mountain relief: three peaks, one behind the other
            for du, w, tall, out, tone in ((-0.62, 0.75, 1.5, 0.12, 0.42), (0.6, 0.7, 1.75, 0.12, 0.42), (0.0, 0.95, 2.45, 0.28, 0.58)):
                face_hull(bag, SAND, face, [(u + du - w, 3.5, a + 0.66), (u + du + w, 3.5, a + 0.66), (u + du, 3.5 + tall, a + 0.66), (u + du - w * 0.7, 3.55, a + 0.6 - out), (u + du + w * 0.7, 3.55, a + 0.6 - out), (u + du + 0.06, 3.5 + tall * 0.8, a + 0.6 - out)], tone=tone, bevel=0.03)

    # Gate stairs and corner ramps: worn steps over the hidden slopes.
    for face in (1, 5):
        for i in range(10):
            v0 = -7.0 + 0.7 * i
            for u0, u1 in split(-4.62, 4.62, 2.0, 3.0):
                x, z = g.on_face(face, 22.0, (u0 + u1) / 2, v0 + 0.55)
                bag.block(SAND, (x, 0.125 * i + 0.02, z), (u1 - u0 - 0.02, 0.25 * i + 0.24, 1.1), yaw_of(face), bevel=0.045, tone=rng.uniform(0.45, 0.64), grime=0.1)
    for face in (0, 2, 4, 6):
        for i in range(10):
            u0 = -4.5 + 0.9 * i
            for v0, v1 in split(-3.62, 0.0, 1.6, 2.0):
                x, z = g.on_face(face, 22.0, u0 + 0.65, (v0 + v1) / 2)
                bag.block(SAND, (x, 0.125 * i + 0.02, z), (1.3 if i < 9 else 0.9, 0.25 * i + 0.24, v1 - v0 - 0.02), yaw_of(face), bevel=0.045, tone=rng.uniform(0.45, 0.64), grime=0.1)
    for ob in [o for o in bpy.data.objects if o.name.startswith("GB_Rail")]:
        rail(bag, ob)

    # Gateways: battered pylons under one long lintel that carries a glowing peak.
    b = g.base
    for side in (-1, 1):
        z = side * b.GATE_Z
        for x in (-b.GATE_PYLON_X, b.GATE_PYLON_X):
            bag.block(SLATE, (x, 2.95, z), (2.05, 1.0, 2.05), bevel=0.12, tone=0.5, grime=0.3)
            for i, (y0, y1) in enumerate(((3.4, 5.0), (5.0, 6.7), (6.7, 8.2))):
                w = 1.78 - 0.09 * i
                bag.block(SAND, (x, (y0 + y1) / 2, z), (w, y1 - y0 - 0.02, w), bevel=0.12, tone=0.5 + 0.05 * i)
            for s in (-1, 1):                                    # inlaid panel on both faces
                bag.block(SLATE, (x, 5.85, z + s * 0.83), (0.75, 2.9, 0.12), bevel=0.04, tone=0.4)
                for y in (4.85, 5.75, 6.65):
                    bag.hull(BRONZE, [(x + dx, y + dy, z + s * dz) for dx, dy, dz in ((-0.24, 0, 0.86), (0.24, 0, 0.86), (0, 0.3, 0.86), (0, -0.3, 0.86), (0, 0, 1.0))], tone=0.6, bevel=0.0)
            bag.block(SLATE, (x, 8.4, z), (2.15, 0.4, 2.15), bevel=0.09, tone=0.6)
        for x0, x1 in ((-8.1, -2.7), (-2.7, 2.7), (2.7, 8.1)):
            bag.block(SAND, ((x0 + x1) / 2, 9.05, z), (x1 - x0 - 0.03, 0.95, 1.75), bevel=0.1, tone=0.55)
        bag.hull(SLATE, [(x, y, z + d) for x, y in ((-8.7, 9.5), (8.7, 9.5), (-8.9, 10.1), (8.9, 10.1), (-8.2, 10.1), (8.2, 10.1)) for d in (-1.1, 1.1)], tone=0.6, bevel=0.1)
        for w, tall, d, mat, tone in ((2.4, 2.1, 0.75, SAND, 0.55), (1.65, 1.35, 0.95, SLATE, 0.5), (0.85, 0.7, 1.08, GLOW, 0.5)):
            bag.hull(mat, [(sx * w, 10.05 if mat != GLOW else 10.25, z + d * s) for sx in (-1, 1) for s in (-1, 1)] + [(0, 10.05 + tall, z + d * s * 0.9) for s in (-1, 1)], tone=tone, bevel=0.05 if mat != GLOW else 0.0)
    made = [bag.emit("ART_Walls")]

    cloth = bmesh.new()
    uv = cloth.loops.layers.uv.new("UVMap")
    col = cloth.loops.layers.float_color.new("Col")
    for face, u in banners:
        shade = rng.random()
        rows = 8
        grid = []
        for i in range(rows + 1):
            t = i / rows
            line = []
            for j in range(5):
                s = j / 4 * 2 - 1
                y = 7.0 - 3.2 * t - (0.45 * (1 - abs(s)) if i == rows else 0.0)
                x, zz = g.on_face(face, a + 0.38 + 0.05 * math.sin(s * 5.0 + i * 0.5), u + s * (0.86 + 0.03 * t), 0.0)
                line.append((cloth.verts.new(k.to_blender(x, y, zz)), (j / 4, t)))
            grid.append(line)
        for i in range(rows):
            for j in range(4):
                quad = (grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j])
                f = cloth.faces.new([q[0] for q in quad])
                for loop, q in zip(f.loops, quad):
                    loop[uv].uv = (q[1][0], 1.0 - q[1][1])
                    loop[col] = (shade, rng.random(), 0.0, 1.0)
    made.append(k.new_object("ART_Banners", cloth, CLOTH, smooth=True))
    return made


def build_seats():
    """Seven steps of huge worn benches between the giants, cracked and slipping, half lost in the dark."""
    bag = Bag()
    for face in range(8):
        for row in range(7):
            front, top = 30.7 + 1.5 * row, 8.35 + 0.85 * row
            end = front * TAN
            for lo, hi in ([(-end, end)] if face % 2 else [(-end, -5.6), (5.6, end)]):
                if hi - lo < 1.0:
                    continue
                for u0, u1 in split(lo, hi, 2.6, 5.0):
                    slip = rng.random()
                    if slip < 0.05:
                        continue
                    drop = rng.uniform(0.15, 0.5) if slip > 0.88 else 0.0
                    face_block(bag, SAND, face, front, u0, u1, top - 1.5 - drop, top - drop, 1.75, bevel=0.12, jitter=0.02, tilt=0.05 if drop else 0.0,
                               tone=rng.uniform(0.3, 0.5), grime=0.15)
    return bag.emit("ART_Seats")


# ------------------------------------------------------------------ the mountain

def ring_radius(angle, apothem, round_off):
    """Octagon radius at an angle, rounded off towards a circle."""
    off = (angle + math.pi / 8) % (math.pi / 4) - math.pi / 8
    return apothem / math.cos(off) * (1 - round_off) + apothem * 1.03 * round_off


def build_rock():
    path = [(41.8, 1.0), (41.8, 5.5), (41.8, 10.0), (41.4, 12.5), (41.2, 15.0), (40.6, 17.4), (38.6, 19.4), (36.0, 21.2), (33.0, 22.6), (30.0, 23.7), (27.0, 24.4), (23.5, 25.1),
            (20.0, 25.7), (16.5, 26.4), (13.4, 27.0), (11.7, 27.6), (11.3, 29.5), (11.9, 31.5), (12.4, 33.5), (13.6, 36.0), (18.0, 37.0), (46.0, 38.0)]
    steps, foot = 80, 2
    bm = bmesh.new()
    layer = bm.loops.layers.float_color.new("Col")
    rows = []
    for i, (a, y) in enumerate(path):
        line = []
        for j in range(steps):
            ang = math.tau * (j + 0.5 * (i % 2)) / steps
            r = ring_radius(ang, a, min(1.0, max(0, i - foot) / 12))
            p = Vector((math.cos(ang) * r, y, math.sin(ang) * r))
            rough = noise.noise(p * 0.16) * 1.3 + noise.noise(p * 0.42 + Vector((9, 0, 0))) * 0.75
            bed = (math.floor(noise.noise(Vector((p.x * 0.1, p.y * 0.5, p.z * 0.1))) * 4) / 4) * 0.9
            if i < 5 + foot:
                r += 0.3 + abs(rough) * 0.5 + bed * 0.5
                p = Vector((math.cos(ang) * r, y, math.sin(ang) * r))
            else:
                p.y += abs(rough) * 0.7 + bed * 0.5 if i < 13 + foot else rough * 0.4
                if i >= 13 + foot:
                    r += rough * 0.8
                    p = Vector((math.cos(ang) * r, p.y, math.sin(ang) * r))
            line.append(bm.verts.new(k.to_blender(*p)))
        rows.append(line)
    for i in range(len(rows) - 1):
        for j in range(steps):
            a, b = rows[i][j], rows[i][(j + 1) % steps]
            c, d = rows[i + 1][j], rows[i + 1][(j + 1) % steps]
            tris = ((a, b, d), (a, d, c)) if i % 2 else ((a, b, c), (b, d, c))
            for t in tris:
                f = bm.faces.new(t)
                centre = f.calc_center_median()
                tone = 0.45 + 0.35 * noise.noise(centre * 0.23) + rng.uniform(-0.03, 0.03)
                for loop in f.loops:
                    loop[layer] = (tone, 0.1, 0.0, 1.0)      # one g: the paint runs on across facets
    bm.normal_update()
    probe = min(bm.faces, key=lambda f: (f.calc_center_median() - Vector((25, 0, 24.6))).length)
    if probe.normal.z > 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    shell = k.new_object("ART_Rock", bm, ROCK)

    bag = Bag()
    # Ribs of broken rock run from the corners of the hall up to the light, a ragged crown round its edge.
    for corner in range(8):
        ang = math.radians(22.5 + 45 * corner)
        for i in range(4, 13):
            a, y = path[i + foot]
            r = ring_radius(ang, a, min(1.0, i / 12)) - 0.2
            size = 2.9 - 0.16 * (i - 4)
            bag.block(ROCK, (math.cos(ang) * r, y + 0.7, math.sin(ang) * r), (size * rng.uniform(0.75, 1.1), size * rng.uniform(0.9, 1.3), 4.2), ang + math.pi / 2 + rng.uniform(-0.15, 0.15),
                      bevel=0.4, jitter=0.12, tilt=0.25, tone=rng.uniform(0.3, 0.6))
    for i in range(34):
        ang = math.tau * i / 34 + rng.uniform(-0.05, 0.05)
        r = 12.4 + rng.uniform(-0.6, 0.9)
        tall = rng.uniform(1.8, 4.2)
        bag.block(ROCK, (math.cos(ang) * r, 27.9 + rng.uniform(-0.8, 0.5), math.sin(ang) * r), (rng.uniform(1.6, 3.2), tall, rng.uniform(1.6, 2.6)), ang + math.pi / 2, bevel=0.35, jitter=0.16, tilt=0.3, tone=rng.uniform(0.4, 0.75))
    for i in range(46):                                          # hanging crags break up the vault
        ang, a = rng.uniform(0, math.tau), rng.uniform(15.0, 38.0)
        y = float(np.interp(-a, [-p[0] for p in path[foot:14 + foot]], [p[1] for p in path[foot:14 + foot]]))
        r = ring_radius(ang, a, 0.4)
        size = rng.uniform(1.2, 3.4)
        bag.block(ROCK, (math.cos(ang) * r, y + 0.5, math.sin(ang) * r), (size, size * rng.uniform(0.5, 1.1), size * rng.uniform(0.7, 1.1)), rng.uniform(0, 3), bevel=0.3, jitter=0.2, tilt=0.5, tone=rng.uniform(0.3, 0.6))
    for face in (1, 3, 5, 7):                                    # fallen rock behind the top benches
        for _ in range(9):
            u, size = rng.uniform(-14, 14), rng.uniform(1.4, 3.6)
            x, z = g.on_face(face, 40.6, u, 0.0)
            bag.block(ROCK, (x, 13.4 + size * 0.25, z), (size, size * 0.9, size), rng.uniform(0, 3), bevel=0.3, jitter=0.18, tilt=0.4, tone=rng.uniform(0.35, 0.6))
    crags = bag.emit("ART_Crags")

    ivy = k.Cards()
    for i in range(64):
        ang = math.tau * (i + rng.uniform(-0.3, 0.3)) / 64
        if noise.noise(Vector((math.cos(ang) * 1.6, math.sin(ang) * 1.6, 3.0))) < -0.12:
            continue
        r, long = 11.5 + rng.uniform(-0.3, 0.8), rng.uniform(3.0, 8.5)
        wide = rng.uniform(1.5, 2.4)
        facing = ang + rng.uniform(-0.5, 0.5)
        out = np.array([-math.cos(facing), 0.0, -math.sin(facing)])
        side = np.array([-math.sin(facing), 0.0, math.cos(facing)])
        top = np.array([math.cos(ang) * r, 27.6 + rng.uniform(-0.6, 1.4), math.sin(ang) * r])
        ivy.quad(top - np.array([0, long / 2, 0]), side * wide / 2, np.array([0, long / 2, 0]), out * 0.6 + np.array([0, 0.8, 0]), (0.45, rng.random(), rng.random(), 1.0), colour_top=(0.95, rng.random(), rng.random(), 1.0))
    vines = ivy.build("ART_Ivy", "Verdant_Ivy")

    roots = []
    for i in range(9):
        ang = math.tau * i / 9 + rng.uniform(-0.25, 0.25)
        p = np.array([math.cos(ang) * 11.9, 29.5, math.sin(ang) * 11.9, 0.34])
        pts = [p]
        for _ in range(6):
            p = p + np.array([rng.uniform(-0.6, 0.6) - math.cos(ang) * 0.35, -rng.uniform(0.9, 1.7), rng.uniform(-0.6, 0.6) - math.sin(ang) * 0.35, -0.05])
            pts.append(p)
        roots.append(k.tube(k.spline(pts, 3), sides=6))
    root = k.join(roots, "ART_Roots")
    root.data.materials.clear()
    root.data.materials.append(k.material("Colo_Root"))
    for i in range(9):
        ang = math.tau * (i + rng.uniform(-0.3, 0.3)) / 9
        e = bpy.data.objects.new("RIMTREE_%02d" % (i + 1), None)
        e.location = k.to_blender(math.cos(ang) * 14.6, 36.2, math.sin(ang) * 14.6)
        bpy.context.scene.collection.objects.link(e)
    return [shell, crags, vines, root]


def build_giants():
    made = []
    for face, element in g.GIANTS:
        n = g.base.face_frame(face, 1.0)[1]
        turn = math.atan2(-n[0], -n[1])                          # local +z looks at the middle
        x, z = g.on_face(face, 34.2, 0.0, 0.0)
        place = Matrix.Translation((x, 6.05, z)) @ Matrix.Rotation(turn, 4, "Y")
        made += giants.to_mesh(giants.carve(element, 3 + face), "GIANT_" + element, place)
        # The pedestal, flush with the terrace wall, and the beam stones between palms and roof.
        bag = Bag()
        for y0, y1, front, mat, tone in ((2.45, 3.2, 29.42, SLATE, 0.5), (3.2, 5.45, 29.5, SAND, 0.5), (5.45, 6.05, 29.25, SLATE, 0.6)):
            wide = 5.05 if mat == SAND else 5.25
            for u0, u1 in split(-wide, wide, 2.4, 3.4):
                face_block(bag, mat, face, front, u0, u1, y0, y1, 8.6 if y1 > 6 else 3.0, bevel=0.1, tone=tone, grime=0.3 if y0 < 3 else 0.0)
        for u in (-3.6, 3.6):
            face_hull(bag, SLATE, face, [(u - 0.9, 3.6, 29.55), (u + 0.9, 3.6, 29.55), (u - 0.9, 5.1, 29.55), (u + 0.9, 5.1, 29.55), (u - 0.7, 3.8, 29.4), (u + 0.7, 3.8, 29.4), (u - 0.7, 4.9, 29.4), (u + 0.7, 4.9, 29.4)], tone=0.45, bevel=0.03)
        face_hull(bag, SLATE, face, [(u, y, a) for u, y in ((-1.5, 4.32), (1.5, 4.32), (0, 3.35), (0, 5.3), (-0.9, 3.7), (0.9, 3.7), (-0.9, 4.95), (0.9, 4.95)) for a in (29.6, 29.36)], tone=0.42, bevel=0.03)
        for u in (-4.25, 4.25):
            face_block(bag, SLATE, face, 32.3, u - 1.9, u + 1.9, 22.42, 25.6, 3.8, bevel=0.2, jitter=0.03, tone=0.55)
        made.append(bag.emit("ART_Pedestal_" + element))
        # The element's sign in light, on the pedestal's diamond.
        sign = Bag()
        shapes = {"Fire": [[(-0.5, 3.95), (0.5, 3.95), (0.62, 4.3), (0.0, 5.0), (-0.62, 4.3)]],
                  "Water": [[(-0.8, 4.15 + d), (-0.3, 4.45 + d), (-0.3, 4.62 + d), (-0.8, 4.32 + d)] for d in (0.0, -0.35)] + [[(-0.3, 4.45 + d), (0.3, 4.1 + d), (0.3, 4.27 + d), (-0.3, 4.62 + d)] for d in (0.0, -0.35)] + [[(0.3, 4.1 + d), (0.8, 4.4 + d), (0.8, 4.57 + d), (0.3, 4.27 + d)] for d in (0.0, -0.35)],
                  "Earth": [[(-0.75, 3.95), (0.75, 3.95), (0.75, 4.2), (-0.75, 4.2)], [(-0.5, 4.32), (0.5, 4.32), (0.0, 4.95)]],
                  "Air": [[(-0.75, y), (0.35 + 0.2 * i, y), (0.6 + 0.2 * i, y + 0.16), (-0.6, y + 0.16)] for i, y in enumerate((3.95, 4.25, 4.55))]}[element]
        for shape in shapes:
            face_hull(sign, GLOW, face, [(u, y, a) for u, y in shape for a in (29.4, 29.31)], bevel=0.0)
        made.append(sign.emit("GIANT_%s_Sign" % element))
    return made


# ------------------------------------------------------------------ moving pieces and braziers

def build_movers():
    made = []
    rows = movers()
    for i, (x, z, sx, sz, h) in enumerate(rows["Monolith"], start=1):
        bag = Bag()
        lean = 1 if x > 0 else -1
        bag.hull(SLATE, [(x + px * sx / 2, y, z + pz * sz / 2) for px, pz, y in ((-1, -1, 0), (1, -1, 0), (1, 1, 0), (-1, 1, 0), (-0.98, -0.94, 2.4), (0.98, -0.96, 2.3), (0.96, 0.98, 2.5), (-0.96, 0.95, 2.2),
                 (-0.6 * lean, -0.7, 3.5), (0.7 * lean, -0.55, 3.28), (0.55 * lean, 0.6, 3.05), (-0.72 * lean, 0.55, 3.38))], tone=0.5, bevel=0.1)
        for s in (-1, 1):                                        # a carved line of light on both long faces
            for y in (0.95, 1.4, 1.85):
                w = 0.52 - 0.12 * (y - 0.95)
                bag.hull(GLOW, [(x + s * (sx / 2 - 0.05), y + dy, z + dz) for dy, dz in ((0.0, -w), (0.13, -w), (0.0, w), (0.13, w))] + [(x + s * (sx / 2 + 0.015), y + dy, z + dz) for dy, dz in ((0.02, -w + 0.05), (0.11, -w + 0.05), (0.02, w - 0.05), (0.11, w - 0.05))], bevel=0.0)
        made.append(bag.emit("ART_Monolith_%02d" % i))
    for i, (x, z, sx, sz, h) in enumerate(rows["Low"], start=1):
        bag = Bag()
        for u0, u1 in split(-sx / 2, sx / 2, 1.2, 1.9):
            bag.block(SAND, (x + (u0 + u1) / 2, (h - 0.24) / 2, z), (u1 - u0 - 0.015, h - 0.26, sz - 0.06), bevel=0.07, tone=0.52, grime=0.15)
        for u0, u1 in split(-sx / 2, sx / 2, 2.0, 2.8):
            bag.block(SLATE, (x + (u0 + u1) / 2, h - 0.13, z), (u1 - u0 - 0.01, 0.26, sz), bevel=0.06, tone=0.6)
        made.append(bag.emit("ART_Low_%02d" % i))

    def course(bag, x, z, sx, sz, y0, y1, size, mat, tone, inset=0.0):
        """One ring of blocks round a box footprint."""
        for along, cross, turn in ((sx, sz, False), (sz, sx, True)):
            for side in (-1, 1):
                for u0, u1 in split(-along / 2, along / 2, *size):
                    d = min(0.7, cross / 2)
                    c = side * (cross / 2 - d / 2 - inset)
                    px, pz = ((u0 + u1) / 2, c) if not turn else (c, (u0 + u1) / 2)
                    bag.block(mat, (x + px, (y0 + y1) / 2, z + pz), (u1 - u0 - 0.015, y1 - y0 - 0.015, d) if not turn else (d, y1 - y0 - 0.015, u1 - u0 - 0.015), bevel=0.06, tone=tone + rng.uniform(-0.08, 0.08))

    for i, (x, z, sx, sz, h) in enumerate(rows["Platform"], start=1):
        bag = Bag()
        course(bag, x, z, sx, sz, 0.0, 1.05, (1.4, 2.2), SAND, 0.42, 0.03)
        course(bag, x, z, sx, sz, 1.05, 1.95, (1.2, 1.9), SAND, 0.55, 0.03)
        course(bag, x, z, sx, sz, 1.95, 2.12, (3.0, 5.0), BRONZE, 0.55, 0.0)
        course(bag, x, z, sx, sz, 2.12, 2.42, (1.4, 2.2), SLATE, 0.6)
        for side in (-1, 1):
            for j in range(4):
                u = -sx / 2 + 0.72 + j * 1.02
                for turned in (False, True):
                    pts = [(u + du, y, d) for du, y in ((-0.32, 1.2), (0.32, 1.2), (0.0, 1.78)) for d in (sx / 2 - 0.08, sx / 2 + 0.0)]
                    bag.hull(SLATE, [(x + (p[0] if not turned else side * p[2]), p[1], z + (side * p[2] if not turned else p[0])) for p in pts], tone=0.5, bevel=0.0)
        for px in range(2):
            for pz in range(2):
                q = sx / 2
                slab(bag, FLOOR, rect(x - q / 2 + px * q, z - q / 2 + pz * q, q, q), h, 0.6, deep=0.2)
        made.append(bag.emit("ART_Platform_%02d" % i))
    for i, (x, z, sx, sz, h) in enumerate(rows["Lane"], start=1):
        bag = Bag()
        for y0, y1, size, tone in ((0.0, 1.2, (2.0, 3.0), 0.42), (1.2, 2.3, (1.6, 2.6), 0.52), (2.3, 3.0, (2.0, 3.0), 0.58)):
            for u0, u1 in split(-sz / 2, sz / 2, *size):
                bag.block(SAND, (x, (y0 + y1) / 2, z + (u0 + u1) / 2), (sx - 0.05, y1 - y0 - 0.015, u1 - u0 - 0.015), bevel=0.07, tone=tone)
        bag.block(BRONZE, (x, 3.08, z), (sx - 0.01, 0.16, sz - 0.02), bevel=0.03, tone=0.55)
        for u0, u1 in split(-sz / 2, sz / 2, 2.4, 3.4):
            bag.block(SLATE, (x, 3.33, z + (u0 + u1) / 2), (sx, 0.34, u1 - u0 - 0.01), bevel=0.07, tone=0.6)
        for side in (-1, 1):                                     # a row of shallow peaks, flush enough to run along
            for j in range(9):
                u = -sz / 2 + 0.5 + j
                bag.hull(SLATE, [(x + side * d, y, z + u + du) for du, y in ((-0.38, 2.4), (0.38, 2.4), (0.0, 2.92)) for d in (sx / 2 - 0.1, sx / 2 + 0.0)], tone=0.5, bevel=0.0)
        made.append(bag.emit("ART_Lane_%02d" % i))
    return made


def build_braziers():
    made = []
    for i, (x, z) in enumerate(g.BRAZIERS, start=1):
        y = g.BRAZIER_Y
        bag = Bag()

        def ring(r, h):
            return [(x + r * math.cos(math.tau * j / 10), y + h, z + r * math.sin(math.tau * j / 10)) for j in range(10)]

        bag.hull(BRONZE, ring(0.35, -0.45) + ring(0.95, -0.15) + ring(1.3, 0.38), tone=0.42, bevel=0.04)
        bag.hull(BRONZE, ring(1.42, 0.36) + ring(1.42, 0.55), tone=0.7, bevel=0.05)
        bag.hull(COAL, ring(1.2, 0.5) + ring(0.7, 0.72), bevel=0.0)
        bag.hull(BRONZE, [(x, y - 0.95, z)] + ring(0.3, -0.42), tone=0.6, bevel=0.0)
        for j in range(5):                                       # flame-shaped points round the rim
            a = math.tau * j / 5
            c, s = math.cos(a), math.sin(a)
            bag.hull(BRONZE, [(x + c * r - s * w, y + h, z + s * r + c * w) for r, w, h in ((1.38, -0.2, 0.5), (1.38, 0.2, 0.5), (1.5, -0.2, 0.5), (1.5, 0.2, 0.5), (1.62, 0.0, 1.0))], tone=0.62, bevel=0.0)

        def link(p, q, turned):
            """One flat chain link between two points."""
            a, b = Vector(p), Vector(q)
            axis = (b - a).normalized()
            side = axis.cross(Vector((0, 0, 1)) if turned else Vector((1, 0, 0)))
            side = side.normalized() * 0.11
            deep = axis.cross(side).normalized() * 0.035
            for s in (-1, 1):
                bag.hull(BRONZE, [tuple(e + side * s * f + deep * d) for e in (a - axis * 0.05, b + axis * 0.05) for f in (0.62, 1.0) for d in (-1, 1)], tone=0.5, bevel=0.0)
            for e in (a, b):
                bag.hull(BRONZE, [tuple(e + side * s + axis * 0.045 * t + deep * d) for s in (-1, 1) for t in (-1, 1) for d in (-1, 1)], tone=0.5, bevel=0.0)

        def chain(p, q):
            count = max(2, round(math.dist(p, q) / 0.42))
            for j in range(count):
                link([p[n] + (q[n] - p[n]) * j / count for n in range(3)], [p[n] + (q[n] - p[n]) * (j + 1) / count for n in range(3)], j % 2)

        hook = (x, y + 2.9, z)
        for j in range(3):
            a = math.tau * (j + 0.25) / 3
            chain((x + 1.3 * math.cos(a), y + 0.5, z + 1.3 * math.sin(a)), hook)
        made.append(bag.emit("ART_Brazier_%02d" % i))
        bag = Bag()
        chain(hook, (x, 26.8, z))
        made.append(bag.emit("ART_Chain_%02d" % i))
    return made


def main():
    root = sys.argv[sys.argv.index("--") + 1]
    g.build()                                                    # for the rails' shapes; removed again below
    made = [build_floor(), build_seats()] + build_seams() + build_walls() + build_rock() + build_giants() + build_movers() + build_braziers()
    for o in [o for o in bpy.data.objects if o.name.startswith("GB_")]:
        bpy.data.objects.remove(o)
    keep = made + [o for o in bpy.data.objects if o.name.startswith("RIMTREE_")]
    k.export(os.path.join(root, "assets", "environments", "hollow_colosseum", "colosseum_art.glb"), keep)
    print("ART_REPORT", json.dumps({o.name: k.triangles([o]) for o in made if k.triangles([o]) > 900}), "total", k.triangles(made), "objects", len(made))


if __name__ == "__main__":
    main()
