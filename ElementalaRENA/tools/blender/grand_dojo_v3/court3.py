"""Grand Dojo v3 courtyard: v2's porch, wings, gate and overlook, with a deeper koi pond, lilies, raked rings and fallen leaves."""

import math

import numpy as np

import kit3 as k  # first: it makes v2's modules importable
import court
import layout as L
from mesh import Part

Y = L.COURT_Y


def smooth_ring(shore, steps=4):
    """v2's pond outline (24 points) as a soft curve through the same points."""
    p = [np.array(q) for q in L.pond_ring(shore)]
    out = []
    for i in range(len(p)):
        a, b, c, d = p[i - 1], p[i], p[(i + 1) % len(p)], p[(i + 2) % len(p)]
        for t in np.arange(steps) / steps:
            out.append(tuple(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)))
    return out


def pond():
    """A mossy lip, a dark sloping bed far deeper to the eye than to the feet, and the water."""
    p, surface = Part(102), Part(103)
    rings = [(smooth_ring(1.10), Y + 0.004, 1.0), (smooth_ring(1.06), Y + 0.075, 1.05), (smooth_ring(1.01), Y + 0.06, 0.95), (smooth_ring(0.975), Y - 0.12, 0.6),
             (smooth_ring(0.80), Y - 0.55, 0.42), (smooth_ring(0.45), Y - 0.95, 0.30)]
    for (a, ya, ta), (b, yb, tb) in zip(rings, rings[1:]):
        for i in range(len(a)):
            j = (i + 1) % len(a)
            q = [(a[i][0], ya, a[i][1]), (a[j][0], ya, a[j][1]), (b[j][0], yb, b[j][1]), (b[i][0], yb, b[i][1])]
            n = np.cross(np.subtract(q[1], q[0]), np.subtract(q[3], q[0]))
            tones = np.array([ta, ta, tb, tb])
            p.polys("Moss2", [q if n[1] > 0 else q[::-1]], tone=tones if n[1] > 0 else tones[::-1])
    court.flat(p, "Moss2", rings[-1][0], Y - 0.95, 0.30)
    court.flat(surface, "PondWater", smooth_ring(1.0), Y - 0.07)
    # lily pads: notched discs in three drifts, a few open flowers
    rng = np.random.default_rng(12)
    for cx, cz, n in ((-22.6, 54.6, 9), (-14.7, 49.6, 6), (-21.8, 48.4, 5)):
        for i in range(n):
            a, d, r = rng.uniform(0, math.tau), rng.uniform(0.0, 1.35), rng.uniform(0.17, 0.36)
            x, z, turn = cx + math.cos(a) * d, cz + math.sin(a) * d, rng.uniform(0, math.tau)
            rim = [(x + math.cos(turn + t) * r, Y - 0.052 + 0.012 * (j % 2), z + math.sin(turn + t) * r) for j, t in enumerate(np.linspace(0.22, math.tau - 0.22, 11))]
            mid = (x, Y - 0.058, z)
            for a0, b0 in zip(rim, rim[1:]):
                p.polys("Lily", [[mid, b0, a0]], [[(0.5, 0.5), (0.9, 0.5), (0.9, 0.5)]], tone=rng.uniform(0.92, 1.08))
            if i % 4 == 0:
                for ring_r, count, lift in ((0.115, 8, 0.05), (0.07, 6, 0.09)):
                    for j in range(count):
                        t = turn + j * math.tau / count
                        c, s = math.cos(t), math.sin(t)
                        tip = (x + 0.1 + c * ring_r, Y - 0.05 + lift, z + 0.1 + s * ring_r)
                        side = 0.028
                        q = [(x + 0.1, Y - 0.045, z + 0.1), (x + 0.1 + c * ring_r * 0.6 - s * side, Y - 0.05 + lift * 0.7, z + 0.1 + s * ring_r * 0.6 + c * side), tip,
                             (x + 0.1 + c * ring_r * 0.6 + s * side, Y - 0.05 + lift * 0.7, z + 0.1 + s * ring_r * 0.6 - c * side)]
                        p.polys("Lily", [q, q[::-1]], [[(0.1, 0.9)] * 4] * 2, tone=1.0)
    return p, surface


_ground = court.ground


def ground():
    """v2's ground with furrows raked round the pond and the standing stones as well."""
    p = _ground()
    p.chunks["Moss2"] = p.chunks.pop("Moss")
    ring = [q for q in smooth_ring(1.10, 2)]
    court.rake_ring(p, ring, Y + 0.010, 0.6, 2)
    for x, z, rx, rz in ((-17.1, 39.1, 1.7, 1.2), (18.5, 39.0, 1.9, 1.2)):
        bed = court.blob(x, z, rx, rz, int(x * 3) % 97, 16)
        court.flat(p, "Moss2", bed, Y + 0.03, 0.95)
        court.rake_ring(p, bed, Y + 0.012, 0.6, 2)
    return p


def leaf(p, x, y, z, r, turn, hue, tone, tilt):
    """One fallen maple leaf: a seven-pointed star lying nearly flat."""
    pts = []
    for i in range(14):
        a = turn + i * math.tau / 14
        reach = r * ((1.0, 0.95, 0.8, 0.45, 0.8, 0.95, 1.0)[i // 2 % 7] if i % 2 == 0 else 0.42)
        c, s = math.cos(a) * reach, math.sin(a) * reach
        pts.append((x + c, y + 0.012 + abs(c) * tilt, z + s))
    p.polys("Leaf", [pts[::-1]], [[(hue, 0.5)] * 14], tone=tone)


def fallen_leaves():
    """Red and gold leaves under the maples, along the walls, on the steps, a few blown in through the great door."""
    p = Part(130)
    rng = np.random.default_rng(77)

    def drop(x, z, y):
        leaf(p, x, y, z, rng.uniform(0.075, 0.14), rng.uniform(0, math.tau), float(np.clip(rng.beta(1.3, 2.4), 0.02, 0.8)), rng.uniform(0.8, 1.12), rng.uniform(0.0, 0.35))

    for tx, tz in L.TREES:
        for _ in range(95):
            a, d = rng.uniform(0, math.tau), abs(rng.normal(0, 2.7)) + 0.6
            x, z = tx + math.cos(a) * d, tz + math.sin(a) * d
            if abs(x) < 29.8 and L.COURT[1] + 0.7 < z < L.COURT[2] - 0.2 and math.hypot((x + 19) / 7.4, (z - 52) / 6.4) > 1:
                drop(x, z, Y + 0.03)
    for _ in range(60):                                             # along the stone path
        x, z = rng.uniform(-10, 10), rng.uniform(40, 66)
        drop(x, z, Y + 0.015)
    for _ in range(26):                                             # afloat
        i = rng.integers(0, 24)
        x, z = L.pond_ring(rng.uniform(0.55, 0.93))[i]
        drop(x, z, Y - 0.066)
    for _ in range(26):                                             # porch and doorway
        drop(rng.uniform(-6.5, 6.5), rng.uniform(31.3, 34.6), 0.012)
    for _ in range(14):
        drop(rng.uniform(-5.0, 5.0), 30.6 - abs(rng.normal(0, 2.2)), 0.014)
    return p


def rope_and_streamers(p):
    """A straw rope with paper streamers under the porch beam: the hall is honoured ground."""
    n = 17
    sag = [(x, 4.02 - 0.42 * (1 - (x / 6.9) ** 2), 34.38) for x in np.linspace(-6.9, 6.9, n)]
    p.sweep("Rope", sag, [0.05 + 0.055 * (1 - (q[0] / 6.9) ** 2) for q in sag], 8, 1.0)
    for x in (-4.6, -1.55, 1.55, 4.6):
        y = 4.02 - 0.42 * (1 - (x / 6.9) ** 2) - 0.06
        for i in range(4):
            q = [(x + (0.06 if i % 2 else -0.06) + a, y - 0.17 * i - b, 34.40 + 0.012 * i) for a, b in ((-0.09, 0.19), (0.09, 0.19), (0.09, 0.0), (-0.09, 0.0))]
            p.sheet("Silk", q, tone=1.35, both=True)
    return p


def build():
    court.pond, court.ground = pond, ground
    out = court.build()
    rope_and_streamers(out["ART_Porch"])
    out["ART_Leaves_NoShadow"] = fallen_leaves()
    return out
