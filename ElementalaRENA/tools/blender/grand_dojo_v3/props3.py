"""Grand Dojo v3 props: carved guardians, garden lanterns, straw dummies, cloth that can wave, and the small things
that move (deer-scarer, wind chimes). Everything else is v2's, with the shade between its parts baked in."""

import math

import numpy as np

import kit3 as k  # first: it makes v2's modules importable
import layout as L
import props
from court import Y as CY
from court3 import leaf
from hall3 import crest, disc
from mesh import Part

MARKERS = {}
HOOKS = {}
_v2 = {name: getattr(props, name) for name in ("guardian", "gong", "brazier", "shrine", "drum", "lantern", "rack", "staff_rack", "sword_stand", "basin")}


def petals(p, mat, x, z, y, r, count, w, h, out, tone=1.0, turn=0.0):
    """A ring of lotus petals standing at radius r, leaning outwards by `out` over their height."""
    for i in range(count):
        a = (i + turn) * math.tau / count
        c, s = math.cos(a), math.sin(a)
        t = (-s, c)
        at = lambda u, v, lift: (x + c * (r + out * v + lift) + t[0] * u * w, y + v * h, z + s * (r + out * v + lift) + t[1] * u * w)
        rim = [(-0.42, 0), (-0.5, 0.45), (-0.3, 0.8), (0, 1.0), (0.3, 0.8), (0.5, 0.45), (0.42, 0)]
        mid = [(0, 0, 0.055), (0, 0.55, 0.075)]
        polys = []
        for j in range(len(rim) - 1):
            polys.append([at(*rim[j], 0.0), at(*rim[j + 1], 0.0), at(*mid[1 if 0 < j < 5 else 0])])
        polys += [[at(*rim[1], 0), at(*mid[0]), at(*mid[1])], [at(*rim[5], 0), at(*mid[1]), at(*mid[0])]]
        p.polys(mat, polys, tone=tone, centre=np.array([x, y + h * 0.4 - out, z]))


def guardian():
    """v2's warrior, carved further: laced armour plates, rope belt, sash, long sleeves of cloth, a snarling mask and a lotus plinth."""
    p = _v2["guardian"]()
    whole = p.chunks.pop("Granite")                                # figure in dark statue stone on a granite plinth
    for at, mat in ((lambda y: y < 1.40, "Granite"), (lambda y: y >= 1.40, "Statue")):
        p.chunks[mat] = [c for c in whole if at(float(np.mean(np.asarray(c[0])[:, 1])))]
    G = "Statue"
    base = 1.42
    for i in range(7):                                             # lacing on the skirt plates
        a = math.degrees((i - 3) * 0.52)
        for y, r, w, h in ((base + 1.18, 0.86, 0.44, 0.62), (base + 1.62, 0.74, 0.4, 0.52)):
            q = Part(9)
            for u in (-0.32, -0.11, 0.11, 0.32):
                x = u * w * 1.7 / 1.3
                n = 4
                for j in range(n):
                    y0, y1 = 0.07 + (h - 0.12) * j / n, 0.07 + (h - 0.12) * (j + 0.72) / n
                    z0, z1 = r - y0 * 0.26 + 0.055, r - y1 * 0.26 + 0.055
                    q.polys("Bronze", [[(x - 0.022, y0, z0 + 0.03), (x + 0.022, y0, z0 + 0.03), (x + 0.022, y1, z1 + 0.03), (x - 0.022, y1, z1 + 0.03)],
                                [(x - 0.022, y0, z0), (x - 0.022, y0, z0 + 0.03), (x - 0.022, y1, z1 + 0.03), (x - 0.022, y1, z1)],
                                [(x + 0.022, y0, z0 + 0.03), (x + 0.022, y0, z0), (x + 0.022, y1, z1), (x + 0.022, y1, z1 + 0.03)]], tone=1.18)
            q.box("Bronze", -w * 0.55, w * 0.55, 0.0, 0.05, r + 0.03, r + 0.09, 0.01, 1.12)
            p.add(q, (0, y, -0.08), a)
    for s in (-1, 1):
        for n in range(4):                                         # studs and lacing on the shoulder lames
            y, x = base + 3.5 - n * 0.24, s * (0.92 + 0.07 * n)
            for t in (-0.3, -0.1, 0.1, 0.3):
                p.box("Bronze", *sorted((x + s * 0.12, x + s * 0.165)), y - 0.2, y - 0.03, t - 0.025, t + 0.025, 0.0, 1.2)
            p.box("Bronze", *sorted((x + s * 0.11, x + s * 0.16)), y - 0.285, y - 0.235, -0.44 - 0.03 * n, 0.44 + 0.03 * n, 0.01, 1.15)
        # wide sleeve hanging from the forearm, in three folds
        for f, (z0, z1) in enumerate(((0.30, 0.44), (0.42, 0.58), (0.56, 0.72))):
            p.extrude(G, [(z0, base + 2.42), (z1, base + 2.40), (z1 + 0.05, base + 1.62 + 0.12 * f), (z0 + 0.02, base + 1.56 + 0.12 * f)], "x", s * (0.93 - 0.17 * f), s * (0.80 - 0.17 * f), 0.98 - 0.05 * f)
        # sash ends falling from the belt
        p.extrude(G, [(s * 0.20, base + 2.02), (s * 0.40, base + 2.02), (s * 0.52, base + 1.0), (s * 0.44, base + 0.55), (s * 0.30, base + 0.92)], "z", 0.72, 0.80, 1.1)
        # moustache, cheek guard and helmet wing
        h = base + 3.75
        p.extrude(G, [(s * 0.03, h + 0.09), (s * 0.20, h + 0.10), (s * 0.34, h - 0.02), (s * 0.18, h + 0.05), (s * 0.04, h + 0.045)], "z", 0.31, 0.40, 1.2)
        p.extrude(G, [(s * 0.27, h + 0.36), (s * 0.40, h + 0.34), (s * 0.36, h - 0.04), (s * 0.22, h - 0.12), (s * 0.24, h + 0.10)], "z", 0.18, 0.33, 1.06)
        p.extrude("Bronze", [(s * 0.44, h + 0.40), (s * 0.74, h + 0.56), (s * 0.78, h + 0.30), (s * 0.56, h + 0.14)], "z", 0.20, 0.29, 1.12)
        for t in (0.05, 0.12):                                     # fangs
            p.extrude(G, [(s * t - 0.022, h + 0.03), (s * t + 0.022, h + 0.03), (s * t, h - 0.03)], "z", 0.31, 0.36, 1.35)
        disc(p, "Gilt", (s * 0.145, h + 0.265, 0.322), [(0.0, 0.034), (0.012, 0.028), (0.018, 0.0)], 6, 1.1)
    h = base + 3.75
    for i in range(5):                                             # a beard in five locks
        x = (i - 2) * 0.085
        p.extrude(G, [(x - 0.05, h - 0.04), (x + 0.05, h - 0.04), (x * 1.15, h - 0.34 + 0.05 * abs(i - 2))], "z", 0.22, 0.31, 1.0 + 0.08 * (i % 2))
    for i in range(10):                                            # ridges of the helmet bowl
        a = i * math.tau / 10
        c, s = math.cos(a), math.sin(a)
        p.sweep("Bronze", [(c * 0.49, h + 0.46, s * 0.49), (c * 0.45, h + 0.63, s * 0.45), (c * 0.31, h + 0.81, s * 0.31), (c * 0.13, h + 0.91, s * 0.13)], 0.022, 4, 1.2)
    # rope belt with a knot
    ring = [(math.sin(t) * 0.70, base + 2.06 + 0.025 * math.sin(t * 9), math.cos(t) * 0.57) for t in np.linspace(0, math.tau, 25)]
    p.sweep("Bronze", ring, 0.07, 6, 1.12, caps=False)
    disc(p, "Gilt", (0, base + 2.05, 0.58), [(0.0, 0.17), (0.08, 0.15), (0.12, 0.0)], 8, 1.2)
    # long mantle behind
    n = 9
    for i in range(n):
        a0, a1 = [math.pi * (0.62 + 0.76 * t / n) for t in (i, i + 1)]
        q = []
        for a, y, r in ((a0, base + 0.25, 1.0), (a1, base + 0.25, 1.0), (a1, base + 3.45, 0.70), (a0, base + 3.45, 0.70)):
            q.append((math.sin(a) * r, y, math.cos(a) * r * 0.84 - (0.05 if (i % 2) else 0.0)))
        p.polys(G, [q, q[::-1]], tone=1.0 if i % 2 else 0.86)
    petals(p, "Granite", 0, 0, 1.38, 0.95, 12, 0.46, 0.24, 0.20, 1.1)
    p.box("Gilt", -0.62, 0.62, 0.68, 0.82, 1.09, 1.12, 0.01, 1.05)
    return k.shade(p, 0.55, 0.66, 28)


def stone_lantern():
    """Garden lantern, 2.6 m: lotus foot, banded shaft, a fire box with a lattice, and a roof whose six corners curl up."""
    p = Part(216)
    G = "Granite"
    six = lambda i: (i + 0.5) * math.tau / 6
    p.lathe(G, 0, 0, [(0, 0.55), (0.13, 0.55), (0.16, 0.51)], 6, 0.95)
    p.lathe(G, 0, 0, [(0.16, 0.42), (0.26, 0.36), (0.36, 0.23)], 12, 1.0)
    petals(p, G, 0, 0, 0.17, 0.47, 12, 0.24, 0.13, -0.10, 1.05)
    p.lathe(G, 0, 0, [(0.36, 0.175), (0.42, 0.20), (0.48, 0.165), (0.80, 0.15), (0.83, 0.195), (0.90, 0.195), (0.93, 0.15), (1.24, 0.165), (1.27, 0.21), (1.33, 0.21)], 12, 1.0)
    petals(p, G, 0, 0, 1.28, 0.22, 10, 0.20, 0.15, 0.17, 1.05)
    p.lathe(G, 0, 0, [(1.33, 0.22), (1.42, 0.43), (1.45, 0.46), (1.54, 0.46), (1.56, 0.42)], 6, 1.04)
    p.lathe("Glow", 0, 0, [(1.56, 0.235), (1.95, 0.235)], 6, 0.85, caps=False)
    for i in range(6):
        a, b = six(i), six(i + 1)
        p.beam(G, (math.cos(a) * 0.345, 1.56, math.sin(a) * 0.345), (math.cos(a) * 0.345, 1.95, math.sin(a) * 0.345), 0.085, 0.085, 0.012, 1.0)
        at = lambda t, y: (math.cos(a) * 0.33 * (1 - t) + math.cos(b) * 0.33 * t, y, math.sin(a) * 0.33 * (1 - t) + math.sin(b) * 0.33 * t)
        if i % 3:                                                  # lattice sides; the other two stay open to the light
            for t in (0.36, 0.64):
                p.beam(G, at(t, 1.56), at(t, 1.95), 0.035, 0.035, tone=1.0)
            for y in (1.68, 1.82):
                p.beam(G, at(0, y), at(1, y), 0.035, 0.035, tone=1.0)
        else:
            p.beam(G, at(0, 1.59), at(1, 1.59), 0.05, 0.06, tone=1.0), p.beam(G, at(0, 1.92), at(1, 1.92), 0.05, 0.06, tone=1.0)
    # roof: three rings of 12, corners reaching further out and turning up
    ring = lambda corner, middle, yc, ym: [((corner if i % 2 == 0 else middle) * math.cos(six(0) + i * math.tau / 12), yc if i % 2 == 0 else ym, (corner if i % 2 == 0 else middle) * math.sin(six(0) + i * math.tau / 12)) for i in range(12)]
    rings = [ring(0.33, 0.29, 1.95, 1.95), ring(0.70, 0.57, 2.02, 1.96), ring(0.80, 0.62, 2.12, 2.00), ring(0.78, 0.61, 2.17, 2.06), ring(0.44, 0.36, 2.17, 2.15), ring(0.17, 0.15, 2.32, 2.31)]
    for j, (a, b) in enumerate(zip(rings, rings[1:])):
        for i in range(12):
            m = (i + 1) % 12
            tri = ([a[i], a[m], b[i]], [a[m], b[m], b[i]]) if i % 2 == 0 else ([a[i], a[m], b[m]], [a[i], b[m], b[i]])
            p.polys(G, tri, tone=(0.9, 1.0, 1.12, 1.06, 1.08)[j], centre=np.array([0, 2.045, 0]))
    for i in range(6):
        a = six(i)
        c, s = math.cos(a), math.sin(a)
        curl = [(0.20, 2.31), (0.44, 2.19), (0.68, 2.16), (0.80, 2.19), (0.84, 2.25), (0.81, 2.30), (0.77, 2.27)]
        p.sweep(G, [(c * r, y, s * r) for r, y in curl], [0.03, 0.036, 0.045, 0.05, 0.042, 0.034, 0.022], 5, 1.15)
    p.lathe(G, 0, 0, [(2.31, 0.15), (2.36, 0.17), (2.39, 0.11), (2.44, 0.14), (2.52, 0.12), (2.58, 0.05), (2.62, 0.0)], 10, 1.1, caps=False)
    return k.shade(p, 0.4, 0.62, 24)


def dummy():
    """Straw training figure on a post: rope-bound body, an indigo chest guard, wooden arms, a tied straw head. 1.72 m."""
    p = Part(214)
    p.lathe("Timber", 0, 0, [(0, 0.42), (0.07, 0.43), (0.11, 0.36), (0.14, 0.2)], 8, 0.95)
    for i in range(4):
        a = (i + 0.5) * math.tau / 4
        p.beam("Timber", (math.cos(a) * 0.36, 0.09, math.sin(a) * 0.36), (math.cos(a) * 0.09, 0.5, math.sin(a) * 0.09), 0.07, 0.09, 0.012)
    p.lathe("Timber", 0, 0, [(0.12, 0.10), (0.62, 0.10)], 8, 1.0)
    p.lathe("Straw", 0, 0, [(0.44, 0.20), (0.50, 0.235), (0.60, 0.195), (0.80, 0.225), (1.14, 0.265), (1.25, 0.25), (1.32, 0.13), (1.37, 0.075)], 12, 1.0)
    for i in range(14):                                            # the skirt of loose ends
        a = i * math.tau / 14
        c, s = math.cos(a), math.sin(a)
        p.beam("Straw", (c * 0.19, 0.58, s * 0.19), (c * 0.255, 0.38 + 0.03 * (i % 3), s * 0.255), 0.07, 0.025, tone=0.9 + 0.08 * (i % 3))
    for y, r in ((0.62, 0.20), (0.66, 0.205), (1.24, 0.245), (1.28, 0.235)):
        p.lathe("Rope", 0, 0, [(y - 0.022, r), (y - 0.01, r + 0.03), (y + 0.01, r + 0.03), (y + 0.022, r)], 12, caps=False)
    # chest guard: seven lacquered slats round the front, edged in cloth
    for i in range(9):
        a = (i - 4) * 0.27
        q = Part(9).extrude("Cloth", [(-0.043, 0.74), (0.043, 0.74), (0.047, 1.16), (-0.047, 1.16)], "z", 0.245, 0.285, 1.05 if i % 2 else 0.9)
        p.add(q, (0, 0, 0), math.degrees(a))
        for y in (0.73, 1.15):
            p.add(Part(9).box("Lacquer", -0.05, 0.05, y - 0.02, y + 0.03, 0.24, 0.30, 0.008, 1.0), (0, 0, 0), math.degrees(a))
    disc(p, "Gilt", (0, 0.98, 0.284), [(0.0, 0.075), (0.012, 0.06), (0.018, 0.0)], 4, 1.0)
    # head
    p.lathe("Straw", 0, 0, [(1.34, 0.075), (1.385, 0.14), (1.47, 0.172), (1.56, 0.158), (1.62, 0.09), (1.64, 0.045), (1.665, 0.07), (1.72, 0.03)], 10, 1.05)
    p.lathe("Rope", 0, 0, [(1.625, 0.06), (1.64, 0.075), (1.655, 0.06)], 10, caps=False)
    p.lathe("Lacquer", 0, 0, [(1.475, 0.17), (1.48, 0.18), (1.525, 0.178), (1.53, 0.16)], 10, 1.05, caps=False)
    for y, a in ((1.20, 0.35), (1.13, -0.35), (0.56, 0.0)):
        c, s = math.sin(a), math.cos(a)
        p.sweep("Timber", [(c * 0.1, y, s * 0.1), (c * 0.40, y + 0.01, s * 0.40), (c * 0.66, y + 0.02, s * 0.66)], [0.05, 0.045, 0.035], 8, 1.1)
        p.lathe("Rope", c * 0.60, s * 0.60, [(y - 0.045, 0.0), (y - 0.04, 0.05), (y + 0.075, 0.05), (y + 0.08, 0.0)], 6)
    return k.shade(p, 0.3, 0.55, 20)


def banner(mat, h=4.4):
    """v2's hanging cloth with enough rows to wave, a silk header, a weighted lower rod and gold tassels."""
    p = Part(208)
    w, cols, rows = h / 4, 8, 11
    edge = lambda u: -h + 0.05
    for j in range(rows):
        v0, v1 = j / rows, (j + 1) / rows
        for i in range(cols):
            u0, u1 = i / cols, (i + 1) / cols
            q, uv = [], []
            for u, v in ((u0, v0), (u1, v0), (u1, v1), (u0, v1)):
                q.append((-w + 2 * w * u, edge(u) * (1 - v) - 0.05 * v, 0.045 * math.sin(u * math.tau * 2)))
                uv.append((u, v))
            fold = 1.0 + 0.10 * math.cos((u0 + u1) / 2 * math.tau * 2)
            p.sheet(mat, q, uv, fold, both=True)
    p.sweep("Timber", [(-w - 0.22, 0, 0), (0, 0, 0), (w + 0.22, 0, 0)], 0.055, 8, 1.0)
    p.box("Gilt", -w, w, -0.13, -0.05, -0.062, 0.062, 0.0, 0.95)
    y = -h + 0.03
    p.sweep("Timber", [(-w - 0.08, y, 0), (0, y, 0), (w + 0.08, y, 0)], 0.045, 8, 0.9)
    for s in (-1, 1):
        for a, b in ((0, w + 0.26), (y, w + 0.11)):
            p.lathe("Gilt", s * b, 0, [(a - 0.09, 0.0), (a - 0.05, 0.075), (a + 0.05, 0.075), (a + 0.09, 0.0)], 8)
        p.sweep("Rope", [(s * w * 0.8, 0.03, 0), (0, 0.55, -0.2)], 0.018, 5)
        x = s * (w + 0.11)
        p.sweep("Gilt", [(x, y - 0.08, 0), (x, y - 0.17, 0), (x, y - 0.42, 0)], [0.018, 0.05, 0.062], 6, 0.95)
    return p


def lantern(size=1.0, sides=6):
    return k.shade(_v2["lantern"](size, sides), 0.4 * size, 0.4, 14)


def chime():
    """A small bronze wind bell with its paper slip; hangs from the origin."""
    p = Part(240)
    p.sweep("Rope", [(0, 0, 0), (0, -0.16, 0)], 0.008, 4)
    p.lathe("Gilt", 0, 0, [(-0.32, 0.11), (-0.30, 0.10), (-0.22, 0.085), (-0.17, 0.05), (-0.15, 0.0)], 10, 0.9, caps=False)
    p.lathe("Gilt", 0, 0, [(-0.30, 0.095), (-0.18, 0.045)], 10, 0.5, caps=False)
    p.sweep("Rope", [(0, -0.2, 0), (0, -0.42, 0)], 0.006, 4)
    p.sheet("Paper", [(-0.055, -0.78, 0), (0.055, -0.78, 0), (0.055, -0.42, 0), (-0.055, -0.42, 0)], [(0, 0), (0.2, 0), (0.2, 0.5), (0, 0.5)], both=True)
    return p


SHISHI = (-16.2, CY + 0.72, 45.55)         # the pivot of the bamboo that tips; it empties into the pond (+z)


def shishi():
    """(standing frame with its feed pipe and stone, the tipping bamboo about the origin). The bamboo pours towards +z."""
    f, arm = Part(241), Part(242)
    x, y, z = SHISHI
    for s in (-1, 1):
        f.sweep("Bamboo", [(x + s * 0.17, CY - 0.05, z), (x + s * 0.17, y + 0.02, z), (x + s * 0.17, y + 0.26, z)], 0.036, 7, 0.95)
    f.sweep("Timber", [(x - 0.24, y, z), (x + 0.24, y, z)], 0.018, 6, 0.8)
    f.sweep("Bamboo", [(x, CY - 0.05, z - 0.95), (x, y + 0.45, z - 0.95), (x, y + 0.62, z - 0.95)], 0.05, 8, 1.0)
    f.sweep("Bamboo", [(x, y + 0.50, z - 1.05), (x, y + 0.47, z - 0.4), (x, y + 0.42, z + 0.26)], [0.036, 0.034, 0.032], 7, 1.1)
    f.lathe("Rope", x, z - 0.95, [(y + 0.40, 0.055), (y + 0.42, 0.07), (y + 0.54, 0.07), (y + 0.56, 0.055)], 8, caps=False)
    f.lathe("Granite", x, z - 0.62, [(CY - 0.05, 0.30), (CY + 0.24, 0.27), (CY + 0.33, 0.18), (CY + 0.35, 0.0)], 7, 1.0, caps=False)
    arm.sweep("Bamboo", [(0, -0.02, -0.72), (0, 0, 0), (0, 0.01, 0.46)], [0.062, 0.058, 0.054], 8, 1.05)
    arm.polys("Bamboo", [[(math.cos(t) * 0.05, 0.01 + math.sin(t) * 0.05, 0.462 - 0.02 * math.sin(t)) for t in np.arange(8) * math.tau / 8]], tone=0.35, centre=np.array([0, 0, 0]))
    return f, arm


def incense():
    """Bronze bowl on three feet with sand and three sticks; the smoke rises from MARKER FX_Incense."""
    p = Part(243)
    p.lathe("Bronze", 0, 0, [(0.05, 0.0), (0.06, 0.16), (0.14, 0.23), (0.24, 0.22), (0.27, 0.26), (0.30, 0.26), (0.30, 0.21), (0.25, 0.19)], 12, 1.05, caps=False)
    p.lathe("Straw", 0, 0, [(0.25, 0.19), (0.26, 0.0)], 12, 1.1, caps=False)
    for i in range(3):
        a = i * math.tau / 3
        p.sweep("Bronze", [(math.cos(a) * 0.14, 0.09, math.sin(a) * 0.14), (math.cos(a) * 0.17, 0.0, math.sin(a) * 0.17)], [0.045, 0.03], 6)
        p.sweep("Lacquer", [(math.cos(a) * 0.05, 0.25, math.sin(a) * 0.05), (math.cos(a) * 0.06, 0.52, math.sin(a) * 0.06)], 0.009, 4)
        p.lathe("Glow", math.cos(a) * 0.06, math.sin(a) * 0.06, [(0.52, 0.0), (0.53, 0.014), (0.55, 0.0)], 5)
    for s in (-1, 1):
        p.box("Gilt", s * 0.24 - 0.03, s * 0.24 + 0.03, 0.24, 0.40, -0.05, 0.05, 0.01)
    return k.shade(p, 0.2, 0.5, 14)


def offering_vase(seed):
    """Pine and a red branch in a slender bronze vase."""
    p = Part(seed)
    rng = np.random.default_rng(seed)
    p.lathe("Bronze", 0, 0, [(0, 0.15), (0.04, 0.15), (0.08, 0.09), (0.26, 0.17), (0.42, 0.13), (0.52, 0.07), (0.60, 0.11)], 10, 1.0, caps=False)
    for i in range(6):
        a, lean = rng.uniform(0, math.tau), rng.uniform(0.18, 0.5)
        tip = (math.cos(a) * lean, 0.6 + rng.uniform(0.45, 0.95), math.sin(a) * lean * 0.6)
        p.sweep("Timber", [(0, 0.5, 0), (tip[0] * 0.35, 0.6 + (tip[1] - 0.6) * 0.6, tip[2] * 0.35), tip], [0.016, 0.012, 0.005], 4, 0.9)
        for _ in range(12):
            t = rng.uniform(0.55, 1.05)
            at = np.array([tip[0] * t, 0.6 + (tip[1] - 0.6) * t, tip[2] * t]) + rng.uniform(-0.07, 0.07, 3)
            r = rng.normal(0, 1, 3)
            r /= np.linalg.norm(r)
            u = np.cross(r, rng.normal(0, 1, 3))
            u /= np.linalg.norm(u)
            s = rng.uniform(0.05, 0.09)
            hue = 0.14 if i % 3 == 0 else 0.96
            q = [at - r * s, at + u * s * 0.4, at + r * s, at - u * s * 0.4]
            p.polys("Leaf", [q, q[::-1]], [[(hue, 0.5)] * 4] * 2, tone=rng.uniform(0.75, 1.1))
    return p


def build():
    MARKERS.clear(), HOOKS.clear()
    shaded = lambda name, *a: (lambda *args: k.shade(_v2[name](*args), *a))
    props.guardian, props.stone_lantern, props.dummy, props.banner, props.lantern = guardian, stone_lantern, dummy, banner, lantern
    props.gong, props.brazier, props.shrine, props.drum = shaded("gong", 0.6, 0.45), shaded("brazier", 0.4, 0.55), shaded("shrine", 0.9, 0.45, 14), shaded("drum", 0.5, 0.45)
    props.rack, props.staff_rack, props.sword_stand, props.basin = shaded("rack", 0.35, 0.4, 14), shaded("staff_rack", 0.3, 0.4, 14), shaded("sword_stand", 0.3, 0.4, 14), shaded("basin", 0.4, 0.5)
    out = props.build()
    MARKERS.update(props.MARKERS)
    y, z = L.DAIS[3], -L.HALL + 0.24
    kami = out["ART_KamizaProps"]
    kami.add(incense(), (0, y + 1.08, z + 1.05))
    MARKERS["FX_Incense"] = (0, y + 1.62, z + 1.05)
    for s in (-1, 1):
        kami.add(offering_vase(250 + s), (s * 1.9, y + 1.08, z + 0.95))
        MARKERS["LIGHT_Kamiza_%d" % (s + 2)] = (s * 7.6, 8.4, -21.8)
    # what swings, and from where
    lamps = [(s * 12.0, 14.9, q, 1.7) for s in (-1, 1) for q in (-9.0, 9.0)]
    lamps += [(s * 25.5, 3.99, q, 0.75) for s in (-1, 1) for q in (-18.0, -6.0, 6.0, 18.0)]
    lamps += [(s * a, b, c, 0.8) for s in (-1, 1) for a, b, c in ((6.5, 3.99, 25.5), (4.6, 4.51, 34.9))] + [(s * 36.0, 6.26, q, 1.0) for s in (-1, 1) for q in (-12.0, 0.0, 12.0)]
    bells = [(-2.4, 4.62, 36.2), (2.4, 4.62, 36.2)]
    for i, at in enumerate(bells):
        out["ART_Lamps_NoShadow"].add(chime(), at, 25 * i)
        MARKERS["FX_Chime_%d" % (i + 1)] = at
        lamps.append((at[0], at[1], at[2], 0.3))
    HOOKS["ART_Lamps_NoShadow"] = [(a, b, c, r, 0.08 + 0.83 * ((i * 0.381) % 1.0)) for i, (a, b, c, r) in enumerate(lamps)]
    HOOKS["ART_Banners"] = [(s * (L.NAVE - 0.78), 9.2, q, 1.5, 0.08 + 0.83 * (((q + 40) * 0.137 + s * 0.21) % 1.0)) for s in (-1, 1) for q in (-15.0, -3.0, 3.0, 15.0)]
    frame, arm = shishi()
    out["ART_GardenStone"].add(k.shade(frame, 0.3, 0.45, 14))
    out["MOVE_Shishi"] = arm
    out["LIFE_Leaf"] = Part(260)
    leaf(out["LIFE_Leaf"], 0, 0, 0, 0.11, 0.0, 0.3, 1.0, 0.35)
    MARKERS["FX_Shishi"] = SHISHI
    return out
