"""Builds the Storm Drummer: an original Lightning Fighter design on the kit written for Fire (tools/blender/fire_meshy), so he
shares their face, hands and build. A proposal: nothing in the game loads him.
Run: blender -b --factory-startup --python tools/blender/lightning_storm/build.py"""
import bpy, os
LS_DIR = globals().get("LS_DIR") or os.path.dirname(os.path.abspath(__file__))
FM_DIR = os.path.abspath(os.path.join(LS_DIR, "..", "fire_meshy"))
G = {"FM_DIR": FM_DIR, "__name__": "shared"}; exec(compile(open(os.path.join(FM_DIR, "build.py"), encoding="utf-8").read(), "build", "exec"), G)
G["BLEND"] = os.path.join(G["ROOT"], "tools", "blender", "source", "lightning_fighter_storm", "Lightning_Fighter.blend")
G["GLB"] = os.path.join(G["ROOT"], "assets", "characters", "heroes", "prototypes", "lightning_storm", "Lightning_Fighter.glb")
G["SHOTS"] = os.path.join(os.path.dirname(G["BLEND"]), "review")
G["PARTS"], G["MAKERS"] = ("face", "body", "hair", "head", "outfit", "gear"), ("build_head", "build_outfit", "build_gear")
G["NS"]["CFG"] = {"prefix": "LF_", "name": "Lightning_Fighter", "glow": {"face_eyes": 2.5, "Spark": .9},
    "palette": {"Skin": "c98f6b", "Cloth": "eda51c", "Navy": "1f2740", "Trouser": "232b42", "Paper": "efe7d3", "Rope": "d9b676", "Wrap": "d8ccb6", "Gold": "c99338", "Drum": "2c3658", "Copper": "c97b45",
                "Hair": "e8ebf0", "HairTip": "5f73a6", "Glove": "1d2438", "Boot": "1d2438", "Spark": "35c8ff", "face_eyes": "86ecff"}}
G["GAME"] = ("lightning_fighter_storm.glb", "lightning_rival_storm.glb")
G["RIVAL"] = {"Cloth": "7a3fc0", "HairTip": "a45cf0", "Navy": "241c33", "Trouser": "2a2138", "Drum": "3a2a55", "Spark": "ff8ad8", "face_eyes": "ff8ad8"}
def build(): return G["build"]("Lightning_Fighter", LS_DIR)
def run():
    r = build(); G["export"](); G["review"](); G["save"](); r.update(G["export_game"]()); print("BUILT", r); return r
if __name__ == "__main__" and bpy.app.background: run()
