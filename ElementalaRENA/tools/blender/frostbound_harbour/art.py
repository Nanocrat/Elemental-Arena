"""Frostbound Harbour art: the visible harbour over the hidden greybox (same layout module, so they line up).

Each half is built once per side, the second time turned 180 degrees with its own random details: the east half of
the ship is the bow, the west half the stern; the north block is the quay with its town, the south one the breakwater.

Run:
  blender -b --factory-startup --python tools/blender/frostbound_harbour/art.py -- <project_root>
Writes assets/environments/frostbound_harbour/harbour_art.glb. Materials are named only; shaders and textures are
assigned in Godot (scripts/arena/frostbound_harbour/frostbound_art.gd). ART_DecoSolid* meshes get collision.

What the hazards stage moves is a mesh of its own: ART_ThinIce_<A|B>_<1|2> (origin: middle of its top),
ART_Anchor_<1|2> with its chain (origin: where it hangs from), ART_Boom_<1|2> (origin: at the mast), ART_Beam (the lamp).

Vertex colours of the props: r = tone, g = random, b = how much snow lies on it, a = 1 plain, 0 painted red.
"""

import importlib.util
import json
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector, noise
from mathutils.geometry import delaunay_2d_cdt

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.join(HERE, "..", "verdant_valley"), HERE]
import art as valley  # noqa: E402  (boulders and far ranges)
import kit as k  # noqa: E402

import dressing  # noqa: E402
import nature  # noqa: E402

_spec = importlib.util.spec_from_file_location("harbour_greybox", os.path.join(HERE, "greybox.py"))
g = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(g)
lay = g.lay

RAIL_T, RAIL_H = g.vg.RAIL_T, g.vg.RAIL_H
PIVOT = lay.REST_GAP + lay.CHAIN
PLANK_TILE, STONE_TILE, TIMBER_TILE = 1.8, 3.0, 1.2                    # metres one texture covers
KNEE = lay.HULL_FROM + lay.DECK_RAMP_RUN


def nz(x, z, f, seed=0.0):
    return noise.noise(Vector((x * f, z * f, seed)))


def smooth(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def K(along, y, north):
    """A point on or beside the east half of the ship."""
    x, z = lay.keel(along, north)
    return np.array((x, y, z))


def unit(v):
    return v / (np.linalg.norm(v) + 1e-9)


class Bag:
    """Collects flat-shaded faces in Godot coordinates (built for one half, turned for the other). Every face gets a
    known winding: it looks away from the middle of its piece, or along `out`."""

    def __init__(self, side=1.0, rng=None):
        self.side, self.rng = side, rng
        self.verts, self.faces, self.uvs, self.cols, self.mats, self.names = [], [], [], [], [], []

    def tint(self, tone=None, snow=0.6, plain=1.0):
        return (self.rng.uniform(0.35, 0.65) if tone is None else tone, self.rng.random(), snow, plain)

    def face(self, pts, mat, col, out=None, middle=None, uv=None):
        pts = [np.asarray(p, float) for p in pts]
        normal = np.zeros(3)
        for a, b in zip(pts, pts[1:] + pts[:1]):                       # Newell: safe for any flat polygon
            normal += np.cross(a, b)
        look = np.asarray(out, float) if out is not None else sum(pts) / len(pts) - np.asarray(middle, float)
        order = range(len(pts)) if np.dot(normal, look) >= 0 else range(len(pts) - 1, -1, -1)
        cols = col if isinstance(col, list) else [col] * len(pts)
        uv = uv or [(0.0, 0.0)] * len(pts)
        first = len(self.verts)
        self.verts += [pts[i] * (self.side, 1, self.side) for i in order]
        self.uvs += [uv[i] for i in order]
        self.cols += [cols[i] for i in order]
        self.faces.append(tuple(range(first, first + len(pts))))
        if mat not in self.names:
            self.names.append(mat)
        self.mats.append(self.names.index(mat))

    def flat(self, pts, mat, col, out, across, along, tile):
        """A flat polygon with the texture laid on it: `along` is the way the grain runs."""
        du, dv = self.rng.random(), self.rng.random()
        self.face(pts, mat, col, out=out, uv=[(np.dot(p, across) / tile + du, np.dot(p, along) / tile + dv) for p in pts])

    def solid(self, low, high, mat, col, caps=True):
        """Closed piece between two matching outlines (convex)."""
        low, high = [np.asarray(p, float) for p in low], [np.asarray(p, float) for p in high]
        middle = (sum(low) + sum(high)) / (2 * len(low))
        for i in range(len(low)):
            j = (i + 1) % len(low)
            self.face([low[i], low[j], high[j], high[i]], mat, col, middle=middle)
        if caps:
            self.face(low, mat, col, middle=middle)
            self.face(high, mat, col, middle=middle)

    def block(self, x0, x1, y0, y1, z0, z1, mat, col, chamfer=0.0):
        """Upright block; `chamfer` knocks off the top edges."""
        ring = lambda y, c: [(x0 + c, y, z0 + c), (x1 - c, y, z0 + c), (x1 - c, y, z1 - c), (x0 + c, y, z1 - c)]
        if not chamfer:
            return self.solid(ring(y0, 0), ring(y1, 0), mat, col)
        middle = ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
        rows = [ring(y0, 0), ring(y1 - chamfer, 0), ring(y1, chamfer)]
        for a, b in zip(rows, rows[1:]):
            for i in range(4):
                j = (i + 1) % 4
                self.face([a[i], a[j], b[j], b[i]], mat, col, middle=middle)
        self.face(rows[-1], mat, col, middle=middle)

    def sweep(self, points, section, mat, col, up=(0, 1, 0), caps=True):
        """`section` (2D outline: across, up) carried along `points` [(x, y, z, scale)]; the grain runs along it."""
        pts = [np.asarray(p, float) for p in points]
        rings, runs, run = [], [], 0.0
        side = None
        for i, p in enumerate(pts):
            axis = unit(pts[min(i + 1, len(pts) - 1)][:3] - pts[max(i - 1, 0)][:3])
            ref = side if side is not None else np.cross(axis, np.asarray(up, float))
            if np.linalg.norm(ref) < 1e-3:
                ref = np.array((1.0, 0, 0)) if abs(axis[0]) < 0.8 else np.array((0, 0, 1.0))
            side = unit(ref - axis * np.dot(ref, axis))
            top = np.cross(side, axis)
            rings.append([p[:3] + (side * a + top * b) * p[3] for a, b in section])
            run += np.linalg.norm(p[:3] - pts[i - 1][:3]) if i else 0.0
            runs.append(run)
        n = len(section)
        girth = [0.0]
        for a, b in zip(section, list(section[1:]) + [section[0]]):
            girth.append(girth[-1] + math.dist(a, b) * pts[0][3])
        du, dv = self.rng.random(), self.rng.random()
        for i in range(len(rings) - 1):
            middle = (sum(rings[i]) + sum(rings[i + 1])) / (2 * n)
            for a in range(n):
                b = (a + 1) % n
                uv = [(du + u / TIMBER_TILE, dv + v / TIMBER_TILE) for u, v in ((girth[a], runs[i]), (girth[a + 1], runs[i]), (girth[a + 1], runs[i + 1]), (girth[a], runs[i + 1]))]
                self.face([rings[i][a], rings[i][b], rings[i + 1][b], rings[i + 1][a]], mat, col, middle=middle, uv=uv)
        if caps:
            for ring, way in ((rings[0], pts[0][:3] - pts[1][:3]), (rings[-1], pts[-1][:3] - pts[-2][:3])):
                self.face(ring, mat, col, out=way, uv=[(du + a, dv + b) for a, b in section])

    def beam(self, a, b, w, h, mat="Frost_Timber", col=None, up=(0, 1, 0), chamfer=0.18, taper=1.0):
        """Straight timber with its long edges knocked off."""
        c = min(w, h) * chamfer
        x, y = w / 2, h / 2
        section = [(-x + c, -y), (x - c, -y), (x, -y + c), (x, y - c), (x - c, y), (-x + c, y), (-x, y - c), (-x, -y + c)] if chamfer else [(-x, -y), (x, -y), (x, y), (-x, y)]
        self.sweep([(*a, 1.0), (*b, taper)], section, mat, col or self.tint(), up)

    def limb(self, points, sides, mat="Frost_Timber", col=None, caps=True):
        self.sweep(points, [(math.cos(math.tau * i / sides), math.sin(math.tau * i / sides)) for i in range(sides)], mat, col or self.tint(), caps=caps)

    def rope(self, a, b, sag=0.0, r=0.04, n=4):
        a, b = np.asarray(a, float), np.asarray(b, float)
        pts = [(*(a + (b - a) * t - np.array((0, sag * 4 * t * (1 - t), 0))), r) for t in np.linspace(0, 1, n if sag else 2)]
        self.limb(pts, 3, "Frost_Rope", self.tint(0.5), caps=False)

    def icicles(self, a, b, count, longest, wide=0.07):
        """A fringe hanging from the line a-b."""
        a, b = np.asarray(a, float), np.asarray(b, float)
        for _ in range(count):
            at = a + (b - a) * self.rng.random()
            size = longest * self.rng.uniform(0.25, 1.0) ** 1.4
            r = wide * self.rng.uniform(0.6, 1.2) * (0.6 + size)
            turn = self.rng.uniform(0, 2)
            ring = [at + (math.cos(turn + math.tau * i / 4) * r, 0.04, math.sin(turn + math.tau * i / 4) * r) for i in range(4)]
            tip, col = at - (0, size, 0), self.tint(0.8, 0.0)
            for i in range(4):
                self.face([ring[i], ring[(i + 1) % 4], tip], "Frost_Ice", col, middle=at - (0, size * 0.3, 0))

    def lump_here(self, bm, mat, col):
        """Takes over a closed bmesh piece that already stands in its final place (Blender space)."""
        keep, self.side = self.side, 1.0
        middle = np.mean([(v.co.x, v.co.z, -v.co.y) for v in bm.verts], 0)
        for f in bm.faces:
            self.face([(v.co.x, v.co.z, -v.co.y) for v in f.verts], mat, col, middle=middle)
        self.side = keep
        bm.free()

    def build(self, name, origin=(0.0, 0.0, 0.0)):
        origin = np.asarray(origin, float) * (self.side, 1, self.side)
        me = bpy.data.meshes.new(name)
        me.from_pydata([k.to_blender(*(v - origin)) for v in self.verts], [], self.faces)
        for mat in self.names:
            me.materials.append(k.material(mat))
        me.polygons.foreach_set("material_index", self.mats)
        me.uv_layers.new(name="UVMap").data.foreach_set("uv", np.asarray(self.uvs, np.float32).ravel())
        k.colour_corners(me, self.cols)
        me.update()
        ob = bpy.data.objects.new(name, me)
        ob.location = k.to_blender(*origin)
        bpy.context.scene.collection.objects.link(ob)
        return ob


def empty(name, at, side=1.0):
    ob = bpy.data.objects.new(name, None)
    ob.location = k.to_blender(at[0] * side, at[1], at[2] * side)
    bpy.context.scene.collection.objects.link(ob)
    return ob


# ------------------------------------------------------------------ ice

SOLIDS = [p for q in (lay.HULL, lay.PLANK, lay.QUAY_BLOCK, lay.STAIRS, lay.RAMP, lay.box(lay.WAIST), lay.box(lay.TALL)) for p in (q, lay.twin(q))]


def floor_paint(x, z):
    """(drifted snow, rime round things that stand in the ice, cracks round thin ice, shade)."""
    inside = lay.inside((x, z), lay.RIM)
    rim = lay.edge_distance((x, z), lay.RIM) if inside else 0.0
    solid = min(lay.to_poly((x, z), p) for p in SOLIDS)
    sheet = min(abs(math.hypot((x - cx) / rx, (z - cz) / rz) - 1.0) * min(rx, rz) for cx, cz, rx, rz in g.ALL_SHEETS)
    drift = max(0.0, 1.0 - rim / (2.6 + 1.6 * nz(x, z, 0.16, 5.0)))
    return min(1.0, drift), 1.0 - smooth(0.0, 1.3, solid), 1.0 - smooth(0.0, 2.6, sheet), 1.0 - 0.3 * max(0.0, 1.0 - min(rim, solid) / 1.6)


def build_floor():
    points, edges = [], []
    for sheet in g.ALL_SHEETS:
        for grow in (1.4, 0.0, -lay.SHELF_RUN):
            first = len(points)
            points += lay.ellipse(sheet, g.RIM_POINTS, grow)
            edges += [(first + i, first + (i + 1) % g.RIM_POINTS) for i in range(g.RIM_POINTS)] if grow < 1 else []
    for x in range(-46, 47):
        for z in range(-42, 43):
            if g.to_edge(x, z) > 0.5 and not g.depth(x, z)[1] and (lay.inside((x, z), lay.RIM) or lay.edge_distance((x, z), lay.RIM) < 3.5):
                points.append((x, z))
    verts, _, faces, *_ = delaunay_2d_cdt([Vector(p) for p in points], edges, [], 0, 1e-4)
    bag = Bag()
    colour = [floor_paint(v.x, v.y) for v in verts]
    for f in faces:
        bag.face([(verts[i].x, -g.depth(verts[i].x, verts[i].y)[0], verts[i].y) for i in f], "Frost_Floor", [colour[i] for i in f], out=(0, 1, 0))
    return [bag.build("ART_Floor")]


def build_sheet(name, half):
    """Thin ice. Colour r = 0 in the middle to 1 at the edge; UV = metres from the middle. Its rim matches the hole."""
    x, z, rx, rz = lay.SHEETS[name]
    bag = Bag(1.0 if half == 1 else -1.0)
    n = g.RIM_POINTS
    rows = [lay.ellipse((x, z, rx * t, rz * t), n) for t in (0.4, 0.7, 0.88, 1.0)]
    tone = (0.4, 0.7, 0.88, 1.0)

    def lay_down(pts, r):
        bag.face([(p[0], 0.0, p[1]) for p in pts], "Frost_ThinIce", [(q, 0.0, 0.0, 1.0) for q in r], out=(0, 1, 0), uv=[(p[0] - x, p[1] - z) for p in pts])
    for i in range(n):
        j = (i + 1) % n
        lay_down([(x, z), rows[0][i], rows[0][j]], (0.0, 0.4, 0.4))
        for a, b, ta, tb in zip(rows, rows[1:], tone, tone[1:]):
            lay_down([a[i], b[i], b[j], a[j]], (ta, tb, tb, ta))
        a, b = rows[-1][i], rows[-1][j]
        side = [(a[0], 0.0, a[1]), (b[0], 0.0, b[1]), (b[0], -g.ICE_THICK, b[1]), (a[0], -g.ICE_THICK, a[1])]
        bag.face(side, "Frost_ThinIce", (1.0, 0.0, 0.0, 1.0), middle=(x, -0.15, z))
    bag.face([(p[0], -g.ICE_THICK, p[1]) for p in rows[-1]], "Frost_ThinIce", (0.5, 0.0, 0.0, 1.0), out=(0, -1, 0), uv=[(p[0] - x, p[1] - z) for p in rows[-1]])
    return bag.build("ART_ThinIce_%s_%d" % (name, half), (x, 0.0, z))


def build_ridges(side, tag, rng):
    """Pressure ridges: slabs heaved up out of the floor, filling the greybox blocks."""
    bag = Bag(side, rng)
    for (x, z, hx, hz, h), count in ((lay.WAIST, 5), (lay.TALL, 4)):
        nature.upthrust(bag, bag, rng, x, z, hx, hz, h, count)
        for _ in range(9):                                             # rubble round the foot, ankle high
            a, r = rng.uniform(0, math.tau), rng.uniform(0.95, 1.2)
            px, pz = (x + math.cos(a) * (hx + 0.3) * r) * side, (z + math.sin(a) * (hz + 0.25) * r) * side
            bag.lump_here(valley.placed_boulder(rng, px, -0.08, pz, rng.uniform(0.12, 0.3), rng.uniform(0.14, 0.3), 9), "Frost_Ice", bag.tint(None, 0.5))
    return [bag.build("ART_Ridges_" + tag)]


# ------------------------------------------------------------------ the ship

def hull_off(y):
    """How far the planking stands off the keel line at a height: it swells a hand's width past the collision."""
    return lay.HULL_HALF + 0.03 + 0.17 * math.sin(math.pi * max(0.0, min(1.0, (y + 0.6) / 4.6)))


def wide_at(along):
    return 1.0 if along <= 27.0 else 1.0 - (along - 27.0) / 3.0 * (1.0 - 2.0 / lay.HULL_HALF)


def ramp_y(along):
    return g.FOOT + (lay.DECK_Y - g.FOOT) * max(0.0, min(1.0, (along - lay.HULL_FROM) / lay.DECK_RAMP_RUN))


def hull_strip(bag, s, a, b, y0, y1, col, off=0.0, mat="Frost_Planks"):
    """Planking on one side (s = +1 north, -1 south) between two points along the keel."""
    cuts = [a] + [c for c in (24.0, 27.0) if a < c < b] + [b]
    du = 0.0 if mat == "Frost_Planks" else bag.rng.random()
    for p, q in zip(cuts, cuts[1:]):
        pts = [K(p, y0, s * (hull_off(y0) + off) * wide_at(p)), K(q, y0, s * (hull_off(y0) + off) * wide_at(q)),
               K(q, y1, s * (hull_off(y1) + off) * wide_at(q)), K(p, y1, s * (hull_off(y1) + off) * wide_at(p))]
        uv = [(du + y / PLANK_TILE, along / PLANK_TILE) for y, along in ((y0, p), (y0, q), (y1, q), (y1, p))]
        bag.face(pts, mat, col, out=K(p, 0, s) - K(p, 0, 0), uv=uv)


def bulwark(bag, a, b, s, y_a, y_b):
    """Solid rail along the ship: planks inside and out, posts and a cap."""
    top = [y_a + RAIL_H, y_b + RAIL_H]
    outer = [lay.HULL_HALF * wide_at(p) for p in (a, b)]
    way = K(b, y_b, s * outer[1]) - K(a, y_a, s * outer[0])
    out = unit(K(a, 0, s) - K(a, 0, 0))
    red = bag.tint(0.5, 0.3, 0.0)
    for inset, look, tint in ((0.0, out, red), (RAIL_T, -out, bag.tint(0.45, 0.2))):
        lift = -0.12 if inset == 0.0 else 0.0
        pts = [K(a, y_a + lift, s * (outer[0] - inset)), K(b, y_b + lift, s * (outer[1] - inset)), K(b, top[1] - 0.08, s * (outer[1] - inset)), K(a, top[0] - 0.08, s * (outer[0] - inset))]
        bag.flat(pts, "Frost_Planks", tint, look, np.array((0, 1.0, 0)), unit(way * (1, 0, 1)), PLANK_TILE)
    for p, y, o in ((a, y_a, outer[0]), (b, y_b, outer[1])):           # closed ends
        bag.flat([K(p, y, s * o), K(p, y, s * (o - RAIL_T)), K(p, y + RAIL_H - 0.08, s * (o - RAIL_T)), K(p, y + RAIL_H - 0.08, s * o)],
                 "Frost_Timber", bag.tint(0.4, 0.0), (K(a, 0, 0) - K(b, 0, 0)) * (1 if p == a else -1), K(1, 0, 0) - K(0, 0, 0), np.array((0, 1.0, 0)), TIMBER_TILE)
    mid = RAIL_T / 2
    bag.beam(K(a - 0.04, top[0], s * (outer[0] - mid)), K(b + 0.04, top[1], s * (outer[1] - mid)), RAIL_T + 0.16, 0.16, col=bag.tint(0.62, 0.8))
    n = max(1, round((b - a) / 1.5))
    for i in range(n + 1):
        t = (0.12 + i * (b - a - 0.24) / n) / (b - a)
        p, y, o = a + (b - a) * t, y_a + (y_b - y_a) * t, outer[0] + (outer[1] - outer[0]) * t
        bag.beam(K(p, y - 0.1, s * (o - 0.02)), K(p, y + RAIL_H - 0.02, s * (o - 0.02)), 0.17, 0.17, col=bag.tint(0.35, 0.0), up=K(1, 0, 0) - K(0, 0, 0))
    return K(a, top[0], s * (outer[0] + 0.03)), K(b, top[1], s * (outer[1] + 0.03))


# Ribs at the break: (metres out along the keel, height). The same on both halves, because fighters can touch them.
RIBS = ((12.3, 5.9), (13.7, 5.2), (15.1, 6.3), (16.6, 5.0), (18.1, 5.6), (19.6, 5.2))


def build_ship(side, tag, rng):
    half = 1 if side > 0 else 2
    bow = side > 0
    top, w, end = lay.DECK_Y, lay.HULL_HALF, lay.HULL_TO
    along, north, up = K(1, 0, 0) - K(0, 0, 0), K(0, 0, 1) - K(0, 0, 0), np.array((0, 1.0, 0))
    hull = Bag(side, rng)
    # Side planking. Before the break's knee it is torn: each strake starts where it snapped.
    for s in (1, -1):
        hull.face([K(12.0, -0.4, s * 3.46), K(KNEE + 0.1, -0.4, s * 3.46), K(KNEE + 0.1, top, s * 3.46), K(12.0, g.FOOT, s * 3.46)], "Frost_Timber", (0.02, 0.5, 0.0, 1.0), out=north * s)
        for i in range(8):
            y0 = -0.4 + 0.5 * i
            reach = 12.0 + 9.0 * max(0.0, y0) / (top - g.FOOT)
            start = max(11.8, min(20.6, reach + rng.uniform(-1.0, 1.3) + (0.4 if i == 0 else 0)))
            hull_strip(hull, s, start, KNEE, y0, min(y0 + 0.5, top), hull.tint(0.36 + 0.03 * i, 0.0), 0.02)
        for i in range(4):
            hull_strip(hull, s, KNEE, end, -0.4 + i * 0.975, -0.4 + (i + 1) * 0.975, hull.tint(0.40 + 0.04 * i, 0.0))
        for y in (1.05, 2.45):                                         # wales: thick strakes the length of the hull
            for a, b in ((KNEE - 1.5, 24.0), (24.0, 27.0), (27.0, end)):
                hull.beam(K(a, y, s * (hull_off(y) + 0.03) * wide_at(a)), K(b, y, s * (hull_off(y) + 0.03) * wide_at(b)), 0.16, 0.26, col=hull.tint(0.3, 0.9))
        for i, p in enumerate(np.arange(21.6, 27.0, 1.35)):            # frozen runs down the side
            if rng.random() < 0.8:
                a = K(p, 2.3, s * (hull_off(2.4) + 0.12))
                hull.icicles(a, a + along * 0.9, 3, 1.2)
        # A bed of ice squeezed up against the hull.
        for p in np.arange(12.8, end - 0.4, 0.95):
            at = K(p + rng.uniform(-0.3, 0.3), -0.1, s * (hull_off(0) * wide_at(p) + 0.12))
            hull.lump_here(valley.placed_boulder(rng, at[0] * side, at[1], at[2] * side, rng.uniform(0.2, 0.42), rng.uniform(0.18, 0.42), 9), "Frost_Ice", hull.tint(None, 0.7))

    # Decks: planks along the keel; the snapped end is ragged.
    lanes = np.linspace(-w + 0.1, w - 0.1, 12)
    for a, b in zip(lanes, lanes[1:]):
        start = rng.uniform(11.55, 12.35)
        y = ramp_y(start) if start > 12.0 else g.FOOT - 0.02
        hull.flat([K(start, y + 0.025, a), K(start + rng.uniform(-0.25, 0.25), y + 0.025, b), K(KNEE, top + 0.025, b), K(KNEE, top + 0.025, a)], "Frost_Planks", hull.tint(rng.uniform(0.5, 0.72), 0.35), up, north, along, PLANK_TILE)
    deck = [K(KNEE, top + 0.02, w), K(27, top + 0.02, w), K(end, top + 0.02, 2), K(end, top + 0.02, -2), K(27, top + 0.02, -w), K(KNEE, top + 0.02, -w)]
    hull.flat(deck, "Frost_Planks", hull.tint(0.62, 0.45), up, north, along, PLANK_TILE)
    for p in (KNEE, 24.3, 27.0):                                       # deck beams showing as flush strips
        hull.beam(K(p, top - 0.06, -w * 0.96), K(p, top - 0.06, w * 0.96), 0.3, 0.2, col=hull.tint(0.35, 0.3))
    plank0, plank1 = lay.PLANK_AT - lay.PLANK_W / 2, lay.PLANK_AT + lay.PLANK_W / 2
    runs = [(12.0, KNEE, s, g.FOOT, top) for s in (1, -1)] + [(27.0, end, s, top, top) for s in (1, -1)]
    runs += [(KNEE, lay.DECK_GAP[0], 1, top, top), (lay.DECK_GAP[1], 27.0, 1, top, top), (KNEE, plank0, -1, top, top)]
    for a, b, s, ya, yb in runs:
        p, q = bulwark(hull, a, b, s, ya, yb)
        hull.icicles(p, q, round((b - a) * 1.6), 0.7)
    # The outer end: a flat transom, or the bow's stem.
    for inset, look in ((0.0, along), (-RAIL_T, -along)):
        low = -0.4 if inset == 0.0 else top
        hull.flat([K(end + inset, low, 2.05), K(end + inset, low, -2.05), K(end + inset, top + 0.95, -2.05), K(end + inset, top + 0.95, 2.05)], "Frost_Planks", hull.tint(0.4, 0.0), look, up, north, PLANK_TILE)
    hull.beam(K(end - 0.17, top + RAIL_H, -2.1), K(end - 0.17, top + RAIL_H, 2.1), 0.52, 0.18, col=hull.tint(0.62, 0.8))
    for s in (1, -1):
        hull.beam(K(end - 0.02, -0.4, s * 2.02), K(end - 0.02, top + RAIL_H, s * 2.02), 0.3, 0.3, col=hull.tint(0.3, 0.0), up=along)
    if bow:
        hull.sweep([(*K(end + 0.05, -0.4, 0), 1), (*K(end + 0.3, 1.6, 0), 1), (*K(end + 0.45, 3.4, 0), 1), (*K(end + 0.95, 5.0, 0), 0.8), (*K(end + 1.0, 5.9, 0), 0.5)],
                   [(-0.2, -0.45), (0.2, -0.45), (0.2, 0.45), (-0.2, 0.45)], "Frost_Timber", hull.tint(0.3, 0.4), up=north)
        hull.limb([(*K(27.6, 4.0, 0.0), 0.24), (*K(end, 5.0, 0), 0.22), (*K(34.0, 6.5, 0), 0.12)], 8)
        for s in (1, -1):
            hull.rope(K(33.6, 6.3, 0), K(27.6, top + RAIL_H, s * 3.0), 0.25)
            hull.beam(K(end + 0.02, 3.2, s * 1.3), K(end + 0.5, 3.4, s * 1.0), 0.5, 0.5, "Frost_Iron", hull.tint(0.4, 0.5))   # hawse
        hull.icicles(K(end, 4.8, 0), K(33.8, 6.3, 0), 14, 1.1)
    else:
        hull.beam(K(end + 0.05, 0.55, -2.2), K(end + 0.05, 0.55, 2.2), 0.24, 0.3, col=hull.tint(0.3, 0.9))
        hull.beam(K(end + 0.05, 3.55, -2.2), K(end + 0.05, 3.55, 2.2), 0.24, 0.3, col=hull.tint(0.5, 0.9, 0.0))
        for n in (-1.25, 0.0, 1.25):                                   # the captain's windows
            lit = [K(end + 0.03, 1.55, n - 0.42), K(end + 0.03, 1.55, n + 0.42), K(end + 0.03, 2.95, n + 0.42), K(end + 0.03, 2.95, n - 0.42)]
            hull.face(lit, "Frost_Glow", (0.8, rng.random(), 1.0, 1.0), out=along, uv=[(0, 0), (1, 0), (1, 1), (0, 1)])
            dressing.halo(hull, K(end + 0.4, 2.2, n), 3.0, 0.24)
            for off in (-0.45, 0.0, 0.45):
                hull.beam(K(end + 0.07, 1.45, n + off), K(end + 0.07, 3.05, n + off), 0.09, 0.09, col=hull.tint(0.45, 0.0), up=along)
            for y in (1.5, 2.25, 3.0):
                hull.beam(K(end + 0.07, y, n - 0.48), K(end + 0.07, y, n + 0.48), 0.09, 0.09, col=hull.tint(0.45, 0.5))
        hull.icicles(K(end + 0.2, 3.4, -2), K(end + 0.2, 3.4, 2), 14, 0.8)
        for n in (-1.9, -0.63, 0.63, 1.9):                             # carved pilasters between them, a gilded cornice above
            hull.beam(K(end + 0.10, 0.75, n), K(end + 0.10, 3.45, n), 0.2, 0.14, col=hull.tint(0.72, 0.0), up=along)
        for n in np.linspace(-1.75, 1.75, 8):
            hull.beam(K(end + 0.16, 3.78, n), K(end + 0.16, 4.02, n), 0.2, 0.14, col=hull.tint(0.95, 0.5), up=along, chamfer=0.3)
        hull.beam(K(end + 0.10, 4.2, -2.1), K(end + 0.10, 4.2, 2.1), 0.12, 0.12, col=hull.tint(0.95, 0.6))
    lamps = []
    dressing.splinters(hull, K, rng, hull_off, None)
    if bow:
        dressing.figurehead(None, hull, K, end)
    for n in ((-1.55, 1.55) if not bow else (0.0,)):                   # stern lanterns; one on the bow post
        post = K(end - 0.1, top + RAIL_H, n)
        hull.beam(post, post + up * 0.95, 0.12, 0.12, "Frost_Iron", hull.tint(0.4, 0.3), up=along, chamfer=0)
        lantern(hull, post + up * 1.2, lamps, tag if n >= 0 else None)
    out = [hull.build("ART_Hull_" + tag)] + lamps

    solid = Bag(side, rng)
    for at, tall in RIBS:
        for s in (1, -1):
            low = [(3.42, -0.4), (3.66, 1.2), (3.74, 2.6), (3.62, 3.9), (3.2, 5.0), (2.62, 5.8), (2.3, 6.3)]
            pts = [(*K(at + 0.05 * i, y, s * o), 1.0 - 0.06 * i) for i, (o, y) in enumerate(low) if y < tall - 0.3]
            last = low[len(pts) - 1]
            pts.append((*K(at + 0.35, tall, s * (last[0] - 0.22)), 0.28))
            solid.sweep(pts, [(-0.17, -0.15), (0.17, -0.15), (0.17, 0.15), (-0.17, 0.15)], "Frost_Timber", solid.tint(0.42, 0.4), up=along)
    if not bow:
        solid.beam(K(end + 0.42, -0.4, 0.0), K(end + 0.42, 2.7, 0.0), 0.22, 0.75, col=solid.tint(0.34, 0.6), up=along)      # rudder
    for i, (p, n) in enumerate(((28.9, 0.95), (28.75, 0.1))):          # barrels lashed at the end of the deck
        ring = [(math.cos(math.tau * q / 8), math.sin(math.tau * q / 8)) for q in range(8)]
        solid.sweep([(*K(p, top + y, n), r) for y, r in ((0.0, 0.34), (0.5, 0.41), (1.0, 0.34))], ring, "Frost_Timber", solid.tint(0.55, 0.9))
        for y, r in ((0.2, 0.40), (0.76, 0.40)):
            solid.sweep([(*K(p, top + y, n), r), (*K(p, top + y + 0.09, n), r)], ring, "Frost_Iron", solid.tint(0.4, 0.0), caps=False)
    out.append(solid.build("ART_DecoSolid_Ribs_" + tag))

    # Gangplank.
    plank = Bag(side, rng)
    run, out_way = lay.PLANK_RUN, -north
    slope = unit(K(0, g.FOOT - top, -run) - K(0, 0, 0))
    for i in range(20):
        t0, t1 = i / 20 * run, (i + 0.93) / 20 * run
        y0, y1 = (top + (g.FOOT - top) * t / run + 0.03 for t in (t0, t1))
        a, b = plank0 + 0.05 - rng.uniform(0, 0.08), plank1 - 0.05 + rng.uniform(0, 0.08)
        quad = [K(a, y0, -w - t0), K(b, y0, -w - t0), K(b, y1, -w - t1), K(a, y1, -w - t1)]
        plank.flat(quad, "Frost_Timber", plank.tint(None, 0.4), up, slope, along, TIMBER_TILE)
        plank.face([quad[3], quad[2], quad[2] - up * 0.09, quad[3] - up * 0.09], "Frost_Timber", plank.tint(0.2, 0.0), out=out_way)
    for a in (plank0, plank1 - RAIL_T):
        for inner, look in ((a, -along), (a + RAIL_T, along)):
            plank.flat([K(inner, top - 0.45, -w), K(inner, g.FOOT - 0.3, -w - run), K(inner, g.FOOT + RAIL_H - 0.08, -w - run), K(inner, top + RAIL_H - 0.08, -w)], "Frost_Planks", plank.tint(0.45, 0.0), look, up, slope, PLANK_TILE)
        c = a + RAIL_T / 2
        plank.beam(K(c, top + RAIL_H, -w + 0.05), K(c, g.FOOT + RAIL_H, -w - run - 0.05), RAIL_T + 0.12, 0.16, col=plank.tint(0.62, 0.8))
        for i in range(6):
            t = 0.1 + i * (run - 0.2) / 5
            y = top + (g.FOOT - top) * t / run
            for q in (a - 0.03, a + RAIL_T + 0.03):
                plank.beam(K(q, y - 0.35, -w - t), K(q, y + RAIL_H, -w - t), 0.15, 0.15, col=plank.tint(0.35, 0.0), up=along)
        plank.flat([K(a, g.FOOT - 0.3, -w - run), K(a + RAIL_T, g.FOOT - 0.3, -w - run), K(a + RAIL_T, g.FOOT + RAIL_H - 0.08, -w - run), K(a, g.FOOT + RAIL_H - 0.08, -w - run)], "Frost_Timber", plank.tint(0.4, 0.0), -north, along, up, TIMBER_TILE)
    for t in (2.0, 4.2):                                               # trestles
        y = top + (g.FOOT - top) * t / run - 0.1
        for a in (plank0 + 0.4, plank1 - 0.4):
            plank.beam(K(a, -0.4, -w - t), K(a, y, -w - t), 0.22, 0.22, col=plank.tint(0.3, 0.0), up=along)
    out.append(plank.build("ART_Gangplank_" + tag))
    return out + build_rigging(side, tag, half, bow, rng, lamps)


def build_rigging(side, tag, half, bow, rng, lamps):
    """Mast, yards, ropes, the cargo boom and its anchor."""
    top = lay.DECK_Y
    north = K(0, 0, 1) - K(0, 0, 0)
    m, off = lay.MAST
    mast = Bag(side, rng)
    peak = 17.5 if bow else 12.0
    mast.limb([(*K(m, top - 0.3, off), 0.36), (*K(m, 9.0, off), 0.33), (*K(m, peak - 1.0, off), 0.26), (*K(m + 0.05, peak, off), 0.2)], 8, col=mast.tint(0.42, 0.3))
    for y in (top + 0.5, 6.4, 8.6):
        mast.limb([(*K(m, y, off), 0.42), (*K(m, y + 0.2, off), 0.42)], 8, "Frost_Iron", mast.tint(0.45, 0.6))
    if bow:
        ring = [(math.cos(math.tau * q / 8), math.sin(math.tau * q / 8)) for q in range(8)]
        mast.sweep([(*K(m, 13.3, off), 0.5), (*K(m, 13.6, off), 0.95), (*K(m, 14.4, off), 1.05)], ring, "Frost_Timber", mast.tint(0.5, 0.9))   # crow's nest
        dressing.flag(mast, K(m + 0.05, peak - 0.45, off), 2.6, 0.8)
    else:
        for q in range(5):                                             # snapped off: splinters
            a = math.tau * q / 5
            mast.limb([(*(K(m, peak - 0.3, off) + (math.cos(a) * 0.13, 0, math.sin(a) * 0.13)), 0.1), (*(K(m, peak + rng.uniform(0.5, 1.5), off) + (math.cos(a) * 0.2, 0, math.sin(a) * 0.2)), 0.015)], 4, col=mast.tint(0.75, 0.0))
    # Yards lie across the ship, each with its sail furled and frozen to it.
    for y, reach, tilt in (((11.2, 4.2, 0.10), (15.4, 2.7, -0.06)) if bow else ((10.4, 3.8, -0.42),)):
        a, b = K(m - 0.45, y - reach * tilt, off - reach), K(m - 0.45, y + reach * tilt, off + reach)
        mast.sweep([(*a, 0.5), (*((a + b) / 2), 1.0), (*b, 0.5)], [(0.17 * math.cos(math.tau * q / 6), 0.17 * math.sin(math.tau * q / 6)) for q in range(6)], "Frost_Timber", mast.tint(0.4, 0.6))
        pts = [a + (b - a) * t for t in np.linspace(0.06, 0.94, 9)]
        mast.limb([(*(p - (0, 0.3, 0)), (0.12 if i in (0, 8) else rng.uniform(0.2, 0.34))) for i, p in enumerate(pts)], 6, "Frost_Cloth", mast.tint(0.6, 0.9))
        mast.icicles(pts[0] - (0, 0.5, 0), pts[-1] - (0, 0.5, 0), 16, 1.5)
        for p in (a, b):
            mast.rope(p, K(m, min(peak - 0.6, y + 3.0), off))
    # Shrouds with ratlines on both sides, stays fore and aft.
    head = K(m, min(peak - 1.0, 13.0), off)
    for s in (1, -1):
        feet = [K(p, top + RAIL_H, s * 3.35) for p in ((21.3, 22.0, 22.6) if s > 0 else (21.2, 22.1, 23.0))]
        for foot in feet:
            mast.rope(foot, head, r=0.05)
        for t in np.linspace(0.08, 0.72, 9):
            mast.rope(feet[0] + (head - feet[0]) * t, feet[-1] + (head - feet[-1]) * t, r=0.03)
    mast.rope(head, K(33.6, 6.4, 0) if bow else K(29.6, top + RAIL_H, 0), 0.5, 0.05, 6)
    mast.rope(head, K(18.4, 5.4, -3.4), 0.9, 0.05, 6)                  # a broken stay, frozen to a rib
    # What is left of the sails, frozen as the storm left them.
    if bow:
        dressing.sail(mast, K(m - 0.62, 10.75, off - 3.9), K(m - 0.62, 11.45, off + 3.7), (3.6, 4.5, 4.1, 3.3, 4.2, 2.4, 1.2, 1.9, 0.8), K(-0.75, 0, 0) - K(0, 0, 0), holes=((3, 3), (5, 2)))
        dressing.sail(mast, K(m - 0.6, 15.1, off - 2.5), K(m - 0.6, 14.85, off + 2.4), (2.4, 2.9, 1.6, 2.5, 2.7, 1.3), K(-0.5, 0, 0) - K(0, 0, 0), 0.62)
        dressing.cargo_net(None, mast, K(m - 0.45, 10.3, off - 4.1), 3.4)
    else:
        dressing.sail(mast, K(m - 0.6, 11.75, off - 3.5), K(m - 0.6, 8.95, off + 3.3), (5.6, 4.9, 5.4, 3.7, 2.9, 1.5, 0.9), K(-0.7, 0, 0) - K(0, 0, 0), holes=((2, 3), (3, 2)))
    for p, y in ((m + 0.42, 7.15),):                                   # a lantern the watch left burning
        mast.beam(K(m, y + 0.45, off), K(p + 0.2, y + 0.45, off), 0.09, 0.1, "Frost_Iron", mast.tint(0.4, 0.4))
        lantern(mast, K(p + 0.12, y, off), lamps, tag)
    for foot, s in ((21.2, -1), (22.6, 1), (23.0, -1)):                # rime on the shrouds
        a = K(foot, top + RAIL_H, s * 3.35)
        for t in np.linspace(0.18, 0.66, 5):
            q = a + (head - a) * t
            mast.icicles(q, q + (head - a) * 0.09, 2, 0.8, 0.045)
    out = [mast.build("ART_Mast_" + tag)] + lamps[-1:]

    boom = Bag(side, rng)
    heel, tip = K(m, PIVOT + 0.2, off + 0.3), K(lay.ANCHOR[0], PIVOT + 0.2, lay.ANCHOR[1])
    way = unit(tip - heel)
    boom.beam(heel, tip + way * 0.8, 0.36, 0.42, col=boom.tint(0.45, 0.8), taper=0.75)
    for t in (0.06, 0.5, 0.97):
        at = heel + (tip - heel) * t
        boom.beam(at - way * 0.12, at + way * 0.12, 0.46, 0.5, "Frost_Iron", boom.tint(0.4, 0.6))
    boom.rope(tip + way * 0.5 + (0, 0.2, 0), K(m, 11.3, off), r=0.05)
    boom.rope(heel + (tip - heel) * 0.5 + (0, 0.2, 0), K(m, 11.3, off), r=0.05)
    boom.icicles(heel + way, tip, 14, 0.8)
    out.append(boom.build("ART_Boom_%d" % half, K(m, PIVOT, off)))

    anchor = Bag(side, rng)
    ax, az = lay.ANCHOR_AT
    hang = np.array((ax, 0.0, az))
    e, n = way, np.cross(way, (0, 1.0, 0))
    iron = lambda tone=0.5, snow=0.7: anchor.tint(tone, snow)
    links = 11
    y0, y1 = 2.95, PIVOT
    for i in range(links):                                             # flat links, every other one turned
        y = y0 + (y1 - y0) * (i + 0.5) / links
        tall, wide = (y1 - y0) / links * 0.72, 0.13
        cross = e if i % 2 else n
        loop = [hang + (0, y + dy * tall, 0) + cross * dx * wide for dx, dy in ((-1, -0.5), (-0.6, -0.95), (0.6, -0.95), (1, -0.5), (1, 0.5), (0.6, 0.95), (-0.6, 0.95), (-1, 0.5))]
        for a, b in zip(loop, loop[1:] + loop[:1]):
            anchor.beam(a, b, 0.075, 0.075, "Frost_Iron", iron(0.5, 0.3), chamfer=0, up=np.cross(cross, (0, 1.0, 0)))
    gap = lay.REST_GAP
    anchor.sweep([(*(hang + (0, gap + 0.12, 0)), 1.15), (*(hang + (0, gap + 2.0, 0)), 0.85)], [(-0.16, -0.16), (0.16, -0.16), (0.16, 0.16), (-0.16, 0.16)], "Frost_Iron", iron(0.45), up=n)
    loop = [hang + (0, gap + 2.12 + math.sin(math.tau * q / 8) * 0.2, 0) + e * math.cos(math.tau * q / 8) * 0.2 for q in range(8)]
    for a, b in zip(loop, loop[1:] + loop[:1]):
        anchor.beam(a, b, 0.1, 0.1, "Frost_Iron", iron(), chamfer=0, up=n)
    anchor.limb([(*(hang + (0, gap + 1.75, 0) + n * t), r) for t, r in ((-0.85, 0.12), (-0.8, 0.09), (0.0, 0.13), (0.8, 0.09), (0.85, 0.12))], 6, col=anchor.tint(0.4, 0.8))   # wooden stock
    for s in (1, -1):
        arc = [(0.0, 0.10, 1.2), (0.34, 0.14, 1.05), (0.62, 0.36, 0.85), (0.80, 0.72, 0.6)]
        anchor.sweep([(*(hang + e * s * o + (0, gap + y, 0)), r) for o, y, r in arc], [(-0.15, -0.15), (0.15, -0.15), (0.15, 0.15), (-0.15, 0.15)], "Frost_Iron", iron(0.45), up=n)
        palm = [hang + e * s * o + (0, gap + y, 0) + n * d for o, y, d in ((0.60, 0.98, 0.0), (0.52, 0.62, 0.26), (0.60, 0.34, 0.12), (0.60, 0.34, -0.12), (0.52, 0.62, -0.26))]
        anchor.solid(palm, [p + e * s * 0.09 for p in palm], "Frost_Iron", iron(0.62))
        anchor.icicles(hang + e * s * 0.3 + (0, gap + 0.05, 0), hang + e * s * 0.62 + (0, gap + 0.25, 0), 4, 0.45, 0.05)
    out.append(anchor.build("ART_Anchor_%d" % half, (ax, PIVOT, az)))
    return out


# ------------------------------------------------------------------ quay, breakwater, town

def build_quay(side, tag, rng):
    bag = Bag(side, rng)
    x0, x1, z0, z1, y = lay.QUAY
    bag.block(x0 + 0.02, x1 - 0.02, -0.6, y, z0 - 0.5, z1 - 0.02, "Frost_Stone", bag.tint(0.45, 0.38))
    for i, x in enumerate(np.arange(x0, x1 - 0.1, 1.4)):               # coping stones along the edge
        if x < lay.QUAY_STAIRS[1] - 0.1 and x > lay.QUAY_STAIRS[0] - 0.1:
            continue
        bag.block(x + 0.02, min(x + 1.38, x1), y - 0.42, y + rng.uniform(0.02, 0.05), z1 - 0.85, z1 + 0.1, "Frost_Stone", bag.tint(0.68, 0.5), 0.06)
    for x in np.arange(-14.6, x1, 3.2):                                # fenders and frozen drips
        bag.beam((x, -0.4, z1 + 0.14), (x, y - 0.3, z1 + 0.14), 0.28, 0.28, col=bag.tint(0.4, 0.9), up=(1, 0, 0))
        bag.icicles((x + 0.4, y - 0.42, z1 + 0.05), (x + 2.8, y - 0.42, z1 + 0.05), 7, 1.1)
    # Stairs: ten steps over the hidden slope, between two stone cheeks.
    sx0, sx1, run = lay.QUAY_STAIRS
    for i in range(10):
        a = z1 + run * i / 10
        tread = y + (g.FOOT - y) * (i + 0.5) / 10 + 0.02
        bag.block(sx0 + 0.3, sx1 - 0.3, -0.5, tread, a - 0.05, a + run / 10, "Frost_Stone", bag.tint(0.62, 0.35), 0.04)
    ramp = [("Frost_Stone", sx0, sx0 + RAIL_T), ("Frost_Stone", sx1 - RAIL_T, sx1)]
    for mat, a, b in ramp:
        low = [(a, -0.5, z1 - 0.2), (b, -0.5, z1 - 0.2), (b, -0.5, z1 + run), (a, -0.5, z1 + run)]
        bag.solid(low, [(p[0], h + RAIL_H - 0.1, p[2]) for p, h in zip(low, (y, y, g.FOOT, g.FOOT))], mat, bag.tint(0.45, 0.0))
        c = (a + b) / 2
        bag.beam((c, y + RAIL_H - 0.03, z1 - 0.25), (c, g.FOOT + RAIL_H - 0.03, z1 + run + 0.05), RAIL_T + 0.14, 0.16, "Frost_Stone", bag.tint(0.7, 0.8))
    # Timber ramp at the other end.
    rz0, rz1, run = lay.QUAY_RAMP
    down = unit(np.array((run, g.FOOT - y, 0.0)))
    for i in range(16):
        t0, t1 = run * i / 16, run * (i + 0.93) / 16
        h0, h1 = (y + (g.FOOT - y) * t / run + 0.03 for t in (t0, t1))
        bag.flat([np.array(p) for p in ((x1 + t0, h0, rz0), (x1 + t0, h0, rz1 - 0.1), (x1 + t1, h1, rz1 - 0.1), (x1 + t1, h1, rz0))], "Frost_Timber", bag.tint(None, 0.4), (0, 1, 0), down, np.array((0, 0, 1.0)), TIMBER_TILE)
    for z, look in ((rz1 - RAIL_T, -1.0), (rz1, 1.0)):
        bag.flat([np.array(p) for p in ((x1, -0.4, z), (x1 + run, -0.4, z), (x1 + run, g.FOOT + RAIL_H - 0.08, z), (x1, y + RAIL_H - 0.08, z))], "Frost_Planks", bag.tint(0.42, 0.0), (0, 0, look), np.array((0, 1.0, 0)), np.array((1.0, 0, 0)), PLANK_TILE)
    bag.beam((x1 - 0.05, y + RAIL_H, rz1 - RAIL_T / 2), (x1 + run + 0.05, g.FOOT + RAIL_H, rz1 - RAIL_T / 2), RAIL_T + 0.12, 0.16, col=bag.tint(0.62, 0.8))
    for i in range(5):
        x = x1 + 0.1 + i * (run - 0.2) / 4
        h = y + (g.FOOT - y) * (x - x1) / run
        bag.beam((x, -0.4, rz1 + 0.03), (x, h + RAIL_H, rz1 + 0.03), 0.17, 0.17, col=bag.tint(0.35, 0.0), up=(1, 0, 0))
    objects = [bag.build("ART_Quay_" + tag)]

    solid = Bag(side, rng)
    for x in (-13.0, -6.5, 0.0, 5.0):                                  # bollards
        ring = [(math.cos(math.tau * q / 8), math.sin(math.tau * q / 8)) for q in range(8)]
        solid.sweep([(x, y - 0.1, z1 - 0.62, 0.17), (x, y + 0.36, z1 - 0.62, 0.15), (x, y + 0.42, z1 - 0.62, 0.24), (x, y + 0.56, z1 - 0.62, 0.2)], ring, "Frost_Iron", solid.tint(0.5, 0.9))
    for x, z, s, lift in ((4.0, z0 + 0.75, 1.1, 0.0), (5.25, z0 + 0.7, 1.0, 0.0), (4.5, z0 + 0.72, 0.85, 1.12), (-18.9, z0 + 0.7, 1.0, 0.0)):   # crates against the wall
        h = s / 2
        solid.block(x - h, x + h, y + lift, y + lift + s, z - h, z + h, "Frost_Timber", solid.tint(0.6, 0.9), 0.04)
        for dx in (-h, h):
            solid.beam((x + dx * 0.9, y + lift, z + h), (x + dx * 0.9, y + lift + s, z + h), 0.13, 0.09, col=solid.tint(0.4, 0.0), up=(1, 0, 0), chamfer=0)
        solid.beam((x - h * 0.8, y + lift + 0.1, z + h), (x + h * 0.8, y + lift + s - 0.1, z + h), 0.09, 0.13, col=solid.tint(0.4, 0.0), chamfer=0)
    objects.append(solid.build("ART_DecoSolid_Quay_" + tag))
    return objects


def lantern(bag, at, lamps, tag):
    """An iron cage round a flame; Godot puts a light at the empty."""
    x, y, z = at
    bag.block(x - 0.11, x + 0.11, y - 0.17, y + 0.17, z - 0.11, z + 0.11, "Frost_Glow", (1.0, bag.rng.random(), 0.0, 1.0))
    for dx, dz in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        bag.beam((x + dx * 0.13, y - 0.2, z + dz * 0.13), (x + dx * 0.13, y + 0.2, z + dz * 0.13), 0.05, 0.05, "Frost_Iron", bag.tint(0.3, 0.0), up=(1, 0, 0), chamfer=0)
    ring = lambda r, h: [(x + math.cos(math.tau * (q + 0.5) / 4) * r, h, z + math.sin(math.tau * (q + 0.5) / 4) * r) for q in range(4)]
    bag.solid(ring(0.26, y + 0.2), ring(0.07, y + 0.4), "Frost_Iron", bag.tint(0.4, 0.8))
    bag.solid(ring(0.22, y - 0.26), ring(0.22, y - 0.19), "Frost_Iron", bag.tint(0.4, 0.0))
    dressing.halo(bag, (x, y, z + 0.16), 3.4, 0.55)
    if tag:                                                            # None: too far off to light anything
        lamps.append(empty("FX_Lamp_%s_%02d" % (tag, len(lamps) + 1), at, bag.side))


def window(bag, x, y, z, w, h, lit=0.7):
    bag.face([(x - w / 2, y, z + 0.02), (x + w / 2, y, z + 0.02), (x + w / 2, y + h, z + 0.02), (x - w / 2, y + h, z + 0.02)], "Frost_Glow", (lit, bag.rng.random(), 1.0, 1.0), out=(0, 0, 1), uv=[(0, 0), (1, 0), (1, 1), (0, 1)])
    dressing.halo(bag, (x, y + h * 0.45, z + 0.3), 2.0 + w, 0.20)
    for dx in (-w / 2, 0.0, w / 2):
        bag.beam((x + dx, y - 0.05, z + 0.06), (x + dx, y + h + 0.05, z + 0.06), 0.08, 0.1, col=bag.tint(0.4, 0.0), up=(0, 0, 1), chamfer=0)
    for dy in (0.0, h / 2, h):
        bag.beam((x - w / 2 - 0.05, y + dy, z + 0.06), (x + w / 2 + 0.05, y + dy, z + 0.06), 0.1, 0.08 if dy else 0.14, col=bag.tint(0.4, 0.9), chamfer=0)


def house(bag, x0, x1, base, eaves, ridge, front, back, stone, doors=(), windows=(), chimney=None, hoist=False):
    """A gable-fronted warehouse facing south: stone or tarred planks between posts, snow-laden roof."""
    mid = (x0 + x1) / 2
    up, east = np.array((0, 1.0, 0)), np.array((1.0, 0, 0))
    wall = bag.tint(bag.rng.uniform(0.4, 0.6), 0.0)
    boards = bag.tint(bag.rng.uniform(0.4, 0.7), 0.0, 0.0 if bag.rng.random() < 0.35 else 1.0)
    lower = [np.array(p) for p in ((x0, base, front), (x1, base, front), (x1, eaves, front), (x0, eaves, front))]
    bag.flat(lower, "Frost_Stone" if stone else "Frost_Planks", wall if stone else boards, (0, 0, 1), east, up, PLANK_TILE)
    bag.flat([np.array(p) for p in ((x0, eaves, front), (x1, eaves, front), (mid, ridge, front))], "Frost_Planks", boards, (0, 0, 1), east, up, PLANK_TILE)
    for x, look in ((x0, -1.0), (x1, 1.0)):
        bag.flat([np.array(p) for p in ((x, base, front), (x, base, back), (x, eaves, back), (x, eaves, front))], "Frost_Stone" if stone else "Frost_Planks", wall if stone else boards, (look, 0, 0), np.array((0, 0, 1.0)), up, PLANK_TILE)
    for x in (x0 + 0.12, x1 - 0.12):
        bag.beam((x, base, front + 0.04), (x, eaves, front + 0.04), 0.26, 0.2, "Frost_Stone" if stone else "Frost_Timber", bag.tint(0.35, 0.0), up=(0, 0, 1))
    bag.beam((x0, eaves, front + 0.05), (x1, eaves, front + 0.05), 0.2, 0.26, col=bag.tint(0.35, 0.9))
    for x, s in ((x0, 1.0), (x1, -1.0)):                               # roof: slab of snow over rafters
        reach = 0.45
        fall = (ridge - eaves) / (mid - x0)
        ends = [(x - s * reach, eaves - reach * fall), (mid, ridge)]
        for y_off, thick, mat, col, over in ((0.0, 0.18, "Frost_Timber", bag.tint(0.3, 0.0), 0.4), (0.18, bag.rng.uniform(0.26, 0.4), "Frost_Snow", bag.tint(0.6, 1.0), 0.48)):
            low = [(px, py + y_off, z) for (px, py), z in ((ends[0], front + over), (ends[1], front + over), (ends[1], back), (ends[0], back))]
            bag.solid(low, [(px, py + thick, pz) for px, py, pz in low], mat, col)
        bag.icicles((x - s * (reach + 0.02), ends[0][1] + 0.1, front + 0.4), (x - s * (reach + 0.02), ends[0][1] + 0.1, front - 1.5), 4, 0.8)
        bag.icicles((x, eaves + 0.05, front + 0.42), (mid, ridge + 0.05, front + 0.42), 6, 0.5)
    for x, w, h in doors:
        z = front + 0.05
        bag.flat([np.array(p) for p in ((x - w / 2, base, z), (x + w / 2, base, z), (x + w / 2, base + h, z), (x - w / 2, base + h, z))], "Frost_Planks", bag.tint(0.7, 0.0), (0, 0, 1), east, up, PLANK_TILE)
        for dx in (-w / 2, 0.0, w / 2):
            bag.beam((x + dx, base, z + 0.03), (x + dx, base + h, z + 0.03), 0.16 if dx else 0.07, 0.12, col=bag.tint(0.35, 0.0), up=(0, 0, 1))
        bag.beam((x - w / 2 - 0.15, base + h, z + 0.05), (x + w / 2 + 0.15, base + h, z + 0.05), 0.2, 0.24, col=bag.tint(0.4, 0.9))
        for y in (base + h * 0.25, base + h * 0.75):
            bag.beam((x - w / 2 + 0.1, y, z + 0.02), (x + w / 2 - 0.1, y, z + 0.02), 0.06, 0.12, "Frost_Iron", bag.tint(0.4, 0.0), chamfer=0)
    for x, y, w, h in windows:
        window(bag, x, y, front, w, h, bag.rng.uniform(0.55, 0.85))
    if chimney is not None:
        bag.block(chimney - 0.45, chimney + 0.45, eaves, ridge + 1.3, front - 3.4, front - 2.5, "Frost_Stone", bag.tint(0.4, 1.0), 0.08)
    if hoist:                                                          # loft beam with a hook for hauling cargo up
        y = ridge - 0.75
        bag.beam((mid, y, front - 0.5), (mid, y, front + 1.5), 0.26, 0.3, col=bag.tint(0.4, 0.9))
        bag.beam((mid, y - 0.2, front + 1.1), (mid, y - 0.2, front + 1.45), 0.2, 0.3, "Frost_Iron", bag.tint(0.4, 0.3))
        bag.rope((mid, y - 0.3, front + 1.27), (mid, y - 2.1, front + 1.27))
        bag.beam((mid, y - 2.35, front + 1.27), (mid, y - 2.05, front + 1.27), 0.14, 0.14, "Frost_Iron", bag.tint(0.4, 0.0), up=(1, 0, 0))


def crane(bag, x, z, base, tall, tip):
    """Timber harbour crane: braced post, jib and rope."""
    head = np.array((x, base + tall, z))
    for dx, dz in ((-1.6, -1.2), (1.6, -1.2), (0.0, 1.9)):
        bag.beam((x + dx, base - 1.0, z + dz), (x + dx * 0.12, base + tall * 0.72, z + dz * 0.12), 0.34, 0.34, col=bag.tint(0.35, 0.3))
    bag.beam((x, base - 1.0, z), head, 0.5, 0.5, col=bag.tint(0.4, 0.4), up=(1, 0, 0))
    tip = np.asarray(tip, float)
    foot = np.array((x, base + tall * 0.6, z))
    bag.beam(foot, tip, 0.36, 0.4, col=bag.tint(0.45, 0.8), taper=0.7)
    bag.beam(foot + (tip - foot) * 0.5, head, 0.16, 0.16, col=bag.tint(0.4, 0.5))
    bag.rope(head, tip, r=0.06)
    bag.rope(tip, tip - (0, 4.5, 0), r=0.06)
    bag.beam(tip - (0, 4.9, 0), tip - (0, 4.4, 0), 0.3, 0.3, "Frost_Iron", bag.tint(0.4, 0.3), up=(1, 0, 0))
    bag.icicles(foot + (tip - foot) * 0.3, tip, 10, 1.4, 0.1)


BACK_HOUSES = ((-24, -56), (-15.5, -60), (-6.5, -55), (0.5, -62), (8.5, -57), (-19, -70), (-9, -73), (4, -76), (-24, -49), (5, -51))


def build_town(rng):
    """The north shore: warehouses behind the quay, the hillside above them, two cranes."""
    lamps = []
    bag = Bag(1.0, rng)
    z, y = lay.QUAY[2], lay.QUAY[4]
    house(bag, -24.0, -17.6, -0.4, 5.8, 9.6, z, -44, True, doors=((-22.3, 1.7, 2.5),), windows=((-19.0, y + 1.7, 1.0, 1.0), (-20.8, 6.6, 1.1, 1.2)), chimney=-22.6)
    house(bag, -17.6, -12.4, y, 6.6, 11.2, z, -46, False, doors=((-15.0, 2.6, 2.9),), windows=((-15.0, 7.4, 1.2, 1.3),), hoist=True)
    house(bag, -12.4, -6.4, y, 6.0, 9.6, z, -43, True, doors=((-11.1, 1.6, 2.4),), windows=((-9.3, y + 1.2, 1.2, 1.3), (-7.5, y + 1.2, 1.0, 1.3), (-9.9, 6.7, 1.0, 1.1)), chimney=-8.0)
    house(bag, -6.4, 2.6, y, 6.5, 12.0, z, -47, False, doors=((-1.9, 3.4, 3.1),), windows=((-5.2, y + 1.4, 0.9, 1.2), (1.4, y + 1.4, 0.9, 1.2), (-3.1, 7.2, 0.9, 1.3), (-0.7, 7.2, 0.9, 1.3)), hoist=True)
    house(bag, 2.6, 9.4, y, 6.1, 9.9, z, -43, True, doors=((7.6, 1.6, 2.4),), windows=((3.4, 5.0, 0.9, 0.9), (6.0, 6.8, 1.0, 1.1)), chimney=3.9)
    house(bag, 9.4, 14.0, -0.4, 6.6, 10.4, z, -45, False, windows=((11.7, 7.2, 0.9, 1.1),))
    # A lean-to behind the ramp (a solid block in the greybox).
    x0, x1 = lay.QUAY[1], lay.QUAY[1] + lay.QUAY_RAMP[2]
    low = [(x0, -0.4, z - 0.1), (x1, -0.4, z - 0.1), (x1, -0.4, lay.QUAY_RAMP[0]), (x0, -0.4, lay.QUAY_RAMP[0])]
    bag.solid(low, [(p[0], h, p[2]) for p, h in zip(low, (6.4, 6.4, 3.4, 3.4))], "Frost_Stone", bag.tint(0.5, 0.0))
    for lift, thick, over, mat, snow in ((0.0, 0.12, 0.12, "Frost_Timber", 0.0), (0.12, 0.16, 0.16, "Frost_Snow", 1.0)):
        slab = [(x0 - 0.1, 6.45 + lift, z), (x1 + 0.1, 6.45 + lift, z), (x1 + 0.1, 3.45 + lift - over * 1.5, lay.QUAY_RAMP[0] + over), (x0 - 0.1, 3.45 + lift - over * 1.5, lay.QUAY_RAMP[0] + over)]
        bag.solid(slab, [(px, py + thick, pz) for px, py, pz in slab], mat, bag.tint(0.5, snow))
    bag.icicles((x0, 3.35, lay.QUAY_RAMP[0] + 0.12), (x1, 3.35, lay.QUAY_RAMP[0] + 0.12), 12, 0.7)
    for x in (-19.4, -10.0, -4.2, 0.6, 6.4):                      # lanterns on brackets
        bag.beam((x, 5.25, z), (x, 5.25, z + 0.6), 0.1, 0.12, "Frost_Iron", bag.tint(0.4, 0.4))
        lantern(bag, (x, 4.85, z + 0.55), lamps, "N")
    poles = (-15.6, -8.9, -2.4, 4.6)                                    # lantern line over the quay, high over everyone's head
    for x in poles:
        dressing.pole(bag, (x, y - 0.1, z + 0.28), 6.1, 0.08)
    for a, b in zip(poles, poles[1:]):
        dressing.garland(bag, (a, y + 5.75, z + 0.28), (b, y + 5.75, z + 0.28), 0.8, 4)
    dressing.flag(bag, (poles[0], y + 6.0, z + 0.28), 2.0, 0.7)
    dressing.flag(bag, (poles[3], y + 6.0, z + 0.28), 2.0, 0.7)
    objects = [bag.build("ART_Quayside")]

    back = Bag(1.0, rng)
    xs, zs = np.linspace(-62, 22, 15), np.linspace(-42, -96, 9)
    lift = nature.town_lift
    for a, b in zip(xs, xs[1:]):
        for c, d in zip(zs, zs[1:]):
            q = [(a, lift(a, c), c), (b, lift(b, c), c), (b, lift(b, d), d), (a, lift(a, d), d)]
            for tri in ((0, 1, 2), (0, 2, 3)):
                back.face([q[i] for i in tri], "Frost_Snow", back.tint(None, 1.0), out=(0, 1, 0))
    for x, zz, w, h in ((-24, -56, 6, 4.4), (-15.5, -60, 7, 4.8), (-6.5, -55, 6, 4.6), (0.5, -62, 8, 5.2), (8.5, -57, 6, 4.4), (-19, -70, 6, 4.4), (-9, -73, 7, 5), (4, -76, 7, 5)):
        base = lift(x, zz)
        house(back, x - w / 2, x + w / 2, base - 1.5, base + h, base + h + w * 0.62, zz, zz - 6, rng.random() < 0.5,
              windows=((x - w * 0.24, base + 1.6, 1.1, 1.5), (x + w * 0.24, base + 1.6, 1.1, 1.5), (x, base + h + 0.5, 1.0, 1.2)), chimney=x + w * 0.2)
    crane(back, -24.0, -49.0, 3.0, 17.0, (-19.0, 23.5, -40.0))
    crane(back, 5.0, -51.0, 3.0, 15.0, (11.0, 20.5, -44.0))
    objects.append(back.build("ART_Hillside"))
    return objects + lamps


def me_module():
    return sys.modules[__name__]


def build_breakwater(rng):
    """The south shore, written as if it were north and turned: a stepped sea wall with frozen breakers over it."""
    lamps = []
    bag = Bag(-1.0, rng)
    z, y = lay.QUAY[2], lay.QUAY[4]
    for front, base, top, wide in ((z, -0.4, 6.4, 1.9), (z - 1.45, 5.5, 8.6, 2.3), (z - 2.8, 7.5, 10.6, 2.8)):
        x = -29.0
        while x < 19.0:
            w = min(wide * rng.uniform(0.8, 1.25), 19.4 - x)
            step = (top - base) / (3 if base < 0 else 2)
            for i in range(3 if base < 0 else 2):
                shift = (i % 2) * wide * 0.5
                bag.block(x + shift + 0.02, x + shift + w - 0.02, base + i * step, base + (i + 1) * step - 0.03, front - 1.8, front + rng.uniform(-0.05, 0.06), "Frost_Stone", bag.tint(rng.uniform(0.3, 0.7), 0.9), 0.07)
            x += w
        bag.icicles((-28, top - 0.1, front + 0.03), (18, top - 0.1, front + 0.03), 46, 1.5, 0.1)
    x0, x1 = lay.QUAY[1], lay.QUAY[1] + lay.QUAY_RAMP[2]
    low = [(x0, -0.4, z - 0.1), (x1, -0.4, z - 0.1), (x1, -0.4, lay.QUAY_RAMP[0]), (x0, -0.4, lay.QUAY_RAMP[0])]
    bag.solid(low, [(p[0], h, p[2]) for p, h in zip(low, (6.5, 6.5, 3.5, 3.5))], "Frost_Stone", bag.tint(0.5, 0.9))
    for x in (-26.5, -21.0, -15.5, -9.0, -2.5, 3.5, 10.0, 15.5):       # buttresses
        bag.solid([(x - 0.7, -0.4, z), (x + 0.7, -0.4, z), (x + 0.7, -0.4, z + 0.16), (x - 0.7, -0.4, z + 0.16)], [(x - 0.5, 6.2, z), (x + 0.5, 6.2, z), (x + 0.5, 6.2, z + 0.05), (x - 0.5, 6.2, z + 0.05)], "Frost_Stone", bag.tint(0.65, 0.8))
    # Waves that froze as they broke over the wall.
    x = -25.5
    while x < 17.0:
        size = 0.2 + 2.6 * smooth(-0.25, 0.45, nz(x, 0.0, 0.13, 3.0)) + rng.uniform(-0.2, 0.5)
        lean, broad = rng.uniform(-1.1, 1.1), rng.uniform(0.75, 1.5) * (0.8 + 0.18 * size)
        out = 0.6 + 0.55 * size                                        # the big ones curl furthest over the wall
        pts = [(x, 6.0, z - 6.0, 1.9 * broad), (x + lean * 0.2, 9.6 + 0.7 * size, z - 5.2, 1.6 * broad), (x + lean * 0.5, 10.6 + 1.5 * size, z - 4.0, 1.15 * broad),
               (x + lean * 0.8, 10.9 + 1.8 * size, z - 4.0 + out, 0.7 * broad), (x + lean, 10.5 + 1.6 * size, z - 4.0 + 1.9 * out, 0.3 * broad), (x + lean * 1.1, 9.9 + 1.4 * size, z - 4.0 + 2.4 * out, 0.05)]
        bag.sweep(pts, [(-0.75, -0.6), (0.75, -0.6), (0.9, 0.1), (0.3, 0.7), (-0.3, 0.7), (-0.9, 0.1)], "Frost_Ice", bag.tint(rng.uniform(0.45, 0.8), 0.5))
        bag.icicles((x + lean * 0.8, 10.5 + 1.7 * size, z - 4.0 + out), (x + lean, 10.3 + 1.6 * size, z - 4.0 + 1.9 * out), 4, 0.6 + 0.5 * size, 0.1)
        x += broad * rng.uniform(1.1, 1.8)
    for x in (-17.0, -6.0, 5.6):                                       # lanterns on brackets, as on the quay
        bag.beam((x, 5.25, z), (x, 5.25, z + 0.6), 0.1, 0.12, "Frost_Iron", bag.tint(0.4, 0.4))
        lantern(bag, (x, 4.85, z + 0.55), lamps, "S")
    top1 = 6.4
    posts = (-26.0, -20.4, -14.8, -9.2, -3.6, 2.0, 7.6)
    for x in posts:                                                    # a line of lanterns along the first step of the wall
        dressing.pole(bag, (x, top1 - 0.1, z - 0.55), 2.5)
    for a, b in zip(posts, posts[1:]):
        dressing.garland(bag, (a, top1 + 2.35, z - 0.55), (b, top1 + 2.35, z - 0.55), 0.7, 4)
    for x in (posts[0], posts[3], posts[6]):
        dressing.flag(bag, (x, top1 + 3.6, z - 0.55), 2.0, 0.7, red=x != posts[3])
        dressing.pole(bag, (x, top1 + 2.4, z - 0.55), 1.7, 0.05)
    dressing.net_drape(bag, -13.8, -10.4, 5.9, 3.3, z + 0.1)
    dressing.net_drape(bag, -1.4, 1.8, 5.7, 3.4, z + 0.1)
    for x, turn, red in ((-23.4, 0.05, True), (-11.6, -0.06, False), (5.0, 0.04, True)):
        dressing.rowing_boat(bag, (x, 8.6, z - 2.1), 3.6, turn, 0.55, red)
    for x in (-24.6, -18.2, -5.8, 6.9):                                # mooring rings and iron ladders
        for q in range(6):
            t0, t1 = math.tau * q / 6, math.tau * (q + 1) / 6
            bag.beam((x + math.cos(t0) * 0.24, 4.1 + math.sin(t0) * 0.24, z + 0.12), (x + math.cos(t1) * 0.24, 4.1 + math.sin(t1) * 0.24, z + 0.12), 0.07, 0.07, "Frost_Iron", bag.tint(0.5, 0.4), chamfer=0)
    dressing.turret(me_module(), bag, -21.5, z - 7.6, 9.4, 7.4, lamps)
    dressing.tall_ship(me_module(), bag, -6.0, z - 17.0, 19.0, ((-4.5, 21.5), (3.4, 18.5)), lamps)
    dressing.tall_ship(me_module(), bag, 13.5, z - 24.0, 16.0, ((-3.0, 19.0), (3.2, 23.0)), lamps)
    return [bag.build("ART_SeaWall")] + lamps


def build_lighthouse(rng):
    """Leaning a little toward the harbour. ART_Beam's origin is the lamp; UV y runs from -1 to 1 along it."""
    bag = Bag(1.0, rng)
    x, z = lay.LIGHTHOUSE
    base, top = 11.0, 34.0
    at = lambda y: (x - 0.055 * (y - base), z + 0.03 * (y - base))
    ring = [(math.cos(math.tau * (q + 0.5) / 8), math.sin(math.tau * (q + 0.5) / 8)) for q in range(8)]
    tower = [(base, 3.6), (16.5, 3.1), (17.2, 2.7), (21.0, 2.5), (25.0, 2.28), (29.0, 2.08), (32.5, 1.92)]
    for i, (a, b) in enumerate(zip(tower, tower[1:])):
        red = i in (3, 5)
        bag.sweep([(at(a[0])[0], a[0], at(a[0])[1], a[1]), (at(b[0])[0], b[0], at(b[0])[1], b[1])], ring, "Frost_Stone", bag.tint(0.75 if not red else 0.6, 0.6, 0.0 if red else 1.0), up=(0, 0, 1), caps=False)
    for y, r, h in ((17.0, 3.0, 0.35), (32.4, 2.75, 0.4)):
        cx, cz = at(y)
        bag.sweep([(cx, y, cz, r * 0.85), (cx, y + h, cz, r)], ring, "Frost_Stone", bag.tint(0.55, 1.0), up=(0, 0, 1))
    cx, cz = at(33.0)
    for q in range(8):                                                 # gallery rail and lamp room posts
        a, b = ring[q], ring[(q + 1) % 8]
        bag.beam((cx + a[0] * 2.55, 32.7, cz + a[1] * 2.55), (cx + a[0] * 2.55, 33.9, cz + a[1] * 2.55), 0.12, 0.12, "Frost_Iron", bag.tint(0.4, 0.0), up=(1, 0, 0), chamfer=0)
        bag.beam((cx + a[0] * 2.55, 33.9, cz + a[1] * 2.55), (cx + b[0] * 2.55, 33.9, cz + b[1] * 2.55), 0.12, 0.12, "Frost_Iron", bag.tint(0.4, 0.8), chamfer=0)
        bag.beam((cx + a[0] * 1.35, 32.7, cz + a[1] * 1.35), (cx + a[0] * 1.35, 35.6, cz + a[1] * 1.35), 0.2, 0.2, "Frost_Iron", bag.tint(0.4, 0.0), up=(1, 0, 0), chamfer=0)
    bag.sweep([(cx, 32.8, cz, 1.2), (cx, 35.5, cz, 1.2)], ring, "Frost_Glow", (1.0, 0.0, 0.0, 1.0), up=(0, 0, 1))
    bag.sweep([(cx, 35.5, cz, 1.9), (cx, 36.4, cz, 1.35), (cx, 38.2, cz, 0.12)], ring, "Frost_Stone", bag.tint(0.5, 0.9, 0.0), up=(0, 0, 1))
    bag.icicles((cx - 1.8, 35.5, cz + 1.0), (cx + 1.8, 35.5, cz + 1.0), 12, 1.0, 0.1)
    for y in (20.0, 26.5):
        px, pz = at(y)
        bag.beam((px - 0.2, y, pz + 2.35), (px - 0.2, y + 1.6, pz + 2.25), 0.8, 0.2, "Frost_Glow", (0.6, 0.3, 0.0, 1.0), up=(0, 0, 1), chamfer=0)
    lamp = (cx, 34.2, cz)
    beam = Bag(1.0)
    for sign in (-1.0, 1.0):
        steps = np.linspace(0.02, 1.0, 9)
        for a, b in zip(steps, steps[1:]):
            pts = [(cx + sign * a * 60, 34.2, cz - 1), (cx + sign * b * 60, 34.2, cz - 1), (cx + sign * b * 60, 34.2, cz + 1), (cx + sign * a * 60, 34.2, cz + 1)]
            beam.face(pts, "Frost_Beam", (1.0, 1.0, 1.0, 1.0), out=(0, 1, 0), uv=[(0, sign * a), (0, sign * b), (1, sign * b), (1, sign * a)])
    return [bag.build("ART_Lighthouse"), beam.build("ART_Beam", lamp)]


def build_sea(rng):
    """Open water past the breakwater, drift ice, icebergs, and mountains on the landward side."""
    bag = Bag(1.0, rng)
    radii = (30.0, 60.0, 110.0, 200.0, 420.0)
    for a, b in zip(radii, radii[1:]):
        for i in range(48):
            p, q = math.tau * i / 48, math.tau * (i + 1) / 48
            bag.face([(math.cos(t) * r, -1.2, math.sin(t) * r) for r, t in ((a, p), (b, p), (b, q), (a, q))], "Frost_Sea", (0.5, 0.5, 0.0, 1.0), out=(0, 1, 0))
    sea = bag.build("ART_Sea")
    ice = Bag(1.0, rng)
    for _ in range(70):
        a, r = rng.uniform(0.15, math.pi - 0.15), rng.uniform(56, 170)
        size, x, z = rng.uniform(1.5, 6.0), math.cos(a) * r, math.sin(a) * r
        turn, n = rng.uniform(0, 6), rng.integers(5, 8)
        ring = [(x + math.cos(turn + math.tau * i / n) * size * rng.uniform(0.7, 1.1), z + math.sin(turn + math.tau * i / n) * size * rng.uniform(0.7, 1.1)) for i in range(n)]
        ice.solid([(px, -1.4, pz) for px, pz in ring], [(px, -0.7, pz) for px, pz in ring], "Frost_Snow", ice.tint(0.5, 1.0))
    for a, r, wide, tall in ((1.95, 95, 17, 30), (1.28, 120, 26, 40), (0.72, 150, 24, 34), (2.45, 135, 30, 36), (1.62, 190, 34, 52), (1.02, 88, 9, 17)):
        x, z = math.cos(a) * r, math.sin(a) * r
        ice.lump_here(valley.placed_boulder(rng, x, -3.0, z, wide, tall, 14), "Frost_Berg", ice.tint(0.6, 0.8))
        ice.lump_here(valley.placed_boulder(rng, x + wide * 0.8, -3.0, z + 4, wide * 0.55, tall * 0.45, 11), "Frost_Berg", ice.tint(0.5, 0.8))
    return [sea, ice.build("ART_DriftIce")]


def main():
    root = sys.argv[sys.argv.index("--") + 1]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rng = np.random.default_rng(61)
    me = sys.modules[__name__]
    groups = {"floor": build_floor(), "sheets": [build_sheet(n, h) for n in lay.SHEETS for h in (1, 2)]}
    for side, tag in ((1.0, "E"), (-1.0, "W")):
        groups["cliffs" + tag] = nature.build_wall(me, side, tag, rng)
        groups["ridges" + tag] = build_ridges(side, tag, rng)
        groups["ship" + tag] = build_ship(side, tag, rng)
        groups["quay" + tag] = build_quay(side, "N" if side > 0 else "S", rng)
    groups.update(town=build_town(rng), breakwater=build_breakwater(rng), lighthouse=build_lighthouse(rng), sea=build_sea(rng))
    keep_off = [(19.0, -39.5, 5.5)] + [(x, z - 3, 5.0) for x, z in BACK_HOUSES] + [(x, z - 4, 4.0) for x, z in BACK_HOUSES]
    groups.update(land=nature.build_land(me, rng), firs=nature.build_firs(me, rng, keep_off), mountains=nature.build_mountains(me, rng))
    everything = [o for group in groups.values() for o in group]
    names = [o.name for o in everything]
    moving = ["ART_ThinIce_%s_%d" % (n, h) for n in "AB" for h in (1, 2)] + ["ART_%s_%d" % (n, h) for n in ("Anchor", "Boom") for h in (1, 2)] + ["ART_Beam"]
    assert all(n in names for n in moving) and len(names) == len(set(names)), "a moving piece is missing or a name is used twice"
    k.export(os.path.join(root, "assets", "environments", "frostbound_harbour", "harbour_art.glb"), everything)
    print("ART_REPORT " + json.dumps({n: k.triangles(o) for n, o in groups.items()}), sum(k.triangles(o) for o in groups.values()))


if __name__ == "__main__":
    main()
