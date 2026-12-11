"""Stone Arena art: the architecture kit and its assembly on the greybox layout (environment-art stages 5-7).

Layering (Environment Art Direction): slate plinth -> sandstone body -> slate cap on every wall, parapet,
pier and gateway; one pier family; chamfers only on edges that catch light. Everything sits on the
greybox numbers (imported from greybox.py), so the visible art matches the collision.

Most pieces are built once in a FACE-LOCAL frame (origin at the arena centre, +X along an octagon face,
+Y outward = distance from the centre, Z up) and instanced on the faces that need them, rotated about Z.
Face k's outward normal is at 45 * (k + 1) degrees in Godot (see greybox.py); in Blender that local frame
is a Z rotation of -theta - 90 degrees.

Objects (all meshes start with ART_):
  ART_Floor, ART_Face_* (retaining wall, terrace paving, back wall, seating per face), ART_Parapet_*,
  ART_Stair_*, ART_Ramp_*, ART_Gateway_*, ART_Obelisk_*, ART_Brazier_*, ART_LowWall_*, ART_Statue_*,
  ART_Mesa_* (backdrop), ART_Monolith_## (the breakable standing stones; one object each so the game can
  raise them with their breakable greybox block). Empties LIGHT_Brazier_## / LIGHT_Crystal_## mark lights.

Run headless (build + validation + preview renders [+ GLB]):
  blender -b --factory-startup --python tools/blender/stone_arena/build_stone_art.py -- <project_root> [render_dir] [--export]
Run live (BlendRelay): runpy.run_path(<this file>, run_name="stone_art_live")["build_live"]()
Brief: Documentation/03 - Gameplay Systems/Stone Arena.md
"""

import importlib.util
import json
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Vector

_HERE = os.path.dirname(os.path.abspath(__file__))


def _load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


GB = _load("stone_greybox", os.path.join(_HERE, "greybox.py"))
TX = _load("stone_textures", os.path.join(_HERE, "textures.py"))
# The dojo kit's Piece builder (closed shells, chamfers, metric box UVs, painted PNG materials) pointed at
# this map's palette and textures.
KIT = _load("dojo_kit_lib", os.path.join(_HERE, "..", "grand_dojo", "build_dojo_kit.py"))
KIT.PALETTE = {
    "Stone_Floor": "8F8C84", "Stone_Sandstone": "9A7A58", "Stone_Slate": "4E5552", "Stone_Seat": "A88C6A",
    "Stone_Jade": "3F7A5A", "Stone_Bronze": "8A5A30", "Stone_Mesa": "7A4A34", "Stone_Ground": "9C8266",
    "Stone_Coals": "FF8A3A", "Stone_Glow_Fire": "FF6A2A", "Stone_Glow_Water": "3FB6FF",
    "Stone_Glow_Earth": "9FD45A", "Stone_Glow_Air": "E8F4FF",
}
KIT.TEXTURES = dict(TX.TEXTURES)
KIT.TEXTURES["Stone_Ground"] = ("stone_seat", 12.0)   # the desert floor beyond the seating: seat stone, larger
KIT.TEX_DIR = os.path.normpath(os.path.join(_HERE, "..", "..", "..", "assets", "materials", "textures", "stone_arena"))
KIT.WOOD = set()
KIT.EMISSIVE = {"Stone_Coals": 0.45, "Stone_Glow_Fire": 0.8, "Stone_Glow_Water": 0.8, "Stone_Glow_Earth": 0.8,
                "Stone_Glow_Air": 0.6}   # in-game glow threshold is low here: keep these a warm hint, not a bloom
Piece = KIT.Piece

COL = "STONE_Art"
TAN = math.tan(math.radians(22.5))
FA, TA, TY = GB.FLOOR_A, GB.TERRACE_A, GB.TERRACE_Y
BUDGET = {"ART_Face": 3000, "ART_Statue": 4000, "ART_Mesa": 400, "ART_Stair": 1500, "ART_Ramp": 1200,
          "ART_Gateway": 1500, "ART_Floor": 200}


def half(a):
    """Half length of an octagon face at apothem `a`."""
    return a * TAN


def face_rot(k):
    return math.radians(-45.0 * (k + 1) - 90.0)


def trap(p, a0, a1, z0, z1, m, x_clip=None):
    """Block filling the octagon slice between apothems a0 and a1 (face-local), optionally clipped to
    |x| <= x_clip at both ends (keeps a straight end where a stair or ramp cuts in)."""
    h0, h1 = half(a0), half(a1)
    if x_clip is not None:
        h0, h1 = min(h0, x_clip), min(h1, x_clip)
    c = []
    for z in (z0, z1):
        c += [(-h0, a0, z), (h0, a0, z), (h1, a1, z), (-h1, a1, z)]
    p.hexa(c, m)


def place(src, name, loc=(0, 0, 0), rot=0.0, col=None):
    ob = bpy.data.objects.new(name, src.data)
    (col or bpy.data.collections[COL]).objects.link(ob)
    ob.location = loc
    ob.rotation_euler = (0.0, 0.0, rot)
    return ob


def godot(x, y, z):
    return GB.to_blender(x, y, z)


# ------------------------------------------------------------------ face-local pieces

def face_piece(name, col, stair=False, ramp=False):
    """One octagon face: retaining wall (slate plinth, sandstone courses, slate coping) with a pier at each
    end, the terrace paving, the back wall with its coping, and three tiers of seating benches."""
    p = Piece(name)
    hf = half(FA)
    # Retaining wall face (front plane at the collision line, apothem FA; slightly proud plinth and coping).
    p.box(-hf, hf, FA - 0.12, FA + 0.6, 0.0, 0.4, "Stone_Slate", 0.06, KIT._horizontal)
    p.box(-hf, hf, FA - 0.02, FA + 0.6, 0.4, TY - 0.32, "Stone_Sandstone")
    p.box(-hf - 0.1, hf + 0.1, FA - 0.16, FA + 0.6, TY - 0.32, TY, "Stone_Slate", 0.08, KIT._horizontal)
    # Terrace paving (flush with the greybox top) and a slate kerb along the back.
    trap(p, FA + 0.6, TA - 0.4, TY - 0.3, TY, "Stone_Floor")
    trap(p, TA - 0.4, TA, TY - 0.3, TY + 0.15, "Stone_Slate")
    # Back wall: sandstone body, slate string course and coping; three tall niches read at a distance.
    hb = half(TA)
    p.box(-hb, hb, TA, TA + 1.0, TY, TY + 0.5, "Stone_Slate", 0.06, KIT._horizontal)
    p.box(-hb, hb, TA + 0.05, TA + 1.0, TY + 0.5, 7.4, "Stone_Sandstone")
    p.box(-hb - 0.1, hb + 0.1, TA - 0.12, TA + 1.0, 7.4, 8.0, "Stone_Slate", 0.08, KIT._horizontal)
    for x in (-hb * 0.55, 0.0, hb * 0.55):
        p.box(x - 1.1, x + 1.1, TA - 0.02, TA + 0.04, TY + 0.9, 6.6, "Stone_Slate")       # niche panel
        p.box(x - 1.35, x + 1.35, TA - 0.1, TA + 0.04, 6.6, 6.95, "Stone_Sandstone", 0.05)  # niche lintel
    # Seating: three tiers, each three benches (0.5 m rise, 1 m deep), slate edge on each tier.
    z = 8.0
    a = TA + 1.0
    for tier_top in (9.5, 11.0, 12.5):
        for step in range(3):
            z_top = z + 0.5 * (step + 1)
            trap(p, a + step, a + 3.0, GB.BASE_Y, z_top, "Stone_Seat")
        trap(p, a + 2.85, a + 3.0, z + 1.5, z + 1.62, "Stone_Slate")
        z, a = tier_top, a + 3.0
    trap(p, a, a + 1.0, GB.BASE_Y, z + 1.0, "Stone_Sandstone")      # crown wall
    trap(p, a - 0.1, a + 1.1, z + 1.0, z + 1.35, "Stone_Slate")
    # Piers at both ends of the retaining wall, set back onto the terrace corner (they collide in game).
    return p.finish(col)


def pier_piece(name, col):
    """Corner pier on the octagon vertex, behind the wall line: slate base, sandstone shaft, slate cap with
    a small stepped pyramid. Origin at its base centre."""
    p = Piece(name)
    p.box(-0.75, 0.75, -0.75, 0.75, 0.0, 0.35, "Stone_Slate", 0.06)
    p.box(-0.6, 0.6, -0.6, 0.6, 0.35, 1.7, "Stone_Sandstone", 0.05, KIT._vertical)
    p.box(-0.72, 0.72, -0.72, 0.72, 1.7, 1.95, "Stone_Slate", 0.06, KIT._horizontal)
    p.taper_box(0, 0, 1.95, 2.45, 1.1, 1.1, 0.3, 0.3, "Stone_Slate")
    return p.finish(col)


def parapet_piece(name, col, length):
    """1 m parapet run along +X from the origin; front (floor side) at y 0, depth +Y 0.5."""
    p = Piece(name)
    t = GB.PARAPET_T
    p.box(0.0, length, -0.04, t + 0.04, 0.0, 0.18, "Stone_Slate", 0.04, KIT._horizontal)
    p.box(0.08, length - 0.08, 0.04, t - 0.04, 0.18, 0.82, "Stone_Sandstone", 0.04, KIT._vertical)
    p.box(-0.04, length + 0.04, -0.06, t + 0.06, 0.82, 1.0, "Stone_Slate", 0.05, KIT._horizontal)
    return p.finish(col)


def stair_piece(name, col):
    """Gate stair, face-local: foot at y FA - STAIR_LEN on the floor, head at the wall line (y FA) at the
    terrace height; ten steps whose tops straddle the hidden slope; sloped balustrades on both sides."""
    p = Piece(name)
    w, run, n = GB.STAIR_HALF, GB.STAIR_LEN, 10
    y_foot = FA - run
    rail = GB.SIDE_RAIL_T
    for i in range(n):
        y0 = y_foot + run * i / n
        top = TY * (i + 0.5) / n + 0.125
        p.box(-w + rail, w - rail, y0, FA, 0.0, min(top, TY), "Stone_Floor", 0.04,
              lambda e: KIT._horizontal(e))
    for x0, x1 in ((-w, -w + rail), (w - rail, w)):
        # sloped balustrade: sandstone body, slate cap following the slope, newel posts at the foot
        h = GB.PARAPET_H
        p.extrude_yz([(y_foot, 0.0), (FA, 0.0), (FA, TY + h - 0.15), (y_foot, h - 0.15)], x0, x1, "Stone_Sandstone")
        p.extrude_yz([(y_foot, h - 0.15), (FA, TY + h - 0.15), (FA, TY + h), (y_foot, h)], x0 - 0.05, x1 + 0.05, "Stone_Slate")
        p.box(x0 - 0.1, x1 + 0.1, y_foot - 0.15, y_foot + 0.5, 0.0, h + 0.35, "Stone_Slate", 0.06)
    return p.finish(col)


def ramp_piece(name, col):
    """Diagonal ramp, face-local: along the wall (x -4.5..4.5, rising with +x), y from the wall line FA to
    FA - RAMP_DEPTH; flat steps with tops on the hidden slope; balustrade on the floor side."""
    p = Piece(name)
    hl, depth, n = GB.RAMP_HALF, GB.RAMP_DEPTH, 10
    rail = GB.SIDE_RAIL_T
    y_out, y_in = FA, FA - depth
    for i in range(n):
        x0 = -hl + 2 * hl * i / n
        top = TY * (i + 0.5) / n + 0.125
        p.box(x0, hl, y_in + rail, y_out, 0.0, min(top, TY), "Stone_Floor", 0.04, KIT._horizontal)
    h = GB.PARAPET_H
    p.extrude_xz([(-hl, 0.0), (hl, 0.0), (hl, TY + h - 0.15), (-hl, h - 0.15)], y_in, y_in + rail, "Stone_Sandstone")
    p.extrude_xz([(-hl, h - 0.15), (hl, TY + h - 0.15), (hl, TY + h), (-hl, h)], y_in - 0.05, y_in + rail + 0.05, "Stone_Slate")
    p.box(-hl - 0.15, -hl + 0.5, y_in - 0.1, y_in + rail + 0.1, 0.0, h + 0.35, "Stone_Slate", 0.06)
    return p.finish(col)


def gateway_piece(name, col):
    """Team gate, face-local on the stair head: two tapered pylons (slate base, sandstone shaft with
    slate bands, flared slate cap) and a stepped lintel carrying a jade arena emblem on both faces."""
    p = Piece(name)
    y = GB.GATE_Z
    px, pw = GB.GATE_PYLON_X, GB.GATE_PYLON_W
    for sx in (-1, 1):
        x = sx * px
        p.box(x - pw / 2 - 0.25, x + pw / 2 + 0.25, y - pw / 2 - 0.25, y + pw / 2 + 0.25, TY, TY + 0.6, "Stone_Slate", 0.08)
        p.taper_box(x, y, TY + 0.6, GB.GATE_TOP - 1.6, pw, pw, pw * 0.82, pw * 0.82, "Stone_Sandstone")
        for zb in (TY + 2.6, TY + 4.6):
            p.box(x - pw * 0.47, x + pw * 0.47, y - pw * 0.47, y + pw * 0.47, zb, zb + 0.22, "Stone_Slate", 0.04)
        p.taper_box(x, y, GB.GATE_TOP - 1.6, GB.GATE_TOP - 1.4, pw * 0.82, pw * 0.82, pw * 1.1, pw * 1.1, "Stone_Slate")
    span = px + pw / 2 + 0.6
    p.box(-span, span, y - pw / 2 - 0.1, y + pw / 2 + 0.1, GB.GATE_TOP - 1.4, GB.GATE_TOP - 0.3, "Stone_Sandstone", 0.06)
    p.box(-span - 0.3, span + 0.3, y - pw / 2 - 0.25, y + pw / 2 + 0.25, GB.GATE_TOP - 0.3, GB.GATE_TOP + 0.1, "Stone_Slate", 0.08, KIT._horizontal)
    p.box(-span * 0.55, span * 0.55, y - pw / 2 - 0.1, y + pw / 2 + 0.1, GB.GATE_TOP + 0.1, GB.GATE_TOP + 0.55, "Stone_Slate", 0.06, KIT._horizontal)
    # Emblem: a jade diamond plate with a raised peak glyph (our own design: three angular peaks).
    for face_y, d in ((y - pw / 2 - 0.1, -1), (y + pw / 2 + 0.1, 1)):
        yy0, yy1 = sorted((face_y, face_y + d * 0.12))
        zc = GB.GATE_TOP - 0.85
        p.extrude_xz([(0.0, zc - 0.52), (0.52, zc), (0.0, zc + 0.52), (-0.52, zc)], yy0, yy1, "Stone_Slate")
        yy0, yy1 = sorted((face_y + d * 0.12, face_y + d * 0.2))
        p.extrude_xz([(0.0, zc - 0.42), (0.42, zc), (0.0, zc + 0.42), (-0.42, zc)], yy0, yy1, "Stone_Jade")
        yy0, yy1 = sorted((face_y + d * 0.2, face_y + d * 0.26))
        for cx, sz in ((0.0, 0.3), (-0.17, 0.19), (0.17, 0.19)):
            p.extrude_xz([(cx - sz * 0.6, zc - 0.2), (cx + sz * 0.6, zc - 0.2), (cx, zc - 0.2 + sz * 1.2)], yy0, yy1, "Stone_Slate")
    return p.finish(col)


def obelisk_piece(name, col, element):
    """Elemental obelisk (replaces the legacy shrines): stepped slate plinth, tapered sandstone shaft with
    a jade band, slate pyramidion, a glowing faceted crystal set in its tip. Origin at base centre."""
    p = Piece(name)
    w = GB.OBELISK_W
    p.box(-w * 0.85, w * 0.85, -w * 0.85, w * 0.85, 0.0, 0.3, "Stone_Slate", 0.06)
    p.box(-w * 0.65, w * 0.65, -w * 0.65, w * 0.65, 0.3, 0.6, "Stone_Slate", 0.05)
    p.taper_box(0, 0, 0.6, GB.OBELISK_H - 0.7, w * 0.9, w * 0.9, w * 0.62, w * 0.62, "Stone_Sandstone")
    p.taper_box(0, 0, 2.2, 2.45, w * 0.8, w * 0.8, w * 0.79, w * 0.79, "Stone_Jade")
    p.taper_box(0, 0, GB.OBELISK_H - 0.7, GB.OBELISK_H - 0.15, w * 0.66, w * 0.66, w * 0.2, w * 0.2, "Stone_Slate")
    c = GB.OBELISK_H + 0.25
    tmp = bmesh.new()
    bmesh.ops.create_icosphere(tmp, subdivisions=1, radius=1.0)
    for v in tmp.verts:   # a tall octahedral-ish crystal
        v.co = Vector((v.co.x * 0.28, v.co.y * 0.28, c + v.co.z * 0.55))
    p.merge(tmp, "Stone_Glow_" + element)
    return p.finish(col)


def brazier_piece(name, col):
    """Bronze brazier on a slate pedestal; coals emissive. Origin at base centre."""
    p = Piece(name)
    p.box(-0.55, 0.55, -0.55, 0.55, 0.0, 0.25, "Stone_Slate", 0.05)
    p.taper_box(0, 0, 0.25, 0.95, 0.7, 0.7, 0.45, 0.45, "Stone_Slate")
    p.prism(0, 0, 0.95, 1.35, 0.42, 0.75, "Stone_Bronze", sides=8)
    p.prism(0, 0, 1.33, 1.42, 0.68, 0.68, "Stone_Coals", sides=8)
    return p.finish(col)


def monolith_piece(name, col, seed):
    """Standing stone matching the greybox block (1.6 x 2.2 x 3.5 m): slightly tapered slate with a chiselled,
    leaning top facet and a jade vein; origin at its base centre (Blender: x across, y along the block)."""
    rnd = random.Random(seed)
    p = Piece(name)
    sx, h, sz = GB.MONOLITH_SIZE
    top = h + rnd.uniform(0.15, 0.45)
    lean = rnd.choice((-1, 1)) * 0.35
    corners = [(-sx / 2, -sz / 2, 0.0), (sx / 2, -sz / 2, 0.0), (sx / 2, sz / 2, 0.0), (-sx / 2, sz / 2, 0.0),
               (-sx * 0.42, -sz * 0.44, h - 0.3), (sx * 0.42, -sz * 0.44, h - 0.3 + lean),
               (sx * 0.42, sz * 0.44, top + lean), (-sx * 0.42, sz * 0.44, top)]
    p.hexa(corners, "Stone_Slate")
    p.box(-sx * 0.47, sx * 0.47, -0.05 - sz * 0.47, -sz * 0.47 + 0.02, 1.0, 1.25, "Stone_Jade")
    p.box(-sx * 0.55, sx * 0.55, -sz * 0.55, sz * 0.55, 0.0, 0.25, "Stone_Slate", 0.05, KIT._horizontal)
    return p.finish(col)


def low_wall_piece(name, col):
    """5 x 0.8 x 1.2 m cover wall: three sandstone blocks of uneven width on a slate footing, slate cap."""
    p = Piece(name)
    lx, ly, lz = GB.LOW_WALL_SIZE
    p.box(-lx / 2 - 0.05, lx / 2 + 0.05, -lz / 2 - 0.05, lz / 2 + 0.05, 0.0, 0.2, "Stone_Slate", 0.04, KIT._horizontal)
    edges = (-lx / 2, -0.7, 0.9, lx / 2)
    for x0, x1 in zip(edges[:-1], edges[1:]):
        p.box(x0 + 0.03, x1 - 0.03, -lz / 2 + 0.03, lz / 2 - 0.03, 0.2, ly - 0.2, "Stone_Sandstone", 0.06)
    p.box(-lx / 2 - 0.05, lx / 2 + 0.05, -lz / 2 - 0.06, lz / 2 + 0.06, ly - 0.2, ly, "Stone_Slate", 0.05, KIT._horizontal)
    return p.finish(col)


def statue_piece(name, col, scale=1.8):
    """Seated guardian carved from the cliff, face-local behind the seating facing the arena (-Y): a monk-like
    figure, legs crossed, hands resting on a great stone disc with the jade peak emblem. Angular masses only.
    Built at unit proportions and scaled so the head and shoulders clear the seating crown (y 13.9)."""
    p = Piece(name)
    S = scale
    y = GB.STATUE_X + 2.0
    z0 = GB.BASE_Y

    def Z(v):
        return z0 + v * S
    p.box(-6.5 * S, 6.5 * S, y - 4.5 * S, y + 4.5 * S, z0, Z(3.0), "Stone_Slate", 0.25, KIT._horizontal)   # plinth
    p.box(-5.5 * S, 5.5 * S, y - 4.0 * S, y + 4.0 * S, Z(3.0), Z(3.6), "Stone_Mesa", 0.15)
    p.taper_box(0, y, Z(3.6), Z(6.4), 10.5 * S, 7.0 * S, 9.0 * S, 6.2 * S, "Stone_Mesa")                 # crossed legs
    p.taper_box(0, y + 0.8 * S, Z(6.4), Z(13.0), 6.0 * S, 4.2 * S, 7.2 * S, 4.0 * S, "Stone_Mesa")      # torso
    p.taper_box(0, y + 0.8 * S, Z(13.0), Z(13.8), 7.6 * S, 4.0 * S, 3.0 * S, 2.6 * S, "Stone_Mesa")     # shoulders
    for sx in (-1, 1):                                                                                          # arms
        p.beam_between((sx * 3.5 * S, y + 0.4 * S, Z(12.8)), (sx * 2.2 * S, y - 1.8 * S, Z(7.0)), 1.5 * S, 0.75 * S, 0.75 * S,
                       "Stone_Mesa")
    p.prism(0, y + 0.8 * S, Z(13.8), Z(14.6), 1.0 * S, 0.95 * S, "Stone_Mesa", sides=8)                 # neck
    p.prism(0, y + 0.8 * S, Z(14.6), Z(17.2), 1.55 * S, 1.35 * S, "Stone_Mesa", sides=8)                # head
    p.prism(0, y + 0.8 * S, Z(17.2), Z(18.2), 0.8 * S, 0.35 * S, "Stone_Slate", sides=8)                     # topknot
    p.box(-1.2 * S, 1.2 * S, y + 0.8 * S - 1.55 * S, y + 0.8 * S - 1.3 * S, Z(15.6), Z(15.85), "Stone_Slate")  # brow band
    cy = y - 3.2 * S   # stone disc held upright in front of the lap, jade emblem facing the arena
    p.prism_axis((0, cy, Z(8.6)), 2.6 * S, 2.6 * S, 0.6 * S, "Stone_Slate", sides=12, axis="y")
    p.prism_axis((0, cy - 0.32 * S, Z(8.6)), 1.7 * S, 1.7 * S, 0.08 * S, "Stone_Jade", sides=12, axis="y")
    return p.finish(col)


def floor_piece(name, col):
    """Fighting floor: calm flagstones with a slate border band at the wall foot (frames the play area)."""
    p = Piece(name)
    oct_in = [(v[0], -v[1]) for v in GB.octagon(FA - 1.2)]
    oct_out = [(v[0], -v[1]) for v in GB.octagon(FA)]
    tmp = bmesh.new()
    top = [tmp.verts.new((x, y, 0.0)) for x, y in oct_in]
    bot = [tmp.verts.new((x, y, -0.3)) for x, y in oct_in]
    tmp.faces.new(top)
    tmp.faces.new(bot[::-1])
    for i in range(8):
        j = (i + 1) % 8
        tmp.faces.new((top[i], bot[i], bot[j], top[j]))
    bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
    p.merge(tmp, "Stone_Floor")
    for i in range(8):   # border band, one slab per face
        j = (i + 1) % 8
        tmp = bmesh.new()
        ring = [oct_in[i], oct_in[j], oct_out[j], oct_out[i]]
        t = [tmp.verts.new((x, y, 0.0)) for x, y in ring]
        b = [tmp.verts.new((x, y, -0.3)) for x, y in ring]
        tmp.faces.new(t)
        tmp.faces.new(b[::-1])
        for a in range(4):
            c = (a + 1) % 4
            tmp.faces.new((t[a], b[a], b[c], t[c]))
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
        p.merge(tmp, "Stone_Slate")
    return p.finish(col)


def ground_piece(name, col):
    """Desert floor beyond the seating (out of bounds), a big flat octagon just below the arena base."""
    p = Piece(name)
    tmp = bmesh.new()
    pts = [(v[0], -v[1]) for v in GB.octagon(400.0)]
    top = [tmp.verts.new((x, y, GB.BASE_Y - 0.05)) for x, y in pts]
    bot = [tmp.verts.new((x, y, GB.BASE_Y - 1.0)) for x, y in pts]
    tmp.faces.new(top)
    tmp.faces.new(bot[::-1])
    for i in range(8):
        j = (i + 1) % 8
        tmp.faces.new((top[i], bot[i], bot[j], top[j]))
    bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
    p.merge(tmp, "Stone_Ground")
    return p.finish(col)


def mesa_piece(name, col, seed, radius, height):
    """Backdrop mesa: an irregular 7-9 sided flat-topped butte with a stepped talus skirt, banded strata."""
    rnd = random.Random(seed)
    p = Piece(name)
    sides = rnd.randint(7, 9)
    rs = [radius * rnd.uniform(0.75, 1.15) for _ in range(sides)]

    def ring(scale, z, tmp):
        return [tmp.verts.new((math.cos(2 * math.pi * i / sides) * rs[i] * scale,
                               math.sin(2 * math.pi * i / sides) * rs[i] * scale, z)) for i in range(sides)]
    tmp = bmesh.new()
    levels = [ring(1.16, GB.BASE_Y, tmp), ring(1.06, height * 0.2, tmp), ring(1.0, height * 0.3, tmp),
              ring(0.9, height, tmp)]
    tmp.faces.new(levels[0][::-1])
    tmp.faces.new(levels[-1])
    for a, b in zip(levels[:-1], levels[1:]):
        for i in range(sides):
            j = (i + 1) % sides
            tmp.faces.new((a[i], a[j], b[j], b[i]))
    bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
    p.merge(tmp, "Stone_Mesa")
    return p.finish(col)


# ------------------------------------------------------------------ assembly

def _kit_col():
    col = KIT._fresh_collection("STONE_Kit")
    col.hide_render = True
    return col


def build_all():
    kit_col = _kit_col()
    col = KIT._fresh_collection(COL)
    kit = {
        "face": face_piece("KIT_Face", kit_col),
        "pier": pier_piece("KIT_Pier", kit_col),
        "stair": stair_piece("KIT_Stair", kit_col),
        "ramp": ramp_piece("KIT_Ramp", kit_col),
        "gateway": gateway_piece("KIT_Gateway", kit_col),
        "brazier": brazier_piece("KIT_Brazier", kit_col),
        "low_wall": low_wall_piece("KIT_LowWall", kit_col),
        "statue": statue_piece("KIT_Statue", kit_col),
    }
    for e in ("Fire", "Water", "Earth", "Air"):
        kit["obelisk_" + e] = obelisk_piece("KIT_Obelisk_" + e, kit_col, e)
    seg = GB.PARAPET_SEG
    kit["parapet"] = parapet_piece("KIT_Parapet_4m", kit_col, seg)

    place(floor_piece("KIT_Floor", kit_col), "ART_Floor")
    place(ground_piece("KIT_Ground", kit_col), "ART_Ground")
    hf = half(FA)
    lights = 0
    for k in range(8):
        r = face_rot(k)
        place(kit["face"], "ART_Face_%d" % k, rot=r)
        # Pier on the vertex between this face and the next, pushed back onto the terrace corner.
        ang = math.radians(45.0 * (k + 1) + 22.5)
        rr = (FA / math.cos(math.radians(22.5))) + 1.0
        place(kit["pier"], "ART_DecoSolid_Pier_%d" % k, godot(math.cos(ang) * rr, TY, math.sin(ang) * rr), r)
        # Parapet runs, the same segments as the greybox.
        u = -hf + 0.6
        idx = 0
        while u + seg <= hf - 0.6 + 1e-6:
            u0, u1 = u, u + seg
            u += seg + GB.PARAPET_GAP
            if k in (1, 5) and u1 > -GB.STAIR_HALF - 0.5 and u0 < GB.STAIR_HALF + 0.5:
                continue
            if k % 2 == 0 and u1 > 0.0:
                continue
            x, z = GB.on_face(k, FA, u0, 0.0)
            idx += 1
            place(kit["parapet"], "ART_Parapet_%d_%d" % (k, idx), godot(x, TY, z), r)
        if k in (1, 5):
            place(kit["stair"], "ART_Stair_%d" % k, rot=r)
            place(kit["gateway"], "ART_Gateway_%d" % k, rot=r)
            for sx in (-1, 1):
                x, z = GB.on_face(k, GB.GATE_Z + 1.0, sx * (GB.GATE_PYLON_X + 2.0), 0.0)
                b = place(kit["brazier"], "ART_DecoSolid_Brazier_%d_%d" % (k, sx + 1), godot(x, TY, z), r)
                lights += 1
                e = bpy.data.objects.new("LIGHT_Brazier_%02d" % lights, None)
                col.objects.link(e)
                e.location = b.location + Vector((0, 0, 1.9))
        if k % 2 == 0:
            place(kit["ramp"], "ART_Ramp_%d" % k, rot=r)
            element = ("Fire", "Water", "Earth", "Air")[k // 2]
            x, z = GB.on_face(k, GB.OBELISK_A, -2.5, 0.0)
            o = place(kit["obelisk_" + element], "ART_DecoSolid_Obelisk_" + element, godot(x, TY, z), r)
            e = bpy.data.objects.new("LIGHT_Crystal_%s" % element, None)
            col.objects.link(e)
            e.location = o.location + Vector((0, 0, GB.OBELISK_H + 0.3))
        if k in (3, 7):
            place(kit["statue"], "ART_Statue_%d" % k, rot=r)
    for i, (x, z) in enumerate(GB.LOW_WALLS, start=1):
        place(kit["low_wall"], "ART_LowWall_%02d" % i, godot(x, 0.0, z))
    for i, (x, z) in enumerate(GB.MONOLITHS, start=1):
        src = monolith_piece("KIT_Monolith_%02d" % i, kit_col, seed=40 + i)
        place(src, "ART_Monolith_%02d" % i, godot(x, 0.0, z))
    rnd = random.Random(7)
    for i in range(14):   # backdrop mesas in two rings, gaps toward the gates so the sky frames them
        ang = 2 * math.pi * (i + rnd.uniform(-0.25, 0.25)) / 14
        dist = rnd.uniform(85.0, 150.0)
        src = mesa_piece("KIT_Mesa_%02d" % i, kit_col, 100 + i, rnd.uniform(14.0, 26.0), rnd.uniform(18.0, 42.0))
        place(src, "ART_Mesa_%02d" % i, Vector((math.cos(ang) * dist, math.sin(ang) * dist, 0.0)))
    for m in list(bpy.data.materials):
        if m.name.startswith("Stone_") and m.users == 0:
            bpy.data.materials.remove(m)
    return kit


def validate():
    report = {"pieces": {}, "problems": [], "tris_total": 0}
    for ob in bpy.data.collections["STONE_Kit"].objects:
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        tris = sum(len(f.verts) - 2 for f in bm.faces)
        loose = sum(1 for v in bm.verts if not v.link_faces)
        zero = sum(1 for f in bm.faces if f.calc_area() < 1e-7)
        bm.free()
        uses = sum(1 for o in bpy.data.collections[COL].objects if o.data == ob.data)
        budget = next((b for pre, b in BUDGET.items() if ob.name.replace("KIT_", "ART_").startswith(pre)), 1000)
        mats = [m.name for m in ob.data.materials]
        report["pieces"][ob.name] = {"tris": tris, "uses": uses}
        report["tris_total"] += tris * uses
        for bad, label in ((tris > budget, "over budget %d > %d" % (tris, budget)), (loose, "loose verts %d" % loose),
                           (zero, "zero-area faces %d" % zero), ("UVMap" not in ob.data.uv_layers, "no UVMap"),
                           (any(not m.startswith("Stone_") for m in mats), "material names")):
            if bad:
                report["problems"].append("%s: %s" % (ob.name, label))
    return report


def render(out_dir):
    os.makedirs(out_dir, exist_ok=True)
    scene = bpy.context.scene
    KIT.setup_workbench()
    scene.display.shading.background_color = (0.62, 0.52, 0.48)
    shots = {
        "art_overview": (godot(36, 30, 40), godot(0, 0, 0), 24.0),
        "art_from_south_gate": (godot(0, 5.2, 28), godot(0, 1.0, -10), 24.0),
        "art_floor_eye": (godot(6, 1.7, 13), godot(-4, 2.5, -20), 24.0),
        "art_north_gate": (godot(4, 2.0, -9), godot(0, 6.0, -24), 28.0),
        "art_terrace_west": (godot(-24, 4.2, 15), godot(-6, 3.0, -22), 24.0),
        "art_statue_east": (godot(-8, 3.0, 9), godot(44, 18.0, 0), 24.0),
        "art_monoliths": (godot(4, 2.2, 7), godot(10, 1.6, 0), 28.0),
    }
    written = []
    for name, (loc, target, lens) in shots.items():
        cam = KIT._camera("CAM_" + name, loc, target, lens)
        scene.camera = cam
        scene.render.filepath = os.path.join(out_dir, "%s.png" % name)
        bpy.ops.render.render(write_still=True)
        written.append(scene.render.filepath)
        bpy.data.objects.remove(cam)
    return written


def export(root):
    """Exports only the assembled art (STONE_Art) to assets/environments/stone_arena/stone_art.glb."""
    bpy.ops.object.select_all(action="DESELECT")
    for ob in bpy.data.collections[COL].objects:
        ob.select_set(True)
    out = os.path.join(root, "assets", "environments", "stone_arena", "stone_art.glb")
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True, export_apply=True,
                              use_selection=True, export_extras=False)
    return out


def build_live():
    build_all()
    return validate()


if __name__ == "__main__":
    args = [a for a in (sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])]
    do_export = "--export" in args
    args = [a for a in args if a != "--export"]
    project = args[0] if args else os.getcwd()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    build_all()
    report = validate()
    if len(args) > 1:
        report["renders"] = render(args[1])
    if do_export:
        report["glb"] = export(project)
    report["pieces"] = {k: v for k, v in report["pieces"].items() if v["tris"] > 600}   # keep the log short
    print("STONE_ART_REPORT " + json.dumps(report))
    if report["problems"]:
        sys.exit(1)
