"""Frostbound Harbour's moving pieces: the bowhead whale, open water with its broken rim, floes, flying shards and the splash.

Run:
  blender -b --factory-startup --python tools/blender/frostbound_harbour/hazards.py -- <project_root>
Writes assets/environments/frostbound_harbour/frostbound_hazards.glb. Every piece has its origin where Godot places it:
HZ_Water_<A|B> and HZ_Rim_<A|B> at the middle of the sheet's top, HZ_Floe at the middle of its top, HZ_Shard_<1-4> at
their hearts, HZ_Whale at its shoulders with the head along +x and its back up (frostbound/whale.gdshader bends it).
Whale vertex colours: r = tone, a = 1 black skin .. 0 white chin.
"""

import importlib.util
import math
import os
import sys

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("harbour_art", os.path.join(HERE, "art.py"))
a = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(a)
lay, g = a.lay, a.g
WATER_Y = -0.22


def build_water(name):
    """The dark surface: r = 0 in the middle to 1 at the edge, UV = metres from the middle."""
    _, _, rx, rz = lay.SHEETS[name]
    bag, n = a.Bag(), 40
    tones = (0.3, 0.55, 0.75, 0.9, 1.0)
    rows = [[(rx * t * math.cos(math.tau * i / n), WATER_Y, rz * t * math.sin(math.tau * i / n)) for i in range(n)] for t in tones]
    flat = lambda pts, r: bag.face(pts, "Frost_Water", [(q, 0.0, 0.0, 1.0) for q in r], out=(0, 1, 0), uv=[(p[0], p[2]) for p in pts])
    for i in range(n):
        j = (i + 1) % n
        flat([(0, WATER_Y, 0), rows[0][i], rows[0][j]], (0.0, tones[0], tones[0]))
        for lo, hi, ta, tb in zip(rows, rows[1:], tones, tones[1:]):
            flat([lo[i], hi[i], hi[j], lo[j]], (ta, tb, tb, ta))
    return bag.build("HZ_Water_" + name)


def plate(bag, rng, centre, size, thick, tilt, turn, sides=5, tone=0.6, snow=0.5):
    """A broken slab of ice: ragged outline, square edges, one corner tipped."""
    centre = np.asarray(centre, float)
    ring = [(math.cos(math.tau * (i + rng.uniform(-0.25, 0.25)) / sides) * size * rng.uniform(0.75, 1.15), math.sin(math.tau * (i + rng.uniform(-0.25, 0.25)) / sides) * size * rng.uniform(0.6, 1.0)) for i in range(sides)]
    c, s = math.cos(turn), math.sin(turn)

    def put(u, v, h):
        h2 = h + u * math.tan(tilt)
        return centre + np.array((u * c - v * s, h2, u * s + v * c))
    low = [put(u * 0.94, v * 0.94, -thick) for u, v in ring]
    high = [put(u, v, 0.0) for u, v in ring]
    bag.solid(low, high, "Frost_Ice", bag.tint(tone, snow), caps=True)


def build_rim(name, rng):
    """Slabs the break left tipped round the edge, ankle high, and slush drifting inside it."""
    _, _, rx, rz = lay.SHEETS[name]
    bag = a.Bag(1.0, rng)
    count = int((rx + rz) * 2.5)
    for i in range(count):
        t = math.tau * (i + rng.uniform(-0.35, 0.35)) / count
        at = (math.cos(t) * (rx + 0.12), 0.02, math.sin(t) * (rz + 0.12))
        plate(bag, rng, at, rng.uniform(0.35, 0.75), 0.16, rng.uniform(-0.22, 0.12), t, 5, rng.uniform(0.5, 0.85), 0.3)
    for _ in range(int(rx * rz * 0.75)):
        t, r = rng.uniform(0, math.tau), math.sqrt(rng.uniform(0.02, 0.78))
        at = (math.cos(t) * rx * r, WATER_Y + 0.05, math.sin(t) * rz * r)
        if any(math.hypot(at[0] + lay.SHEETS[name][0] - f[0], at[2] + lay.SHEETS[name][1] - f[1]) < f[2] + 0.45 for f in lay.FLOES[name]):
            continue
        plate(bag, rng, at, rng.uniform(0.12, 0.42), 0.12, rng.uniform(-0.05, 0.05), rng.uniform(0, 6), 5, rng.uniform(0.5, 0.85), 0.5)
    return bag.build("HZ_Rim_" + name)


def build_floe(rng):
    bag, n = a.Bag(1.0, rng), 9
    r = lay.FLOES["A"][0][2]
    ring = lambda k, y: [(math.cos(math.tau * i / n) * r * k * w[i], y, math.sin(math.tau * i / n) * r * k * w[i]) for i in range(n)]
    w = [rng.uniform(0.96, 1.06) for _ in range(n)]
    rows = [ring(0.80, -0.62), ring(0.98, -0.28), ring(1.0, -0.05), ring(0.93, 0.0)]
    for lo, hi, tone in zip(rows, rows[1:], (0.25, 0.6, 0.95)):
        for i in range(n):
            j = (i + 1) % n
            bag.face([lo[i], lo[j], hi[j], hi[i]], "Frost_Ice", (tone, 0.5, 0.0, 1.0), middle=(0, -0.3, 0))
    bag.face(rows[-1], "Frost_Ice", (0.75, 0.5, 0.3, 1.0), out=(0, 1, 0))
    return bag.build("HZ_Floe")


def build_shards(rng):
    out = []
    for i, size in enumerate((0.95, 0.65, 0.5, 0.35), start=1):
        bag = a.Bag(1.0, rng)
        n, r = 6, size * 0.8                                           # a wedge of ice: worn top, blue broken sides
        rim = [np.array((math.cos(math.tau * q / n) * r * rng.uniform(0.7, 1.15), rng.uniform(-0.05, 0.05), math.sin(math.tau * q / n) * r * rng.uniform(0.5, 0.95))) for q in range(n)]
        top = [p * (0.66, 1, 0.66) + (0, r * rng.uniform(0.16, 0.30), 0) for p in rim]
        foot = [p * (0.50, 1, 0.50) - (0, r * rng.uniform(0.30, 0.62), 0) for p in rim]
        for low, high, skin in ((foot, rim, (0.0, 0.55)), (rim, top, (0.55, 1.0))):
            for q in range(n):
                j, tone = (q + 1) % n, rng.uniform(0.3, 0.8)
                bag.face([low[q], low[j], high[j]], "Frost_Shard", [(tone, 0.5, 0.0, skin[0]), (tone, 0.5, 0.0, skin[0]), (tone, 0.5, 0.0, skin[1])], middle=(0, 0, 0))
                bag.face([low[q], high[j], high[q]], "Frost_Shard", [(tone * 0.8, 0.5, 0.0, skin[0]), (tone * 0.8, 0.5, 0.0, skin[1]), (tone * 0.8, 0.5, 0.0, skin[1])], middle=(0, 0, 0))
        bag.face(top, "Frost_Shard", (0.8, 0.5, 0.0, 1.0), out=(0, 1, 0))
        bag.face(foot, "Frost_Shard", (0.3, 0.5, 0.0, 0.0), out=(0, -1, 0))
        out.append(bag.build("HZ_Shard_%d" % i))
    return out


def build_crown(rng):
    """The water a breach throws up: two rings of torn tongues, 1 m out and 1 m high (frostbound/crown.gdshader moves them).
    r = how far up its tongue, g = its own random, b = 0 outer ring / 1 inner."""
    bag = a.Bag(1.0, rng)
    for ring, (count, radius, tall, wide) in enumerate(((13, 1.0, 0.72, 0.34), (8, 0.55, 1.0, 0.30))):
        for i in range(count):
            t = math.tau * (i + rng.uniform(-0.3, 0.3)) / count
            out, across = np.array((math.cos(t), 0, math.sin(t))), np.array((-math.sin(t), 0, math.cos(t)))
            high, fork, own = tall * rng.uniform(0.55, 1.1), rng.uniform(-0.35, 0.35), rng.random()
            spine = [(u, out * (radius + 0.42 * u * u) + across * fork * u * u * 0.5 + (0, high * u, 0), wide * w * rng.uniform(0.8, 1.15)) for u, w in ((0.0, 1.0), (0.35, 0.95), (0.68, 0.58), (1.0, 0.0))]
            for (u0, p0, w0), (u1, p1, w1) in zip(spine, spine[1:]):
                c0, c1 = (u0, own, ring, 1.0), (u1, own, ring, 1.0)
                ridge0, ridge1 = p0 + out * 0.10 * (1 - u0), p1 + out * 0.10 * (1 - u1)    # a spine down the middle: two facets
                for s in (-1, 1):
                    e0, e1 = p0 + across * w0 * s, p1 + across * w1 * s
                    bag.face([e0, ridge0, ridge1] + ([e1] if w1 else []), "Frost_Crown", [c0, c0, c1] + ([c1] if w1 else []), out=out + across * s * 0.6)
    return bag.build("HZ_Crown")


def build_whale(rng):
    """A bowhead: a third of it is head, with the high arched mouth, a white chin and no fin on its back."""
    bag = a.Bag(1.0, rng)
    # along, half width, belly, back, how white the underside is
    spine = [(-6.6, 0.16, -0.12, 0.14, 0), (-5.6, 0.34, -0.36, 0.34, 0), (-4.4, 0.62, -0.72, 0.62, 0), (-3.0, 1.02, -1.15, 1.0, 0), (-1.5, 1.42, -1.52, 1.35, 0), (0.0, 1.62, -1.70, 1.45, 0),
             (1.2, 1.56, -1.74, 1.22, 0.2), (2.2, 1.44, -1.72, 1.34, 0.8), (3.3, 1.22, -1.55, 1.52, 1), (4.3, 0.92, -1.22, 1.38, 1), (5.1, 0.58, -0.80, 1.02, 1), (5.7, 0.26, -0.36, 0.58, 0.6)]
    n = 14
    rows = []
    for x, w, lo, hi, _ in spine:
        mid, half = (lo + hi) / 2, (hi - lo) / 2
        row = []
        for i in range(n):
            t = math.tau * (i + 0.5) / n
            c, s = math.sin(t), math.cos(t)
            row.append(np.array((x, mid + half * s, w * math.copysign(abs(c) ** 0.86, c))))
        rows.append(row)
    for r, (p, q) in enumerate(zip(rows, rows[1:])):
        x = (spine[r][0] + spine[r + 1][0]) / 2
        centre = (sum(p) + sum(q)) / (2 * n)
        for i in range(n):
            j = (i + 1) % n
            low = (p[i][1] + p[j][1] + q[i][1] + q[j][1]) / 4
            chin = spine[r + 1][4] > 0.5 and low < -0.45 - 0.10 * max(0.0, x - 3.0)
            tone = 0.42 + 0.22 * (low + 1.7) / 3.2 + rng.uniform(-0.05, 0.05)
            quad = [p[i], p[j], q[j], q[i]]
            for tri in ((0, 1, 2), (0, 2, 3)) if (i + r) % 2 else ((0, 1, 3), (1, 2, 3)):
                bag.face([quad[k] for k in tri], "Frost_Whale", (tone, 0.5, 0.0, 0.0 if chin else 1.0), middle=centre)
    bag.face(rows[-1], "Frost_Whale", (0.5, 0.5, 0.0, 1.0), out=(1, 0, 0))
    for s in (1, -1):
        # The mouth: a high bow from the snout down to below the eye, with a pale lip of baleen under it.
        line = [(5.62, 0.02, 0.30), (5.0, 0.42, 0.62), (4.2, 0.72, 0.95), (3.3, 0.66, 1.27), (2.6, 0.18, 1.50), (2.15, -0.52, 1.56), (1.95, -0.95, 1.47)]
        bag.sweep([(x, y, s * z, 1.0) for x, y, z in line], [(-0.05, -0.09), (0.05, -0.09), (0.05, 0.09), (-0.05, 0.09)], "Frost_Whale", (0.08, 0.5, 0.0, 1.0))
        bag.sweep([(x, y - 0.17, s * (z + 0.03), 1.0) for x, y, z in line[1:5]], [(-0.05, -0.12), (0.05, -0.12), (0.05, 0.10), (-0.05, 0.10)], "Frost_Whale", (0.45, 0.5, 0.0, 0.15))
        eye = np.array((2.02, -0.66, s * 1.60))
        bag.solid([eye + (dx, dy, 0) for dx, dy in ((-0.13, 0), (0, -0.09), (0.13, 0), (0, 0.09))], [eye + (dx * 0.5, dy * 0.5, s * 0.07) for dx, dy in ((-0.13, 0), (0, -0.09), (0.13, 0), (0, 0.09))], "Frost_Whale", (0.95, 0.5, 0.0, 0.35))
        # Broad paddle of a flipper.
        root = np.array((0.75, -0.95, s * 1.42))
        out = [((0.55, 0.0), 0.0), ((0.75, 0.62), 1.1), ((0.25, 0.70), 2.2), ((-0.35, 0.25), 2.9)]
        blade = [[root + np.array((front - 0.3 * d, -0.36 * d - 0.03 * k, s * d * 0.80)) for front, k in ((f, 1), (f, -1), (b - 0.55, -1), (b - 0.55, 1))] for (f, b), d in out]
        for p, q in zip(blade, blade[1:]):
            bag.solid(p, q, "Frost_Whale", (0.40, 0.5, 0.0, 1.0), caps=True)
        # Fluke.
        tail = np.array((-6.45, 0.0, 0.0))
        lobe = [tail + p for p in ((0.35, 0.02, 0.0), (-0.15, 0.05, s * 1.1), (-0.95, 0.02, s * 2.35), (-1.0, 0.0, s * 1.5), (-0.62, 0.0, s * 0.35), (-0.50, 0.0, 0.0))]
        bag.solid([p - (0, 0.07, 0) for p in lobe], [p + (0, 0.07, 0) for p in lobe], "Frost_Whale", (0.42, 0.5, 0.0, 1.0))
    for _ in range(16):                                                # pale scars and barnacles on the crown
        x, side = rng.uniform(1.0, 5.0), rng.uniform(-0.6, 0.6)
        top = np.interp(x, [q[0] for q in spine], [q[3] for q in spine])
        w = np.interp(x, [q[0] for q in spine], [q[1] for q in spine])
        at = np.array((x, top * (1 - 0.32 * side * side) - 0.05, side * w))
        r = rng.uniform(0.06, 0.13)
        bag.solid([at + (math.cos(math.tau * i / 5) * r, -0.03, math.sin(math.tau * i / 5) * r) for i in range(5)], [at + (math.cos(math.tau * i / 5) * r * 0.55, 0.07, math.sin(math.tau * i / 5) * r * 0.55) for i in range(5)], "Frost_Whale", (0.6, 0.5, 0.0, 0.3))
    for s in (1, -1):                                                  # twin blowholes
        bag.beam((1.45, 1.36, s * 0.10), (1.95, 1.42, s * 0.20), 0.12, 0.14, "Frost_Whale", (0.1, 0.5, 0.0, 1.0), chamfer=0)
    return bag.build("HZ_Whale")


def main():
    root = sys.argv[sys.argv.index("--") + 1]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    a.k._mats.clear()
    rng = np.random.default_rng(29)
    everything = [build_water(n) for n in "AB"] + [build_rim(n, rng) for n in "AB"] + [build_floe(rng)] + build_shards(rng) + [build_whale(rng), build_crown(rng)]
    a.k.export(os.path.join(root, "assets", "environments", "frostbound_harbour", "frostbound_hazards.glb"), everything)
    print("HAZARDS_REPORT", {o.name: a.k.triangles([o]) for o in everything})


if __name__ == "__main__":
    main()
