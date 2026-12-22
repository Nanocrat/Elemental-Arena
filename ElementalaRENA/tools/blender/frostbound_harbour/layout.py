"""Frostbound Harbour layout: every coordinate of the map (greybox.py builds from it), its checks and the plan.
Metres, x east, z south (north is up). Only one half is written down; turn() makes the other (half turn about 0,0).

Run (system Python): python tools/blender/frostbound_harbour/layout.py
  -> build/frostbound_harbour/layout_plan.png; exit code 1 if a check fails.
Brief: Documentation/03 - Gameplay Systems/Frostbound Harbour.md
"""
import math
import os
import sys
from collections import deque

# ------------------------------------------------------------------ layout (metres)


def turn(p):
    return (-p[0], -p[1])


def both(points):
    return list(points) + [turn(p) for p in points]


RIM = both([(-24, -35), (14, -35), (27, -30), (37, -16), (38, 4)])     # boundary, clockwise
DUEL = [(0, 17), (0, -17)]
FFA = [q for p in ((0, 17), (33, -11), (24, 25), (32, 10)) for q in (p, turn(p))]   # slots 1-2 opposite, 3-4 opposite ...
TEAM_A = [(0, 22), (6, 24), (-6, 24)]
TEAM_B = [turn(p) for p in TEAM_A]
SHOWCASE = (0, 11)                                                     # Water's select stage
SHOWCASE_CAMERA = (-1.55, 16.2)

# The ship's keel runs through 0,0; each half is the same block, turned.
KEEL = math.radians(8.5)
HULL_FROM, HULL_TO, HULL_HALF, DECK_Y = 12.0, 30.0, 3.5, 3.5
DECK_RAMP_RUN = 9.0                                                    # the snapped deck dips to the ice
PLANK_AT, PLANK_RUN, PLANK_W = 25.5, 8.0, 3.2                         # its raised edges take 0.7 of the width
DECK_GAP = (22.7, 25.7)                                                # opening in the north rail: a way to jump off
MAST, ANCHOR = (21.5, 2.7), (17.0, 9.2)                                # (along the keel, off it to the north)
CHAIN, REST_GAP, SWING_DEG, ANCHOR_HALF = 7.0, 0.7, 40.0, 0.9
GRAVITY, FIGHTER_H = 24.0, 1.8
GUSTS, GUST_SECONDS, GUST_PUSH = 3, 1.2, 4.0                            # push in m/s
WALK, BACKPEDAL = 6.5, 4.2                                             # character_movement.gd

# Thin ice: centre x, z, radii x, z. Two pairs; a pair always opens together.
SHEETS = {"A": (16.5, 13.0, 7.5, 5.5), "B": (25.0, -19.7, 5.0, 4.5)}
FLOES = {"A": [(13.6, 12.0, 1.7), (19.2, 14.0, 1.7)], "B": [(25.0, -19.7, 1.7)]}
BED, SHELF_RUN = 1.2, 2.4                                              # pool depth, and how far its sloping edge runs

QUAY = (-20.0, 8.0, -35.0, -27.0, 2.5)                                 # x0, x1, z0, z1, height (north; turned: breakwater)
QUAY_STAIRS = (-20.0, -16.0, 5.0)                                      # x0, x1, run south from the quay's front
QUAY_WALL = (6.5, 10.5)                                                # behind the quay: height at its face, and 3 m back (a steep roof)
QUAY_RAMP = (-33.0, -29.0, 6.0)                                        # z0, z1, run east from the quay's end
WAIST = (7.0, -6.0, 0.8, 2.2, 1.1)                                     # pressure ridges: x, z, half x, half z, height
TALL = (5.0, 9.0, 0.6, 1.6, 2.4)
LIGHTHOUSE = (19.0, -39.5)                                             # outside the rim: looks only

# Colours the note proposes, and today's effect colours (scripts/vfx/element_fx.gd, sRGB as written there).
FLOOR, SNOW_SHADE, WATER = "#4C626D", "#B4B8C6", "#10242E"
EFFECTS = {"Water": (0.35, 0.75, 1.0), "Air": (0.85, 0.97, 1.0), "Lightning": (0.62, 0.6, 1.0)}
OLD_FLOOR = (0.8, 0.85, 0.92)                                          # harbor_builder.gd's snow


def keel(along, north):
    """A point beside the east half: metres out from 0,0 along the keel, metres to its north."""
    c, s = math.cos(KEEL), math.sin(KEEL)
    return (along * c - north * s, -along * s - north * c)


HULL = [keel(HULL_FROM, HULL_HALF), keel(27, HULL_HALF), keel(HULL_TO, 2), keel(HULL_TO, -2), keel(27, -HULL_HALF), keel(HULL_FROM, -HULL_HALF)]
DECK_RAMP = [keel(HULL_FROM, HULL_HALF), keel(HULL_FROM + DECK_RAMP_RUN, HULL_HALF),
             keel(HULL_FROM + DECK_RAMP_RUN, -HULL_HALF), keel(HULL_FROM, -HULL_HALF)]
PLANK = [keel(PLANK_AT + s * PLANK_W / 2, -HULL_HALF - r) for s, r in ((-1, 0), (1, 0), (1, PLANK_RUN), (-1, PLANK_RUN))]
MAST_AT, ANCHOR_AT = keel(*MAST), keel(*ANCHOR)
ANCHOR_REACH = CHAIN * math.sin(math.radians(SWING_DEG)) + ANCHOR_HALF


def rect(x0, x1, z0, z1):
    return [(x0, z0), (x1, z0), (x1, z1), (x0, z1)]


def box(piece):
    x, z, hx, hz = piece[:4]
    return rect(x - hx, x + hx, z - hz, z + hz)


def ellipse(sheet, n=48, grow=0.0):
    x, z, rx, rz = sheet
    return [(x + (rx + grow) * math.cos(math.tau * i / n), z + (rz + grow) * math.sin(math.tau * i / n)) for i in range(n)]


QUAY_BLOCK = rect(*QUAY[:4])
STAIRS = rect(QUAY_STAIRS[0], QUAY_STAIRS[1], QUAY[3], QUAY[3] + QUAY_STAIRS[2])
RAMP = rect(QUAY[1], QUAY[1] + QUAY_RAMP[2], QUAY_RAMP[0], QUAY_RAMP[1])


def twin(poly):
    return [turn(p) for p in poly]


# ------------------------------------------------------------------ geometry


def inside(p, poly):
    hit = False
    for (ax, az), (bx, bz) in zip(poly, poly[1:] + poly[:1]):
        if (az > p[1]) != (bz > p[1]) and p[0] < (bx - ax) * (p[1] - az) / (bz - az) + ax:
            hit = not hit
    return hit


def to_segment(p, a, b):
    dx, dz = b[0] - a[0], b[1] - a[1]
    t = max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / (dx * dx + dz * dz)))
    return math.dist(p, (a[0] + dx * t, a[1] + dz * t))


def edge_distance(p, poly):
    return min(to_segment(p, a, b) for a, b in zip(poly, poly[1:] + poly[:1]))


def to_poly(p, poly):
    return 0.0 if inside(p, poly) else edge_distance(p, poly)


def gap(a, b):
    """Shortest distance between two polygons that do not overlap (0 if they do)."""
    return min([to_poly(p, b) for p in a] + [to_poly(p, a) for p in b])


def slope(rise, run):
    return math.degrees(math.atan2(rise, run))


def contrast(a, b):
    def luminance(c):
        if isinstance(c, str):
            c = tuple(int(c[i:i + 2], 16) / 255 for i in (1, 3, 5))
        r, g, b = (v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in c)
        return 0.2126 * r + 0.7152 * g + 0.0722 * b
    hi, lo = sorted((luminance(a), luminance(b)), reverse=True)
    return (hi + 0.05) / (lo + 0.05)


# ------------------------------------------------------------------ checks

failures = 0


def check(ok, text):
    global failures
    failures += not ok
    print(("  ok    " if ok else "  FAIL  ") + text)


def reachable(walls, start, cell=0.5, body=0.5):
    """Floor cells a fighter can walk to from `start` without entering `walls` (0.5 m body, like the navmesh)."""
    def free(c):
        p = (c[0] * cell, c[1] * cell)
        return inside(p, RIM) and edge_distance(p, RIM) > body and all(to_poly(p, w) > body for w in walls)
    first = (round(start[0] / cell), round(start[1] / cell))
    seen, queue = {first}, deque([first])
    while queue:
        x, z = queue.popleft()
        for n in ((x + 1, z), (x - 1, z), (x, z + 1), (x, z - 1)):
            if n not in seen and free(n):
                seen.add(n)
                queue.append(n)
    return seen


def run_checks():
    sheets = {n + s: ellipse(e if s == "1" else (-e[0], -e[1], e[2], e[3])) for n, e in SHEETS.items() for s in "12"}
    solids = {"hull": HULL, "gangplank": PLANK, "quay": QUAY_BLOCK, "quay stairs": STAIRS, "quay ramp": RAMP,
              "waist ridge": box(WAIST), "tall ridge": box(TALL)}
    every = list(solids.values()) + [twin(p) for p in solids.values()]
    anchors = both([ANCHOR_AT])

    print("Symmetry (half turn)")
    for name, pts in (("rim", RIM), ("duel", DUEL), ("free-for-all", FFA), ("teams", TEAM_A + TEAM_B)):
        check(all(any(math.dist(turn(p), q) < 1e-6 for q in pts) for p in pts), f"{name}: every point has its opposite")

    print("Spawns")
    pairs = sorted((math.dist(a, b), a, b) for i, a in enumerate(FFA) for b in FFA[i + 1:])
    check(len(FFA) == 8 and pairs[0][0] >= 15, f"8 free-for-all spawns, closest two {pairs[0][0]:.1f} m apart {pairs[0][1]} {pairs[0][2]} (>= 15)")
    check(math.dist(*DUEL) == 34, f"duel spawns {math.dist(*DUEL):.0f} m apart at {DUEL}")
    sight = min(to_segment(p, *DUEL) for w in every for p in w)
    check(sight >= 3 and not any(inside((0, z), w) for w in every for z in range(-17, 18)), f"line between the duel spawns is clear by {sight:.1f} m each side (>= 3)")
    check(all(abs(math.dist(a, (0, 0)) - math.dist(b, (0, 0))) < 1e-6 for a, b in zip(TEAM_A, TEAM_B)), "team spawns are equally far from the middle")
    for label, group in (("duel", DUEL), ("free-for-all", FFA), ("team", TEAM_A + TEAM_B)):
        ice = min(to_poly(p, s) for p in group for s in sheets.values())
        swing = min(math.dist(p, a) for p in group for a in anchors) - ANCHOR_REACH
        solid = min(to_poly(p, w) for p in group for w in every)
        rim = min(edge_distance(p, RIM) for p in group)
        check(ice >= 4 and swing >= 4 and solid >= 1.5 and rim >= 2, f"{label}: thin ice {ice:.1f} m, anchor swing {swing:.1f} m (>= 4), solid {solid:.1f} m, rim {rim:.1f} m")
    stage = min(to_poly(p, w) for p in (SHOWCASE, SHOWCASE_CAMERA) for w in every + list(sheets.values()))
    check(stage >= 3, f"Water's select stage (0, 11) and its camera are clear by {stage:.1f} m")

    print("Slopes (navmesh limit 40)")
    for name, angle in (("snapped deck", slope(DECK_Y, DECK_RAMP_RUN)), ("gangplank", slope(DECK_Y, PLANK_RUN)),
                        ("quay stairs", slope(QUAY[4], QUAY_STAIRS[2])), ("quay ramp", slope(QUAY[4], QUAY_RAMP[2])),
                        ("edge of open water", slope(BED, SHELF_RUN))):
        check(angle <= 30, f"{name} {angle:.1f} degrees (<= 30)")

    print("Widths")
    check(2 * HULL_FROM >= 20, f"open middle between the ship's halves {2 * HULL_FROM:.0f} m")
    for name, wide, need in (("snapped deck", 2 * HULL_HALF - 0.6, 4), ("gangplank", PLANK_W, 2.4), ("quay stairs", QUAY_STAIRS[1] - QUAY_STAIRS[0], 3),
                             ("quay ramp", QUAY_RAMP[1] - QUAY_RAMP[0], 3), ("floe", 2 * FLOES["A"][0][2], 3)):
        check(wide >= need, f"{name} {wide:.1f} m wide (>= {need})")
    check(edge_distance(HULL[2], RIM) >= 4 and edge_distance(HULL[3], RIM) >= 4,
          f"way round the ship's outer end {min(edge_distance(p, RIM) for p in HULL[2:4]):.1f} m (>= 4)")
    for name, sheet in list(sheets.items())[::2]:
        near = min((gap(sheet, w), n) for n, w in list(solids.items()) + [("far " + n, twin(w)) for n, w in solids.items()])
        rim = min(edge_distance(p, RIM) for p in sheet)
        check(near[0] >= 3, f"dry way past thin ice {name[0]}: {near[0]:.1f} m to the {near[1]}, {rim:.1f} m to the rim (>= 3 on the inner side)")
        x, z, rx, rz = SHEETS[name[0]]
        shore = ellipse((x, z, rx, rz))
        hops = [edge_distance((f[0], f[1]), shore) - f[2] for f in FLOES[name[0]]]
        if len(FLOES[name[0]]) == 2:
            (ax, az, ar), (bx, bz, br) = FLOES[name[0]]
            hops.append(math.dist((ax, az), (bx, bz)) - ar - br)
        check(0.6 <= min(hops) and max(hops) <= 4, f"hops over open water {name[0]}: {', '.join(f'{h:.1f}' for h in hops)} m (0.6 to 4)")

    print("Hazards")
    hull = min(to_poly(a, w) for a in anchors for w in every)
    check(hull >= ANCHOR_REACH, f"anchor swings {ANCHOR_REACH:.1f} m each way at {SWING_DEG:.0f} degrees, nearest solid {hull:.1f} m")
    lowest = math.degrees(math.acos(1 - (FIGHTER_H - REST_GAP) / CHAIN))
    print(f"        it is low enough to hit a standing fighter up to {lowest:.0f} degrees, {CHAIN * math.sin(math.radians(lowest)) + ANCHOR_HALF:.1f} m out; one pass takes {math.pi * math.sqrt(CHAIN / GRAVITY):.1f} s; boom {math.dist(MAST_AT, ANCHOR_AT):.1f} m")
    ice = min(edge_distance(a, s) - ANCHOR_REACH for a in anchors for s in sheets.values())
    check(ice >= 2, f"anchor swing to thin ice {ice:.1f} m (>= 2)")
    check(GUST_PUSH < min(WALK, BACKPEDAL), f"squall pushes {GUST_PUSH} m/s, {GUSTS * GUST_SECONDS * GUST_PUSH:.1f} m in all if you stand still; walking ({WALK}) and backing off ({BACKPEDAL}) beat it")
    open_middle = min(to_poly((0, 0), s) for s in sheets.values())
    check(open_middle >= 10, f"thin ice stays {open_middle:.1f} m from the middle (>= 10)")
    floor = reachable(every + list(sheets.values()), (0, 17))
    missed = [p for p in FFA + TEAM_A + TEAM_B if (round(p[0] / .5), round(p[1] / .5)) not in floor]
    check(not missed, f"all sheets open: every spawn still joins on dry ice {missed or ''}")
    feet = {"gangplank": keel(PLANK_AT, -HULL_HALF - PLANK_RUN - 1), "snapped deck": keel(HULL_FROM - 1, 0),
            "quay stairs": (-18, QUAY[3] + QUAY_STAIRS[2] + 1), "quay ramp": (QUAY[1] + QUAY_RAMP[2] + 1, -31)}
    lost = [n for n, p in feet.items() for q in (p, turn(p)) if (round(q[0] / .5), round(q[1] / .5)) not in floor]
    check(not lost, f"and so does the foot of every ramp, both ways up each raised place {lost or ''}")

    print("Inside the boundary")
    pieces = every + list(sheets.values()) + [[p] for p in FFA + TEAM_A + TEAM_B + anchors]
    outside = [p for w in pieces for p in w if not inside(p, RIM) and edge_distance(p, RIM) > 0.01]
    check(not outside, f"every piece and spawn {outside or ''}")
    xs, zs = [p[0] for p in RIM], [p[1] for p in RIM]
    area = abs(sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(RIM, RIM[1:] + RIM[:1]))) / 2
    thin = 2 * math.pi * sum(e[2] * e[3] for e in SHEETS.values())
    print(f"        {max(xs) - min(xs):.0f} x {max(zs) - min(zs):.0f} m, {area:.0f} m2, thin ice {100 * thin / area:.0f}% of it, all open")

    print("Effect colours against the floor (contrast ratio; today's snow in brackets)")
    for name, colour in EFFECTS.items():
        ratio = contrast(colour, FLOOR)
        check(ratio >= 2.4, f"{name} {ratio:.1f} (was {contrast(colour, OLD_FLOOR):.1f}) (>= 2.4)")


# ------------------------------------------------------------------ drawing

SS = 2                                                                 # drawn at double size, then halved
INK, PAPER, MUTED = "#1B2830", "#F4F2EC", "#5D6A72"
C = {"floor": "#8FA5AE", "thin": "#CFE6EC", "thin_edge": "#3E8296", "water": "#1F4152", "quay": "#A79E93", "ramp": "#D9C7A4",
     "hull": "#7A5238", "deck": "#A67C57", "ridge": "#EDF3F5", "swing": "#C4552D", "duel": "#1B2830", "ffa": "#7A3E8E", "a": "#2563A8", "b": "#B03030"}


def font(size, bold=False):
    return ImageFont.truetype("C:/Windows/Fonts/" + ("segoeuib.ttf" if bold else "segoeui.ttf"), size * SS)


class Plan:
    """One top-down drawing: metres to pixels."""

    def __init__(self, draw, left, top, scale, west=-39.0, north=-43.0):
        self.d, self.s, self.left, self.top, self.west, self.north = draw, scale * SS, left * SS, top * SS, west, north

    def at(self, p):
        return (self.left + (p[0] - self.west) * self.s, self.top + (p[1] - self.north) * self.s)

    def poly(self, pts, fill=None, line=INK, width=1.5):
        px = [self.at(p) for p in pts]
        if fill:
            self.d.polygon(px, fill=fill)
        if line:
            self.d.line(px + px[:2], fill=line, width=round(width * SS), joint="curve")

    def pair(self, pts, **look):
        self.poly(pts, **look)
        self.poly(twin(pts), **look)

    def dot(self, p, r, fill=None, line=INK, width=1.5):
        x, y = self.at(p)
        r *= self.s
        self.d.ellipse((x - r, y - r, x + r, y + r), fill=fill, outline=line, width=round(width * SS))

    def dashes(self, pts, line, width=2, dash=0.9):
        for a, b in zip(pts, pts[1:]):
            n = max(1, round(math.dist(a, b) / dash / 2))
            for i in range(n):
                t0, t1 = i / n, (i + 0.5) / n
                self.d.line([self.at((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)) for t in (t0, t1)], fill=line, width=round(width * SS))

    def ring(self, p, r, line, width=2):
        pts = [(p[0] + r * math.cos(math.tau * i / 40), p[1] + r * math.sin(math.tau * i / 40)) for i in range(41)]
        for a, b in zip(pts[::2], pts[1::2]):
            self.d.line([self.at(a), self.at(b)], fill=line, width=round(width * SS))

    def arrow(self, a, b, line, width=2.5):
        self.d.line([self.at(a), self.at(b)], fill=line, width=round(width * SS))
        way = math.atan2(b[1] - a[1], b[0] - a[0])
        self.d.polygon([self.at(b)] + [self.at((b[0] - 1.5 * math.cos(way + k), b[1] - 1.5 * math.sin(way + k))) for k in (0.45, -0.45)], fill=line)

    def text(self, p, words, size=13, fill=INK, bold=False, anchor="mm", halo=None):
        self.d.multiline_text(self.at(p), words, font=font(size, bold), fill=fill, anchor=anchor, align="center", spacing=2 * SS,
                              stroke_width=2 * SS if halo else 0, stroke_fill=halo)


def base(plan, open_pair=None):
    plan.poly(RIM, fill=C["floor"], width=4)
    for name, sheet in SHEETS.items():
        opened = name == open_pair
        plan.pair(ellipse(sheet), fill=C["water"] if opened else C["thin"], line=C["thin_edge"], width=2)
        if opened:
            for x, z, r in FLOES[name]:
                for p in ((x, z), (-x, -z)):
                    plan.dot(p, r, fill=C["thin"], line=INK)
    plan.pair(QUAY_BLOCK, fill=C["quay"])
    plan.pair(STAIRS, fill=C["ramp"])
    plan.pair(RAMP, fill=C["ramp"])
    plan.pair(HULL, fill=C["hull"])
    plan.pair(DECK_RAMP, fill=C["deck"])
    plan.pair(PLANK, fill=C["ramp"])
    for ridge in (WAIST, TALL):
        plan.pair(box(ridge), fill=C["ridge"])


def main_plan(plan):
    base(plan)
    for a, b in ((keel(13, 0), keel(20, 0)), (keel(PLANK_AT, -11), keel(PLANK_AT, -4.6)), ((-18, -22.6), (-18, -26.5)), ((13.6, -31), (8.6, -31))):
        plan.arrow(a, b, INK, 2)
        plan.arrow(turn(a), turn(b), INK, 2)
    for p in both([ANCHOR_AT]):
        plan.ring(p, ANCHOR_REACH, C["swing"], 2.5)
        plan.dot(p, 0.9, fill=C["swing"])
    for a, b in ((MAST_AT, ANCHOR_AT), (turn(MAST_AT), turn(ANCHOR_AT))):
        plan.d.line([plan.at(a), plan.at(b)], fill=INK, width=3 * SS)
        plan.dot(a, 0.45, fill=INK)
    plan.dashes(DUEL, MUTED, 1.5)
    for p in FFA:
        if p not in DUEL:
            plan.dot(p, 0.8, fill=C["ffa"], line=PAPER)
    for group, colour in ((TEAM_A, C["a"]), (TEAM_B, C["b"])):
        for p in group:
            plan.dot(p, 0.7, fill=colour, line=PAPER)
    for p in DUEL:
        plan.dot(p, 1.0, fill=C["duel"], line=PAPER, width=2)
    plan.dot(LIGHTHOUSE, 2.2, fill="#D9A441")
    plan.dot(LIGHTHOUSE, 0.9, fill=PAPER)

    plan.text((-6, -31), "Town quay  +2.5", 15, bold=True)
    plan.text((6, 31), "Breakwater  +2.5", 15, bold=True)
    plan.text((22, -39.5), "Lighthouse (outside the\nboundary, looks and warnings)", 13, anchor="lm")
    plan.text((-10, -39.5), "Warehouses, cranes, lit windows", 13, MUTED)
    plan.text((-6, 37.6), "Harbour mouth: open sea, icebergs, aurora", 13, MUTED)
    plan.text(keel(25.6, 0), "deck\n+3.5", 13, PAPER, True)
    plan.text(turn(keel(25.6, 0)), "deck\n+3.5", 13, PAPER, True)
    plan.text((20.0, 2.8), "Bow half", 14, bold=True)
    plan.text((-20.0, -2.8), "Stern half", 14, bold=True)
    for k, name in ((1, "A"), (-1, "A"), (1, "B"), (-1, "B")):
        x, z = SHEETS[name][:2]
        plan.text((x * k, z * k), "Thin ice " + name, 14, "#1F5B6C", True)
    ax, az = ANCHOR_AT
    plan.text((ax, az - 2.6), "Hanging\nanchor", 12, "#7E2F13", True)
    plan.text((-ax, -az + 2.6), "Hanging\nanchor", 12, "#7E2F13", True)
    plan.text((7, -9.3), "low ridge 1.1", 12)
    plan.text((-7, 9.3), "low ridge 1.1", 12)
    plan.text((5.2, 6.4), "tall ridge 2.4", 12)
    plan.text((-5.2, -6.4), "tall ridge 2.4", 12)
    plan.text((0, 0), "Open middle, 24 m", 15, bold=True, halo=C["floor"])
    plan.text((-1.6, 18.9), "Duel 1 (0, 17)", 12, anchor="rm", halo=C["floor"])
    plan.text((1.6, -18.9), "Duel 2 (0, -17)", 12, anchor="lm", halo=C["floor"])
    plan.dot(SHOWCASE, 0.45, fill=PAPER)
    plan.text((-1.0, 11), "Water's select stage", 11, anchor="rm")
    # north arrow and scale bar
    plan.arrow((-36, -36), (-36, -41), INK, 3)
    plan.text((-36, -34.8), "N", 15, bold=True)
    x0, z0 = -37, 37
    for i in range(2):
        plan.poly(rect(x0 + i * 5, x0 + 5 + i * 5, z0, z0 + 0.6), fill=INK if i == 0 else PAPER, width=1)
    for i in range(3):
        plan.text((x0 + i * 5, z0 + 1.7), f"{i * 5} m" if i else "0", 12)


def legend(d, left, top):
    y = top * SS
    x = left * SS
    d.text((x, y), "Frostbound Harbour", font=font(25, True), fill=INK)
    d.text((x, y + 36 * SS), "Layout proposal, top-down. Metres.\nThe south half is the north half turned 180°.", font=font(13), fill=MUTED, spacing=3 * SS)
    y += 92 * SS
    rows = [("box", C["floor"], "Thick ice: the floor, never breaks"), ("box", C["thin"], "Thin ice: solid until it is broken (+0)"),
            ("box", C["water"], "Open water: cold, wading depth"), ("box", C["hull"], "Ship's deck, +3.5"), ("box", C["ramp"], "Ramp or stairs (arrow points up)"),
            ("box", C["quay"], "Stone quay and breakwater, +2.5"), ("box", C["ridge"], "Pressure ridge: cover, shelter from wind"),
            ("ring", C["swing"], "Reach of the swinging anchor"), ("dot", C["duel"], "Duel spawn"), ("dot", C["ffa"], "Free-for-all spawn (duel spawns too)"),
            ("dot", C["a"], "Team A spawn"), ("dot", C["b"], "Team B spawn")]
    for kind, colour, words in rows:
        area = (x, y, x + 22 * SS, y + 16 * SS) if kind == "box" else (x + 3 * SS, y, x + 19 * SS, y + 16 * SS)
        if kind == "box":
            d.rectangle(area, fill=colour, outline=INK, width=SS)
        elif kind == "dot":
            d.ellipse(area, fill=colour)
        else:
            for k in range(0, 360, 45):
                d.arc(area, k, k + 26, fill=colour, width=2 * SS)
        d.text((x + 32 * SS, y + 8 * SS), words, font=font(14), fill=INK, anchor="lm")
        y += 27 * SS
    y += 14 * SS
    notes = [("What changes in a round", ["Whale breaks one pair of thin ice", "Squall: wind from east or west", "Water freezes over again"]),
             ("What players set off", ["Hit an anchor: it swings", "Fire melts thin ice", "Water freezes it again", "Earth calls the whale early", "Air turns the squall's wind", "Lightning charges the anchor chain"]),
             ("Ways up", ["Ship: the snapped deck, 21°, and", "  the gangplank, 24°", "Quay, breakwater: stairs, 27°, and", "  a ramp, 23°"])]
    for head, lines in notes:
        d.text((x, y), head, font=font(15, True), fill=INK)
        y += 24 * SS
        for line in lines:
            d.text((x, y), line, font=font(14), fill=INK)
            y += 21 * SS
        y += 14 * SS


def state_breach(plan):
    base(plan, "A")
    x, z = SHEETS["A"][:2]
    plan.dashes([(-30, 40), (-14, 24), (-2, 15), (x - 7.5, z)], "#24424F", 3)
    plan.text((2.5, 21.5), "whale's shadow\nunder the ice", 12)
    plan.dot((x - 0.1, z), 0.9, fill=C["swing"], line=PAPER)
    plan.text((x - 2, z - 8), "whale surfaces here:\nthrows, 14 damage", 12, bold=True)
    plan.text((-x, -z - 7), "opposite sheet breaks too", 12, bold=True)
    plan.text((0, 0), "middle stays solid", 12, halo=C["floor"])


def state_squall(plan):
    base(plan, "A")
    for piece in (box(WAIST), box(TALL), twin(box(WAIST)), twin(box(TALL)), HULL, twin(HULL), PLANK, twin(PLANK)):
        x1 = max(p[0] for p in piece)
        z0, z1 = min(p[1] for p in piece if p[0] > x1 - 3.2), max(p[1] for p in piece if p[0] > x1 - 3.2)
        plan.poly(rect(x1 + 0.2, min(x1 + 6, 37), z0, z1), fill="#E9C46A", line=None)
    for z in (-24, -4.5, 2, 13, 22):
        plan.arrow((-9, z), (1.5, z), "#FFFFFF", 4)
    plan.text((-1, -20), f"{GUSTS} gusts, {GUSTS * GUST_SECONDS * GUST_PUSH:.0f} m of drift\nif you stand still", 12, bold=True)


def draw_all(path):
    width, main_scale, state_scale = 1400, 13.0, 8.7
    main_h = round(83 * main_scale)
    image = Image.new("RGB", (width * SS, (main_h + 730) * SS), PAPER)
    d = ImageDraw.Draw(image)
    main_plan(Plan(d, 14, 10, main_scale))
    legend(d, 1040, 24)
    top = main_h + 24
    d.line((14 * SS, top * SS, (width - 14) * SS, top * SS), fill=MUTED, width=SS)
    for i, (title, paint) in enumerate((("After a breach: pair A open for 18 s (or pair B)", state_breach),
                                        ("Squall, 8 s after the breach (west wind; yellow = shelter)", state_squall))):
        left = 14 + i * 695
        d.text(((left + 8) * SS, (top + 10) * SS), title, font=font(17, True), fill=INK)
        paint(Plan(d, left, top + 42, state_scale, north=-37.0))
    image.resize((width, main_h + 730), Image.LANCZOS).save(path)
    print("wrote", path)


if __name__ == "__main__":
    from PIL import Image, ImageDraw, ImageFont                        # Blender's Python has no Pillow; it only needs the numbers
    run_checks()
    draw_all(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "build", "frostbound_harbour", "layout_plan.png"))
    print("All checks passed." if not failures else f"{failures} check(s) failed.")
    sys.exit(1 if failures else 0)
