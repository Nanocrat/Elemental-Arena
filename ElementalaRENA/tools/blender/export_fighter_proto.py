"""Headless: export a remade fighter prototype (armature + its prefixed meshes) from its .blend.
Run: blender -b tools/blender/source/<element>_fighter.blend --python tools/blender/export_fighter_proto.py -- <out.glb>
The scene is `<Element>_Fighter`; meshes are `<E>F_*` and the rig script is `<e>f_rig.py` (e.g. FF_/ff_ for Fire)."""
import bpy, os, sys

out = sys.argv[sys.argv.index("--") + 1]
os.makedirs(os.path.dirname(out), exist_ok=True)
scene = bpy.context.scene
assert scene.name.endswith("_Fighter"), scene.name
prefix = scene.name[0] + "F_"
R = {}
exec(bpy.data.texts[prefix.lower() + "rig.py"].as_string(), R)
R["reset_pose"]()
arm = bpy.data.objects["Armature"]
parts = [o for o in scene.objects if o.type == "MESH" and o.parent == arm and o.name.startswith(prefix)]
for o in scene.objects:
    o.select_set(False)
for o in parts + [arm]:
    o.hide_set(False)
    o.select_set(True)
bpy.context.view_layer.objects.active = arm
# use_active_scene: the file's leftover default scene must not be exported
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, use_active_scene=True, export_animations=False)
print("EXPORTED", out, os.path.getsize(out), "parts:", len(parts))
