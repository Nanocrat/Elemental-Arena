"""Verdant Valley art: the visible world over the hidden greybox (same layout module, so they line up).

Run:
  blender -b --factory-startup --python tools/blender/verdant_valley/art.py -- <project_root>
Writes assets/environments/verdant_valley/verdant_art.glb. Materials are named only; shaders and
textures are assigned in Godot (scripts/arena/verdant_valley/verdant_art.gd). ART_DecoSolid* meshes get collision.
"""

import json
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector, noise

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import greybox as g  # noqa: E402
import kit as k  # noqa: E402

FALL_X, FALL_HALF = -5.0, 2.6                                    # waterfall centre and half width
PATHS = (((8.0, 34.0), (4.0, 25.0), (-1.0, 17.0), (-8.0, 13.2)), ((-1.0, 17.0), (6.0, 11.5), (14.0, 11.5), (20.4, 9.0)),
         ((-25.0, 13.2), (-29.0, 17.5), (-31.3, 15.5)), ((20.4, -18.0), (14.0, -21.0), (4.0, -20.0), (0.0, -30.0)))


def nz(x, z, f, seed=0.0):
    return noise.noise(Vector((x * f, z * f, seed)))


# ------------------------------------------------------------------ ground

def path_weight(x, z):
    d = min(g.closest_on(p, x, z)[0] for p in PATHS)
    width = 1.35 + 0.7 * nz(x, z, 0.35, 5.0)
    return max(0.0, min(1.0, (width + 0.5 - d) / 1.0))


def build_ground():
    step, half = 0.5, 44.0
    n = int(half * 2 / step) + 1
    bm = bmesh.new()
    layer = bm.loops.layers.float_color.new("Col")
    grid, colour = {}, {}
    for iz in range(n):
        for ix in range(n):
            x, z = -half + ix * step, -half + iz * step
            if not g.inside_bowl(x, z) and g.closest_on(g.CLIFF_FOOT, x, z, True)[0] > 2.5 and not (z > 30 and g.closest_on(g.RIVER, x, z)[0] < 8):
                continue
            v = bm.verts.new(k.to_blender(x, g.height(x, z), z))
            grid[ix, iz] = v
            river = g.closest_on(g.RIVER, x, z)[0]
            pool = (math.hypot((x - g.POOL[0]) / g.POOL[2], (z - g.POOL[1]) / g.POOL[3]) - 1.0) * g.POOL[3] + g.BED_HALF
            wet = min(river, pool) + 0.6 * nz(x, z, 0.5, 2.0)
            pebble = max(0.0, min(1.0, (4.5 - wet) / 0.7))
            path = path_weight(x, z)
            trunk = math.hypot(x - g.TREE[0], z - g.TREE[1])
            path = max(path, max(0.0, min(1.0, (5.2 + 1.5 * nz(x, z, 0.4, 7.0) - trunk) / 1.5)) * 0.8)
            foot = g.closest_on(g.CLIFF_FOOT, x, z, True)[0]
            shade = 0.45 * max(0.0, 1 - foot / 2.5) + (0.5 if wet < 2.6 else 0.0)
            path *= 1 - pebble
            colour[v] = ((1 - path) * (1 - pebble), path, pebble, 1.0 - min(shade, 0.8))
    for (ix, iz), v in grid.items():
        a, b, c = grid.get((ix + 1, iz)), grid.get((ix, iz + 1)), grid.get((ix + 1, iz + 1))
        if a and b and c:
            for tri in ((v, b, a), (a, b, c)):
                f = bm.faces.new(tri)
                for loop in f.loops:
                    loop[layer] = colour[loop.vert]
    ob = k.new_object("ART_Ground", bm, "Verdant_Ground", smooth=True)
    ob.data.color_attributes.active_color_index = 0
    return ob


# ------------------------------------------------------------------ cliffs

def cliff_frames():
    """For each cliff segment: start point, unit tangent, outward normal, length, tops at both ends."""
    for i in range(len(g.CLIFF_LINE) - 1):
        (ax, az), (bx, bz) = g.CLIFF_LINE[i], g.CLIFF_LINE[i + 1]
        length = math.hypot(bx - ax, bz - az)
        t = ((bx - ax) / length, (bz - az) / length)
        yield (ax, az), t, (t[1], -t[0]), length


def crag(rng, centre, half, yaw):
    """A cut boulder stretched to a buttress block (half sizes along, up, out), fine edges knocked off."""
    bm = k.boulder(rng, 13)
    c, s = math.cos(-yaw), math.sin(-yaw)
    for v in bm.verts:
        px, py = v.co.x * half[0], v.co.y * half[2]
        v.co = Vector((px * c - py * s, px * s + py * c, v.co.z * half[1])) + k.to_blender(*centre)
    return bm


def cliff_top(x, z):
    return g.CLIFF_TOP + 3.0 * nz(x, z, 0.08, 9.0)


def build_cliffs(rng):
    """Stacked fractured blocks whose fronts hug the flat collision face low down and break up higher."""
    parts, colours, objects, ivy, rims = [], [], [], k.Cards(), []

    def add(bm, tint):
        parts.append(bm)
        colours.append((tint, rng.random(), 0.0, 1.0))

    for index, ((ax, az), t, out, length) in enumerate(cliff_frames()):
        yaw = math.atan2(t[1], t[0])
        s = -1.2
        while s < length + 0.4:
            # One buttress: a leaning stack of 2-4 slabs that narrows and steps back as it climbs.
            w = rng.choice([rng.uniform(1.6, 2.6), rng.uniform(3.0, 4.6), rng.uniform(4.6, 6.4)], p=[0.35, 0.4, 0.25])
            mid = s + w / 2
            x, z = ax + t[0] * mid, az + t[1] * mid
            top = cliff_top(x, z) + rng.uniform(-3.4, 1.8)
            fall = abs(x - FALL_X) < FALL_HALF + 1.2 and z < -30.0
            if fall:
                top = cliff_top(FALL_X, -40.0) - 1.4 + rng.uniform(-0.3, 0.2)
            y = -2.0
            bulge = rng.uniform(-0.7, 0.9)
            tint = rng.uniform(0.25, 0.75)
            wide, turn = w * 1.25, yaw + rng.uniform(-0.05, 0.05)
            while y < top - 0.4:
                low = y < 3.0
                h = rng.uniform(4.6, 9.5) if low else rng.uniform(2.6, 8.0)
                if top - y - h < 2.2:
                    h = top - y
                lean = -0.2 + (y + h / 2 + 2.0) / 18.0 * 2.7
                push = rng.uniform(-0.05, 0.22) if low else bulge + rng.uniform(-0.55, 0.55)
                if fall:
                    push = -1.0 + rng.uniform(-0.25, 0.25)
                depth = 4.4
                off = lean - push + depth / 2
                if low and rng.random() < 0.45:                  # low crags keep their faces on the collision wall
                    add(crag(rng, (x + out[0] * (lean + 1.7), y + h / 2, z + out[1] * (lean + 1.7)), (wide * 0.7, h * 0.74, 2.15), turn), tint + rng.uniform(-0.15, 0.15))
                    add(k.chunk((x + out[0] * (off + 0.45), y + h / 2, z + out[1] * (off + 0.45)), (wide, h * 1.1, depth), turn, rng, bevel=0.4, jitter=0.05), tint - 0.1)
                elif low or rng.random() < 0.35:
                    add(k.chunk((x + out[0] * off, y + h / 2, z + out[1] * off), (wide, h * 1.1, depth), turn, rng, bevel=min(wide, h) * (0.12 if low else 0.2),
                                jitter=0.06 if low else 0.15, tilt=0.02 if low else 0.08), tint + rng.uniform(-0.15, 0.15))
                else:                                            # a crag: broken faces at every angle
                    add(crag(rng, (x + out[0] * off, y + h / 2, z + out[1] * off), (wide * 0.66, h * 0.72, depth * 0.62), turn), tint + rng.uniform(-0.15, 0.15))
                if not low and not fall:
                    for _ in range(rng.integers(0, 3)):              # broken flakes against the face
                        fh, fw = rng.uniform(1.2, 3.4), rng.uniform(0.7, 1.7)
                        fs, fy = rng.uniform(-w / 2, w / 2), y + rng.uniform(0.0, max(h - fh, 0.1))
                        fo = -0.2 + (fy + fh / 2 + 2.0) / 18.0 * 2.7 - push + rng.uniform(-0.1, 0.25)
                        add(k.chunk((x + t[0] * fs + out[0] * fo, fy + fh / 2, z + t[1] * fs + out[1] * fo), (fw, fh, rng.uniform(0.7, 1.3)), yaw + rng.uniform(-0.5, 0.5), rng,
                                    bevel=0.22, jitter=0.18, tilt=0.16), tint + rng.uniform(-0.2, 0.2))
                if y > 4 and rng.random() < 0.6 and not fall:         # ivy spills over the ledges
                    for _ in range(rng.integers(1, 4)):
                        size = rng.uniform(1.2, 2.6)
                        fs = rng.uniform(-w / 2, w / 2) * 0.8
                        reach = lean - push - 0.28
                        inward = np.array([-out[0], 0.25, -out[1]])
                        ivy.quad((x + t[0] * fs + out[0] * reach, y + h - size + 0.2, z + t[1] * fs + out[1] * reach), np.array([t[0], 0, t[1]]) * size / 2, (0, size, 0),
                                 inward / np.linalg.norm(inward), (0.35, rng.random(), rng.random(), 1.0), colour_top=(0.8, rng.random(), rng.random(), 1.0))
                y += h
                wide *= rng.uniform(0.84, 1.0)
                turn = yaw + rng.uniform(-0.16, 0.16)
            rims.append((x + out[0] * rng.uniform(4.0, 11.0), z + out[1] * rng.uniform(4.0, 11.0), top))
            s += w * 0.86
        for _ in range(int(length / 2.2)):                       # rubble along the foot, ankle high
            at = rng.uniform(0, length)
            size = rng.uniform(0.25, 0.6)
            x, z = ax + t[0] * at - out[0] * rng.uniform(0.0, 0.5), az + t[1] * at - out[1] * rng.uniform(0.0, 0.5)
            if g.closest_on(g.RIVER, x, z)[0] < 4.5:
                continue
            bm = k.boulder(rng, 9)
            for v in bm.verts:
                v.co = v.co * size + k.to_blender(x, g.height(x, z), z)
            add(bm, rng.uniform(0.3, 0.7))
        if index % 3 == 2 or index == len(g.CLIFF_LINE) - 2:
            objects.append(k.merge("ART_Cliff_%02d" % len(objects), parts, "Verdant_Rock", colours))
            parts, colours = [], []

    # The land behind the rim: rolling meadow the rim trees stand on.
    bm = bmesh.new()
    layer = bm.loops.layers.float_color.new("Col")
    rows = []
    for i, (x, z) in enumerate(g.CLIFF_LINE):
        a, b = g.CLIFF_LINE[max(i - 1, 0)], g.CLIFF_LINE[min(i + 1, len(g.CLIFF_LINE) - 1)]
        d = math.hypot(b[0] - a[0], b[1] - a[1])
        ox, oz = (b[1] - a[1]) / d, -(b[0] - a[0]) / d
        rows.append([bm.verts.new(k.to_blender(x + ox * r, cliff_top(x, z) + lift, z + oz * r)) for r, lift in ((2.2, -7.0), (3.4, -1.2), (7.0, 0.1), (14.0, 1.2), (34.0, 5.0))])
    skirt = {v for row in rows for v in row[:2]}
    for a, b in zip(rows, rows[1:]):
        for j in range(4):
            f = bm.faces.new((a[j], a[j + 1], b[j + 1], b[j]))
            f.normal_update()
            if f.normal.z < 0:
                f.normal_flip()
            for loop in f.loops:                                 # the skirt behind the rocks is stone, not lawn
                loop[layer] = (0.0, 0.0, 1.0, 0.7) if loop.vert in skirt else (1.0, 0.0, 0.0, 1.0)
    rim = k.new_object("ART_Rim", bm, "Verdant_Ground", smooth=True)
    rim.data.color_attributes.active_color_index = 0
    empties = []
    for i, (x, z, top) in enumerate(rims):
        if i % 2 == 0 and not (abs(x - FALL_X) < 5 and z < 0):
            e = bpy.data.objects.new("RIMTREE_%02d" % (len(empties) + 1), None)
            e.location = k.to_blender(x, top - 0.6, z)
            bpy.context.scene.collection.objects.link(e)
            empties.append(e)
    return objects + [rim, ivy.build("ART_Ivy", "Verdant_Ivy")] + empties


# ------------------------------------------------------------------ the great oak

def build_oak(rng):
    x0, z0 = g.TREE
    limbs = []

    def limb(points, steps=6):
        pts = k.spline(points, steps)
        limbs.append(pts)
        return k.tube(pts, 10, rng, 0.06)

    parts = [limb([(x0, -0.8, z0, 3.3), (x0, 1.4, z0, 2.75), (x0, 2.8, z0, 2.15), (x0 + 0.1, 5.0, z0, 2.0), (x0 - 0.2, 7.6, z0 + 0.2, 1.75),
                   (x0 + 0.3, 10.2, z0 - 0.1, 1.35), (x0, 13.0, z0, 0.8)])]
    # Burl that carries the platform: swells out of the trunk to the greybox platform's edge.
    burl = [np.array([x0, y, z0, r]) for y, r in ((2.4, 2.0), (3.3, 2.9), (4.1, 4.0), (4.6, 4.7), (5.0, 4.6))]
    limbs.append(burl)
    parts.append(k.tube(burl, 16, rng, 0.05))
    # The two root ramps: broad roots with a worn trough to walk in and raised edges.
    for side in (-1.0, 1.0):
        near, far = z0 + side * (g.PLATFORM_R - 0.5), z0 + side * (g.PLATFORM_R - 0.5 + g.ROOT_LEN)
        foot = g.height(x0, far) - 0.05
        rings, line = [], []
        for i in range(16):
            u = -0.18 + 1.3 * i / 15
            z = near + (far - near) * u
            top = g.PLATFORM_Y + (foot - g.PLATFORM_Y) * min(max(u, 0.0), 1.0)
            fade = max(0.0, min(1.0, (1.12 - u) / 0.25, (u - 0.09) / 0.08))  # edges sink into the grass at the foot and stop at the platform
            sway = 0.18 * math.sin(u * 7.0 + side)
            w = 2.15 + 0.2 * math.sin(u * 9.0) + 0.5 * max(0.0, u - 0.5)
            ring = [(-w - 0.35 + sway, -0.9), (-w + sway, top + 0.35 * fade), (-1.88 + sway * 0.4, top + 1.02 * fade), (-1.72, top + 0.8 * fade - 0.2 * (1 - fade)),
                    (-1.56, top - 0.02 - 0.3 * (1 - fade)), (0.0, top - 0.04 - 0.3 * (1 - fade)), (1.56, top - 0.02 - 0.3 * (1 - fade)),
                    (1.72, top + 0.8 * fade - 0.2 * (1 - fade)), (1.88 + sway * 0.4, top + 1.02 * fade), (w + sway, top + 0.35 * fade), (w + 0.35 + sway, -0.9)]
            rings.append([(x0 + px, py, z) for px, py in ring])
            line.append(np.array([x0, top - 1.0, z, 2.2]))
        parts.append(k.loft(rings))
        limbs.append(line)
    # Free roots that grip the rise.
    for a in (0.15, 0.75, 2.45, 3.05, 3.7, 5.55):
        reach, bend = rng.uniform(5.2, 7.6), rng.uniform(-0.35, 0.35)
        pts = []
        for u, lift, r in ((0.22, 2.0, 1.0), (0.45, 0.9, 0.8), (0.7, 0.35, 0.5), (0.9, 0.05, 0.32), (1.05, -0.5, 0.15)):
            ang = a + bend * u
            px, pz = x0 + math.cos(ang) * reach * u, z0 + math.sin(ang) * reach * u
            pts.append((px, max(g.height(px, pz), 0.0) + lift, pz, r))
        parts.append(limb(pts, 4))
    for side in (-1.0, 1.0):                                       # thinner roots braided along the ramps' flanks
        for flank in (-1.0, 1.0):
            for j in range(2):
                pts = []
                for u in (0.0, 0.25, 0.5, 0.75, 1.0):
                    z = z0 + side * (2.6 + (8.2 + j * 1.6) * u)
                    x = x0 + flank * (2.1 + 0.35 * j + (0.9 + 0.8 * j) * u + 0.35 * math.sin(u * 8 + j * 2 + side))
                    pts.append((x, max(g.height(x, z), 0) + (2.9 - 1.0 * j) * (1 - u) ** 1.25 - 0.12, z, 0.62 - 0.42 * u - 0.12 * j))
                parts.append(limb(pts, 4))
    # Crown: main limbs, each with two forks; leaf masses sit on their ends.
    blobs = [(x0, 17.6, z0, 3.7), (x0 + 2.0, 15.2, z0 - 1.5, 3.4), (x0 - 2.4, 15.0, z0 + 1.6, 3.4)]
    for i in range(8):
        a = i * math.tau / 8 + rng.uniform(-0.22, 0.22)
        start, reach, rise = 7.6 + (i * 5 % 8) * 0.5, rng.uniform(6.0, 8.2), rng.uniform(2.6, 5.0)
        c, s = math.cos(a), math.sin(a)
        end = (x0 + c * reach, start + rise, z0 + s * reach)
        parts.append(limb([(x0 + c * 0.6, start - 0.5, z0 + s * 0.6, 0.95), (x0 + c * reach * 0.35, start + rise * 0.35, z0 + s * reach * 0.35, 0.68),
                           (x0 + c * reach * 0.7, start + rise * 0.55, z0 + s * reach * 0.7, 0.45), (*end, 0.2)], 5))
        blobs.append((end[0], end[1] + 0.9, end[2], rng.uniform(2.5, 3.2)))
        for turn in (-0.55, 0.5):
            f0, fr = 0.55, reach * rng.uniform(0.85, 1.05)
            tip = (x0 + math.cos(a + turn) * fr, start + rise + rng.uniform(0.6, 2.6), z0 + math.sin(a + turn) * fr)
            root = (x0 + c * reach * f0, start + rise * 0.47, z0 + s * reach * f0)
            parts.append(limb([(*root, 0.42), tuple((root[j] + tip[j]) / 2 + (0.5 if j == 1 else 0) for j in range(3)) + (0.28,), (*tip, 0.12)], 4))
            if turn > 0:
                blobs.append((tip[0], tip[1] + 0.6, tip[2], rng.uniform(2.1, 2.9)))
    wood = k.fuse(parts, "ART_DecoSolid_Oak", 0.13, 5, 15000)
    # Tread surfaces sit just under the greybox's walking planes, so feet meet the wood.
    for v in wood.data.vertices:
        x, y, z = v.co.x, v.co.z, -v.co.y
        dz = abs(z - z0)
        if math.hypot(x - x0, z - z0) < g.PLATFORM_R - 0.1 and 4.5 < y < 6.4 and math.hypot(x - x0, z - z0) > 2.2:
            v.co.z = g.PLATFORM_Y - 0.03
        elif abs(x - x0) < 1.6 and g.PLATFORM_R - 0.5 < dz < g.PLATFORM_R - 0.5 + g.ROOT_LEN:
            u = (dz - g.PLATFORM_R + 0.5) / g.ROOT_LEN
            plane = g.PLATFORM_Y + (g.height(x0, z0 + math.copysign(g.PLATFORM_R - 0.5 + g.ROOT_LEN, z - z0)) - 0.05 - g.PLATFORM_Y) * u
            if abs(y - plane) < 0.7:
                v.co.z = plane - 0.03
    k.limb_uv(wood, limbs)
    wood.data.shade_smooth()
    leaves, core = k.foliage(blobs, rng, 24.0, 1.6, "ART_OakLeaves", crown=(x0, 12.5, z0))
    # Vines hanging from the limbs and moss skirts under the burl.
    vines = k.Cards()
    for i in range(60):
        a = rng.uniform(0, math.tau)
        r = rng.uniform(4.9, 8.5)
        if abs(math.cos(a)) < 0.42:                               # keep the ramps' sight lines clear
            continue
        size = rng.uniform(1.6, 3.0)
        c, s = math.cos(a), math.sin(a)
        over = [b for b in blobs if math.hypot(b[0] - x0 - c * r, b[2] - z0 - s * r) < b[3] * 0.6]
        if not over:
            continue
        hem = min(b[1] - 0.85 * b[3] * 0.8 for b in over) + 0.5     # rooted inside the leaves above
        tangent = np.array([-s, 0, c])
        n = np.array([c, 0.3, s])
        vines.quad((x0 + c * r, hem - size, z0 + s * r), tangent * size * 0.45, (0, size, 0), n / np.linalg.norm(n),
                   (0.3, rng.random(), rng.random(), 1), colour_top=(0.7, rng.random(), rng.random(), 1))
    return [wood, leaves, core, vines.build("ART_Vines", "Verdant_Ivy")]


# ------------------------------------------------------------------ water, crossings, shelf, rocks

def build_water():
    """River ribbon and pool; colours carry the flow direction (r, g) and speed (b) for the shader."""
    bm = bmesh.new()
    layer = bm.loops.layers.float_color.new("Col")
    uv = bm.loops.layers.uv.new("UVMap")
    colour, place = {}, {}
    run = 0.0
    across = 10                                   # fine enough for the flood wave the shader raises
    rows = []
    pts = []
    for a, b in zip(g.RIVER, g.RIVER[1:]):
        pts += [(a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t) for t in (0.0, 0.25, 0.5, 0.75)]
    pts.append(g.RIVER[-1])
    for i, (x, z) in enumerate(pts):
        a, b = pts[max(i - 1, 0)], pts[min(i + 1, len(pts) - 1)]
        d = math.hypot(b[0] - a[0], b[1] - a[1])
        tx, tz = (b[0] - a[0]) / d, (b[1] - a[1]) / d
        run += math.hypot(x - a[0], z - a[1])
        row = []
        for j in range(across + 1):
            off = (j / across * 2 - 1) * (g.WATER_HALF + 0.35)
            v = bm.verts.new(k.to_blender(x - tz * off, g.WATER_Y, z + tx * off))
            colour[v] = (tx * 0.5 + 0.5, tz * 0.5 + 0.5, 1.0 - 0.5 * abs(j / across * 2 - 1), 1.0)
            place[v] = (off, run)
            row.append(v)
        rows.append(row)
    for a, b in zip(rows, rows[1:]):
        for j in range(across):
            bm.faces.new((a[j], b[j], b[j + 1], a[j + 1]))
    hub = bm.verts.new(k.to_blender(g.POOL[0], g.WATER_Y - 0.004, g.POOL[1]))
    colour[hub] = (0.5, 0.75, 0.3, 1.0)
    grow = g.WATER_HALF - g.BED_HALF + 0.35
    rim = []
    for i in range(28):
        a = math.tau * i / 28
        v = bm.verts.new(k.to_blender(g.POOL[0] + (g.POOL[2] + grow) * math.cos(a), g.WATER_Y - 0.004, g.POOL[1] + (g.POOL[3] + grow) * math.sin(a)))
        colour[v] = (0.5, 0.7, 0.2, 1.0)
        rim.append(v)
    for i in range(28):
        bm.faces.new((hub, rim[i], rim[(i + 1) % 28]))
    for f in bm.faces:
        f.normal_update()
        if f.normal.z < 0:
            f.normal_flip()
        for loop in f.loops:
            loop[layer] = colour[loop.vert]
            loop[uv].uv = place.get(loop.vert, (loop.vert.co.x, -loop.vert.co.y))
    water = k.new_object("ART_Water", bm, "Verdant_Water", smooth=True)
    water.data.color_attributes.active_color_index = 0

    # The fall: a bowed sheet from the lip into the pool (UV v runs down it in metres).
    top = cliff_top(FALL_X, -40.0) - 1.4
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    table, rows = {}, []
    for i in range(15):
        t = i / 14
        y = top + (g.WATER_Y - 0.1 - top) * max(0.0, t - 0.08) / 0.92
        z = -43.4 + 3.6 * (1 - (1 - min(t / 0.75, 1.0)) ** 1.8)
        row = []
        for j in range(9):
            s = j / 8 * 2 - 1
            half = FALL_HALF * (0.86 + 0.22 * t)
            v = bm.verts.new(k.to_blender(FALL_X + s * half, y, z - 0.55 * s * s))
            table[v] = (j / 8, t * (top + 0.6))
            row.append(v)
        rows.append(row)
    for a, b in zip(rows, rows[1:]):
        for j in range(8):
            f = bm.faces.new((a[j], b[j], b[j + 1], a[j + 1]))
            for loop in f.loops:
                loop[uv].uv = table[loop.vert]
    fall = k.new_object("ART_Waterfall", bm, "Verdant_Fall", smooth=True)
    foot = bpy.data.objects.new("FX_FallFoot", None)
    foot.location = k.to_blender(FALL_X, g.WATER_Y, -39.6)
    bpy.context.scene.collection.objects.link(foot)
    return [water, fall, foot]


def placed_boulder(rng, x, y, z, r, h, cuts=16, flat=0.0):
    bm = k.boulder(rng, cuts, flat)
    turn = rng.uniform(0, math.tau)
    c, s = math.cos(turn), math.sin(turn)
    top = max(v.co.z for v in bm.verts)
    for v in bm.verts:
        px, py = v.co.x * r, v.co.y * r
        v.co = Vector((px * c - py * s, px * s + py * c, v.co.z / top * h * 0.98)) + k.to_blender(x, y, z)
    return bm


def build_rocks(rng):
    parts, colours = [], []

    def add(bm):
        parts.append(bm)
        colours.append((rng.uniform(0.35, 0.65), rng.random(), 0.0, 1.0))

    for x, z, r, h in g.ROCKS:                                    # cover stones: same footprint and height as their colliders
        add(placed_boulder(rng, x, g.height(x, z), z, r * 1.02, h, flat=0.8))
        add(placed_boulder(rng, x + r * 0.9, g.height(x, z), z + r * 0.6, r * 0.32, r * 0.35, 10))
    (cx, cz), (dx, dz) = g.river_at_z(-14.0)
    for off in (-2.4, 0.0, 2.4):
        add(placed_boulder(rng, cx - dz * off, g.WATER_Y - 0.5, cz + dx * off, 1.12, 0.6, 12, flat=0.45))
    for i in range(70):                                           # stones along both banks, shin high at most
        a = rng.uniform(1, len(g.RIVER) - 5)
        j = int(a)
        x = g.RIVER[j][0] + (g.RIVER[j + 1][0] - g.RIVER[j][0]) * (a - j)
        z = g.RIVER[j][1] + (g.RIVER[j + 1][1] - g.RIVER[j][1]) * (a - j)
        tx, tz = g.RIVER[j + 1][0] - g.RIVER[j][0], g.RIVER[j + 1][1] - g.RIVER[j][1]
        d = math.hypot(tx, tz)
        off = rng.choice([-1, 1]) * rng.uniform(2.9, 4.3)
        x, z = x - tz / d * off, z + tx / d * off
        if abs(z - 13.0) < 2.0:
            continue
        r = rng.uniform(0.16, 0.42)
        add(placed_boulder(rng, x, g.height(x, z), z, r, r * 0.8, 9))
    rocks = k.merge("ART_Rocks", parts, "Verdant_Rock", colours)
    loose = []
    for i, (x, z) in enumerate(g.BOULDERS, start=1):
        loose.append(k.merge("ART_Boulder_%02d" % i, [placed_boulder(rng, x, g.SHELF_Y, z, 1.25, 1.9)], "Verdant_Rock", [(0.75, rng.random(), 0, 1)]))
    return [rocks] + loose


def build_shelf(rng):
    """The west shelf: a rock wall under a grassy top, with earth ramps between stone edges."""
    parts, colours = [], []
    x0, x1, z0, z1 = g.SHELF

    def add(bm, tint=None):
        parts.append(bm)
        colours.append((tint or rng.uniform(0.35, 0.65), rng.random(), 0.0, 1.0))

    z = z0 - 0.1
    while z < z1:
        w = min(rng.uniform(1.1, 4.0), max(z1 - z, 1.0))
        split = g.SHELF_Y - 0.04 if rng.random() < 0.4 else rng.uniform(1.0, 3.0)
        for y, h in ((-0.6, split + 0.6), (split, g.SHELF_Y - split - 0.04)):
            if h < 0.2:
                continue
            depth = 2.0
            if h > 1.4 and rng.random() < 0.55:
                add(crag(rng, (x1 - 0.95, y + h / 2, z + w / 2), (w * 0.72, h * 0.66, 1.25), math.pi / 2), rng.uniform(0.3, 0.8))
            add(k.chunk((x1 - depth / 2 + rng.uniform(-0.05, 0.22), y + h / 2, z + w / 2), (depth, h, w * 1.16), rng.uniform(-0.09, 0.09), rng, bevel=0.3, jitter=0.07, tilt=0.03))
        if rng.random() < 0.7:
            r = rng.uniform(0.35, 0.8)
            fz = z + rng.uniform(0, w)
            add(placed_boulder(rng, x1 + 0.1, g.height(x1 + 0.1, fz) - 0.1, fz, r, r * 0.9, 13))
        z += w
    for zt, zb in ((z1, z1 + g.SHELF_RAMP), (z0, z0 - g.SHELF_RAMP)):
        a, b = x1 - 4.5, x1
        foot = g.height((a + b) / 2, zb) - 0.05
        for edge in (a + 0.17, b - 0.17):
            n = 6
            for i in range(n):
                u = (i + rng.uniform(0.3, 0.7)) / n
                top = g.SHELF_Y + (foot - g.SHELF_Y) * u + 1.0
                h = top + 0.7
                add(crag(rng, (edge, top - h / 2 + rng.uniform(-0.15, 0.1), zt + (zb - zt) * u), (0.42, h * 0.6, g.SHELF_RAMP / n * rng.uniform(0.8, 1.05)), rng.uniform(-0.1, 0.1)))
    wall = k.merge("ART_Shelf", parts, "Verdant_Rock", colours)
    bm = bmesh.new()
    layer = bm.loops.layers.float_color.new("Col")

    def strip(points, colour_of):
        vs = [[bm.verts.new(k.to_blender(*p)) for p in row] for row in points]
        for r0, r1 in zip(vs, vs[1:]):
            for i in range(len(r0) - 1):
                f = bm.faces.new((r0[i], r0[i + 1], r1[i + 1], r1[i]))
                f.normal_update()
                if f.normal.z < 0:
                    f.normal_flip()
                for loop in f.loops:
                    loop[layer] = colour_of(loop.vert.co.x, -loop.vert.co.y)

    def turf(x, z):
        p = max(0.0, min(1.0, 0.55 + 1.6 * nz(x, z, 0.3, 4.0) - abs(x + 31.5) * 0.12))
        return (1 - p, p, 0.0, 1.0)

    strip([[(x, g.SHELF_Y + 0.01, z) for x in np.linspace(x0, x1 - 0.05, 9)] for z in np.linspace(z0, z1, 21)], turf)
    for zt, zb in ((z1, z1 + g.SHELF_RAMP + 0.5), (z0, z0 - g.SHELF_RAMP - 0.5)):
        a, b = x1 - 4.5, x1
        foot = g.height((a + b) / 2, zb) - 0.05
        strip([[(x, g.SHELF_Y + (foot - g.SHELF_Y) * u + 0.01, zt + (zb - zt) * u) for x in np.linspace(a, b, 5)] for u in np.linspace(0, 1, 9)],
              lambda x, z: (0.15, 0.85, 0.0, 1.0))
    turf_ob = k.new_object("ART_ShelfTurf", bm, "Verdant_Ground")
    turf_ob.data.color_attributes.active_color_index = 0
    return [wall, turf_ob]


def build_log(rng):
    """The fallen trunk: round below, worn flat on top to the greybox deck, with a torn root plate."""
    (cx, cz), (dx, dz) = g.river_at_z(13.0)
    ax, az = -dz, dx
    line = [np.array([cx + ax * u, y, cz + az * u, r]) for u, y, r in
            ((-9.0, -0.75, 0.85), (-5.5, -0.32, 1.2), (0.0, -0.36, 1.24), (5.5, -0.36, 1.2), (9.2, -0.85, 1.05))]
    limbs = [k.spline([tuple(q) for q in line], 6)]
    parts = [k.tube(limbs[0], 12, rng, 0.05)]
    for u, side, up in ((-4.0, 1, 0.35), (2.6, -1, 0.2), (4.6, 1, 0.5)):
        base = np.array([cx + ax * u, -0.1, cz + az * u])
        tip = base + np.array([dx * side * 2.1 + ax * 0.6, up, dz * side * 2.1 + az * 0.6])
        limbs.append(k.spline([(*base, 0.42), (*((base + tip) / 2), 0.26), (*tip, 0.12)], 3))
        parts.append(k.tube(limbs[-1], 7, rng, 0.06))
    log = k.fuse(parts, "ART_Log", 0.11, 3, 3200)
    for v in log.data.vertices:
        x, y, z = v.co.x, v.co.z, -v.co.y
        u, s = (x - cx) * ax + (z - cz) * az, (x - cx) * dx + (z - cz) * dz
        deck = 0.8 if abs(u) < 5.5 else max(-0.1, 0.8 - (abs(u) - 5.5) * 0.8 / 3.0)
        if abs(s) < 1.12 and y > deck - 0.35:
            v.co.z = deck - 0.02
        elif y > deck - 0.12:
            v.co.z = deck - 0.12
    k.limb_uv(log, limbs)
    log.data.shade_smooth()
    return [log]


def build_far(rng):
    """Three hazy ranges beyond the rim (colour r = distance, g = height): peaks with spurs running down."""
    out = []
    for level, (radius, low, high, seg) in enumerate(((100.0, 20.0, 36.0, 120), (165.0, 30.0, 84.0, 132), (260.0, 42.0, 150.0, 132))):
        bm = bmesh.new()
        layer = bm.loops.layers.float_color.new("Col")
        rows = []
        for i in range(seg):
            a = math.tau * i / seg
            c, s = math.cos(a), math.sin(a)
            big = max(0.0, noise.noise(Vector((c * 2.4, s * 2.4, 11.0 + level * 7))) + 0.35) ** 1.3
            crest = low + (high - low) * big + (high - low) * 0.22 * noise.noise(Vector((c * 11, s * 11, 3.0 + level)))
            spur = noise.noise(Vector((c * 19, s * 19, 8.0 + level)))
            rows.append([bm.verts.new(k.to_blender(c * r, y, s * r)) for r, y in
                         ((radius * (0.80 + 0.07 * spur), 4.0), (radius * (0.87 + 0.06 * spur), crest * (0.34 + 0.1 * spur)),
                          (radius * (0.94 + 0.035 * spur), crest * (0.68 + 0.08 * spur)), (radius, crest), (radius * 1.15, 0.0))])
        for i in range(seg):
            a, b = rows[i], rows[(i + 1) % seg]
            for m in range(4):
                flip = (i + m) % 2
                tris = ((a[m], a[m + 1], b[m]), (b[m], a[m + 1], b[m + 1])) if flip else ((a[m], a[m + 1], b[m + 1]), (a[m], b[m + 1], b[m]))
                for tri in tris:
                    f = bm.faces.new(tri)
                    f.normal_update()
                    if f.normal.z < 0:
                        f.normal_flip()
                    for loop in f.loops:
                        loop[layer] = (level / 2.0, loop.vert.co.z / high, 0.0, 1.0)
        out.append(k.new_object("ART_Far_%d" % level, bm, "Verdant_Far"))
    return out


def main():
    root = sys.argv[sys.argv.index("--") + 1]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rng = np.random.default_rng(12)
    groups = {"ground": build_ground(), "cliffs": build_cliffs(rng), "oak": build_oak(rng), "water": build_water(), "rocks": build_rocks(rng),
              "shelf": build_shelf(rng), "log": build_log(rng), "far": build_far(rng)}
    groups = {n: o if isinstance(o, list) else [o] for n, o in groups.items()}
    everything = [o for group in groups.values() for o in group]
    k.export(os.path.join(root, "assets", "environments", "verdant_valley", "verdant_art.glb"), everything)
    print("ART_REPORT " + json.dumps({n: k.triangles(o) for n, o in groups.items()}))


if __name__ == "__main__":
    main()
