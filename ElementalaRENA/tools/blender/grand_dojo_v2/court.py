"""Outside the Grand Dojo's hall: porch, stone axis, raked gravel, koi pond, practice deck, verandas, gate, overlook."""

import math

import numpy as np

import layout as L
from hall import nose, ridge, shoji, tiled
from mesh import Part

Y = L.COURT_Y
CX, Z0, Z1 = L.COURT


def flat(p, mat, points, y, tone=1.0, uv=None):
    """Horizontal polygon through (x, z) points, facing up."""
    q = [(x, y, z) for x, z in points]
    area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(points, points[1:] + points[:1]))
    return p.sheet(mat, q if area < 0 else q[::-1], uv if area < 0 or uv is None else uv[::-1], tone)


def rect(x0, x1, z0, z1):
    return [(x0, z0), (x1, z0), (x1, z1), (x0, z1)]


def blob(cx, cz, rx, rz, seed, n=20):
    """Organic closed outline for a moss bed."""
    rng = np.random.default_rng(seed)
    a, b = rng.uniform(0, math.tau, 2)
    return [(cx + math.cos(t) * rx * (1 + 0.12 * math.sin(3 * t + a) + 0.07 * math.sin(5 * t + b)),
             cz + math.sin(t) * rz * (1 + 0.12 * math.sin(3 * t + a) + 0.07 * math.sin(5 * t + b))) for t in np.arange(n) * math.tau / n]


BEDS = [blob(x, z, 3.5, 2.9, i) for i, (x, z) in enumerate(L.TREES)]


def rake_ring(p, outline, y, width=0.6, count=3):
    """Furrows raked round a bed: narrow strips following its outline."""
    c = np.mean(outline, 0)
    for k in range(count):
        a = [c + (np.array(q) - c) * (1 + (0.05 + k * width) / np.linalg.norm(np.array(q) - c)) for q in outline]
        b = [c + (np.array(q) - c) * (1 + (0.05 + (k + 1) * width) / np.linalg.norm(np.array(q) - c)) for q in outline]
        run = 0.0
        for i in range(len(a)):
            j = (i + 1) % len(a)
            step = float(np.linalg.norm(a[j] - a[i]))
            q = [a[i], a[j], b[j], b[i]]
            uv = [(k * 0.2, run / 3), (k * 0.2, (run + step) / 3), (k * 0.2 + 0.2, (run + step) / 3), (k * 0.2 + 0.2, run / 3)]
            pts = [(float(v[0]), y, float(v[1])) for v in q]
            n = np.cross(np.subtract(pts[1], pts[0]), np.subtract(pts[3], pts[0]))[1]
            p.sheet("Gravel", pts if n > 0 else pts[::-1], uv if n > 0 else uv[::-1])
            run += step


def ground():
    p = Part(101)
    px0, px1, pz0, pz1, deep = L.POND
    for r in (rect(-CX, px0, Z0, Z1), rect(px1, -L.AXIS, Z0, Z1), rect(px0, px1, Z0, pz0), rect(px0, px1, pz1, Z1), rect(L.AXIS, CX, Z0, Z1)):
        flat(p, "Gravel", r, Y)
    ring, frame = L.pond_ring(1.0), L.pond_frame()
    for i in range(24):
        j = (i + 1) % 24
        flat(p, "Gravel", [frame[i], frame[j], ring[j], ring[i]], Y)
    # the stone axis: paving between raised kerbs, from the steps to the gate
    flat(p, "Paving", rect(-L.AXIS, L.AXIS, L.PODIUM[1], Z1 + 1), Y + 0.012)
    for s in (-1, 1):
        p.box("Stone", *sorted((s * L.AXIS, s * (L.AXIS + 0.34))), Y - 0.2, Y + 0.05, 39.8, Z1, 0.03, 1.05)
        flat(p, "Paving", rect(*sorted((s * L.AXIS, s * 11.4)), 39.9, 43.4), Y + 0.012)              # apron with the two braziers
    for k, bed in enumerate(BEDS):
        flat(p, "Moss", bed, Y + 0.03, 0.95)
        rake_ring(p, bed, Y + 0.012)
    # stepping stones to the pond and to the deck
    rng = np.random.default_rng(4)
    for x0, x1, z in ((-6.6, -11.6, 52.0), (6.8, 11.6, 52.0)):
        for i in range(5):
            x = x0 + (x1 - x0) * (i + 0.5) / 5
            p.lathe("Granite", x, z + 0.25 * (-1) ** i, [(Y - 0.02, 0.48), (Y + 0.05, 0.46), (Y + 0.065, 0.42)], 7, turn=rng.random(), tone=1.1)
    return p


def pond():
    p = Part(102)
    deep = L.POND[4]
    a, b = L.pond_ring(1.0), L.pond_ring(0.82)
    for i in range(24):
        j = (i + 1) % 24
        q = [(a[i][0], Y, a[i][1]), (a[j][0], Y, a[j][1]), (b[j][0], Y - deep, b[j][1]), (b[i][0], Y - deep, b[i][1])]
        p.polys("Moss", [q], tone=0.62, centre=np.array([-19.0, Y - 30, 52.0]))
    flat(p, "Moss", b, Y - deep, 0.6)
    water = L.pond_ring(0.985)
    surface = Part(103)
    flat(surface, "Water", water, Y - 0.07)
    return p, surface


def deck():
    p = Part(104)
    x0, x1, z0, z1 = L.DECK
    p.box("Deck", x0 + 0.3, x1 - 0.3, Y - 0.1, Y + 0.03, z0 + 0.3, z1 - 0.3, skip="-y-x+x-z+z", grain=2, tone=1.08)
    for r in ((x0, x0 + 0.3, z0, z1), (x1 - 0.3, x1, z0, z1), (x0 + 0.3, x1 - 0.3, z0, z0 + 0.3), (x0 + 0.3, x1 - 0.3, z1 - 0.3, z1)):
        p.box("Timber", r[0], r[1], Y - 0.1, Y + 0.05, r[2], r[3], 0.02)
    for x, z in L.POSTS:                                           # striking posts wrapped in rope
        p.lathe("Timber", x, z, [(Y, 0.2), (Y + 0.12, 0.2), (Y + 0.14, 0.13), (Y + 1.78, 0.12), (Y + 1.86, 0.08)], 8)
        for k in range(7):
            p.lathe("Rope", x, z, [(Y + 1.05 + k * 0.075, 0.125), (Y + 1.075 + k * 0.075, 0.165), (Y + 1.1 + k * 0.075, 0.165), (Y + 1.12 + k * 0.075, 0.125)], 8, caps=False)
    return p


def steps(p, half, z_top, z_foot, y_top, y_foot, count):
    """Stone stair going down towards +z between cheek walls."""
    for i in range(count):
        y = y_top - (y_top - y_foot) * (i + 0.5) / count
        a = z_top + (z_foot - z_top) * i / count
        p.box("Paving", -half, half, y_foot - 0.1, y, a - 0.02, a + (z_foot - z_top) / count + 0.03, 0.03, 1.0 + 0.02 * (i % 2), skip="-y")
    for s in (-1, 1):
        x = sorted((s * half, s * (half + 0.6)))
        p.extrude("Stone", [(z_top, y_foot), (z_foot + 0.5, y_foot), (z_foot + 0.5, y_foot + 0.45), (z_foot + 0.1, y_foot + 0.5), (z_top, y_top + 0.12)], "x", *x)
        p.box("Granite", x[0] - 0.06, x[1] + 0.06, y_foot, y_foot + 0.62, z_foot + 0.2, z_foot + 0.9, 0.05)


def porch():
    """The genkan: stone podium, two pairs of posts and a curved karahafu roof over the great door."""
    p = Part(105)
    w, z1 = L.PODIUM
    top = 0.0
    p.box("Stone", -w, w, Y, top - 0.16, 31.0, z1, tone=1.0, skip="-y")
    p.box("Granite", -w - 0.08, w + 0.08, top - 0.16, top, 31.0, z1 + 0.08, 0.04, 1.08, skip="-y")
    flat(p, "Paving", rect(-w + 0.4, w - 0.4, 31.0, z1 - 0.3), top + 0.006, 1.04)
    steps(p, L.COURT_STAIR[0], L.COURT_STAIR[1], L.COURT_STAIR[2], 0.0, Y, 8)
    for s in (-1, 1):
        for z, r in ((34.0, 0.3), (31.35, 0.24)):
            x = s * 7.5
            p.box("Stone", x - 0.46, x + 0.46, 0, 0.22, z - 0.46, z + 0.46, 0.05)
            p.box("Lacquer", x - r, x + r, 0.22, 4.7, z - r, z + r, 0.06, 1.0)
            p.box("Bronze", x - r - 0.02, x + r + 0.02, 0.22, 0.7, z - r - 0.02, z + r + 0.02, 0.06)
            p.box("Bronze", x - r - 0.02, x + r + 0.02, 3.9, 4.05, z - r - 0.02, z + r + 0.02, 0.05)
        p.box("Timber", s * 7.5 - 0.18, s * 7.5 + 0.18, 4.2, 4.7, 31.0, 36.0, 0.03)
        nose(p, "Timber", (s * 7.7, 4.45, 34.0), "x", 0.46, 0.32, s * 1.0)
    p.extrude("Timber", [(-7.4, 4.15), (-5.6, 4.32), (5.6, 4.32), (7.4, 4.15), (7.4, 4.72), (5.6, 4.86), (-5.6, 4.86), (-7.4, 4.72)], "z", 33.8, 34.2, grain=0, tone=1.0)
    p.extrude("Timber", [(-1.5, 4.86), (-1.1, 5.2), (-0.45, 5.4), (-0.3, 5.75), (0.3, 5.75), (0.45, 5.4), (1.1, 5.2), (1.5, 4.86), (0.6, 4.86), (0.3, 5.05), (-0.3, 5.05), (-0.6, 4.86)], "z", 33.86, 34.14, grain=0)
    # the cusped roof, as a front profile pushed back to the wall
    half = [(0.0, 7.45), (1.2, 7.36), (2.4, 7.0), (3.6, 6.42), (4.8, 5.92), (6.2, 5.55), (7.6, 5.4), (8.8, 5.46), (9.4, 5.62)]
    line = [(-x, y) for x, y in half[:0:-1]] + half
    line = [np.array(q) for q in line]
    a, b = 31.0, 36.6
    for q, r in zip(line, line[1:]):
        p.sheet("Roof", [(q[0], q[1], b), (r[0], r[1], b), (r[0], r[1], a), (q[0], q[1], a)],
                [(b / 3.2, q[0] / 3.2), (b / 3.2, r[0] / 3.2), (a / 3.2, r[0] / 3.2), (a / 3.2, q[0] / 3.2)])
        p.sheet("Ceiling", [(q[0], q[1] - 0.42, a), (r[0], r[1] - 0.42, a), (r[0], r[1] - 0.42, b), (q[0], q[1] - 0.42, b)], tone=0.95)
        for z, d, mat, y0, y1 in ((b, 0.16, "Timber", 0.02, 0.56), (b + 0.1, 0.1, "Lacquer", 0.1, 0.42)):
            p.polys(mat, [[(q[0], q[1] - y1, z + d), (r[0], r[1] - y1, z + d), (r[0], r[1] - y0, z + d), (q[0], q[1] - y0, z + d)]], tone=1.0)
            p.polys(mat, [[(q[0], q[1] - y1, z), (r[0], r[1] - y1, z), (r[0], r[1] - y1, z + d), (q[0], q[1] - y1, z + d)]], tone=1.0)
            p.polys(mat, [[(q[0], q[1] - y0, z + d), (r[0], r[1] - y0, z + d), (r[0], r[1] - y0, z), (q[0], q[1] - y0, z)]], tone=1.0)
        p.sheet("Bronze", [(q[0], q[1] - 0.6, b + 0.21), (r[0], r[1] - 0.6, b + 0.21), (r[0], r[1] - 0.5, b + 0.21), (q[0], q[1] - 0.5, b + 0.21)])
    for i in range(11):
        z = a + 0.45 + i * 0.52
        p.sweep("Roof", [(x, y + 0.05, z) for x, y in line], 0.105, 6, 1.12)
    p.sweep("Roof", [(0, 7.62, a), (0, 7.62, (a + b) / 2), (0, 7.62, b + 0.3)], 0.24, 8, 1.15)
    for s in (-1, 1):
        for x in (line[0][0], line[-1][0]):
            p.box("Timber", x - 0.05, x + 0.05, 5.2, 5.62, a, b, tone=1.0)
    for i in range(8):                                             # curved ribs under it
        z = a + 0.4 + i * 0.78
        for q, r in zip(line, line[1:]):
            p.beam("Timber", (q[0], q[1] - 0.5, z), (r[0], r[1] - 0.5, z), 0.12, 0.16, tone=1.0)
    p.extrude("Timber", [(0, 5.95), (0.5, 6.25), (1.0, 6.2), (1.5, 6.45), (1.1, 6.75), (0.5, 6.95), (0, 7.0), (-0.5, 6.95), (-1.1, 6.75), (-1.5, 6.45), (-1.0, 6.2), (-0.5, 6.25)], "z", b + 0.2, b + 0.34, tone=1.1)
    p.lathe("Bronze", 0, 0, [(0, 0.0), (0.0, 0.3), (0.06, 0.26), (0.08, 0.0)], 16)
    pts, uv, tone, counts = p.chunks["Bronze"][-1]
    p.chunks["Bronze"][-1] = (np.stack([pts[:, 0], 6.55 - pts[:, 2], b + 0.34 + pts[:, 1]], 1), uv, tone, counts)
    # the hall's stone foot left and right of the podium
    for s in (-1, 1):
        x = sorted((s * w, s * 33.0))
        p.box("Stone", *x, Y, -0.2, 31.0, 31.5, skip="-y", tone=1.0)
        p.box("Granite", *x, -0.2, 0.0, 31.0, 31.6, 0.03, 1.08, skip="-y")
    return p


def veranda():
    """The east wing in place: a raised walk with posts, paper screens behind and its own tiled roof."""
    p = Part(106)
    y = Y + 0.55
    z0, z1 = 34.2, Z1 - 0.4
    p.box("Stone", 30.5, 36.0, Y, Y + 0.3, z0, z1, 0.03, skip="-y")
    p.box("Timber", 30.35, 30.55, Y + 0.3, y, z0, z1, 0.02), p.box("Deck", 30.4, 35.2, y - 0.06, y, z0, z1, grain=2, skip="-y")
    count = 8
    step = (z1 - z0) / count
    for i in range(count + 1):
        z = z0 + i * step
        p.box("Granite", 30.6, 31.1, Y, Y + 0.34, z - 0.25, z + 0.25, 0.04)
        p.box("Timber", 30.74, 30.98, Y + 0.34, 2.5, z - 0.12, z + 0.12, 0.03)
        p.beam("Timber", (30.0, 2.28, z), (35.2, 3.35, z), 0.16, 0.24, 0.02)
        p.box("Timber", 35.0, 35.3, y, 3.2, z - 0.15, z + 0.15, 0.02)
        if i < count:
            p.box("Timber", 35.16, 35.3, y, y + 2.42, z, z + step, skip="-y+y-z+z", tone=0.8)
            for k in range(3):
                p.add(shoji(step / 3 - 0.1, 2.3, 3, 5, 0.5), (35.12, y, z + (k + 0.5) * step / 3), -90)
            p.box("Plaster", 35.1, 35.3, y + 2.42, 3.4, z, z + step, tone=1.0), p.box("Timber", 35.0, 35.3, y + 2.3, y + 2.44, z, z + step, 0.02)
            for k in range(6):
                p.beam("Timber", (29.7, 2.3, z + (k + 0.5) * step / 6), (35.2, 3.44, z + (k + 0.5) * step / 6), 0.08, 0.1, tone=1.0)
    p.box("Timber", 30.72, 31.0, 2.32, 2.6, z0 - 0.4, z1 + 0.3, 0.03)
    roof = [(0.0, 4.05), (3.0, 3.35), (5.6, 2.82), (6.7, 2.66), (7.0, 2.68)]
    tiled(p, roof, "x", -1, lambda d: z0 - 0.8, lambda d: z1 + 0.6, base=36.4)
    tiled(p, roof[:3], "x", 1, lambda d: z0 - 0.8, lambda d: z1 + 0.6, base=36.4, under=False)
    ridge(p, (36.4, 4.05, z0 - 0.9), (36.4, 4.05, z1 + 0.7), 0.44, 0.6)
    for z, k in ((z0 - 0.7, -1), (z1 + 0.5, 1)):                   # closed gable ends
        p.polys("Plaster", [[(30.8, 2.6, z), (36.4, 3.9, z), (41.0, 2.6, z), (41.0, Y, z), (35.2, Y, z), (35.2, 2.6, z)]], tone=1.0, centre=np.array([35, 2, z - k]))
    return p


def wall_and_gate():
    p = Part(107)
    z = Z1 + 0.5
    cap = [(0.0, 0.62), (0.5, 0.34), (0.95, 0.16), (1.05, 0.17)]
    for s in (-1, 1):
        x0, x1 = L.GATE + 1.2, 37.0
        x = sorted((s * x0, s * x1))
        p.box("Stone", *x, Y - 0.6, Y + 0.7, z - 0.55, z + 0.55, 0.03, skip="-y")
        p.box("Plaster", *x, Y + 0.7, Y + 2.7, z - 0.4, z + 0.4, tone=1.0, skip="-y")
        p.box("Timber", *x, Y + 2.6, Y + 2.78, z - 0.5, z + 0.5, 0.02)
        for i in range(7):
            q = s * (x0 + 1.6 + i * 4.6)
            p.box("Timber", q - 0.14, q + 0.14, Y + 0.7, Y + 2.65, z - 0.47, z + 0.47, 0.02)
        for side in (-1, 1):
            tiled(p, [(d, h + Y + 2.72) for d, h in cap], "z", side, lambda d, x=x: x[0], lambda d, x=x: x[1], base=z, pitch=0.42, roll=0.085, under=False)
        ridge(p, (x[0], Y + 3.32, z), (x[1], Y + 3.32, z), 0.34, 0.4, ends=False)
    # the gate: main posts on the wall line, smaller ones behind, a deep tiled roof
    for s in (-1, 1):
        x = s * (L.GATE + 0.6)
        for q, r in ((z, 0.42), (z + 2.0, 0.26), (z - 2.0, 0.26)):
            p.box("Stone", x - r - 0.2, x + r + 0.2, Y, Y + 0.26, q - r - 0.2, q + r + 0.2, 0.05)
            p.box("Lacquer", x - r, x + r, Y + 0.26, Y + 5.0, q - r, q + r, 0.06, 1.0)
            p.box("Bronze", x - r - 0.02, x + r + 0.02, Y + 0.26, Y + 0.8, q - r - 0.02, q + r + 0.02, 0.05)
        p.box("Timber", x - 0.16, x + 0.16, Y + 4.3, Y + 4.7, z - 2.8, z + 2.8, 0.03)
        p.box("Timber", x - 0.12, x + 0.12, Y + 1.6, Y + 1.86, z - 2.0, z + 2.0, 0.02)
        leaf = Part(108)                                           # door leaves folded open against the side
        leaf.box("Timber", 0, 3.6, 0.1, 4.0, -0.07, 0.07, 0.02)
        for k in range(5):
            leaf.box("Deck", 0.12 + k * 0.69, 0.12 + k * 0.69 + 0.62, 0.3, 3.8, -0.1, 0.1, 0.015, grain=1)
        for h in (0.7, 2.0, 3.3):
            leaf.box("Bronze", 0.02, 3.58, h - 0.08, h + 0.08, -0.12, 0.12, 0.02)
        p.add(leaf, (s * (L.GATE - 0.02), Y, z - 0.35), 82 if s > 0 else 98)
    w = L.GATE + 2.4
    p.box("Timber", -w, w, Y + 4.55, Y + 5.15, z - 0.26, z + 0.26, 0.05, 1.0)
    p.box("Timber", -w + 0.5, w - 0.5, Y + 3.95, Y + 4.25, z - 0.18, z + 0.18, 0.03, 1.0)
    for x in (-3.0, -1.0, 1.0, 3.0):
        p.box("Timber", x - 0.14, x + 0.14, Y + 4.25, Y + 4.55, z - 0.16, z + 0.16, 0.02)
    p.box("Timber", -w, w, Y + 6.75, Y + 7.1, z - 0.16, z + 0.16, 0.03)
    for x in (-L.GATE - 0.6, 0.0, L.GATE + 0.6):
        p.box("Timber", x - 0.18, x + 0.18, Y + 5.1, Y + 6.8, z - 0.18, z + 0.18, 0.03)
    roof = [(0.0, Y + 7.45), (1.3, Y + 6.55), (2.6, Y + 5.75), (3.6, Y + 5.28), (4.0, Y + 5.26)]
    for side in (-1, 1):
        tiled(p, roof, "z", side, lambda d: -w - 0.7, lambda d: w + 0.7, base=z)
        for i in range(27):
            x = -w - 0.4 + i * (2 * w + 0.8) / 26
            for a, b in zip(roof[:-1], roof[1:-1]):
                p.beam("Timber", (x, a[1] - 0.32, z + side * a[0]), (x, b[1] - 0.32, z + side * b[0]), 0.09, 0.12, tone=1.0)
        for s in (-1, 1):
            for a, b in zip(roof[:-1], roof[1:]):
                p.beam("Timber", (s * (w + 0.7), a[1] - 0.3, z + side * a[0]), (s * (w + 0.7), b[1] - 0.3, z + side * b[0]), 0.1, 0.42, 0.02, 1.0)
    ridge(p, (-w - 0.8, Y + 7.45, z), (w + 0.8, Y + 7.45, z), 0.56, 0.8)
    # name board under the ridge, both faces
    for side in (-1, 1):
        q = z + side * 0.3
        p.box("Timber", -1.35, 1.35, Y + 5.3, Y + 6.5, *sorted((z + side * 0.2, q)), 0.03)
        c = [(-1.2, Y + 5.42, q + side * 0.012), (1.2, Y + 5.42, q + side * 0.012), (1.2, Y + 6.38, q + side * 0.012), (-1.2, Y + 6.38, q + side * 0.012)]
        p.sheet("Lacquer", c if side > 0 else c[::-1], tone=0.9)
        disc = [(0.36 * math.cos(t), Y + 5.9 + 0.36 * math.sin(t), q + side * 0.03) for t in np.arange(20) * math.tau / 20]
        p.polys("Bronze", [disc], tone=1.2, centre=np.array([0, Y + 5.9, z]))
    return p


def overlook():
    p = Part(109)
    g, (a, b) = L.GATE, L.PATH
    tw, z0, z1 = L.TERRACE
    flat(p, "Paving", rect(-g, g, a, b), Y + 0.01), flat(p, "Paving", rect(-tw, tw, z0, z1), Y + 0.01)

    def parapet(x0, x1, za, zb):
        long_x = abs(x1 - x0) > abs(zb - za)
        p.box("Stone", x0, x1, Y - 5.0, Y + 0.62, za, zb, tone=0.95, skip="-y")
        p.box("Granite", x0 - 0.06, x1 + 0.06, Y + 0.62, Y + 0.8, za - 0.06, zb + 0.06, 0.04, 1.08)
        n = max(1, round((abs(x1 - x0) if long_x else abs(zb - za)) / 4.6))
        for i in range(n + 1):
            x, z = (x0 + (x1 - x0) * i / n, (za + zb) / 2) if long_x else ((x0 + x1) / 2, za + (zb - za) * i / n)
            p.box("Granite", x - 0.32, x + 0.32, Y, Y + 1.05, z - 0.32, z + 0.32, 0.05)
            p.lathe("Granite", x, z, [(Y + 1.05, 0.26), (Y + 1.14, 0.3), (Y + 1.3, 0.22), (Y + 1.4, 0.0)], 8, caps=False)

    for s in (-1, 1):
        parapet(*sorted((s * (g + 0.02), s * (g + 0.4))), a + 1.0, b - 0.4)
        parapet(*sorted((s * (tw + 0.02), s * (tw + 0.4))), z0, z1)
        parapet(*sorted((s * (g + 0.4), s * (tw + 0.4))), z0 - 0.4, z0 - 0.02)
    parapet(-tw - 0.4, tw + 0.4, z1 + 0.02, z1 + 0.4)
    return p


def build():
    bed, water = pond()
    east = veranda()
    return {"ART_Ground_NoShadow": ground(), "ART_Pond_NoShadow": bed, "ART_Water_NoShadow": water, "ART_Deck": deck(), "ART_Porch": porch(),
            "ART_WingEast": east, "ART_WingWest": Part(110).add(east, (0, 0, 34.2 + L.COURT[2] - 0.4), 180), "ART_Gate": wall_and_gate(), "ART_Overlook": overlook()}
