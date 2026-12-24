"""Rebuilds the Shadow Fighter that reconstructs the Meshy reference, on the kit written for Fire (tools/blender/fire_meshy).
Run: blender -b --factory-startup --python tools/blender/shadow_meshy/build.py"""
import bpy, os
from mathutils import Vector
SM_DIR = globals().get("SM_DIR") or os.path.dirname(os.path.abspath(__file__))
FM_DIR = os.path.abspath(os.path.join(SM_DIR, "..", "fire_meshy"))
G = {"FM_DIR": FM_DIR, "__name__": "shared"}; exec(compile(open(os.path.join(FM_DIR, "build.py"), encoding="utf-8").read(), "build", "exec"), G)
G["BLEND"] = os.path.join(G["ROOT"], "tools", "blender", "source", "shadow_fighter_meshy", "Shadow_Fighter.blend")
G["GLB"] = os.path.join(G["ROOT"], "assets", "characters", "heroes", "prototypes", "shadow_meshy", "Shadow_Fighter.glb")
G["SHOTS"] = os.path.join(os.path.dirname(G["BLEND"]), "review")
G["PARTS"], G["MAKERS"] = ("body", "face", "head", "outfit", "armor"), ("build_head", "build_outfit", "build_armor")
G["NS"]["CFG"] = {"prefix": "SF_", "name": "Shadow_Fighter", "refs": os.path.join(SM_DIR, "ref_cameras.json"), "glow": {"face_eyes": 2.5}, "sole": .0145,
    # colours off the concept sheet's swatches; Suit and Trouser a step lighter than the darkest one so folds still read
    "palette": {"Suit": "2b242f", "Trouser": "251f2a", "Mask": "17131c", "Hood": "352b3b", "Purple": "4c206c", "Bright": "7032a2", "Deep": "331a49", "Wrap": "3f3449", "Band": "2e2636", "Metal": "6d5f77", "Light": "908196",
                "Strap": "52455c", "Glove": "221c27", "Boot": "2a232e", "face_eyes": "b35cff"},
    "stance": {"WRIST": Vector((.325, -.030, 1.017)), "KNUCKLE": Vector((.350, -.052, .925)), "TOE": 24.0, "SPLAY": 12.0, "ANKLE_Y": .085, "CLAV": 7.5, "ANKLE_X": {"l": .293, "r": .279}}}
G["GAME"] = ("shadow_fighter_meshy.glb", "shadow_rival_meshy.glb")
G["RIVAL"] = {"Purple": "751c25", "Bright": "b32a30", "Deep": "4b151b", "Hood": "36282c", "face_eyes": "ff4a3c"}          # crimson, as the old Shadow's rival
def build(): return G["build"]("Shadow_Fighter", SM_DIR)
def run():
    r = build(); G["export"](); G["review"](); G["save"](); r.update(G["export_game"]()); print("BUILT", r); return r
if __name__ == "__main__" and bpy.app.background: run()
