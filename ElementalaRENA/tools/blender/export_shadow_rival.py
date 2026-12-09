"""Headless: export the Shadow fighter's rival variant: the same model with crimson in place of
violet (cloth accents, gem, hair tips, eyes), so a Shadow mirror match reads at a glance.
Run: blender -b tools/blender/source/shadow_fighter.blend --python tools/blender/export_shadow_rival.py -- <out.glb>
The .blend is not saved; the recolour only exists for this export."""
import bpy, os

RIVAL = {   # material: base colour (emission follows where the material glows)
    "SF_Cloth_Violet": (0.5, 0.05, 0.07),
    "SF_Gem": (1.0, 0.18, 0.15),
    "SF_Hair_Tip": (0.7, 0.08, 0.1),
    "SF_Hair_Sheen": (0.17, 0.07, 0.08),
    "face_iris_air": (0.85, 0.1, 0.12),
}
for name, rgb in RIVAL.items():
    m = bpy.data.materials[name]
    m.diffuse_color = (*rgb, 1.0)
    if m.use_nodes:
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
        if bsdf.inputs["Emission Strength"].default_value > 0.0:
            bsdf.inputs["Emission Color"].default_value = (*rgb, 1.0)
exec(open(os.path.join(os.path.dirname(__file__), "export_fighter_proto.py")).read())
