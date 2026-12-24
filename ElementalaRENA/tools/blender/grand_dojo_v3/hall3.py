"""Grand Dojo v3 hall: v2's building with the kamiza wall as painted screens, finer joinery and ink panels."""

import math

import numpy as np

import kit3 as k  # first: it makes v2's modules importable
import hall
import layout as L
from mesh import Part

N, H = L.NAVE, L.HALL
TOP_SUN = Part(172)                       # the lantern roof's east slope: the sun passes it, like v2's lower slope
_tiled = hall.tiled


def tiled(p, profile, axis, side, lo, hi, *rest, **more):
    """The top roof's sunny slopes go to the parts that cast no shadow, so the lantern windows light the floor too."""
    if axis == "x" and side > 0 and abs(profile[0][1] - 27.75) < 0.01:
        p = TOP_SUN
    return _tiled(p, profile, axis, side, lo, hi, *rest, **more)


def disc(p, mat, at, profile, sides=12, tone=1.0):
    """Turned solid about the z axis: `profile` = (z, radius) from back to front."""
    q = Part(3).lathe(mat, 0, 0, profile, sides, tone, caps=False)
    for i in range(len(q.chunks[mat])):
        pts, uv, t, counts = q.chunks[mat][i]
        q.chunks[mat][i] = (np.stack([pts[:, 0], -pts[:, 2], pts[:, 1]], 1), uv, t, counts)
    return p.add(q, at)


def stud(p, x, y, z, r=0.11):
    """Bronze nail cover (kugikakushi): a six-petal rosette with a boss, facing +z."""
    disc(p, "Gilt", (x, y, z), [(0.0, r * 1.15), (0.018, r), (0.02, r * 0.62), (0.05, r * 0.5), (0.065, 0.0)], 6, 0.95)


def crest(p, x, y, z, w=0.62):
    """A gilt fitting for the wide rails: flat cartouche with a boss."""
    o = [(-w / 2, 0), (-w * 0.36, 0.085), (-w * 0.12, 0.075), (0, 0.115), (w * 0.12, 0.075), (w * 0.36, 0.085), (w / 2, 0)]
    o += [(a, -b) for a, b in o[-2:0:-1]]
    p.extrude("Gilt", [(x + a, y + b) for a, b in o], "z", z, z + 0.022, 0.95)
    disc(p, "Gilt", (x, y, z + 0.02), [(0.0, 0.065), (0.02, 0.05), (0.035, 0.0)], 8, 1.1)


def ranma(p, x0, x1, y0, y1, z):
    """Carved transom: a frame of slim bars with rolling clouds cut from one board."""
    p.box("Timber", x0, x1, y0, y0 + 0.10, z - 0.06, z + 0.06, 0.01, 0.95), p.box("Timber", x0, x1, y1 - 0.10, y1, z - 0.06, z + 0.06, 0.01, 0.95)
    p.sheet("Deck", [(x0, y0, z - 0.10), (x1, y0, z - 0.10), (x1, y1, z - 0.10), (x0, y1, z - 0.10)], tone=0.42)
    n = max(2, round((x1 - x0) / 0.24))
    for i in range(1, n):
        x = x0 + (x1 - x0) * i / n
        p.box("Timber", x - 0.022, x + 0.022, y0 + 0.1, y1 - 0.1, z - 0.05, z - 0.01, tone=0.95, skip="-y+y-z")
    h = y1 - y0
    count = max(1, round((x1 - x0) / 2.3))
    for i in range(count):                                         # clouds: a scalloped board in front of the bars
        cx = x0 + (x1 - x0) * (i + 0.5) / count
        w = (x1 - x0) / count * 0.40
        top = [(math.cos(t) * w, h * (0.16 + 0.18 * abs(math.sin(t * 2.5)) + 0.16 * math.sin(t))) for t in np.linspace(math.pi, 0, 19)]
        o = [(-w * 1.12, 0.0)] + [(a, b) for a, b in top] + [(w * 1.12, 0.0), (w * 0.7, -h * 0.12), (-w * 0.7, -h * 0.12)]
        p.extrude("Lacquer", [(cx + a, y0 + h * 0.36 + b) for a, b in o], "z", z - 0.01, z + 0.035, 0.92)


def screen_leaf(p, mat, x0, x1, y0, y1, z, uv, pull=0):
    """One painted sliding screen in a black lacquer frame; `uv` maps (x, y) to the painting; `pull` = side of its handle."""
    f = 0.075
    p.sheet(mat, [(x0 + f, y0 + f, z), (x1 - f, y0 + f, z), (x1 - f, y1 - f, z), (x0 + f, y1 - f, z)], [uv(x0 + f, y0 + f), uv(x1 - f, y0 + f), uv(x1 - f, y1 - f), uv(x0 + f, y1 - f)])
    for a, b, c, d in ((x0, x0 + f, y0, y1), (x1 - f, x1, y0, y1), (x0 + f, x1 - f, y0, y0 + f), (x0 + f, x1 - f, y1 - f, y1)):
        p.box("Iron", a, b, c, d, z - 0.02, z + 0.035, 0.012, 0.62, skip="-z")
    if pull:
        x = x0 + 0.30 if pull < 0 else x1 - 0.30
        disc(p, "Gilt", (x, y0 + 1.0, z + 0.002), [(0.0, 0.13), (0.02, 0.13), (0.02, 0.095), (0.004, 0.09), (0.004, 0.0)], 8, 0.95)


def north_wall():
    """Behind the kamiza: two wings of gold screens with one painting each, carved transoms over them, up to the gable."""
    p, paper, art = Part(51), Part(52), Part(53)
    z = -H
    posts = (-30.0, -27.0, -21.0, -15.0, -5.6, 5.6, 15.0, 21.0, 27.0, 30.0)
    for x in posts:
        p.box("Lacquer" if abs(x) == 5.6 else "Timber", x - 0.28, x + 0.28, 0, 14.4 if abs(x) < 22 else 10.0, z - 0.2, z + 0.24, 0.035)
        if 5 < abs(x) < 22:
            for y in (1.72, 9.98, 11.72):
                stud(p, x, y, z + 0.24, 0.15)
    for a, b in zip(posts, posts[1:]):
        x0, x1 = a + 0.28, b - 0.28
        inner = max(abs(a), abs(b)) < 22
        high = 14.4 if inner else 10.7
        if abs(a + b) < 1:                                          # behind the shrine
            p.box("Plaster", x0, x1, 1.6, high, z - 0.3, z, tone=0.9, skip="-x+x")
            hall.boards_panel(p, x0, x1, 0, 1.6, z + 0.05)
            continue
        hall.boards_panel(p, x0, x1, 0, 1.6, z + 0.05)
        if not inner:
            p.box("Plaster", x0, x1, 1.6, 4.18, z - 0.3, z, tone=0.97, skip="-x+x"), p.box("Plaster", x0, x1, 4.42, high, z - 0.3, z, tone=0.97, skip="-x+x")
            for y in (1.6, 4.3, 9.9):
                p.box("Timber", x0, x1, y - 0.12, y + 0.12, z - 0.1, z + 0.13, 0.02)
            continue
        s = 1 if a > 0 else -1
        p.box("Lacquer", x0, x1, 1.6, 1.84, z - 0.1, z + 0.17, 0.025, 0.95)
        p.box("Lacquer", x0, x1, 9.80, 10.16, z - 0.1, z + 0.17, 0.025, 0.95), p.box("Timber", x0, x1, 11.55, 11.9, z - 0.1, z + 0.15, 0.025)
        leaves = 4 if x1 - x0 > 7 else 2
        # u runs outwards from the shrine; mirrored on the west side so both wings lead the eye to the middle
        uv = (lambda x, y: ((abs(x) - 5.88) / 14.84, (y - 1.84) / 7.96))
        for i in range(leaves):
            u0, u1 = x0 + (x1 - x0) * i / leaves, x0 + (x1 - x0) * (i + 1) / leaves
            screen_leaf(art, "MuralWest" if s < 0 else "MuralEast", u0, u1, 1.84, 9.80, z + (0.05 if i % 2 else 0.02), uv, 0 if leaves == 2 else (1 if i % 2 == 0 else -1))
        ranma(p, x0, x1, 10.16, 11.55, z)
        p.box("Plaster", x0, x1, 11.9, high, z - 0.3, z, tone=0.97, skip="-x+x")
        crest(p, (x0 + x1) / 2, 9.98, z + 0.17), crest(p, (x0 + x1) / 2, 11.72, z + 0.15, 0.5)
    p.box("Timber", -N, N, 13.75, 14.45, z - 0.2, z + 0.36, 0.04)
    hall.gable(p, paper, z, 1, (4.6, 16.4, 18.9))
    return p.add(art), paper


_wall_bay = hall.wall_bay


def wall_bay(kind, top=8.3, w=6.0, back=-0.5):
    """v2's bay with gilt nail covers where rails meet the posts."""
    p = _wall_bay(kind, top, w, back)
    for y in (3.07, 4.15):
        stud(p, -w / 2, y, 0.14, 0.085)
    if w > 4:
        crest(p, 0.0, 4.15, 0.12, 0.5)
    return p


_nave_bay = hall.nave_bay


def nave_bay():
    p, paper = _nave_bay()
    crest(p, 0.0, 10.2, 0.16, 0.7)
    for x in (-0.9, 0.9):
        stud(p, x, 11.19, 0.12, 0.07), stud(p, x, 13.52, 0.1, 0.07)
    return p, paper


_kamiza = hall.kamiza


def kamiza():
    p = _kamiza()
    w, _, z1, y = L.DAIS
    for i in range(14):                                            # fittings on the dais edge
        x = -w + i * 2.0
        if abs(x) > L.DAIS_STEPS[0]:
            crest(p, x, y - 0.09, z1 + 0.1, 0.34)
    return p


def training_screens():
    """Ink paintings on paper, framed on the blank door wall of the east side hall (its own frame, like training_hall)."""
    p = Part(84)
    wall = Part(85)
    for n, (a, b) in enumerate(((-20, -14), (-10, -2), (2, 10), (14, 20))):
        parts = max(1, round((b - a) / 4))
        for i in range(parts):
            u0, u1 = a + (b - a) * i / parts + 0.2, a + (b - a) * (i + 1) / parts - 0.2
            mat = "InkBamboo" if (n + i) % 2 else "InkReeds"
            screen_leaf(wall, mat, u0, u1, 1.42, 3.86, 0.02, lambda x, y, u0=u0, u1=u1: ((x - u0) / (u1 - u0), (y - 1.42) / 2.44))
            for q in (u0 - 0.1, u1 + 0.1):
                stud(wall, q, 3.95, 0.12, 0.075)
    return p.add(wall, (0, 0, 0), 90)


def quiet_lattice(bay):
    """Moves a nave bay's thin window bars to the part that casts no shadow, so whole panes of sun reach the floor."""
    p, paper = bay
    keep = []
    for chunk in p.chunks["Timber"]:
        at = np.asarray(chunk[0])
        bar = 11.2 < at[:, 1].min() and at[:, 1].max() < 13.46 and np.ptp(at[:, 2]) < 0.1
        (paper.chunks.setdefault("Timber", []) if bar else keep).append(chunk)
    p.chunks["Timber"] = keep
    return p, paper


def build():
    """v2's build() with the functions above in place of its own; the sun passes the whole east roof."""
    TOP_SUN.chunks.clear()
    hall.tiled, hall.north_wall, hall.wall_bay, hall.nave_bay, hall.kamiza = tiled, north_wall, wall_bay, lambda: quiet_lattice(nave_bay()), kamiza
    out = hall.build()
    out["ART_RoofSides_NoShadow"].add(TOP_SUN)
    screens = training_screens()
    out["ART_HallEast"].add(screens, (L.TRAIN[0], 0, 0))
    out["ART_HallWest"].add(screens, (-L.TRAIN[0], 0, 0), 180)
    return out
