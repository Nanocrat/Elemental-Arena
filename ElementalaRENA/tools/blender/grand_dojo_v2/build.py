"""Builds the Grand Dojo v2 art from hall.py, court.py and props.py.

Run:
  blender -b --factory-startup --python tools/blender/grand_dojo_v2/build.py -- <project_root>
Writes assets/environments/grand_dojo_v2/dojo_art.glb (everything visible except plants, see plants.py).
"""

import json
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import hall  # noqa: E402

MODULES = [hall]
for name in ("court", "props"):
    if os.path.exists(os.path.join(HERE, name + ".py")):
        MODULES.append(__import__(name))


def main():
    root = sys.argv[sys.argv.index("--") + 1]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    report = {}
    for module in MODULES:
        for name, part in module.build().items():
            report[name] = part.triangles()
            part.finish(name)
        for name, at in getattr(module, "MARKERS", {}).items():
            empty = bpy.data.objects.new(name, None)
            empty.location = (at[0], -at[2], at[1])
            bpy.context.scene.collection.objects.link(empty)
    for ob in bpy.data.objects:
        if ob.type == "MESH":
            ob.data.color_attributes.active_color = ob.data.color_attributes[0]
            ob.data.color_attributes.render_color_index = 0
    out = os.path.join(root, "assets", "environments", "grand_dojo_v2", "dojo_art.glb")
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True, export_apply=True, export_vertex_color="ACTIVE",
                              export_all_vertex_colors=False)
    print("ART_REPORT " + json.dumps(report), sum(report.values()))


main()
