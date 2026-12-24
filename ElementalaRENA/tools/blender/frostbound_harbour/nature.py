"""Frostbound Harbour's land: the glacier walls (seracs, ledges, fissures, glowing caves, frozen falls), the snowfields
behind them, firs and the mountains. Called by art.py, which hands over itself as `a` (Bag, layout, greybox).

Ice vertex colours: r = tone, g = random, b = how much snow lies on it, a = 1 at the face .. 0 deep inside (glows blue).
"""

import math

import numpy as np
from mathutils import Vector, noise

ICE, SNOW = "Frost_Cliff", "Frost_Snow"
WALL = ((14, -35), (27, -30), (37, -16), (38, 4), (24, 35))            # the east wall; the west is its twin
ENDS = ((17.0, -52.0), (24.6, 52.0))                                   # where the wall turns away behind quay and breakwater
# (wall segment, metres along it, half width, sill, crown, how deep): caves above the height a wall run reaches
CAVES = {1: ((2, 6.0, 2.6, 5.4, 10.2, 5.0), (4, 21.0, 3.4, 6.2, 11.6, 6.0), (3, 15.5, 2.0, 7.0, 10.8, 4.0)),
         -1: ((2, 9.5, 3.0, 5.8, 11.0, 5.5), (4, 12.0, 2.8, 5.6, 10.4, 5.0), (3, 6.5, 2.2, 6.6, 10.6, 4.5))}
# (wall segment, metres along it, half width): meltwater that froze on its way down
FALLS = {1: ((3, 8.0, 2.3), (4, 30.0, 2.0)), -1: ((3, 14.0, 2.6), (4, 5.0, 2.2))}


def nz(x, z, f, seed=0.0):
    return noise.noise(Vector((x * f, z * f, seed)))


def smooth(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def cliff_top(x, z):
    return 16.4 + 4.2 * nz(x, z, 0.06, 9.0)


class Wall:
    """One straight run of cliff: `at(s, back, y)` is the point s metres along, `back` metres behind the face you run on."""

    def __init__(self, a, p, q):
        p, q = np.array(p, float), np.array(q, float)
        self.p, self.length = p, float(np.linalg.norm(q - p))
        self.t = (q - p) / self.length
        self.out = np.array((self.t[1], -self.t[0]))
        if np.dot(self.out, (p + q) / 2) < 0:
            self.out = -self.out
        self.run, self.top = a.g.CLIFF_RUN, a.g.CLIFF_TOP

    def lean(self, y):
        return -0.26 + (y + 2.0) * (self.run + 0.2) / (self.top + 2.0)

    def at(self, s, back, y):
        q = self.p + self.t * s + self.out * (self.lean(min(y, 16.0)) + back)
        return np.array((q[0], y, q[1]))

    def out3(self):
        return np.array((self.out[0], 0.0, self.out[1]))


def serac(bag, rng, wall, s0, s1, y0, y1, push, tone, depth=3.4, calm=False, twist=0.0, mat=ICE, bare=0.95):
    """A tower of ice: flat front, knocked-off upright edges, a slanting broken top. `calm` keeps its face in line with the
    collision, for the part fighters run along. `bare` is how blue its sides are. Returns its top outline."""
    w, tall = s1 - s0, y1 - y0
    c0, c1 = (min(0.9, w * rng.uniform(0.10, 0.24)) for _ in range(2))
    mid = rng.uniform(0.35, 0.65)
    bulge = rng.uniform(0.0, 0.05) if calm else rng.uniform(-0.12, 0.45)
    ring = [(s0, c0 * 1.25), (s0 + c0, 0.0), (s0 + w * mid, -bulge), (s1 - c1, 0.0), (s1, c1 * 1.25), (s1, depth), (s0, depth)]
    cuts = [0.0] + ([rng.uniform(0.38, 0.62)] if tall > 2.4 else []) + [1.0 - min(0.3, rng.uniform(0.35, 0.7) / tall), 1.0]
    slant, tip = rng.uniform(-0.5, 0.5), rng.uniform(-0.25, 0.5)
    rows, deep = [], []
    for i, u in enumerate(cuts):
        last = i == len(cuts) - 1
        inset = rng.uniform(0.25, 0.5) if last else 0.0
        wob = 0.03 if calm else 0.16
        row, dark = [], []
        for n, (s, back) in enumerate(ring):
            s2 = s0 + w / 2 + (s - s0 - w / 2) * (1 - inset / max(w, 1.0) - (0.0 if calm else 0.10 * u)) + twist * u * tall * 0.12
            b2 = back + (inset if n < 5 else 0.0) - push + (rng.uniform(-wob, wob) if n < 5 else 0.0)
            y = y0 + tall * u + (slant * (s - s0 - w / 2) / max(w, 1.0) + tip * back / depth if u > 0.5 else 0.0)
            row.append(wall.at(s2, b2, y))
            dark.append(1.0 - bare * smooth(0.25, 1.9, back))
        rows.append(row)
        deep.append(dark)
    middle = sum(sum(r) for r in rows) / (len(rows) * len(ring))
    for r, (lo, hi) in enumerate(zip(rows, rows[1:])):
        for n in range(7):
            m = (n + 1) % len(ring)
            edge = 0.17 if n in (0, 3) else 0.0                        # knocked-off edges catch the light
            quad = [lo[n], lo[m], hi[m], hi[n]]
            shade = [deep[r][n], deep[r][m], deep[r + 1][m], deep[r + 1][n]]
            for tri in ((0, 1, 2), (0, 2, 3)) if rng.random() < 0.5 else ((0, 1, 3), (1, 2, 3)):
                t = min(1.0, max(0.0, tone + edge + rng.uniform(-0.07, 0.07) + (0.16 if r == len(rows) - 2 else 0.0)))
                bag.face([quad[i] for i in tri], mat, [(t, 0.5, 0.35 if r == len(rows) - 2 else 0.0, shade[i]) for i in tri], middle=middle)
    bag.face(rows[-1], mat, (tone, 0.5, 1.0, 1.0), out=(0, 1, 0))
    if y0 > 0.0:                                                       # its underside, where it hangs over
        bag.face(rows[0], mat, [(tone, 0.5, 0.0, 0.55 * q) for q in deep[0]], out=(0, -1, 0))
    return rows[-1]


def snow_cap(bag, rng, outline, wall, thick, droop=0.3):
    """Snow lying on a ledge and curling a little over its edge."""
    mid = sum(outline) / len(outline)
    front = -wall.out3()
    low, high = [], []
    for i, p in enumerate(outline):
        edge = i < 5
        grow = p + (p - mid) * (1, 0, 1) * 0.05 + (front * rng.uniform(0.10, 0.30) if edge else 0.0)
        low.append(grow - (0, rng.uniform(0.05, droop) if edge else 0.1, 0))
        high.append(p + (mid - p) * 0.13 + (0, thick * rng.uniform(0.75, 1.15), 0))
    heart = sum(high) / len(high) + (0, thick * 0.35, 0)
    middle = mid - (0, 0.6, 0)
    for i in range(len(low)):
        j = (i + 1) % len(low)
        tone = bag.tint(rng.uniform(0.45, 0.62), 1.0)
        bag.face([low[i], low[j], high[j], high[i]], SNOW, tone, middle=middle)
        bag.face([high[i], high[j], heart], SNOW, tone, out=(0, 1, 0))


def build_wall(a, side, tag, rng):
    """The glacier: towers of ice in two to four storeys, set back or leaning out, with dark blue light in the cracks."""
    bag, snow = a.Bag(side, rng), a.Bag(side, rng)
    points = [ENDS[0]] + list(WALL) + [ENDS[1]]
    here = 1 if side > 0 else -1
    for index, (p, q) in enumerate(zip(points, points[1:])):
        wall = Wall(a, p, q)
        hidden = index in (0, len(points) - 2)                         # round the corner, behind quay or breakwater
        caves = [c for c in CAVES[here] if c[0] == index]
        falls = [c for c in FALLS[here] if c[0] == index]

        def cave_at(s, y):
            return max([d * smooth(1.0, 0.55, abs(s - at) / half) * smooth(lo - 0.5, lo + 0.4, y) * smooth(hi + 0.6, hi - 0.9, y) for _, at, half, lo, hi, d in caves] + [0.0])
        # The ice behind everything: seen only down fissures and in caves.
        first, stop = index not in (1, 5), index not in (0, 4)          # False where the wall turns away: nothing may stick out past it
        cols = np.linspace(-2.6 if first else 0.0, wall.length + (2.6 if stop else 0.0), int(wall.length / 0.95) + 4)
        levels = [-1.0, 1.6, 4.4, 5.6, 6.6, 7.8, 9.0, 10.2, 11.4, 13.0, 15.0]
        grid = [[wall.at(s, 1.5 + cave_at(s, y) + 0.35 * nz(s + index * 40, y, 0.5, 2.0 + here), y) for y in levels] for s in cols]
        for i in range(len(cols) - 1):
            for r in range(len(levels) - 1):
                quad = [grid[i][r], grid[i + 1][r], grid[i + 1][r + 1], grid[i][r + 1]]
                hole = cave_at((cols[i] + cols[i + 1]) / 2, (levels[r] + levels[r + 1]) / 2)
                for tri in ((0, 1, 2), (0, 2, 3)) if (i + r) % 2 else ((0, 1, 3), (1, 2, 3)):
                    bag.face([quad[c] for c in tri], ICE, (rng.uniform(0.35, 0.65), 0.5, 0.0, 0.30 if hole < 0.6 else max(0.0, 0.22 - hole * 0.05)), out=-wall.out3() + (0, 0.2, 0))
        for _, at, half, lo, hi, _d in caves:                          # teeth round the mouth, ice on its sill
            top = [wall.at(at + half * u, -0.15 + 0.9 * abs(u), hi - 0.7 * u * u) for u in (-0.95, -0.4, 0.4, 0.95)]
            for p0, p1 in zip(top, top[1:]):
                bag.icicles(p0, p1, 7, 2.6, 0.12)
            for _ in range(3):
                s = at + half * rng.uniform(-0.7, 0.7)
                bag.icicles(wall.at(s, 2.2, hi - 0.6), wall.at(s + 0.4, 2.8, hi - 0.6), 2, 3.4, 0.16)
        s = -0.9 if first else 0.0
        while s < wall.length + (0.5 if stop else -0.6):
            w = rng.choice([rng.uniform(1.9, 2.9), rng.uniform(3.2, 4.8), rng.uniform(5.0, 7.2)], p=[0.33, 0.42, 0.25])
            if not stop and s + w > wall.length - 1.2:
                w = wall.length - s
            mid = s + w / 2
            cave = next((c for c in caves if abs(mid - c[1]) < c[2] + w * 0.32), None)
            if cave is not None:                                       # split the towers cleanly at the mouth
                edge0, edge1 = cave[1] - cave[2], cave[1] + cave[2]
                w = max(1.6, (edge1 if mid > edge0 else edge0) - s) if s < edge1 - 1.6 else w
                mid = s + w / 2
                cave = cave if abs(mid - cave[1]) < cave[2] else None
            at = wall.at(mid, 0, 8)
            spire = rng.random() < 0.13 and w < 4.9
            corner = (not first and s < 5.0) or (not stop and s + w > wall.length - 5.0)    # it points outward here: nothing may lean out past the other face
            top = cliff_top(at[0] * side, at[2] * side) + rng.uniform(-2.6, 1.4) + (rng.uniform(2.0, 4.2) if spire else 0.0)
            tone, y, level, push = rng.uniform(0.34, 0.62), -0.9, 0, rng.uniform(0.0, 0.12)
            while y < top - 0.5:
                if level == 0:
                    h = cave[3] - y if cave is not None else rng.uniform(5.6, 8.8) + 0.9
                elif cave is not None and level == 1:                  # the mouth itself: nothing here
                    y = cave[4] - 0.7
                    level, push = 2, rng.uniform(0.25, 0.5)
                    continue
                else:
                    h = rng.uniform(2.8, 6.2)
                if top - y - h < 1.8:
                    h = max(top - y, 1.0)
                narrow = rng.uniform(0.0, 0.12) * w if level and not spire else 0.0
                rim = serac(bag, rng, wall, s + narrow, s + w - narrow * rng.random(), y - 0.35 * (level > 0), y + h, push, tone + rng.uniform(-0.1, 0.1), calm=level == 0, twist=rng.uniform(-0.4, 0.4) if level and not corner else 0.0, bare=0.25 if corner else 0.95)
                y += h
                last = y >= top - 0.5
                ahead = rng.uniform(-1.5, -0.45) if rng.random() < 0.62 else rng.uniform(0.25, 0.75)
                ahead = min(ahead, push - 0.35) if corner else ahead
                ahead = max(-1.9, min(0.75, ahead + (push if ahead < 0 else 0.0)))
                if last or ahead < push - 0.3:
                    snow_cap(snow, rng, rim, wall, rng.uniform(0.35, 0.7) if last else rng.uniform(0.22, 0.45))
                    if rng.random() < 0.75 and not hidden:
                        bag.icicles(rim[1] - (0, 0.35, 0), rim[3] - (0, 0.35, 0), int(1 + w * 1.1), 1.5, 0.09)
                elif not hidden:
                    f = wall.at(s + 0.3, -ahead + 0.05, y - 0.35), wall.at(s + w - 0.3, -ahead + 0.05, y - 0.35)
                    bag.icicles(f[0], f[1], int(2 + w * 1.6), 2.3, 0.1)
                if level and not hidden and not corner and rng.random() < 0.55:       # broken flakes leaning on the face
                    fs, fw, fh = s + rng.uniform(0.0, w * 0.6), rng.uniform(0.7, 1.6), rng.uniform(1.4, min(3.8, h + 0.5))
                    fy = y - h + rng.uniform(-0.6, max(0.1, h - fh))
                    if fy > 4.4:
                        flake = serac(bag, rng, wall, fs, fs + fw, fy, fy + fh, push + rng.uniform(0.2, 0.5), tone + rng.uniform(-0.05, 0.25), depth=1.1, twist=rng.uniform(-1.0, 1.0))
                        snow_cap(snow, rng, flake, wall, 0.18, 0.12)
                push, level = ahead, level + 1
            s += w + (rng.uniform(0.28, 0.62) if rng.random() < 0.3 else -0.12)
        for _, at, half in falls:                                      # a fall of meltwater, frozen in pipes
            crown = cliff_top(*(wall.at(at, 0, 8)[[0, 2]] * side)) + 0.2
            for i in range(int(half * 7)):
                u = (i + 0.5) / int(half * 7) * 2 - 1
                s0, r = at + u * half + rng.uniform(-0.1, 0.1), rng.uniform(0.20, 0.42) * (1.15 - 0.5 * abs(u))
                foot = -0.4 if rng.random() < 0.6 - 0.5 * abs(u) else rng.uniform(1.2, 8.0)
                push = 0.12 + 0.3 * (1 - u * u)
                pts = []
                for v in (0.0, 0.18, 0.4, 0.62, 0.82, 1.0):
                    y = foot + (crown - foot) * v
                    near = 0.05 if y < 5.0 else push * smooth(5.0, 11.0, y) + 0.05
                    pts.append((*wall.at(s0 + rng.uniform(-0.06, 0.06), -near + (0.9 if v == 1.0 else 0.0), y), r * (0.08 if v == 0.0 and foot > 0 else rng.uniform(0.8, 1.25))))
                bag.sweep(pts, [(math.cos(math.tau * q / 6), math.sin(math.tau * q / 6)) for q in range(6)], "Frost_Ice", (rng.uniform(0.55, 0.9), 0.5, 0.0, rng.uniform(0.55, 1.0)), caps=False)
            for i in range(5):                                         # the splash that froze at its foot: ankle high
                at3 = wall.at(at + half * rng.uniform(-0.9, 0.9), -0.05 - rng.uniform(0.0, 0.25), -0.1)
                bag.lump_here(a.valley.placed_boulder(rng, at3[0] * side, at3[1], at3[2] * side, rng.uniform(0.3, 0.55), rng.uniform(0.16, 0.32), 9), "Frost_Ice", bag.tint(0.7, 0.4))
        if not hidden:                                                 # fallen bits along the foot, ankle high
            for _ in range(int(wall.length / 2.4)):
                at3 = wall.at(rng.uniform(0, wall.length), -rng.uniform(-0.1, 0.35), -0.08)
                bag.lump_here(a.valley.placed_boulder(rng, at3[0] * side, at3[1], at3[2] * side, rng.uniform(0.16, 0.42), rng.uniform(0.12, 0.3), 8), "Frost_Ice", bag.tint(None, 0.6))
    return [bag.build("ART_Cliff_" + tag), snow.build("ART_CliffSnow_" + tag)]


def upthrust(bag, snow, rng, x, z, hx, hz, h, count):
    """A pressure ridge filling a greybox block: plates of glacier ice shouldered up side by side. Pale at the skin, blue
    toward the foot and on the broken sides, broken slantwise at the top, where snow lies."""
    shares = np.array([rng.uniform(0.65, 1.45) for _ in range(count)])
    ends = z - hz + 2.0 * hz * np.concatenate(([0.0], np.cumsum(shares / shares.sum())))
    for i in range(count):
        tall = h * (rng.uniform(0.84, 0.92) if i % 2 == 0 else rng.uniform(0.50, 0.74))
        mid, wide = (ends[i] + ends[i + 1]) / 2, ends[i + 1] - ends[i]
        a, b = hx * rng.uniform(0.84, 1.0), wide * rng.uniform(0.52, 0.62)
        cx, cz = a * rng.uniform(0.08, 0.30), b * rng.uniform(0.08, 0.28)
        ring = [(-a + cx, -b), (a - cx, -b), (a, -b + cz), (a, b - cz), (a - cx, b), (-a + cx, b), (-a, b - cz), (-a, -b + cz)]
        side = (0.45, 0.45, 1.0, 1.0, 0.45, 0.45, 1.0, 1.0)            # the sides toward the neighbours are broken, and blue
        lean, slant, tip, tone = rng.uniform(-0.12, 0.12), rng.uniform(-0.30, 0.30), rng.uniform(-0.26, 0.26), rng.uniform(0.35, 0.65)
        rows, deep = [], []
        for u, grow, skin in ((-0.35 / tall, 1.0, 0.25), (0.30, 1.0, 0.62), (0.62, 0.97, 0.9), (1.0 - 0.16 / tall, 0.95, 1.0), (1.0, 0.86, 1.0)):
            row = []
            for px, pz in ring:
                jog = rng.uniform(-0.03, 0.03) if 0.0 < u < 0.9 else 0.0
                y = tall * u + (slant * px / hx + tip * pz / wide if u > 0.5 else 0.0) * u * min(1.0, h / 1.6)
                row.append(np.array((max(x - hx - 0.04, min(x + hx + 0.04, x + px * grow + jog)), y, max(z - hz - 0.04, min(z + hz + 0.04, mid + pz * grow + lean * tall * max(u, 0.0) + jog)))))
            rows.append(row)
            deep.append([min(1.0, skin * q + (0.25 if u > 0.9 else 0.0)) for q in side])
        middle = sum(sum(r) for r in rows) / (len(rows) * len(ring))
        for r, (lo, hi) in enumerate(zip(rows, rows[1:])):
            for p in range(8):
                q = (p + 1) % 8
                edge = 0.16 if p % 2 else 0.0                          # knocked-off edges catch the light
                quad, shade = [lo[p], lo[q], hi[q], hi[p]], [deep[r][p], deep[r][q], deep[r + 1][q], deep[r + 1][p]]
                for tri in ((0, 1, 2), (0, 2, 3)) if rng.random() < 0.5 else ((0, 1, 3), (1, 2, 3)):
                    t = max(0.0, min(1.0, tone + edge + rng.uniform(-0.09, 0.09)))
                    bag.face([quad[c] for c in tri], "Frost_Ridge", [(t, 0.5, 0.0, shade[c]) for c in tri], middle=middle)
        bag.face(rows[-1], "Frost_Ridge", (tone, 0.5, 0.0, 1.0), out=(0, 1, 0))
        heart = sum(rows[-1]) / 8                                      # its snow: thick to the windward, curling over the edge
        low = [heart + (p - heart) * 1.10 - (0, rng.uniform(0.03, 0.12), 0) for p in rows[-1]]
        high = [heart + (p - heart) * 0.78 + (0, 0.10 * rng.uniform(0.7, 1.2), 0) for p in rows[-1]]
        for p in range(8):
            q = (p + 1) % 8
            tint = snow.tint(rng.uniform(0.45, 0.62), 1.0)
            snow.face([low[p], low[q], high[q], high[p]], SNOW, tint, middle=heart - (0, 0.4, 0))
            snow.face([high[p], high[q], heart + (0, 0.13, 0)], SNOW, tint, out=(0, 1, 0))


# ------------------------------------------------------------------ the land behind

def town_lift(x, z):
    """The slope behind the quay the town stands on."""
    return 1.5 + 15.0 * smooth(-42, -92, z) + 3.0 * nz(x, z, 0.05, 4.0) * smooth(-42, -60, z) + 7.0 * smooth(-24, -46, x)


def land(a, x, z):
    """Height of the snowfields (None over the harbour, the open sea)."""
    inside = a.lay.inside((x, z), a.lay.RIM)
    rim = a.lay.edge_distance((x, z), a.lay.RIM)
    out = 0.0 if inside else rim
    high = cliff_top(*(np.array((x, z)) * min(1.0, 38.0 / max(1.0, math.hypot(x, z)))))
    y = high - 0.7 + 2.0 * nz(x, z, 0.05, 21.0) * smooth(5, 18, out) + 9.0 * smooth(25, 120, out) * (0.6 + 0.8 * nz(x, z, 0.016, 5.0)) + 0.35 * nz(x, z, 0.3, 2.0)
    return (y + 6.0) * (1.0 - smooth(50, 66, z + 5 * nz(x, z, 0.06, 1.0))) - 6.0, out, inside


def build_land(a, rng):
    """Snowfields round the basin. The town's slope and the harbour mouth are left open."""
    bag = a.Bag(1.0, rng)
    step = 4.0
    grid = {}
    lines = np.arange(-120, 121, step)
    for x in lines:
        for z in lines:
            y, out, inside = land(a, x, z)
            grid[x, z] = (y, out, inside)

    def skip(x, z):
        mouth = z > 33 and abs(x) < 25.5
        town = z < -33 and -21.0 < x < 15.5 and z > -100
        return mouth or town
    for x in lines[:-1]:
        for z in lines[:-1]:
            cell = [(x, z), (x + step, z), (x + step, z + step), (x, z + step)]
            if any(grid[c][2] or grid[c][1] < 3.4 or skip(*c) for c in cell) or math.hypot(x, z) > 128 or max(grid[c][0] for c in cell) < -4:
                continue
            q = [np.array((cx, grid[cx, cz][0], cz)) for cx, cz in cell]
            for tri in ((0, 1, 2), (0, 2, 3)) if rng.random() < 0.5 else ((0, 1, 3), (1, 2, 3)):
                bag.face([q[i] for i in tri], SNOW, bag.tint(rng.uniform(0.44, 0.58), 1.0), out=(0, 1, 0))
    # A ragged strip closes the gap between the towers of the wall and the field.
    for side in (1.0, -1.0):
        points = [ENDS[0]] + list(WALL) + [ENDS[1]]
        for index, (p, q) in enumerate(zip(points, points[1:])):
            wall = Wall(a, p, q)
            cols = np.linspace(-1.5 if index not in (1, 5) else 0.0, wall.length + (1.5 if index not in (0, 4) else 0.0), int(wall.length / 2.0) + 2)
            strip = []
            for s in cols:
                row = []
                for back, lift in ((2.1, -5.0), (2.5, -1.0), (4.5, -0.35), (8.5, 0.1)):
                    at = wall.at(s, back, 16.0) * (side, 1, side)
                    y = land(a, at[0], at[2])[0] + lift
                    row.append(np.array((at[0], y, at[2])))
                strip.append(row)
            for m, n in zip(strip, strip[1:]):
                for r in range(3):
                    bag.face([m[r], n[r], n[r + 1], m[r + 1]], SNOW, bag.tint(rng.uniform(0.44, 0.58), 1.0), out=(0, 1, 0) if r else -wall.out3() * (side, 1, side) + (0, 0.5, 0))
    return [bag.build("ART_Land")]


def fir(bag, rng, x, y, z, tall):
    """A fir bowed under snow: dark skirts, each with a white mantle."""
    lean = np.array((rng.uniform(-0.05, 0.05), 0.0, rng.uniform(-0.05, 0.05))) * tall
    foot = np.array((x, y, z))
    up = lambda u: foot + lean * u * u + (0, tall * u, 0)
    bag.limb([(*up(-0.06), tall * 0.035), (*up(0.3), tall * 0.025)], 5, "Frost_Timber", bag.tint(0.3, 0.0), caps=False)
    tiers = 4 if tall < 5 else 5
    n = 7
    for i in range(tiers):
        u0, u1 = 0.12 + 0.78 * i / tiers, 0.12 + 0.78 * (i + 1) / tiers + 0.10
        r = tall * 0.235 * (1.0 - i / (tiers + 0.6)) ** 0.9
        turn = rng.uniform(0, 6)
        rim = [up(u0) + np.array((math.cos(turn + math.tau * q / n), 0, math.sin(turn + math.tau * q / n))) * r * rng.uniform(0.82, 1.16) - (0, r * rng.uniform(0.02, 0.26), 0) for q in range(n)]
        tip, core = up(min(1.0, u1)), up(u0 + 0.02)
        dark, white = bag.tint(rng.uniform(0.35, 0.6), 0.0), bag.tint(rng.uniform(0.42, 0.6), 1.0)
        cover = rng.uniform(0.56, 0.86)
        for q in range(n):
            p0, p1 = rim[q], rim[(q + 1) % n]
            s0, s1 = tip + (p0 - tip) * cover, tip + (p1 - tip) * min(1.0, cover * rng.uniform(0.85, 1.15))
            bag.face([p0, p1, tip], "Frost_Needle", dark, middle=core)
            lift = unit(np.cross(p1 - p0, tip - p0))
            lift = lift if lift[1] > 0 else -lift
            bag.face([s0 + lift * 0.05 * r, s1 + lift * 0.05 * r, tip + (0, 0.05 * r, 0)], SNOW, white, out=lift)
            bag.face([p0, p1, core], "Frost_Needle", (0.15, 0.5, 0.0, 1.0), out=(0, -1, 0))


def unit(v):
    return v / (np.linalg.norm(v) + 1e-9)


def build_firs(a, rng, keep_off=()):
    bag = a.Bag(1.0, rng)
    placed = []

    def put(x, y, z, tall):
        if any(math.hypot(x - q[0], z - q[1]) < 1.9 for q in placed) or any(math.hypot(x - q[0], z - q[1]) < q[2] for q in keep_off):
            return
        placed.append((x, z))
        fir(bag, rng, x, y - 0.2, z, tall)
    for side in (1.0, -1.0):
        for p, q in zip(WALL, WALL[1:]):
            wall = Wall(a, p, q)
            for _ in range(int(wall.length * 0.62)):
                s, back = rng.uniform(0, wall.length), rng.uniform(3.0, 10.0)
                at = wall.at(s, back, 16.0) * (side, 1, side)
                if nz(at[0], at[2], 0.09, 31.0) < -0.12:               # in stands, with bare snow between them
                    continue
                put(at[0], land(a, at[0], at[2])[0], at[2], rng.uniform(3.6, 8.2))
    for _ in range(330):
        ang, r = rng.uniform(0, math.tau), rng.uniform(48, 108)
        x, z = math.cos(ang) * r, math.sin(ang) * r
        y, out, inside = land(a, x, z)
        if inside or out < 11 or z > 46 or (z < -30 and -26 < x < 20) or nz(x, z, 0.05, 31.0) < 0.05:
            continue
        put(x, y, z, rng.uniform(4.0, 9.0))
    for _ in range(90):                                                # among the houses
        x, z = rng.uniform(-25, 17), rng.uniform(-92, -50)
        put(x, town_lift(x, z), z, rng.uniform(3.5, 7.0))
    return [bag.build("ART_Firs")]


# ------------------------------------------------------------------ mountains

def massif(bag, rng, cx, cz, radius, high, level):
    """One mountain: ridge lines running from the summit to the foot with one clean flank on each side. Snow lies in the
    gullies and on the crown; rock breaks out along the ridges, narrowing upward."""
    ridges = int(rng.integers(6, 9))
    n = ridges * 2
    turn = rng.uniform(0, 6)
    steps = (1.0, 0.80, 0.61, 0.44, 0.28, 0.13)
    crook = [rng.uniform(-0.20, 0.20) for _ in range(ridges)]
    reach = [rng.uniform(0.82, 1.28) for _ in range(ridges)]
    shoulder = [rng.uniform(0.05, 0.16) if rng.random() < 0.5 else 0.0 for _ in range(ridges)]    # second tops along a ridge
    stony = [rng.uniform(0.62, 1.0) for _ in range(ridges)]
    rows, snow = [], []
    for r, t in enumerate(steps):
        row, white = [], []
        for i in range(n):
            ridge, on = i // 2, i % 2 == 0
            ang = turn + math.tau * i / n + (crook[ridge] * t if on else 0.0)
            far = radius * t * (reach[ridge] if on else 0.86) * rng.uniform(0.985, 1.015)
            y = (1.0 - t) ** 1.12 * (1.0 if on else 0.70) + (shoulder[ridge] * math.exp(-((t - 0.44) / 0.13) ** 2) if on else 0.0)
            row.append(np.array((cx + math.cos(ang) * far, high * y - 4.0, cz + math.sin(ang) * far)))
            bare = stony[ridge] * smooth(0.04, 0.24, t) * (0.78 if r % 2 else 1.0)
            white.append(1.0 - bare if on else rng.uniform(0.55, 1.0))
        rows.append(row)
        snow.append(white)
    peak = np.array((cx, high - 4.0, cz))
    for r, (lo, hi) in enumerate(zip(rows, rows[1:] + [None])):
        for i in range(n):
            j = (i + 1) % n
            q = [(lo[i], snow[r][i]), (lo[j], snow[r][j])] + ([(peak, 1.0)] if hi is None else [(hi[j], snow[r + 1][j]), (hi[i], snow[r + 1][i])])
            shade = rng.random()
            for tri in [(0, 1, 2)] if hi is None else [(0, 1, 2), (0, 2, 3)] if i % 2 else [(0, 1, 3), (1, 2, 3)]:
                pts = [q[c][0] for c in tri]
                bag.face(pts, "Frost_Far", [(level, max(0.0, min(1.0, q[c][0][1] / high)), q[c][1], shade) for c in tri],
                         out=np.array((sum(p[0] for p in pts) / 3 - cx, radius * 0.6, sum(p[2] for p in pts) / 3 - cz)))


def build_mountains(a, rng):
    """Three ranges on the landward side, each paler; they sink toward the sea. The big horn stands left of the lighthouse."""
    out = []
    ranges = ((165, 185, 20, 38, 58, 0.0), (205, 235, 40, 74, 84, 0.5), (255, 285, 64, 108, 110, 1.0))
    for index, (near, far, low, high, wide, level) in enumerate(ranges):
        bag = a.Bag(1.0, rng)
        ang = math.radians(196)
        while ang < math.radians(196 + 324):
            south = math.sin(ang)                                      # +1 = out to sea
            scale = 1.0 - 0.86 * smooth(0.05, 0.75, south)
            if scale > 0.2:
                r = rng.uniform(near, far)
                tall = rng.uniform(low, high) * scale * (0.7 + 0.6 * max(0.0, noise.noise(Vector((math.cos(ang) * 2.2, south * 2.2, 3.0 + index)))) + 0.15)
                massif(bag, rng, math.cos(ang) * r, math.sin(ang) * r, wide * rng.uniform(0.75, 1.25) * (0.7 + 0.3 * tall / high), tall, level)
            ang += wide * rng.uniform(0.62, 1.05) / near
        if index == 1:
            massif(bag, rng, -44, -225, 105, 116, 0.42)
        out.append(bag.build("ART_Far_%d" % index))
    return out
