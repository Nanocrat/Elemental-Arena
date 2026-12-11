"""Grand Dojo map art (environment-art stage 9): assembles the architecture kit and props at the
greybox's exact layout and exports the game's visual map, assets/environments/grand_dojo/dojo_art.glb.

The greybox (`greybox.py`, unchanged) stays the gameplay truth: Godot keeps loading it for collision and
markers (hidden), and shows this art on top. So every number here comes from greybox.py's constants
(Godot coordinates: x east, y up, z south), converted to Blender (x, -z, y) by g2b().

Exported objects (each a merged mesh). The GLB carries no images: Godot attaches each material's
painted PNG from assets/materials/textures/grand_dojo/ by name (Dojo_RoofTile -> dojo_roof_tile.png).
  ART_Floors, ART_Walls, ART_Balconies, ART_Railings, ART_Pillars, ART_Props, ART_Courtyard,
  ART_Roof (Godot turns its shadows off so the hall interior stays lit until the lighting stage),
  DOJO_Break_Rack_01..04 and DOJO_Break_Rack_01..04_Broken (numbered like GB_Break_Rack_##; Godot swaps
  them when a rack breaks).

Run: blender -b --factory-startup --python tools/blender/grand_dojo/assemble_dojo.py -- <project_root> [render_dir]
Brief: Documentation/03 - Gameplay Systems/Grand Dojo.md
"""

import importlib.util
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

_HERE = os.path.dirname(os.path.abspath(__file__))


def _load(name, file):
    spec = importlib.util.spec_from_file_location(name, os.path.join(_HERE, file))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


gb = _load("dojo_greybox", "greybox.py")          # layout constants only
props_mod = _load("dojo_props", "build_dojo_props.py")
kit = props_mod.kit
LA, TI, ST, PL = "Dojo_LacquerWood", "Dojo_Timber", "Dojo_Stone", "Dojo_FloorPlanks"

PIECES = "DOJO_ArtPieces"
WORK = "DOJO_ArtWork"
GROUPS = ("Floors", "Walls", "Balconies", "Railings", "Pillars", "Props", "Courtyard", "Roof",
          "Deco", "DecoSolid", "Nature", "Backdrop")
# Deco: no collision (hung, high, flat or beyond the boundary). DecoSolid: Godot gives it trimesh collision
# (pedestal braziers, shrine, drums, censer, rocks in reach). Nature/Backdrop: trees and scenery, no collision
# (trunks inside the play area have greybox blocks).
EAVE_Y = gb.HALL_H          # hall eaves start on the wall top
SKIRT_Y = 9.4               # skirt roof all round the hall, just above the training-hall roofs (7.5)
# Stacked roofs (owner: 'multiple stacks of roofs', massing blocked out live via BlendRelay 2026-12-10):
# above the main eaves, each tier is a set-back storey (inset from the hall's outer walls, height) under its
# own eaves, joined to the tier below by a ring roof; a steep hip crowns the last tier.
TIERS = ((8.0, 5.4), (17.0, 4.4))
TIER_PITCH = 0.55
CAP_PITCH = 0.75

_pieces = {}
_groups = {g: [] for g in GROUPS}
_extra = []                  # separately exported objects (racks)


def g2b(x, y, z):
    return Vector((x, -z, y))


def piece(name, make):
    """Kit/prop mesh by name, built once (custom sizes are made on demand)."""
    if name not in _pieces:
        _pieces[name] = make()
    return _pieces[name]


_light_count = {}


def light_marker(prefix, pos):
    """An empty exported with the art: Godot puts a warm light there (lanterns, braziers)."""
    _light_count[prefix] = _light_count.get(prefix, 0) + 1
    e = bpy.data.objects.new("%s_%02d" % (prefix, _light_count[prefix]), None)
    e.location = pos
    bpy.data.collections[WORK].objects.link(e)
    _extra.append(e)


def place(group, src, pos, rot=0.0):
    ob = bpy.data.objects.new("I_" + src.name, src.data)
    ob.location = pos
    ob.rotation_euler = (0.0, 0.0, math.radians(rot))
    bpy.data.collections[WORK].objects.link(ob)
    _groups[group].append(ob)
    return ob


def unique(group, name, build):
    """A one-off mesh (floors, slabs, roof caps) built with the kit's Piece; added to a group."""
    kit._COLS["current"] = bpy.data.collections[PIECES]
    p = kit.Piece(name)
    build(p)
    ob = p.finish(bpy.data.collections[PIECES])
    return place(group, ob, Vector((0, 0, 0)))


# ------------------------------------------------------------------ walls
def bay(kind, width, height, detail=True):
    if kind == "door":
        return piece("DOJO_WallBay_Door", lambda: kit.wall_bay("DOJO_WallBay_Door", "door"))
    name = "DOJO_WallBay_%s_%.2fx%.1f%s" % (kind.capitalize(), width, height, "" if detail else "_far")
    return piece(name, lambda: kit.wall_bay(name, kind, width, height, detail))


def wall_run(axis, fixed, a, b, theta, rows, doors=(), door_rows=(0,), skips=(), near_rows=(0, 1)):
    """Wall face along `axis` ('x' or 'z', Godot) at `fixed`, from a to b. rows: [(y0, height, pattern)].
    Door bays (4.6 m) at `doors` in `door_rows`; `skips`: {row: [(s0, s1)]} left open (main door).
    Rows in `near_rows` (where fighters get close) use full-detail bays; the rest the cheap variant."""
    a, b = min(a, b), max(a, b)
    for r, (y0, h, pattern) in enumerate(rows):
        cuts = []
        if r in door_rows:
            cuts += [(d - 2.3, d + 2.3, d) for d in doors]
        cuts += [(s0, s1, None) for s0, s1 in skips.get(r, [])] if isinstance(skips, dict) else []
        cuts.sort()
        edges, start = [], a
        for c0, c1, d in cuts:
            edges.append((start, c0))
            if d is not None:
                _bay_at(axis, fixed, d, y0, theta, bay("door", 4.6, 4.0))
            start = c1
        edges.append((start, b))
        for s0, s1 in edges:
            length = s1 - s0
            if length < 0.5:
                continue
            n = max(1, int(round(length / 4.0)))
            w = length / n
            for i in range(n):
                # symmetric about the run's centre: the centre bay(s) take pattern[0], then outwards
                kind = pattern[int(abs(i - (n - 1) / 2.0)) % len(pattern)]
                if (i == 0 and s0 > a + 0.01) or (i == n - 1 and s1 < b - 0.01):
                    # never a window right beside a door, an opening or the entrance pillars
                    kind = kind.replace("pwindow", "plaster").replace("window", "paper")
                _bay_at(axis, fixed, s0 + w * (i + 0.5), y0, theta, bay(kind, w, h, r in near_rows))


def _bay_at(axis, fixed, along, y0, theta, src):
    pos = g2b(along, y0, fixed) if axis == "x" else g2b(fixed, y0, along)
    place("Walls", src, pos, theta)


def build_walls():
    X, N, S, T, H = gb.HALL_X, gb.HALL_N, gb.HALL_S, gb.WALL_T, gb.HALL_H
    inner = [(0.0, 4.0, ("paper", "window")), (4.0, 4.0, ("window", "paper")),
             (8.0, 4.0, ("paper",)), (12.0, 4.0, ("window", "paper", "paper"))]
    # exterior: the concept's divided walls (grey base, white plaster, timber band) with windows spaced out
    outer = [(0.0, 4.0, ("pwindow", "plaster", "plaster")), (4.0, 4.0, ("plaster",)),
             (8.0, 4.0, ("pwindow", "plaster")), (12.0, 4.0, ("plaster", "pwindow"))]
    for side in (-1, 1):
        # side walls: inner face looks at the hall, outer face into the training hall
        wall_run("z", side * X, N, S, -90.0 * side, inner, gb.HALL_DOORS)
        wall_run("z", side * (X + T), N - T, S + T, 90.0 * side, outer, gb.HALL_DOORS)
    wall_run("x", N, -X, X, 0.0, inner)
    wall_run("x", N - T, -X - T, X + T, 180.0, outer, near_rows=())   # behind the hall: out of reach
    door = {0: [(-gb.MAIN_DOOR_HALF - 0.7, gb.MAIN_DOOR_HALF + 0.7)], 1: [(-gb.MAIN_DOOR_HALF - 0.7, gb.MAIN_DOOR_HALF + 0.7)]}
    wall_run("x", S, -X, X, 180.0, inner, skips=door)
    wall_run("x", S + T, -X - T, X + T, 0.0, outer, skips=door)
    # main door: jamb pillars embedded in the wall and a deep lintel
    for sx in (-1, 1):
        place("Pillars", piece("DOJO_Pillar_Gate_8m", lambda: kit.pillar("DOJO_Pillar_Gate_8m", 8.0, bpy.data.collections[PIECES])),
              g2b(sx * (gb.MAIN_DOOR_HALF + 0.7), 0.0, S + T / 2))
    lintel = piece("DOJO_Beam_Lintel_13m", lambda: kit.beam("DOJO_Beam_Lintel_13m", 13.4, LA, 1.25, 0.7))
    place("Pillars", lintel, g2b(-(gb.MAIN_DOOR_HALF + 0.7), gb.MAIN_DOOR_H, S + T / 2))
    # training halls
    x0, x1, z0, z1 = gb.TRAIN
    th = [(0.0, 4.0, ("window", "paper")), (4.0, gb.TRAIN_H - 4.0, ("paper",))]
    th_out = [(0.0, 4.0, ("pwindow", "plaster", "plaster")), (4.0, gb.TRAIN_H - 4.0, ("plaster",))]
    for side in (-1, 1):
        wall_run("z", side * x1, z0, z1, -90.0 * side, th)                        # outer wall, inside
        wall_run("z", side * (x1 + T), z0 - T, z1 + T, 90.0 * side, th_out)       # outer wall, outside
        wall_run("x", z0, side * x0, side * x1, 0.0, th)                          # north end, inside
        wall_run("x", z0 - T, side * x0, side * (x1 + T), 180.0, th_out)
        wall_run("x", z1, side * x0, side * x1, 180.0, th)                        # south end, inside
        wall_run("x", z1 + T, side * x0, side * (x1 + T), 0.0, th_out)


# ------------------------------------------------------------------ floors, balconies, stairs
def build_floors():
    X, N, S, T = gb.HALL_X, gb.HALL_N, gb.HALL_S, gb.WALL_T
    F, CY = gb.FLOOR, gb.COURT_Y

    def hall(p):
        p.box(-X - T, X + T, -(S + T), -(N - T), CY, -0.3, ST, 0.08)
        p.box(-X - T + 0.05, X + T - 0.05, -(S + T) + 0.05, -(N - T) - 0.05, -0.3, 0.0, PL)
        p.box(-F, F, -F, F, 0.0, gb.FLOOR_Y, "Dojo_FloorBoards", 0.04, kit._horizontal)  # fighting floor
        dx0, dx1, dz0, dz1 = gb.DAIS
        p.box(dx0, dx1, -dz1, -dz0, 0.0, gb.DAIS_Y, ST, 0.06, kit._horizontal)
        x0, x1, z0, z1 = gb.TRAIN
        for side in (-1, 1):
            a, b = sorted((side * x0, side * x1))
            p.box(a, b, -(z1 + T), -(z0 - T), CY, -0.3, ST)
            p.box(a, b, -(z1 + T), -(z0 - T), -0.3, 0.0, PL)
    unique("Floors", "ART_Floor_Hall", hall)

    def inlay(p):
        """The concept's floor emblem: nested diamond and square bands of golden wood, a dark border."""
        y0, y1 = gb.FLOOR_Y + 0.004, gb.FLOOR_Y + 0.02
        band(p, square_pts(F), square_pts(F - 1.0), y0, y1, TI)
        emblem(p, 0.0, 0.0, 1.0, y0, y1)
    unique("Floors", "ART_Floor_Inlay", inlay)
    # v3 layout: 6 m front ramp, 4 m side ramps, a walkway from the floor onto the dais (no north ramp)
    sf = piece("DOJO_Stair_Floor", lambda: kit.stair("DOJO_Stair_Floor", 6.0, 3.0, 1.0, PL, LA, 0.25, True))
    sf4 = piece("DOJO_Stair_Floor_4m", lambda: kit.stair("DOJO_Stair_Floor_4m", 4.0, 3.0, 1.0, PL, LA, 0.25, True))
    place_stair("Floors", sf, g2b(0, 0, F + 3), 0.0, 6.0, 3.0, 1.0)
    place_stair("Floors", sf4, g2b(F + 3, 0, 0), 90.0, 4.0, 3.0, 1.0)
    place_stair("Floors", sf4, g2b(-F - 3, 0, 0), -90.0, 4.0, 3.0, 1.0)
    wz0 = gb.DAIS[3] + 2.0      # walkway from the floor's north edge to the dais stair

    def walkway(p):
        p.box(-5.0, 5.0, -(-F), -wz0, 0.0, gb.FLOOR_Y, "Dojo_FloorBoards", 0.03, kit._horizontal)
        for sx in (-1, 1):
            p.box(sx * 5.0 - 0.1, sx * 5.0 + 0.1, -(-F), -wz0, 0.0, gb.FLOOR_Y + 0.05, LA)
    unique("Floors", "ART_Dais_Walkway", walkway)
    for sx in (-1, 1):
        place("DecoSolid", piece("DOJO_Railing_3.00m", lambda: kit.railing("DOJO_Railing_3.00m", 3.0)),
              g2b(sx * 5.1, gb.FLOOR_Y, -F), 90.0)
    sd = piece("DOJO_Stair_Dais", lambda: kit.stair("DOJO_Stair_Dais", 10.0, 2.0, gb.DAIS_Y - gb.FLOOR_Y, ST, ST, 0.25))
    place_stair("Floors", sd, g2b(0, gb.FLOOR_Y, wz0), 0.0, 10.0, 2.0, gb.DAIS_Y - gb.FLOOR_Y)


def diamond_pts(r, cx=0.0, cy=0.0):
    return [(cx, cy + r), (cx + r, cy), (cx, cy - r), (cx - r, cy)]


def square_pts(h, cx=0.0, cy=0.0):
    return [(cx + h, cy + h), (cx + h, cy - h), (cx - h, cy - h), (cx - h, cy + h)]


def emblem(p, cx, cy, k, z0, z1):
    """The hall floor's inlaid emblem (nested diamond, square, inner diamond, centre and corner diamonds),
    scaled by k around (cx, cy) in Blender x, y, so the courtyard platform matches the hall."""
    band(p, diamond_pts(15.5 * k, cx, cy), diamond_pts(14.8 * k, cx, cy), z0, z1, "Dojo_FloorInlay")
    band(p, square_pts(10.6 * k, cx, cy), square_pts(10.1 * k, cx, cy), z0, z1, "Dojo_FloorInlay")
    band(p, diamond_pts(7.6 * k, cx, cy), diamond_pts(7.0 * k, cx, cy), z0, z1, "Dojo_FloorInlay")
    band(p, diamond_pts(2.4 * k, cx, cy), diamond_pts(0.01, cx, cy), z0, z1, "Dojo_FloorInlay")
    for dx, dy in ((1, 1), (-1, 1), (1, -1), (-1, -1)):
        c = (cx + dx * 10.35 * k, cy + dy * 10.35 * k)
        band(p, diamond_pts(1.1 * k, *c), diamond_pts(0.01, *c), z0, z1, "Dojo_FloorInlay")


def band(p, outer, inner, z0, z1, mat):
    """Flat ring between two matching closed outlines (Blender x, y), as one slab per side."""
    for i in range(len(outer)):
        j = (i + 1) % len(outer)
        quad = [outer[i], outer[j], inner[j], inner[i]]
        p.hexa([(x, y, z0) for x, y in quad] + [(x, y, z1) for x, y in quad], mat)


def place_stair(group, src, pos, rot, width, run, rise, rails=True):
    """A stair plus a dojo railing on each side (railings in DecoSolid so they collide)."""
    place(group, src, pos, rot)
    if not rails:
        return
    name = "DOJO_Stair_Rail_%.1fx%.1f" % (run, rise)
    rail = piece(name, lambda: kit.stair_rail(name, run, rise))
    a = math.radians(rot)
    for sx in (-1, 1):
        off = sx * (width / 2 + 0.11)
        place("DecoSolid", rail, pos + Vector((off * math.cos(a), off * math.sin(a), 0.0)), rot)


def square_rect(hx, zs, zn):
    """Godot rectangle (half width, south z, north z) as a Blender outline for band()."""
    return [(hx, -zs), (hx, -zn), (-hx, -zn), (-hx, -zs)]


def eave_ring(hx, zs, zn, y, brackets_y=None):
    """Curved eaves all round a rectangle (Godot: x +-hx, z zn..zs), top edge on the wall line at y,
    with corner pieces and optional bracket stacks under each piece."""
    nx, nz = max(1, int(round(2 * hx / 4))), max(1, int(round((zs - zn) / 4)))
    lx, lz = 2 * hx / nx, (zs - zn) / nz
    ex = piece("DOJO_Roof_Eave_%.2f" % lx, lambda: kit.roof_eave("DOJO_Roof_Eave_%.2f" % lx, lx))
    ez = piece("DOJO_Roof_Eave_%.2f" % lz, lambda: kit.roof_eave("DOJO_Roof_Eave_%.2f" % lz, lz))
    corner = piece("DOJO_Roof_Eave_Corner", lambda: kit.roof_corner("DOJO_Roof_Eave_Corner"))
    brk = piece("DOJO_Bracket_Stack", lambda: kit.bracket_stack("DOJO_Bracket_Stack"))
    for i in range(nx):
        place("Roof", ex, g2b(-hx + i * lx, y, zs), 0.0)
        place("Roof", ex, g2b(hx - i * lx, y, zn), 180.0)
        if brackets_y is not None:
            place("Roof", brk, g2b(-hx + (i + 0.5) * lx, brackets_y, zs + 0.25), 0.0)
            place("Roof", brk, g2b(hx - (i + 0.5) * lx, brackets_y, zn - 0.25), 180.0)
    for i in range(nz):
        place("Roof", ez, g2b(hx, y, zs - i * lz), 90.0)
        place("Roof", ez, g2b(-hx, y, zn + i * lz), -90.0)
        if brackets_y is not None:
            place("Roof", brk, g2b(hx + 0.25, brackets_y, zs - (i + 0.5) * lz), 90.0)
            place("Roof", brk, g2b(-hx - 0.25, brackets_y, zn + (i + 0.5) * lz), -90.0)
    for pos, rot in ((g2b(hx, y, zs), 0.0), (g2b(hx, y, zn), 90.0), (g2b(-hx, y, zn), 180.0), (g2b(-hx, y, zs), 270.0)):
        place("Roof", corner, pos, rot)


def build_balconies():
    X, N, S = gb.HALL_X, gb.HALL_N, gb.HALL_S
    slab = piece("DOJO_Balcony_Slab_4m", lambda: kit.deck("DOJO_Balcony_Slab_4m", 4.0, 6.0, ("front",)))
    for side in (-1, 1):
        for i in range(int((S - N) / 4)):
            place("Balconies", slab, g2b(side * gb.BAL_IN, gb.T1_Y, N + 2 + 4 * i), -90.0 * side)
    for i in range(int(2 * gb.BAL_IN / 4)):
        place("Balconies", slab, g2b(-gb.BAL_IN + 2 + 4 * i, gb.T1_Y, gb.T1_N_IN), 0.0)
    landing = piece("DOJO_Landing_3m", lambda: kit.deck("DOJO_Landing_3m", 3.0, 3.0, ("front", "left", "right")))
    stair = piece("DOJO_Stair_Balcony", lambda: kit.stair("DOJO_Stair_Balcony", 3.0, 8.0, 4.5, PL, LA, 0.3, True))
    for side in (-1, 1):
        place("Balconies", landing, g2b(side * 23.0, gb.T1_Y, 17.5), -90.0 * side)
        place("Balconies", landing, g2b(side * 23.0, gb.T1_Y, -17.5), -90.0 * side)
        place_stair("Balconies", stair, g2b(side * 24.5, 0.0, 8.0), 180.0, 3.0, 8.0, 4.5)
        place_stair("Balconies", stair, g2b(side * 24.5, 0.0, -8.0), 0.0, 3.0, 8.0, 4.5)
    tx0, tx1, tz0, tz1 = gb.T2
    t2 = piece("DOJO_Balcony_Slab_4m_d4", lambda: kit.deck("DOJO_Balcony_Slab_4m_d4", 4.0, tz1 - tz0, ("front",)))
    for i in range(int((tx1 - tx0) / 4)):
        place("Balconies", t2, g2b(tx0 + 2 + 4 * i, gb.T2_Y, tz1), 0.0)
    place_stair("Balconies", stair, g2b(22.0, gb.T1_Y, -36.5), 90.0, 3.0, 8.0, 4.5)
    place_stair("Balconies", stair, g2b(-22.0, gb.T1_Y, -36.5), -90.0, 3.0, 8.0, 4.5)


def _railing_segments(lo, hi, skips=(), segment=6.0, gap=2.0):
    """Same segmentation as greybox.railing_run."""
    out, a = [], lo
    while a < hi - 0.5:
        b = min(a + segment, hi)
        if not any(not (b <= s0 or a >= s1) for s0, s1 in skips):
            out.append((a, b))
        a = b + gap
    return out


def build_railings():
    def rail(length):
        name = "DOJO_Railing_%.2fm" % length
        return piece(name, lambda: kit.railing(name, length))
    landings = [(16.0, 19.0), (-19.0, -16.0)]
    for side in (-1, 1):
        for a, b in _railing_segments(gb.T1_N_IN, gb.HALL_S, landings):
            place("Railings", rail(b - a), g2b(side * (gb.BAL_IN + 0.125), gb.T1_Y, a), -90.0)
    for a, b in _railing_segments(-gb.BAL_IN, gb.BAL_IN):
        place("Railings", rail(b - a), g2b(a, gb.T1_Y, gb.T1_N_IN - 0.125), 0.0)
    tx0, tx1, _, tz1 = gb.T2
    for a, b in _railing_segments(tx0, tx1):
        place("Railings", rail(b - a), g2b(a, gb.T2_Y, tz1 - 0.125), 0.0)


def build_pillars():
    col = bpy.data.collections[PIECES]
    hall = piece("DOJO_Pillar_Hall_16m", lambda: kit.pillar("DOJO_Pillar_Hall_16m", 16.0, col))
    zs = (-34.0, -26.0, -10.0, -2.0, 6.0, 26.0)
    for side in (-1, 1):
        for z in zs:
            place("Pillars", hall, g2b(side * 27.0, 0.0, z))
        for a, b in zip(zs, zs[1:]):  # red tie beams under the balcony
            length = b - a
            name = "DOJO_Beam_Tie_%gm" % length
            place("Pillars", piece(name, lambda: kit.beam(name, length, LA)), g2b(side * 27.0, 3.4, a), -90.0)
    lp = piece("DOJO_Prop_Lantern_Pillar", lambda: props_mod.lantern_pillar(col))
    for side in (-1, 1):  # lanterns on the hall pillars, facing the floor: under and above the balcony
        for z in zs:
            for y in (3.1, 7.9):
                place("Deco", lp, g2b(side * (27.0 - 0.55), y, z), -90.0 * side)
    span = 2 * gb.HALL_X
    truss = piece("DOJO_Beam_Truss_64m", lambda: kit.beam("DOJO_Beam_Truss_64m", span, TI, 0.5, 0.65))
    for z in (-34.0, -26.0, -18.0, -10.0, -2.0, 6.0, 14.0, 22.0):
        place("Pillars", truss, g2b(-gb.HALL_X, gb.HALL_H - 0.65, z))


# ------------------------------------------------------------------ props
def build_props(props):
    pr = {o["base_name"]: o for o in props}
    dy = gb.DAIS_Y
    for x in (-9.0, 9.0):
        place("Props", pr["DOJO_Prop_Guardian_Statue"], g2b(x, dy, -29.75))
    place("Props", pr["DOJO_Prop_Gong"], g2b(0.0, dy, -30.5))
    place("Props", pr["DOJO_Prop_Altar"], g2b(0.0, dy, -31.35))
    for x in (-4.5, 4.5):
        place("Props", pr["DOJO_Prop_Lantern_Standing"], g2b(x, dy, -27.6))
    for i, (hx, hy, hz) in enumerate(((-19, gb.FLOOR_Y, -19), (19, gb.FLOOR_Y, -19), (-19, gb.FLOOR_Y, 19), (19, gb.FLOOR_Y, 19),
                                       (-16, gb.COURT_Y, 47), (16, gb.COURT_Y, 47))):
        place("Props", pr["DOJO_Prop_Brazier"], g2b(hx, hy, hz))
    for x in (-20.0, 20.0):  # hanging lanterns from the trusses over the aisles
        for z in (-18.0, -2.0, 14.0):
            place("Props", pr["DOJO_Prop_Lantern_Hanging"], g2b(x, gb.HALL_H - 0.65, z))
            light_marker("LIGHT_Lantern", g2b(x, gb.HALL_H - 2.1, z))
    elements = props_mod.ELEMENTS
    for i, x in enumerate((-13, -9, -5, 5, 9, 13)):  # north wall, above the perch, around the grand banner
        place("Props", pr["DOJO_Prop_Banner_" + elements[i]], g2b(x, 15.0, gb.HALL_N + 0.15))
    place("Deco", pr["DOJO_Prop_Banner_Grand"], g2b(0.0, 15.9, gb.HALL_N + 0.12))
    for side in (-1, 1):  # side walls, high between the pillars
        for j, z in enumerate((-18.0, 2.0, 16.0)):
            e = elements[(j * 2 + (0 if side < 0 else 1)) % 6]
            place("Props", pr["DOJO_Prop_Banner_" + e], g2b(side * (gb.HALL_X - 0.15), 15.0, z), -90.0 * side)
    for side in (-1, 1):  # training halls
        for dz in (-20.0, -6.0, 8.0):
            place("Props", pr["DOJO_Prop_Training_Dummy"], g2b(side * 38.0, 0.0, dz), -90.0 * side)
    racks = 0
    for side in (-1, 1):
        for rz in (-13.0, 2.0):
            racks += 1
            for suffix, src in (("", pr["DOJO_Prop_Weapon_Rack"]), ("_Broken", pr["DOJO_Prop_Weapon_Rack_Broken"])):
                ob = bpy.data.objects.new("DOJO_Break_Rack_%02d%s" % (racks, suffix), src.data)
                ob.location = g2b(side * 41.0, 0.0, rz)
                ob.rotation_euler = (0.0, 0.0, math.radians(-90.0 * side))
                bpy.data.collections[WORK].objects.link(ob)
                _extra.append(ob)
    cy = gb.COURT_Y
    for lx, lz in gb.COURT_LANTERNS:
        place("Props", pr["DOJO_Prop_Lantern_Stone"], g2b(lx, cy, lz))
    build_decor(pr)


def build_decor(pr):
    """Interior dressing (owner 2026-12-10: 'make it beautiful, not just a dojo')."""
    dy, F = gb.DAIS_Y, gb.FLOOR
    for sx in (-1, 1):
        place("DecoSolid", pr["DOJO_Prop_Brazier_Pedestal"], g2b(sx * 13.5, 0.0, -26.5))      # flanking the dais
        light_marker("LIGHT_Brazier", g2b(sx * 13.5, 2.4, -26.5))
        place("DecoSolid", pr["DOJO_Prop_Drum"], g2b(sx * 13.8, 0.0, -30.6))
        place("DecoSolid", pr["DOJO_Prop_Brazier_Pedestal"], g2b(sx * 24.5, 0.0, 27.0))       # front aisles
        light_marker("LIGHT_Brazier", g2b(sx * 24.5, 2.4, 27.0))
        place("DecoSolid", pr["DOJO_Prop_Brazier_Pedestal"], g2b(sx * 24.5, 0.0, -27.5))      # back aisles
        light_marker("LIGHT_Brazier", g2b(sx * 24.5, 2.4, -27.5))
        place("Deco", pr["DOJO_Prop_Candles"], g2b(sx * 6.4, dy, -28.2))
        place("Deco", pr["DOJO_Prop_Candles"], g2b(sx * 11.3, dy, -31.4))
    place("Deco", pr["DOJO_Prop_Candles"], g2b(0.0, dy + 0.87, -31.0))
    place("DecoSolid", pr["DOJO_Prop_Shrine"], g2b(0.0, 0.0, -35.6))
    # scrolls on the aisle walls under the balconies
    kinds = ("Mountain", "Wave")
    for side in (-1, 1):
        for k, z in enumerate((-30.0, -22.0, -6.0, 6.0, 22.0, 28.0)):
            place("Deco", pr["DOJO_Prop_Scroll_" + kinds[(k + (side > 0)) % 2]],
                  g2b(side * (gb.HALL_X - 0.05), 3.7, z), -90.0 * side)
    # railing lanterns on every other balcony railing segment
    rl = pr["DOJO_Prop_Lantern_Railing"]
    landings = [(16.0, 19.0), (-19.0, -16.0)]
    for side in (-1, 1):
        for a, _b in _railing_segments(gb.T1_N_IN, gb.HALL_S, landings)[::2]:
            place("Deco", rl, g2b(side * (gb.BAL_IN + 0.125), gb.T1_Y + 1.36, a))
    for a, _b in _railing_segments(-gb.BAL_IN, gb.BAL_IN)[::2]:
        place("Deco", rl, g2b(a, gb.T1_Y + 1.36, gb.T1_N_IN - 0.125))
    # more hanging lanterns over the fighting floor edges and the front aisles
    for x, z in ((-10, -10), (10, -10), (-10, 6), (10, 6), (-20, 26), (20, 26), (0, -26)):
        place("Deco", pr["DOJO_Prop_Lantern_Hanging"], g2b(x, gb.HALL_H - 0.65, z))
        light_marker("LIGHT_Lantern", g2b(x, gb.HALL_H - 2.1, z))
    # training halls: weapon displays on the end walls
    x0, x1, z0, z1 = gb.TRAIN
    for side in (-1, 1):
        for x in (36.0, 40.0):
            place("Deco", pr["DOJO_Prop_Weapon_Display"], g2b(side * x, 1.7, z0), 0.0)
            place("Deco", pr["DOJO_Prop_Weapon_Display"], g2b(side * x, 1.7, z1), 180.0)


def build_courtyard(pr):
    cx0, cx1, cz0, cz1 = gb.COURT
    cy = gb.COURT_Y
    tx0, tx1, tz0, tz1 = gb.TERRACE
    pz0, pz1 = gb.PATH_Z
    gh = gb.GATE_HALF

    def court(p):
        p.box(-90.0, 90.0, -95.0, 90.0, cy - 0.5, cy - 0.05, "Dojo_Grass")                # outer ground (to the cliff)
        p.box(cx0 - 10.5, cx1 + 10.5, -cz1, -cz0, cy - 0.5, cy, ST)   # courtyard paving, on under the wings (no grass seam)
        p.box(-gh, gh, -pz1, -(cz1 - 0.5), cy - 0.5, cy, ST)                               # path
        p.box(tx0, tx1, -tz1, -tz0, cy - 0.5, cy, ST)                                      # overlook terrace
        p.box(-10.0, 10.0, -34.0, -(gb.HALL_S + gb.WALL_T), cy, 0.0, ST, 0.08, kit._horizontal)  # podium
        fx0, fx1, fz0, fz1 = gb.PLATFORM                                                 # practice platform
        p.box(fx0, fx1, -fz1, -fz0, cy, cy + 0.05, "Dojo_FloorBoards", 0.02, kit._horizontal)
        band(p, [(fx1, -fz0), (fx1, -fz1), (fx0, -fz1), (fx0, -fz0)],
             [(fx1 - 0.6, -fz0 - 0.6), (fx1 - 0.6, -fz1 + 0.6), (fx0 + 0.6, -fz1 + 0.6), (fx0 + 0.6, -fz0 - 0.6)],
             cy + 0.05, cy + 0.065, TI)
        emblem(p, 0.0, -(fz0 + fz1) / 2, (fz1 - fz0) / 2 / gb.FLOOR, cy + 0.05, cy + 0.065)
        for x0, x1 in ((cx0, -gh - 1.2), (gh + 1.2, cx1)):                               # back wall with coping
            p.box(x0, x1, -(cz1 + 1.0), -cz1, cy, cy + 2.2, ST, 0.05, kit._vertical)
            p.taper_box((x0 + x1) / 2, -(cz1 + 0.5), cy + 2.2, cy + 2.5, x1 - x0 + 0.4, 1.4, x1 - x0 - 0.3, 0.7, "Dojo_RoofTile")
        # the dojo stands on a rock mesa above a wide valley
        p.box(-90.0, 90.0, -95.0, 90.0, cy - 40.0, cy - 0.5, "Dojo_Rock")
        p.box(-3000.0, 3000.0, -3000.0, 3000.0, cy - 42.0, cy - 40.0, "Dojo_Grass")   # wide: no edge at the horizon
    unique("Courtyard", "ART_Courtyard_Ground", court)
    sc = piece("DOJO_Stair_Court", lambda: kit.stair("DOJO_Stair_Court", 16.0, 4.5, 1.5, ST, ST))
    place_stair("Courtyard", sc, g2b(0.0, cy, 38.5), 0.0, 16.0, 4.5, 1.5)

    # rear gate (the exit) and the path/terrace railings
    col = bpy.data.collections[PIECES]
    gate = piece("DOJO_Pillar_Gate_8m", lambda: kit.pillar("DOJO_Pillar_Gate_8m", 8.0, col))
    gx = gh + 0.6
    for sx in (-1, 1):
        place("Courtyard", gate, g2b(sx * gx, cy, cz1 + 0.5))
    place("Courtyard", piece("DOJO_Beam_Timber_9m", lambda: kit.beam("DOJO_Beam_Timber_9m", 2 * gx, TI, 0.5, 0.65)), g2b(-gx, cy + 8.0, cz1 + 0.5))
    place("Courtyard", piece("DOJO_Roof_Ridge_10m", lambda: kit.ridge("DOJO_Roof_Ridge_10m", 2 * gx + 1.2)), g2b(-gx - 0.6, cy + 8.65, cz1 + 0.5))
    fin = piece("DOJO_Roof_Finial", lambda: kit.finial("DOJO_Roof_Finial"))
    for sx, rot in ((-1, 180.0), (1, 0.0)):
        place("Courtyard", fin, g2b(sx * (gx + 0.9), cy + 9.1, cz1 + 0.5), rot)

    def rail(length):
        name = "DOJO_Railing_%.2fm" % length
        return piece(name, lambda: kit.railing(name, length))
    for sx in (-1, 1):
        for a, b in _railing_segments(cz1 + 1.0, tz0, gap=0.0, segment=4.0):
            place("Courtyard", rail(b - a), g2b(sx * (gh + 0.2), cy, a), -90.0)
        for a, b in _railing_segments(tz0, tz1, gap=0.0, segment=4.0):
            place("Courtyard", rail(b - a), g2b(sx * (tx1 + 0.2), cy, a), -90.0)
    for a, b in _railing_segments(tx0, tx1, gap=0.0, segment=4.0):
        place("Courtyard", rail(b - a), g2b(a, cy, tz1 + 0.2))
    for a, b in list(_railing_segments(tx0, -gh, gap=0.0, segment=5.0)) + list(_railing_segments(gh, tx1, gap=0.0, segment=5.0)):
        place("Courtyard", rail(b - a), g2b(a, cy, tz0 - 0.2))

    # side wings: verandas with pillars, paper walls and tiled roofs, beyond the courtyard's edges; they run
    # from the main hall's front wall to the back wall, and their pillars carry the eaves
    wy = 7.3                                                   # wing roof top, above the courtyard ground
    wing_pillar = piece("DOJO_Pillar_Wing_6m6", lambda: kit.pillar("DOJO_Pillar_Wing_6m6", wy - 0.3 - 0.4, col))
    for side in (-1, 1):
        wz0, wz1 = cz0, cz1 - 2.0
        fx, wx, bx = side * 31.5, side * 33.5, side * 40.0
        npil = int(round((wz1 - wz0) / 4))
        for i in range(npil + 1):
            place("Courtyard", wing_pillar, g2b(fx, cy + 0.4, wz0 + i * (wz1 - wz0) / npil))
        wbeam = piece("DOJO_Beam_Wing_%.0fm" % (wz1 - wz0), lambda: kit.beam("DOJO_Beam_Wing_%.0fm" % (wz1 - wz0), wz1 - wz0, LA))
        place("Courtyard", wbeam, g2b(fx, cy + wy - 1.15, wz0), -90.0)
        wall_run_y = [(cy + 0.4, 4.0, ("window", "paper")), (cy + 4.4, 2.6, ("paper",))]
        wing_out = [(cy + 0.4, 4.0, ("pwindow", "plaster")), (cy + 4.4, 2.6, ("plaster",))]
        wall_run("z", wx, wz0, wz1, -90.0 * side, wall_run_y, near_rows=(0,))
        wall_run("z", bx, wz0, wz1, 90.0 * side, wing_out, near_rows=())                # back, seen from afar
        wall_run("x", wz1, side * 33.8, bx, 0.0, wing_out, near_rows=())

        def wing(p, side=side, wz0=wz0, wz1=wz1, fx=fx, wx=wx, bx=bx):
            a, b = sorted((fx - side * 0.8, bx))
            p.box(a, b, -wz1, -wz0, cy, cy + 0.4, PL, 0.03, kit._horizontal)               # veranda deck
            c, d = sorted((wx + side * 0.3, bx))
            p.box(c, d, -wz1, -wz0, cy + 0.4, cy + 7.0, TI)                                # wing body
            e, f = sorted((fx, bx))
            p.roof_grid([e, f], [-wz1 - 0.5, -wz0], lambda x, y: cy + wy, "Dojo_RoofTile", TI, 0.4)
        unique("Courtyard", "ART_Wing_%s" % ("W" if side < 0 else "E"), wing)
        # eaves on the courtyard front, the south end and the back (the north end meets the hall)
        z_s = wz1 + 0.5
        n = int(round((z_s - wz0) / 4))
        ln = (z_s - wz0) / n
        we = piece("DOJO_Roof_Eave_wing_%.2f" % ln, lambda: kit.roof_eave("DOJO_Roof_Eave_wing_%.2f" % ln, ln))
        end_len = abs(bx - fx) / 2
        wee = piece("DOJO_Roof_Eave_wingend_%.2f" % end_len, lambda: kit.roof_eave("DOJO_Roof_Eave_wingend_%.2f" % end_len, end_len))
        corner = piece("DOJO_Roof_Eave_Corner", lambda: kit.roof_corner("DOJO_Roof_Eave_Corner"))
        for i in range(n):
            if side > 0:   # front faces -X: pieces run +z; back faces +X: pieces run -z
                place("Roof", we, g2b(fx, cy + wy, wz0 + i * ln), -90.0)
                place("Roof", we, g2b(bx, cy + wy, z_s - i * ln), 90.0)
            else:
                place("Roof", we, g2b(fx, cy + wy, z_s - i * ln), 90.0)
                place("Roof", we, g2b(bx, cy + wy, wz0 + i * ln), -90.0)
        for i in range(2):  # south end, outward +z, pieces run +x
            place("Roof", wee, g2b(min(fx, bx) + i * end_len, cy + wy, z_s), 0.0)
        if side > 0:
            place("Roof", corner, g2b(fx, cy + wy, z_s), 270.0)
            place("Roof", corner, g2b(bx, cy + wy, z_s), 0.0)
        else:
            place("Roof", corner, g2b(fx, cy + wy, z_s), 0.0)
            place("Roof", corner, g2b(bx, cy + wy, z_s), 270.0)
        for e_name, z in ((pr["DOJO_Prop_Banner_Fire"] if side < 0 else pr["DOJO_Prop_Banner_Water"], 42.0),
                          (pr["DOJO_Prop_Banner_Earth"] if side < 0 else pr["DOJO_Prop_Banner_Lightning"], 56.0)):
            place("Deco", e_name, g2b(fx - side * 0.2, cy + 5.6, z), -90.0 * side)
        for x, z, name in ((side * 34.5, 38.0, "Barrel"), (side * 34.8, 39.4, "Crate"), (side * 34.4, 60.0, "Drum")):
            place("Deco", pr["DOJO_Prop_" + name], g2b(x, cy + 0.4, z), -90.0 * side)

    # pond: an uneven round shape, rocks around the rim, lilies, a little grass at the edge (walkable)
    import random
    rnd = random.Random(11)
    pcx, pcz, pr_ = gb.POND
    outline = []
    for k in range(20):
        a = 2 * math.pi * k / 20
        rad = pr_ * (1.0 + 0.16 * math.sin(3 * a + 1.0) + 0.08 * math.sin(5 * a + 2.3))
        outline.append((pcx + math.cos(a) * rad * 1.15, -(pcz + math.sin(a) * rad * 0.9)))

    def pond(p):
        flat_poly(p, outline, cy - 0.02, cy + 0.06, "Dojo_Water")
        for k, (x, y) in enumerate(outline):
            p.blob((x, y, cy + 0.05), rnd.uniform(0.45, 0.7), (1.3, 1.0, 0.32), "Dojo_Rock", 500 + k, 0.25)
    unique("Courtyard", "ART_Pond", pond)
    for k in range(8):
        a, d = rnd.uniform(0, 2 * math.pi), rnd.uniform(0.5, 2.8)
        place("Deco", pr["DOJO_Nature_Lily"], g2b(pcx + math.cos(a) * d * 1.15, cy + 0.065, pcz + math.sin(a) * d * 0.9), rnd.uniform(0, 360))
    for k in range(0, 20, 3):
        x, y = outline[k]
        place("Deco", pr["DOJO_Nature_Grass_%d" % (1 + k % 2)], Vector((x, y, cy)), rnd.uniform(0, 360))
    for (x, z, name) in ((pcx - 6.2, pcz - 3.0, "Rock_3"), (pcx + 5.6, pcz + 3.2, "Rock_1")):
        place("DecoSolid", pr["DOJO_Nature_" + name], g2b(x, cy, z), rnd.uniform(0, 360))

    # trees on the greybox trunk blocks, in pebble beds with a stone kerb, two bushes each, facing inwards
    bed = piece("DOJO_PebbleBed", lambda: _pebble_bed())
    for (x, z), name in zip(gb.COURT_TREES, ("Maple_1", "Maple_3", "Maple_2", "Pine_1")):
        place("Nature", pr["DOJO_Nature_" + name], g2b(x, cy, z), rnd.uniform(0, 360))
        place("Deco", bed, g2b(x, cy, z), rnd.uniform(0, 360))
        for k in range(8):  # grass growing in the pebbles, around the trunk
            ang = 2 * math.pi * k / 8 + rnd.uniform(-0.25, 0.25)
            d = rnd.uniform(0.9, 1.7)
            place("Deco", pr["DOJO_Nature_Grass_%d" % (1 + k % 2)], g2b(x + math.cos(ang) * d, cy + 0.03, z + math.sin(ang) * d), rnd.uniform(0, 360))
        to_c = Vector((0.0 - x, 50.0 - z))
        to_c.normalize()
        for turn, kind in ((0.75, "Bush_1"), (-0.75, "Bush_2")):
            d = Vector((to_c.x * math.cos(turn) - to_c.y * math.sin(turn), to_c.x * math.sin(turn) + to_c.y * math.cos(turn)))
            place("Deco", pr["DOJO_Nature_" + kind], g2b(x + d.x * 1.6, cy, z + d.y * 1.6), math.degrees(math.atan2(d.y, d.x)))
    for tx in (17.0, 20.5, 24.0):
        for tz in (55.0, 60.5):
            place("Props", pr["DOJO_Prop_Training_Post"], g2b(tx, cy, tz), -90.0)
    place("DecoSolid", pr["DOJO_Prop_Censer"], g2b(0.0, cy, 61.0))
    # path and terrace dressing (beyond the boundary walls: no collision needed)
    for sx in (-1, 1):
        for z in (71.0, 77.0):
            place("Deco", pr["DOJO_Prop_Lantern_Stone"], g2b(sx * 6.2, cy, z))
        place("Nature", pr["DOJO_Nature_Maple_%d" % (2 if sx < 0 else 1)], g2b(sx * 10.0, cy, 73.0), rnd.uniform(0, 360))
        place("Nature", pr["DOJO_Nature_Pine_2"], g2b(sx * 19.0, cy, 86.0), rnd.uniform(0, 360))
        place("DecoSolid", pr["DOJO_Prop_Lantern_Stone"], g2b(sx * (tx1 - 1.2), cy, tz1 - 1.2))
        place("DecoSolid", pr["DOJO_Prop_Bench"], g2b(sx * 6.0, cy, tz1 - 1.5), 180.0)


def _pebble_bed():
    """Raked pebble bed around a courtyard tree: a gravel disc inside a ring of kerb stones, two accent rocks."""
    kit._COLS["current"] = bpy.data.collections[PIECES]
    p = kit.Piece("DOJO_PebbleBed")
    p.prism(0, 0, -0.02, 0.035, 2.3, 2.3, "Dojo_Gravel", sides=12)
    for k in range(26):  # a closed kerb: stones overlap their neighbours, no gaps
        a = 2 * math.pi * k / 26
        p.blob((math.cos(a) * 2.45, math.sin(a) * 2.45, 0.07), 0.36, (1.35, 1.0, 0.5), ST, 700 + k, 0.12)
    for k, (x, y) in enumerate(((1.4, 0.7), (-1.2, -1.1))):
        p.blob((x, y, 0.15), 0.4, (1.2, 0.9, 0.6), "Dojo_Rock", 720 + k, 0.25)
    return p.finish(bpy.data.collections[PIECES])


def flat_poly(p, pts, z0, z1, mat):
    """Closed flat slab from an outline (Blender x, y), fan-triangulated from its centre (handles uneven shapes)."""
    tmp = bmesh.new()
    cxy = (sum(x for x, _ in pts) / len(pts), sum(y for _, y in pts) / len(pts))
    tc, bc = tmp.verts.new((*cxy, z1)), tmp.verts.new((*cxy, z0))
    top = [tmp.verts.new((x, y, z1)) for x, y in pts]
    bot = [tmp.verts.new((x, y, z0)) for x, y in pts]
    n = len(pts)
    for i in range(n):
        j = (i + 1) % n
        tmp.faces.new((tc, top[i], top[j]))
        tmp.faces.new((bc, bot[j], bot[i]))
        tmp.faces.new((top[i], bot[i], bot[j], top[j]))
    bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
    p.merge(tmp, mat)


def build_backdrop(pr):
    """Mesa cliffs, a ring of distant peaks, two waterfalls facing the overlook, trees (all far outside play)."""
    cy = gb.COURT_Y
    import random
    rnd = random.Random(23)
    col = bpy.data.collections[PIECES]
    peaks = []
    for k in range(14):  # a ring of peaks, taller and denser to the south (the overlook's view)
        a = -math.pi / 2 + (k / 14.0) * 2 * math.pi + rnd.uniform(-0.12, 0.12)
        dist = rnd.uniform(380, 520)
        south = max(0.0, math.sin(a))
        peaks.append((math.cos(a) * dist, math.sin(a) * dist + 20.0, rnd.uniform(90, 130), rnd.uniform(110, 150) + 55 * south))
    for i, (x, z, rad, h) in enumerate(peaks):
        m = piece("DOJO_Nature_Mountain_%d" % i, lambda i=i, rad=rad, h=h: props_mod.mountain(col, 40 + i, rad, h, "DOJO_Nature_Mountain_%d" % i))
        place("Backdrop", m, g2b(x, cy - 42.0, z), rnd.uniform(0, 360))
    for x, z, h, w in ((-95.0, 340.0, 105.0, 16.0), (120.0, 365.0, 125.0, 20.0)):  # cliffs with waterfalls
        def falls(p, x=x, z=z, h=h, w=w):
            base = cy - 41.0
            pass  # the cliff behind is a whole mountain (placed below), so no rock can float
            p.extrude_xz([(x - w / 2, base), (x + w / 2, base), (x + w * 0.35, base + h), (x - w * 0.35, base + h)],
                         -(z + 0.6), -(z + 0.2), "Dojo_Waterfall")
            for k in range(6):
                p.blob((x + rnd.uniform(-w, w), -(z - 3.0), base + 2.0), rnd.uniform(6, 10), (1.0, 0.7, 0.45), "Dojo_Waterfall", 90 + k, 0.2)
        unique("Backdrop", "ART_Waterfall_%d" % int(x), falls)
        cliff = piece("DOJO_Nature_Mountain_falls_%d" % int(x),
                      lambda x=x, h=h: props_mod.mountain(col, 90 + int(abs(x)), 55.0, h + 25.0, "DOJO_Nature_Mountain_falls_%d" % int(x)))
        place("Backdrop", cliff, g2b(x, cy - 42.0, z + 50.0), 0.0)
    for k in range(90):  # jagged rocks along the mesa's edges
        edge = rnd.randrange(4)
        t = rnd.uniform(-88, 88)
        x, z = ((t, 95.0), (t, -95.0), (90.0, t), (-90.0, t))[edge]
        place("Backdrop", pr["DOJO_Nature_Rock_3"], g2b(x, cy - rnd.uniform(8.0, 30.0), z), rnd.uniform(0, 360))  # below the rim
    for k in range(110):  # trees on the mesa around the dojo and in the valley
        far = k >= 55
        x = rnd.uniform(-85, 85) if not far else rnd.uniform(-330, 330)
        z = rnd.uniform(-88, 92) if not far else rnd.choice((rnd.uniform(110, 330), rnd.uniform(-330, -110)))
        if not far and (abs(x) < 47 and -42 < z < 97):
            continue
        y = cy if not far else cy - 40.0
        kind = rnd.choice(("Maple_1", "Maple_2", "Maple_3", "Pine_1", "Pine_2", "Pine_1"))
        place("Nature", pr["DOJO_Nature_" + kind], g2b(x, y, z), rnd.uniform(0, 360))


# ------------------------------------------------------------------ roofs
def build_roofs():
    X, N, S, T = gb.HALL_X + gb.WALL_T, gb.HALL_N - gb.WALL_T, gb.HALL_S + gb.WALL_T, gb.WALL_T
    width, depth = 2 * X, S - N
    nx, nz = int(round(width / 4)), int(round(depth / 4))
    lx, lz = width / nx, depth / nz
    ex = piece("DOJO_Roof_Eave_x", lambda: kit.roof_eave("DOJO_Roof_Eave_x", lx))
    ez = piece("DOJO_Roof_Eave_z", lambda: kit.roof_eave("DOJO_Roof_Eave_z", lz))
    corner = piece("DOJO_Roof_Eave_Corner", lambda: kit.roof_corner("DOJO_Roof_Eave_Corner"))
    brk = piece("DOJO_Bracket_Stack", lambda: kit.bracket_stack("DOJO_Bracket_Stack"))
    by = EAVE_Y - 1.8   # stack tops stay inside the eave slab
    for i in range(nx):
        place("Roof", ex, g2b(-X + i * lx, EAVE_Y, S), 0.0)                 # south (front)
        place("Roof", ex, g2b(X - i * lx, EAVE_Y, N), 180.0)                # north
        place("Roof", brk, g2b(-X + (i + 0.5) * lx, by, S + 0.25), 0.0)
        place("Roof", brk, g2b(X - (i + 0.5) * lx, by, N - 0.25), 180.0)
    for i in range(nz):
        place("Roof", ez, g2b(X, EAVE_Y, S - i * lz), 90.0)                 # east
        place("Roof", ez, g2b(-X, EAVE_Y, N + i * lz), -90.0)               # west
        place("Roof", brk, g2b(X + 0.25, by, S - (i + 0.5) * lz), 90.0)
        place("Roof", brk, g2b(-X - 0.25, by, N + (i + 0.5) * lz), -90.0)
    for pos, rot in ((g2b(X, EAVE_Y, S), 0.0), (g2b(X, EAVE_Y, N), 90.0), (g2b(-X, EAVE_Y, N), 180.0), (g2b(-X, EAVE_Y, S), 270.0)):
        place("Roof", corner, pos, rot)
    # skirt roof all round, between storeys 2 and 3 (the concept's tiered look); it clears the training-hall
    # roofs, so it runs unbroken down the sides instead of stopping in mid-air
    eave_ring(X, S, N, SKIRT_Y)

    # Stacked tiers: ring roof -> set-back storey -> eaves, twice, then the crowning hip.
    prev_inset, prev_top = 0.0, EAVE_Y
    for t, (inset, height) in enumerate(TIERS):
        hx, zs, zn = X - inset, S - inset, N + inset          # tier rectangle (Godot)
        ring_top = prev_top + (inset - prev_inset) * TIER_PITCH
        phx, pzs, pzn = X - prev_inset, S - prev_inset, N + prev_inset

        def ring(p, phx=phx, pzs=pzs, pzn=pzn, y0=prev_top, hx=hx, zs=zs, zn=zn, y1=ring_top):
            tmp = bmesh.new()
            outer = [(-phx, -pzs), (phx, -pzs), (phx, -pzn), (-phx, -pzn)]
            inner = [(-hx, -zs), (hx, -zs), (hx, -zn), (-hx, -zn)]
            T = [tmp.verts.new((x, y, y0)) for x, y in outer] + [tmp.verts.new((x, y, y1)) for x, y in inner]
            B = [tmp.verts.new((x, y, y0 - 0.4)) for x, y in outer] + [tmp.verts.new((x, y, y1 - 0.4)) for x, y in inner]
            for i in range(4):
                j = (i + 1) % 4
                tmp.faces.new((T[i], T[j], T[4 + j], T[4 + i]))
                tmp.faces.new((B[4 + i], B[4 + j], B[j], B[i]))
                tmp.faces.new((T[4 + i], T[4 + j], B[4 + j], B[4 + i]))
                tmp.faces.new((T[j], T[i], B[i], B[j]))
            bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
            p.merge(tmp, None, face_mats=lambda f: "Dojo_RoofTile" if f.normal.z > 0.35 else TI)
            for (ax, ay), (bx, by) in zip(outer, inner):  # hip ribs
                p.beam_between((ax, ay, y0), (bx, by, y1), 0.4, 0.22, 0.0, TI)
        unique("Roof", "ART_Roof_Ring_%d" % t, ring)
        base = ring_top - 0.4
        top = base + height
        rows = [(base, height, ("pwindow", "plaster"))]
        wall_run("x", zs, -hx, hx, 0.0, rows, near_rows=())                      # outer faces
        wall_run("x", zn, -hx, hx, 180.0, rows, near_rows=())
        wall_run("z", hx, zn, zs, 90.0, rows, near_rows=())
        wall_run("z", -hx, zn, zs, -90.0, rows, near_rows=())
        if t == 0:  # close the hall's ceiling at the first tier: a coffered timber ceiling, no inner walls
            def coffers(p, hx=hx, zs=zs, zn=zn, y=base - 0.05):
                p.box(-hx, hx, -zs, -zn, y, y + 0.15, TI)
                for k in range(int(2 * hx / 4) + 1):
                    x = -hx + k * (2 * hx / int(2 * hx / 4))
                    p.box(x - 0.18, x + 0.18, -zs, -zn, y - 0.35, y, LA)
                for k in range(int((zs - zn) / 4) + 1):
                    z = zn + k * ((zs - zn) / int((zs - zn) / 4))
                    p.box(-hx, hx, -z - 0.18, -z + 0.18, y - 0.35, y, LA)
            unique("Pillars", "ART_Ceiling_Coffers", coffers)
        def corner_posts(p, hx=hx, zs=zs, zn=zn, base=base, top=top):
            for x, y in ((-hx, -zs), (hx, -zs), (hx, -zn), (-hx, -zn)):
                p.box(x - 0.45, x + 0.45, y - 0.45, y + 0.45, base, top + 0.3, LA, 0.03, kit._vertical)
            p.box(-hx - 0.1, hx + 0.1, -zs - 0.1, -zn + 0.1, top, top + 0.35, TI)          # wall plate (covers the cavity)
        unique("Walls", "ART_Tier_Frame_%d" % t, corner_posts)
        eave_y = top + 0.6
        eave_ring(hx, zs, zn, eave_y, eave_y - 1.85)
        if t == 0:  # a railed veranda around the first tier, as in the concept's upper storey
            def veranda(p, hx=hx, zs=zs, zn=zn, y=ring_top):
                band(p, square_rect(hx + 1.6, zs + 1.6, zn - 1.6), square_rect(hx, zs, zn), y - 0.25, y, PL)
            unique("Roof", "ART_Tier_Veranda", veranda)

            def vrail(length):
                name = "DOJO_Railing_%.2fm" % length
                return piece(name, lambda: kit.railing(name, length))
            vx, vzs, vzn = hx + 1.5, zs + 1.5, zn - 1.5
            for a, b in _railing_segments(-vx, vx, gap=0.0, segment=4.4):
                place("Roof", vrail(b - a), g2b(a, ring_top, vzs))
                place("Roof", vrail(b - a), g2b(a, ring_top, vzn))
            for a, b in _railing_segments(vzn, vzs, gap=0.0, segment=4.4):
                place("Roof", vrail(b - a), g2b(vx, ring_top, a), -90.0)
                place("Roof", vrail(b - a), g2b(-vx, ring_top, a), -90.0)
        prev_inset, prev_top = inset, eave_y

    # crowning hip over the last tier
    inset = TIERS[-1][0]
    ux, uz0, uz1 = X - inset, S - inset, N + inset
    w, d = 2 * ux, uz0 - uz1
    uh = ux * CAP_PITCH
    ridge_half = (d - w) / 2
    top = prev_top

    def cap(p):
        tmp = bmesh.new()
        cz = -(uz0 + uz1) / 2
        b = [tmp.verts.new(v) for v in ((-ux, -uz0, top), (ux, -uz0, top), (ux, -uz1, top), (-ux, -uz1, top))]
        r1 = tmp.verts.new((0.0, cz - ridge_half, top + uh))
        r2 = tmp.verts.new((0.0, cz + ridge_half, top + uh))
        for f in ((b[0], b[1], r1), (b[1], b[2], r2, r1), (b[2], b[3], r2), (b[3], b[0], r1, r2), (b[3], b[2], b[1], b[0])):
            tmp.faces.new(f)
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
        p.merge(tmp, None, face_mats=lambda f: "Dojo_RoofTile" if f.normal.z > 0.35 else TI)
        t1, t2 = (0.0, cz - ridge_half, top + uh), (0.0, cz + ridge_half, top + uh)
        p.box(-0.5, 0.5, t1[1] - 0.6, t2[1] + 0.6, top + uh - 0.2, top + uh + 0.6, TI, 0.05)
        for c, tt in (((-ux, -uz0), t1), ((ux, -uz0), t1), ((ux, -uz1), t2), ((-ux, -uz1), t2)):
            p.beam_between((c[0], c[1], top), tt, 0.45, 0.25, 0.0, TI)
    unique("Roof", "ART_Roof_Cap", cap)
    fin = piece("DOJO_Roof_Finial", lambda: kit.finial("DOJO_Roof_Finial"))
    for z in (-(uz0 + uz1) / 2 - ridge_half - 0.4, -(uz0 + uz1) / 2 + ridge_half + 0.4):
        place("Roof", fin, Vector((0.0, z, top + uh + 0.5)))

    # interior trusses rising into the first tier: rafters, king posts, collar beams
    t0 = TIERS[0][0]
    hx0 = X - t0
    yb = EAVE_Y + t0 * TIER_PITCH - 0.4

    def trusses(p):
        for gz in (-10.0, -2.0, 6.0, 14.0, -18.0):
            y = -gz
            for sx in (-1, 1):
                p.beam_between((sx * gb.HALL_X, y, EAVE_Y - 0.4), (sx * (hx0 - 0.5), y, yb), 0.4, 0.0, 0.5, TI)
                p.box(sx * (hx0 - 0.5) - 0.2, sx * (hx0 - 0.5) + 0.2, y - 0.2, y + 0.2, EAVE_Y - 0.65, yb, TI)
            p.box(-(hx0 - 0.5), hx0 - 0.5, y - 0.22, y + 0.22, yb - 0.6, yb - 0.1, TI, 0.03)
    unique("Pillars", "ART_Trusses", trusses)

    # training halls: tiled flat roofs with eaves on the outer side and both ends
    x0, x1, z0, z1 = gb.TRAIN
    ty = gb.TRAIN_H + 0.5
    for side in (-1, 1):
        a, b = sorted((side * x0, side * (x1 + T)))
        za, zb = z0 - T, z1 + T

        def flat(p, a=a, b=b, za=za, zb=zb):
            p.roof_grid([a, b], [-zb, -za], lambda x, y: ty, "Dojo_RoofTile", TI, 0.5)
        unique("Roof", "ART_Roof_Train_%s" % ("W" if side < 0 else "E"), flat)
        long_n = int(round((zb - za) / 4))
        ll = (zb - za) / long_n
        el = piece("DOJO_Roof_Eave_train_%.2f" % ll, lambda: kit.roof_eave("DOJO_Roof_Eave_train_%.2f" % ll, ll))
        end_n = 3
        lend = (x1 + T - x0) / end_n
        ee = piece("DOJO_Roof_Eave_end_%.2f" % lend, lambda: kit.roof_eave("DOJO_Roof_Eave_end_%.2f" % lend, lend))
        outer = side * (x1 + T)
        for i in range(long_n):
            if side > 0:
                place("Roof", el, g2b(outer, ty, zb - i * ll), 90.0)
            else:
                place("Roof", el, g2b(outer, ty, za + i * ll), -90.0)
        for i in range(end_n):
            if side > 0:
                place("Roof", ee, g2b(x0 + i * lend, ty, zb), 0.0)
                place("Roof", ee, g2b(outer - i * lend, ty, za), 180.0)
            else:
                place("Roof", ee, g2b(outer + i * lend, ty, zb), 0.0)
                place("Roof", ee, g2b(-x0 - i * lend, ty, za), 180.0)
        if side > 0:
            place("Roof", corner, g2b(outer, ty, zb), 0.0)
            place("Roof", corner, g2b(outer, ty, za), 90.0)
        else:
            place("Roof", corner, g2b(outer, ty, za), 180.0)
            place("Roof", corner, g2b(outer, ty, zb), 270.0)


# ------------------------------------------------------------------ merge, validate, export
def merge(group):
    obs = _groups[group]
    if not obs:
        return None
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action="DESELECT")
    first = obs[0]
    first.data = first.data.copy()          # never edit a shared kit mesh
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = first
    bpy.ops.object.join()
    first.name = first.data.name = "ART_" + group
    first.data.transform(first.matrix_world)
    first.matrix_world.identity()
    return first


def build_all():
    for name in (WORK, PIECES):
        kit._fresh_collection(name)
    bpy.data.collections[PIECES].hide_render = True
    kit._COLS["current"] = bpy.data.collections[PIECES]
    props = props_mod.build_props(bpy.data.collections[PIECES])
    import re
    for o in props:  # a live scene may already hold props of the same name (Blender adds .001)
        o["base_name"] = re.sub(r"\.\d{3}$", "", o.name)
    build_floors()
    build_walls()
    build_balconies()
    build_railings()
    build_pillars()
    build_props(props)
    build_courtyard({o["base_name"]: o for o in props})
    build_backdrop({o["base_name"]: o for o in props})
    build_roofs()
    merged = [m for m in (merge(g) for g in GROUPS) if m is not None]
    for o in _extra:  # racks keep their own copies (light markers are empties)
        if o.type == "MESH":
            o.data = o.data.copy()
            o.data.name = o.name
    # drop the piece library (the merged meshes are independent now)
    for o in list(bpy.data.collections[PIECES].objects):
        bpy.data.objects.remove(o)
    return merged + _extra


def validate(objs):
    rep = {"objects": {}, "problems": [], "tris_total": 0}
    for o in objs:
        if o.type != "MESH":
            continue
        tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
        mats = sorted({m.name for m in o.data.materials})
        rep["objects"][o.name] = {"tris": tris, "mats": len(mats)}
        rep["tris_total"] += tris
        if "UVMap" not in o.data.uv_layers:
            rep["problems"].append(o.name + ": no UVMap")
        if any(not m.startswith("Dojo_") for m in mats):
            rep["problems"].append(o.name + ": material names")
    return rep


def export(root, objs):
    out = os.path.join(root, "assets", "environments", "grand_dojo", "dojo_art.glb")
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True, export_apply=True,
                              use_selection=True, export_extras=False, export_image_format="NONE")
    return out


def render(out_dir):
    os.makedirs(out_dir, exist_ok=True)
    scene = bpy.context.scene
    kit.setup_workbench()
    scene.display.shading.background_color = (0.42, 0.42, 0.52)
    roofless = ("ART_Roof", "ART_Nature", "ART_Backdrop")
    shots = {  # name: (camera, target, lens, hidden objects, sun shadows)
        "overview": (g2b(120, 75, 150), g2b(0, 4, 25), 24.0, (), True),
        "courtyard": (g2b(0, 3.0, 66), g2b(0, 9, 25), 22.0, (), True),
        "exterior_front": (g2b(0, 3.0, 66), g2b(0, 21, 20), 16.0, (), True),
        "exterior_east": (g2b(118, 22, -4), g2b(0, 18, -4), 20.0, (), True),
        "exterior_west": (g2b(-118, 22, -4), g2b(0, 18, -4), 20.0, (), True),
        "floor_to_dais": (g2b(9, 3.0, -12), g2b(0, 2.5, -30), 22.0, (), False),
        "wing_east": (g2b(12, 3.5, 58), g2b(31, 3.5, 44), 22.0, (), True),
        "court_tree_bed": (g2b(-19, 3.0, 44), g2b(-26, 0.5, 37.5), 26.0, (), True),
        "platform_corner": (g2b(-4, 4.0, 30), g2b(-11, 0, 45), 22.0, (), True),
        "entrance_windows": (g2b(-10, 3.0, 40), g2b(-10, 4, 31), 24.0, (), True),
        "exterior_three_quarter": (g2b(85, 32, 120), g2b(0, 20, 5), 22.0, (), True),
        "courtyard_pond": (g2b(-6, 3.5, 45), g2b(-22, 0, 62), 24.0, (), True),
        "gate_to_overlook": (g2b(0, 3.0, 52), g2b(0, 2, 95), 24.0, (), True),
        "overlook": (g2b(4, 3.0, 84), g2b(-30, 20, 230), 22.0, (), True),
        "interior_floor": (g2b(0, 3.0, 20), g2b(0, 7, -30), 20.0, (), False),
        "interior_balcony": (g2b(29, 6.4, 26), g2b(-6, 5, -12), 20.0, (), False),
        "ceiling": (g2b(0, 2.0, 20), g2b(0, 26, -4), 18.0, (), False),
        "training_hall": (g2b(38, 1.8, 16), g2b(38, 1.5, -26), 22.0, (), False),
        "cutaway_top": (g2b(0, 190, 30), g2b(0, 0, 28), 30.0, roofless, True),
    }
    written = []
    for name, (loc, target, lens, hidden, shadows) in shots.items():
        scene.display.shading.show_shadows = shadows
        for o in bpy.data.objects:
            if o.type == "MESH":
                o.hide_render = o.name in hidden or o.name.endswith("_Broken")
        cam = kit._camera("CAM_" + name, loc, target, lens)
        scene.camera = cam
        scene.render.filepath = os.path.join(out_dir, name + ".png")
        bpy.ops.render.render(write_still=True)
        written.append(scene.render.filepath)
        bpy.data.objects.remove(cam)
    return written


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    project = args[0] if args else os.getcwd()
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    objs = build_all()
    report = validate(objs)
    report["glb"] = export(project, objs)
    if len(args) > 1:
        report["renders"] = render(args[1])
    print("DOJO_ART_REPORT " + json.dumps(report))
    if report["problems"]:
        sys.exit(1)
