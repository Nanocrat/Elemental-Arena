"""What makes the harbour a place people left in a hurry: torn sails stiff with ice, cargo, lanterns on lines, flags,
nets, boats, the ships locked in behind the breakwater. Called by art.py, which hands over itself as `a`.

Materials that move in Godot: Frost_Flag (UV.x = metres out from its pole, which it leaves along x), Frost_Garland and
Frost_GarlandGlow (vertex colour b = how far a line swings there), Frost_Halo (UV = corner of a card facing the camera,
vertex colour r = size / 8 m, g = strength).
"""

import math

import numpy as np

UP = np.array((0, 1.0, 0))


def halo(bag, at, size, strength=0.6, swing=0.0):
    x, y, z = at
    e = 0.004
    bag.face([(x - e, y - e, z), (x + e, y - e, z), (x + e, y + e, z), (x - e, y + e, z)], "Frost_Halo", (size / 8.0, strength, swing, 1.0), out=(0, 0, 1), uv=[(0, 0), (1, 0), (1, 1), (0, 1)])


def sail(bag, a, b, drops, belly, tone=0.55, holes=()):
    """A sail hanging from the line a-b, torn along its foot. `drops` are its lengths across; `belly` is how it froze, bulging."""
    a, b, belly = np.asarray(a, float), np.asarray(b, float), np.asarray(belly, float)
    n, rows = len(drops) - 1, 5
    grid = []
    for i, drop in enumerate(drops):
        top = a + (b - a) * i / n
        fold = 0.16 * math.sin(i * 2.3) + 0.10 * math.sin(i * 5.1 + 1)
        grid.append([top - UP * drop * r / rows + belly * (math.sin(math.pi * min(1.0, r / rows * 0.8)) * (0.75 + 0.25 * math.sin(math.pi * i / n)) + fold * r / rows) for r in range(rows + 1)])
    way = unit(b - a)
    out = unit(np.cross(way, UP))
    for i in range(n):
        for r in range(rows):
            if (i, r) in holes:
                continue
            q = [grid[i][r], grid[i + 1][r], grid[i + 1][r + 1], grid[i][r + 1]]
            t = tone + 0.10 * math.sin(i * 1.9) - 0.05 * r + bag.rng.uniform(-0.05, 0.05)
            for look, lift in ((out, 0.025), (-out, -0.025)):
                for tri in ((0, 1, 2), (0, 2, 3)) if (i + r) % 2 else ((0, 1, 3), (1, 2, 3)):
                    bag.face([q[c] + out * lift for c in tri], "Frost_Cloth", (t, 0.6, 0.0, 1.0), out=look)
    for i in range(n):
        bag.icicles(grid[i][-1], grid[i + 1][-1], 3, 0.75, 0.05)


def unit(v):
    return v / (np.linalg.norm(v) + 1e-9)


def flag(bag, pole, long, tall, red=True, tail=True):
    """A pennant: Godot swings it round with the wind and lets it flap."""
    x, y, z = pole
    n = 6
    for i in range(n):
        u0, u1 = long * i / n, long * (i + 1) / n
        half = lambda u, long=long: tall / 2 * (1 - (0.72 if tail else 0.25) * u / long)
        for look in (1.0, -1.0):
            pts = [(x + u0, y - half(u0), z), (x + u1, y - half(u1), z), (x + u1, y + half(u1), z), (x + u0, y + half(u0), z)]
            bag.face(pts, "Frost_Flag", (0.5, 0.5, 1.0 if bag.side < 0 else 0.0, 0.0 if red else 1.0), out=(0, 0, look), uv=[(u0, 2.0 if look < 0 else -1.0)] + [(u1, 2.0 if look < 0 else -1.0)] * 2 + [(u0, 2.0 if look < 0 else -1.0)])


def pole(bag, at, tall, r=0.07):
    x, y, z = at
    bag.limb([(x, y, z, r * 1.3), (x, y + tall, z, r)], 6, col=bag.tint(0.4, 0.0))
    bag.block(x - r * 1.6, x + r * 1.6, y + tall, y + tall + 0.12, z - r * 1.6, z + r * 1.6, "Frost_Iron", bag.tint(0.6, 0.9))


def garland(bag, a, b, sag, lights, lamps_out=None):
    """Lanterns on a line between two poles."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    at = lambda t: a + (b - a) * t - UP * sag * 4 * t * (1 - t)
    weight = lambda t: 4 * t * (1 - t)
    n = 8
    for i in range(n):
        p, q = at(i / n), at((i + 1) / n)
        cp, cq = (0.35, 0.5, weight(i / n), 1.0), (0.35, 0.5, weight((i + 1) / n), 1.0)
        for d, e in ((UP * 0.03, UP * -0.03), (np.array((0, 0, 0.03)), np.array((0, 0, -0.03)))):
            for look in (1, -1):
                normal = np.cross(b - a, d) * look
                bag.face([p + e, q + e, q + d, p + d], "Frost_Garland", [cp, cq, cq, cp], out=normal)
    for i in range(lights):
        t = (i + 0.5) / lights
        p, w = at(t) - UP * 0.30, weight(t)
        s = 0.105
        ring = lambda r, y: [p + np.array((math.cos(math.tau * (q + 0.5) / 4) * r, y, math.sin(math.tau * (q + 0.5) / 4) * r)) for q in range(4)]
        bag.solid(ring(s, -0.13), ring(s, 0.11), "Frost_GarlandGlow", (0.85, bag.rng.random(), w, 1.0))
        bag.solid(ring(0.20, 0.11), ring(0.04, 0.26), "Frost_Garland", (0.25, 0.5, w, 1.0))
        bag.solid(ring(0.15, -0.18), ring(0.15, -0.13), "Frost_Garland", (0.25, 0.5, w, 1.0))
        halo(bag, p, 1.9, 0.34, w)


def crate(bag, at, s, turn, mat="Frost_Timber"):
    x, y, z = at
    c, d = math.cos(turn) * s / 2, math.sin(turn) * s / 2
    ring = lambda h, k=1.0: [(x + (c * i - d * j) * k, h, z + (d * i + c * j) * k) for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    bag.solid(ring(y), ring(y + s), mat, bag.tint(None, 0.9))
    for h in (y + 0.02, y + s - 0.14):
        bag.solid(ring(h, 1.05), ring(h + 0.12, 1.05), mat, bag.tint(0.35, 0.4), caps=True)


def cargo_net(a, bag, hang, drop):
    """Crates in a net, still slung from the yard."""
    hang = np.asarray(hang, float)
    base = hang - UP * drop
    for dx, dy, dz, s, turn in ((-0.35, 0.05, -0.1, 0.75, 0.3), (0.42, 0.0, 0.15, 0.7, 1.0), (0.0, 0.72, 0.05, 0.68, 0.6)):
        crate(bag, base + np.array((dx, dy, dz)), s, turn)
    ring = [(0.0, 0.85), (0.6, 1.12), (1.2, 0.85), (1.75, 0.35)]
    n = 8
    row = lambda i: [base + np.array((math.cos(math.tau * q / n) * ring[i][1], ring[i][0] - 0.12, math.sin(math.tau * q / n) * ring[i][1])) for q in range(n)]
    for i in range(3):
        lo, hi = row(i), row(i + 1)
        for q in range(n):
            bag.rope(lo[q], hi[(q + 1) % n], r=0.028)
            bag.rope(lo[q], hi[q - 1], r=0.028)
    for p in row(3)[::2]:
        bag.rope(p, hang, r=0.035)
    bag.icicles(base + (-0.6, -0.1, 0), base + (0.6, -0.1, 0.2), 7, 0.8)


def frozen_line(bag, a, b, count, longest=0.7):
    bag.icicles(a, b, count, longest, 0.05)


def figurehead(a, bag, K, end):
    """A narwhal carved under the bowsprit, tusk first."""
    side = K(0, 0, 1) - K(0, 0, 0)
    pts = [(*K(end + 0.45, 2.9, 0), 0.20), (*K(end + 0.75, 3.7, 0), 0.40), (*K(end + 1.05, 4.45, 0), 0.44), (*K(end + 1.45, 5.0, 0), 0.34), (*K(end + 1.8, 5.2, 0), 0.14)]
    bag.limb(pts, 8, "Frost_Timber", bag.tint(0.72, 0.6))
    bag.limb([(*K(end + 1.7, 5.18, 0), 0.10), (*K(end + 2.5, 5.62, 0), 0.06), (*K(end + 3.2, 6.0, 0), 0.012)], 5, "Frost_Cloth", bag.tint(0.8, 0.0))
    for s in (1, -1):
        root = K(end + 1.0, 4.2, s * 0.38)
        bag.solid([root, root + K(0.35, 0, 0) - K(0, 0, 0), root + K(0.2, 0.1, s * 0.05) - K(0, 0, 0)],
                  [p + K(-0.45, -0.55, s * 0.62) - K(0, 0, 0) for p in (root, root + K(0.12, 0, 0) - K(0, 0, 0), root + K(0.08, 0.05, s * 0.02) - K(0, 0, 0))], "Frost_Timber", bag.tint(0.6, 0.4))


def splinters(bag, K, rng, hull_off, reach):
    """Planks torn half loose along the break."""
    for s in (1, -1):
        for _ in range(9):
            along = rng.uniform(12.6, 19.8)
            y = min(0.4 + (along - 12.0) / 9.0 * 3.2, 3.2) * rng.uniform(0.35, 1.0)
            a = K(along, y, s * (hull_off(y) + 0.05))
            b = K(along - rng.uniform(0.7, 1.6), y + rng.uniform(-0.25, 0.5), s * (hull_off(y) + rng.uniform(0.08, 0.30)))
            bag.beam(a, b, 0.26, 0.06, col=bag.tint(rng.uniform(0.45, 0.8), 0.2), up=K(0, 0, s) - K(0, 0, 0), chamfer=0, taper=rng.uniform(0.2, 0.7))


def rowing_boat(bag, at, long, turn, tone=0.5, red=False):
    """Keel up, lashed down for the winter."""
    x, y, z = at
    c, s = math.cos(turn), math.sin(turn)
    put = lambda u, v, h: (x + c * u - s * v, y + h, z + s * u + c * v)
    rows = []
    for t in (-1.0, -0.72, -0.3, 0.2, 0.65, 1.0):
        w = 0.72 * max(0.0, 1 - abs(t) ** 2.6) + 0.04
        h = 0.62 - 0.14 * t * t
        rows.append([put(t * long / 2, v * w, q * h) for v, q in ((-1.0, 0.0), (-0.86, 0.5), (-0.38, 0.9), (0.0, 1.0), (0.38, 0.9), (0.86, 0.5), (1.0, 0.0))])
    middle = put(0, 0, 0.1)
    col = bag.tint(tone, 0.75, 0.0 if red else 1.0)
    for lo, hi in zip(rows, rows[1:]):
        for i in range(6):
            bag.face([lo[i], lo[i + 1], hi[i + 1], hi[i]], "Frost_Timber", col, middle=middle, uv=[(i * 0.25, 0), (i * 0.25 + 0.25, 0), (i * 0.25 + 0.25, 1), (i * 0.25, 1)])
    bag.beam(put(-long / 2, 0, 0.5), put(long / 2, 0, 0.5), 0.09, 0.14, col=bag.tint(0.35, 0.9), chamfer=0)


def net_drape(bag, x0, x1, top, low, z):
    """A fishing net hung on the wall with its floats."""
    n = 9
    pts = [(x0 + (x1 - x0) * i / n, top - 0.35 * math.sin(math.pi * i / n) - 0.1 * (i % 2), z) for i in range(n + 1)]
    feet = [(p[0] + bag.rng.uniform(-0.2, 0.2), low + 0.5 * math.sin(i * 1.7) ** 2, z + 0.04) for i, p in enumerate(pts)]
    for i in range(n):
        bag.rope(pts[i], pts[i + 1], r=0.035)
        bag.rope(pts[i], feet[i + 1], r=0.02)
        bag.rope(pts[i + 1], feet[i], r=0.02)
        for t in (0.3, 0.62):
            p, q = np.array(pts[i]), np.array(feet[i])
            p2, q2 = np.array(pts[i + 1]), np.array(feet[i + 1])
            bag.rope(p + (q - p) * t, p2 + (q2 - p2) * t, r=0.02)
        if i % 2 == 0:
            bag.lump_here(_ball(bag, pts[i], 0.13), "Frost_Timber", bag.tint(0.7, 0.6, 0.0))
    frozen_line(bag, pts[0], pts[-1], 12, 0.9)


def _ball(bag, at, r):
    import art as valley
    return valley.placed_boulder(bag.rng, at[0] * bag.side, at[1] - r, (at[2] + r * 0.6) * bag.side, r, 2 * r, 10)


def tall_ship(a, bag, x, z, long, masts, lamps):
    """A schooner locked in the ice beyond the wall: from the floor only her masts, yards and lights show."""
    rng = bag.rng
    rows = []
    for t in np.linspace(-1, 1, 9):
        w = 2.7 * (1 - abs(t) ** 3.2) + 0.12
        sheer = 0.9 * t * t
        rows.append([(x + t * long / 2, y + (sheer if y > 1 else 0), z + v * w) for v, y in ((-0.72, -1.4), (-1.0, 1.0), (-1.02, 3.0), (1.02, 3.0), (1.0, 1.0), (0.72, -1.4))])
    for lo, hi in zip(rows, rows[1:]):
        for i in range(5):
            bag.face([lo[i], lo[i + 1], hi[i + 1], hi[i]], "Frost_Planks", bag.tint(0.4 + 0.08 * (i % 2), 0.7, 0.0 if i in (1, 3) else 1.0), middle=(x, 0.5, z), uv=[(0, 0), (0.6, 0), (0.6, 1), (0, 1)])
    bag.block(x + long * 0.22, x + long * 0.40, 3.2, 5.6, z - 1.7, z + 1.7, "Frost_Planks", bag.tint(0.5, 0.6))
    for dx in (0.26, 0.35):
        a.window(bag, x + long * dx, 4.1, z + 1.72, 0.8, 0.8, 0.8)
    for i, (at, tall) in enumerate(masts):
        mx = x + at
        bag.limb([(mx, 2.6, z, 0.30), (mx, tall * 0.6, z, 0.24), (mx + 0.15, tall, z, 0.10)], 7, col=bag.tint(0.4, 0.2))
        for h, reach in ((tall * 0.62, 4.0), (tall * 0.83, 2.7)):
            tilt = rng.uniform(-0.09, 0.09)
            p, q = np.array((mx - reach, h - tilt * reach, z + 0.3)), np.array((mx + reach, h + tilt * reach, z + 0.3))
            bag.limb([(*p, 0.08), (*((p + q) / 2), 0.15), (*q, 0.08)], 6, col=bag.tint(0.4, 0.8))
            pts = [p + (q - p) * t for t in np.linspace(0.05, 0.95, 9)]
            bag.limb([(*(c - UP * 0.28), 0.10 if j in (0, 8) else rng.uniform(0.18, 0.32)) for j, c in enumerate(pts)], 6, "Frost_Cloth", bag.tint(0.62, 1.0))
            bag.icicles(pts[0] - UP * 0.45, pts[-1] - UP * 0.45, 13, 1.4, 0.08)
            for e in (p, q):
                bag.rope(e, (mx, min(tall, h + 2.6), z), r=0.04)
        for s in (-1, 1):
            for off in (-1.6, 0.0, 1.6):
                bag.rope((mx + off, 3.3, z + s * 2.5), (mx, tall * 0.80, z), r=0.045)
        flag(bag, (mx + 0.15, tall - 0.35, z), 2.3, 0.6, red=i % 2 == 0)
        a.lantern(bag, (mx + 0.4, tall * 0.58, z + 0.45), lamps, None)
    first, last = masts[0], masts[-1]
    bag.rope((x + first[0], first[1] * 0.9, z), (x + last[0], last[1] * 0.9, z), 0.8, 0.05, 6)
    bag.rope((x + first[0], first[1] * 0.85, z), (x - long / 2 - 3.2, 5.2, z), 0.6, 0.05, 6)
    bag.limb([(x - long / 2 + 0.8, 3.6, z, 0.2), (x - long / 2 - 3.4, 5.3, z, 0.09)], 6, col=bag.tint(0.4, 0.8))


def turret(a, bag, x, z, base, tall, lamps):
    """The breakwater's own small beacon, sister to the lighthouse."""
    ring = [(math.cos(math.tau * (q + 0.5) / 8), math.sin(math.tau * (q + 0.5) / 8)) for q in range(8)]
    for y0, y1, r0, r1, red in ((base, base + tall * 0.45, 1.75, 1.5, 1.0), (base + tall * 0.45, base + tall * 0.72, 1.5, 1.38, 0.0), (base + tall * 0.72, base + tall, 1.38, 1.3, 1.0)):
        bag.sweep([(x, y0, z, r0), (x, y1, z, r1)], ring, "Frost_Stone", bag.tint(0.62, 0.6, red), up=(0, 0, 1), caps=False)
    top = base + tall
    bag.sweep([(x, top, z, 1.45), (x, top + 0.28, z, 1.75)], ring, "Frost_Stone", bag.tint(0.6, 1.0), up=(0, 0, 1))
    bag.sweep([(x, top + 0.28, z, 0.72), (x, top + 1.7, z, 0.72)], ring, "Frost_Glow", (1.0, 0.4, 0.0, 1.0), up=(0, 0, 1))
    for q in range(8):
        p = ring[q]
        bag.beam((x + p[0] * 0.85, top + 0.28, z + p[1] * 0.85), (x + p[0] * 0.85, top + 1.75, z + p[1] * 0.85), 0.12, 0.12, "Frost_Iron", bag.tint(0.4, 0.0), up=(1, 0, 0), chamfer=0)
    bag.sweep([(x, top + 1.7, z, 1.25), (x, top + 2.3, z, 0.85), (x, top + 3.4, z, 0.08)], ring, "Frost_Stone", bag.tint(0.5, 0.9, 0.0), up=(0, 0, 1))
    bag.icicles((x - 1.1, top + 1.7, z + 0.6), (x + 1.1, top + 1.7, z + 0.6), 8, 0.7, 0.08)
    halo(bag, (x, top + 1.0, z), 7.0, 0.55)
    lamps.append(a.empty("FX_Beacon_%02d" % (len(lamps) + 1), (x, top + 1.0, z + 1.2), bag.side))
