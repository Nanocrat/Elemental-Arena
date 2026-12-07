"""Keyframes original bending moves on the Universal Animation Library skeleton and exports them.

Poses are written as directions in armature space (the character faces -Y, +Z is up, its right is -X):
"point the right upper arm forward", "lean the chest forward 15 degrees", "lift the right knee".
Each pose starts from the first frame of Idle_Loop, so unlisted bones stay natural.

Run (from the project folder):
  blender -b --factory-startup --python tools/blender/build_bending_anims.py -- <UAL1_Standard.glb> <out.glb> [preview_dir]
"""

import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

ARGS = sys.argv[sys.argv.index("--") + 1:]
SOURCE, OUT = ARGS[0], ARGS[1]
PREVIEW_DIR = ARGS[2] if len(ARGS) > 2 else None
FPS = 30

F = Vector((0, -1, 0))   # forward
B = Vector((0, 1, 0))    # back
U = Vector((0, 0, 1))
D = Vector((0, 0, -1))


def side_vec(s):
    """s = +1 for the character's right (-X), -1 for its left (+X)."""
    return Vector((-s, 0, 0))


def n(*parts):
    v = Vector((0, 0, 0))
    for p in parts:
        v += p
    return v.normalized()


# ------------------------------------------------------------------ scene

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SOURCE)
ARM = next(o for o in bpy.context.scene.objects if o.type == "ARMATURE")
for o in list(bpy.context.scene.objects):
    if o.type == "MESH" and o.name.startswith("Icosphere"):
        bpy.data.objects.remove(o, do_unlink=True)
SOURCE_ACTIONS = list(bpy.data.actions)
IDLE = next(a for a in SOURCE_ACTIONS if a.name.startswith("Idle_Loop"))
bpy.context.scene.render.fps = FPS
bpy.context.view_layer.objects.active = ARM
for pb in ARM.pose.bones:
    pb.rotation_mode = "QUATERNION"

ARM.animation_data_create()
ARM.animation_data.action = IDLE
bpy.context.scene.frame_set(0)
bpy.context.view_layer.update()
BASE = {pb.name: pb.matrix_basis.copy() for pb in ARM.pose.bones}
ARM.animation_data.action = None
HIERARCHY = [pb.name for pb in ARM.pose.bones]  # parents come before children


def reset_pose():
    for pb in ARM.pose.bones:
        pb.matrix_basis = BASE[pb.name].copy()
    bpy.context.view_layer.update()


def point(bone, direction):
    """Rotates `bone` (in armature space) so it points along `direction`."""
    pb = ARM.pose.bones[bone]
    m = pb.matrix.copy()
    current = (m.to_3x3() @ Vector((0, 1, 0))).normalized()
    rot = current.rotation_difference(direction.normalized()).to_matrix()
    pb.matrix = Matrix.Translation(m.translation) @ (rot @ m.to_3x3()).to_4x4()
    bpy.context.view_layer.update()


def rotate(bone, axis, degrees):
    """Rotates `bone` about an armature-space axis through its head (lean, twist, spin)."""
    pb = ARM.pose.bones[bone]
    m = pb.matrix.copy()
    rot = Matrix.Rotation(math.radians(degrees), 3, Vector(axis))
    pb.matrix = Matrix.Translation(m.translation) @ (rot @ m.to_3x3()).to_4x4()
    bpy.context.view_layer.update()


def shift(bone, offset):
    pb = ARM.pose.bones[bone]
    m = pb.matrix.copy()
    m.translation += Vector(offset)
    pb.matrix = m
    bpy.context.view_layer.update()


# ------------------------------------------------------------------ pose vocabulary

def guard(s):
    """Fist up near the chest on side s."""
    point(f"upperarm_{'r' if s > 0 else 'l'}", n(side_vec(s) * 0.35, D * 0.8, F * 0.25))
    point(f"lowerarm_{'r' if s > 0 else 'l'}", n(F * 0.75, U * 0.55, -side_vec(s) * 0.25))


def arm_out(s, direction, bend=0.0):
    sfx = "r" if s > 0 else "l"
    point(f"upperarm_{sfx}", direction)
    point(f"lowerarm_{sfx}", n(direction, U * bend))
    point(f"hand_{sfx}", n(direction, U * 0.35))


def lean(degrees):
    for bone, share in (("spine_01", 0.3), ("spine_02", 0.35), ("spine_03", 0.35)):
        rotate(bone, (1, 0, 0), degrees * share)


def twist(degrees):
    for bone, share in (("spine_01", 0.25), ("spine_02", 0.35), ("spine_03", 0.4)):
        rotate(bone, (0, 0, 1), degrees * share)


def legs_squat(depth):
    shift("pelvis", (0, 0, -depth))
    for s in (1, -1):
        sfx = "r" if s > 0 else "l"
        point(f"thigh_{sfx}", n(D * 0.9, F * (depth * 4.0), side_vec(s) * 0.12))
        point(f"calf_{sfx}", n(D * 0.95, B * (depth * 3.0)))


# ------------------------------------------------------------------ moves (time in seconds -> pose function)

def palm_strike(s):
    other = -s
    def ready():
        guard(s); guard(other)
    def strike():
        twist(28 * s); lean(6)
        arm_out(s, n(F, side_vec(s) * 0.05, D * 0.04))
        point(f"upperarm_{'r' if other > 0 else 'l'}", n(side_vec(other) * 0.3, D * 0.7, B * 0.45))
        point(f"lowerarm_{'r' if other > 0 else 'l'}", n(F * 0.5, U * 0.7))
    return [(0.0, ready), (0.1, strike), (0.22, strike), (0.5, ready)]


def double_push():
    def gather():
        lean(-5)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(D * 0.6, B * 0.45, side_vec(s) * 0.35))
            point(f"lowerarm_{sfx}", n(F * 0.7, U * 0.55, -side_vec(s) * 0.2))
    def push():
        lean(14)
        for s in (1, -1):
            arm_out(s, n(F, side_vec(s) * 0.12, U * 0.05))
    return [(0.0, gather), (0.13, push), (0.26, push), (0.55, gather)]


def whip_sweep(s):
    def windup():
        twist(-35 * s)
        arm_out(s, n(-side_vec(s) * 0.75, F * 0.6, D * 0.1), 0.15)
        guard(-s)
    def mid():
        arm_out(s, n(F, D * 0.05))
        guard(-s)
    def follow():
        twist(38 * s)
        arm_out(s, n(side_vec(s) * 0.9, F * 0.25, U * 0.05))
        guard(-s)
    def ready():
        guard(s); guard(-s)
    return [(0.0, windup), (0.14, mid), (0.26, follow), (0.36, follow), (0.6, ready)]


def earth_raise():
    def low():
        lean(16)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(D * 0.8, F * 0.4, side_vec(s) * 0.2))
            point(f"lowerarm_{sfx}", n(F * 0.6, D * 0.6))
    def high():
        lean(-10)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(F * 0.6, U * 0.7, side_vec(s) * 0.22))
            point(f"lowerarm_{sfx}", n(F * 0.3, U * 0.95))
    return [(0.0, low), (0.3, high), (0.55, high), (0.85, lambda: (guard(1), guard(-1)))]


def earth_stomp():
    def lift():
        lean(-6)
        point("thigh_r", n(F * 0.85, D * 0.5))
        point("calf_r", n(D, F * 0.1))
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(side_vec(s) * 0.6, U * 0.25, F * 0.2))
            point(f"lowerarm_{sfx}", n(U * 0.8, side_vec(s) * 0.2))
    def stomp():
        lean(12)
        legs_squat(0.12)
        point("thigh_r", n(D * 0.85, F * 0.45, side_vec(1) * 0.2))
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(D * 0.7, side_vec(s) * 0.55, F * 0.25))
            point(f"lowerarm_{sfx}", n(D * 0.8, side_vec(s) * 0.4, F * 0.3))
    return [(0.0, lambda: None), (0.2, lift), (0.32, stomp), (0.5, stomp), (0.85, lambda: None)]


def spin_sweep():
    def spun(angle):
        def pose():
            rotate("pelvis", (0, 0, 1), angle)
            for s in (1, -1):
                arm_out(s, n(side_vec(s) * 0.92, U * 0.18, F * 0.1))
        return pose
    return [(0.0, spun(0)), (0.12, spun(-90)), (0.24, spun(-180)), (0.36, spun(-270)), (0.48, spun(-360)), (0.7, lambda: None)]


def breath_stance():
    def stance(bob):
        def pose():
            lean(8 + bob)
            rotate("Head", (1, 0, 0), 6)
            for s in (1, -1):
                sfx = "r" if s > 0 else "l"
                point(f"upperarm_{sfx}", n(F * 0.75, D * 0.3, side_vec(s) * 0.15))
                point(f"lowerarm_{sfx}", n(F * 0.9, U * 0.25, -side_vec(s) * 0.38))
                point(f"hand_{sfx}", n(F, U * 0.5))
        return pose
    return [(0.0, lambda: (guard(1), guard(-1))), (0.15, stance(0)), (0.75, stance(3)), (1.35, stance(0)), (1.6, lambda: (guard(1), guard(-1)))]


def burst_out():
    def gather():
        lean(22)
        legs_squat(0.14)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(F * 0.6, D * 0.5, -side_vec(s) * 0.4))
            point(f"lowerarm_{sfx}", n(-side_vec(s) * 0.8, U * 0.4))
    def burst():
        lean(-8)
        for s in (1, -1):
            arm_out(s, n(side_vec(s) * 0.85, U * 0.4, F * 0.1))
    return [(0.0, lambda: None), (0.2, gather), (0.34, burst), (0.5, burst), (0.85, lambda: None)]


def whip_crack(s):
    """Hand cocks back past the ear, then snaps forward and down like cracking a whip."""
    sfx = "r" if s > 0 else "l"
    def ready():
        guard(s); guard(-s)
    def cock():
        twist(-22 * s); lean(-6)
        point(f"upperarm_{sfx}", n(U * 0.75, B * 0.35, side_vec(s) * 0.35))
        point(f"lowerarm_{sfx}", n(U * 0.55, B * 0.7))
        point(f"hand_{sfx}", n(B, U * 0.3))
        guard(-s)
    def snap():
        twist(26 * s); lean(10)
        arm_out(s, n(F, D * 0.18, side_vec(s) * 0.08))
        point(f"hand_{sfx}", n(F, D * 0.5))
        guard(-s)
    return [(0.0, ready), (0.07, cock), (0.15, snap), (0.26, snap), (0.5, ready)]


def overhead_slam():
    """Both arms swing up behind the head, then crash down in front with a crouch."""
    def ready():
        guard(1); guard(-1)
    def raise_up():
        lean(-14)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(U, B * 0.3, side_vec(s) * 0.15))
            point(f"lowerarm_{sfx}", n(U * 0.8, B * 0.6, -side_vec(s) * 0.15))
    def slam():
        lean(24)
        legs_squat(0.1)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(F * 0.8, D * 0.55, side_vec(s) * 0.1))
            point(f"lowerarm_{sfx}", n(F * 0.7, D * 0.7, -side_vec(s) * 0.1))
    return [(0.0, ready), (0.18, raise_up), (0.3, slam), (0.48, slam), (0.85, ready)]


MOVES = {
    "palm_strike_r": palm_strike(1),
    "palm_strike_l": palm_strike(-1),
    "double_push": double_push(),
    "whip_sweep_r": whip_sweep(1),
    "whip_sweep_l": whip_sweep(-1),
    "earth_raise": earth_raise(),
    "earth_stomp": earth_stomp(),
    "spin_sweep": spin_sweep(),
    "breath_stance": breath_stance(),
    "burst_out": burst_out(),
    "whip_crack_r": whip_crack(1),
    "overhead_slam": overhead_slam(),
}
PEAKS = {"palm_strike_r": 0.12, "palm_strike_l": 0.12, "double_push": 0.15, "whip_sweep_r": 0.28, "whip_sweep_l": 0.28,
         "earth_raise": 0.4, "earth_stomp": 0.35, "spin_sweep": 0.18, "breath_stance": 0.6, "burst_out": 0.4,
         "whip_crack_r": 0.15, "overhead_slam": 0.3}


def build(name, keys):
    action = bpy.data.actions.new(name)
    ARM.animation_data.action = action
    for time, pose in keys:
        reset_pose()
        pose()
        frame = round(time * FPS)
        for pb in ARM.pose.bones:
            pb.keyframe_insert("rotation_quaternion", frame=frame)
            pb.keyframe_insert("location", frame=frame)
    action.use_fake_user = True
    return action


built = [build(name, keys) for name, keys in MOVES.items()]


# ------------------------------------------------------------------ previews

if PREVIEW_DIR:
    os.makedirs(PREVIEW_DIR, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.show_shadows = True
    scene.render.resolution_x, scene.render.resolution_y = 420, 520
    scene.world = bpy.data.worlds.new("w")
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.data.lens = 45
    angle = 0.9
    cam.location = Vector((-math.sin(angle) * 4.0, -math.cos(angle) * 4.0, 1.4))
    cam.rotation_euler = (Vector((0, 0, 0.95)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    for action in built:
        ARM.animation_data.action = action
        scene.frame_set(round(PEAKS[action.name] * FPS))
        scene.render.filepath = os.path.join(PREVIEW_DIR, f"anim_{action.name}.png")
        bpy.ops.render.render(write_still=True)


# ------------------------------------------------------------------ export only the new moves

for action in SOURCE_ACTIONS:
    bpy.data.actions.remove(action)
ARM.animation_data.action = None
for o in list(bpy.context.scene.objects):
    if o.type == "MESH":
        bpy.data.objects.remove(o, do_unlink=True)
bpy.ops.object.select_all(action="DESELECT")
ARM.select_set(True)
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_animations=True,
                          export_animation_mode="ACTIONS", export_force_sampling=True)
print("EXPORTED", OUT, [a.name for a in built])
