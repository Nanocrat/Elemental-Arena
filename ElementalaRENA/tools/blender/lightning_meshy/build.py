"""Rebuilds the Lightning Fighter that reconstructs the owner's Meshy model and concept sheet (2026-12-24), on the kit written for Fire
(tools/blender/fire_meshy). Six drums, their harness, the rope belt, the shoulder mantle, the tattoos and every hanging panel are meshes
of their own, in the game file too.
Run: blender -b --factory-startup --python tools/blender/lightning_meshy/build.py"""
import bpy, os
from mathutils import Vector
LM_DIR = globals().get("LM_DIR") or os.path.dirname(os.path.abspath(__file__))
FM_DIR = os.path.abspath(os.path.join(LM_DIR, "..", "fire_meshy"))
G = {"FM_DIR": FM_DIR, "__name__": "shared"}; exec(compile(open(os.path.join(FM_DIR, "build.py"), encoding="utf-8").read(), "build", "exec"), G)
G["BLEND"] = os.path.join(G["ROOT"], "tools", "blender", "source", "lightning_fighter_meshy", "Lightning_Fighter.blend")
G["GLB"] = os.path.join(G["ROOT"], "assets", "characters", "heroes", "prototypes", "lightning_meshy", "Lightning_Fighter.glb")
G["SHOTS"] = os.path.join(os.path.dirname(G["BLEND"]), "review")
G["PARTS"], G["MAKERS"] = ("refs", "body", "arms", "face", "hair", "head", "outfit", "gear"), ("build_head", "build_outfit", "build_gear")
G["NS"]["CFG"] = {"prefix": "LF_", "name": "Lightning_Fighter", "refs": os.path.join(LM_DIR, "ref_cameras.json"), "glow": {"face_eyes": 2.5, "face_tattoo": .9}, "sole": .0145,
    # colours off the concept sheet's swatches; the blacks a step lighter so folds and drawn shadows still read
    "palette": {"Skin": "cf9874", "Mask": "2b2430", "Hair": "2e2041", "Tunic": "2f2732", "Under": "3f3444", "Purple": "4d3570", "Deep": "30214a", "Gold": "c98a45", "Trim": "cbb193", "Rope": "c78a42", "Trouser": "29222c", "Band": "2e2732",
                "Glove": "251f29", "Wrap": "bfab98", "Sole": "231d25", "Wood": "7d4d2e", "Hide": "d8c6ae", "Iron": "5a4d59", "Bead": "35283a", "face_ink": "1f1822", "face_tattoo": "ffcf78", "face_eyes": "ffd36b"},
    "arm_fit": {"lift": .030, "elbow": -.037, "hand": .022, "in": .014},          # his sculpt: shoulder 3 cm up, elbow 4 cm nearer to it
    "stance": {"WRIST": Vector((.383, -.044, 1.018)), "KNUCKLE": Vector((.391, -.068, .920)), "POLE": (.0, .4), "THUMB": (16, 22, 20), "CURL": {"index": (28, 46, 14), "middle": (32, 50, 16), "ring": (36, 52, 18), "pinky": (40, 54, 18)}, "TOE": 36.0, "SPLAY": 11.0, "ANKLE_Y": .042, "CLAV": 3.0, "ANKLE_X": {"l": .290, "r": .272}}}
G["GAME"] = ("lightning_fighter_meshy.glb", "lightning_rival_meshy.glb")
G["RIVAL"] = {"Purple": "2c6f86", "Deep": "183f55", "Hair": "e6e4ea", "Gold": "aeb6c4", "Rope": "b9c0cc", "face_tattoo": "8fe9ff", "face_eyes": "8fe9ff"}          # storm blue and silver
# pieces modelled in parts that belong together as one component
JOIN = {"LF_Mantle": ("LF_MantleSleeve", "LF_MantleBand", "LF_MantleMarks"), "LF_Harness": ("LF_HarnessMount", "LF_HarnessStraps"), "LF_FrontPanel": ("LF_PanelMark",)}
G["NS"]["CFG"]["own"] = tuple(f"LF_Drum_{i}" for i in range(1, 7)) + ("LF_Harness", "LF_Mantle", "LF_RopeBelt", "LF_RopeEnd_L", "LF_RopeEnd_R", "LF_Tattoos", "LF_FrontPanel", "LF_BackPanel", "LF_SkirtTop_L", "LF_SkirtTop_R", "LF_SkirtLow_L", "LF_SkirtLow_R")
def build():
    r = G["build"]("Lightning_Fighter", LM_DIR); D = bpy.data.objects
    for n, more in JOIN.items():
        for o in bpy.context.view_layer.objects: o.select_set(o.name == n or o.name in more)
        bpy.context.view_layer.objects.active = D[n]; bpy.ops.object.join()
    return r
def run():
    r = build(); G["export"](); G["review"](); G["save"](); r.update(G["export_game"]()); print("BUILT", r); return r
if __name__ == "__main__" and bpy.app.background: run()
