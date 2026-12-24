"""Everything that grows (or rises) around the Grand Dojo v3: the garden, bamboo behind the wings, a forested
mountainside with bare crags, and misty ranges in layers.

Run:
  blender -b --factory-startup --python tools/blender/grand_dojo_v3/garden3.py -- <project_root>
Writes assets/environments/grand_dojo_v3/dojo_v3_garden.glb. The maple and the garden's stones (they collide) come
from v2's garden.py with the same seed, so they are the same pieces. PUT_<Plant>_<n> say where DojoArt plants.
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
import kit3 as k3  # noqa: E402
import layout as L  # noqa: E402

V2 = k3.load_source("dojo_v2_garden", os.path.join(k3.V2, "garden.py"))
k, put, CY = V2.k, V2.put, V2.CY
smooth = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(min(1.0, max(0.0, (x - a) / (b - a))))


def land_y(x, z):
    """Level round the compound; a bowl of steep, gullied slopes behind and beside it; a drop before the overlook."""
    n = noise.noise(Vector((x * 0.011, z * 0.011, 4.0))) + 0.5 * noise.noise(Vector((x * 0.027, z * 0.027, 9.0)))
    gully = 1 - abs(noise.noise(Vector((x * 0.021 + 5, z * 0.021, 2.0)))) * 2
    base = CY - 0.25
    north = max(0.0, -42.0 - z)
    side = max(0.0, abs(x) - 50.0) * smooth(100.0, 35.0, z)
    out = math.hypot(north, side)
    south = max(0.0, z - 70.0) * smooth(150.0, 40.0, abs(x) * 0.6 + 30)
    if out + south <= 0:
        return base - 0.1
    ease = smooth(0.0, 26.0, out)
    rise = 62.0 * (1 - math.exp(-out / 62.0)) + 10.0 * n * ease + 9.0 * (gully - 0.5) * ease * smooth(10, 60, out)
    fall = 0.9 * south ** 1.06 * (1 + 0.25 * n)
    return max(base + rise - fall, -78.0 + n * 7)


def canopy(rng):
    """The woods as one crowned surface: every cell of a loose hexagonal scatter is one tree top with its own colour."""
    step = 2.3
    xs, zs = np.arange(-190, 190.1, step), np.arange(-175, 176, step)
    gap = 6.6
    # tree tops on a jittered lattice
    trees = {}
    for i in range(int(400 / gap) + 2):
        for j in range(int(380 / gap) + 2):
            x = -198 + i * gap + (gap / 2 if j % 2 else 0) + rng.uniform(-1.5, 1.5)
            z = -184 + j * gap + rng.uniform(-1.5, 1.5)
            drift = noise.noise(Vector((x * 0.02, z * 0.02, 31.0))) + 0.5 * noise.noise(Vector((x * 0.06, z * 0.06, 12.0)))
            hue = float(rng.uniform(0.0, 0.34) if rng.random() < 0.14 + 0.5 * smooth(0.12, 0.5, drift) else rng.uniform(0.66, 1.0))        # 0 = maple red, 1 = deep green
            trees.setdefault((int(x // 14), int(z // 14)), []).append((x, z, rng.uniform(3.6, 5.2), rng.uniform(3.4, 6.6), hue, rng.uniform(0.85, 1.12)))
    bm = bmesh.new()
    col = bm.loops.layers.float_color.new("Col")
    uv = bm.loops.layers.uv.new("UVMap")
    grid, info = {}, {}
    for i, x in enumerate(xs):
        for j, z in enumerate(zs):
            inside = abs(x) < 52 and -44 < z < 72 or abs(x) < 24 and 60 < z < 104
            x2, z2 = x + rng.uniform(-0.6, 0.6), z + rng.uniform(-0.6, 0.6)
            y = land_y(x2, z2)
            slope = math.hypot(land_y(x2 + 2, z2) - land_y(x2 - 2, z2), land_y(x2, z2 + 2) - land_y(x2, z2 - 2)) / 4
            best = None
            for a in (-1, 0, 1):
                for b in (-1, 0, 1):
                    for t in trees.get((int(x2 // 14) + a, int(z2 // 14) + b), ()):
                        d = math.hypot(t[0] - x2, t[1] - z2) / t[2]
                        h = t[3] * math.sqrt(max(0.0, 1 - d * d)) if d < 1 else 0.0
                        if best is None or h > best[0]:
                            best = (h, t)
            crag = smooth(1.15, 1.6, slope + 0.35 * noise.noise(Vector((x * 0.05, z * 0.05, 77.0))))
            h, t = best if best else (0.0, (0, 0, 1, 1, 0.5, 1))
            h *= (1 - crag)
            if inside:
                h = 0.0
            grid[i, j] = bm.verts.new(k.to_blender(x2, y + h - (0.0 if inside else 1.2), z2))
            light = smooth(0.30, 1.0, h / t[3])
            info[i, j] = (0.0 if inside else light, t[4], crag, 1.0 if inside else t[5] * 0.5)
    for i in range(len(xs) - 1):
        for j in range(len(zs) - 1):
            x, z = xs[i], zs[j]
            if abs(x) < 40 and -34 < z < 62:                       # under the building and the garden: never seen
                continue
            a, b, c, d = (i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j)
            for tri in ((a, b, c), (a, c, d)):
                f = bm.faces.new([grid[q] for q in tri])
                f.smooth = True
                f.normal_update()
                if f.normal.z < 0:
                    f.normal_flip()
                table = {grid[q]: info[q] for q in tri}
                for loop in f.loops:
                    v = loop.vert
                    loop[col] = table[v]
                    loop[uv].uv = (v.co.x / 9.0, v.co.y / 9.0)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    return k.new_object("ART_Far_Woods", bm, "Dojo_Woods", smooth=True)


def ranges(rng):
    """Seven ranges, each paler and bluer than the last; colour r = distance, g = height up the slope, b = spur."""
    out = []
    layers = ((235.0, -60, 24, 26, 46, 0.0), (290.0, -62, 40, 40, 40, 0.18), (350.0, -60, 62, 52, 34, 0.36), (430.0, -60, 80, 66, 28, 0.54),
              (520.0, -60, 112, 84, 22, 0.72), (640.0, -60, 168, 118, 15, 0.88), (780.0, -60, 235, 150, 10, 1.0))
    for level, (radius, foot, mean, rise, freq, far) in enumerate(layers):
        seg = 300
        bm = bmesh.new()
        layer = bm.loops.layers.float_color.new("Col")
        rows = []
        for i in range(seg):
            a = math.tau * i / seg
            c, s = math.cos(a), math.sin(a)
            f = freq / 10.0
            peak = 0.0
            amp = 1.0
            for o in range(5):                                      # ridged noise: sharp crests, broad valleys
                r = 1 - abs(noise.noise(Vector((c * f * 2.0 ** o, s * f * 2.0 ** o, 17.0 * level + o * 5.0)))) * 2.1
                peak += amp * r
                amp *= 0.46
            crest = mean + rise * (peak / 1.85 - 0.45)
            if level < 3:                                           # a fringe of tree tops
                crest += 2.4 * abs(noise.noise(Vector((i * 0.9, level * 9.0, 1.0)))) + (1.6 if i % 2 else 0.0)
            spur = noise.noise(Vector((c * f * 7, s * f * 7, 40.0 + level)))
            ring = []
            for t, pull in ((0.0, 0.70), (0.30, 0.80), (0.58, 0.88), (0.82, 0.95), (1.0, 1.0)):
                w = spur * 0.05 * math.sin(math.pi * t)
                r = radius * (pull + w)
                ring.append((bm.verts.new(k.to_blender(c * r, foot + (crest - foot) * (t ** 1.25), 40 + s * r)), t, spur * 0.5 + 0.5))
            rows.append(ring)
        for i in range(seg):
            a, b = rows[i], rows[(i + 1) % seg]
            for m in range(4):
                quad = (a[m], a[m + 1], b[m + 1], b[m])
                tris = ((0, 1, 2), (0, 2, 3)) if (i + m) % 2 else ((0, 1, 3), (1, 2, 3))
                for tri in tris:
                    f = bm.faces.new([quad[q][0] for q in tri])
                    f.normal_update()
                    if f.normal.dot(Vector((f.calc_center_median().x, f.calc_center_median().y + 40, 0))) > 0:
                        f.normal_flip()
                    vals = {quad[q][0]: quad[q] for q in tri}
                    for loop in f.loops:
                        _, t, sp = vals[loop.vert]
                        loop[layer] = (far, t, sp, 1.0)
        out.append(k.new_object("ART_Far_Range_%d" % level, bm, "Dojo_Range"))
    return out


def mist():
    """Flat rings between the ranges for a sea of mist (its shader makes the billows). Colour r fades the rims."""
    out = []
    for n, (r0, r1, y) in enumerate(((105.0, 300.0, -27.0), (240.0, 460.0, -13.0))):
        bm = bmesh.new()
        col = bm.loops.layers.float_color.new("Col")
        rings = [(r0, 0.0), (r0 * 0.7 + r1 * 0.3, 1.0), (r0 * 0.35 + r1 * 0.65, 1.0), (r1, 0.0)]
        rows = [[(bm.verts.new(k.to_blender(math.cos(a) * r, y, 40 + math.sin(a) * r)), v) for a in np.arange(48) * math.tau / 48] for r, v in rings]
        for a, b in zip(rows, rows[1:]):
            for i in range(48):
                j = (i + 1) % 48
                f = bm.faces.new([a[i][0], a[j][0], b[j][0], b[i][0]])
                f.normal_update()
                if f.normal.z < 0:
                    f.normal_flip()
                vals = {q[0]: q[1] for q in (a[i], a[j], b[j], b[i])}
                for loop in f.loops:
                    loop[col] = (vals[loop.vert], 0, 0, 1)
        out.append(k.new_object("ART_Far_Mist_%d" % n, bm, "Dojo_Mist"))
    return out


def bamboo(rng):
    """A clump of seven culms, 9-12 m, leaning apart; feathery leaf cards on the upper two thirds."""
    limbs, cards = [], k.Cards()
    parts = []
    for i in range(7):
        a, r = i * 2.4, 0.25 + 0.16 * i
        x, z = math.cos(a) * r, math.sin(a) * r
        h, lean = rng.uniform(9.0, 12.5), rng.uniform(0.5, 1.6)
        w = a + rng.uniform(-0.4, 0.4)
        path = [(x, -0.2, z, 0.075), (x + math.cos(w) * lean * 0.12, h * 0.35, z + math.sin(w) * lean * 0.12, 0.068), (x + math.cos(w) * lean * 0.45, h * 0.7, z + math.sin(w) * lean * 0.45, 0.05),
                (x + math.cos(w) * lean * 1.25, h, z + math.sin(w) * lean * 1.25, 0.015)]
        limb = k.spline(path, 4)
        limbs.append(limb)
        parts.append(k.tube(limb, 6))
        for t in np.linspace(0.30, 1.0, 17):
            q = limb[min(int(t * (len(limb) - 1)), len(limb) - 1)]
            for _ in range(2):
                b = rng.uniform(0, math.tau)
                reach = rng.uniform(0.35, 0.95) * (1.15 - t * 0.5)
                c = np.array([q[0] + math.cos(b) * reach, q[1] + rng.uniform(-0.25, 0.15), q[2] + math.sin(b) * reach])
                out = np.array([math.cos(b), 0.35, math.sin(b)])
                side = np.array([-math.sin(b), rng.uniform(-0.3, 0.3), math.cos(b)])
                down = np.array([math.cos(b) * 0.55, -0.75, math.sin(b) * 0.55])
                s = rng.uniform(0.55, 0.85)
                light = float(np.clip(t * 0.8 + rng.uniform(-0.1, 0.25), 0, 1))
                cards.quad(c, side * s, -down * s, out / np.linalg.norm(out), (light, rng.random(), rng.random(), 1.0))
    wood = k.join(parts, "Bamboo_Wood")
    k.limb_uv(wood, limbs, 1.0)
    wood.data.materials.clear()
    wood.data.materials.append(k.material("Dojo_Culm"))
    wood.data.shade_smooth()
    leaves = cards.build("Bamboo_Leaves", "Dojo_BambooLeaves")
    return [wood, leaves]


def pine(rng):
    """A garden pine trained in clouds: a bent trunk and five flat pads, 4.6 m."""
    trunk = k.spline([(0, -0.3, 0, 0.30), (0.15, 0.6, 0.05, 0.22), (0.62, 1.5, 0.1, 0.18), (0.35, 2.5, -0.1, 0.14), (-0.25, 3.3, 0.0, 0.10), (-0.05, 4.1, 0.05, 0.05)], 4)
    pads = ((1.55, 1.75, 0.2, 0.85), (-0.85, 2.35, 0.35, 0.80), (0.95, 2.95, -0.75, 0.70), (-1.0, 3.45, -0.35, 0.66), (-0.02, 4.25, 0.05, 0.78))
    limbs = [trunk] + [k.spline([(trunk[min(int(y / 4.1 * 14) + 3, len(trunk) - 1)][0], y - 0.35, 0, 0.09), (x * 0.55, y - 0.15, z * 0.5, 0.06), (x, y - 0.1, z, 0.025)], 3) for x, y, z, _ in pads[:-1]]
    wood = k.fuse([k.tube(q, 8, rng, 0.06) for q in limbs], "Pine_Wood", 0.05, 3, 1100)
    k.limb_uv(wood, limbs, 1.0)
    wood.data.shade_smooth()
    leaves, core = k.foliage(pads, rng, 60.0, 0.62, "Pine_Leaves", crown=(0, 2.4, 0))
    for ob in (leaves, core):
        for v in ob.data.vertices:
            near = min(pads, key=lambda m: (m[0] - v.co.x) ** 2 + (m[2] + v.co.y) ** 2 + (m[1] - v.co.z) ** 2)
            v.co.z = near[1] + (v.co.z - near[1]) * 0.45
    leaves.data.materials[0], core.data.materials[0] = k.material("Dojo_PineLeaves"), k.material("Dojo_PineCore")
    return [wood, leaves, core]


def plant(rng):
    for i, (x, z) in enumerate(L.TREES):
        put("Maple", x, CY, z, 1.0, 97 * i)
        bed = V2.BEDS[i]
        cx, cz = np.mean(bed, 0)
        for n in range(64):                                        # ferns and tufts on the moss
            a, r = rng.uniform(0, math.tau), math.sqrt(rng.random()) * 0.95
            edge = bed[int(a / math.tau * len(bed)) % len(bed)]
            px, pz = cx + (edge[0] - cx) * r, cz + (edge[1] - cz) * r
            if math.hypot(px - x, pz - z) < 0.9:
                continue
            put("Fern" if n % 3 == 0 else "Grass", px, CY + 0.02, pz, rng.uniform(0.5, 0.95), rng.uniform(0, 360))
        s = 1 if x > 0 else -1
        put("Bush", x + s * 2.4, CY, z - 0.9, 1.25, rng.uniform(0, 360)), put("Bush", x - s * 0.6, CY, z + (2.0 if z < 50 else -2.1), 0.95, rng.uniform(0, 360))
        put("Bush", x + s * 1.1, CY, z + (2.7 if z < 50 else -2.8), 0.62, rng.uniform(0, 360))
    ring = L.pond_ring(1.0)
    for i in list(range(8, 17)) + [20, 21, 3]:
        x, z = ring[i]
        for _ in range(2):
            put("Reeds", x + rng.uniform(0.0, 0.6), CY - 0.25, z + rng.uniform(-0.3, 0.3), rng.uniform(0.6, 1.0), rng.uniform(0, 360))
    for i in range(34):                                             # ferns between the pond's stones
        a = rng.uniform(0, math.tau)
        q = L.pond_ring(1.09)[int(a / math.tau * 24)]
        put("Fern" if i % 3 else "Bluebell", q[0] + rng.uniform(-0.25, 0.25), CY + 0.02, q[1] + rng.uniform(-0.25, 0.25), rng.uniform(0.4, 0.75), rng.uniform(0, 360))
    for x, z, s in ((-26.6, 47.2, 1.2), (-27.4, 51.0, 1.4), (-26.9, 55.6, 1.15), (-14.0, 59.3, 0.9), (13.5, 44.2, 0.8), (27.6, 47.0, 1.3), (27.7, 53.5, 1.2), (27.6, 58.0, 1.0),
                    (-10.6, 65.6, 1.1), (10.6, 65.6, 1.1), (-14.5, 65.8, 0.85), (14.5, 65.8, 0.85), (-13.4, 33.2, 1.1), (13.4, 33.2, 1.1), (-16.4, 32.9, 0.85), (16.4, 32.9, 0.85),
                    (-28.6, 49.4, 0.8), (28.7, 50.6, 0.8), (28.8, 55.6, 0.7), (-28.7, 58.6, 0.95), (-18.6, 33.0, 0.7), (18.8, 33.0, 0.7), (-17.9, 65.9, 0.7), (17.6, 65.9, 0.7)):
        put("Bush", x, CY, z, s, rng.uniform(0, 360))
    for x, z, s, y in ((-28.2, 53.2, 1.0, 40), (28.2, 60.6, 0.95, 200), (-20.6, 33.4, 0.8, 120), (20.8, 33.4, 0.85, 300)):
        put("Pine", x, CY, z, s, y)
    # bamboo behind both wings, thick at the back corners, and past the wall by the gate
    for s in (-1, 1):
        for i in range(21):
            z = 34 + i * 1.65 + rng.uniform(-0.5, 0.5)
            put("Bamboo", s * (43.0 + rng.uniform(0, 4.2)), CY - 0.2, z, rng.uniform(0.95, 1.25), rng.uniform(0, 360))
        for i in range(4):
            put("Bamboo", s * rng.uniform(40.0, 43.5), CY - 0.2, 72.5 + rng.uniform(0, 3), rng.uniform(0.7, 0.95), rng.uniform(0, 360))
    for x, z, y, s in ((-24, 99, -6.5, 1.35), (-17.5, 103, -8.5, 1.4), (-11, 107, -11.5, 1.5), (12, 106, -11.0, 1.5), (18, 102, -8.0, 1.35), (24.5, 98, -6.0, 1.4), (27, 90, -5.0, 1.3),
                       (-27, 91, -5.0, 1.3), (-31, 103, -9.0, 1.6), (31, 104, -9.0, 1.6), (0, 113, -15.5, 1.5), (-20, 113, -13.0, 1.6), (21, 112, -13.0, 1.6)):
        put("Maple" if int(x * 3 + z) % 3 else "Tree", x, y, z, s, rng.uniform(0, 360))     # crowns seen over the overlook's parapet
    placed, tries = [], 0
    while len(placed) < 90 and tries < 20000:                      # single trees where the woods begin
        tries += 1
        x, z = rng.uniform(-78, 78), rng.uniform(-70, 104)
        if abs(x) < 50 and -42 < z < 70 or abs(x) < 21 and z > 60:
            continue
        near = max(abs(x) - 50, -42 - z, z - 90, 0)
        if rng.random() > math.exp(-near / 16) or any((x - a) ** 2 + (z - b) ** 2 < 24 for a, b in placed):
            continue
        placed.append((x, z))
        put("Maple" if rng.random() < 0.42 else "Tree", x, land_y(x, z) - 0.3, z, rng.uniform(1.0, 1.6), rng.uniform(0, 360))


def main():
    root = sys.argv[sys.argv.index("--") + 1]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rng = np.random.default_rng(23)
    objects = [*V2.maple(rng), V2.rocks(rng)]                       # same seed and order as v2: the stones collide
    rng = np.random.default_rng(31)
    objects += [canopy(rng), *ranges(rng), *mist(), *bamboo(rng), *pine(rng)]
    plant(rng)
    objects += [o for o in bpy.data.objects if o.name.startswith("PUT_")]
    k.export(os.path.join(root, "assets", "environments", "grand_dojo_v3", "dojo_v3_garden.glb"), objects)
    print("GARDEN_REPORT " + json.dumps({o.name: k.triangles([o]) for o in objects if o.type == "MESH"}), V2._count)


if __name__ == "__main__":
    main()
