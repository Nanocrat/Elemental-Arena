"""Builds the Grand Dojo v3 art (everything except plants and landscape, see garden3.py).

Run:
  blender -b --factory-startup --python tools/blender/grand_dojo_v3/build3.py -- <project_root> [hall] [court] [props]
Writes assets/environments/grand_dojo_v3/dojo_v3_<module>.glb. Layout and collision stay v2's own greybox.
"""

import importlib
import json
import os
import sys
import time

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit3 as k  # noqa: E402


def main():
    root, *only = sys.argv[sys.argv.index("--") + 1:]
    for name in only or ["hall", "court", "props"]:
        started = time.time()
        bpy.ops.wm.read_factory_settings(use_empty=True)
        module = importlib.import_module(name + "3")
        report = {}
        for title, part in module.build().items():
            report[title] = part.triangles()
            k.finish(part, title, getattr(module, "HOOKS", {}).get(title, ()))
        for title, at in getattr(module, "MARKERS", {}).items():
            empty = bpy.data.objects.new(title, None)
            empty.location = (at[0], -at[2], at[1])
            bpy.context.scene.collection.objects.link(empty)
        k.export(os.path.join(root, "assets", "environments", "grand_dojo_v3", "dojo_v3_%s.glb" % name))
        print("ART_REPORT %s %.0f s " % (name, time.time() - started) + json.dumps(report), sum(report.values()))


main()
