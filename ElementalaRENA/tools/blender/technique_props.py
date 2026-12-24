"""Builds the solid things the second kit throws, raises and wears (D90) as one GLB, one mesh object per prop.

Origins: things that stand (Monolith, StoneHand, GraveHand, Pole) at the middle of their base; things that fly (Crane, Feather,
WindDisc, Millstone, ShadowHand) at their middle or wrist. Forward is +Y here, -Z in Godot. Palms face forward.

Run (from the project folder):
  blender -b --factory-startup --python tools/blender/technique_props.py -- assets/vfx/shared/technique_props.glb [preview.png]
"""

import math
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

ARGS = sys.argv[sys.argv.index("--") + 1:]
OUT = ARGS[0]
PREVIEW = ARGS[1] if len(ARGS) > 1 else None
bpy.ops.wm.read_factory_settings(use_empty=True)

COLORS = {   # colour, glow
    "Stone": ((0.21, 0.135, 0.08, 1), 0), "StoneLight": ((0.34, 0.235, 0.14, 1), 0), "StoneDark": ((0.085, 0.055, 0.036, 1), 0),
    "Moss": ((0.2, 0.29, 0.1, 1), 0), "Ink": ((0.035, 0.02, 0.06, 1), 0), "InkEdge": ((0.36, 0.14, 0.72, 1), 1.6),
    "Paper": ((0.9, 0.95, 0.97, 1), 0), "PaperShade": ((0.5, 0.72, 0.78, 1), 0), "PaperInk": ((0.75, 0.16, 0.12, 1), 0),
    "Iron": ((0.13, 0.13, 0.19, 1), 0), "Copper": ((0.62, 0.3, 0.12, 1), 0), "Spark": ((0.72, 0.6, 1.0, 1), 3.0),
    "WaterDeep": ((0.02, 0.2, 0.55, 1), 0), "Water": ((0.05, 0.45, 0.85, 1), 0), "Foam": ((0.85, 0.96, 1.0, 1), 0), "Ice": ((0.62, 0.86, 1.0, 1), 0), "Wind": ((0.8, 0.96, 0.98, 1), 1.2), "FlameDeep": ((0.85, 0.12, 0.02, 1), 1.6),
    "Flame": ((1.0, 0.36, 0.04, 1), 2.2), "FlameCore": ((1.0, 0.78, 0.25, 1), 3.0),
}


def material(name):
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    color, glow = COLORS[name]
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.use_backface_culling = False
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = color
    bsdf.inputs["Roughness"].default_value = 0.9
    if glow:
        bsdf.inputs["Emission Color"].default_value = color
        bsdf.inputs["Emission Strength"].default_value = glow
    return mat


class Prop:
    def __init__(self, name, *materials):
        self.name, self.bm, self.slots = name, bmesh.new(), list(materials)

    def hull(self, points, mat=0):
        """The convex solid around `points`."""
        verts = [self.bm.verts.new(p) for p in points]
        made = bmesh.ops.convex_hull(self.bm, input=verts)
        for face in made["geom"]:
            if isinstance(face, bmesh.types.BMFace):
                face.material_index = mat
        loose = [v for v in verts if v.is_valid and not v.link_faces]
        bmesh.ops.delete(self.bm, geom=loose, context="VERTS")

    def bone(self, a, b, ra, rb, sides=5, mat=0, flat=1.0, up=Vector((0, 0, 1))):
        """A tapered rod from a to b; `flat` squashes it along `up`."""
        a, b = Vector(a), Vector(b)
        axis = (b - a).normalized()
        side = axis.cross(up if abs(axis.dot(up)) < 0.95 else Vector((0, 1, 0))).normalized()
        other = side.cross(axis)
        points = []
        for center, radius in ((a, ra), (b, rb)):
            for i in range(sides):
                angle = math.tau * (i + 0.5) / sides
                points.append(center + side * math.cos(angle) * radius + other * math.sin(angle) * radius * flat)
        self.hull(points, mat)

    def sheet(self, points, mat=0):
        face = self.bm.faces.new([self.bm.verts.new(p) for p in points])
        face.material_index = mat

    def done(self, x):
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        for name in self.slots:
            mesh.materials.append(material(name))
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        obj["show_x"] = x
        return obj


def monolith():
    """A pillar broken out of the ground: a leaning top, a carved band, moss where the rain sits."""
    p, r = Prop("Monolith", "Stone", "StoneLight", "StoneDark", "Moss"), random.Random(4)
    def ring(z, radius):
        return [Vector((math.cos(math.tau * i / 7) * radius * r.uniform(0.88, 1.08), math.sin(math.tau * i / 7) * radius * r.uniform(0.88, 1.08), z)) for i in range(7)]
    p.hull(ring(-0.4, 0.86) + ring(1.0, 0.72), 0)
    p.hull(ring(1.0, 0.62) + ring(1.22, 0.62), 2)
    p.hull(ring(1.2, 0.74) + [v + Vector((0, 0, v.x * 0.3)) for v in ring(2.35, 0.56)], 1)
    p.hull([v + Vector((0, 0, v.x * 0.3)) for v in ring(2.32, 0.5) + ring(2.46, 0.36)], 3)
    for i in range(5):
        a = math.tau * i / 5 + 0.3
        c = Vector((math.cos(a) * 0.95, math.sin(a) * 0.95, 0))
        p.hull([c + Vector((r.uniform(-0.28, 0.28), r.uniform(-0.28, 0.28), r.uniform(-0.2, 0.42))) for _ in range(9)], i % 3)
    return p


def millstone():
    """A wheel of stone that rolls forward: the axle lies along X."""
    p = Prop("Millstone", "Stone", "StoneLight", "StoneDark")
    def ring(x, radius, n=14):
        return [Vector((x, math.cos(math.tau * i / n) * radius, math.sin(math.tau * i / n) * radius)) for i in range(n)]
    p.hull(ring(-0.24, 0.98) + ring(0.24, 0.98) + ring(-0.3, 0.86) + ring(0.3, 0.86), 0)
    for s in (-1, 1):
        p.hull(ring(s * 0.3, 0.34, 8) + ring(s * 0.42, 0.28, 8), 1)
        p.hull(ring(s * 0.4, 0.14, 4) + ring(s * 0.45, 0.14, 4), 2)
        for i in range(7):
            a = math.tau * i / 7
            out = Vector((0, math.cos(a), math.sin(a)))
            across = Vector((0, -math.sin(a), math.cos(a)))
            p.hull([Vector((s * x, 0, 0)) + out * d + across * w for x in (0.29, 0.335) for d in (0.42, 0.8) for w in (-0.045, 0.045)], 2)
    for i in range(9):
        a = math.tau * i / 9
        out = Vector((0, math.cos(a), math.sin(a)))
        across = Vector((0, -math.sin(a), math.cos(a)))
        p.hull([Vector((x, 0, 0)) + out * d + across * w for x in (-0.2, 0.2) for d in (0.93, 1.06) for w in (-0.12, 0.12)], 1)
    return p


def hand(name, mats, thick, spread, curl, nails, arm_length, wrist):
    """A hand standing on its wrist, palm forward (+Y), fingers up."""
    p = Prop(name, *mats)
    if arm_length > 0:
        p.bone((0, 0, -0.3), (0, 0, arm_length), wrist * 1.35, wrist, 6, 0)
    base = arm_length
    p.hull([Vector((x, y, base + z)) for x, z, y in [(-0.3, 0.0, 0.12), (0.3, 0.0, 0.12), (-0.3, 0.0, -0.14), (0.3, 0.0, -0.14), (-0.46, 0.72, 0.13), (0.46, 0.72, 0.13),
            (-0.44, 0.72, -0.15), (0.44, 0.72, -0.15), (0.0, 0.84, 0.12), (0.0, 0.84, -0.16), (-0.44, 0.3, 0.16), (0.42, 0.35, 0.14)]], 0)
    def finger(start, way, length, radius):
        a, way = Vector(start), Vector(way).normalized()
        for joint in range(3):
            step = length * (0.42, 0.33, 0.27)[joint]
            b = a + way * step
            tip = radius * (0.92, 0.8, 0.12 if nails else 0.62)[joint]
            p.bone(a - way * radius * 0.35, b, radius * (1.0, 0.94, 0.82)[joint], tip, 5, (0, 1 % len(mats), 1 if nails else 0)[joint] if nails else (0, 1, 0)[joint], up=Vector((0, 1, 0)))
            a, way = b, (Matrix.Rotation(-curl, 3, "X") @ way).normalized()
    for i in range(4):
        k = (i - 1.5) / 1.5
        finger((k * 0.36, 0, base + 0.78 - abs(k) * 0.05), (k * spread, 0.08, 1), (0.78, 0.95, 0.9, 0.68)[i], thick)
    finger((-0.42, 0.05, base + 0.22), (-0.9, 0.35, 0.75), 0.75, thick * 1.12)
    return p


def crane():
    """A folded paper crane, flying forward."""
    p = Prop("Crane", "Paper", "PaperShade", "PaperInk")
    p.hull([(0, 0.2, 0), (0, -0.24, 0.02), (0.06, 0, 0.03), (-0.06, 0, 0.03), (0, 0, -0.13)], 1)
    for s in (-1, 1):
        root_f, root_b = Vector((s * 0.03, 0.15, 0.03)), Vector((s * 0.03, -0.16, 0.03))
        mid_f, mid_b = Vector((s * 0.3, 0.1, 0.17)), Vector((s * 0.28, -0.12, 0.15))
        tip = Vector((s * 0.62, -0.1, 0.12))
        p.sheet([root_f, mid_f, mid_b, root_b], 0)
        p.sheet([mid_f, tip, mid_b], 1)
        p.sheet([mid_f + (tip - mid_f) * 0.62, tip, mid_b + (tip - mid_b) * 0.62], 2)
        p.sheet([Vector((s * 0.035, 0.16, 0)), Vector((0, 0.42, 0.24)), Vector((0, 0.18, 0.06))], 0)
        p.sheet([Vector((s * 0.035, -0.18, 0)), Vector((0, -0.52, 0.2)), Vector((0, -0.2, 0.06))], 0)
    p.hull([(0, 0.4, 0.25), (0, 0.56, 0.17), (0.025, 0.42, 0.2), (-0.025, 0.42, 0.2)], 2)
    return p


def feather():
    """A crow's feather hard enough to throw: a quill, a notched vane, a violet edge."""
    p = Prop("Feather", "Ink", "InkEdge")
    p.bone((0, -0.42, 0), (0, 0.5, 0), 0.022, 0.006, 4, 1)
    for s in (-1, 1):
        edge = [(0.0, 0.52), (0.055, 0.36), (0.1, 0.2), (0.07, 0.15), (0.125, 0.0), (0.09, -0.06), (0.1, -0.2), (0.02, -0.26)]
        inner = [Vector((0, y, 0.0)) for _, y in edge]
        outer = [Vector((s * x, y, 0.03 * x / 0.12)) for x, y in edge]
        for i in range(len(edge) - 1):
            if i == 0:
                p.sheet([inner[0], outer[1], inner[1]], 0)
            else:
                p.sheet([inner[i], outer[i], outer[i + 1], inner[i + 1]], 0)
            a, b = outer[i], outer[i + 1]
            p.sheet([a, b, b + Vector((s * 0.018, -0.01, 0)), a + Vector((s * 0.018, -0.01, 0))], 1)
    return p


def ice_pane():
    """A mirror of ice: a tall seven-sided slab with a bevelled rim, its face forward."""
    p = Prop("IcePane", "Ice")
    shape = [(-0.7, 0.0), (0.75, 0.0), (1.12, 0.7), (0.95, 1.7), (0.2, 2.3), (-0.75, 1.95), (-1.15, 1.0)]
    p.hull([Vector((x, 0.0, z)) for x, z in shape] + [Vector((x * 0.86, y, 0.12 + z * 0.88)) for x, z in shape for y in (-0.09, 0.09)], 0)
    for x, h, lean in ((-0.95, 0.6, -0.2), (0.95, 0.75, 0.25), (0.45, 0.4, 0.1), (-0.4, 0.45, -0.1)):
        p.bone((x, 0.1, -0.1), (x + lean, 0.16, h), 0.17, 0.01, 5, 0)
    return p


def icicle():
    p = Prop("Icicle", "Ice")
    p.bone((0, 0, 0.5), (0, 0, -0.6), 0.15, 0.004, 5)
    p.bone((0, 0, 0.45), (0, 0, 0.75), 0.15, 0.03, 5)
    p.bone((0.1, 0.03, 0.5), (0.13, 0.03, 0.0), 0.075, 0.004, 4)
    p.bone((-0.09, -0.04, 0.45), (-0.12, -0.04, 0.12), 0.065, 0.004, 4)
    return p


def wave():
    """A breaking wave running forward: a hollow curling face, foam on the lip, low at both ends."""
    p, r = Prop("Wave", "WaterDeep", "Water", "Foam"), random.Random(2)
    line = [(-1.15, 0.0), (-0.75, 0.42), (-0.4, 0.86), (-0.05, 1.16), (0.32, 1.27), (0.62, 1.14), (0.74, 0.9), (0.56, 0.98), (0.34, 0.92), (0.16, 0.66), (0.14, 0.34), (0.3, 0.0)]
    tone = [0, 0, 1, 1, 2, 2, 2, 1, 1, 0, 0]
    n, rows = 12, []
    for i in range(n + 1):
        k = i / n * 2 - 1
        tall = (1 - abs(k) ** 3) * r.uniform(0.9, 1.08) + 0.05
        rows.append([Vector((k * 1.35, y * (0.6 + 0.4 * tall) - 0.35 * k * k, z * tall)) for y, z in line])
    for a, b in zip(rows, rows[1:]):
        for j in range(len(line) - 1):
            p.sheet([a[j], b[j], b[j + 1], a[j + 1]], tone[j])
    for i in range(9):
        k = i / 8 * 2 - 1
        c = Vector((k * 1.15, 0.68 - 0.3 * k * k, 0.95 * (1 - abs(k) ** 3) + 0.08))
        s = r.uniform(0.07, 0.14)
        p.hull([c + Vector((x * s, y * s, z * s)) for x, y, z in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1))], 2)
    return p


def pole():
    """A lightning stake: an iron spike with copper wound round it and a live tip."""
    p = Prop("Pole", "Iron", "Copper", "Spark")
    p.bone((0, 0, -0.35), (0, 0, 1.5), 0.05, 0.075, 6, 0)
    for i in range(4):
        z = 0.75 + i * 0.16
        p.bone((0, 0, z), (0, 0, z + 0.09), 0.15 - i * 0.012, 0.15 - i * 0.012, 8, 1)
    p.hull([(0, 0, 1.98), (0.12, 0, 1.68), (-0.12, 0, 1.68), (0, 0.12, 1.68), (0, -0.12, 1.68), (0, 0, 1.45)], 2)
    for i in range(3):
        a = math.tau * i / 3
        p.bone((math.cos(a) * 0.05, math.sin(a) * 0.05, 1.42), (math.cos(a) * 0.24, math.sin(a) * 0.24, 1.72), 0.03, 0.008, 4, 0)
    return p


def wind_disc():
    """A plate of wind lying flat: a hoop with six swept blades."""
    p = Prop("WindDisc", "Wind", "PaperShade")
    n = 24
    for i in range(n):
        a, b = math.tau * i / n, math.tau * (i + 1) / n
        for r0, r1, z, m in ((0.8, 0.92, 0.0, 0), (0.92, 1.0, -0.015, 1)):
            p.sheet([Vector((math.cos(t) * r, math.sin(t) * r, z)) for t, r in ((a, r0), (b, r0), (b, r1), (a, r1))], m)
    for i in range(6):
        a = math.tau * i / 6
        path = [(a, 0.12), (a + 0.35, 0.4), (a + 0.62, 0.66), (a + 0.8, 0.82)]
        for (t0, r0), (t1, r1) in zip(path, path[1:]):
            w0, w1 = 0.34 * (1 - r0 * 0.8), 0.34 * (1 - r1 * 0.8)
            p.sheet([Vector((math.cos(t0) * r0, math.sin(t0) * r0, 0.05)), Vector((math.cos(t1) * r1, math.sin(t1) * r1, 0.02)),
                     Vector((math.cos(t1 - w1) * r1, math.sin(t1 - w1) * r1, 0)), Vector((math.cos(t0 - w0) * r0, math.sin(t0 - w0) * r0, 0))], i % 2)
    return p


def wings():
    """Two wings of flame, worn on the back: three rows of feathers, hottest at the bone."""
    p = Prop("Wings", "FlameDeep", "Flame", "FlameCore")
    for s in (-1, 1):
        for row, (count, length, mat, depth) in enumerate(((8, 1.0, 0, -0.05), (7, 0.7, 1, -0.02), (6, 0.42, 2, 0.01))):
            for i in range(count):
                k = i / (count - 1)
                root = Vector((s * (0.1 + 1.05 * k), depth - 0.25 * math.sin(k * 2.2), 0.05 + 0.75 * math.sin(k * 1.7)))
                angle = math.radians(-82 + 98 * k)
                way = Vector((s * math.cos(angle), -0.12, math.sin(angle)))
                side = Vector((-s * math.sin(angle), 0, math.cos(angle)))
                size = length * (0.72 + 0.6 * k)
                p.sheet([root - side * 0.1, root + way * size * 0.55 - side * 0.13, root + way * size, root + way * size * 0.5 + side * 0.11, root + side * 0.1], mat)
    return p


props = [monolith(), millstone(), hand("StoneHand", ("Stone", "StoneLight"), 0.17, 0.16, 0.2, False, 0.7, 0.32),
         hand("GraveHand", ("Ink", "InkEdge"), 0.085, 0.5, 0.42, True, 0.75, 0.13), crane(), feather(), ice_pane(), icicle(), pole(), wind_disc(), wings(), wave()]
objects = [prop.done(i) for i, prop in enumerate(props)]
shadow = hand("ShadowHand", ("Ink", "InkEdge"), 0.09, 0.6, 0.3, True, 0.0, 0.13).done(len(props))
shadow.data.transform(Matrix.Rotation(math.radians(-90), 4, "X"))   # reaching forward, palm down
objects.append(shadow)

for obj in objects:
    obj.select_set(True)
    print(obj.name, len(obj.data.polygons), [round(v, 2) for v in obj.dimensions])
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_yup=True, export_animations=False)

if PREVIEW:
    scene = bpy.context.scene
    for i, obj in enumerate(objects):
        obj.location = ((i % 6) * 2.9, 0, -(i // 6) * 3.4)
        obj.rotation_euler = (0, 0, math.pi + 0.5)
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light, scene.display.shading.color_type = "STUDIO", "MATERIAL"
    for mat in bpy.data.materials:
        mat.diffuse_color = COLORS[mat.name][0]
    scene.render.resolution_x, scene.render.resolution_y = 1500, 700
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.data.type, cam.data.ortho_scale = "ORTHO", 18.5
    cam.location = (7.2, -20, 2.4)
    cam.rotation_euler = (math.radians(85), 0, 0)
    scene.render.filepath = PREVIEW
    bpy.ops.render.render(write_still=True)
