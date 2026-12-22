"""The valley swift: an original teal-and-rust bird with layered feathers, a wing rig and two loops.

Run:
  blender -b --factory-startup --python tools/blender/verdant_valley/bird.py -- <project_root>
Writes assets/environments/verdant_valley/valley_bird.glb (clips: Flap, Glide), valley_bird_perched.glb (the
same bird standing with folded wings; clips: Perch, Peck; feet at y 0) and preview renders in build/verdant_valley/bird/. Faces -z in Godot; wingspan about 1.9 m (drawn large so it reads from the ground).
"""

import json
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit as k  # noqa: E402

FPS = 30


def linear(rgb):
    return tuple(((c + 0.055) / 1.055) ** 2.4 if c > 0.04 else c / 12.92 for c in rgb) + (1.0,)


TEAL, DEEP, SLATE = linear((0.13, 0.50, 0.56)), linear((0.08, 0.33, 0.44)), linear((0.12, 0.17, 0.27))
SKY, RUST, CREAM = linear((0.36, 0.72, 0.74)), linear((0.85, 0.44, 0.20)), linear((0.96, 0.89, 0.74))
PALE = linear((0.66, 0.84, 0.78))
BEAK, EYE, GLINT = linear((0.20, 0.17, 0.18)), linear((0.04, 0.03, 0.05)), linear((1.0, 1.0, 1.0))

SHOULDER, ELBOW, WRIST, TIP = (np.array(p) for p in ((0.085, 0.055, -0.15), (0.26, 0.075, -0.10), (0.46, 0.08, -0.22), (0.98, 0.07, 0.02)))


class Mesh:
    def __init__(self):
        self.verts, self.faces, self.colours, self.groups = [], [], [], []

    def add(self, verts, faces, colours, group):
        start = len(self.verts)
        self.verts += [np.asarray(v, float) for v in verts]
        self.faces += [tuple(start + i for i in f) for f in faces]
        self.colours += colours if isinstance(colours, list) else [colours] * len(verts)
        self.groups += [group] * len(verts)

    def feather(self, root, direction, up, length, width, colour, tip_colour, group):
        """A blade with a raised quill and a rounded tip, overlapping its neighbours."""
        d = np.asarray(direction, float) / np.linalg.norm(direction)
        s = np.cross(up, d)
        s /= np.linalg.norm(s)
        u = np.cross(d, s)
        rows = ((0.0, 0.35), (0.3, 0.85), (0.72, 1.0), (0.93, 0.62), (1.0, 0.0))
        verts, cols, faces = [], [], []
        for t, w in rows:
            mid = root + d * length * t - u * 0.03 * length * t * t
            c = tuple(np.asarray(colour) + (np.asarray(tip_colour) - np.asarray(colour)) * max(0.0, (t - 0.45) / 0.55))
            verts += [mid - s * width * w / 2, mid + u * 0.012 * (1 - t), mid + s * width * w / 2]
            cols += [c, tuple(np.asarray(c) * (1.18, 1.18, 1.18, 1)), c]
        for r in range(4):
            a = r * 3
            for q in (0, 1):
                faces.append((a + q, a + q + 1, a + q + 4, a + q + 3))
        self.add(verts, faces, cols, group)

    def rings(self, rings, colours, group):
        n = len(rings[0])
        verts = [p for ring in rings for p in ring]
        faces = [(r * n + i, r * n + (i + 1) % n, (r + 1) * n + (i + 1) % n, (r + 1) * n + i) for r in range(len(rings) - 1) for i in range(n)]
        faces += [tuple(range(n))[::-1], tuple((len(rings) - 1) * n + i for i in range(n))]
        self.add(verts, faces, colours, group)


def body(m):
    n = 12
    # z, centre height, half width, half height
    path = ((0.36, 0.045, 0.022, 0.016), (0.24, 0.03, 0.052, 0.045), (0.08, 0.008, 0.088, 0.085), (-0.08, 0.0, 0.102, 0.102), (-0.2, 0.012, 0.094, 0.094),
            (-0.29, 0.036, 0.074, 0.074), (-0.35, 0.056, 0.074, 0.073), (-0.41, 0.064, 0.07, 0.066), (-0.46, 0.058, 0.05, 0.047), (-0.488, 0.05, 0.024, 0.023))
    rings, cols = [], []
    for z, y, w, h in path:
        ring = []
        for i in range(n):
            a = math.tau * i / n
            ring.append((math.cos(a) * w, y + math.sin(a) * h, z))
            side = math.sin(a)
            if z < -0.3:                                         # head: teal cap, dark eye stripe, cream throat
                c = DEEP if side > 0.55 else SLATE if side > 0.1 else CREAM
            elif z < -0.24:
                c = TEAL if side > 0.1 else CREAM
            else:
                c = TEAL if side > 0.2 else RUST if z < 0.1 else CREAM
            cols.append(c)
        rings.append(ring)
    m.rings(rings, cols, "Body")
    m.rings([[(math.cos(math.tau * i / 6) * w, y + math.sin(math.tau * i / 6) * h, z) for i in range(6)]
             for z, y, w, h in ((-0.475, 0.05, 0.023, 0.02), (-0.53, 0.044, 0.012, 0.012), (-0.59, 0.03, 0.002, 0.002))], BEAK, "Head")
    for s in (-1, 1):
        for radius, colour, push in ((0.0165, EYE, 0.0), (0.0055, GLINT, 0.0135)):
            c = np.array([s * (0.062 + push * 0.75), 0.078 + push * 0.55, -0.42 - push * 0.4])
            pts = [c + radius * np.array(d) for d in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1))]
            m.add(pts, [(0, 2, 4), (2, 1, 4), (1, 3, 4), (3, 0, 4), (2, 0, 5), (1, 2, 5), (3, 1, 5), (0, 3, 5)], colour, "Head")


def tail(m):
    for i in range(-3, 4):                                       # forked: outer feathers longest
        out = abs(i) / 3.0
        m.feather(np.array([i * 0.011, 0.045 + 0.002 * (3 - abs(i)), 0.3]), (i * 0.085, -0.02, 1.0), (0, 1, 0), 0.2 + 0.2 * out ** 1.6, 0.052,
                  DEEP, SLATE, "Tail")


def wing(m, s):
    side = "R" if s > 0 else "L"
    flip = np.array([s, 1, 1])
    up = np.array([0.0, 1.0, 0.0])

    def put(root, direction, length, width, a, b, group):
        m.feather(root * flip, np.asarray(direction) * flip, up, length, width, a, b, group)

    # Arm: a slim muscle along the leading edge.
    line = [(SHOULDER, 0.034, "Upper"), (ELBOW, 0.027, "Upper"), (ELBOW, 0.027, "Fore"), (WRIST, 0.021, "Fore"), (WRIST, 0.021, "Hand"), (WRIST * 0.45 + TIP * 0.55, 0.008, "Hand")]
    for (p, r, g0), (q, t, _) in zip(line[::2], line[1::2]):
        rings = [[(c + np.array([0, math.sin(math.tau * i / 6) * rad * 0.8, math.cos(math.tau * i / 6) * rad])) * flip for i in range(6)] for c, rad in ((p, r), (q, t))]
        m.rings(rings, SKY, g0 + side)
    for i in range(10):                                          # primaries: fan from straight back to the wing tip
        t = i / 9
        root = WRIST + (TIP - WRIST) * 0.55 * t + np.array([0, 0.002 * i, 0.0])
        angle = math.radians(84 - 72 * t ** 0.9)
        put(root, (math.cos(angle), -0.02, math.sin(angle)), 0.33 + 0.16 * math.sin(t * math.pi * 0.62), 0.078, DEEP, SLATE, "Hand" + side)
    for i in range(9):                                           # secondaries along the forearm and upper arm
        t = i / 8
        p = WRIST + (ELBOW - WRIST) * (t / 0.6) if t < 0.6 else ELBOW + (SHOULDER - ELBOW) * ((t - 0.6) / 0.4)
        put(p + np.array([0, 0.004, 0]), (0.1 - 0.16 * t, -0.03, 1.0), 0.31 - 0.03 * t, 0.082, TEAL, DEEP, ("Fore" if t < 0.6 else "Upper") + side)
    for row, (length, lift, colour, tip) in enumerate(((0.17, 0.014, SKY, TEAL), (0.095, 0.022, PALE, SKY))):
        for i in range(12):                                      # covert rows over the feather roots
            t = i / 11
            if t < 0.42:
                p, g, lean = WRIST + (TIP - WRIST) * 0.5 * (1 - t / 0.42), "Hand", 0.75 * (1 - t / 0.42)
            elif t < 0.75:
                p, g, lean = WRIST + (ELBOW - WRIST) * ((t - 0.42) / 0.33), "Fore", 0.05
            else:
                p, g, lean = ELBOW + (SHOULDER - ELBOW) * ((t - 0.75) / 0.25), "Upper", -0.05
            put(p + np.array([0, lift, 0.004]), (lean, -0.08, 1.0), length, 0.07, colour, tip, g + side)
            if row == 0:                                         # pale lining under the wing
                put(p + np.array([0, -0.012, 0.004]), (lean, 0.03, 1.0), length * 1.15, 0.075, CREAM, RUST, g + side)


def perched(m):
    """The bird at rest: upright chest, level head, wings folded along the flanks, thin legs."""
    n = 12
    # z, height, half width, half depth: rump to beak
    path = [np.array(p) for p in ((0.33, 0.185, 0.022, 0.016), (0.22, 0.215, 0.052, 0.046), (0.07, 0.265, 0.088, 0.086), (-0.07, 0.33, 0.102, 0.108), (-0.165, 0.405, 0.094, 0.1),
                                  (-0.22, 0.475, 0.076, 0.082), (-0.262, 0.535, 0.074, 0.074), (-0.315, 0.565, 0.07, 0.066), (-0.365, 0.562, 0.05, 0.047), (-0.393, 0.554, 0.024, 0.023))]
    rings, cols = [], []
    for r, (z, y, w, h) in enumerate(path):
        way = path[min(r + 1, len(path) - 1)][:2] - path[max(r - 1, 0)][:2]
        way = way / np.linalg.norm(way) if r < 6 else np.array([-0.8, 0.6]) if r == 6 else np.array([-0.96, 0.28]) if r == 7 else np.array([-1.0, 0.0])
        for i in range(n):
            a = math.tau * i / n
            side = math.sin(a)
            rings.append((math.cos(a) * w, y - way[0] * side * h, z + way[1] * side * h))
            cols.append((DEEP if side > 0.55 else SLATE if side > 0.1 else CREAM) if r > 5 else (TEAL if side > 0.1 else CREAM) if r == 5 else
                        TEAL if side > 0.2 else RUST if r > 1 else CREAM)
    m.rings([rings[r * n:(r + 1) * n] for r in range(len(path))], cols, "Body")
    m.groups[5 * n:] = ["Neck"] * n + ["Head"] * (len(path) - 6) * n
    m.rings([[(math.cos(math.tau * i / 6) * w, y + math.sin(math.tau * i / 6) * h, z) for i in range(6)]
             for z, y, w, h in ((-0.38, 0.554, 0.023, 0.02), (-0.435, 0.548, 0.012, 0.012), (-0.495, 0.534, 0.002, 0.002))], BEAK, "Head")
    back = np.array([0.0, -0.36, 0.93])
    for s in (-1, 1):
        for radius, colour, push in ((0.0165, EYE, 0.0), (0.0055, GLINT, 0.0135)):
            c = np.array([s * (0.062 + push * 0.75), 0.579 + push * 0.55, -0.325 - push * 0.4])
            m.add([c + radius * np.array(d) for d in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1))],
                  [(0, 2, 4), (2, 1, 4), (1, 3, 4), (3, 0, 4), (2, 0, 5), (1, 2, 5), (3, 1, 5), (0, 3, 5)], colour, "Head")
        # Folded wing: long primaries lowest and furthest back, then secondaries and two rows of coverts over them.
        for count, z, length, width, out, a, b in ((6, 0.02, 0.50, 0.062, 0.088, DEEP, SLATE), (6, -0.05, 0.32, 0.072, 0.096, TEAL, DEEP),
                                                   (7, -0.12, 0.20, 0.062, 0.102, SKY, TEAL), (7, -0.165, 0.12, 0.055, 0.106, PALE, SKY)):
            for i in range(count):
                t = i / (count - 1)                              # 0 = along the spine, 1 = low on the flank
                y = 0.36 + 0.085 - (z + 0.12) * 0.48 - 0.15 * t
                bulge = math.sin(math.pi * (0.24 + 0.5 * t))
                m.feather(np.array([s * out * bulge, y, z + 0.012 * i]), back + np.array([-s * 0.1, 0.06 * (t - 0.5), 0]), (s, 0.9 - 1.2 * t, 0.15), length * (1 - 0.12 * abs(t - 0.4)), width, a, b, "Body")
        hip, foot = np.array([s * 0.045, 0.25, 0.0]), np.array([s * 0.055, 0.012, -0.045])
        m.rings([[p + np.array([math.cos(math.tau * i / 5) * r, 0, math.sin(math.tau * i / 5) * r]) for i in range(5)] for p, r in ((hip, 0.026), (hip * 0.45 + foot * 0.55, 0.011), (foot, 0.009))], SLATE, "Legs")
        for angle, reach in ((-0.45, 0.075), (0.0, 0.085), (0.45, 0.075), (math.pi, 0.05)):
            tip = foot + np.array([math.sin(angle) * reach, -0.008, -math.cos(angle) * reach])
            wide = np.array([math.cos(angle), 0, math.sin(angle)]) * 0.008
            m.add([foot - wide, foot + wide, tip, foot + np.array([0, 0.012, 0])], [(0, 1, 2), (0, 2, 3), (1, 3, 2)], SLATE, "Legs")
    for i in range(-3, 4):
        m.feather(np.array([i * 0.011, 0.2 + 0.002 * (3 - abs(i)), 0.27]), (i * 0.035, -0.3, 1.0), (0, 1, 0.3), 0.2 + 0.2 * (abs(i) / 3.0) ** 1.6, 0.052, DEEP, SLATE, "Tail")


def build_mesh(folded=False):
    m = Mesh()
    if folded:
        perched(m)
    else:
        body(m)
        tail(m)
        wing(m, 1)
        wing(m, -1)
    me = bpy.data.meshes.new("ValleyBird")
    me.from_pydata([k.to_blender(*v) for v in m.verts], [], m.faces)
    me.materials.append(k.material("Verdant_Bird"))
    me.materials[0].use_backface_culling = False
    idx = np.empty(len(me.loops), np.int32)
    me.loops.foreach_get("vertex_index", idx)
    k.colour_corners(me, np.asarray(m.colours, np.float32)[idx])
    me.uv_layers.new(name="UVMap")
    me.shade_smooth()
    ob = bpy.data.objects.new("ValleyBird", me)
    bpy.context.scene.collection.objects.link(ob)
    for name in dict.fromkeys(g for g in m.groups if g != "Neck"):
        ob.vertex_groups.new(name=name)
    for i, (name, v) in enumerate(zip(m.groups, m.verts)):
        if not folded and name == "Body" and v[2] < -0.27:                      # neck blends into the head
            w = min(1.0, (-0.27 - v[2]) / 0.09)
            ob.vertex_groups["Body"].add([i], 1 - w, "REPLACE")
            ob.vertex_groups["Head"].add([i], w, "REPLACE")
        elif name == "Neck":
            ob.vertex_groups["Body"].add([i], 0.5, "REPLACE")
            ob.vertex_groups["Head"].add([i], 0.5, "REPLACE")
        else:
            ob.vertex_groups[name].add([i], 1.0, "REPLACE")
    return ob


def build_rig(ob):
    arm = bpy.data.objects.new("BirdRig", bpy.data.armatures.new("BirdRig"))
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")

    def bone(name, head, tail_, parent=None):
        b = arm.data.edit_bones.new(name)
        b.head, b.tail = k.to_blender(*head), k.to_blender(*tail_)
        b.parent = arm.data.edit_bones.get(parent) if parent else None

    bone("Body", (0, 0, 0.1), (0, 0, -0.2))
    bone("Head", (0, 0.03, -0.28), (0, 0.06, -0.45), "Body")
    bone("Tail", (0, 0.045, 0.28), (0, 0.045, 0.5), "Body")
    for side, s in (("R", 1), ("L", -1)):
        f = np.array([s, 1, 1])
        bone("Upper" + side, SHOULDER * f, ELBOW * f, "Body")
        bone("Fore" + side, ELBOW * f, WRIST * f, "Upper" + side)
        bone("Hand" + side, WRIST * f, TIP * f, "Fore" + side)
    bpy.ops.object.mode_set(mode="OBJECT")
    ob.parent = arm
    ob.modifiers.new("rig", "ARMATURE").object = arm
    return arm


def build_perched_rig(ob):
    arm = bpy.data.objects.new("BirdRig", bpy.data.armatures.new("BirdRig"))
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for name, head, end, parent in (("Legs", (0, 0, 0), (0, 0.2, 0), None), ("Body", (0, 0.22, 0.0), (0, 0.42, -0.17), "Legs"),
                                    ("Head", (0, 0.475, -0.22), (0, 0.56, -0.36), "Body"), ("Tail", (0, 0.2, 0.26), (0, 0.13, 0.48), "Body")):
        b = arm.data.edit_bones.new(name)
        b.head, b.tail = k.to_blender(*head), k.to_blender(*end)
        b.parent = arm.data.edit_bones.get(parent) if parent else None
    bpy.ops.object.mode_set(mode="OBJECT")
    ob.parent = arm
    ob.modifiers.new("rig", "ARMATURE").object = arm
    return arm


def turn(pose_bone, roll=0.0, sweep=0.0, pitch=0.0):
    """Rotation about the bird's own axes (Blender space: y forward, z up)."""
    r = Matrix.Rotation(sweep, 3, "Z") @ Matrix.Rotation(pitch, 3, "X") @ Matrix.Rotation(roll, 3, "Y")
    rest = pose_bone.bone.matrix_local.to_3x3()
    pose_bone.rotation_mode = "QUATERNION"
    pose_bone.rotation_quaternion = (rest.inverted() @ r @ rest).to_quaternion()


def pose(arm, shoulder, fore, hand, fold, bob, pitch, tail_pitch):
    b = arm.pose.bones
    for side, s in (("R", 1), ("L", -1)):
        turn(b["Upper" + side], -s * shoulder, -s * fold * 0.15)
        turn(b["Fore" + side], -s * fore, s * fold * 0.3)
        turn(b["Hand" + side], -s * hand, -s * fold)
    turn(b["Body"], pitch=pitch)
    turn(b["Head"], pitch=-pitch * 0.9)
    turn(b["Tail"], pitch=tail_pitch)
    rest = b["Body"].bone.matrix_local.to_3x3()
    b["Body"].location = rest.inverted() @ Vector((0, 0, bob))


def pose_perched(arm, bow, head_pitch, head_yaw, head_roll, tail_pitch):
    b = arm.pose.bones
    turn(b["Body"], pitch=bow)
    turn(b["Head"], head_roll, head_yaw, head_pitch - bow * 0.55)
    turn(b["Tail"], pitch=tail_pitch)


def steps(t, keys):
    """Holds each value, then snaps to the next in a few frames: how small birds move their heads."""
    out = keys[0][1]
    for at, value in keys[1:]:
        u = min(1.0, max(0.0, (t - at) / 0.022))
        out += (value - out) * u * u * (3 - 2 * u)
    return out


def perch(t):
    t /= math.tau
    yaw = steps(t, ((0, 0.0), (0.1, 0.55), (0.3, 0.2), (0.38, -0.6), (0.62, -0.15), (0.7, 0.35), (0.93, 0.0)))
    roll = steps(t, ((0, 0.0), (0.38, 0.22), (0.62, 0.0), (0.7, -0.18), (0.93, 0.0)))
    flick = max(0.0, math.sin((t - 0.45) / 0.06 * math.pi)) if 0.45 < t < 0.51 else 0.0
    return (0.03 * math.sin(t * math.tau * 3), 0.04 * math.sin(t * math.tau * 3 + 0.6), yaw, roll, 0.3 * flick)


def peck(t):
    t /= math.tau
    down = steps(t, ((0, 0.0), (0.12, 0.8), (0.2, 1.0), (0.27, 0.8), (0.35, 1.0), (0.42, 0.75), (0.5, 1.0), (0.6, 0.0)))
    return (-0.95 * down, -0.75 * down, steps(t, ((0, 0.0), (0.72, 0.5), (0.9, 0.0))), 0.0, 0.35 * down)


def clip(arm, name, frames, fn, pose=pose):
    action = bpy.data.actions.new(name)
    arm.animation_data_create()
    arm.animation_data.action = action
    for f in range(0, frames + 1):
        pose(arm, *fn(math.tau * f / frames))
        for b in arm.pose.bones:
            b.keyframe_insert("rotation_quaternion", frame=f)
        if pose is not pose_perched:
            arm.pose.bones["Body"].keyframe_insert("location", frame=f)
    track = arm.animation_data.nla_tracks.new()
    track.name = name
    track.strips.new(name, 0, action)
    arm.animation_data.action = None


def flap(t):
    down = math.cos(t)                                           # 1 = top of the stroke
    rising = max(0.0, -math.sin(t))                              # wings half fold on the way up
    return (0.12 + 0.72 * down, 0.3 * math.cos(t - 0.8) + 0.05, 0.42 * math.cos(t - 1.35), 0.55 * rising, -0.045 * math.cos(t - 0.35), 0.05 * math.sin(t), 0.1 * math.cos(t - 0.6))


def glide(t):
    return (0.16 + 0.025 * math.sin(t), -0.04, -0.07 + 0.04 * math.sin(t - 0.7), 0.1, 0.01 * math.sin(t), 0.0, 0.03 * math.sin(t * 2))


def render(arm, out, shots, aim):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.color_type = "VERTEX"
    scene.display.shading.light = "STUDIO"
    scene.render.resolution_x, scene.render.resolution_y = 640, 420
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.data.lens = 55
    for name, eye, frame, track in shots:
        for t in arm.animation_data.nla_tracks:
            t.mute = t.name != track
        scene.frame_set(frame)
        cam.location = k.to_blender(*eye)
        cam.rotation_euler = (k.to_blender(*aim) - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(out, name + ".png")
        bpy.ops.render.render(write_still=True)
    for t in arm.animation_data.nla_tracks:
        t.mute = False


def build(root, folded):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    k._mats.clear()                                          # the reset above removed the materials too
    bpy.context.scene.render.fps = FPS
    ob = build_mesh(folded)
    if folded:
        arm = build_perched_rig(ob)
        clip(arm, "Perch", 150, perch, pose_perched)
        clip(arm, "Peck", 66, peck, pose_perched)
        shots = (("perch_side", (1.7, 0.6, -0.3), 0, "Perch"), ("perch_front", (0.8, 0.7, -1.6), 25, "Perch"), ("perch_back", (0.9, 0.9, 1.5), 0, "Perch"), ("peck", (1.6, 0.5, -0.7), 27, "Peck"))
        aim = (0, 0.3, 0)
    else:
        arm = build_rig(ob)
        clip(arm, "Flap", 18, flap)
        clip(arm, "Glide", 60, glide)
        shots = (("top", (0.9, 2.0, 1.4), 0, "Glide"), ("front", (0.9, 0.5, -2.4), 0, "Glide"), ("up", (1.8, 0.4, -1.6), 0, "Flap"), ("down", (1.8, 0.4, -1.6), 9, "Flap"))
        aim = (0, 0.02, 0)
    out = os.path.join(root, "build", "verdant_valley", "bird")
    os.makedirs(out, exist_ok=True)
    render(arm, out, shots, aim)
    bpy.context.scene.frame_set(0)
    for o in bpy.context.scene.objects:
        o.select_set(o in (ob, arm))
    bpy.ops.export_scene.gltf(filepath=os.path.join(root, "assets", "environments", "verdant_valley", "valley_bird_perched.glb" if folded else "valley_bird.glb"), export_format="GLB", export_yup=True,
                              use_selection=True, export_animation_mode="NLA_TRACKS", export_vertex_color="ACTIVE", export_all_vertex_colors=False)
    print("BIRD_REPORT " + json.dumps({"tris": k.triangles([ob]), "clips": [t.name for t in arm.animation_data.nla_tracks]}))



if __name__ == "__main__":
    project = sys.argv[sys.argv.index("--") + 1]
    build(project, False)
    build(project, True)
