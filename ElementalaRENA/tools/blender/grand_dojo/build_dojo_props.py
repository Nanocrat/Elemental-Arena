"""Grand Dojo props and decoration (environment-art stage 7), built on the architecture kit's tools.

Props (one mesh each, origin at the base centre unless noted, front = -Y, Blender frame):
  DOJO_Prop_Guardian_Statue   ~7 m armoured guardian on a plinth, hands on a planted sword (original design)
  DOJO_Prop_Gong              lacquer frame, bronze gong (INTERACT_Gong_01)
  DOJO_Prop_Altar             stone altar with a lacquer top and offering box
  DOJO_Prop_Brazier           1.2 m stone pedestal, iron bowl, glowing coals (HAZARD_Brazier_##)
  DOJO_Prop_Lantern_Hanging   origin at the hang point (top); paper lantern under a timber cap
  DOJO_Prop_Lantern_Standing  lacquer post lantern
  DOJO_Prop_Lantern_Stone     courtyard stone lantern (greybox courtyard cover, 1.2 m footprint, 2.5 m tall)
  DOJO_Prop_Banner_<Element>  origin at the top of the hanging bar; 1.4 x 3.95 m swallow-tail cloth with
                              our element emblem (unique UV, one material per element)
  DOJO_Prop_Training_Dummy    wooden dummy (greybox cover 1 x 1 x 1.7)
  DOJO_Prop_Weapon_Rack       3 m rack of staffs and spears (GB_Break_Rack_##), long axis X
  DOJO_Prop_Weapon_Rack_Broken  the same rack after it breaks (for the breakable behaviour)
  DOJO_Prop_Drum, DOJO_Prop_Crate, DOJO_Prop_Barrel

Materials: the kit's (Stone, Timber, LacquerWood, FloorPlanks, Paper, Glow, Gold) plus Dojo_Iron (flat),
Dojo_Coals (emissive, flat) and Dojo_Banner_<Element> (painted by textures.py).

Run headless (kit + props + altar vignette, validation, renders into <render_dir>):
  blender -b --factory-startup --python tools/blender/grand_dojo/build_dojo_props.py -- <project_root> [render_dir]
Run live (BlendRelay): runpy.run_path(<this file>, run_name="dojo_props_live")["build_live"]()
Brief: Documentation/03 - Gameplay Systems/Grand Dojo.md
"""

import importlib.util
import json
import math
import os
import sys

import bpy
import bmesh
from mathutils import Vector

_HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("dojo_kit", os.path.join(_HERE, "build_dojo_kit.py"))
kit = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(kit)
Piece, H, V = kit.Piece, kit._horizontal, kit._vertical

ELEMENTS = ("Fire", "Water", "Earth", "Air", "Lightning", "Shadow")
kit.PALETTE.update({"Dojo_Iron": "2E2A2C", "Dojo_Coals": "FF7A2A"})
kit.EMISSIVE["Dojo_Coals"] = 3.0
for _e in ELEMENTS:
    kit.PALETTE["Dojo_Banner_" + _e] = "A1281F"
    kit.UNIQUE_UV.add("Dojo_Banner_" + _e)
kit.BUDGET["DOJO_Prop"] = 3000
kit.BUDGET["DOJO_Nature_Mountain"] = 4000
kit.BUDGET["DOJO_Nature"] = 1500
# props stage 2 (owner: richer decoration, courtyard nature, backdrop)
kit.PALETTE.update({"Dojo_Banner_Grand": "A1281F", "Dojo_FloorBoards": "6A4530", "Dojo_FloorInlay": "A8743F",
                    "Dojo_Water": "2C5662", "Dojo_Maple": "B8323A", "Dojo_Pine": "2F4A38", "Dojo_Bark": "4A3428",
                    "Dojo_Grass": "4E6B34", "Dojo_Rock": "6A6672", "Dojo_Mountain": "5E587A",
                    "Dojo_Waterfall": "BFE4EE", "Dojo_Scroll_Mountain": "E6CFB8", "Dojo_Scroll_Wave": "E6CFB8",
                    "Dojo_Lily": "D98AA0", "Dojo_GrassBlade": "5E9A38", "Dojo_GrassBladeLit": "86BE4E"})
kit.EMISSIVE["Dojo_Waterfall"] = 0.6
kit.UNIQUE_UV.update({"Dojo_Banner_Grand", "Dojo_Scroll_Mountain", "Dojo_Scroll_Wave"})
kit.WOOD.update({"Dojo_FloorBoards", "Dojo_FloorInlay", "Dojo_Bark"})

PROPS = "DOJO_Props"
VIG = "DOJO_Props_VigAltar"
ST, TI, LA, PL, PA, GL, GO, IR, CO = ("Dojo_Stone", "Dojo_Timber", "Dojo_LacquerWood", "Dojo_FloorPlanks",
                                      "Dojo_Paper", "Dojo_Glow", "Dojo_Gold", "Dojo_Iron", "Dojo_Coals")


# ------------------------------------------------------------------ props
def guardian(col):
    p = Piece("DOJO_Prop_Guardian_Statue")
    p.box(-1.25, 1.25, -1.25, 1.25, 0.0, 0.5, ST, 0.08)
    p.box(-1.05, 1.05, -1.05, 1.05, 0.5, 0.8, ST, 0.06, H)
    for sx in (-1, 1):
        x = sx * 0.45
        p.box(x - 0.3, x + 0.3, -0.75, 0.3, 0.8, 1.1, ST, 0.05)                       # sabaton
        p.taper_box(x, 0.0, 1.1, 2.6, 0.5, 0.55, 0.62, 0.6, ST)                       # greave
        p.taper_box(x, -0.05, 1.6, 1.9, 0.66, 0.66, 0.6, 0.6, ST)                     # knee guard
    p.taper_box(0, 0, 2.3, 3.45, 1.95, 1.35, 1.35, 1.05, ST)                          # tasset skirt
    for sx in (-1, 0, 1):                                                              # front plates
        p.taper_box(sx * 0.42, -0.62, 2.45, 3.35, 0.42, 0.12, 0.36, 0.1, ST)
    p.box(-0.72, 0.72, -0.55, 0.55, 3.45, 3.65, ST, 0.04, H)                          # belt
    p.taper_box(0, 0, 3.65, 5.1, 1.3, 1.0, 1.8, 1.1, ST)                               # torso
    p.hexa([(-0.6, -0.62, 3.85), (0.6, -0.62, 3.85), (0.6, -0.45, 3.85), (-0.6, -0.45, 3.85),
            (-0.8, -0.7, 4.95), (0.8, -0.7, 4.95), (0.8, -0.5, 4.95), (-0.8, -0.5, 4.95)], ST)   # chest plate
    p.taper_box(0, -0.72, 4.2, 4.7, 0.18, 0.1, 0.36, 0.1, ST)                           # chest crest
    for sx in (-1, 1):
        p.taper_box(sx * 1.08, 0.0, 4.4, 5.25, 0.95, 1.05, 0.65, 0.85, ST)              # pauldron
        p.box(sx * 1.08 - 0.4, sx * 1.08 + 0.4, -0.45, 0.45, 5.25, 5.35, ST)
        sh, el, ha = (sx * 0.98, 0.0, 4.6), (sx * 0.9, -0.42, 3.85), (sx * 0.22, -0.82, 3.62)
        p.beam_between(sh, el, 0.42, 0.21, 0.21, ST)
        p.beam_between(el, ha, 0.38, 0.19, 0.19, ST)
        p.box(ha[0] - 0.17, ha[0] + 0.17, -0.98, -0.66, 3.47, 3.8, ST, 0.03)              # gauntlet
    # sword planted in the plinth, both hands on the grip
    p.taper_box(0, -0.82, 0.8, 3.2, 0.04, 0.05, 0.24, 0.07, ST)
    p.box(-0.48, 0.48, -0.9, -0.74, 3.2, 3.32, ST, 0.02)
    p.box(-0.06, 0.06, -0.88, -0.76, 3.32, 3.95, ST)
    p.taper_box(0, -0.82, 3.95, 4.08, 0.18, 0.18, 0.1, 0.1, ST)
    # head: neck, helmet, brim, mask, horned crest
    p.box(-0.25, 0.25, -0.25, 0.25, 5.1, 5.32, ST)
    p.taper_box(0, 0, 5.32, 6.05, 0.74, 0.78, 0.6, 0.66, ST)
    p.taper_box(0, 0, 5.62, 5.72, 1.05, 1.05, 0.95, 0.95, ST)
    p.hexa([(-0.3, -0.48, 5.32), (0.3, -0.48, 5.32), (0.3, -0.36, 5.32), (-0.3, -0.36, 5.32),
            (-0.36, -0.44, 5.62), (0.36, -0.44, 5.62), (0.36, -0.36, 5.62), (-0.36, -0.36, 5.62)], ST)
    for sx in (-1, 1):
        p.beam_between((sx * 0.18, -0.3, 5.95), (sx * 0.62, -0.42, 6.75), 0.12, 0.07, 0.07, ST)
    p.taper_box(0, -0.3, 6.0, 6.45, 0.2, 0.1, 0.04, 0.06, ST)
    return p.finish(col)


def gong(col):
    p = Piece("DOJO_Prop_Gong")
    for sx in (-1, 1):
        x = sx * 1.5
        p.box(x - 0.3, x + 0.3, -0.45, 0.45, 0.0, 0.3, ST, 0.04)
        p.box(x - 0.13, x + 0.13, -0.13, 0.13, 0.3, 3.4, LA, 0.02, V)
        p.beam_between((x, 0, 0.3), (x, -0.4, 0.0), 0.14, 0.07, 0.07, TI)              # brace
        p.beam_between((x, 0, 0.3), (x, 0.4, 0.0), 0.14, 0.07, 0.07, TI)
        p.beam_between((sx * 1.85, 0, 3.4), (sx * 2.2, 0, 3.75), 0.22, 0.12, 0.0, LA)    # upturned end
        p.box(x - 0.04, x + 0.04, -0.15, 0.15, 3.0, 3.1, GO)
    p.box(-1.9, 1.9, -0.15, 0.15, 3.4, 3.62, LA, 0.03, H)
    p.box(-1.7, 1.7, -0.1, 0.1, 3.62, 3.72, TI)
    p.box(-1.4, 1.4, -0.1, 0.1, 0.45, 0.6, TI)
    for sx in (-1, 1):
        p.box(sx * 0.4 - 0.03, sx * 0.4 + 0.03, -0.03, 0.03, 2.82, 3.4, TI)              # cords
    p.prism_axis((0, 0, 1.85), 1.0, 1.0, 0.1, IR, sides=16)                             # dark rim
    p.prism_axis((0, -0.04, 1.85), 0.9, 0.9, 0.06, GO, sides=16)                        # bronze face
    p.prism_axis((0, -0.1, 1.85), 0.3, 0.22, 0.12, GO, sides=12)                        # boss
    p.beam_between((1.3, -0.3, 0.0), (1.05, -0.45, 1.15), 0.07, 0.035, 0.035, TI)      # mallet handle
    p.prism_axis((1.02, -0.47, 1.22), 0.12, 0.12, 0.2, PA, sides=8, axis="x")
    return p.finish(col)


def altar(col):
    p = Piece("DOJO_Prop_Altar")
    # 2.3 m wide so it fits between the gong posts on the 5 m deep dais
    p.box(-1.0, 1.0, -0.55, 0.55, 0.0, 0.2, ST, 0.04)
    p.box(-0.85, 0.85, -0.45, 0.45, 0.2, 0.75, ST, 0.04, V)
    p.box(-1.1, 1.1, -0.62, 0.62, 0.75, 0.87, LA, 0.03, H)
    p.box(-1.1, 1.1, -0.64, -0.62, 0.78, 0.84, GO)
    p.taper_box(0, 0.1, 0.87, 1.27, 0.6, 0.45, 0.5, 0.38, LA)                          # offering box
    p.taper_box(0, 0.1, 1.27, 1.42, 0.7, 0.55, 0.26, 0.18, TI)
    for sx in (-1, 1):
        p.prism(sx * 0.8, 0.0, 0.87, 0.97, 0.18, 0.14, GO)                              # incense bowls
        p.prism(sx * 0.8, 0.0, 0.95, 1.0, 0.11, 0.07, CO)
    return p.finish(col)


def brazier(col):
    p = Piece("DOJO_Prop_Brazier")
    p.box(-0.6, 0.6, -0.6, 0.6, 0.0, 0.22, ST, 0.04)
    p.taper_box(0, 0, 0.22, 0.75, 0.7, 0.7, 0.52, 0.52, ST)
    p.box(-0.36, 0.36, -0.36, 0.36, 0.72, 0.8, ST, 0.02)
    p.prism(0, 0, 0.8, 1.1, 0.34, 0.62, IR)
    p.prism(0, 0, 1.06, 1.12, 0.64, 0.64, GO)
    p.prism(0, 0, 1.04, 1.2, 0.54, 0.3, CO)
    return p.finish(col)


def lantern_hanging(col):
    p = Piece("DOJO_Prop_Lantern_Hanging")
    p.box(-0.03, 0.03, -0.03, 0.03, -0.6, 0.0, IR)
    p.taper_box(0, 0, -0.95, -0.6, 1.05, 1.05, 0.25, 0.25, TI)
    p.box(-0.55, 0.55, -0.55, 0.55, -1.0, -0.94, TI)
    p.box(-0.35, 0.35, -0.35, 0.35, -1.75, -1.0, GL)
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.box(sx * 0.37 - 0.05, sx * 0.37 + 0.05, sy * 0.37 - 0.05, sy * 0.37 + 0.05, -1.78, -0.98, TI)
    for z in (-1.38,):
        p.box(-0.38, 0.38, -0.38, 0.38, z - 0.025, z + 0.025, TI)
    p.taper_box(0, 0, -1.92, -1.75, 0.5, 0.5, 0.82, 0.82, TI)
    p.taper_box(0, 0, -2.15, -1.92, 0.06, 0.06, 0.14, 0.14, GO)
    return p.finish(col)


def lantern_standing(col):
    p = Piece("DOJO_Prop_Lantern_Standing")
    p.taper_box(0, 0, 0.0, 0.3, 0.7, 0.7, 0.5, 0.5, ST)
    p.prism(0, 0, 0.3, 1.6, 0.12, 0.1, LA)
    p.box(-0.32, 0.32, -0.32, 0.32, 1.6, 1.68, TI)
    p.box(-0.24, 0.24, -0.24, 0.24, 1.68, 2.2, GL)
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.box(sx * 0.25 - 0.04, sx * 0.25 + 0.04, sy * 0.25 - 0.04, sy * 0.25 + 0.04, 1.68, 2.2, TI)
    p.taper_box(0, 0, 2.2, 2.5, 0.78, 0.78, 0.14, 0.14, TI)
    p.taper_box(0, 0, 2.5, 2.65, 0.08, 0.08, 0.02, 0.02, GO)
    return p.finish(col)


def lantern_stone(col):
    p = Piece("DOJO_Prop_Lantern_Stone")
    p.prism(0, 0, 0.0, 0.25, 0.62, 0.56, ST)
    p.prism(0, 0, 0.25, 1.1, 0.22, 0.2, ST)
    p.taper_box(0, 0, 1.1, 1.3, 0.5, 0.5, 0.9, 0.9, ST)
    p.box(-0.36, 0.36, -0.36, 0.36, 1.3, 1.85, ST, 0.03, V)
    for sx, sy, w, d in ((0, -1, 0.42, 0.02), (0, 1, 0.42, 0.02), (-1, 0, 0.02, 0.42), (1, 0, 0.02, 0.42)):
        cx, cy = sx * 0.37, sy * 0.37
        p.box(cx - w / 2 - 0.01, cx + w / 2 + 0.01, cy - d / 2 - 0.01, cy + d / 2 + 0.01, 1.42, 1.75, GL)
    p.taper_box(0, 0, 1.85, 2.15, 1.3, 1.3, 0.35, 0.35, ST)
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.beam_between((sx * 0.55, sy * 0.55, 1.95), (sx * 0.72, sy * 0.72, 2.12), 0.1, 0.06, 0.0, ST)
    p.prism(0, 0, 2.15, 2.3, 0.14, 0.14, ST)
    p.prism(0, 0, 2.3, 2.5, 0.12, 0.02, ST)
    return p.finish(col)


def banner(col, element, half=0.7, length=3.95, name=None):
    """Swallow-tail banner hanging from a bar (origin at the bar). Grand: 4 x 7 m altar banner."""
    p = Piece(name or "DOJO_Prop_Banner_" + element)
    cloth = "Dojo_Banner_" + element
    p.box(-half - 0.15, half + 0.15, -0.05, 0.05, -0.05, 0.05, TI)
    for sx in (-1, 1):
        p.taper_box(sx * (half + 0.2), 0, -0.08, 0.08, 0.12, 0.12, 0.12, 0.12, GO)
        p.box(sx * half * 0.85 - 0.02, sx * half * 0.85 + 0.02, -0.02, 0.02, 0.05, 0.6, IR)  # cords to the ceiling
    tail = length * 0.13
    for side in (-1, 1):  # two convex halves make the swallow tail
        pts = [(0.0, -0.05), (side * half, -0.05), (side * half, -length), (0.0, -length + tail)]
        p.extrude_xz(pts if side > 0 else pts[::-1], -0.02, 0.02, cloth)
    p.box(-half - 0.02, half + 0.02, -0.04, 0.04, -0.14, -0.04, GO)
    return p.finish(col)


# ------------------------------------------------------------------ props stage 2: decoration
def lantern_pillar(col):
    """Lantern on an iron bracket, origin on the pillar face it is fixed to (front = -Y)."""
    p = Piece("DOJO_Prop_Lantern_Pillar")
    p.box(-0.18, 0.18, -0.06, 0.0, -0.3, 0.3, IR)
    p.beam_between((0, -0.03, 0.15), (0, -0.75, 0.15), 0.07, 0.035, 0.035, IR)
    p.box(-0.03, 0.03, -0.73, -0.67, -0.2, 0.15, IR)
    p.taper_box(0, -0.7, -0.45, -0.2, 0.62, 0.62, 0.2, 0.2, TI)
    p.box(-0.22, 0.22, -0.92, -0.48, -1.0, -0.45, GL)
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.box(sx * 0.23 - 0.03, sx * 0.23 + 0.03, -0.7 + sy * 0.23 - 0.03, -0.7 + sy * 0.23 + 0.03, -1.02, -0.43, TI)
    p.taper_box(0, -0.7, -1.12, -1.0, 0.3, 0.3, 0.5, 0.5, TI)
    return p.finish(col)


def brazier_pedestal(col):
    """Decorative fire bowl on a tall stepped stone pedestal (the concept's aisle braziers)."""
    p = Piece("DOJO_Prop_Brazier_Pedestal")
    p.box(-0.75, 0.75, -0.75, 0.75, 0.0, 0.25, ST, 0.05)
    p.box(-0.6, 0.6, -0.6, 0.6, 0.25, 0.45, ST, 0.04)
    p.taper_box(0, 0, 0.45, 1.25, 0.62, 0.62, 0.46, 0.46, ST)
    p.box(-0.55, 0.55, -0.55, 0.55, 1.25, 1.42, ST, 0.04)
    for sx in (-1, 1):  # bowl feet
        p.beam_between((sx * 0.25, 0, 1.42), (sx * 0.42, 0, 1.62), 0.1, 0.05, 0.05, IR)
    p.prism(0, 0, 1.55, 1.85, 0.3, 0.55, IR)
    p.prism(0, 0, 1.82, 1.88, 0.57, 0.57, GO)
    p.prism(0, 0, 1.8, 1.95, 0.47, 0.25, CO)
    return p.finish(col)


def lantern_railing(col):
    p = Piece("DOJO_Prop_Lantern_Railing")
    p.box(-0.06, 0.06, -0.06, 0.06, 0.0, 0.2, TI)
    p.box(-0.14, 0.14, -0.14, 0.14, 0.2, 0.52, GL)
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.box(sx * 0.14 - 0.02, sx * 0.14 + 0.02, sy * 0.14 - 0.02, sy * 0.14 + 0.02, 0.2, 0.52, TI)
    p.taper_box(0, 0, 0.52, 0.66, 0.38, 0.38, 0.06, 0.06, TI)
    return p.finish(col)


def hanging_scroll(col, kind):
    """Kakejiku: painted scroll between two rods, origin at the hanging point (top)."""
    p = Piece("DOJO_Prop_Scroll_" + kind)
    p.box(-0.02, 0.02, -0.02, 0.02, -0.3, 0.0, IR)
    p.prism_axis((0, 0, -0.33), 0.04, 0.04, 1.34, TI, sides=6, axis="x")
    p.extrude_xz([(-0.6, -0.36), (0.6, -0.36), (0.6, -3.1), (-0.6, -3.1)], -0.015, 0.015, "Dojo_Scroll_" + kind)
    p.prism_axis((0, 0, -3.14), 0.06, 0.06, 1.34, TI, sides=6, axis="x")
    for sx in (-1, 1):
        p.prism_axis((sx * 0.7, 0, -3.14), 0.08, 0.08, 0.08, GO, sides=6, axis="x")
    return p.finish(col)


def shrine(col):
    """Lacquer shrine cabinet with glowing doors and a little tiled roof (behind the altar)."""
    p = Piece("DOJO_Prop_Shrine")
    p.box(-1.7, 1.7, -0.8, 0.8, 0.0, 0.4, ST, 0.05)
    p.box(-1.5, 1.5, -0.65, 0.65, 0.4, 2.9, LA, 0.03, kit._vertical)
    p.box(-1.2, 1.2, -0.7, -0.64, 0.7, 2.5, GL)
    for x in (-0.6, 0.0, 0.6):
        p.box(x - 0.04, x + 0.04, -0.74, -0.68, 0.7, 2.5, TI)
    for z in (1.3, 1.9):
        p.box(-1.2, 1.2, -0.74, -0.68, z - 0.03, z + 0.03, TI)
    p.box(-1.62, 1.62, -0.78, 0.78, 2.9, 3.05, GO)
    p.taper_box(0, 0, 3.05, 3.6, 4.0, 2.2, 1.2, 0.5, "Dojo_RoofTile")
    p.taper_box(0, 0, 3.6, 3.95, 0.16, 0.16, 0.03, 0.03, GO)
    for sx in (-1, 1):
        p.beam_between((sx * 1.9, -1.0, 3.08), (sx * 2.15, -1.25, 3.35), 0.12, 0.08, 0.0, GO)
    return p.finish(col)


def candles(col):
    p = Piece("DOJO_Prop_Candles")
    p.prism(0, 0, 0.0, 0.06, 0.4, 0.4, GO)
    for i, (x, y, h) in enumerate(((0, 0, 0.5), (0.2, 0.1, 0.35), (-0.18, 0.12, 0.42), (0.1, -0.2, 0.28), (-0.15, -0.16, 0.32))):
        p.prism(x, y, 0.06, 0.06 + h, 0.05, 0.05, PA, sides=6)
        p.prism(x, y, 0.06 + h, 0.16 + h, 0.025, 0.0, GL, sides=4)
    return p.finish(col)


def censer(col):
    """Large bronze incense burner on a stone base (courtyard centrepiece)."""
    p = Piece("DOJO_Prop_Censer")
    p.box(-0.9, 0.9, -0.9, 0.9, 0.0, 0.3, ST, 0.05)
    for a in range(3):
        ang = a * 2 * math.pi / 3
        p.beam_between((0.55 * math.cos(ang), 0.55 * math.sin(ang), 0.3), (0.42 * math.cos(ang), 0.42 * math.sin(ang), 0.9), 0.16, 0.08, 0.08, GO)
    p.prism(0, 0, 0.75, 1.25, 0.5, 0.75, GO, sides=8)
    p.prism(0, 0, 1.25, 1.35, 0.8, 0.8, IR, sides=8)
    p.prism(0, 0, 1.33, 1.38, 0.6, 0.6, CO, sides=8)
    p.prism(0, 0, 1.45, 1.75, 0.85, 0.25, GO, sides=8)    # lid
    p.prism(0, 0, 1.75, 2.15, 0.12, 0.02, GO, sides=6)
    for sx in (-1, 1):  # handles
        p.beam_between((sx * 0.72, 0, 1.15), (sx * 0.95, 0, 1.45), 0.08, 0.05, 0.05, GO)
    return p.finish(col)


def training_post(col):
    p = Piece("DOJO_Prop_Training_Post")
    p.box(-0.35, 0.35, -0.35, 0.35, 0.0, 0.18, ST, 0.03)
    p.box(-0.16, 0.16, -0.16, 0.16, 0.18, 1.8, TI, 0.02, kit._vertical)
    for z, w in ((1.45, 0.55), (1.05, 0.45)):
        p.box(-w, w, -0.07, 0.07, z - 0.06, z + 0.06, TI, 0.015)
    for z in (0.55, 0.75, 1.25):
        p.box(-0.19, 0.19, -0.19, 0.19, z - 0.05, z + 0.05, PA)      # rope wraps
    p.box(-0.2, 0.2, -0.2, 0.2, 1.75, 1.82, LA)
    return p.finish(col)


def weapon_display(col):
    """Wall-mounted board with crossed swords and a spear (origin on the wall face, front -Y)."""
    p = Piece("DOJO_Prop_Weapon_Display")
    p.box(-1.0, 1.0, -0.08, 0.0, -0.6, 0.6, TI, 0.02)
    p.box(-1.05, 1.05, -0.1, 0.0, 0.6, 0.7, LA)
    for sx in (-1, 1):
        a, b = (sx * 0.75, -0.12, -0.45), (-sx * 0.55, -0.12, 0.45)
        p.beam_between(a, b, 0.06, 0.015, 0.015, IR)
        p.box(a[0] - 0.12, a[0] + 0.12, -0.16, -0.1, a[2] - 0.03, a[2] + 0.03, GO)
    p.box(-0.025, 0.025, -0.175, -0.125, -0.55, 0.55, TI)
    p.taper_box(0, -0.15, 0.55, 0.75, 0.06, 0.06, 0.008, 0.008, GO)
    return p.finish(col)


def bench(col):
    p = Piece("DOJO_Prop_Bench")
    for sx in (-1, 1):
        p.box(sx * 1.0 - 0.15, sx * 1.0 + 0.15, -0.25, 0.25, 0.0, 0.42, ST, 0.03)
    p.box(-1.3, 1.3, -0.32, 0.32, 0.42, 0.55, PL, 0.02, kit._horizontal)
    return p.finish(col)


# ------------------------------------------------------------------ props stage 2: nature
def maple(col, seed=1, height=6.0, name=None):
    """Red maple: a leaning trunk with two branches and a faceted canopy of leaf masses."""
    import random
    rnd = random.Random(seed)
    p = Piece(name or "DOJO_Nature_Maple_%d" % seed)
    lean = rnd.uniform(-0.6, 0.6)
    base, mid, top = (0, 0, 0), (lean * 0.4, 0.1, height * 0.45), (lean, -0.1, height * 0.7)
    p.beam_between(base, mid, 0.5, 0.25, 0.25, "Dojo_Bark")
    p.beam_between(mid, top, 0.38, 0.19, 0.19, "Dojo_Bark")
    for sx in (-1, 1):
        tip = (lean + sx * height * 0.28, rnd.uniform(-0.5, 0.5), height * 0.66)
        p.beam_between(mid, tip, 0.24, 0.12, 0.12, "Dojo_Bark")
    p.blob((0, 0, 0.12), 0.7, (1.0, 1.0, 0.25), ST, seed + 7, 0.2)                     # root stones
    for k in range(9):
        a = rnd.uniform(0, 2 * math.pi)
        rr = rnd.uniform(0.6, 1.0) * height * 0.32
        c = (lean + math.cos(a) * rr, math.sin(a) * rr * 0.8, height * rnd.uniform(0.68, 0.95))
        p.blob(c, height * rnd.uniform(0.17, 0.24), (1.15, 1.0, 0.7), "Dojo_Maple", seed * 31 + k, 0.22)
    return p.finish(col)


def pine(col, seed=1, height=5.5, name=None):
    """Sculpted pine: a twisting trunk and flat layered needle pads."""
    import random
    rnd = random.Random(seed)
    p = Piece(name or "DOJO_Nature_Pine_%d" % seed)
    prev = (0.0, 0.0, 0.0)
    for k in range(3):
        nxt = (prev[0] + rnd.uniform(-0.5, 0.5), prev[1] + rnd.uniform(-0.3, 0.3), prev[2] + height * 0.28)
        p.beam_between(prev, nxt, 0.42 - k * 0.08, 0.2, 0.2, "Dojo_Bark")
        prev = nxt
    for k in range(5):
        z = height * (0.45 + 0.13 * k)
        r = height * (0.36 - 0.05 * k)
        c = (rnd.uniform(-0.8, 0.8), rnd.uniform(-0.6, 0.6), z)
        p.blob(c, r, (1.0, 0.9, 0.28), "Dojo_Pine", seed * 17 + k, 0.18)
    return p.finish(col)


def rock(col, seed=1, size=1.2, name=None, flat=0.6):
    p = Piece(name or "DOJO_Nature_Rock_%d" % seed)
    p.blob((0, 0, size * flat * 0.15), size, (1.0, 0.85, flat), "Dojo_Rock", seed, 0.28)   # sunk well in: reads as resting, never hovering
    return p.finish(col)


def bush(col, seed=1, leaves="Dojo_Pine", name=None):
    import random
    rnd = random.Random(seed)
    p = Piece(name or "DOJO_Nature_Bush_%d" % seed)
    for k in range(3):
        p.blob((rnd.uniform(-0.5, 0.5), rnd.uniform(-0.4, 0.4), 0.5), rnd.uniform(0.55, 0.8), (1.0, 1.0, 0.75), leaves, seed * 13 + k, 0.2)
    return p.finish(col)


def grass_tuft(col, seed=1):
    """A clump of broad, bright blades (own flat material so it reads green in every view and in game)."""
    import random
    rnd = random.Random(seed)
    p = Piece("DOJO_Nature_Grass_%d" % seed)
    for k in range(9):
        a = rnd.uniform(0, 2 * math.pi)
        r = rnd.uniform(0.0, 0.22)
        x, y = math.cos(a) * r, math.sin(a) * r
        h = rnd.uniform(0.4, 0.7)
        lean = (math.cos(a) * rnd.uniform(0.08, 0.22), math.sin(a) * rnd.uniform(0.08, 0.22))
        ang = rnd.uniform(0, math.pi)
        dx, dy = math.cos(ang) * 0.09, math.sin(ang) * 0.09        # blade width 18 cm at the root
        nx, ny = -math.sin(ang) * 0.025, math.cos(ang) * 0.025      # blade thickness
        tx, ty = x + lean[0], y + lean[1]
        p.hexa([(x - dx - nx, y - dy - ny, 0), (x + dx - nx, y + dy - ny, 0), (x + dx + nx, y + dy + ny, 0), (x - dx + nx, y - dy + ny, 0),
                (tx - dx * 0.25 - nx, ty - dy * 0.25 - ny, h), (tx + dx * 0.25 - nx, ty + dy * 0.25 - ny, h),
                (tx + dx * 0.25 + nx, ty + dy * 0.25 + ny, h), (tx - dx * 0.25 + nx, ty - dy * 0.25 + ny, h)],
               "Dojo_GrassBlade" if k % 3 else "Dojo_GrassBladeLit")
    return p.finish(col)


def lily(col):
    p = Piece("DOJO_Nature_Lily")
    p.prism(0, 0, 0.0, 0.03, 0.45, 0.45, "Dojo_Grass", sides=9)
    p.prism(0.12, 0.05, 0.03, 0.2, 0.12, 0.02, "Dojo_Lily", sides=5)
    return p.finish(col)


def mountain(col, seed=1, radius=60.0, height=90.0, name=None):
    """Backdrop peak: a jagged faceted cone (rings with jittered radius and height) and a side crag."""
    import random
    rnd = random.Random(seed)
    p = Piece(name or "DOJO_Nature_Mountain_%d" % seed)
    for cx, cy, rad, h in ((0.0, 0.0, radius, height), (radius * 0.55, radius * 0.2, radius * 0.55, height * 0.62)):
        tmp = bmesh.new()
        seg = 11
        rings = []
        for t, f in ((0.0, 1.0), (0.22, 0.8), (0.45, 0.56), (0.66, 0.36), (0.84, 0.17)):
            ring = []
            for k in range(seg):
                a = 2 * math.pi * k / seg + rnd.uniform(-0.12, 0.12)
                r = rad * f * rnd.uniform(0.78, 1.15)
                ring.append(tmp.verts.new((cx + math.cos(a) * r, cy + math.sin(a) * r, h * t + (rnd.uniform(-0.04, 0.04) * h if t else 0.0))))
            rings.append(ring)
        apex = tmp.verts.new((cx + rnd.uniform(-0.08, 0.08) * rad, cy + rnd.uniform(-0.08, 0.08) * rad, h))
        for a, b in zip(rings, rings[1:]):
            for k in range(seg):
                tmp.faces.new((a[k], a[(k + 1) % seg], b[(k + 1) % seg], b[k]))
        for k in range(seg):
            tmp.faces.new((rings[-1][k], rings[-1][(k + 1) % seg], apex))
        tmp.faces.new(rings[0][::-1])
        bmesh.ops.triangulate(tmp, faces=tmp.faces)
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
        p.merge(tmp, "Dojo_Mountain")
    return p.finish(col)


def dummy(col):
    p = Piece("DOJO_Prop_Training_Dummy")
    p.box(-0.5, 0.5, -0.12, 0.12, 0.0, 0.12, TI, 0.02)
    p.box(-0.12, 0.12, -0.5, 0.5, 0.0, 0.12, TI, 0.02)
    p.prism(0, 0, 0.12, 1.62, 0.2, 0.18, TI)
    for z in (0.5, 1.2):
        p.prism(0, 0, z, z + 0.08, 0.22, 0.22, LA)
    p.taper_box(0, 0, 1.62, 1.72, 0.32, 0.32, 0.2, 0.2, LA)
    for sx in (-1, 1):
        p.beam_between((sx * 0.08, -0.12, 1.32), (sx * 0.38, -0.55, 1.45), 0.08, 0.04, 0.04, TI)
    p.beam_between((0, -0.12, 1.0), (0, -0.6, 1.0), 0.09, 0.045, 0.045, TI)
    p.beam_between((0.05, -0.12, 0.55), (0.25, -0.55, 0.25), 0.1, 0.05, 0.05, TI)
    return p.finish(col)


def rack(col, broken=False):
    p = Piece("DOJO_Prop_Weapon_Rack" + ("_Broken" if broken else ""))
    for sx in (-1, 1):
        x = sx * 1.4
        p.box(x - 0.1, x + 0.1, -0.4, 0.4, 0.0, 0.12, TI, 0.02)
        if broken and sx > 0:
            p.box(x - 0.08, x + 0.08, -0.08, 0.08, 0.12, 0.9, LA)
            p.beam_between((x - 0.3, 0.2, 0.08), (x - 1.3, 0.35, 0.08), 0.15, 0.08, 0.08, LA)   # fallen top half
        else:
            p.box(x - 0.08, x + 0.08, -0.08, 0.08, 0.12, 2.0, LA, 0.015, V)
            p.taper_box(x, 0, 2.0, 2.1, 0.22, 0.22, 0.12, 0.12, GO)
    if broken:
        p.box(-1.32, 0.2, -0.06, 0.06, 1.7, 1.82, TI)                                     # snapped top rail
        p.beam_between((0.3, -0.5, 0.06), (1.2, -0.2, 0.06), 0.12, 0.06, 0.06, TI)
        p.box(-1.32, 1.32, -0.06, 0.06, 0.55, 0.65, TI)
        for i, (a, b) in enumerate((((-1.0, -0.6), (-0.2, -1.2)), ((0.1, -0.4), (1.2, -1.0)), ((-0.6, 0.6), (0.6, 0.9)))):
            p.beam_between((a[0], a[1], 0.04), (b[0], b[1], 0.04), 0.06, 0.03, 0.03, TI)
        p.beam_between((-1.2, -0.2, 0.05), (-0.1, 0.1, 0.05), 0.06, 0.03, 0.03, TI)
    else:
        p.box(-1.32, 1.32, -0.06, 0.06, 1.7, 1.82, TI, 0.015, H)
        p.box(-1.32, 1.32, -0.06, 0.06, 0.55, 0.65, TI, 0.015, H)
        for i, (x, h) in enumerate(((-1.05, 1.9), (-0.65, 2.05), (-0.3, 1.86), (0.1, 1.95), (0.55, 2.1), (0.95, 1.88))):
            top = (x + (0.16 if i % 2 else -0.1), -0.12, h)
            p.beam_between((x, 0.28, 0.0), top, 0.06, 0.03, 0.03, TI)
            if i in (1, 4):  # spears
                p.taper_box(top[0], top[1], h, h + 0.32, 0.07, 0.07, 0.01, 0.01, GO)
    return p.finish(col)


def drum(col):
    p = Piece("DOJO_Prop_Drum")
    c = 1.15
    p.prism_axis((0, -0.25, c), 0.6, 0.68, 0.5, LA)
    p.prism_axis((0, 0.25, c), 0.68, 0.6, 0.5, LA)
    for y in (-0.5, 0.5):
        p.prism_axis((0, y, c), 0.57, 0.57, 0.04, PA)
        p.prism_axis((0, y * 0.88, c), 0.64, 0.64, 0.05, GO)
    for sx in (-1, 1):  # A-frame stand
        p.beam_between((sx * 0.8, -0.45, 0.0), (sx * 0.45, 0.0, c - 0.4), 0.12, 0.06, 0.06, TI)
        p.beam_between((sx * 0.8, 0.45, 0.0), (sx * 0.45, 0.0, c - 0.4), 0.12, 0.06, 0.06, TI)
    p.box(-0.6, 0.6, -0.08, 0.08, c - 0.62, c - 0.48, TI)
    return p.finish(col)


def crate(col):
    p = Piece("DOJO_Prop_Crate")
    p.box(-0.48, 0.48, -0.48, 0.48, 0.02, 0.98, PL)
    e = 0.08
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.box(sx * 0.5 - e if sx > 0 else -0.5, sx * 0.5 if sx > 0 else -0.5 + e,
                  sy * 0.5 - e if sy > 0 else -0.5, sy * 0.5 if sy > 0 else -0.5 + e, 0.0, 1.0, TI)
    for z0 in (0.0, 1.0 - e):
        for sy in (-1, 1):
            y0 = 0.5 - e if sy > 0 else -0.5
            p.box(-0.5 + e, 0.5 - e, y0, y0 + e, z0, z0 + e, TI)
        for sx in (-1, 1):
            x0 = 0.5 - e if sx > 0 else -0.5
            p.box(x0, x0 + e, -0.5 + e, 0.5 - e, z0, z0 + e, TI)
    p.beam_between((-0.42, -0.5, 0.1), (0.42, -0.5, 0.9), 0.07, 0.035, 0.035, TI)   # front brace
    return p.finish(col)


def barrel(col):
    p = Piece("DOJO_Prop_Barrel")
    p.prism(0, 0, 0.0, 0.55, 0.36, 0.44, PL, sides=10)
    p.prism(0, 0, 0.55, 1.1, 0.44, 0.36, PL, sides=10)
    for z in (0.18, 0.86):
        p.prism(0, 0, z, z + 0.07, 0.43, 0.43, IR, sides=10)
    p.prism(0, 0, 1.06, 1.12, 0.32, 0.32, TI, sides=10)
    return p.finish(col)


def build_props(col):
    makers = [lambda: guardian(col), lambda: gong(col), lambda: altar(col), lambda: brazier(col),
              lambda: lantern_hanging(col), lambda: lantern_standing(col), lambda: lantern_stone(col)]
    makers += [lambda e=e: banner(col, e) for e in ELEMENTS]
    makers += [lambda: dummy(col), lambda: rack(col), lambda: rack(col, True), lambda: drum(col),
               lambda: crate(col), lambda: barrel(col)]
    deco = [lambda: banner(col, "Grand", 1.8, 5.0), lambda: lantern_pillar(col), lambda: brazier_pedestal(col),
            lambda: lantern_railing(col), lambda: hanging_scroll(col, "Mountain"), lambda: hanging_scroll(col, "Wave"),
            lambda: shrine(col), lambda: candles(col), lambda: censer(col), lambda: training_post(col),
            lambda: weapon_display(col), lambda: bench(col)]
    nature = [lambda: maple(col, 1, 6.5), lambda: maple(col, 2, 5.5), lambda: maple(col, 3, 7.5), lambda: pine(col, 1),
              lambda: pine(col, 2, 4.5), lambda: rock(col, 1, 1.3), lambda: rock(col, 2, 0.8), lambda: rock(col, 3, 2.2, flat=0.8),
              lambda: rock(col, 4, 0.6, flat=0.35), lambda: bush(col, 1), lambda: bush(col, 2, "Dojo_Maple"),
              lambda: grass_tuft(col, 1), lambda: grass_tuft(col, 2), lambda: lily(col)]
    rows = [makers[:7], makers[7:13], makers[13:19], deco, nature]
    props = []
    for r, row in enumerate(rows):
        x = 0.0
        for make in row:
            ob = make()
            xs = [v.co.x for v in ob.data.vertices]
            zs = [v.co.z for v in ob.data.vertices]
            ob.location = (x - min(xs), 110.0 + r * 14.0, -min(zs))   # hanging props sit on the ground for review
            ob["prop_row"] = r
            x += (max(xs) - min(xs)) + 2.0
            props.append(ob)
    return props


def _g(x, y, z):
    """Godot coordinates (greybox frame) to Blender, offset to the vignette's spot."""
    return Vector((x - 90.0, -z, y))


def build_vignette(props, kit_pieces, col):
    """The altar end of the hall at greybox positions: dais, stair, statues, gong, altar, braziers,
    banners and lanterns, with kit wall bays behind (shifted 90 m west of the greybox origin)."""
    pr = {o.name: o for o in props}
    k = {o.name: o for o in kit_pieces}
    kit._COLS["current"] = col
    p = Piece("VIGP_Floor")
    p.box(-110.0, -70.0, 12.0, 38.0, -0.3, 0.0, PL)
    p.box(-112.0, -68.0, 38.0, 39.0, -0.3, 16.0, ST)
    p.box(-112.0, -68.0, 10.0, 22.0, 0.0, 1.0, PL, 0.03, H)        # fighting floor, its north part
    p.box(-102.0, -78.0, 27.0, 32.0, 0.0, 1.5, ST, 0.06, H)         # dais (greybox DAIS)
    p.finish(col)

    def put(src, loc, rot=0.0):
        return kit._inst(col, src, loc, rot)

    put(k["DOJO_Stair_Dais"], _g(0, 0, -25.0))
    for x in (-9.0, 9.0):
        put(pr["DOJO_Prop_Guardian_Statue"], _g(x, 1.5, -29.75))
    put(pr["DOJO_Prop_Gong"], _g(0, 1.5, -30.5))
    put(pr["DOJO_Prop_Altar"], _g(0, 1.5, -31.3))
    for x, z in ((-19, -19), (19, -19)):
        put(pr["DOJO_Prop_Brazier"], _g(x, 1.0, z))
    for x in (-4.5, 4.5):
        put(pr["DOJO_Prop_Lantern_Standing"], _g(x, 1.5, -27.6))
    # back (north) wall: two storeys of kit bays, banners, hanging lanterns
    for i, x in enumerate(range(-18, 19, 4)):
        # bays face -Y (into the hall), their 0.3 m depth ends on the wall line
        put(k["DOJO_WallBay_Window" if i % 2 else "DOJO_WallBay_Paper"], _g(x, 0.0, -38.0) - Vector((0, 0.3, 0)))
        put(k["DOJO_WallBay_Paper"], _g(x, 4.0, -38.0) - Vector((0, 0.3, 0)))
    for x, e in zip((-10, -6, -2, 2, 6, 10), ELEMENTS):
        put(pr["DOJO_Prop_Banner_" + e], _g(x, 12.0, -37.5))
    for x in (-15.0, 15.0):
        put(k["DOJO_Pillar_Hall_16m"], _g(x, 0.0, -33.0))
        put(pr["DOJO_Prop_Lantern_Hanging"], _g(x * 0.5, 11.0, -28.0))


def build_all():
    kit_pieces = kit.build_all()
    vig = kit._fresh_collection(VIG)
    col = kit._fresh_collection(PROPS)
    kit._COLS["current"] = col
    props = build_props(col)
    build_vignette(props, kit_pieces, vig)
    return props


def build_live():
    props = build_all()
    return kit.validate(props)


def render(out_dir):
    os.makedirs(out_dir, exist_ok=True)
    scene = bpy.context.scene
    kit.setup_workbench()
    props_col = bpy.data.collections[PROPS]
    shots = {}
    names = ("props_row1_altar_lights", "props_row2_banners", "props_row3_training_courtyard",
             "props_row4_decoration", "props_row5_nature")
    for r, name in enumerate(names):
        pts = [o.matrix_world @ Vector(c) for o in props_col.objects if o.get("prop_row") == r for c in o.bound_box]
        lo = Vector([min(p[i] for p in pts) for i in range(3)])
        hi = Vector([max(p[i] for p in pts) for i in range(3)])
        c = (lo + hi) / 2
        w = max(hi.x - lo.x, (hi.z - lo.z) * 1.8)
        d = 1.0 * w
        shots[name] = (tuple(c + Vector((0.0, -d, d * 0.25))), tuple(c), r)
    shots["altar_vignette_wide"] = (tuple(_g(0, 4.5, -8.0)), tuple(_g(0, 5.0, -31.0)), None)
    shots["altar_vignette_statue"] = (tuple(_g(-3.5, 3.0, -20.5)), tuple(_g(-9.0, 4.8, -29.75)), None)
    written = []
    for name, (loc, target, row) in shots.items():
        for o in bpy.data.objects:
            if o.type == "MESH":
                if row is not None:
                    o.hide_render = o.get("prop_row") != row
                else:
                    o.hide_render = not any(c.name == VIG for c in o.users_collection)
        cam = kit._camera("CAM_" + name, loc, target, 30.0 if row is not None else 24.0)
        scene.camera = cam
        scene.render.filepath = os.path.join(out_dir, "%s.png" % name)
        bpy.ops.render.render(write_still=True)
        written.append(scene.render.filepath)
        bpy.data.objects.remove(cam)
    return written


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    props = build_all()
    report = kit.validate(props)
    if len(args) > 1:
        report["renders"] = render(args[1])
    print("DOJO_PROPS_REPORT " + json.dumps(report))
    if report["problems"]:
        sys.exit(1)
