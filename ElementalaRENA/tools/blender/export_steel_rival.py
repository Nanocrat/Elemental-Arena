"""Headless: export the Steel fighter's rival variant: the same model with rust red cloth and ember
gems in place of steel blue, so a Steel mirror match reads at a glance.
Run: blender -b tools/blender/source/steel_fighter.blend --python tools/blender/export_steel_rival.py -- <out.glb>
The .blend is not saved; the recolour only exists for this export."""
import bpy, os

RIVAL = {   # material: base colour (emission follows where the material glows)
    "SF_Cloth_SteelBlue": (0.28, 0.06, 0.05),
    "SF_Cloth_Navy": (0.09, 0.03, 0.03),
    "SF_Gem_Steel": (1.0, 0.45, 0.12),
    "SF_Hair_Silver": (0.7, 0.3, 0.15),
    "face_iris_steel": (0.75, 0.45, 0.12),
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
