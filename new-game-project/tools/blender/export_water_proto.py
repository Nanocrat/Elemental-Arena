"""Headless: export the Water fighter prototype (armature + WF_* meshes) from water_fighter.blend.
Run: blender -b water_fighter.blend --python export_water_proto.py -- <out.glb>"""
import bpy, os, sys

out = sys.argv[sys.argv.index("--") + 1]
os.makedirs(os.path.dirname(out), exist_ok=True)
scene = bpy.context.scene
assert scene.name == "Water_Fighter", scene.name
R = {}
exec(bpy.data.texts["wf_rig.py"].as_string(), R)
R["reset_pose"]()
arm = bpy.data.objects["Armature"]
parts = [o for o in scene.objects if o.type == "MESH" and o.parent == arm and o.name.startswith("WF_")]
for o in scene.objects:
    o.select_set(False)
for o in parts + [arm]:
    o.hide_set(False)
    o.select_set(True)
bpy.context.view_layer.objects.active = arm
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, use_active_scene=True, export_animations=False)
print("EXPORTED", out, os.path.getsize(out), "parts:", len(parts))
