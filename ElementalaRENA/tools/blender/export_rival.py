"""Headless: export an element's rival variant for the AI: the same fighter model with a rival
palette, so mirror matches and crowds read at a glance (generalises export_shadow_rival.py).
Run: RIVAL_ELEMENT=<fire|water|earth|air|lightning> blender -b tools/blender/source/<element>_fighter.blend
       --python tools/blender/export_rival.py -- <out.glb>
The .blend is not saved; the recolour only exists for this export."""
import bpy, os

PALETTES = {   # material: rival base colour (emission follows where the material glows)
    # Fire: obsidian and gold instead of crimson.
    "fire": {"FF_Cloth_Crimson": (0.07, 0.07, 0.09), "FF_Armor_Crimson": (0.55, 0.42, 0.12), "FF_Cloth_DarkRed": (0.3, 0.22, 0.06),
             "FF_Hair_Crimson": (0.08, 0.08, 0.1), "FF_Hair_Dark": (0.03, 0.03, 0.04), "FF_Hair_Ember": (0.95, 0.7, 0.2),
             "FF_Gem_Ember": (1.0, 0.75, 0.2), "FF_Metal_Ember": (0.9, 0.7, 0.25), "face_brows_fire": (0.05, 0.05, 0.06)},
    # Water: teal and white-haired instead of royal blue.
    "water": {"WF_Cloth_Royal": (0.02, 0.25, 0.25), "WF_Cloth_Cyan": (0.3, 0.75, 0.7), "WF_Cloth_DeepBlue": (0.02, 0.12, 0.12),
              "WF_Hair_Royal": (0.85, 0.88, 0.92), "WF_Hair_Navy": (0.55, 0.6, 0.7), "WF_Hair_Tip": (0.4, 0.85, 0.8),
              "WF_Gem_Water": (0.3, 1.0, 0.85), "face_iris_water": (0.2, 0.7, 0.6)},
    # Earth: red sandstone and iron instead of forest green and gold.
    "earth": {"EF_Cloth_Forest": (0.35, 0.1, 0.05), "EF_Cloth_Olive": (0.2, 0.12, 0.08), "EF_Gem_Earth": (1.0, 0.45, 0.1),
              "EF_Hair_Brown": (0.05, 0.04, 0.04), "EF_Hair_Tip": (0.3, 0.1, 0.05), "EF_Metal_Gold": (0.45, 0.45, 0.48),
              "EF_Armor_Stone": (0.22, 0.22, 0.24), "face_iris_earth": (0.6, 0.25, 0.08)},
    # Air: jade and grey instead of sky blue and ivory.
    "air": {"AF_Cloth_Sky": (0.1, 0.45, 0.35), "AF_Cloth_Ivory": (0.55, 0.58, 0.6), "AF_Gem": (0.5, 1.0, 0.75),
            "AF_Hair_Tip": (0.45, 0.85, 0.65), "face_iris_air": (0.2, 0.6, 0.45)},
    # Lightning: crimson and gold sparks instead of violet and blue.
    "lightning": {"LF_Cloth_Violet": (0.45, 0.05, 0.08), "LF_Cloth_Indigo": (0.18, 0.03, 0.05), "LF_Cloth_Navy": (0.1, 0.02, 0.03), "LF_Armor_Steel": (0.12, 0.12, 0.13),
                  "LF_Hair_Spark": (1.0, 0.75, 0.2), "LF_Spark": (1.0, 0.7, 0.15), "face_iris_lightning": (0.9, 0.6, 0.1)},
}
for name, rgb in PALETTES[os.environ["RIVAL_ELEMENT"]].items():
    m = bpy.data.materials.get(name)
    if m is None:
        continue
    m.diffuse_color = (*rgb, 1.0)
    if m.use_nodes:
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        if bsdf is not None:
            bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
            if bsdf.inputs["Emission Strength"].default_value > 0.0:
                bsdf.inputs["Emission Color"].default_value = (*rgb, 1.0)
exec(open(os.path.join(os.path.dirname(__file__), "export_fighter_proto.py")).read())
