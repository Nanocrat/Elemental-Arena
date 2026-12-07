"""Builds stylised low-poly trees for the valley and exports them as one GLB.

Each tree is one object with two materials (Bark, Leaves) and a vertex-colour layer that carries
the shading (darker inside and underneath the canopy, lighter on top), so it reads well flat-shaded.
Objects: Pine_A, Pine_B, Broadleaf_A, Broadleaf_B, Bush_A. Origins sit at the base of the trunk.

Run (from the project folder):
  blender -b --factory-startup --python tools/blender/build_trees.py -- <out.glb> [preview_dir]
"""

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Vector

ARGS = sys.argv[sys.argv.index("--") + 1:]
OUT = ARGS[0]
PREVIEW_DIR = ARGS[1] if len(ARGS) > 1 else None

bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    attr = nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Col"
    mat.node_tree.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.95
    return mat


BARK = material("Bark")
LEAVES = material("Leaves")


class Builder:
    """Collects faces into one bmesh with per-corner colours and a material per face."""

    def __init__(self, seed):
        self.rng = random.Random(seed)
        self.bm = bmesh.new()
        self.col = self.bm.loops.layers.color.new("Col")

    def jitter(self, amount):
        return self.rng.uniform(-amount, amount)

    def face(self, points, colours, mat_index):
        verts = [self.bm.verts.new(p) for p in points]
        f = self.bm.faces.new(verts)
        f.material_index = mat_index
        for loop, c in zip(f.loops, colours):
            loop[self.col] = (*c, 1.0)
        return f

    def ring(self, center, radius, sides, phase=0.0, wobble=0.0, droop=0.0):
        pts = []
        for i in range(sides):
            a = phase + math.tau * i / sides
            r = radius * (1.0 + self.jitter(wobble))
            pts.append(Vector((center.x + math.cos(a) * r, center.y + math.sin(a) * r, center.z - self.rng.uniform(0.0, droop))))
        return pts

    def tube(self, rings, colours, mat_index=0, cap=True):
        """Connects consecutive rings (same vertex count) with quads."""
        for k in range(len(rings) - 1):
            a, b = rings[k], rings[k + 1]
            n = len(a)
            for i in range(n):
                j = (i + 1) % n
                self.face([a[i], a[j], b[j], b[i]], [colours[k], colours[k], colours[k + 1], colours[k + 1]], mat_index)
        if cap:
            top = rings[-1]
            self.face(list(top), [colours[-1]] * len(top), mat_index)

    def cone(self, base_center, radius, height, sides, base_colour, tip_colour, under_colour, wobble=0.18, droop=0.35, lean=Vector((0, 0, 0))):
        base = self.ring(base_center, radius, sides, self.rng.uniform(0, math.tau), wobble, droop)
        tip = base_center + Vector((0, 0, height)) + lean
        for i in range(sides):
            j = (i + 1) % sides
            self.face([base[i], base[j], tip], [base_colour, base_colour, tip_colour], 1)
        # Underside so it doesn't look hollow from below.
        self.face(list(reversed(base)), [under_colour] * sides, 1)

    def blob(self, center, radius, base_colour, top_colour, under_colour, squash=0.8, noise=0.16):
        """An icosphere-like lump with jittered vertices, shaded dark underneath, light on top."""
        tmp = bmesh.new()
        bmesh.ops.create_icosphere(tmp, subdivisions=1, radius=radius)
        offset = {}
        for v in tmp.verts:
            v.co.z *= squash
            v.co += Vector((self.jitter(noise), self.jitter(noise), self.jitter(noise))) * radius
            offset[v.index] = v.co.copy()
        for f in tmp.faces:
            points = [center + v.co for v in f.verts]
            colours = []
            for v in f.verts:
                t = max(0.0, min(1.0, (v.co.z / (radius * squash)) * 0.5 + 0.5))
                c = under_colour.lerp(base_colour, min(1.0, t * 2.0)) if t < 0.5 else base_colour.lerp(top_colour, (t - 0.5) * 2.0)
                colours.append(tuple(c))
            self.face(points, colours, 1)
        tmp.free()

    def object(self, name):
        bmesh.ops.remove_doubles(self.bm, verts=self.bm.verts, dist=0.0001)
        mesh = bpy.data.meshes.new(name)
        self.bm.to_mesh(mesh)
        self.bm.free()
        mesh.materials.append(BARK)
        mesh.materials.append(LEAVES)
        for poly in mesh.polygons:
            poly.use_smooth = False
        colours = mesh.color_attributes.get("Col")
        if colours is not None:
            mesh.color_attributes.active_color = colours
            mesh.color_attributes.render_color_index = mesh.color_attributes.active_color_index
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        return obj


def C(r, g, b):
    return Vector((r, g, b))


BARK_DARK = C(0.22, 0.14, 0.09)
BARK_LIGHT = C(0.36, 0.24, 0.15)


def trunk(b, height, base_radius, top_radius, sides=7, bend=Vector((0, 0, 0)), segments=4):
    rings, colours = [], []
    for k in range(segments + 1):
        t = k / segments
        center = Vector((0, 0, height * t)) + bend * (t * t)
        rings.append(b.ring(center, base_radius + (top_radius - base_radius) * t, sides, 0.0, 0.08 if 0 < k < segments else 0.0))
        colours.append(tuple(BARK_DARK.lerp(BARK_LIGHT, t)))
    # Flared roots.
    rings[0] = [p + (p - Vector((0, 0, p.z))).normalized() * base_radius * 0.35 for p in rings[0]]
    b.tube(rings, colours, 0, cap=True)
    return Vector((0, 0, height)) + bend


def pine(name, seed, height, tiers, width, green, top_green):
    b = Builder(seed)
    top = trunk(b, height * 0.45, 0.24, 0.12, sides=6)
    for tier in range(tiers):
        t = tier / max(tiers - 1, 1)
        radius = width * (1.0 - t * 0.72) * b.rng.uniform(0.92, 1.08)
        base_z = height * 0.22 + t * height * 0.62
        cone_h = height * (0.36 - t * 0.12)
        base_colour = green.lerp(top_green, t)
        b.cone(Vector((b.jitter(0.08), b.jitter(0.08), base_z)), radius, cone_h, 9 if tier < tiers - 1 else 7,
               tuple(base_colour * 0.82), tuple(base_colour.lerp(C(0.75, 0.85, 0.45), 0.25)), tuple(base_colour * 0.45),
               wobble=0.16, droop=radius * 0.22, lean=Vector((b.jitter(0.12), b.jitter(0.12), 0)))
    return b.object(name)


def broadleaf(name, seed, height, crown, green, top_green):
    b = Builder(seed)
    bend = Vector((b.jitter(0.5), b.jitter(0.5), 0))
    top = trunk(b, height * 0.62, 0.26, 0.14, sides=7, bend=bend)
    # Two short branches out of the trunk.
    for k in range(2):
        angle = b.rng.uniform(0, math.tau)
        start = top * 0.75
        end = start + Vector((math.cos(angle) * crown * 0.55, math.sin(angle) * crown * 0.55, crown * 0.45))
        r0 = b.ring(start, 0.09, 5)
        r1 = b.ring(end, 0.05, 5)
        b.tube([r0, r1], [tuple(BARK_DARK), tuple(BARK_LIGHT)], 0)
    # The canopy: a cluster of lumpy blobs around the top.
    blobs = [(top + Vector((0, 0, crown * 0.35)), crown * 0.85)]
    for k in range(6):
        angle = math.tau * k / 6 + b.jitter(0.4)
        dist = crown * b.rng.uniform(0.5, 0.75)
        blobs.append((top + Vector((math.cos(angle) * dist, math.sin(angle) * dist, b.rng.uniform(-0.15, 0.55) * crown)), crown * b.rng.uniform(0.5, 0.68)))
    for center, radius in blobs:
        shade = b.rng.uniform(-0.05, 0.05)
        base = green + C(shade, shade, shade * 0.5)
        b.blob(center, radius, base, top_green + C(shade, shade, 0), green * 0.45, squash=0.82, noise=0.18)
    return b.object(name)


def bush(name, seed, green, top_green):
    b = Builder(seed)
    for k in range(4):
        angle = math.tau * k / 4 + b.jitter(0.5)
        center = Vector((math.cos(angle) * 0.45, math.sin(angle) * 0.45, 0.45 + b.jitter(0.1)))
        b.blob(center, b.rng.uniform(0.5, 0.7), green, top_green, green * 0.45, squash=0.75, noise=0.2)
    return b.object(name)


trees = [
    pine("Pine_A", 3, 8.5, 5, 2.3, C(0.12, 0.3, 0.16), C(0.24, 0.45, 0.2)),
    pine("Pine_B", 11, 10.5, 6, 2.0, C(0.1, 0.27, 0.17), C(0.2, 0.42, 0.22)),
    broadleaf("Broadleaf_A", 5, 6.0, 2.3, C(0.25, 0.45, 0.16), C(0.52, 0.68, 0.26)),
    broadleaf("Broadleaf_B", 17, 7.0, 2.7, C(0.3, 0.46, 0.14), C(0.62, 0.7, 0.24)),
    bush("Bush_A", 23, C(0.22, 0.4, 0.15), C(0.45, 0.6, 0.22)),
]

if PREVIEW_DIR:
    os.makedirs(PREVIEW_DIR, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "VERTEX"
    scene.display.shading.show_shadows = True
    scene.render.resolution_x, scene.render.resolution_y = 1100, 460
    world = bpy.data.worlds.new("w")
    scene.world = world
    for k, obj in enumerate(trees):
        obj.location.x = k * 6.0 - 12.0
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.data.lens = 35
    cam.location = Vector((0, -26, 6))
    cam.rotation_euler = (Vector((0, 0, 4.5)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = os.path.join(PREVIEW_DIR, "trees.png")
    bpy.ops.render.render(write_still=True)
    for obj in trees:
        obj.location.x = 0.0

bpy.ops.object.select_all(action="DESELECT")
for obj in trees:
    obj.select_set(True)
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_animations=False)
print("EXPORTED", OUT, [o.name for o in trees])
