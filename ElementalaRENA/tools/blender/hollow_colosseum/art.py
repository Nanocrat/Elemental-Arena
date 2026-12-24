"""Hollow Colosseum art: the visible world over the hidden greybox (it imports the greybox's layout, so
they line up). Materials are named only; shaders and textures are assigned in Godot (ColosseumArt).

Run (then textures.py, which paints the floor from the floor_plan.json this writes):
  blender -b --factory-startup --python tools/blender/hollow_colosseum/art.py -- <project_root>
Writes assets/environments/hollow_colosseum/colosseum_art.glb. Names Godot relies on:
  ART_Monolith_##, ART_Low_##, ART_Platform_##, ART_Lane_## (ride on the moving blocks), ART_Seam_<Kind>_##
  (glow before a move), ART_Brazier_## and ART_Chain_##, GIANT_<Element>_*, RIMTREE_##, ART_Rock (casts
  the roof's shadow). Vertex colour: r = tone, g = random, b = grime, a = open air (dark in
  hollows). ART_Beam is the sunbeam, ART_Stream / ART_SandFall / ART_Pool the moving water and sand.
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

    def emit(self, name, shade=0.0):
        """`shade` metres > 0 also bakes the hollows (vertex colour alpha, 1 = open)."""
        by_mat = {}
        if shade:
            giants.shade(self.parts, shade)
        for mat, bm, colour in self.parts:
            by_mat.setdefault(mat, []).append((bm, colour))
        made = [giants.merge(name + m, v, m) for m, v in by_mat.items()]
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


PLAN = []                                                        # every stone of the fighting floor, for textures.py to paint


def plan(mat, p, tone):
    """Adds a stone to the painter's list; later ones lie over earlier ones."""
    PLAN.append({"slate": mat == SLATE, "tone": round(float(tone), 3), "points": [[round(float(x), 4), round(float(z), 4)] for x, z in ccw(p)]})


def flag(bag, mat, p, tone, cuts):
    """A stone of the fighting floor: flat (its joints, chips and carving are painted), top exactly at y 0."""
    plan(mat, p, tone)
    pieces = [ccw(p)]
    for hole in cuts:
        pieces = [q for piece in pieces for q in subtract(piece, hole)]
    for piece in pieces:
        if len(piece) < 3 or area(ccw(piece)) < 0.004:
            continue
        bm = bmesh.new()
        f = bm.faces.new([bm.verts.new(k.to_blender(x, 0.0, z)) for x, z in ccw(piece)])
        f.normal_update()
        if f.normal.z < 0:
            f.normal_flip()
        bag.add(FLOOR, bm, 0.5)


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

    # The field: broad flagstones in running bond.
    z = -22.0
    while z < 22.0:
        deep = rng.uniform(1.7, 2.3)
        x = -22.0 - rng.uniform(0, 2)
        while x < 22.0:
            w = rng.uniform(2.1, 3.7)
            p = inside([(x, z), (x + w, z), (x + w, z + deep), (x, z + deep)], g.octagon(20.7))
            if p:
                flag(bag, FLOOR, p, rng.uniform(0.38, 0.62), holes)
            x += w
        z += deep
    # A dark kerb round the edge frames the fighting floor.
    for face in range(8):
        for u0, u1 in split(-9.2, 9.2, 2.2, 3.0):
            p = inside([g.on_face(face, 20.7, u0, 0.0), g.on_face(face, 20.7, u1, 0.0), g.on_face(face, 22.0, u1, 0.0), g.on_face(face, 22.0, u0, 0.0)],
                       [(0, 0), g.octagon(23)[face], g.octagon(23)[(face + 1) % 8]])
            if p:
                flag(bag, SLATE, p, 0.56, holes)
    # The middle is only painted, over the field: rings of cut stones round a star of eight wedges, and a round
    # stone towards each giant. The slate ring is King of the Hill's circle.
    def at(r, i, n):
        return (r * math.cos(math.tau * i / n), r * math.sin(math.tau * i / n))
    for n, r0, r1, mat, tones, turn in ((32, 7.42, 9.12, FLOOR, (0.56, 0.44), 0.0), (24, 5.3, 7.42, FLOOR, (0.5, 0.62), 0.5), (16, 4.05, 5.3, SLATE, (0.66, 0.58), 0.0), (16, 1.25, 4.05, FLOOR, (0.4, 0.66), 0.0)):
        for i in range(n):
            plan(mat, [at(r0, i + turn, n), at(r1, i + turn, n), at(r1, i + 1 + turn, n), at(r0, i + 1 + turn, n)], tones[i % 2] + rng.uniform(-0.05, 0.05))
    plan(SLATE, [at(1.25, i, 16) for i in range(16)], 0.6)
    for sx, sz in ((1, 1), (-1, 1), (-1, -1), (1, -1)):
        plan(FLOOR, [(sx * 7.62 + math.cos(math.tau * i / 24) * 1.66, sz * 7.62 + math.sin(math.tau * i / 24) * 1.66) for i in range(24)], 0.62)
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


ELEMENTS = ("Fire", "Water", "Earth", "Air")


def giant_point(face, lx, lz):
    """World (x, z) of a point in a giant's own frame."""
    n = g.base.face_frame(face, 1.0)[1]
    x, z = g.on_face(face, 34.2, 0.0, 0.0)
    return x - lx * n[1] - lz * n[0], z + lx * n[0] - lz * n[1]


BASIN = giant_point(2, 4.2, 3.85)
_jar = giant_point(2, 4.2, 3.7)
WATER_FALL = ((_jar[0], _jar[1], 14.95, 6.7, ((BASIN[0] - _jar[0]) * 1.0, (BASIN[1] - _jar[1]) * 1.0), 0.2),)
_sand = [(g.on_face(f, a, u, 0.0), y1, y0) for f, a, u, y1, y0 in ((7, 35.4, 2.4, 21.6, 11.6), (5, 35.6, -10.6, 21.4, 10.9), (1, 36.6, 10.0, 20.6, 11.8))]
SAND_FALLS = tuple((x, z, y1, y0, (0.0, 0.0), w) for ((x, z), y1, y0), w in zip(_sand, (0.24, 0.14, 0.17)))


def relief(bag, face, u, y, a, size, element):
    """A carved sign standing proud of the wall: flame, waves, peaks or wind. Foot at height y, about 2.8 sizes tall."""
    def piece(points, out, tone, mat=SAND, bevel=0.03):
        face_hull(bag, mat, face, [(u + q * size, y + h * size, a + 0.06) for q, h in points] + [(u + (q * 0.86) * size, y + (h * 0.9 + 0.12) * size, a - out * size) for q, h in points], tone=tone, bevel=bevel * size)

    if element == "Fire":
        for s, tall, lean, out, tone in ((-0.55, 1.7, -0.15, 0.10, 0.42), (0.55, 1.9, 0.2, 0.10, 0.44), (0.0, 2.75, 0.12, 0.2, 0.6)):
            w = 0.42 if s else 0.55
            piece([(s - w * 0.6, 0.0), (s + w * 0.6, 0.0), (s - w, 0.55), (s + w, 0.6), (s + w * 0.4 + lean * 0.5, tall * 0.6), (s - w * 0.5, tall * 0.55), (s + lean, tall)], out, tone)
        piece([(-0.24, 0.12), (0.24, 0.12), (0.3, 0.5), (0.0, 1.25), (-0.3, 0.5)], 0.3, 0.7, BRONZE)
    elif element == "Water":
        crest = ((-1.0, 0.0), (-0.52, 0.36), (0.0, 0.0), (0.48, 0.36), (1.0, 0.0))
        for row in range(3):                                     # three long waves, the top one breaking
            h = 0.2 + row * 0.78
            for (q0, d0), (q1, d1) in zip(crest, crest[1:]):
                piece([(q0, h + d0), (q1, h + d1), (q1, h + d1 + 0.34), (q0, h + d0 + 0.34)], 0.12 + 0.03 * row, 0.5 + 0.07 * row + (0.08 if d1 > d0 else 0.0))
        piece([(0.3, 2.34), (0.66, 2.34), (0.86, 2.6), (0.6, 2.86), (0.32, 2.7)], 0.24, 0.72, BRONZE)
    elif element == "Earth":
        for q, w, tall, out, tone in ((-0.55, 0.55, 1.5, 0.1, 0.42), (0.55, 0.5, 1.8, 0.1, 0.44), (0.0, 0.72, 2.6, 0.2, 0.6)):
            piece([(q - w, 0.0), (q + w, 0.0), (q + 0.08, tall), (q - 0.1, tall * 0.94)], out, tone)
        piece([(-0.24, 1.75), (0.27, 1.7), (0.05, 2.68), (-0.1, 2.5)], 0.3, 0.72, BRONZE)
    else:
        for row, (q0, q1) in enumerate(((-0.95, 0.55), (-0.6, 0.95), (-0.95, 0.35), (-0.45, 0.8))):
            h = 0.25 + row * 0.62
            piece([(q0, h), (q1, h), (q1 + 0.2, h + 0.17), (q0 + 0.25, h + 0.17)], 0.12, 0.5 + 0.05 * row)
            piece([(q1, h), (q1 + 0.24, h + 0.12), (q1 + 0.2, h + 0.42), (q1 - 0.08, h + 0.46), (q1 - 0.02, h + 0.34)], 0.2, 0.62)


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
        elif i % 4 == 1:
            relief(bag, face, u, 3.35, a + 0.62, 1.28, ELEMENTS[(i // 4 + face) % 4])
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
    made = [bag.emit("ART_Walls", shade=2.2)]

    cloth = bmesh.new()
    uv = cloth.loops.layers.uv.new("UVMap")
    col = cloth.loops.layers.float_color.new("Col")

    def hang(point, wide, tall, sign, torn, rows, cols):
        """A cloth from point(s, t) -> Godot position; s -1..1 across, t 0 top .. 1 hem. Colour r = element, g random, b torn."""
        shade = rng.random()
        grid = [[(cloth.verts.new(k.to_blender(*point(j / cols * 2 - 1, i / rows))), (j / cols, i / rows)) for j in range(cols + 1)] for i in range(rows + 1)]
        for i in range(rows):
            for j in range(cols):
                quad = (grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j])
                f = cloth.faces.new([q[0] for q in quad])
                for loop, q in zip(f.loops, quad):
                    loop[uv].uv = (q[1][0], 1.0 - q[1][1])
                    loop[col] = ((sign + 0.5) / 4, shade, torn, 1.0)

    for face, u in banners:
        x, z = g.on_face(face, 20.0, u, 0.0)
        sign = 0 if x > 0 and z > 0 else 1 if z > 0 else 2 if x < 0 else 3
        tall = rng.uniform(2.9, 3.5)
        def small(s, t, face=face, u=u, tall=tall):
            x, z = g.on_face(face, a + 0.38 + 0.05 * math.sin(s * 5.0 + t * 4), u + s * (0.86 + 0.03 * t), 0.0)
            return x, 7.0 - tall * t - (0.4 * (1 - abs(s)) if t == 1.0 else 0.0), z
        hang(small, 0.9, tall, sign, rng.uniform(0.0, 0.8), 8, 4)
    # Great banners from the arcade over the benches, one pair a side, in the colours of the giants beside them.
    poles = Bag()
    for face in (1, 3, 5, 7):
        for side in (-1, 1):
            u = side * 11.4
            x, z = g.on_face(face, 30.0, u, 0.0)
            sign = 0 if x > 0 and z > 0 else 1 if z > 0 else 2 if x < 0 else 3
            tall = 6.6 if rng.random() < 0.7 else 5.2
            def great(s, t, face=face, u=u, tall=tall):
                y = 16.9 - tall * t - (0.7 * (1 - abs(s)) if t == 1.0 else 0.0)
                ap = 39.4 - 1.55 * max(0.0, 15.2 - y) * 0.55 + 0.12 * math.sin(s * 4.0 + t * 5.0)
                x, z = g.on_face(face, ap, u + s * 1.35, 0.0)
                return x, y, z
            hang(great, 1.35, tall, sign, rng.uniform(0.3, 1.0), 14, 6)
            p, q = g.on_face(face, 39.4, u - 1.7, 0.0), g.on_face(face, 39.4, u + 1.7, 0.0)
            c = giants.Carving(1)
            c.limb((p[0], 16.95, p[1]), (q[0], 16.95, q[1]), 0.11, 0.11, sides=6, tone=0.6, mat=BRONZE, bevel=0.0)
            for e in (u - 1.1, u + 1.1):
                x0, z0 = g.on_face(face, 40.6, e, 0.0)
                x1, z1 = g.on_face(face, 39.3, e, 0.0)
                c.limb((x0, 17.15, z0), (x1, 16.98, z1), 0.09, 0.09, sides=5, tone=0.5, mat=BRONZE, bevel=0.0)
            for mat, bm, colour in c.parts:
                bm.transform(SWAP)
                poles.parts.append((mat, bm, colour))
    made.append(poles.emit("ART_Poles"))
    made.append(k.new_object("ART_Banners", cloth, CLOTH, smooth=True))
    return made


def build_seats():
    """Six steps of huge worn benches, cut by stairways, with a lord's box in the west and an arcade along the top."""
    bag = Bag()
    for face in range(8):
        for row in range(6):
            front, top = 30.7 + 1.5 * row, 8.35 + 0.85 * row
            end = front * TAN
            aisles = [-7.6, 7.6] if face % 2 else []
            spans = [(-end, end)] if face % 2 else [(-end, -5.6), (5.6, end)]
            if face == 3 and row < 5:
                spans = [(-end, -3.6), (3.6, end)]               # the box stands here
            if face == 7:
                spans = [(-end, -4.6 + 0.6 * row + rng.uniform(-0.5, 0.5)), (6.2 - 0.3 * row + rng.uniform(-0.5, 0.5), end)]
            for cut in aisles:
                spans = [q for lo, hi in spans for q in (((lo, cut - 0.8), (cut + 0.8, hi)) if lo < cut < hi else ((lo, hi),))]
                for step in range(2):                            # two worn steps to a bench
                    face_block(bag, SAND, face, front + 0.75 * step, cut - 0.78, cut + 0.78, top - 1.6, top - 0.43 + 0.42 * step, 1.75 - 0.75 * step, bevel=0.08, jitter=0.012, tone=rng.uniform(0.46, 0.6), grime=0.1)
            for lo, hi in spans:
                if hi - lo < 1.0:
                    continue
                for u0, u1 in split(lo, hi, 2.2, 4.6):
                    slip = rng.random()
                    if slip < 0.05:
                        continue
                    drop, lean = (rng.uniform(0.12, 0.45), 0.06) if slip > 0.88 else (0.0, 0.0)
                    tone = rng.uniform(0.34, 0.56)
                    face_block(bag, SAND, face, front + 0.16, u0, u1, top - 1.5 - drop, top - 0.27 - drop, 1.6, bevel=0.07, jitter=0.012, tilt=lean, tone=tone - 0.1, grime=0.2)
                    if slip > 0.12:                              # the seat itself: a slab with a worn nose
                        face_block(bag, SAND, face, front, u0, u1, top - 0.29 - drop, top - drop, 1.75, bevel=0.09, jitter=0.012, tilt=lean, tone=tone + 0.08)
        # Bench ends beside the giants: carved posts under a ball of stone.
        if face % 2 == 0:
            for s in (-1, 1):
                for row in (0, 2, 4):
                    front, top = 30.7 + 1.5 * row, 8.35 + 0.85 * row
                    face_block(bag, SLATE, face, front, s * 5.62 - 0.42, s * 5.62 + 0.42, top - 0.6, top + 0.62, 0.84, bevel=0.08, tone=0.55)
                    x, z = g.on_face(face, front, s * 5.62, 0.42)
                    bag.hull(BRONZE, [(x + math.cos(math.tau * i / 8) * r, top + 0.62 + h, z + math.sin(math.tau * i / 8) * r) for i in range(8) for r, h in ((0.2, 0.0), (0.33, 0.24), (0.2, 0.5))], tone=0.6, bevel=0.0)
    build_box(bag)
    build_arcade(bag)
    return bag.emit("ART_Seats", shade=2.2)


def build_box(bag):
    """The lord's box in the west: a stepped dais, a stone throne under a canopy on four pillars."""
    f = 3
    for a, y0, y1, half in ((30.9, 7.6, 9.1, 3.5), (32.3, 7.8, 9.55, 3.3)):
        for u0, u1 in split(-half, half, 1.8, 2.6):
            face_block(bag, SLATE, f, a, u0, u1, y0, y1, 6.0, bevel=0.09, tone=0.56)
    for u in (-2.75, 2.75):
        for a in (31.9, 36.3):
            face_block(bag, SLATE, f, a - 0.55, u - 0.55, u + 0.55, 9.1, 10.0, 1.1, bevel=0.1, tone=0.5)
            for y0, y1, w in ((10.0, 12.2, 0.4), (12.2, 14.3, 0.36)):
                x, z = g.on_face(f, a, u, 0.0)
                bag.hull(SAND, [(x + math.cos(math.tau * (i + 0.5) / 8) * w * q, y, z + math.sin(math.tau * (i + 0.5) / 8) * w * q) for i in range(8) for y, q in ((y0, 1.05), (y1 - 0.02, 0.98))], tone=0.62, bevel=0.03)
            face_block(bag, BRONZE, f, a - 0.52, u - 0.52, u + 0.52, 14.3, 14.55, 1.04, bevel=0.05, tone=0.6)
    for u0, u1 in ((-3.5, 0.0), (0.0, 3.5)):
        face_block(bag, SAND, f, 31.2, u0, u1, 14.55, 15.25, 6.0, bevel=0.1, tone=0.6)
    face_hull(bag, SLATE, f, [(u, y, a) for u, y in ((-3.9, 15.25), (3.9, 15.25), (-3.9, 15.6), (3.9, 15.6), (0, 17.1)) for a in (30.9, 37.4)], tone=0.56, bevel=0.1)
    face_hull(bag, BRONZE, f, [(u * r, 16.05 + v * r, a) for u, v in ((-1, -0.35), (1, -0.35), (0, 0.65)) for r, a in ((0.95, 30.88), (0.6, 30.72))], tone=0.62, bevel=0.0)
    # Throne: broad seat, tall back in three peaks.
    face_block(bag, SAND, f, 33.6, -1.15, 1.15, 9.5, 10.55, 1.9, bevel=0.1, tone=0.66)
    for s in (-1, 1):
        face_block(bag, SLATE, f, 33.4, s * 1.35 - 0.28, s * 1.35 + 0.28, 9.5, 11.35, 2.0, bevel=0.08, tone=0.5)
    for u, w, tall in ((0.0, 0.62, 3.9), (-0.95, 0.5, 3.1), (0.95, 0.5, 3.1)):
        face_hull(bag, SLATE, f, [(u + q * w, y, a) for q, y in ((-1, 9.5), (1, 9.5), (-0.85, 9.5 + tall * 0.75), (0.85, 9.5 + tall * 0.75), (0, 9.5 + tall)) for a in (35.0, 35.6)], tone=0.56, bevel=0.06)


def build_arcade(bag):
    """Arches cut along the top of the benches: dark galleries, some fallen in, a few with a lamp still burning."""
    front, base, spring, top = 40.3, 13.4, 15.6, 17.0
    end = front * TAN
    for face in range(8):
        count = 10
        step = 2 * end / count
        fallen = {7: (4, 5, 6), 1: (8,), 4: (0, 1), 2: (9,)}.get(face, ())
        for i in range(count + 1):
            u = -end + i * step
            if i in fallen and i - 1 in fallen:
                continue
            broken = i in fallen or i - 1 in fallen
            w = 0.42
            face_block(bag, SLATE, face, front - 0.12, max(u - w - 0.1, -end), min(u + w + 0.1, end), base - 0.3, base + 0.35, 1.2, bevel=0.07, tone=0.5, grime=0.2)
            high = spring if not broken else base + rng.uniform(0.9, 1.7)
            face_block(bag, SAND, face, front, max(u - w, -end), min(u + w, end), base + 0.35, high, 1.0, bevel=0.08, tone=rng.uniform(0.44, 0.6), tilt=0.05 if broken else 0.0)
            if not broken:
                face_block(bag, SLATE, face, front - 0.14, max(u - w - 0.12, -end), min(u + w + 0.12, end), spring, spring + 0.24, 1.2, bevel=0.05, tone=0.58)
        for i in range(count):
            if i in fallen:
                continue
            u0, u1 = -end + i * step + 0.42, -end + (i + 1) * step - 0.42
            mid, half = (u0 + u1) / 2, (u1 - u0) / 2
            for q0, q1 in ((0.0, 0.2), (0.2, 0.42), (0.58, 0.8), (0.8, 1.0), (0.42, 0.58)):      # wedge stones round the arch
                key = q0 == 0.42
                pts = []
                for q in (q0 + 0.008, q1 - 0.008):
                    t = math.pi * (1 - q)
                    inner = (mid + math.cos(t) * half * 0.98, spring + 0.24 + math.sin(t) * 0.86)
                    outer = (mid + math.cos(t) * (half + 0.42), min(top + 0.1, spring + 0.24 + math.sin(t) * 1.5) if q not in (0.008, 0.992) else spring + 0.24)
                    for uu, y in (inner, outer):
                        for a in (front - (0.16 if key else 0.02), front + 0.7):
                            pts.append((uu, y - (0.12 if key and (uu, y) == inner else 0), a))
                face_hull(bag, SLATE if key else SAND, face, pts, tone=0.6 if key else rng.uniform(0.46, 0.64), bevel=0.04)
            face_block(bag, SAND, face, front + 0.05, u0 - 0.42, u1 + 0.42, spring + 1.35, top + 0.35, 0.9, bevel=0.06, tone=rng.uniform(0.42, 0.56))
            face_block(bag, SLATE, face, front - 0.3, u0 - 0.42, u1 + 0.42, top + 0.35, top + 0.72, 1.5, bevel=0.08, tone=0.55)
        for i in range(count):
            face_block(bag, SLATE, face, front + 1.55, -end + i * step, -end + (i + 1) * step, base - 0.5, top + 0.4, 0.15, gap=0.0, bevel=0.0, jitter=0.0, tone=0.12, grime=0.9)


def build_lamps():
    """Small oil lamps still burning in the galleries, on the pedestals and by the gates: warm points in the dark."""
    metal, light = Bag(), Bag()

    def lamp(x, y, z, r):
        metal.hull(BRONZE, [(x + math.cos(math.tau * i / 7) * w * r, y + h * r, z + math.sin(math.tau * i / 7) * w * r) for i in range(7) for w, h in ((0.45, 0.0), (1.0, 0.7), (0.9, 0.85))], tone=0.6, bevel=0.0)
        light.hull(GLOW, [(x + math.cos(math.tau * i / 5) * w * r, y + h * r, z + math.sin(math.tau * i / 5) * w * r) for i in range(5) for w, h in ((0.3, 0.8), (0.42, 1.25))] + [(x + 0.05 * r, y + 2.3 * r, z)], bevel=0.0)

    step = 2 * 40.3 * TAN / 10
    for face, arches in ((0, (1, 8)), (1, (2, 5)), (2, (2, 7)), (3, (1, 8)), (4, (3, 8)), (5, (3, 7)), (6, (1, 6)), (7, (1, 9))):
        for i in arches:
            x, z = g.on_face(face, 40.95, -40.3 * TAN + (i + 0.5) * step, 0.0)
            lamp(x, 13.45, z, 0.42)
    for face, _ in g.GIANTS:                                     # offerings before the giants
        for u, v, r in ((-1.9, 0.45, 0.2), (-1.35, 0.3, 0.15), (1.5, 0.35, 0.18), (2.1, 0.5, 0.13), (-2.5, 0.35, 0.13)):
            x, z = g.on_face(face, 29.35 + v, u, 0.0)
            lamp(x, 6.05, z, r)
        for u, v, size in ((-3.1, 0.75, 0.62), (-3.75, 0.55, 0.45), (2.85, 0.7, 0.5)):      # urns
            if face == 2 and u > 0:
                continue
            x, z = g.on_face(face, 29.35 + v, u, 0.0)
            prev = None
            for y, r, mat in ((0.0, 0.42, SLATE), (0.55, 0.8, SAND), (1.05, 0.72, SAND), (1.4, 0.36, SAND), (1.55, 0.52, BRONZE)):
                line = [(x + math.cos(math.tau * i / 9) * r * size, 6.05 + y * size, z + math.sin(math.tau * i / 9) * r * size) for i in range(9)]
                if prev:
                    metal.hull(mat, prev + line, tone=0.55, bevel=0.0)
                prev = line
    return [metal.emit("ART_Offerings"), light.emit("ART_Lamps")]


def build_falls():
    """Thin things that fall: the thread from Water's jar into its basin, and sand running out of the roof."""
    made = []
    for name, mat, strips in (("ART_Stream", "Colo_Water", WATER_FALL), ("ART_SandFall", "Colo_Sand", SAND_FALLS)):
        bm = bmesh.new()
        uv = bm.loops.layers.uv.new("UVMap")
        for x, z, y1, y0, throw, wide in strips:
            for turn in (0.0, math.pi / 2):
                side = Vector((math.cos(turn), math.sin(turn)))
                rows = []
                for i in range(9):
                    t = i / 8
                    y = y1 + (y0 - y1) * t
                    out = math.sqrt(t)
                    w = wide * (0.7 + 0.6 * t)
                    cx, cz = x + throw[0] * out, z + throw[1] * out
                    rows.append([(bm.verts.new(k.to_blender(cx + side.x * w * s, y, cz + side.y * w * s)), ((s + 1) / 2, y1 - y)) for s in (-1, 1)])
                for a, b in zip(rows, rows[1:]):
                    f = bm.faces.new((a[0][0], a[1][0], b[1][0], b[0][0]))
                    for loop, q in zip(f.loops, (a[0], a[1], b[1], b[0])):
                        loop[uv].uv = (q[1][0], q[1][1])
        made.append(k.new_object(name, bm, mat))
    bag = Bag()
    for x, z, y1, y0, _, wide in SAND_FALLS:                     # the heaps it has made
        for r, h in ((2.4, 0.75), (1.5, 1.2)):
            bag.hull("Colo_Dune", [(x + math.cos(math.tau * i / 9) * r * rng.uniform(0.8, 1.15), y0 - 0.25, z + math.sin(math.tau * i / 9) * r * rng.uniform(0.8, 1.15)) for i in range(9)] + [(x, y0 + h - 0.3, z)], tone=0.6, bevel=0.0)
    made.append(bag.emit("ART_Dunes"))
    # The basin on Water's pedestal.
    bag = Bag()
    x, z = BASIN

    def circle(r, y, n=10):
        return [(x + math.cos(math.tau * i / n) * r, y, z + math.sin(math.tau * i / n) * r) for i in range(n)]

    bag.hull(SLATE, circle(0.55, 6.05) + circle(0.8, 6.3), tone=0.5, bevel=0.03)
    for i in range(10):
        a = [(x + math.cos(math.tau * (i + d) / 10) * r, y, z + math.sin(math.tau * (i + d) / 10) * r) for d in (0.01, 0.99) for r, y in ((0.7, 6.25), (1.15, 6.85), (0.98, 6.85), (0.6, 6.3))]
        bag.hull(BRONZE if i % 5 == 0 else SLATE, a, tone=0.55, bevel=0.02)
    made.append(bag.emit("ART_Basin"))
    pool = bmesh.new()
    pool.faces.new([pool.verts.new(k.to_blender(*p)) for p in circle(1.03, 6.74)][::-1])
    uv = pool.loops.layers.uv.new("UVMap")
    for f in pool.faces:
        f.normal_update()
        if f.normal.z < 0:
            f.normal_flip()
        for loop in f.loops:
            loop[uv].uv = ((loop.vert.co.x - x) / 2.06 + 0.5, (-loop.vert.co.y - z) / 2.06 + 0.5)
    made.append(k.new_object("ART_Pool", pool, "Colo_Pool"))
    # The sunbeam: a unit cylinder that ColosseumArt leans with the sun.
    beam = bmesh.new()
    low, high = ([beam.verts.new(k.to_blender(math.cos(math.tau * i / 20), y, math.sin(math.tau * i / 20))) for i in range(20)] for y in (0.0, 1.0))
    for i in range(20):
        beam.faces.new((low[i], low[(i + 1) % 20], high[(i + 1) % 20], high[i]))
    beam.faces.new(low[::-1])
    beam.faces.new(high)
    bmesh.ops.recalc_face_normals(beam, faces=beam.faces)
    made.append(k.new_object("ART_Beam", beam, "Colo_Beam"))
    return made


# ------------------------------------------------------------------ the mountain

def ring_radius(angle, apothem, round_off):
    """Octagon radius at an angle, rounded off towards a circle."""
    off = (angle + math.pi / 8) % (math.pi / 4) - math.pi / 8
    return apothem / math.cos(off) * (1 - round_off) + apothem * 1.03 * round_off


def vault_y(a):
    """Underside of the roof at an apothem (the hidden collision's line)."""
    line = ((11.0, 27.0), (20.0, 25.5), (30.0, 23.5), (36.0, 21.0), (41.0, 17.0))
    return float(np.interp(a, [p[0] for p in line], [p[1] for p in line]))


def build_rock():
    """The mesa: walls, then a ceiling of rock beds that step up towards the light, each with its own ragged edge."""
    steps = 112
    # (mean radius where the bed ends, height of its underside); the first two rows are the wall behind the seats.
    beds = [(41.6, 17.2), (39.6, 18.3), (37.4, 19.6), (34.6, 21.1), (31.0, 22.4), (27.2, 23.5), (23.6, 24.4), (20.2, 25.2), (17.0, 25.9), (14.2, 26.6)]
    lip = 11.5

    def edge(i, ang, a):
        """How far out bed i ends at this angle: bays and noses that keep something of the bed below."""
        p = Vector((math.cos(ang), math.sin(ang), 0))
        wide = noise.noise(p * 1.7 + Vector((0, 0, i * 0.35))) * 1.9 + noise.noise(p * 4.5 + Vector((3, 0, i * 0.9))) * 1.1
        ragged = noise.noise(p * 13.0 + Vector((0, 7, i * 2.1))) * 0.75
        amount = 0.35 if i == 0 else min(1.0, 0.45 + 0.1 * i) if i < 8 else 0.55
        return ring_radius(ang, a, min(1.0, i / 7)) + (wide + ragged) * amount

    def lift(ang, r):
        """The roof arches higher over each giant, where the builders cut room for the load they carry."""
        off = abs((ang - math.pi / 4 + math.pi / 4) % (math.pi / 2) - math.pi / 4)
        return 2.7 * max(0.0, 1.0 - max(0.0, off - 0.10) / 0.13) * float(np.clip((r - 28.5) / 3.0, 0, 1)) * float(np.clip((41.2 - r) / 2.5, 0, 1))

    rows = []                                                    # (list of points, kind)
    def row(fn):
        rows.append([fn(j, math.tau * (j + 0.5 * (len(rows) % 2)) / steps) for j in range(steps)])

    for y in (1.0, 6.0, 11.0, 14.0):
        row(lambda j, ang, y=y: (ring_radius(ang, 41.9, 0.0) + 0.6 + abs(noise.noise(Vector((math.cos(ang) * 6, y * 0.3, math.sin(ang) * 6)))) * 1.1, y))
    for i, (a, y) in enumerate(beds):
        tall = lambda ang, i=i, y=y: y + noise.noise(Vector((math.cos(ang) * 2.4, i * 1.7, math.sin(ang) * 2.4))) * 0.55
        last = i == len(beds) - 1
        inner = beds[i + 1][0] if not last else lip
        rise = beds[i + 1][1] if not last else 28.3
        row(lambda j, ang: (edge(i, ang, a) + 0.25, tall(ang)))                                               # the foot of the bed's underside
        row(lambda j, ang: ((edge(i, ang, a) + edge(i + 1, ang, inner)) / 2, tall(ang) - 0.12 + rng.uniform(-0.12, 0.12)))
        row(lambda j, ang: (edge(i + 1, ang, inner) + 0.2, tall(ang) - 0.05))
        row(lambda j, ang: (edge(i + 1, ang, inner) - 0.12, tall(ang) + (rise - y) * 0.34))                   # its worn front, up to the next bed
        row(lambda j, ang: (edge(i + 1, ang, inner) + 0.38, tall(ang) + (rise - y) * 0.62))
    for a, y in ((12.0, 29.6), (11.8, 31.4), (12.8, 33.4), (13.8, 36.0), (18.0, 37.0), (46.0, 38.0)):
        row(lambda j, ang, a=a, y=y: (a + noise.noise(Vector((math.cos(ang) * 3, y * 0.4, math.sin(ang) * 3))) * 0.9, y))

    bm = bmesh.new()
    layer = bm.loops.layers.float_color.new("Col")
    rows = [[(r, y + (lift(math.tau * (j + 0.5 * (n % 2)) / steps, r) if 3 < n < len(rows) - 6 else 0.0)) for j, (r, y) in enumerate(line)] for n, line in enumerate(rows)]
    verts = [[bm.verts.new(k.to_blender(math.cos(math.tau * (j + 0.5 * (n % 2)) / steps) * r, y, math.sin(math.tau * (j + 0.5 * (n % 2)) / steps) * r)) for j, (r, y) in enumerate(line)] for n, line in enumerate(rows)]
    for i in range(len(rows) - 1):
        for j in range(steps):
            a, b, c, d = verts[i][j], verts[i][(j + 1) % steps], verts[i + 1][j], verts[i + 1][(j + 1) % steps]
            for t in (((a, b, d), (a, d, c)) if i % 2 else ((a, b, c), (b, d, c))):
                f = bm.faces.new(t)
                centre = f.calc_center_median()
                tone = 0.5 + 0.30 * noise.noise(centre * 0.14) + rng.uniform(-0.05, 0.05)
                for loop in f.loops:
                    loop[layer] = (tone, 0.1, 0.0, 1.0)          # one g: the paint runs on across facets
    bm.normal_update()
    probe = min(bm.faces, key=lambda f: (f.calc_center_median() - Vector((25, 0, 24.6))).length)
    if probe.normal.z > 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    shell = k.new_object("ART_Rock", bm, "Colo_Vault")

    bag = Bag()
    # A ragged crown of blocks round the light.
    for i in range(30):
        ang = math.tau * i / 30 + rng.uniform(-0.05, 0.05)
        r = 12.9 + rng.uniform(-0.4, 0.9)
        bag.block(ROCK, (math.cos(ang) * r, 29.0 + rng.uniform(-0.6, 0.9), math.sin(ang) * r), (rng.uniform(1.6, 3.2), rng.uniform(1.8, 3.6), rng.uniform(1.6, 2.6)), ang + math.pi / 2, bevel=0.35, jitter=0.16, tilt=0.3, tone=rng.uniform(0.45, 0.75))
    # Stalactites in families, each a long broken cone, thickest where the beds are lowest.
    for _ in range(26):
        ang, a = rng.uniform(0, math.tau), rng.uniform(17.0, 38.5)
        if min(abs((ang - math.radians(45 + 90 * q) + math.pi) % math.tau - math.pi) for q in range(4)) < 0.12:
            continue                                             # the carved ribs run here
        r0 = ring_radius(ang, a, 0.5)
        size = rng.uniform(0.65, 1.25)
        for n in range(int(rng.integers(3, 7))):
            x, z = math.cos(ang) * r0 + rng.normal(0, 1.1), math.sin(ang) * r0 + rng.normal(0, 1.1)
            long = (rng.uniform(1.0, 2.2) if n else rng.uniform(2.6, 4.6)) * size
            wide = (0.22 + 0.13 * long) * rng.uniform(0.85, 1.2)
            top = vault_y(math.hypot(x, z)) + 1.0
            lean = rng.uniform(-0.2, 0.2, 2)
            pts = []
            for h, w in ((0.0, 1.5), (0.35, 0.85), (0.7, 0.42), (1.0, 0.05)):
                for q in range(6):
                    t = math.tau * q / 6 + n
                    pts.append((x + math.cos(t) * wide * w + lean[0] * h, top - 0.9 - long * h + (0.9 if h == 0 else 0), z + math.sin(t) * wide * w + lean[1] * h))
            for s in range(3):
                bag.hull(ROCK, pts[s * 6:(s + 2) * 6], tone=0.5 + 0.08 * s, bevel=0.0)
    # The east side has come down: a slide of boulders over the benches, a scree of small stones at its foot.
    for i in range(70):
        t = rng.random()
        a = 41.0 - 9.0 * t
        u = rng.normal(1.5, 1.5 + 2.6 * (1 - t))
        size = rng.uniform(0.5, 1.4) + (rng.uniform(0.6, 2.4) if i < 26 else 0)
        x, z = g.on_face(7, a, u, 0.0)
        bed_y = seat_top(a) + size * 0.22 + 2.4 * (1 - t) * math.exp(-(u - 1.5) ** 2 / 14)
        bag.block(ROCK, (x, bed_y, z), (size, size * rng.uniform(0.6, 0.95), size * rng.uniform(0.7, 1.1)), rng.uniform(0, 3), bevel=0.18 * min(1, size), jitter=0.16, tilt=0.5, tone=rng.uniform(0.4, 0.75))
    for face in (0, 1, 2, 3, 4, 5, 6):                           # loose stones here and there on the benches
        for _ in range(5):
            u, a, size = rng.uniform(-13, 13), rng.uniform(31.5, 39), rng.uniform(0.35, 1.1)
            if face % 2 == 0 and abs(u) < 6.2:
                continue
            x, z = g.on_face(face, a, u, 0.0)
            bag.block(ROCK, (x, seat_top(a) + size * 0.25, z), (size, size * 0.8, size), rng.uniform(0, 3), bevel=0.12, jitter=0.18, tilt=0.4, tone=rng.uniform(0.4, 0.7))
    crags = bag.emit("ART_Crags", shade=3.0)
    return [shell, crags] + build_ribs()


def seat_top(a):
    return 8.35 + 0.85 * min(5, max(0, math.floor((a - 30.7) / 1.5)))


def build_ribs():
    """What the first builders added: carved ribs from the giants' hands up to a broken ring round the light."""
    bag = Bag()
    path = [(33.6, 22.6), (31.0, 22.75), (28.3, 22.95), (25.6, 23.35), (22.8, 24.1), (19.9, 24.8), (17.0, 25.4), (14.2, 25.95)]
    for face, element in g.GIANTS:
        ang = math.radians(45 * (face + 1))
        n, t = (math.cos(ang), math.sin(ang)), (-math.sin(ang), math.cos(ang))
        for i, ((a0, y0), (a1, y1)) in enumerate(zip(path, path[1:])):
            if (face, i) in ((2, 4), (6, 5)):                    # fallen out: roots hang through the gap
                continue
            shrink_ = 0.03
            for mat, half, under, top, tone in ((SAND, 1.35, -1.0, 2.4, 0.52), (SLATE, 0.66, -1.35, -0.85, 0.55), (SLATE, 1.7, -0.25, 0.2, 0.58)):
                pts = []
                for a, y in ((a0 - shrink_, y0), (a1 + shrink_, y1)):
                    for s in (-half, half):
                        for h in (under, top):
                            pts.append((n[0] * a + t[0] * s, y + h, n[1] * a + t[1] * s))
                bag.hull(mat, pts, tone=tone + rng.uniform(-0.08, 0.08), bevel=0.09)
            if i % 2 == 0:                                       # a bronze boss on every other block
                a, y = (a0 + a1) / 2, (y0 + y1) / 2 - 1.35
                bag.hull(BRONZE, [(n[0] * (a + d * r) + t[0] * s * r, y - h, n[1] * (a + d * r) + t[1] * s * r) for d, s in ((1, 0), (0, 1), (-1, 0), (0, -1)) for r, h in ((0.48, 0.0), (0.2, 0.3))], tone=0.6, bevel=0.0)
        # Corbels fanning out of the wall under the rib's foot.
        for a, y, half in ((35.4, 21.0, 2.1), (34.3, 21.9, 1.75)):
            x, z = n[0] * (a + 1.6), n[1] * (a + 1.6)
            bag.block(SAND, (x, y + 0.9, z), (half * 2, 1.0, 3.4), ang + math.pi / 2, bevel=0.12, tone=0.46)
    ring_n = 24
    for i in range(ring_n):
        if i in (3, 4, 9, 14, 15, 16, 21):
            continue
        a0, a1 = math.tau * (i + 0.02) / ring_n, math.tau * (i + 0.98) / ring_n
        sag = rng.uniform(-0.12, 0.06)
        for mat, r0, r1, y0, y1, tone in ((SAND, 12.3, 14.0, 26.0, 27.5, 0.6), (SLATE, 12.1, 14.3, 25.75, 26.05, 0.58)):
            bag.hull(mat, [(math.cos(a) * r, y + sag, math.sin(a) * r) for a in (a0, a1) for r in (r0, r1) for y in (y0, y1)], tone=tone + rng.uniform(-0.08, 0.1), bevel=0.08)
        m = (a0 + a1) / 2
        bag.hull(SLATE, [(math.cos(m + s) * r, y + sag, math.sin(m + s) * r) for s, y in ((-0.07, 26.3), (0.07, 26.3), (0.0, 27.1)) for r in (12.36, 12.18)], tone=0.45, bevel=0.0)
    return [bag.emit("ART_Ribs", shade=2.5)]


def build_green():
    """Life where the light falls: a fringe round the opening, roots down the ribs, ivy and ferns on the benches."""
    ivy = k.Cards()

    def curtain(top, out, long, wide, light=0.95):
        side = np.array([-out[2], 0.0, out[0]])
        top = np.asarray(top, float)
        ivy.quad(top - np.array([0, long / 2, 0]), side * wide / 2, np.array([0, long / 2, 0]), np.asarray(out) * 0.6 + np.array([0, 0.8, 0]), (light * 0.5, rng.random(), rng.random(), 1.0), colour_top=(light, rng.random(), rng.random(), 1.0))

    for i in range(120):                                         # round the opening, in clumps of long and short
        ang = math.tau * (i + rng.uniform(-0.4, 0.4)) / 120
        thick = noise.noise(Vector((math.cos(ang) * 1.6, math.sin(ang) * 1.6, 3.0)))
        if thick < -0.18:
            continue
        r = 12.0 + rng.uniform(-0.4, 0.5)
        long = rng.uniform(1.6, 4.0) + max(0.0, thick) * rng.uniform(4, 15)
        a = ang + rng.uniform(-0.5, 0.5)
        curtain((math.cos(ang) * r, 28.4 + rng.uniform(-1.2, 1.2), math.sin(ang) * r), (-math.cos(a), 0, -math.sin(a)), long, rng.uniform(1.3, 2.3))
    a0 = g.TERRACE_A
    for face, spots in ((7, ((-9, 3.2), (-6.4, 2.2), (4.4, 3.8), (6.0, 2.6), (9.6, 2.0))), (0, ((-7.6, 3.4), (-9.3, 2.2), (6.9, 2.8))), (2, ((6.6, 2.4), (-8.8, 3.6))), (4, ((-6.3, 3.0), (7.4, 3.9), (9.0, 2.4))),
                        (6, ((6.4, 2.0), (-7.2, 3.3))), (3, ((-10.0, 2.6), (10.4, 3.4))), (1, ((9.6, 3.0), (-9.9, 2.2))), (5, ((-9.7, 3.6), (9.4, 2.0)))):
        nx, nz = g.on_face(face, 1.0, 0.0, 0.0)
        for u, long in spots:                                    # over the terrace wall's cornice
            for j in range(4):
                x, z = g.on_face(face, a0 - 0.5 - 0.06 * j, u + (j - 1.5) * 0.7 + rng.uniform(-0.2, 0.2), 0.0)
                curtain((x, 8.22, z), (-nx, 0, -nz), long * rng.uniform(0.55, 1.1), rng.uniform(1.0, 1.5), 0.75)
    made = [ivy.build("ART_Ivy", "Verdant_Ivy")]

    roots = []

    def root(points):
        roots.append(k.tube(k.spline([np.array(p, float) for p in points], 3), sides=6))

    for i in range(11):                                          # hanging from the lip into the light
        ang = math.tau * i / 11 + rng.uniform(-0.25, 0.25)
        p = np.array([math.cos(ang) * 11.9, 29.5, math.sin(ang) * 11.9, rng.uniform(0.2, 0.38)])
        pts = [p]
        for _ in range(int(rng.integers(4, 8))):
            p = p + np.array([rng.uniform(-0.5, 0.5) - math.cos(ang) * 0.3, -rng.uniform(0.8, 1.6), rng.uniform(-0.5, 0.5) - math.sin(ang) * 0.3, -0.045])
            pts.append(p)
        root(pts)
    for ang in np.radians((22, 100, 118, 190, 250, 262, 338)):   # creeping outwards under the beds
        a, pts, w = 12.4, [(math.cos(ang) * 11.8, 30.0, math.sin(ang) * 11.8, 0.62)], 0.58
        while a < 31 and w > 0.08:
            wob = ang + 0.045 * math.sin(a * 0.5 + ang * 5)
            pts.append((math.cos(wob) * a, vault_y(a) - 0.55 + rng.uniform(-0.25, 0.2), math.sin(wob) * a, w))
            a += rng.uniform(1.8, 2.6)
            w -= 0.062
        root(pts)
    ob = k.join(roots, "ART_Roots")
    ob.data.materials.clear()
    ob.data.materials.append(k.material("Colo_Root"))
    made.append(ob)

    ferns = k.Cards()

    def fern(x, y, z, size):
        turn = rng.uniform(0, math.tau)
        for i in range(6):
            a = turn + math.tau * i / 6 + rng.uniform(-0.2, 0.2)
            d, s = np.array([math.cos(a), 0, math.sin(a)]), np.array([-math.sin(a), 0, math.cos(a)])
            length, width = rng.uniform(0.75, 1.05) * size, 0.36 * size
            pts = [np.array([x, y, z]) + d * length * r + np.array([0, h * length, 0]) for r, h in ((0.02, 0.0), (0.3, 0.42), (0.68, 0.55), (1.0, 0.38))]
            for j in range(3):
                p, q = pts[j], pts[j + 1]
                n = np.cross(s, q - p)
                n = (n if n[1] > 0 else -n)
                n = n / np.linalg.norm(n) * 0.4 + np.array([0, 0.6, 0])
                ferns.quad((p + q) / 2, s * width / 2, (q - p) / 2, n / np.linalg.norm(n), (0.35 + 0.2 * j, rng.random(), 0, 1), (0, 1 - (3 - j) / 3, 1, 1 - (2 - j) / 3), colour_top=(0.55 + 0.2 * j, rng.random(), 0, 1))

    for _ in range(46):                                          # through the rock slide in the east
        a, u = rng.uniform(31.0, 38.5), rng.normal(1.0, 4.2)
        x, z = g.on_face(7, a, u, 0.0)
        fern(x, seat_top(a) + rng.uniform(0.1, 0.9) * math.exp(-u * u / 30), z, rng.uniform(1.1, 2.1))
    for face in range(8):                                        # tufts along the benches, thickest by the giants
        for _ in range(9):
            u, row = rng.uniform(-12, 12), int(rng.integers(0, 5))
            a = 30.7 + 1.5 * row + rng.uniform(1.0, 1.4)
            if face % 2 == 0 and abs(u) < 5.9:
                continue
            x, z = g.on_face(face, a, u, 0.0)
            fern(x, 8.35 + 0.85 * row - 0.05, z, rng.uniform(0.8, 1.5))
    for face, _ in g.GIANTS:                                     # at the giants' feet
        for u, v in ((-4.6, 0.8), (4.7, 0.6), (-4.2, 3.0), (4.4, 2.6), (-3.6, 4.6), (3.7, 4.8)):
            if face == 2 and u > 3.5 and v < 1.5:
                continue                                         # Water's basin stands here
            x, z = g.on_face(face, 29.6 + v, u, 0.0)
            fern(x, 6.0, z, rng.uniform(1.0, 1.7))
    made.append(ferns.build("ART_Ferns", "Verdant_Fern"))
    for i in range(12):
        ang = math.tau * (i + rng.uniform(-0.3, 0.3)) / 12
        e = bpy.data.objects.new("RIMTREE_%02d" % (i + 1), None)
        e.location = k.to_blender(math.cos(ang) * 14.8, 36.0, math.sin(ang) * 14.8)
        bpy.context.scene.collection.objects.link(e)
    return made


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
            face_hull(bag, SLATE, face, [(u + s * 1.1, y, a) for s in (-1, 1) for y, a in ((3.4, 29.55), (5.3, 29.55), (3.5, 29.43), (5.2, 29.43))], tone=0.45, bevel=0.03)
            relief(bag, face, u, 3.55, 29.43, 0.62, element)
        face_hull(bag, SLATE, face, [(u, y, a) for u, y in ((-1.5, 4.32), (1.5, 4.32), (0, 3.35), (0, 5.3), (-0.9, 3.7), (0.9, 3.7), (-0.9, 4.95), (0.9, 4.95)) for a in (29.6, 29.36)], tone=0.42, bevel=0.03)
        for u in {"Fire": (-4.25,), "Water": (-4.25,), "Earth": (), "Air": (-3.75, 3.75)}[element]:
            for y0, y1, wide in ((22.42, 23.4, 1.7), (23.4, 25.6, 1.4)):
                face_block(bag, SLATE, face, 32.4 + 1.7 - wide, u - wide, u + wide, y0, y1, 3.8, bevel=0.14, jitter=0.02, tone=0.55)
        made.append(bag.emit("ART_Pedestal_" + element, shade=2.0))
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
                stone = rect(x - q / 2 + px * q, z - q / 2 + pz * q, q, q)
                slab(bag, FLOOR, stone, h, 0.5, deep=0.2)
                plan(FLOOR, stone, 0.6)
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
    made = [build_floor(), build_seats()] + build_seams() + build_walls() + build_rock() + build_green() + build_giants() + build_lamps() + build_falls() + build_movers() + build_braziers()
    for o in [o for o in bpy.data.objects if o.name.startswith("GB_")]:
        bpy.data.objects.remove(o)
    keep = made + [o for o in bpy.data.objects if o.name.startswith("RIMTREE_")]
    with open(os.path.join(HERE, "floor_plan.json"), "w") as out:
        json.dump(PLAN, out)
    k.export(os.path.join(root, "assets", "environments", "hollow_colosseum", "colosseum_art.glb"), keep)
    print("ART_REPORT", json.dumps({o.name: k.triangles([o]) for o in made if k.triangles([o]) > 900}), "total", k.triangles(made), "objects", len(made))


if __name__ == "__main__":
    main()
