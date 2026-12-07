"""Renders a lineup of hero GLBs side by side: blender -b --python preview_lineup.py -- out.png a.glb b.glb ..."""
import math, sys, bpy
from mathutils import Vector
args = sys.argv[sys.argv.index("--") + 1:]
out, models = args[0], args[1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
spacing = 1.15
for i, path in enumerate(models):
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    for o in set(bpy.context.scene.objects) - before:
        if o.parent is None:
            o.location.x += (i - (len(models) - 1) / 2) * spacing
scene = bpy.context.scene
scene.render.engine = "BLENDER_WORKBENCH"
scene.display.shading.light = "STUDIO"
scene.display.shading.color_type = "MATERIAL"
scene.display.shading.show_shadows = True
scene.display.shading.show_cavity = True
scene.render.resolution_x, scene.render.resolution_y = 1600, 900
scene.world = bpy.data.worlds.new("w")
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); scene.collection.objects.link(cam); scene.camera = cam
for name, angle, height, dist, focus, lens in (("lineup", 0.35, 1.2, 6.2, 0.95, 45), ("faces", 0.25, 1.72, 4.3, 1.68, 85)):
    cam.data.lens = lens
    cam.location = Vector((math.sin(angle) * dist, -math.cos(angle) * dist, height))
    cam.rotation_euler = (Vector((0, 0, focus)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = out.replace(".png", f"_{name}.png")
    bpy.ops.render.render(write_still=True)
