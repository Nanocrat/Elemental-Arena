"""The Grand Dojo's hall: floor, pillars, gallery, walls, open timber roof, and the tiled roofs outside.

`build()` returns {object name: Part}. Names tell Godot how to treat a piece: *_NoShadow casts none (paper and the
eaves the sun must pass), *_Lid casts from both sides (roof boards), ART_DecoSolid* also collides.
"""

import math

import numpy as np

import layout as L
from mesh import Part

N, H = L.NAVE, L.HALL
SLOPE = 0.472                             # main roof pitch, inside
EAVE_Y, LANTERN_X = 14.9, 5.2             # underside of the roof boards over the pillar line; half width of the lantern
OUT_IN, OUT_EAVE = N + 0.6, 33.4          # aisle roof outside: top edge against the nave wall, and its eave
TRUSSES = (-27.0, *L.PILLARS_SIDE[:-1])


def inner_y(x):
    """Underside of the main roof boards at `x` metres from the ridge line."""
    return EAVE_Y + (N + 0.3 - abs(x)) * SLOPE


def grid(p, mat, x0, x1, y0, y1, z, cols, rows, bar=0.035, depth=0.05):
    """Lattice of flat bars facing +z in the plane z (its front)."""
    for i in range(1, cols):
        x = x0 + (x1 - x0) * i / cols
        p.box(mat, x - bar / 2, x + bar / 2, y0, y1, z - depth, z, tone=1.0, skip="-z-y+y")
    for j in range(1, rows):
        y = y0 + (y1 - y0) * j / rows
        p.box(mat, x0, x1, y - bar / 2, y + bar / 2, z - depth, z - 0.008, tone=1.0, skip="-z-x+x")


def shoji(w, h, cols=3, rows=5, board=0.0):
    """One sliding paper screen, front +z, foot at the origin's middle; `board` = height of its wooden foot panel."""
    p, x = Part(3), w / 2
    for s in (-1, 1):
        p.box("Timber", *sorted((s * x, s * (x - 0.07))), 0, h, -0.06, 0.0, 0.01, skip="-z")
    p.box("Timber", -x + 0.07, x - 0.07, 0, 0.1, -0.06, -0.004, skip="-z")
    p.box("Timber", -x + 0.07, x - 0.07, h - 0.08, h, -0.06, -0.004, skip="-z")
    foot = 0.1
    if board:
        p.box("Deck", -x + 0.07, x - 0.07, 0.1, board, -0.05, -0.03, skip="-z")
        p.box("Timber", -x + 0.07, x - 0.07, board, board + 0.06, -0.06, -0.004, skip="-z")
        foot = board + 0.06
    p.sheet("Paper", [(-x + 0.07, foot, -0.045), (x - 0.07, foot, -0.045), (x - 0.07, h - 0.08, -0.045), (-x + 0.07, h - 0.08, -0.045)])
    grid(p, "Timber", -x + 0.07, x - 0.07, foot, h - 0.08, -0.012, cols, rows, 0.028, 0.03)
    return p


def pillar():
    p = Part(5)
    p.box("Stone", -0.78, 0.78, 0, 0.14, -0.78, 0.78, 0.04)
    p.lathe("Stone", 0, 0, [(0.14, 0.70), (0.24, 0.76), (0.36, 0.72), (0.46, 0.62)], 16)
    p.lathe("Bronze", 0, 0, [(0.46, 0.585), (1.12, 0.575), (1.14, 0.61), (1.22, 0.61), (1.24, 0.57)], 16, caps=False)
    for i in range(8):
        a = (i + 0.5) * math.tau / 8
        p.lathe("Bronze", math.cos(a) * 0.575, math.sin(a) * 0.575, [(0.72, 0.0), (0.76, 0.05), (0.84, 0.05), (0.88, 0.0)], 6, caps=False)
    p.lathe("Lacquer", 0, 0, [(1.24, 0.555), (5.0, 0.55), (13.4, 0.50)], 16, caps=False, tone=1.0)
    for y in (3.28, 9.55):
        p.lathe("Bronze", 0, 0, [(y, 0.55), (y + 0.02, 0.585), (y + 0.14, 0.585), (y + 0.16, 0.55)], 16, caps=False)
    return p


def bracket(reach=1.5):
    """Bearing block, two crossed arms with curved undersides and small blocks on them; stands on a post top."""
    p = Part(6)
    p.lathe("Timber", 0, 0, [(0.0, 0.34), (0.16, 0.34), (0.34, 0.5), (0.5, 0.5)], 4)
    for yaw in (0, 90):
        arm = Part(7)
        a = reach / 2
        arm.extrude("Timber", [(-a, 0.86), (-a, 0.7), (-a * 0.82, 0.56), (-a * 0.5, 0.48), (a * 0.5, 0.48), (a * 0.82, 0.56), (a, 0.7), (a, 0.86)], "z", -0.15, 0.15, grain=0)
        for x in (-a * 0.82, 0.0, a * 0.82):
            arm.lathe("Timber", x, 0, [(0.86, 0.15), (0.93, 0.15), (1.02, 0.21), (1.1, 0.21)], 4)
        p.add(arm, yaw=yaw)
    return p


def nose(p, mat, at, way, h=0.42, w=0.3, length=0.75):
    """Carved beam end sticking out of a pillar at `at`, pointing along `way` ("x" or "z", signed length)."""
    s = 1 if length > 0 else -1
    t = abs(length)
    o = [(0, h / 2), (t * 0.75, h / 2), (t, h * 0.28), (t * 0.92, -h * 0.05), (t * 0.62, -h * 0.12), (t * 0.5, -h * 0.42), (t * 0.25, -h / 2), (0, -h / 2)]
    if way == "x":
        p.extrude(mat, [(at[0] + s * a, at[1] + b) for a, b in o], "z", at[2] - w / 2, at[2] + w / 2, grain=0)
    else:
        p.extrude(mat, [(at[2] + s * a, at[1] + b) for a, b in o], "x", at[0] - w / 2, at[0] + w / 2, grain=2)


# ------------------------------------------------------------------ floors

def floors():
    p = Part(11)
    f, e = L.FLOOR, 7.0
    flat = lambda x0, x1, z0, z1, y=0.0: [(x0, y, z1), (x1, y, z1), (x1, y, z0), (x0, y, z0)]
    for x0, x1, z0, z1 in ((-f, f, -f, -e), (-f, f, e, f), (-f, -e, -e, e), (e, f, -e, e)):
        p.sheet("Floor", flat(x0, x1, z0, z1))
    p.sheet("Emblem", flat(-e, e, -e, e), [(0, 0), (1, 0), (1, 1), (0, 1)])
    # dark flush sill round the fighting floor, boards under the pillar line, then mats
    for a, b, mat in ((f, f + 0.42, "Timber"), (f + 0.42, 21.75, "Deck")):
        for s in (-1, 1):
            p.box(mat, *sorted((s * a, s * b)), -0.1, 0.015 if mat == "Timber" else 0.0, -b, b, 0.0, 1.0, skip="-y", grain=2)
            p.box(mat, -a, a, -0.1, 0.015 if mat == "Timber" else 0.0, *sorted((s * a, s * b)), 0.0, 1.0, skip="-y", grain=0)
    m, n = 21.75, 29.25
    mats = [(-n, -m, -n, n), (m, n, -n, n), (-m, m, m, n), (-m, -13.0, -n, -m), (13.0, m, -n, -m), (-13.0, 13.0, -23.0, -m)]
    for x0, x1, z0, z1 in mats:
        c = flat(x0, x1, z0, z1, 0.005)
        p.sheet("Tatami", c, [((x + n) / 6, (z + n) / 6) for x, _, z in c])
    for s in (-1, 1):
        p.box("Deck", *sorted((s * n, s * H)), -0.1, 0.012, -H, H, 0.0, 1.0, skip="-y", grain=2)
        p.box("Deck", -n, n, -0.1, 0.012, *sorted((s * n, s * H)), 0.0, 1.0, skip="-y", grain=0)
    # doorway sills through the 1 m walls
    for s in (-1, 1):
        for z in L.DOORS:
            p.box("Deck", *sorted((s * H, s * (H + 1))), -0.1, 0.01, z - 2, z + 2, skip="-y", grain=2)
    p.box("Deck", -6, 6, -0.1, 0.01, H, H + 1, skip="-y", grain=0)
    return p


def kamiza():
    p = Part(12)
    w, z0, z1, y = L.DAIS
    p.box("Stone", -w - 0.12, w + 0.12, 0, 0.22, z0, z1 + 0.12, 0.03)
    p.box("Timber", -w, w, 0.22, y - 0.16, z0, z1, tone=0.8)
    for i in range(13):                                            # panelled front, open where the steps are
        x = -w + 1 + i * 2.0
        if abs(x) > L.DAIS_STEPS[0]:
            p.box("Lacquer", x - 0.86, x + 0.86, 0.34, y - 0.28, z1 - 0.05, z1 + 0.03, 0.02, tone=0.95)
    p.box("Timber", -w - 0.1, w + 0.1, y - 0.16, y - 0.012, z0, z1 + 0.1, 0.025, tone=0.95)
    p.sheet("Deck", [(-w, y, z1), (w, y, z1), (w, y, z0), (-w, y, z0)])
    sw, run = L.DAIS_STEPS
    for i in range(4):
        top = y - (i + 1) * 0.25 + 0.125
        a, b = z1 + i * run / 4, z1 + (i + 1) * run / 4
        p.box("Deck", -sw, sw, 0, top, a - 0.02, b, 0.02, tone=1.0 - 0.03 * i, grain=0)
        p.box("Bronze", -sw, sw, top - 0.06, top + 0.004, b - 0.05, b + 0.012, 0.01)
    for s in (-1, 1):
        p.extrude("Timber", [(z1, 0), (z1 + run + 0.25, 0), (z1 + run + 0.25, 0.22), (z1 + 0.1, y + 0.1), (z1, y + 0.1)], "x", s * sw, s * (sw + 0.3), grain=2)
    return p


# ------------------------------------------------------------------ gallery

def rail_run(length):
    """Railing along +x from the origin: posts with bronze caps, three rails and short struts."""
    p = Part(21)
    count = max(1, round(length / 2.0))
    p.box("Timber", 0, length, 0.06, 0.18, -0.07, 0.07, 0.015)
    p.box("Lacquer", 0, length, 0.52, 0.61, -0.04, 0.04, 0.012)
    p.sweep("Lacquer", [(0, 0.96, 0), (length / 2, 0.96, 0), (length, 0.96, 0)], 0.062, 8, 1.0)
    for i in range(count + 1):
        x = length * i / count
        end = i in (0, count)
        r = 0.085 if end else 0.06
        p.box("Lacquer", x - r, x + r, 0, 1.08 if end else 0.92, -r, r, 0.015, tone=0.95)
        if end:
            p.lathe("Bronze", x, 0, [(1.08, 0.1), (1.12, 0.1), (1.13, 0.06), (1.18, 0.09), (1.25, 0.085), (1.31, 0.03), (1.35, 0.0)], 8, caps=False)
    for i in range(count):
        x = length * (i + 0.5) / count
        p.box("Timber", x - 0.045, x + 0.045, 0.18, 0.52, -0.035, 0.035)
    return p


def gallery():
    p = Part(22)
    y0, y1 = L.GALLERY_Y - L.SLAB, L.GALLERY_Y
    runs = [("z", s, L.GALLERY_N, N) for s in (-1, 1)] + [("x", 1, -N, N)]
    for axis, s, a, b in runs:
        def put(mat, d0, d1, lo, hi, t0, t1, bevel=0.0, tone=None, grain=None):
            x = sorted((s * d0, s * d1))
            if axis == "z":
                p.box(mat, *x, lo, hi, t0, t1, bevel, tone, grain=grain)
            else:
                p.box(mat, t0, t1, lo, hi, d0, d1, bevel, tone, grain=grain)
        put("Lacquer", N - 0.34, N - 0.18, y0 + 0.02, y1 + 0.04, a, b, 0.02, 1.0)                  # painted edge board
        put("Bronze", N - 0.37, N - 0.33, y0 + 0.2, y0 + 0.28, a, b)
        put("Timber", N - 0.18, N + 0.3, y0 - 0.55, y0 + 0.3, a, b, 0.03)                          # girder
        steps = round((b - a) / 1.5)
        for i in range(steps):
            t = a + (i + 0.5) * (b - a) / steps
            put("Timber", N + 0.3, H, y0 - 0.26, y0, t - 0.11, t + 0.11, tone=1.0, grain=0 if axis == "z" else 2)
    for x0, x1, z0, z1, along in ((N - 0.2, H, L.GALLERY_N, H, "z"), (-H, -N + 0.2, L.GALLERY_N, H, "z"), (-N + 0.2, N - 0.2, N - 0.2, H, "x")):
        for y, mat in ((y1, "Deck"), (y0, "Ceiling")):
            c = [(x0, y, z1), (x1, y, z1), (x1, y, z0), (x0, y, z0)]
            uv = [((q[0], q[2]) if along == "z" else (q[2], q[0])) for q in c]
            uv = [(u / 3.0, v / 3.0) for u, v in uv]
            p.sheet(mat, c if y == y1 else c[::-1], uv if y == y1 else uv[::-1])
    for s in (-1, 1):                                              # the north ends, where the stairs arrive
        p.box("Timber", *sorted((s * (N - 0.34), s * H)), y0 - 0.3, y1 - 0.01, L.GALLERY_N - 0.12, L.GALLERY_N + 0.1, 0.02)
        for z in (27.0, 25.5, 24.0, 22.5):                         # corner joists
            p.box("Timber", *sorted((s * N, s * H)), y0 - 0.26, y0, z - 0.11, z + 0.11, tone=1.0)
    for axis, fixed, a, b in L.railing_runs():
        ends = [0.62 if (abs(q) in L.PILLARS_SIDE or -q in L.PILLARS_SIDE) and axis == "z" or (axis == "x" and abs(q) in (9, 15, 21) and fixed == N) else 0.1 for q in (a, b)]
        run = rail_run(b - a - sum(ends))
        p.add(run, (fixed, y1, b - ends[1]) if axis == "z" else (a + ends[0], y1, fixed), 90 if axis == "z" else 0)
    return p


def stair():
    """The east stair in its own frame: foot at the origin, climbing +z, 4 m wide."""
    p = Part(23)
    _, _, foot, top = L.STAIR
    run, rise = top - foot, L.GALLERY_Y
    w = (L.STAIR[1] - L.STAIR[0]) / 2
    n = 16
    for i in range(n):
        y = rise * (i + 1) / n - rise / n / 2
        z = run * i / n
        p.box("Deck", -w + 0.16, w - 0.16, y - 0.07, y, z - 0.05, z + run / n + 0.02, 0.015, grain=0)
        p.sheet("Timber", [(w - 0.16, y - rise / n, z), (-w + 0.16, y - rise / n, z), (-w + 0.16, y - 0.05, z), (w - 0.16, y - 0.05, z)], tone=0.8)
    k = rise / run
    for s in (-1, 1):
        x = sorted((s * w, s * (w - 0.16)))
        p.extrude("Timber", [(-0.45, 0), (0.1, 0), (run, rise - 0.5), (run, rise + 0.16), (-0.2, 0.16)], "x", *x, grain=2)
        p.extrude("Deck", [(0.55, 0), (run, 0), (run, rise - 0.5)], "x", s * (w - 0.05), s * (w - 0.1), grain=1)     # boarded side
        for i in range(1, 4):
            z = run * i / 4
            p.box("Timber", s * (w - 0.08) - 0.06, s * (w - 0.08) + 0.06, 0, k * z - 0.2, z - 0.07, z + 0.07)
        x = s * (w - 0.08)
        for h, mat, r in ((0.62, "Lacquer", 0.045), (1.06, "Lacquer", 0.062)):
            p.sweep(mat, [(x, h, 0), (x, h + rise / 2, run / 2), (x, h + rise, run)], r, 8, 1.0)
        for i in range(5):
            z = run * i / 4
            end = i in (0, 4)
            r = 0.09 if end else 0.06
            y = k * z
            p.box("Lacquer", x - r, x + r, y, y + (1.2 if end else 1.04), z - r, z + r, 0.015, tone=0.95)
            if end:
                p.lathe("Bronze", x, z, [(y + 1.2, 0.105), (y + 1.24, 0.105), (y + 1.25, 0.06), (y + 1.31, 0.095), (y + 1.38, 0.09), (y + 1.45, 0.03), (y + 1.49, 0.0)], 8, caps=False)
    return p


# ------------------------------------------------------------------ walls

def boards_panel(p, x0, x1, y0, y1, z=0.0):
    p.box("Deck", x0, x1, y0, y1, z - 0.06, z, skip="-z-x+x-y+y", grain=1, tone=0.95)


def wall_bay(kind, top=8.3, w=6.0, back=-0.5):
    """A 6 m bay of the outer wall, facing +z, foot at the origin's middle. Two storeys; `kind`: plain, window, door."""
    p, x = Part(31), w / 2
    p.box("Timber", -x - 0.2, -x + 0.2, 0, top, back, 0.14, 0.03)                                  # its left post
    a, b = -x + 0.2, x - 0.2
    plaster = lambda x0, x1, y0, y1: p.box("Plaster", x0, x1, y0, y1, back, 0.0, skip="-x+x-y+y", tone=1.0)
    rail = lambda x0, x1, y0, y1, d=0.07, mat="Timber": p.box(mat, x0, x1, y0, y1, back, d, 0.015, tone=1.0)
    holes = [(a, b)]
    if kind == "door":
        holes = [(a, -2.0), (2.0, b)]
        for s in (-1, 1):
            p.box("Timber", *sorted((s * 2.0, s * 2.22)), 0, L.DOOR_H + 0.22, back - 0.02, 0.16, 0.02)
        rail(-2.22, 2.22, L.DOOR_H, L.DOOR_H + 0.24, 0.17)
        plaster(-2.0, 2.0, L.DOOR_H + 0.24, 3.8)
    for x0, x1 in holes:
        rail(x0, x1, 0, 0.22, 0.09)
        boards_panel(p, x0, x1, 0.22, 1.1)
        rail(x0, x1, 1.1, 1.22)
        if kind == "window":
            n = 4
            for i in range(n):
                p.add(shoji((b - a) / n, 1.76, 3, 4), (a + (i + 0.5) * (b - a) / n, 1.22, 0.02 - 0.05 * (i % 2)))
        else:
            plaster(x0, x1, 1.22, 2.98)
        rail(x0, x1, 2.98, 3.16, 0.1)
        plaster(x0, x1, 3.16, 3.8)
    rail(a, b, 3.8, 4.5, 0.12)
    rail(a, b, 4.5, 4.72, 0.09)
    boards_panel(p, a, b, 4.72, 5.3)
    rail(a, b, 5.3, 5.42)
    for i in range(4):
        p.add(shoji((b - a) / 4, 1.6, 3, 4), (a + (i + 0.5) * (b - a) / 4, 5.42, 0.02 - 0.05 * (i % 2)))
    rail(a, b, 7.02, 7.2, 0.1)
    plaster(a, b, 7.2, top + 0.2)
    return p


def outer_walls():
    """(inside walls, outside face of the entrance front)."""
    inside, front = Part(32), Part(33)
    bays = {k: wall_bay(k) for k in ("plain", "window", "door")}
    # Door bays are centred on the doors, so the bay grid of the long walls runs -30, -24 ... 30 minus half a bay.
    for s, yaw in ((-1, 90), (1, -90)):
        for i in range(9):
            z = -24.0 + 6.0 * i
            kind = "door" if z in L.DOORS else "plain" if z in (-24.0, 24.0) else "window"
            inside.add(bays[kind], (s * H, 0, z), yaw)
        for z in (-28.5, 28.5):
            inside.add(wall_bay("plain", w=3.0), (s * H, 0, z), yaw)
        inside.box("Timber", *sorted((s * (H - 0.2), s * (H + 0.4))), 0, 8.6, H - 0.2, H + 0.3, 0.03)
    # Entrance wall: solid bays left and right, the great door in the middle.
    for part, z, yaw in ((inside, H, 180), (front, H + 1.0, 0)):
        for i, x in enumerate((-27.0, -21.0, -15.0, -9.0, 9.0, 15.0, 21.0, 27.0)):
            part.add(bays["window" if i in (1, 3, 4, 6) else "plain"], (x, 0, z), yaw)
        w = 1 if yaw == 0 else -1
        for x in (-30.0, 30.0, -6.0, 6.0):
            part.box("Timber", x - 0.24, x + 0.24, 0, 8.4, z - w * 0.45, z + w * 0.2, 0.03)
        part.box("Timber", -5.8, 5.8, L.MAIN_DOOR[1], L.MAIN_DOOR[1] + 0.8, z - w * 0.45, z + w * 0.16, 0.04)
        upper = Part(34)
        upper.box("Timber", -5.8, 5.8, 4.7, 4.9, -0.4, 0.09, 0.015)
        upper.box("Timber", -5.8, 5.8, 7.02, 7.2, -0.4, 0.1, 0.015)
        upper.box("Plaster", -5.8, 5.8, 7.2, 8.5, -0.4, 0.0, tone=1.0)
        for i in range(8):
            upper.add(shoji(11.6 / 8, 2.12, 3, 5), (-5.8 + (i + 0.5) * 11.6 / 8, 4.9, 0.02 - 0.05 * (i % 2)))
        part.add(upper, (0, 0, z), yaw)
    # The great door: two leaves slid open on each side, seen from both sides.
    leaf = shoji(1.7, 3.8, 4, 6, 0.9)
    for s in (-1, 1):
        for k in range(2):
            x = s * (5.1 - 0.35 * k)
            front.add(leaf, (x, 0.02, H + 0.62 + 0.12 * k), 0)
            inside.add(leaf, (x, 0.02, H + 0.5 + 0.12 * k), 180)
    return inside, front


def nave_bay():
    """6 m of the nave's upper wall facing +z: beam, plaster frieze with a carved strut, high window, wall plate."""
    p, paper = Part(41), Part(42)
    t = -0.6
    p.box("Timber", -3, 3, L.HEAD_Y, 10.5, t - 0.05, 0.16, 0.03)
    p.box("Plaster", -3, 3, 10.5, 11.1, t + 0.05, -0.05, tone=1.0, skip="-x+x-y+y")
    p.extrude("Timber", [(-0.95, 10.5), (-0.7, 10.72), (-0.3, 10.86), (-0.2, 11.1), (0.2, 11.1), (0.3, 10.86), (0.7, 10.72), (0.95, 10.5), (0.45, 10.5), (0.22, 10.66), (-0.22, 10.66), (-0.45, 10.5)],
              "z", -0.05, 0.06, grain=0)
    p.box("Timber", -3, 3, 11.1, 11.28, t - 0.03, 0.12, 0.02)
    p.box("Timber", -3, 3, 13.45, 13.6, t - 0.03, 0.1, 0.02)
    p.box("Plaster", -3, 3, 13.6, 13.8, t + 0.05, -0.05, tone=1.0, skip="-x+x-y+y")
    p.box("Timber", -3, 3, 13.75, 14.4, t - 0.12, 0.3, 0.04)
    for x in (-0.9, 0.9):
        p.box("Timber", x - 0.09, x + 0.09, 11.28, 13.45, -0.42, 0.04, 0.015)
    for x0, x1 in ((-2.5, -0.99), (-0.81, 0.81), (0.99, 2.5)):
        for i in range(1, 4):
            x = x0 + (x1 - x0) * i / 4
            p.box("Timber", x - 0.03, x + 0.03, 11.28, 13.45, -0.26, -0.2, tone=1.0, skip="-y+y")
        for y in (11.95, 12.75):
            p.box("Timber", x0, x1, y - 0.03, y + 0.03, -0.25, -0.21, tone=1.0, skip="-x+x")
        paper.sheet("Paper", [(x0, 11.28, -0.3), (x1, 11.28, -0.3), (x1, 13.45, -0.3), (x0, 13.45, -0.3)], both=True)
    return p, paper


def nave_walls():
    p, paper = Part(43), Part(44)
    bay, sheet = nave_bay()
    spots = [((s * N, 0, z), -s * 90) for s in (-1, 1) for z in range(-18, 19, 6)] + [((float(x), 0, N), 180) for x in range(-18, 19, 6)]
    spots += [((s * N, 0, -24.0), -s * 90) for s in (-1, 1)]
    for at, yaw in spots:
        p.add(bay, at, yaw), paper.add(sheet, at, yaw)
    for s in (-1, 1):                                              # last half bay against the north wall
        for y0, y1, mat, d in ((L.HEAD_Y, 10.5, "Timber", 0.16), (10.5, 13.75, "Plaster", -0.05), (13.75, 14.4, "Timber", 0.3)):
            p.box(mat, *sorted((s * (N - d), s * (N + 0.55))), y0, y1, -30, -27, tone=1.0)
        p.box("Timber", s * N - 0.3, s * N + 0.3, L.HEAD_Y - 0.4, 14.3, -27.3, -26.7, 0.03)
    post = pillar()
    for s in (-1, 1):
        for z in L.PILLARS_SIDE:
            p.add(post, (s * N, 0, z), 22.5 * (hash((s, z)) % 4))
    for x in L.PILLARS_SOUTH:
        p.add(post, (x, 0, N))
    for x in L.PILLARS_NORTH:
        p.add(post, (x, 0, -N))
    for x in (-3.0, 3.0):                                          # short hanging posts where the entrance bay stays open
        p.box("Lacquer", x - 0.3, x + 0.3, L.HEAD_Y - 0.55, 13.8, N - 0.3, N + 0.3, 0.04)
        p.lathe("Bronze", x, N, [(L.HEAD_Y - 0.75, 0.0), (L.HEAD_Y - 0.66, 0.16), (L.HEAD_Y - 0.55, 0.3)], 4, caps=False)
    for s in (-1, 1):                                              # beam noses through the pillars at gallery height
        for z in L.PILLARS_SIDE:
            nose(p, "Timber", (s * (N - 0.45), 3.72, z), "x", length=-s * 0.8)
            nose(p, "Timber", (s * (N - 0.4), 10.2, z), "x", length=-s * 0.85)
    for x in L.PILLARS_SOUTH:
        nose(p, "Timber", (x, 3.72, N - 0.45), "z", length=-0.8)
        nose(p, "Timber", (x, 10.2, N - 0.4), "z", length=-0.85)
    return p, paper


def roofline(x):
    """Underside of the whole roof at `x`, lantern included."""
    return inner_y(x) if x >= LANTERN_X else 24.6 + (LANTERN_X - x) * 0.471


def gable(p, paper, z, way, window):
    """The triangle above the wall plate at `z`, facing `way` (+1 south, -1 north): studs, plaster and one wide window."""
    y0 = 14.4
    wx, wy0, wy1 = window
    corners = [(LANTERN_X, inner_y(LANTERN_X)), (LANTERN_X, 24.6)]
    away = np.array([0, 18, z - way * 50])
    for s in (-1, 1):
        edge = [(N + 0.3, y0), (wx, y0), (wx, roofline(wx)), *([] if wx > LANTERN_X else corners[::-1]), (N + 0.3, inner_y(N + 0.3))]
        p.polys("Plaster", [[(s * x, y, z) for x, y in edge]], tone=1.0, centre=away)
    right = [(wx, roofline(wx)), *(corners if wx > LANTERN_X else [])]
    over = [(-wx, wy1), (wx, wy1), *right, (0.0, 27.05), *[(-x, y) for x, y in right[::-1]]]
    p.polys("Plaster", [[(x, y, z) for x, y in over], [(x, y, z) for x, y in ((-wx, y0), (wx, y0), (wx, wy0), (-wx, wy0))]], tone=1.0, centre=away)
    d = sorted((z, z + way * 0.22))
    for x in (0.0, 5.2, 10.5, 15.5):
        for s in ((-1, 1) if x else (1,)):
            lo, hi = y0, roofline(x)
            spans = [(lo, wy0), (wy1, hi)] if x < wx - 0.1 else [(lo, hi)]
            for a, b in spans:
                p.box("Timber", s * x - 0.2, s * x + 0.2, a, b, *d, 0.03)
    for y in (wy0 - 0.16, wy1 + 0.16):
        reach = min(N, N + 0.3 - (y - EAVE_Y) / SLOPE) if y > EAVE_Y else N
        p.box("Timber", -reach, reach, y - 0.17, y + 0.17, *sorted((z, z + way * 0.28)), 0.03)
    for i in range(int(wx * 2 / 0.42) + 1):
        x = -wx + i * 0.42
        p.box("Timber", x - 0.045, x + 0.045, wy0, wy1, *sorted((z + way * 0.02, z + way * 0.12)), tone=1.0)
    p.box("Timber", -wx, wx, (wy0 + wy1) / 2 - 0.05, (wy0 + wy1) / 2 + 0.05, *sorted((z, z + way * 0.1)), tone=1.0)
    paper.sheet("Paper", [(-wx, wy0, z), (wx, wy0, z), (wx, wy1, z), (-wx, wy1, z)], both=True)


def north_wall():
    """Behind the kamiza: tall framed plaster panels on a boarded foot, up to the gable."""
    p, paper = Part(51), Part(52)
    z = -H
    posts = (-30.0, -27.0, -21.0, -15.0, -5.6, 5.6, 15.0, 21.0, 27.0, 30.0)
    for x in posts:
        p.box("Lacquer" if abs(x) == 5.6 else "Timber", x - 0.28, x + 0.28, 0, 14.4 if abs(x) < 22 else 10.0, z - 0.2, z + 0.24, 0.035)
    for a, b in zip(posts, posts[1:]):
        x0, x1 = a + 0.28, b - 0.28
        high = 14.4 if max(abs(a), abs(b)) < 22 else 10.7
        middle = abs(a + b) < 1
        p.box("Plaster", x0, x1, 1.6, high, z - 0.3, z, tone=0.97 if not middle else 0.9, skip="-x+x")
        boards_panel(p, x0, x1, 0, 1.6, z + 0.05)
        for y in (1.6, 4.3, 9.9):
            if y < high and not middle:
                p.box("Timber", x0, x1, y - 0.12, y + 0.12, z - 0.1, z + 0.13, 0.02)
    p.box("Timber", -N, N, 13.75, 14.45, z - 0.2, z + 0.36, 0.04)
    gable(p, paper, z, 1, (4.6, 16.4, 18.9))
    return p, paper


# ------------------------------------------------------------------ the open roof, from inside

def roof_frame():
    """Trusses, purlins and rafters."""
    p = Part(61)
    truss = Part(62)
    y = 15.05
    camber = [(-N - 0.2, y), (-14.0, y + 0.22), (-7.0, y + 0.4), (7.0, y + 0.4), (14.0, y + 0.22), (N + 0.2, y)]
    for (x0, a), (x1, b) in zip(camber, camber[1:]):
        truss.extrude("Timber", [(x0, a - 0.52), (x1, b - 0.52), (x1, b + 0.52), (x0, a + 0.52)], "z", -0.34, 0.34, tone=1.0, caps=False, grain=0)
        for s in (-1, 1):
            q = [(x0, a - 0.52, s * 0.34), (x1, b - 0.52, s * 0.34), (x1, b + 0.52, s * 0.34), (x0, a + 0.52, s * 0.34)]
            truss.sheet("Timber", q if s > 0 else q[::-1], [(0.1, x0 / 2.4), (0.1, x1 / 2.4), (0.53, x1 / 2.4), (0.53, x0 / 2.4)] if s > 0 else [(0.53, x0 / 2.4), (0.53, x1 / 2.4), (0.1, x1 / 2.4), (0.1, x0 / 2.4)])
    for s in (-1, 1):
        truss.box("Bronze", s * 10.5 - 0.5, s * 10.5 + 0.5, y - 0.24, y + 0.86, -0.37, 0.37, 0.02)
        truss.box("Timber", s * 10.5 - 0.27, s * 10.5 + 0.27, y + 0.8, 19.5, -0.27, 0.27, 0.03)
        truss.add(bracket(1.3), (s * 10.5, 18.62, 0), scale=0.8)
        truss.box("Timber", s * LANTERN_X - 0.22, s * LANTERN_X + 0.22, 19.4, 22.3, -0.22, 0.22, 0.03)
        truss.beam("Timber", (s * (N + 0.2), inner_y(N + 0.2) - 0.42, 0), (s * LANTERN_X, inner_y(LANTERN_X) - 0.42, 0), 0.4, 0.5, 0.03, 1.0)
        truss.beam("Timber", (s * 13.6, 15.7, 0), (s * 10.6, 18.2, 0), 0.26, 0.3, 0.02)
    truss.box("Timber", -11.0, 11.0, 19.0, 19.75, -0.27, 0.27, 0.04, 1.0)
    truss.box("Timber", -LANTERN_X - 0.4, LANTERN_X + 0.4, 21.95, 22.45, -0.22, 0.22, 0.03, 1.0)
    truss.extrude("Timber", [(-1.3, 19.75), (-0.9, 20.1), (-0.35, 20.3), (-0.22, 21.0), (0.22, 21.0), (0.35, 20.3), (0.9, 20.1), (1.3, 19.75)], "z", -0.18, 0.18, grain=0)
    truss.box("Timber", -0.2, 0.2, 21.0, 26.6, -0.2, 0.2, 0.03)
    for z in TRUSSES:
        p.add(truss, (0, 0, z))
    arm = bracket(1.7)
    for s in (-1, 1):
        for z in L.PILLARS_SIDE[:-1]:
            p.add(arm, (s * (N - 0.42), 13.4, z), scale=0.92)
        for x, w in ((16.0, 0.34), (10.5, 0.42), (LANTERN_X, 0.42)):
            p.beam("Timber", (s * x, inner_y(x) - 0.28, -H), (s * x, inner_y(x) - 0.28, N), w, w, 0.03, 1.0)
        for i in range(56):
            z = -H + 0.45 + i * 0.92
            if z < N - 0.1:
                p.beam("Timber", (s * (N + 0.3), inner_y(N + 0.3) - 0.07, z), (s * LANTERN_X, inner_y(LANTERN_X) - 0.07, z), 0.11, 0.14, tone=1.05)
                p.beam("Timber", (s * (LANTERN_X + 0.1), 24.72, z), (s * 0.1, 26.95, z), 0.1, 0.12, tone=1.05)
    p.box("Timber", -0.16, 0.16, 26.6, 26.95, -H, N, 0.03, 1.0)
    # lantern: sill, posts and lattice
    for s in (-1, 1):
        x = sorted((s * (LANTERN_X - 0.14), s * (LANTERN_X + 0.14)))
        p.box("Timber", *x, 22.4, 22.75, -H, N, 0.03, 1.0)
        p.box("Timber", *x, 24.45, 24.75, -H, N, 0.03, 1.0)
        z = -H + 0.5
        while z < N:
            p.box("Timber", s * LANTERN_X - 0.04, s * LANTERN_X + 0.04, 22.75, 24.45, z - 0.04, z + 0.04, tone=1.0, skip="-y+y")
            z += 0.5
    return p


def roof_boards():
    """The boards seen from below; they are also what keeps the sun out."""
    p, paper = Part(63), Part(64)
    for s in (-1, 1):
        def strip(x0, y0, x1, y1, z0, z1):
            run = math.hypot(x1 - x0, y1 - y0)
            q = [(s * x0, y0, z0), (s * x1, y1, z0), (s * x1, y1, z1), (s * x0, y0, z1)]
            uv = [(0, z0 / 3.6), (run / 3.6, z0 / 3.6), (run / 3.6, z1 / 3.6), (0, z1 / 3.6)]
            p.sheet("Ceiling", q if s < 0 else q[::-1], uv if s < 0 else uv[::-1])
        strip(N + 0.6, inner_y(N + 0.6), LANTERN_X - 0.14, inner_y(LANTERN_X - 0.14), -H, N + 0.3)
        strip(LANTERN_X + 0.5, 24.6, 0.0, 27.05, -H, N + 0.3)
        q = [(s * LANTERN_X, 22.7, -H), (s * LANTERN_X, 22.7, N), (s * LANTERN_X, 24.5, N), (s * LANTERN_X, 24.5, -H)]
        paper.sheet("Paper", q, both=True)
        # aisle ceilings, mitred at the south corners
        q = [(s * N, L.CEIL_IN, -H), (s * H, L.CEIL_OUT, -H), (s * H, L.CEIL_OUT, H), (s * N, L.CEIL_IN, N)]
        uv = [(0, v / 3.6) if i in (0, 3) else (2.58, v / 3.6) for i, v in enumerate((-H, -H, H, N))]
        p.sheet("Ceiling", q if s > 0 else q[::-1], uv if s > 0 else uv[::-1])
    q = [(-N, L.CEIL_IN, N), (N, L.CEIL_IN, N), (H, L.CEIL_OUT, H), (-H, L.CEIL_OUT, H)]
    p.sheet("Ceiling", q, [(0, -N / 3.6), (0, N / 3.6), (2.58, H / 3.6), (2.58, -H / 3.6)])
    return p, paper


def aisle_rafters():
    p = Part(65)
    for s in (-1, 1):
        for i in range(60):
            z = -H + 0.6 + i * 1.0
            d = max(N, z)
            if d < H - 0.3:
                p.beam("Timber", (s * (d + (0 if d > N else -0.1)), L.ceil_y(d) - 0.09, z), (s * H, L.CEIL_OUT - 0.09, z), 0.13, 0.18, tone=1.0)
        p.beam("Timber", (s * N, L.CEIL_IN - 0.16, N), (s * H, L.CEIL_OUT - 0.16, H), 0.3, 0.36, 0.03)
        p.beam("Timber", (s * 25.5, L.ceil_y(25.5) - 0.3, -H), (s * 25.5, L.ceil_y(25.5) - 0.3, 25.5), 0.26, 0.28, 0.03)
    p.beam("Timber", (-25.5, L.ceil_y(25.5) - 0.3, 25.5), (25.5, L.ceil_y(25.5) - 0.3, 25.5), 0.26, 0.28, 0.03)
    for i in range(60):
        x = -29.4 + i * 1.0
        d = max(N, abs(x))
        if d < H - 0.3:
            p.beam("Timber", (x, L.ceil_y(d) - 0.09, d), (x, L.CEIL_OUT - 0.09, H), 0.13, 0.18, tone=1.0)
    return p


# ------------------------------------------------------------------ tiled roofs

def tiled(p, profile, axis, side, lo, hi, base=0.0, pitch=0.5, roll=0.105, under=True):
    """A tiled slope. `profile` = (distance out, height) points from the top edge to the eave; it faces `side` (+-1) along x
    (axis "x": the slope runs along z) or z (axis "z"). `lo`/`hi`(distance) give its ends along the other axis."""
    at = (lambda d, y, t: (base + side * d, y, t)) if axis == "x" else (lambda d, y, t: (t, y, base + side * d))
    prof = [np.asarray(q, float) for q in profile]
    run = 0.0
    turn = side > 0 if axis == "x" else side < 0
    for a, b in zip(prof, prof[1:]):
        step = float(np.linalg.norm(b - a))
        q = [at(*a, lo(a[0])), at(*a, hi(a[0])), at(*b, hi(b[0])), at(*b, lo(b[0]))]
        uv = [(lo(a[0]) / 3.2, -run / 3.2), (hi(a[0]) / 3.2, -run / 3.2), (hi(b[0]) / 3.2, -(run + step) / 3.2), (lo(b[0]) / 3.2, -(run + step) / 3.2)]
        p.sheet("Roof", q if turn else q[::-1], uv if turn else uv[::-1])
        if under:
            q = [(x, y - 0.24, z) for x, y, z in q]
            p.sheet("Timber", q[::-1] if turn else q, tone=0.9)
        run += step
    d1, y1 = prof[-1]
    # the eave: a dark board with a lit tile lip on it
    e = [at(d1, y1, lo(d1)), at(d1, y1, hi(d1)), at(d1, y1 - 0.24, hi(d1)), at(d1, y1 - 0.24, lo(d1))]
    p.sheet("Timber", e if turn else e[::-1], tone=1.0)
    count = int((hi(d1) - lo(d1)) / pitch)
    start = (lo(d1) + hi(d1)) / 2 - count * pitch / 2
    for i in range(count + 1):                                     # cover-tile rows
        t = start + i * pitch
        path = [q for q in prof if lo(q[0]) - 1e-6 <= t <= hi(q[0]) + 1e-6]
        k = len(prof) - len(path)
        if k and path:                                             # a hip cuts this row: start it on the hip line
            a, b = prof[k - 1], prof[k]
            f = [s for s in np.linspace(0, 1, 21) if lo(a[0] + (b[0] - a[0]) * s) <= t <= hi(a[0] + (b[0] - a[0]) * s)]
            path = [a + (b - a) * f[0]] + path if f else path
        path = [q for j, q in enumerate(path) if j == 0 or np.linalg.norm(q - path[j - 1]) > 1e-3]
        if len(path) < 2:
            continue
        rows, run = [], 0.0
        for j, q in enumerate(path):
            n = (path[min(j + 1, len(path) - 1)] - path[max(j - 1, 0)])
            n = np.array([-n[1], n[0]]) / np.linalg.norm(n)
            n = n if n[1] > 0 else -n
            run += np.linalg.norm(q - path[j - 1]) if j else 0
            rows.append(([at(*(q + n * h), t + w) for w, h in ((-roll, -0.01), (-roll * 0.62, roll * 0.82), (roll * 0.62, roll * 0.82), (roll, -0.01))], run))
        polys, uvs = [], []
        for (a, ra), (b, rb) in zip(rows, rows[1:]):
            for m in range(3):
                q = [a[m], a[m + 1], b[m + 1], b[m]]
                polys.append(q if turn else q[::-1])
                u = [(0.1 + m * 0.04, -ra / 1.6), (0.14 + m * 0.04, -ra / 1.6), (0.14 + m * 0.04, -rb / 1.6), (0.1 + m * 0.04, -rb / 1.6)]
                uvs.append(u if turn else u[::-1])
        p.polys("Roof", polys, uvs, tone=1.12)
        disc = [at(d1 + 0.03, y1 + 0.03 + math.sin(a) * roll * 1.12, t + math.cos(a) * roll * 1.12) for a in np.arange(8) * math.tau / 8]
        p.polys("Roof", [disc], [[(0.5, 0.52)] * 8], tone=1.3, centre=np.array(at(d1 - 1, y1, t)))


def ridge(p, a, b, w=0.5, h=0.75, ends=True):
    """Stacked ridge tiles from a to b with a rounded cap; onigawara shields close the ends."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    up = np.array([0, 1.0, 0])
    for k, (ww, y0, y1) in enumerate(((w, -0.1, h * 0.3), (w * 0.8, h * 0.3, h * 0.55), (w * 0.64, h * 0.55, h * 0.78))):
        p.beam("Roof", a + up * (y0 + y1) / 2, b + up * (y0 + y1) / 2, ww, y1 - y0, 0.03, 1.1 - 0.08 * k)
    p.sweep("Roof", [a + up * h * 0.86, (a + b) / 2 + up * h * 0.86, b + up * h * 0.86], w * 0.3, 8, 1.15)
    if ends:
        for q, o in ((a, b), (b, a)):
            f = (q - o) / np.linalg.norm(q - o)
            yaw = math.degrees(math.atan2(f[0], f[2]))
            shield = Part(71)
            s = w * 1.05
            shield.extrude("Roof", [(-s, -0.15), (s, -0.15), (s * 1.08, h * 0.45), (s * 0.72, h * 0.62), (s * 0.8, h * 1.1), (s * 0.3, h * 1.18), (0, h * 1.75), (-s * 0.3, h * 1.18), (-s * 0.8, h * 1.1), (-s * 0.72, h * 0.62), (-s * 1.08, h * 0.45)],
                           "z", -0.1, 0.12, tone=1.15)
            shield.lathe("Roof", 0, 0, [(-0.02, 0.0), (0.0, s * 0.42), (0.07, s * 0.36), (0.09, 0.0)], 12, 1.35)
            for chunks in shield.chunks.values():                  # stand the boss up on the shield's face
                pts, uv, tone, counts = chunks[-1]
                chunks[-1] = (np.stack([pts[:, 0], h * 0.55 - pts[:, 2], 0.12 + pts[:, 1]], 1), uv, tone, counts)
            p.add(shield, q, yaw)


def roofs_outside():
    """(main roof sides without shadows, everything else)."""
    sun, rest = Part(72), Part(73)
    z0, z1 = -31.6, N + 2.0
    main = [(LANTERN_X - 0.1, 23.3), (9.0, 21.1), (14.0, 18.55), (19.0, 16.35), (N + 1.4, 15.05), (N + 3.0, 14.65), (N + 3.5, 14.66)]
    top = [(0.0, 27.75), (2.4, 26.45), (5.0, 25.25), (7.2, 24.55), (7.6, 24.56)]
    for s in (-1, 1):
        tiled(sun, main, "x", s, lambda d: z0, lambda d: z1)
        tiled(rest, top, "x", s, lambda d: z0, lambda d: z1 + 0.4)
    ridge(rest, (0, 27.7, z0), (0, 27.7, z1 + 0.5), 0.7, 1.0)
    aisle = [(OUT_IN, 11.35), (25.5, 10.15), (29.5, 9.05), (32.4, 8.5), (OUT_EAVE, 8.46)]
    lo, hi = (lambda d: z0), (lambda d: d)
    for s in (-1, 1):
        tiled(sun if s > 0 else rest, aisle, "x", s, lo, hi)
        path = [(s * d, y + 0.16, d) for d, y in aisle]
        for a, b in zip(path, path[1:]):
            rest.beam("Roof", a, b, 0.42, 0.42, 0.05, 1.1)
        rest.sweep("Roof", [(x, y + 0.26, z) for x, y, z in path], 0.13, 8, 1.2)
    tiled(rest, aisle, "z", 1, lambda d: -d, lambda d: d)
    # rafters under the entrance eave
    for i in range(110):
        x = -32.7 + i * 0.6
        rest.beam("Timber", (x, 8.55, 31.0), (x, 8.12, 33.15), 0.12, 0.15, tone=1.1)
    # south gable: barge boards, studs, lattice and a hanging gegyo
    g = N + 0.62
    paper = Part(74)
    gable(rest, paper, g, 1, (7.4, 15.9, 18.6))
    for s in (-1, 1):
        for a, b in zip(main[:-1], main[1:]):
            rest.beam("Timber", (s * a[0], a[1] - 0.42, z1 + 0.02), (s * b[0], b[1] - 0.42, z1 + 0.02), 0.12, 0.62, 0.02, 1.0)
            rest.beam("Bronze", (s * a[0], a[1] - 0.68, z1 + 0.09), (s * b[0], b[1] - 0.68, z1 + 0.09), 0.06, 0.08)
        for a, b in zip(top[:-1], top[1:]):
            rest.beam("Timber", (s * a[0], a[1] - 0.36, z1 + 0.42), (s * b[0], b[1] - 0.36, z1 + 0.42), 0.12, 0.5, 0.02, 1.0)
    for x, y, z, k in ((0, 26.6, z1 + 0.5, 1.0), (-5.15, 22.4, z1 + 0.1, 0.8), (5.15, 22.4, z1 + 0.1, 0.8)):
        o = [(0, -1.5), (0.28, -1.05), (0.75, -0.95), (0.95, -0.55), (0.7, -0.2), (0.85, 0.15), (0.5, 0.4), (0, 0.5)]
        o += [(-a, b) for a, b in o[-2:0:-1]]
        rest.extrude("Timber", [(x + a * k, y + b * k) for a, b in o], "z", z, z + 0.12, tone=1.15)
        rest.box("Bronze", x - 0.14 * k, x + 0.14 * k, y - 0.4 * k, y - 0.12 * k, z + 0.1, z + 0.2, 0.03)
    # lantern front
    rest.box("Timber", -LANTERN_X - 0.1, LANTERN_X + 0.1, 22.3, 22.75, g, g + 0.3, 0.03)
    for i in range(23):
        x = -LANTERN_X + 0.2 + i * 0.44
        rest.box("Timber", x - 0.05, x + 0.05, 22.75, 24.6 + (LANTERN_X - abs(x)) * 0.42, g + 0.02, g + 0.14, tone=1.0)
    return sun, rest, paper


def training_hall():
    """The east side hall in its own frame: x 0 at its inner (door) wall, 10 m deep, z -20..20, 7 m high."""
    p = Part(81)
    x0, x1, z0, z1, h = L.TRAIN
    w = x1 - x0
    c = [(0, 0, z1), (w, 0, z1), (w, 0, z0), (0, 0, z0)]
    p.sheet("Floor", c)
    p.box("Timber", 0, w, -0.1, 0.03, z0, z0 + 0.3, skip="-y"), p.box("Timber", 0, w, -0.1, 0.03, z1 - 0.3, z1, skip="-y")
    p.sheet("Ceiling", [(0, h, z0), (w, h, z0), (w, h, z1), (0, h, z1)])
    bay = Part(82)
    x = 2.5
    bay.box("Timber", -x - 0.17, -x + 0.17, 0, h, -0.3, 0.13, 0.03)
    bay.box("Timber", -x, x, 0, 0.2, -0.2, 0.08, 0.015), boards_panel(bay, -x, x, 0.2, 1.3), bay.box("Timber", -x, x, 1.3, 1.42, -0.2, 0.07, 0.015)
    bay.box("Plaster", -x, x, 1.42, 3.4, -0.2, 0, tone=1.0), bay.box("Timber", -x, x, 3.4, 3.58, -0.2, 0.1, 0.015)
    for i in range(3):
        bay.add(shoji((2 * x - 0.34) / 3, 1.9, 3, 4), (-x + 0.17 + (i + 0.5) * (2 * x - 0.34) / 3, 3.6, 0.02))
    bay.box("Timber", -x, x, 5.5, 5.68, -0.2, 0.1, 0.015), bay.box("Plaster", -x, x, 5.68, h, -0.2, 0, tone=1.0)
    for i in range(8):
        p.add(bay, (w, 0, -17.5 + 5 * i), -90)
    for z, yaw in ((z0, 0), (z1, 180)):
        for i in range(2):
            p.add(bay, (2.5 + 5 * i, 0, z), yaw)
    for x, z in ((0, z0), (w, z0), (0, z1), (w, z1)):
        p.box("Timber", x - 0.2, x + 0.2, 0, h, z - 0.2, z + 0.2, 0.03)
    # the door wall: posts, boards and plaster between the three openings
    wall = Part(83)
    for a, b in ((-20, -14), (-10, -2), (2, 10), (14, 20)):
        n = max(1, round((b - a) / 4))
        for i in range(n):
            u0, u1 = a + (b - a) * i / n, a + (b - a) * (i + 1) / n
            wall.box("Timber", u0, u0 + 0.2, 0, h, -0.3, 0.12, 0.02), wall.box("Timber", u1 - 0.2, u1, 0, h, -0.3, 0.12, 0.02)
            boards_panel(wall, u0, u1, 0.2, 1.3), wall.box("Timber", u0, u1, 0, 0.2, -0.2, 0.08), wall.box("Timber", u0, u1, 1.3, 1.42, -0.2, 0.07)
            wall.box("Plaster", u0, u1, 1.42, h, -0.2, 0, tone=1.0)
    for d in L.DOORS:
        wall.box("Plaster", d - 2, d + 2, L.DOOR_H, h, -0.2, 0, tone=1.0), wall.box("Timber", d - 2.2, d + 2.2, L.DOOR_H, L.DOOR_H + 0.24, -0.3, 0.14, 0.02)
        for s in (-1, 1):                                          # lining of the 1 m doorway
            wall.box("Plaster", d + s * 2.0, d + s * 2.06, 0, L.DOOR_H, -1.0, 0.0, tone=0.95)
        wall.box("Timber", d - 2, d + 2, L.DOOR_H, L.DOOR_H + 0.05, -1.0, 0.0)
    wall.box("Timber", -20, 20, 3.86, 4.04, -0.2, 0.1, 0.015)
    p.add(wall, (0, 0, 0), 90)
    for i in range(9):                                             # tie beams, posts to a longitudinal beam
        z = z0 + 5 * i
        p.box("Timber", 0, w, h - 0.75, h - 0.2, z - 0.18, z + 0.18, 0.03)
    for x in (3.3, 6.7):
        p.box("Timber", x - 0.12, x + 0.12, h - 0.24, h, z0, z1, 0.02)
    # lean-to roof, tucked under the main eave
    slope = [(-0.4, 8.25), (5.0, 7.72), (w, 7.34), (w + 1.3, 7.26)]
    end = z1 + 0.9
    tiled(p, slope, "x", 1, lambda d: -end, lambda d: end)
    for s in (-1, 1):
        p.polys("Plaster", [[(0, h, s * z1), (w, h, s * z1), (w, 7.2, s * z1), (0, 8.1, s * z1)]], tone=1.0, centre=np.array([5, 7, 0]))
        for a, b in zip(slope, slope[1:]):
            p.beam("Timber", (a[0], a[1] - 0.2, s * end), (b[0], b[1] - 0.2, s * end), 0.12, 0.42, 0.02, 1.0)
    return p


def build():
    walls, front = outer_walls()
    nave, nave_paper = nave_walls()
    north, north_paper = north_wall()
    boards, lantern_paper = roof_boards()
    sun_roof, roofs, gable_paper = roofs_outside()
    papers = Part(90)
    for part in (nave_paper, north_paper, lantern_paper, gable_paper):
        papers.add(part)
    stairs = Part(91)
    one = stair()
    for s in (-1, 1):
        stairs.add(one, (s * (L.STAIR[0] + L.STAIR[1]) / 2, 0, L.STAIR[2]))
    south = Part(92)                                               # inside face of the south gable, over the gallery opening
    south_paper = Part(93)
    gable(south, south_paper, N, -1, (7.4, 15.9, 18.6))
    halls = {}
    hall = training_hall()
    halls["ART_HallEast"] = Part(94).add(hall, (L.TRAIN[0], 0, 0))
    halls["ART_HallWest"] = Part(95).add(hall, (-L.TRAIN[0], 0, 0), 180)
    return {"ART_Floor_NoShadow": floors(), "ART_Kamiza": kamiza(), "ART_Nave": nave, "ART_Walls": walls.add(south), "ART_WallNorth": north, "ART_Front": front,
            "ART_Gallery": gallery(), "ART_Stairs": stairs, "ART_Roof": roof_frame(), "ART_AisleRafters": aisle_rafters(), "ART_RoofBoards_Lid": boards,
            "ART_RoofSides_NoShadow": sun_roof, "ART_RoofTiles": roofs, "ART_Paper_NoShadow": papers, **halls}
