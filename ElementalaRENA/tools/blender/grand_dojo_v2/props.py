"""Grand Dojo v2 props: shrine, guardians, gong, braziers, lanterns, banners, drums, racks, dummies, stone lanterns."""

import math

import numpy as np

import layout as L
from court import Y as CY
from mesh import Part

MARKERS = {}                              # empties exported with the art: LIGHT_* (lamps), PUT_* (plants, see garden.py)


def upright(p, mat):
    """Turn the last lathe of `mat` (made about y at the origin) to face +z: discs, bosses, drum heads."""
    pts, uv, tone, counts = p.chunks[mat][-1]
    p.chunks[mat][-1] = (np.stack([pts[:, 0], -pts[:, 2], pts[:, 1]], 1), uv, tone, counts)


def disc(p, mat, at, profile, sides=20, tone=1.0):
    """Turned solid about the z axis: `profile` = (z, radius) from back to front."""
    q = Part(3).lathe(mat, 0, 0, profile, sides, tone, caps=False)
    for i in range(len(q.chunks[mat])):
        pts, uv, t, counts = q.chunks[mat][i]
        q.chunks[mat][i] = (np.stack([pts[:, 0], -pts[:, 2], pts[:, 1]], 1), uv, t, counts)
    return p.add(q, at)


# ------------------------------------------------------------------ kamiza

def shrine():
    """The honoured wall: a lacquered frame with its own small roof, the grand banner, and an altar below."""
    p = Part(201)
    y, z = L.DAIS[3], -L.HALL + 0.24
    for s in (-1, 1):
        x = s * 4.6
        p.box("Stone", x - 0.55, x + 0.55, y, y + 0.3, z, z + 1.5, 0.05)
        p.lathe("Lacquer", x, z + 0.8, [(y + 0.3, 0.34), (13.0, 0.3)], 12, 1.0, caps=False)
        for a, b, r in ((y + 0.3, y + 0.95, 0.37), (4.9, 5.05, 0.37), (12.5, 12.7, 0.35)):
            p.lathe("Bronze", x, z + 0.8, [(a, r - 0.03), (a + 0.03, r), (b - 0.03, r), (b, r - 0.03)], 12, caps=False)
        p.box("Timber", x - 0.18, x + 0.18, 12.2, 12.7, z, z + 2.2, 0.03)
    p.box("Lacquer", -5.6, 5.6, 12.75, 13.3, z + 0.5, z + 1.1, 0.05, 1.0)
    p.box("Lacquer", -4.6, 4.6, 11.7, 12.05, z + 0.62, z + 0.98, 0.03, 1.0)
    for x in (-3.0, -1.0, 1.0, 3.0):
        p.box("Bronze", x - 0.16, x + 0.16, 12.05, 12.75, z + 0.68, z + 0.92, 0.04)
    p.box("Deck", -4.3, 4.3, 1.0, 11.7, z - 0.02, z + 0.06, skip="-z-x+x-y+y", grain=1, tone=0.62)      # dark boarded back
    # grand banner on its rod
    b0, b1, zb = 4.35, 11.3, z + 0.34
    w = (b1 - b0) / 4
    folds = 10
    for i in range(folds):
        u0, u1 = i / folds, (i + 1) / folds
        x0, x1 = -w + 2 * w * u0, -w + 2 * w * u1
        d0, d1 = zb + 0.05 * math.sin(u0 * math.tau * 2.5), zb + 0.05 * math.sin(u1 * math.tau * 2.5)
        p.sheet("BannerGrand", [(x0, b0, d0), (x1, b0, d1), (x1, b1, d1), (x0, b1, d0)], [(u0, 0), (u1, 0), (u1, 1), (u0, 1)])
    p.sweep("Bronze", [(-w - 0.35, b1 + 0.05, zb), (0, b1 + 0.05, zb), (w + 0.35, b1 + 0.05, zb)], 0.08, 8)
    p.sweep("Bronze", [(-w - 0.05, b0, zb), (0, b0, zb), (w + 0.05, b0, zb)], 0.07, 8)
    for s in (-1, 1):
        p.lathe("Bronze", s * (w + 0.4), zb, [(b1 - 0.1, 0.0), (b1 - 0.04, 0.12), (b1 + 0.14, 0.12), (b1 + 0.2, 0.0)], 8)
        p.sweep("Rope", [(s * w * 0.7, b1 + 0.1, zb), (s * w * 0.7, 11.9, z + 0.8)], 0.03, 5)
    # rope with paper streamers across the frame
    sag = [(x, 4.55 - 0.0 + 0.5 * (x / 4.4) ** 2 - 0.42, z + 1.2) for x in np.linspace(-4.4, 4.4, 13)]
    p.sweep("Rope", sag, [0.07 + 0.06 * (1 - (q[0] / 4.4) ** 2) for q in sag], 8)
    # altar, incense bowl and candle stands
    p.box("Lacquer", -3.6, 3.6, y + 0.12, y + 0.95, z + 0.45, z + 1.45, 0.04, 0.95)
    p.box("Timber", -3.75, 3.75, y, y + 0.12, z + 0.35, z + 1.55, 0.03), p.box("Timber", -3.9, 3.9, y + 0.95, y + 1.08, z + 0.35, z + 1.6, 0.03)
    for x in (-2.4, 0.0, 2.4):
        p.box("Bronze", x - 1.0, x + 1.0, y + 0.3, y + 0.36, z + 1.44, z + 1.48), p.box("Bronze", x - 1.0, x + 1.0, y + 0.74, y + 0.8, z + 1.44, z + 1.48)
    for s in (-1, 1):
        p.lathe("Bronze", s * 2.9, z + 1.0, [(y + 1.08, 0.2), (y + 1.14, 0.2), (y + 1.2, 0.05), (y + 1.62, 0.05), (y + 1.68, 0.18), (y + 1.72, 0.18)], 8)
        p.lathe("Paper", s * 2.9, z + 1.0, [(y + 1.72, 0.08), (y + 2.1, 0.07)], 8)
        p.lathe("Glow", s * 2.9, z + 1.0, [(y + 2.1, 0.03), (y + 2.17, 0.055), (y + 2.34, 0.0)], 6)
        MARKERS["LIGHT_Candle_%d" % (s + 2)] = (s * 2.9, y + 2.6, z + 1.4)
    return p


def guardian():
    """A kneeless stone warrior leaning on a grounded greatsword: helmet, mask, layered armour, pleated robe. Front +z, 6.9 m."""
    p = Part(202)
    G = "Granite"
    p.box(G, -1.22, 1.22, 0, 0.35, -1.22, 1.22, 0.07, 0.92)
    p.box(G, -1.05, 1.05, 0.35, 1.15, -1.05, 1.05, 0.05, 1.0), p.box(G, -1.18, 1.18, 1.15, 1.42, -1.18, 1.18, 0.06, 1.06)
    for x0, x1, zf in ((-0.85, 0.85, 1.05),):
        p.box("Bronze", x0, x1, 0.55, 0.95, zf - 0.02, zf + 0.05, 0.03)
    base = 1.42

    def ring(y, rx, rz, z=0.0, pleat=0.0, n=16):
        return [(math.sin(i * math.tau / n) * rx * (1 + pleat * (-1) ** i), y, z + math.cos(i * math.tau / n) * rz * (1 + pleat * (-1) ** i)) for i in range(n)]

    def skin(rings, tone=1.0):
        for a, b in zip(rings, rings[1:]):
            n = len(a)
            mid = (np.mean(a, 0) + np.mean(b, 0)) / 2
            p.polys(G, [[a[i], a[(i + 1) % n], b[(i + 1) % n]] for i in range(n)] + [[a[i], b[(i + 1) % n], b[i]] for i in range(n)], tone=tone, centre=mid)
        p.polys(G, [rings[-1]], tone=tone, centre=np.mean(rings[-2], 0)), p.polys(G, [rings[0]], tone=tone, centre=np.mean(rings[1], 0))

    skin([ring(base, 0.98, 0.78, 0, 0.055), ring(base + 0.5, 0.92, 0.72, 0, 0.05), ring(base + 1.3, 0.76, 0.6, 0, 0.035), ring(base + 1.95, 0.62, 0.5)], 0.94)     # robe
    for s in (-1, 1):                                              # boots under the hem
        p.box(G, s * 0.42 - 0.24, s * 0.42 + 0.24, base, base + 0.26, 0.4, 1.02, 0.07, 1.02)
    for i in range(7):                                             # skirt plates of the armour, two tiers
        a = (i - 3) * 0.52
        for y, r, w, h, t in ((base + 1.18, 0.86, 0.44, 0.62, 1.02), (base + 1.62, 0.74, 0.4, 0.52, 1.1)):
            q = Part(9).extrude(G, [(-w / 2 * 1.12, 0), (w / 2 * 1.12, 0), (w / 2 * 0.86, h), (-w / 2 * 0.86, h)], "z", -0.05, 0.06, t)
            for chunk in range(len(q.chunks[G])):
                pts, uv, tone, c = q.chunks[G][chunk]
                pts = pts.copy()
                pts[:, 2] += r - pts[:, 1] * 0.26
                pts[:, 2] *= 1.0
                q.chunks[G][chunk] = (pts, uv, tone, c)
            p.add(q, (0, y, -0.08), math.degrees(a))
    skin([ring(base + 1.9, 0.64, 0.5), ring(base + 2.1, 0.66, 0.52), ring(base + 2.16, 0.6, 0.47)], 0.85)                                                              # belt
    skin([ring(base + 2.1, 0.58, 0.45), ring(base + 2.75, 0.78, 0.56), ring(base + 3.3, 0.88, 0.58), ring(base + 3.62, 0.66, 0.46), ring(base + 3.75, 0.3, 0.28)])    # chest
    p.extrude(G, [(-0.5, base + 2.35), (0.5, base + 2.35), (0.62, base + 3.15), (0.4, base + 3.4), (-0.4, base + 3.4), (-0.62, base + 3.15)], "z", 0.42, 0.66, 1.08)  # breastplate
    p.extrude(G, [(0, base + 2.6), (0.22, base + 2.88), (0, base + 3.16), (-0.22, base + 2.88)], "z", 0.64, 0.73, 1.2)
    for s in (-1, 1):
        for k in range(4):                                         # shoulder guards: overlapping lames
            y = base + 3.5 - k * 0.24
            x = s * (0.92 + 0.07 * k)
            p.extrude(G, [(-0.44 - 0.03 * k, y - 0.27), (0.44 + 0.03 * k, y - 0.27), (0.4 + 0.02 * k, y + 0.03), (-0.4 - 0.02 * k, y + 0.03)], "x", x, x + s * 0.13, 1.1 - 0.05 * k)
        p.beam(G, (s * 0.74, base + 3.55, 0), (s * 1.06, base + 3.5, 0), 0.8, 0.14, 0.04, 1.1)
        elbow, hand = (s * 0.98, base + 2.35, 0.34), (s * 0.12, base + 2.28, 0.98)
        p.sweep(G, [(s * 0.88, base + 3.3, 0.02), elbow], [0.25, 0.2], 8, 0.96)
        p.sweep(G, [elbow, hand], [0.23, 0.15], 8, 1.05)
        p.sweep(G, [(s * 0.72, base + 2.32, 0.53), (s * 0.34, base + 2.3, 0.82)], [0.27, 0.21], 8, 1.12)      # forearm guard
        p.box(G, s * 0.13 - 0.13, s * 0.13 + 0.13, base + 2.12 + 0.12 * (s > 0), base + 2.42 + 0.12 * (s > 0), 0.82, 1.12, 0.06, 1.0)
    # greatsword, point down on the plinth
    p.extrude(G, [(0, base + 0.02), (0.16, base + 0.3), (0.19, base + 1.92), (-0.19, base + 1.92), (-0.16, base + 0.3)], "z", 0.92, 1.02, 1.16)
    p.box(G, -0.03, 0.03, base + 0.4, base + 1.9, 0.9, 1.04, 0.0, 1.0)
    p.box(G, -0.42, 0.42, base + 1.9, base + 2.04, 0.86, 1.08, 0.04, 1.1), p.box(G, -0.07, 0.07, base + 2.04, base + 2.86, 0.9, 1.04, 0.02, 0.85), p.lathe(G, 0, 0.97, [(base + 2.86, 0.06), (base + 2.92, 0.13), (base + 3.04, 0.1), (base + 3.1, 0.0)], 8)
    # head: mask, helmet bowl with ridge, flared neck guard, horned crest
    h = base + 3.75
    p.lathe(G, 0, 0, [(h - 0.1, 0.24), (h + 0.12, 0.24)], 8, 0.9)
    p.extrude(G, [(-0.27, h + 0.42), (-0.3, h + 0.16), (-0.16, h - 0.04), (0, h - 0.1), (0.16, h - 0.04), (0.3, h + 0.16), (0.27, h + 0.42)], "z", -0.2, 0.3, 1.02)
    p.extrude(G, [(0, h + 0.3), (0.075, h + 0.1), (-0.075, h + 0.1)], "z", 0.28, 0.42, 1.12)
    p.extrude(G, [(-0.17, h + 0.03), (0.17, h + 0.03), (0.11, h - 0.02), (-0.11, h - 0.02)], "z", 0.29, 0.33, 0.6)
    for s in (-1, 1):
        p.extrude(G, [(s * 0.05, h + 0.25), (s * 0.22, h + 0.33), (s * 0.23, h + 0.27), (s * 0.07, h + 0.2)], "z", 0.29, 0.325, 0.5)      # eyes
        p.extrude(G, [(s * 0.03, h + 0.31), (s * 0.26, h + 0.43), (s * 0.27, h + 0.36), (s * 0.05, h + 0.25)], "z", 0.29, 0.38, 1.12)     # brows
    for k, (r0, r1, y0, y1) in enumerate(((0.44, 0.66, 0.42, 0.24), (0.52, 0.74, 0.28, 0.06), (0.58, 0.80, 0.12, -0.12))):
        n = 12
        for i in range(n):
            a0, a1 = [math.pi / 2 + 0.55 + (math.tau - math.pi - 1.1 + math.pi) * t / n for t in (i, i + 1)]
            q = [(math.cos(a) * r, h + y, -math.sin(a) * -r) for a, r, y in ((a0, r0, y0), (a1, r0, y0), (a1, r1, y1), (a0, r1, y1))]
            p.polys(G, [q, q[::-1]], tone=1.08 - 0.06 * k)
    p.lathe(G, 0, 0, [(h + 0.36, 0.5), (h + 0.44, 0.5), (h + 0.62, 0.45), (h + 0.8, 0.31), (h + 0.9, 0.12), (h + 0.98, 0.1), (h + 1.0, 0.0)], 12, 1.1)
    p.extrude(G, [(-0.44, h + 0.4), (0.44, h + 0.4), (0.34, h + 0.52), (-0.34, h + 0.52)], "z", 0.34, 0.6, 1.0)
    for s in (-1, 1):
        horn = [(s * 0.08, h + 0.58, 0.5), (s * 0.34, h + 0.78, 0.52), (s * 0.5, h + 1.12, 0.48), (s * 0.44, h + 1.46, 0.42)]
        p.sweep("Bronze", horn, [0.085, 0.08, 0.055, 0.01], 6, squash=0.5)
    disc(p, "Bronze", (0, h + 0.64, 0.46), [(0, 0.15), (0.06, 0.15), (0.09, 0.0)], 12)
    return p


def gong():
    """3.4 m wide lacquer stand, 3.7 m high, bronze gong of 1.1 m radius. Front +z."""
    p = Part(203)
    for s in (-1, 1):
        x = s * 1.42
        p.box("Timber", x - 0.17, x + 0.17, 0, 0.2, -0.75, 0.75, 0.05)
        p.box("Lacquer", x - 0.13, x + 0.13, 0.2, 3.35, -0.13, 0.13, 0.03, 1.0)
        for t in (-1, 1):
            p.extrude("Lacquer", [(t * 0.12, 0.2), (t * 0.6, 0.2), (t * 0.5, 0.42), (t * 0.12, 0.95)], "x", x - 0.06, x + 0.06, 0.95)
        p.box("Bronze", x - 0.15, x + 0.15, 0.2, 0.45, -0.15, 0.15, 0.03), p.box("Bronze", x - 0.15, x + 0.15, 2.75, 2.85, -0.15, 0.15, 0.02)
    p.box("Lacquer", -1.42, 1.42, 0.42, 0.62, -0.08, 0.08, 0.02), p.box("Lacquer", -1.55, 1.55, 2.85, 3.02, -0.09, 0.09, 0.02)
    p.extrude("Lacquer", [(-1.7, 3.42), (-1.2, 3.3), (1.2, 3.3), (1.7, 3.42), (1.72, 3.7), (1.2, 3.54), (-1.2, 3.54), (-1.72, 3.7)], "z", -0.15, 0.15, 1.05, grain=0)
    disc(p, "Bronze", (0, 1.72, 0), [(-0.1, 0.96), (-0.1, 1.08), (0.04, 1.1), (0.1, 1.04), (0.07, 0.9), (0.08, 0.42), (0.12, 0.34), (0.19, 0.2), (0.21, 0.0)], 28, 1.12)
    disc(p, "Bronze", (0, 1.72, 0), [(-0.12, 0.0), (-0.1, 0.96)], 28, 0.8)
    for r in (0.62, 0.78):
        n = 28
        for i in range(n):
            a, b = i * math.tau / n, (i + 1) * math.tau / n
            q = [(math.cos(t) * k, 1.72 + math.sin(t) * k, 0.083) for t, k in ((a, r), (b, r), (b, r + 0.035), (a, r + 0.035))]
            p.polys("Bronze", [q], tone=0.72, centre=np.array([0, 1.72, -5]))
    for s in (-1, 1):
        p.sweep("Rope", [(s * 0.55, 2.62, 0), (s * 0.62, 2.9, 0)], 0.035, 6)
    # the mallet on its hook
    p.sweep("Timber", [(1.66, 0.7, 0.2), (1.66, 2.2, 0.2)], 0.035, 6)
    p.sweep("Cloth", [(1.66, 0.55, 0.2), (1.66, 0.95, 0.2)], 0.12, 8)
    return p


def brazier():
    """Bronze bowl on three bowed legs over a stone foot; the rim is at 1.2 m where the flames start."""
    p = Part(204)
    p.lathe("Granite", 0, 0, [(0, 0.66), (0.14, 0.66), (0.18, 0.6), (0.3, 0.6), (0.34, 0.52)], 8, 1.0)
    for i in range(4):
        a = (i + 0.5) * math.tau / 4
        c, s = math.cos(a), math.sin(a)
        p.sweep("Iron", [(c * 0.46, 0.33, s * 0.46), (c * 0.34, 0.52, s * 0.34), (c * 0.36, 0.72, s * 0.36), (c * 0.52, 0.9, s * 0.52)], [0.07, 0.05, 0.05, 0.06], 6)
        p.lathe("Bronze", c * 0.64, s * 0.64, [(0.98, 0.0), (1.02, 0.07), (1.08, 0.07), (1.12, 0.0)], 6)
    p.lathe("Bronze", 0, 0, [(0.66, 0.0), (0.68, 0.24), (0.8, 0.46), (0.98, 0.6), (1.1, 0.62), (1.12, 0.68), (1.2, 0.68), (1.2, 0.58), (1.1, 0.52), (1.06, 0.0)], 12, 1.0, caps=False)
    p.lathe("Glow", 0, 0, [(1.07, 0.5), (1.12, 0.36), (1.15, 0.0)], 9, 0.9, caps=False)
    return p


# ------------------------------------------------------------------ lamps and cloth

def lantern(size=1.0, sides=6):
    """Hanging lamp: tiled hat, timber cage round a lit paper body, tassel. Hangs from the origin downwards."""
    p = Part(205)
    p.lathe("Iron", 0, 0, [(-0.12, 0.05), (0.0, 0.05)], 6)
    p.lathe("Roof", 0, 0, [(-0.52, 0.0), (-0.5, 0.92), (-0.44, 0.9), (-0.3, 0.5), (-0.14, 0.2), (-0.08, 0.16), (-0.08, 0.0)], sides, 1.1, caps=False)
    p.lathe("Timber", 0, 0, [(-0.62, 0.62), (-0.5, 0.66)], sides, 1.0)
    p.lathe("Glow", 0, 0, [(-1.42, 0.42), (-0.62, 0.56)], sides, 1.0, caps=False)
    p.lathe("Timber", 0, 0, [(-1.56, 0.3), (-1.52, 0.5), (-1.42, 0.52)], sides, 1.0)
    k = 1 / math.cos(math.pi / sides)
    for i in range(sides):
        a0, a1 = (i + 0.5) * math.tau / sides, (i + 1.5) * math.tau / sides
        at = lambda a, r, y: (math.cos(a) * r * k, y, math.sin(a) * r * k)
        p.beam("Timber", at(a0, 0.44, -1.44), at(a0, 0.58, -0.6), 0.06, 0.06, tone=1.0)
        for t in (0.33, 0.67):
            r = 0.43 + 0.14 * t
            p.beam("Timber", at(a0, r, -1.42 + 0.8 * t), at(a1, r, -1.42 + 0.8 * t), 0.03, 0.035, tone=1.0)
        p.lathe("Bronze", *at(a0, 0.9, 0)[::2], [(-0.5, 0.0), (-0.47, 0.05), (-0.4, 0.04), (-0.38, 0.0)], 5)
    p.sweep("Cloth", [(0, -1.55, 0), (0, -1.75, 0), (0, -2.15, 0)], [0.03, 0.07, 0.09], 6)
    return Part(206).add(p, scale=size)


def wall_lamp():
    """Small paper lamp on a bracket, for the pillars; the bracket starts at the origin and reaches out along +z."""
    p = Part(207)
    p.box("Iron", -0.09, 0.09, -0.25, 0.25, 0, 0.04, 0.01), p.sweep("Iron", [(0, 0.1, 0.02), (0, 0.26, 0.2), (0, 0.24, 0.42)], 0.028, 6)
    p.lathe("Roof", 0, 0.42, [(0.0, 0.0), (0.0, 0.3), (0.05, 0.28), (0.17, 0.1), (0.2, 0.0)], 4, 1.1, caps=False)
    p.lathe("Glow", 0, 0.42, [(-0.5, 0.15), (0.0, 0.19)], 4, 1.0, caps=False)
    p.lathe("Timber", 0, 0.42, [(-0.58, 0.1), (-0.54, 0.2), (-0.5, 0.2)], 4, 1.0)
    for a in range(4):
        t = (a + 0.5) * math.tau / 4
        p.beam("Timber", (math.cos(t) * 0.22, -0.52, 0.42 + math.sin(t) * 0.22), (math.cos(t) * 0.275, 0.01, 0.42 + math.sin(t) * 0.275), 0.035, 0.035, tone=1.0)
    return p


def banner(mat, h=4.4):
    """Hanging cloth with its rod, top at the origin, front +z."""
    p = Part(208)
    w = h / 4
    n = 8
    for i in range(n):
        u0, u1 = i / n, (i + 1) / n
        d0, d1 = (0.045 * math.sin(u * math.tau * 2) for u in (u0, u1))
        cut = lambda u: -h - 0.32 * (1 - abs(u * 2 - 1)) + 0.32
        q = [(-w + 2 * w * u0, cut(u0) - 0.05, d0), (-w + 2 * w * u1, cut(u1) - 0.05, d1), (-w + 2 * w * u1, -0.05, d1), (-w + 2 * w * u0, -0.05, d0)]
        p.sheet(mat, q, [(u0, 0), (u1, 0), (u1, 1), (u0, 1)], both=True)
    p.sweep("Timber", [(-w - 0.22, 0, 0), (0, 0, 0), (w + 0.22, 0, 0)], 0.055, 8, 1.0)
    for s in (-1, 1):
        p.lathe("Bronze", s * (w + 0.26), 0, [(-0.09, 0.0), (-0.05, 0.08), (0.05, 0.08), (0.09, 0.0)], 8)
        p.sweep("Rope", [(s * w * 0.8, 0.03, 0), (0, 0.55, -0.2)], 0.018, 5)
    return p


def scroll(mat):
    p = Part(209)
    p.sheet(mat, [(-0.42, -2.0, 0.02), (0.42, -2.0, 0.02), (0.42, 0, 0.02), (-0.42, 0, 0.02)], [(0, 0), (1, 0), (1, 1), (0, 1)])
    for y in (0.0, -2.0):
        p.sweep("Timber", [(-0.5, y, 0.03), (0, y, 0.03), (0.5, y, 0.03)], 0.035, 6)
    return p


# ------------------------------------------------------------------ furniture and training gear

def drum():
    """Taiko on a stand, 2.6 m; the head faces +z."""
    p = Part(210)
    disc(p, "Lacquer", (0, 1.55, 0), [(-0.8, 0.78), (-0.4, 0.94), (0.0, 0.99), (0.4, 0.94), (0.8, 0.78)], 20, 1.0)
    for s in (-1, 1):
        disc(p, "Paper", (0, 1.55, 0), [(0.8, 0.78), (0.82, 0.0)] if s > 0 else [(-0.82, 0.0), (-0.8, 0.78)], 20, 0.82)
        disc(p, "Iron", (0, 1.55, 0), [(s * 0.8 - 0.05, 0.79), (s * 0.8 - 0.05, 0.835), (s * 0.8 + 0.03, 0.8), (s * 0.8 + 0.03, 0.72)], 20, 1.2)
    for i in range(3):                                             # sign on the head
        a = i * math.tau / 3 + math.pi / 2
        q = [(math.cos(a + t) * r * 0.52, 1.55 + math.sin(a + t) * r * 0.52, 0.835) for t, r in ((0.0, 0.18), (0.55, 0.6), (0.9, 1.0), (1.5, 0.95), (1.05, 0.55))]
        p.polys("Iron", [q], tone=0.9, centre=np.array([0, 1.55, -9]))
    for s in (-1, 1):
        p.box("Timber", s * 0.86 - 0.09, s * 0.86 + 0.09, 0, 1.75, -0.12, 0.12, 0.02), p.box("Timber", s * 0.86 - 0.12, s * 0.86 + 0.12, 0, 0.16, -0.75, 0.75, 0.03)
        p.beam("Timber", (s * 0.86, 0.12, 0.6), (s * 0.86, 0.95, 0.1), 0.1, 0.12, 0.015), p.beam("Timber", (s * 0.86, 0.12, -0.6), (s * 0.86, 0.95, -0.1), 0.1, 0.12, 0.015)
    p.box("Timber", -0.86, 0.86, 0.32, 0.46, -0.08, 0.08, 0.015)
    return p


def staff_rack():
    """Wall rack with three long weapons lying across it; back on z 0, front +z, 2.6 m wide."""
    p = Part(211)
    for s in (-1, 1):
        p.box("Timber", s * 0.8 - 0.07, s * 0.8 + 0.07, 1.3, 2.75, 0, 0.07, 0.015)
        for y in (1.5, 1.95, 2.4):
            p.extrude("Timber", [(0.05, y - 0.12), (0.26, y - 0.06), (0.26, y + 0.07), (0.2, y + 0.07), (0.2, y - 0.01), (0.05, y - 0.01)], "x", s * 0.8 - 0.045, s * 0.8 + 0.045, 1.0)
    for y, mat in ((1.53, "Timber"), (1.98, "Lacquer"), (2.43, "Timber")):
        p.sweep(mat, [(-1.35, y, 0.15), (0, y, 0.15), (1.2, y, 0.15)], 0.03, 8, 1.15)
    p.extrude("Granite", [(1.2, 2.4), (1.75, 2.42), (2.0, 2.52), (1.72, 2.48), (1.2, 2.46)], "z", 0.135, 0.165, 1.35)
    p.lathe("Bronze", 1.2, 0.15, [(2.36, 0.0), (2.38, 0.07), (2.48, 0.07), (2.5, 0.0)], 8)
    return p


def sword_stand():
    p = Part(212)
    p.box("Lacquer", -0.7, 0.7, 0, 0.1, -0.22, 0.22, 0.02)
    for s in (-1, 1):
        p.extrude("Lacquer", [(-0.1, 0.1), (0.1, 0.1), (0.06, 0.62), (0.12, 0.66), (0.04, 0.7), (-0.04, 0.7), (-0.06, 0.4)], "x", s * 0.45 - 0.03, s * 0.45 + 0.03, 1.0)
    for y in (0.42, 0.68):
        pts = [(x, y + 0.05 - 0.05 * (x / 0.75) ** 2 * -1, 0.05) for x in np.linspace(-0.78, 0.5, 6)]
        p.sweep("Iron", pts, 0.028, 6), p.sweep("Cloth", [(0.53, pts[-1][1] + 0.005, 0.05), (0.86, pts[-1][1] + 0.05, 0.05)], 0.03, 6)
        p.box("Bronze", 0.49, 0.53, pts[-1][1] - 0.06, pts[-1][1] + 0.07, -0.01, 0.11, 0.01)
    return p


def cushion():
    return Part(213).box("Cloth", -0.36, 0.36, 0.012, 0.1, -0.36, 0.36, 0.035, 1.0)


def dummy():
    """Wooden man: post with arms, a rope-bound body and a padded head."""
    p = Part(214)
    p.lathe("Timber", 0, 0, [(0, 0.42), (0.1, 0.42), (0.14, 0.34), (0.2, 0.17)], 8)
    p.lathe("Timber", 0, 0, [(0.2, 0.17), (1.38, 0.17), (1.42, 0.13)], 10, 1.05)
    for k in range(8):
        p.lathe("Rope", 0, 0, [(0.72 + k * 0.06, 0.17), (0.735 + k * 0.06, 0.205), (0.755 + k * 0.06, 0.205), (0.775 + k * 0.06, 0.17)], 10, caps=False)
    p.lathe("Cloth", 0, 0, [(1.4, 0.1), (1.46, 0.17), (1.6, 0.18), (1.7, 0.1), (1.72, 0.0)], 10)
    for y, a in ((1.26, 0.35), (1.2, -0.35), (0.62, 0.0)):
        p.sweep("Timber", [(math.sin(a) * 0.1, y, math.cos(a) * 0.1), (math.sin(a) * 0.66, y + 0.02, math.cos(a) * 0.66)], [0.055, 0.04], 8, 1.1)
    return p


def rack(broken=False):
    """Free-standing weapon rack, 3 x 2 x 0.8 m (GB_Break_Rack), front +z, centred on the origin."""
    p = Part(215)
    if broken:
        rng = np.random.default_rng(8)
        for i in range(11):
            a, x, z = rng.uniform(0, math.pi), rng.uniform(-1.2, 1.2), rng.uniform(-0.6, 0.7)
            n, y = rng.uniform(0.35, 0.8), rng.uniform(0.06, 0.2)
            p.beam("Lacquer" if i % 3 == 0 else "Timber", (x - math.cos(a) * n, 0.06, z - math.sin(a) * n), (x + math.cos(a) * n, y, z + math.sin(a) * n), 0.1, 0.1, 0.015)
        for s in (-1, 1):
            p.box("Timber", s * 1.4 - 0.08, s * 1.4 + 0.08, 0, 0.14, -0.38, 0.38, 0.03), p.box("Timber", s * 1.4 - 0.07, s * 1.4 + 0.07, 0.14, 0.45, -0.08, 0.08, 0.02)
        return p
    for s in (-1, 1):
        p.box("Timber", s * 1.4 - 0.1, s * 1.4 + 0.1, 0, 0.14, -0.4, 0.4, 0.03), p.box("Lacquer", s * 1.4 - 0.08, s * 1.4 + 0.08, 0.14, 1.9, -0.09, 0.09, 0.02, 1.0)
        p.lathe("Bronze", s * 1.4, 0, [(1.9, 0.1), (1.94, 0.1), (1.99, 0.05), (2.0, 0.0)], 4, caps=False)
    for y, d in ((0.35, 0.3), (1.35, 0.2)):
        p.box("Timber", -1.4, 1.4, y - 0.06, y + 0.06, -d / 2, d / 2, 0.02)
    p.box("Lacquer", -1.5, 1.5, 1.72, 1.82, -0.06, 0.06, 0.02)
    for i in range(7):
        x = -1.11 + i * 0.37
        if i % 3 == 1:                                             # spears stand between the practice swords
            p.sweep("Lacquer", [(x, 0.4, 0.05), (x, 2.0, 0.05)], 0.026, 6), p.lathe("Granite", x, 0.05, [(2.0, 0.03), (2.08, 0.055), (2.4, 0.0)], 4, 1.35)
        else:
            p.sweep("Timber", [(x, 0.4, 0.08), (x, 1.32, 0.05), (x + 0.03, 1.62, 0.03)], [0.035, 0.03, 0.022], 6, 1.35)
            p.lathe("Bronze", x, 0.074, [(0.72, 0.03), (0.73, 0.07), (0.75, 0.07), (0.76, 0.03)], 8, caps=False)
    return p


def stone_lantern():
    """Kasuga-style garden lantern, 2.6 m."""
    p = Part(216)
    p.lathe("Granite", 0, 0, [(0, 0.55), (0.16, 0.55), (0.2, 0.48), (0.3, 0.4), (0.38, 0.24)], 6, 0.95)
    p.lathe("Granite", 0, 0, [(0.38, 0.17), (0.8, 0.155), (0.82, 0.2), (0.9, 0.2), (0.92, 0.155), (1.3, 0.17)], 8, 1.0)
    p.lathe("Granite", 0, 0, [(1.3, 0.2), (1.42, 0.44), (1.54, 0.44)], 6, 1.02)
    p.lathe("Glow", 0, 0, [(1.56, 0.22), (1.94, 0.22)], 6, 0.75, caps=False)
    for i in range(6):
        a = i * math.tau / 6 + math.tau / 12
        p.box("Granite", math.cos(a) * 0.3 - 0.055, math.cos(a) * 0.3 + 0.055, 1.54, 1.96, math.sin(a) * 0.3 - 0.055, math.sin(a) * 0.3 + 0.055, 0.015)
    p.lathe("Granite", 0, 0, [(1.94, 0.3), (1.96, 0.66), (2.05, 0.68), (2.14, 0.5), (2.28, 0.2), (2.32, 0.12), (2.38, 0.17), (2.5, 0.13), (2.6, 0.0)], 6, 1.06, caps=False)
    return p


def basin():
    """Low stone water basin with a bamboo spout."""
    p = Part(217)
    p.lathe("Granite", 0, 0, [(0, 0.62), (0.5, 0.56), (0.55, 0.5), (0.55, 0.36), (0.42, 0.32)], 9, 1.0, caps=False)
    p.sweep("Rope", [(-0.8, 0, 0), (-0.8, 0.95, 0)], 0.05, 8), p.sweep("Rope", [(-0.95, 0.9, 0), (-0.2, 0.78, 0)], 0.045, 8)
    return p


# ------------------------------------------------------------------ placing

def build():
    MARKERS.clear()
    dy = L.DAIS[3]
    solid = Part(220)
    solid.add(shrine())
    kami = Part(221)
    kami.add(gong(), (0, dy, L.GONG_Z))
    gx, gz = L.GUARDIANS
    one = guardian()
    for s in (-1, 1):
        kami.add(one, (s * gx, dy, gz), -s * 8)
        solid.add(drum(), (s * 17.4, 0, -26.5), -s * 20)
    fires = Part(222)
    for i, (x, y, z) in enumerate(L.BRAZIERS, 1):
        fires.add(brazier(), (x, y, z))
    hung, lit = Part(223), 0
    big, small = lantern(1.35), wall_lamp()
    for z in (-9.0, 9.0):
        for s in (-1, 1):
            x, top = s * 12.0, 11.6
            hung.add(big, (x, top, z), 30)
            hung.sweep("Iron", [(x, top - 0.05, z), (x, 14.9, z)], 0.035, 5)
            lit += 1
            MARKERS["LIGHT_Lantern_%02d" % lit] = (x, top - 1.3, z)
    r = 0.55
    for s in (-1, 1):
        for z in (-21.0, -9.0, 9.0, 21.0):
            hung.add(small, (s * (L.NAVE - r), 7.6, z), -s * 90)
        for z in (-18.0, -6.0, 6.0, 18.0):                         # under the gallery, over the mats
            hung.add(lantern(0.62), (s * 25.5, 3.98, z))
            MARKERS["LIGHT_Aisle_%d_%02d" % (s + 2, z + 20)] = (s * 25.5, 3.0, z)
        for x in (9.0, 15.0):
            hung.add(small, (s * x, 7.6, L.NAVE - r), 180)
        hung.add(small, (s * 15.0, 6.2, -L.NAVE + r), 0)
        hung.add(lantern(0.62), (s * 6.5, 3.98, 25.5))
        hung.add(lantern(0.7), (s * 4.6, 4.5, 34.9))
        MARKERS["LIGHT_Porch_%d" % (s + 2)] = (s * 4.6, 3.3, 34.9)
        for z in (-12.0, 0.0, 12.0):
            hung.add(lantern(0.8), (s * 36.0, 6.25, z))
            MARKERS["LIGHT_Hall_%d_%02d" % (s + 2, z + 20)] = (s * 36.0, 5.0, z)
    cloth = Part(224)
    signs = iter(("Fire", "Water", "Earth", "Air", "Lightning", "Shadow", "Steel", "Grand"))
    for z in (-15.0, -3.0, 3.0, 15.0):
        for s in (-1, 1):
            cloth.add(banner("Banner" + next(signs)), (s * (L.NAVE - 0.78), 9.2, z), -s * 90)
    gear = Part(225)
    for s in (-1, 1):
        for z in (-24.0, 24.0):
            gear.add(staff_rack(), (s * (L.HALL - 0.02), 0, z), -s * 90)
        for z in (-28.5, 28.5):
            gear.add(scroll("ScrollMountain" if z < 0 else "ScrollWave"), (s * (L.HALL - 0.02), 3.0, z), -s * 90)
        for z in (-9.6, -8.4, -3.6, -2.4, 2.4, 3.6, 8.4, 9.6, 14.4, 15.6, 20.4, 21.6):
            gear.add(cushion(), (s * 27.9, 0, z), 3 * ((z * 7) % 3 - 1))
        for x in (20.3, 27.8):
            gear.add(scroll("ScrollWave"), (s * x, 3.0, L.HALL - 0.02), 180)
        for x in (12.4, 18.2, 24.0):
            gear.add(sword_stand(), (s * x, 0, -28.9 if x > 13 else 28.9), 0 if x > 13 else 180)
    train = Part(226)
    racks = {}
    n = 0
    x0, x1, z0, z1, _ = L.TRAIN
    for s in (-1, 1):
        for z in L.DUMMIES:
            train.add(dummy(), (s * 36.0, 0, z), -s * 90)
        for z in (-17.5, 17.5, -2.5, 2.5):
            train.add(staff_rack(), (s * (x1 - 0.02), 0, z), -s * 90)
        for z in (z0, z1):
            train.add(scroll("ScrollMountain"), (s * 36.0, 3.1, z + (0.16 if z < 0 else -0.16)), 0 if z < 0 else 180)
        for z in L.RACKS:
            n += 1
            for broken in (False, True):
                part = Part(230 + n).add(rack(broken), (s * 39.6, 0, z), -s * 90)
                racks["DOJO_Break_Rack_%02d%s" % (n, "_Broken" if broken else "")] = part
    garden = Part(227)
    for i, (x, z) in enumerate(L.LANTERNS):
        garden.add(stone_lantern(), (x, CY, z), 30 * i)
    for s in (-1, 1):
        garden.add(stone_lantern(), (s * 11.5, CY, 91.5), 10)
    garden.add(basin(), (12.4, CY, 44.4), 20)
    return {"ART_DecoSolid_Kamiza": solid, "ART_KamizaProps": kami, "ART_Braziers": fires, "ART_Lamps_NoShadow": hung, "ART_Banners": cloth,
            "ART_Gear": gear, "ART_Training": train, "ART_GardenStone": garden, **racks}
