"""Cinder Caldera art: the visible crater over the hidden greybox (same layout module, so they line up).

Everything on one half is built twice, the second time turned 180 degrees, with its own random details.

Run:
  blender -b --factory-startup --python tools/blender/cinder_caldera/art.py -- <project_root>
Writes assets/environments/cinder_caldera/caldera_art.glb. Materials are named only; shaders and textures are
assigned in Godot (scripts/arena/cinder_caldera/caldera_art.gd). ART_DecoSolid* meshes get collision.

Vertex colours of Caldera_Rock: r = tone, g = random, b = heat (glowing joints), a = 1 plain, 0 veined with ore.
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
from mathutils.geometry import delaunay_2d_cdt

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "verdant_valley"))
import art as valley  # noqa: E402  (boulders and far ranges)
import kit as k  # noqa: E402

_spec = importlib.util.spec_from_file_location("caldera_greybox", os.path.join(HERE, "greybox.py"))
g = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(g)

ROOT3 = math.sqrt(3.0)
SPIRE = (0.0, -53.0)


def nz(x, z, f, seed=0.0):
    return noise.noise(Vector((x * f, z * f, seed)))


def smooth(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def ramp_height(z):
    x0, x1, z_top, z_foot = g.RAMP
    foot = g.height((x0 + x1) / 2, z_foot) - 0.05
    return g.TERRACE_Y + (foot - g.TERRACE_Y) * (z - z_top) / (z_foot - z_top)


def arch_height(x):
    foot = g.height(g.ARCH[0], g.ARCH[1]) - 0.05
    return min(g.TERRACE_Y, foot + (g.TERRACE_Y - foot) * (x - g.ARCH[0]) / (g.arch_top() - g.ARCH[0]))


# ------------------------------------------------------------------ basalt columns

def column(x, z, radius, y0, y1, yaw, rng, lean=None, drum=(1.4, 3.0), wobble=0.03, tilt=0.12, top=None, base=False):
    """One six-sided basalt column of stacked drums with worn edges. `lean(y)` shifts it along the ground (dx, dz);
    `top(x, z)` lets the cap follow a sloping surface instead of being broken at a random tilt; `base` closes the underside."""
    bm = bmesh.new()
    levels = [y0]
    while levels[-1] < y1 - drum[1]:
        levels.append(levels[-1] + rng.uniform(*drum))
    levels.append(y1)
    sway = (rng.uniform(-tilt, tilt), rng.uniform(-tilt, tilt))
    rows = []

    def ring(y, r, off, cap=False):
        dx, dz = lean(y) if lean else (0.0, 0.0)
        out = []
        for i in range(6):
            a = yaw + math.tau * i / 6
            px, pz = x + dx + off[0] + math.cos(a) * r, z + dz + off[1] + math.sin(a) * r
            h = y
            if cap:
                h = y - y1 + top(px, pz) if top else y + (math.cos(a) * sway[0] + math.sin(a) * sway[1]) * r
            out.append(bm.verts.new(k.to_blender(px, h, pz)))
        rows.append(out)

    for i, (a, b) in enumerate(zip(levels, levels[1:])):
        off = (rng.uniform(-wobble, wobble), rng.uniform(-wobble, wobble))
        r = radius * rng.uniform(0.97, 1.0)
        last = i == len(levels) - 2
        chip = min(0.09, radius * 0.12)
        if i:
            ring(a, r - chip * 0.6, off)
            ring(a + chip, r, off)
        else:
            ring(a, r, off)
        ring(b - chip, r, off, last)
        ring(b, r - (chip * 1.3 if last else chip * 0.6), off, last)
    for lower, upper in zip(rows, rows[1:]):
        for i in range(6):
            j = (i + 1) % 6
            bm.faces.new((lower[i], lower[j], upper[j], upper[i]))
    bm.faces.new(rows[-1])
    bm.normal_update()                                            # one winding all round, so one face tells for all
    side = next(iter(bm.faces))
    axis = sum((v.co for v in rows[0]), Vector()) / 6
    if side.normal.dot(side.calc_center_median() - axis) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    cap = [f for f in bm.faces if len(f.verts) == 6]
    bm.normal_update()
    if cap[0].normal.z < 0:
        bmesh.ops.reverse_faces(bm, faces=cap)
    if base:
        under = bm.faces.new(rows[0])
        under.normal_update()
        if under.normal.z > 0:
            under.normal_flip()
        cap.append(under)
    bmesh.ops.triangulate(bm, faces=cap)
    return bm


class Rock:
    """Collects rock pieces (built for the west half) and turns them for the east half."""

    def __init__(self, side=1.0):
        self.parts, self.colours, self.side = [], [], side

    def add(self, bm, tone, rnd, heat=0.0, plain=1.0):
        if self.side < 0:
            bm.transform(Matrix.Rotation(math.pi, 4, "Z"))
        self.parts.append(bm)
        self.colours.append((tone, rnd, heat, plain))

    def build(self, name, mat="Caldera_Rock"):
        return k.merge(name, self.parts, mat, self.colours)


def heat_at(x, z):
    return 1.0 - smooth(0.1, 2.4, g.lava_edge(x, z))


def column_wall(rock, line, y1, radius, rng, y0=-1.6):
    """Columns side by side behind a line on the ground (the solid is on the right when walking along it)."""
    step = radius * ROOT3
    points = [Vector(p) for p in line]
    run = step / 2
    for a, b in zip(points, points[1:]):
        way = (b - a)
        length = way.length
        if length < 1e-6:
            continue
        way /= length
        inward = Vector((-way.y, way.x))
        while run <= length:
            at = a + way * run + inward * (radius * ROOT3 / 2 + rng.uniform(-0.05, 0.03))
            yaw = math.atan2(way.y, way.x) + math.pi / 2 + math.pi / 6
            lift = y1(at.x, at.y) if callable(y1) else y1
            rock.add(column(at.x, at.y, radius * 1.02, y0, lift + rng.uniform(-0.03, 0.02), yaw, rng, drum=(0.7, 1.6), wobble=0.025, tilt=0.02),
                     rng.uniform(0.3, 0.7), rng.random(), heat_at(at.x, at.y) * 0.9)
            run += step
        run -= length


def build_cliffs(rng):
    """Four rows of columns round the crater. The front row leans with the collision face and stands on its foot line."""
    objects, rock = [], Rock()
    foot = g.CLIFF_FOOT
    count = len(foot)
    lean_rate = (g.CLIFF_RUN + 0.2) / (g.CLIFF_TOP + 2.0)
    for index in range(count):
        a, b = Vector(foot[index]), Vector(foot[(index + 1) % count])
        way = b - a
        length = way.length
        way /= length
        out = Vector((-way.y, way.x))
        if out.dot(a + b) < 0:
            out = -out
        yaw = math.atan2(way.y, way.x) + math.pi / 2 + math.pi / 6
        falls = index in (9, 2)                                   # the cliff the lava pours down

        def lean(y, out=out):
            shift = -0.2 + (y + 2.0) * lean_rate
            return out.x * shift, out.y * shift
        for row, radius in enumerate((0.95, 1.15, 1.5, 1.9)):
            step = radius * ROOT3
            back = sum(r * ROOT3 * 0.86 for r in (0.95, 1.15, 1.5, 1.9)[:row]) + radius * ROOT3 / 2
            n = math.ceil(length / step) + 1
            for i in range(-1 if row else 0, n + (1 if row else 0)):
                s = (i + 0.5 * (row % 2)) * length / (n - 1)
                at = a + way * s + out * (back + rng.uniform(-0.06, 0.1) * (1 + row))
                swell = nz(at.x, at.y, 0.09, 21.0) * 4.0 + nz(at.x, at.y, 0.3, 4.0) * 2.4
                top = (10.5, 14.5, 18.0, 20.5)[row] + swell + rng.uniform(-1.3, 1.3)
                top = round(top / 0.7) * 0.7
                if falls and abs(s - 2.5) < 3.2:
                    top = 14.6 + 0.5 * row + rng.uniform(-0.1, 0.1) + (0.0 if abs(s - 2.5) < 2.4 else 2.2)
                near = min(math.hypot(at.x - p[0], at.y - p[1]) for p in (g.CLIFF_FOOT[9], g.CLIFF_FOOT[2]))
                rock.add(column(at.x, at.y, radius * 1.03, -2.0 if row < 2 else 4.0, top, yaw + rng.uniform(-0.03, 0.03), rng, lean, wobble=0.05, tilt=0.35, drum=(1.6, 4.2)),
                         rng.uniform(0.2, 0.8) - 0.06 * row, rng.random(), 0.5 * (1 - smooth(1.0, 6.0, near)) if row == 0 else 0.0)
        if index % 4 == 3 or index == count - 1:
            objects.append(rock.build("ART_Cliff_%02d" % len(objects)))
            rock = Rock()
    # The volcano's shoulder behind the rim.
    bm = bmesh.new()
    layer = bm.loops.layers.float_color.new("Col")
    rows = []
    for i in range(48):
        a = math.tau * i / 48
        rows.append([bm.verts.new(k.to_blender(math.cos(a) * r, y + 3.0 * nz(math.cos(a) * r, math.sin(a) * r, 0.05, 3.0), math.sin(a) * r)) for r, y in
                     ((43.0, 12.0), (46.0, 17.0), (54.0, 17.0), (68.0, 8.0), (90.0, -6.0))])
    for i in range(48):
        a, b = rows[i], rows[(i + 1) % 48]
        for j in range(4):
            f = bm.faces.new((a[j], a[j + 1], b[j + 1], b[j]))
            f.normal_update()
            if f.normal.z < 0:
                f.normal_flip()
            for loop in f.loops:
                loop[layer] = (0.25, 0.0, 0.0, 0.8)
    rim = k.new_object("ART_Rim", bm, "Caldera_Ground", smooth=True)
    rim.data.color_attributes.active_color_index = 0
    return objects + [rim]


# ------------------------------------------------------------------ ground

def ground_paint(x, z, terrace=False):
    """(paving, wind-swept ash, heat, shade)."""
    edge = g.lava_edge(x, z)
    foot = g.vg.closest_on(g.CLIFF_FOOT, x, z, True)[0]
    bare = 0.5 + 0.9 * nz(x, z, 0.075, 2.0) + 0.35 * nz(x, z, 0.21, 6.0)
    bare = max(bare, 1.15 - max(edge, 0.0) / 4.5)                 # the lava's breath keeps its banks clear of ash
    bare = max(bare, 0.85 - math.hypot(x, z) / 11.0 + 0.4 * nz(x, z, 0.3, 9.0))
    shade = 1.0 - 0.4 * max(0.0, 1.0 - foot / 2.5)
    return min(max(bare, 0.0), 1.0), 0.0, 0.0 if terrace else 1.0 - smooth(0.4, 4.2, edge), shade


def painted(name, points, faces, lift):
    bm = bmesh.new()
    layer = bm.loops.layers.float_color.new("Col")
    verts, colour = [], {}
    for p in points:
        v = bm.verts.new(k.to_blender(p[0], lift(p[0], p[1]), p[1]))
        verts.append(v)
        colour[v] = ground_paint(p[0], p[1], name.startswith("ART_Terrace"))
    for face in faces:
        f = bm.faces.new([verts[i] for i in face])
        f.normal_update()
        if f.normal.z < 0:
            f.normal_flip()
        for loop in f.loops:
            loop[layer] = colour[loop.vert]
    ob = k.new_object(name, bm, "Caldera_Ground", smooth=False)
    ob.data.color_attributes.active_color_index = 0
    return ob


def build_ground():
    points, faces = g.terrain(1, 41.0)
    faces = [f for f in faces if math.hypot(sum(points[i].x for i in f) / 3, sum(points[i].y for i in f) / 3) < 42.0]
    return painted("ART_Ground", points, faces, g.height)


def build_terrace(side, tag, rng):
    edge, shape = g.terrace_shape()
    cells = [(x, z) for x in range(-42, -14) for z in range(-38, 24)]
    outline = [Vector(p) for p in shape]
    points, _, faces, *_ = delaunay_2d_cdt(outline + [Vector(c) for c in cells], [], [list(range(len(outline)))], 1, 1e-4)
    top = painted("ART_Terrace_" + tag, [(p.x * side, p.y * side) for p in points], faces, lambda x, z: g.TERRACE_Y + 0.01)
    x0, x1, z_top, z_foot = g.RAMP
    rock = Rock(side)
    column_wall(rock, edge, g.TERRACE_Y + 0.02, 0.62, rng)
    column_wall(rock, [(edge[-1][0], z_top), (x1, z_top)], g.TERRACE_Y + 0.02, 0.5, rng, -0.8)
    column_wall(rock, [(x0, z_top), (x0, z_foot)], g.TERRACE_Y + 0.02, 0.5, rng, -0.8)
    column_wall(rock, [(x0, z_foot), (-36.5, z_foot)], g.TERRACE_Y + 0.02, 0.62, rng, -0.8)
    # Ramp: column tops worn down to a slope, and a kerb of broken stubs on the open side.
    paved(rock, lambda x, z: ramp_height(z), (x0 + 0.1, x1 - 0.15, z_top, z_foot + 0.3), 0.56, rng, 0.9)
    stubs(rock, [(x1 - 0.18, z_top + 0.2), (x1 - 0.18, z_foot - 0.1)], lambda x, z: ramp_height(z), rng, 1.6)
    wall = rock.build("ART_TerraceRock_" + tag)
    return [top, wall]


def paved(rock, height, area, radius, rng, depth, heat=0.0):
    """Close-set column tops that follow a sloping surface."""
    x0, x1, z0, z1 = area
    step_x, step_z = radius * ROOT3, radius * 1.5
    rows = max(1, round((z1 - z0) / step_z))
    for j in range(rows + 1):
        z = z0 + (z1 - z0) * j / rows
        n = max(1, round((x1 - x0) / step_x))
        for i in range(n + 1):
            x = x0 + (x1 - x0) * (i + (0.5 if j % 2 else 0.0)) / n
            if x > x1 + 0.05:
                continue
            y = height(x, z) - 0.01
            rock.add(column(x, z, radius * 0.99, y - depth, y, math.pi / 6, rng, drum=(5, 6), wobble=0.0, top=lambda px, pz: height(px, pz) - 0.01),
                     rng.uniform(0.45, 0.85), rng.random(), heat)


def stubs(rock, line, height, rng, depth, heat=0.0):
    """A row of broken columns, about hip high: the rails."""
    (ax, az), (bx, bz) = line
    length = math.hypot(bx - ax, bz - az)
    n = round(length / 0.42)
    for i in range(n + 1):
        t = i / n
        x, z = ax + (bx - ax) * t + rng.uniform(-0.03, 0.03), az + (bz - az) * t + rng.uniform(-0.03, 0.03)
        y = height(x, z)
        rock.add(column(x, z, rng.uniform(0.25, 0.31), y - depth, y + rng.uniform(0.72, 1.06), rng.uniform(0, 1), rng, drum=(0.5, 1.3), wobble=0.02, tilt=0.5),
                 rng.uniform(0.25, 0.7), rng.random(), heat)


def build_arch(side, tag, rng):
    """A stone arch: paved deck over a curved, faceted belly that springs from the bank and the terrace."""
    foot_x, z, half = g.ARCH
    top_x = g.arch_top()
    rings = []
    for i in range(15):
        u = i / 14
        x = foot_x + 0.2 + (top_x - 0.5 - foot_x - 0.2) * u
        deck = arch_height(x) - 0.12
        thick = 0.42 + 1.9 * abs(2 * u - 1) ** 2.6
        wide = half + 0.08 + 0.14 * abs(2 * u - 1) + rng.uniform(-0.05, 0.05)
        low = deck - thick
        rings.append([(x, y, z + dz) for y, dz in ((deck, -wide), (deck - thick * 0.45, -wide - 0.05), (low + 0.1, -wide * 0.72), (low, 0.0),
                                                 (low + 0.1, wide * 0.72), (deck - thick * 0.45, wide + 0.05), (deck, wide))])
    belly = k.loft(rings, "Caldera_Rock", "belly")
    bm = bmesh.new()
    bm.from_mesh(belly.data)
    bpy.data.objects.remove(belly)
    rock = Rock(side)
    rock.add(bm, 0.35, rng.random(), 0.75)
    paved(rock, lambda x, _z: arch_height(x), (top_x - 0.3, foot_x + 0.05, z - half + 0.42, z + half - 0.42), 0.5, rng, 0.3)
    for edge in (-1, 1):
        stubs(rock, [(foot_x, z + edge * (half - 0.17)), (top_x, z + edge * (half - 0.17))], lambda x, _z: arch_height(x), rng, 0.35)
    return [rock.build("ART_Arch_" + tag)]


# ------------------------------------------------------------------ standing pieces

def build_columns(side, first, rng):
    """The columns that can be toppled: one object each, broken tops, veins of bronze ore."""
    out = []
    for i, (x, z) in enumerate(g.COLUMNS):
        rock = Rock(side)
        rock.add(column(x, z, g.COLUMN_R, -0.8, g.COLUMN_H, math.pi / 6, rng, drum=(1.0, 1.9), wobble=0.07, tilt=0.55, base=True), 0.62, rng.random(), 0.0, 0.0)
        out.append(rock.build("ART_Column_%02d" % (first + i)))
        stump = Rock(side)
        for _ in range(9):
            a, r = rng.uniform(0, math.tau), rng.uniform(1.0, 1.45)
            px, pz = x + math.cos(a) * r, z + math.sin(a) * r
            stump.add(column(px, pz, rng.uniform(0.28, 0.46), -0.8, g.height(px, pz) + rng.uniform(0.05, 0.34), rng.uniform(0, 1), rng, wobble=0.0, tilt=0.4),
                      rng.uniform(0.3, 0.6), rng.random(), 0.0, 0.35)
        out.append(stump.build("ART_ColumnFoot_%02d" % (first + i)))
    return out


def build_rocks(side, tag, rng):
    """Cover: clusters of snapped columns inside the greybox stones, and cinders along the bank."""
    rock = Rock(side)
    for x, z, r, h in g.ROCKS:
        base = g.TERRACE_Y if abs(x) > 20 else g.height(x, z)
        spots = [(0.0, 0.0)] + [(math.cos(math.tau * i / 6 + 0.3), math.sin(math.tau * i / 6 + 0.3)) for i in range(6)]
        size = r / 2.75
        for i, (dx, dz) in enumerate(spots):
            px, pz = x + dx * size * ROOT3, z + dz * size * ROOT3
            rock.add(column(px, pz, size * 1.01, base - 0.5, base + h * (1.0 if i == 0 else rng.uniform(0.62, 1.0)), 0.3, rng, drum=(0.5, 0.9), wobble=0.03, tilt=0.35),
                     rng.uniform(0.35, 0.75), rng.random())
    inner = g.sides(0.75)[0]
    for _ in range(80):
        i = rng.integers(3, len(inner) - 1)
        x, z = inner[i][0] + rng.uniform(-0.15, 0.8), inner[i][1] + rng.uniform(-0.6, 0.6)
        if g.lava_edge(x, z) < 0.55 or abs(z - g.ARCH[1]) < 2.6:
            continue
        r = rng.uniform(0.12, 0.36)
        rock.add(valley.placed_boulder(rng, x, g.height(x, z), z, r, r * 0.8, 9), rng.uniform(0.15, 0.4), rng.random(), rng.uniform(0.2, 0.7))
    return [rock.build("ART_Rocks_" + tag)]


def build_shards(side, tag, rng):
    """Obsidian blades leaning out of the cliff's foot; they have collision."""
    rock = Rock(side)
    for at, length in ((6, 0.45), (7, 0.3), (8, 0.55), (10, 0.5), (11, 0.3), (11, 0.8), (5, 0.35)):
        a, b = Vector(g.CLIFF_FOOT[at]), Vector(g.CLIFF_FOOT[(at + 1) % 14])
        spot = a.lerp(b, length)
        inward = -spot.normalized()
        spot = spot + inward * 0.5
        base = g.TERRACE_Y if spot.x < -20 and spot.y < 20 else 0.0
        for _ in range(5):
            tall, r = rng.uniform(1.0, 3.1), rng.uniform(0.22, 0.42)
            out = rng.uniform(0.0, 0.3)
            px, pz = spot.x + rng.uniform(-0.8, 0.8), spot.y + rng.uniform(-0.8, 0.8)
            tip = (px + inward.x * tall * out + rng.uniform(-0.3, 0.3), base + tall, pz + inward.y * tall * out + rng.uniform(-0.3, 0.3))
            bm = bmesh.new()
            low = [bm.verts.new(k.to_blender(px + math.cos(q) * r, base - 0.3, pz + math.sin(q) * r * 0.6)) for q in np.linspace(0, math.tau, 6)[:5]]
            mid = [bm.verts.new(v.co.lerp(k.to_blender(*tip), 0.62) + (v.co - k.to_blender(px, base - 0.3, pz)) * 0.32) for v in low]
            end = bm.verts.new(k.to_blender(*tip))
            bm.faces.new(low[::-1])
            for i in range(5):
                j = (i + 1) % 5
                bm.faces.new((low[i], low[j], mid[j], mid[i]))
                bm.faces.new((mid[i], mid[j], end))
            bmesh.ops.triangulate(bm, faces=bm.faces[:])
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            rock.add(bm, rng.uniform(0.3, 0.8), rng.random())
    return [rock.build("ART_DecoSolid_Shards_" + tag, "Caldera_Obsidian")]


def build_vents(side, first, rng):
    """Low mineral-crusted mouths, flush enough to walk over (r tone, b glow)."""
    out = []
    for i, (x, z) in enumerate(g.VENTS):
        base = g.height(x, z)
        bm = bmesh.new()
        layer = bm.loops.layers.float_color.new("Col")
        rings = ((1.75, -0.12, 0.15, 0.0), (1.45, 0.07, 0.6, 0.0), (1.1, 0.15, 1.0, 0.0), (0.82, 0.13, 0.7, 0.0), (0.70, 0.07, 0.0, 0.1), (0.5, 0.05, 0.0, 0.8))
        rows, colour = [], {}
        for r, y, tone, glow in rings:
            row = []
            for q in range(18):
                a = math.tau * q / 18
                rr = r * (1 + (0.1 if r > 1 else 0.05) * noise.noise(Vector((math.cos(a) * 1.7, math.sin(a) * 1.7, first + i + r))))
                v = bm.verts.new(k.to_blender((x + math.cos(a) * rr) * side, base + y, (z + math.sin(a) * rr) * side))
                colour[v] = (tone, rng.random(), glow, 1.0)
                row.append(v)
            rows.append(row)
        for a, b in zip(rows, rows[1:]):
            for q in range(18):
                bm.faces.new((a[q], a[(q + 1) % 18], b[(q + 1) % 18], b[q]))
        bm.faces.new(rows[-1])
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        for f in bm.faces:
            f.normal_update()
            if f.normal.z < 0:
                f.normal_flip()
            for loop in f.loops:
                loop[layer] = colour[loop.vert]
        ob = k.new_object("ART_Vent_%02d" % (first + i), bm, "Caldera_Mineral")
        ob.data.color_attributes.active_color_index = 0
        out.append(ob)
    return out


def build_spire(rng):
    """The Ember Spire: a hollow chimney of leaning columns with fire showing through the gaps and at its crown."""
    x0, z0 = SPIRE
    rock = Rock()
    for ring, (count, low_r, high_r, radius) in enumerate(((15, 8.6, 4.9, 1.45), (12, 6.4, 4.0, 1.2), (17, 11.0, 6.6, 1.5))):
        for i in range(count):
            a = math.tau * (i + 0.5 * ring) / count + rng.uniform(-0.05, 0.05)
            c, s = math.cos(a), math.sin(a)
            top = (32.0, 37.0, 22.0)[ring] + 4.0 * nz(c * 3, s * 3, 1.0, 7.0 + ring) + rng.uniform(-2.0, 2.0)

            def lean(y, c=c, s=s, low_r=low_r, high_r=high_r):
                t = smooth(6.0, 36.0, y)
                r = low_r + (high_r - low_r) * t
                return c * r, s * r
            rock.add(column(x0, z0, radius, 2.0, top, a + math.pi / 6, rng, lean, drum=(2.2, 4.5), wobble=0.08, tilt=0.5), rng.uniform(0.2, 0.6), rng.random(), 0.0)
    shell = rock.build("ART_Spire")
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    rows, place = [], {}
    for r, y in ((6.0, 8.0), (4.6, 20.0), (3.3, 31.0), (2.9, 33.0), (0.4, 33.6)):
        row = []
        for q in range(17):
            a = math.tau * q / 16
            v = bm.verts.new(k.to_blender(x0 + math.cos(a) * r, y, z0 + math.sin(a) * r))
            place[v] = (q / 16 * 4.0, 34.0 - y)
            row.append(v)
        rows.append(row)
    for a, b in zip(rows, rows[1:]):
        for q in range(16):
            f = bm.faces.new((a[q], a[q + 1], b[q + 1], b[q]))
            for loop in f.loops:
                loop[uv].uv = place[loop.vert]
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    core = k.new_object("ART_SpireFire", bm, "Caldera_SpireFire", smooth=True)
    mouth = bpy.data.objects.new("FX_SpireMouth", None)
    mouth.location = k.to_blender(x0, 35.0, z0)
    bpy.context.scene.collection.objects.link(mouth)
    return [shell, core, mouth]


# ------------------------------------------------------------------ lava

def build_lava(side, tag):
    """The channel's surface. UV = metres across and along; colour r, g = flow direction, b = 0 at the bank to 1 mid-stream."""
    bm = bmesh.new()
    layer = bm.loops.layers.float_color.new("Col")
    uv = bm.loops.layers.uv.new("UVMap")
    colour, place = {}, {}
    pts = []
    for a, b in zip(g.COURSE, g.COURSE[1:]):
        pts += [a, ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)]
    pts.append(g.COURSE[-1])
    pts = [p for p in pts if math.hypot(*p) < 41.0]
    run, rows = 0.0, []

    def put(x, z, off, along, way, middle):
        v = bm.verts.new(k.to_blender(x * side, g.LAVA_Y, z * side))
        colour[v] = (way[0] * side * 0.5 + 0.5, way[1] * side * 0.5 + 0.5, middle, 1.0)
        place[v] = (off, along)
        return v
    across = 10
    for i, (x, z) in enumerate(pts):
        a, b = pts[max(i - 1, 0)], pts[min(i + 1, len(pts) - 1)]
        d = math.hypot(b[0] - a[0], b[1] - a[1])
        way = ((b[0] - a[0]) / d, (b[1] - a[1]) / d)
        run += math.hypot(x - pts[max(i - 1, 0)][0], z - pts[max(i - 1, 0)][1])
        half = g.lava_half(x, z) + 0.3
        rows.append([put(x - way[1] * half * s, z + way[0] * half * s, half * s, run, way, 1.0 - abs(s)) for s in np.linspace(-1, 1, across + 1)])
    end, half = pts[-1], g.POOL_HALF + 0.3                        # the pool's round end carries the same UVs on
    for ring in range(1, 7):
        t = ring / 6 * math.pi / 2
        reach, wide = half * math.sin(t), half * math.cos(t)
        rows.append([put(end[0] + way[0] * reach - way[1] * max(wide, 0.01) * s, end[1] + way[1] * reach + way[0] * max(wide, 0.01) * s, wide * s, run + reach, way,
                         1.0 - math.hypot(wide * s, reach) / half) for s in np.linspace(-1, 1, across + 1)])
    for a, b in zip(rows, rows[1:]):
        for j in range(across):
            f = bm.faces.new((a[j], b[j], b[j + 1], a[j + 1]))
            f.normal_update()
            if f.normal.z < 0:
                f.normal_flip()
            for loop in f.loops:
                loop[layer] = colour[loop.vert]
                loop[uv].uv = place[loop.vert]
    lava = k.new_object("ART_Lava_" + tag, bm, "Caldera_Lava", smooth=True)
    lava.data.color_attributes.active_color_index = 0

    a, b = Vector(g.CLIFF_FOOT[9]), Vector(g.CLIFF_FOOT[10])
    way = (b - a).normalized()
    inward = Vector((-way.y, way.x))
    if inward.dot(a) > 0:
        inward = -inward
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    table, rows = {}, []
    top = 15.1
    for i in range(17):
        t = i / 16
        y = top + (g.LAVA_Y - 0.05 - top) * max(0.0, t - 0.06) / 0.94
        out = 0.75 - (y + 2.0) * (g.CLIFF_RUN + 0.2) / (g.CLIFF_TOP + 2.0) + 0.9 * smooth(0.1, 0.9, t) - (1.6 * (0.06 - t) / 0.06 if t < 0.06 else 0.0)
        row = []
        for j in range(9):
            s = j / 8 * 2 - 1
            at = a + way * (2.5 + s * (1.75 + 0.6 * t)) + inward * (out - 0.45 * s * s)
            v = bm.verts.new(k.to_blender(at.x * side, y, at.y * side))
            table[v] = (j / 8, t * 16.0)
            row.append(v)
        rows.append(row)
    for low, high in zip(rows, rows[1:]):
        for j in range(8):
            f = bm.faces.new((low[j], high[j], high[j + 1], low[j + 1]))
            for loop in f.loops:
                loop[uv].uv = table[loop.vert]
    fall = k.new_object("ART_LavaFall_" + tag, bm, "Caldera_Fall", smooth=True)
    foot = bpy.data.objects.new("FX_FallFoot_" + tag, None)
    at = a + way * 2.5 + inward * 1.6
    foot.location = k.to_blender(at.x * side, g.LAVA_Y, at.y * side)
    bpy.context.scene.collection.objects.link(foot)
    return [lava, fall, foot]


def main():
    root = sys.argv[sys.argv.index("--") + 1]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rng = np.random.default_rng(23)
    groups = {"ground": [build_ground()], "cliffs": build_cliffs(rng), "spire": build_spire(rng), "far": valley.build_far(rng)}
    for ob in groups["far"]:
        ob.data.materials[0] = k.material("Caldera_Far")
    for side, tag, first in ((1.0, "W", 1), (-1.0, "E", 3)):
        groups["terrace" + tag] = build_terrace(side, tag, rng)
        groups["arch" + tag] = build_arch(side, tag, rng)
        groups["standing" + tag] = build_columns(side, first, rng) + build_rocks(side, tag, rng) + build_shards(side, tag, rng) + build_vents(side, first, rng)
        groups["lava" + tag] = build_lava(side, tag)
    everything = [o for group in groups.values() for o in group]
    k.export(os.path.join(root, "assets", "environments", "cinder_caldera", "caldera_art.glb"), everything)
    print("ART_REPORT " + json.dumps({n: k.triangles(o) for n, o in groups.items()}))


if __name__ == "__main__":
    main()
