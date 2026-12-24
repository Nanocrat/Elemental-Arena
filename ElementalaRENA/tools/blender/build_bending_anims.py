"""Keyframes original bending moves on the Universal Animation Library skeleton and exports them.

Poses are written as directions in armature space (the character faces -Y, +Z is up, its right is -X):
"point the right upper arm forward", "lean the chest forward 15 degrees", "lift the right knee".
Each pose starts from the first frame of Idle_Loop, so unlisted bones stay natural.

The keys are baked to every frame (see `build`): joints follow the poses through springs, the arms a
little behind the body, so strikes follow through and settle instead of freezing; standing clips keep
their feet planted with leg IK and pick a foot up when it has to move.

Run (from the project folder):
  blender -b --factory-startup --python tools/blender/build_bending_anims.py -- <UAL1_Standard.glb> <out.glb> [preview_dir]
"""

import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

ARGS = sys.argv[sys.argv.index("--") + 1:]
SOURCE, OUT = ARGS[0], ARGS[1]
PREVIEW_DIR = ARGS[2] if len(ARGS) > 2 else None
ONLY = os.environ.get("BEND_ONLY", "").split()   # quick tries of a few clips; the game needs them all
FPS = 60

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
for _name, _basis in BASE.items():
    ARM.pose.bones[_name].matrix_basis = _basis
bpy.context.view_layer.update()
REST_JOINT = {pb.name: pb.head.copy() for pb in ARM.pose.bones}
REST_FOOT = {sfx: ARM.pose.bones[f"foot_{sfx}"].matrix.to_quaternion() for sfx in "lr"}
SOLE = min(REST_JOINT["ball_l"].z, REST_JOINT["ball_r"].z)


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


SPIN = []


def rotate(bone, axis, degrees):
    """Rotates `bone` about an armature-space axis through its head (lean, twist, spin). Spinning the
    pelvis turns the finished pose, whenever it is called: `point` aims limbs in armature space, so a
    limb posed after the spin would stay behind while the torso turns."""
    if bone == "pelvis":
        SPIN.append((axis, degrees))
        return
    turn_bone(bone, axis, degrees)


def turn_bone(bone, axis, degrees):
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


def place_foot(sfx, ankle, knee_hint=None):
    """Two-bone leg IK: puts the ankle at `ankle` (armature space), the knee bending toward knee_hint."""
    bones = ARM.pose.bones
    hip = bones[f"thigh_{sfx}"].head.copy()
    upper = (REST_JOINT[f"calf_{sfx}"] - REST_JOINT[f"thigh_{sfx}"]).length
    lower = (REST_JOINT[f"foot_{sfx}"] - REST_JOINT[f"calf_{sfx}"]).length
    reach = ankle - hip
    span = min(reach.length, (upper + lower) * 0.999)
    direction = reach.normalized()
    hint = (knee_hint - hip) if knee_hint else F
    bend = hint - direction * hint.dot(direction)
    bend = bend.normalized() if bend.length > 1e-4 else F
    along = (upper * upper - lower * lower + span * span) / (2.0 * span)
    knee = hip + direction * along + bend * math.sqrt(max(upper * upper - along * along, 0.0))
    point(f"thigh_{sfx}", knee - hip)
    point(f"calf_{sfx}", hip + direction * span - bones[f"calf_{sfx}"].head)


def set_world_rotation(bone, rotation):
    pb = ARM.pose.bones[bone]
    pb.matrix = Matrix.Translation(pb.matrix.translation) @ rotation.to_matrix().to_4x4()
    bpy.context.view_layer.update()


def feet(ahead=0.0, apart=0.0, lead=-1):
    """Plants both feet flat: the lead foot `ahead` in front, the other behind, `apart` wider."""
    for s in (1, -1):
        sfx = "r" if s > 0 else "l"
        step = ahead * (0.55 if s == lead else -0.45)
        place_foot(sfx, REST_JOINT[f"foot_{sfx}"] + F * step + side_vec(s) * apart)
        set_world_rotation(f"foot_{sfx}", REST_FOOT[sfx])


def lunge(depth=0.06, ahead=0.3, weight=0.0, lead=-1):
    """A striking stance: hips `depth` lower and `weight` forward over staggered feet (left foot leads,
    as in every combo, so chained hits keep their feet)."""
    shift("pelvis", F * weight + D * depth)
    feet(ahead, 0.03, lead)


def legs_squat(depth):
    shift("pelvis", D * depth)
    feet(0.0, depth * 0.35)


# ------------------------------------------------------------------ moves (time in seconds -> pose function)

def drive(depth, ahead, weight, turn=0.0, heel=0.0):
    """A strike from the ground up (clips in PIVOT): hips `depth` lower, `weight` forward over a long stance and
    turned `turn` degrees (+ brings the right side forward), the back heel lifted `heel` degrees. Left foot leads."""
    turn_bone("pelvis", (0, 0, 1), turn)
    shift("pelvis", F * weight + D * depth)
    for sfx, side, step in (("l", -1, 0.55), ("r", 1, -0.45)):
        lifted = heel if sfx == "r" else 0.0
        pitch = Quaternion((0, 0, 1), math.radians(turn * 0.4 if sfx == "r" else 0.0)) @ Quaternion((1, 0, 0), math.radians(lifted))
        ball = REST_JOINT[f"ball_{sfx}"] + F * ahead * step + side_vec(side) * 0.035
        ankle = ball + pitch @ (REST_JOINT[f"foot_{sfx}"] - REST_JOINT[f"ball_{sfx}"])
        place_foot(sfx, ankle, ankle + F * 0.8 + U * 0.5 + side_vec(side) * 0.16)
        set_world_rotation(f"foot_{sfx}", pitch @ REST_FOOT[sfx])


def fist_at_hip(s):
    sfx = "r" if s > 0 else "l"
    point(f"upperarm_{sfx}", n(D * 0.62, B * 0.7, side_vec(s) * 0.34))
    point(f"lowerarm_{sfx}", n(F * 0.95, D * 0.12, side_vec(s) * 0.05))


def balance(s):
    """The free arm opens out and back, wrist high: it answers the striking one."""
    sfx = "r" if s > 0 else "l"
    point(f"upperarm_{sfx}", n(side_vec(s) * 0.8, B * 0.4, D * 0.35))
    point(f"lowerarm_{sfx}", n(side_vec(s) * 0.65, B * 0.1, U * 0.6))
    point(f"hand_{sfx}", n(side_vec(s) * 0.8, D * 0.3))


def stand_ready():
    drive(0.05, 0.32, 0.0)
    guard(1); guard(-1)


def palm_strike(s):
    def strike():
        drive(0.1, 0.5, 0.1, 20 * s, 24 if s > 0 else 8)
        twist(20 * s); lean(8)
        arm_out(s, n(F, side_vec(s) * 0.05, D * 0.04))
        fist_at_hip(-s)
    return [(0.0, stand_ready), (0.1, strike), (0.2, strike), (0.62, stand_ready)]


def sword_hurl():
    """Steel hurls his greatsword: the whole body winds back round it, then legs, hips and arm let it go in turn."""
    def wind():
        drive(0.13, 0.5, -0.09, -28, 0)
        twist(-30); lean(-3)
        point("upperarm_r", n(B * 0.75, side_vec(1) * 0.6, U * 0.1))
        point("lowerarm_r", n(B * 0.55, side_vec(1) * 0.35, U * 0.6))
        point("upperarm_l", n(F * 0.95, U * 0.05, side_vec(-1) * 0.2))
        point("lowerarm_l", n(F, U * 0.1))
        rotate("Head", (0, 0, 1), 34)
    def hurl():
        drive(0.13, 0.66, 0.13, 26, 34)
        twist(30); lean(15)
        arm_out(1, n(F, U * 0.06))
        fist_at_hip(-1)
        rotate("Head", (0, 0, 1), -30)
    def follow():
        drive(0.19, 0.68, 0.17, 32, 40)
        twist(34); lean(25)
        point("upperarm_r", n(F * 0.8, D * 0.6, side_vec(-1) * 0.12))
        point("lowerarm_r", n(F * 0.6, D * 0.75, side_vec(-1) * 0.3))
        fist_at_hip(-1)
        rotate("Head", (0, 0, 1), -34)
    return [(0.0, stand_ready), (0.16, wind), (0.3, hurl), (0.46, follow), (0.95, stand_ready)]


def earth_fist(s):
    """Earth's punch: sinks into a deep stance with the fist at the hip, then hips, shoulders and fist go
    through together and stay there, heavy."""
    def chamber():
        drive(0.13, 0.5, -0.07, -20 * s)
        twist(-20 * s); lean(4)
        fist_at_hip(s)
        point(f"upperarm_{'r' if s < 0 else 'l'}", n(F * 0.85, D * 0.45, side_vec(-s) * 0.2))
        point(f"lowerarm_{'r' if s < 0 else 'l'}", n(F * 0.7, U * 0.5, side_vec(s) * 0.15))
    def through(depth, weight, more):
        def pose():
            drive(depth, 0.72, weight, (22 + more) * s, 14 if s > 0 else 0)
            twist((22 + more) * s); lean(9)
            arm_out(s, n(F, side_vec(s) * 0.04, D * 0.05))
            point(f"hand_{'r' if s > 0 else 'l'}", n(F, D * 0.04))
            fist_at_hip(-s)
        return pose
    return [(0.0, stand_ready), (0.08, chamber), (0.16, through(0.18, 0.1, 0)), (0.3, through(0.2, 0.13, 4)), (0.78, stand_ready)]


def bolt_jab(s):
    """Lightning's strike: a flick off the back foot, out and straight back."""
    def coil():
        drive(0.07, 0.46, 0.02, -6 * s, 18)
        twist(-10 * s); lean(4)
        guard(1); guard(-1)
    def snap():
        drive(0.07, 0.52, 0.1, 18 * s, 32 if s > 0 else 20)
        twist(24 * s); lean(9)
        arm_out(s, n(F, side_vec(s) * 0.02, U * 0.03))
        point(f"hand_{'r' if s > 0 else 'l'}", F)
        guard(-s)
    def ready():
        drive(0.06, 0.46, 0.03, 0.0, 14)
        guard(1); guard(-1)
    return [(0.0, ready), (0.05, coil), (0.1, snap), (0.16, snap), (0.4, ready)]


def double_push():
    def gather():
        lunge(0.04, 0.2, -0.04)
        lean(-5)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(D * 0.6, B * 0.45, side_vec(s) * 0.35))
            point(f"lowerarm_{sfx}", n(F * 0.7, U * 0.55, -side_vec(s) * 0.2))
    def push():
        lunge(0.09, 0.4, 0.09)
        lean(14)
        for s in (1, -1):
            arm_out(s, n(F, side_vec(s) * 0.12, U * 0.05))
    return [(0.0, gather), (0.13, push), (0.26, push), (0.62, lambda: (lunge(0.03, 0.22), guard(1), guard(-1)))]


def whip_sweep(s):
    """The whole trunk winds up away from the sweep and carries the arm round; the other arm opens the other way."""
    sfx = "r" if s > 0 else "l"
    def windup():
        drive(0.08, 0.36, -0.08, -22 * s)
        twist(-26 * s); lean(3)
        # Only the forearm crosses: with the elbow across too, the arm cut through the chest.
        point(f"upperarm_{sfx}", n(F * 0.9, D * 0.4, side_vec(s) * 0.15))
        point(f"lowerarm_{sfx}", n(-side_vec(s) * 0.75, F * 0.65))
        point(f"hand_{sfx}", n(-side_vec(s) * 0.75, F * 0.65, U * 0.35))
        guard(-s)
    def mid():
        drive(0.13, 0.46, 0.03, 4 * s, 10 if s > 0 else 0)
        lean(8)
        arm_out(s, n(F, D * 0.05))
        guard(-s)
    def follow(more):
        def pose():
            drive(0.1, 0.5, 0.09, (22 + more) * s, 22 if s > 0 else 6)
            twist((26 + more) * s); lean(5)
            arm_out(s, n(side_vec(s) * 0.9, F * 0.25, U * (0.05 + more * 0.02)))
            balance(-s)
        return pose
    return [(0.0, windup), (0.14, mid), (0.26, follow(0)), (0.36, follow(5)), (0.68, stand_ready)]


def earth_raise():
    def low():
        lunge(0.13, 0.2, 0.0)
        lean(16)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(D * 0.8, F * 0.4, side_vec(s) * 0.2))
            point(f"lowerarm_{sfx}", n(F * 0.6, D * 0.6))
    def high():
        lunge(0.02, 0.24, 0.02)
        lean(-10)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(F * 0.6, U * 0.7, side_vec(s) * 0.22))
            point(f"lowerarm_{sfx}", n(F * 0.3, U * 0.95))
    return [(0.0, low), (0.3, high), (0.55, high), (0.85, lambda: (lunge(0.03, 0.2), guard(1), guard(-1)))]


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
    def spun(angle, tuck=True):
        def pose():
            rotate("pelvis", (0, 0, 1), angle)
            for s in (1, -1):
                arm_out(s, n(side_vec(s) * 0.92, U * 0.18, F * 0.1))
            if tuck:
                # Pirouette: up on the left foot, the right knee drawn in.
                point("thigh_r", n(D * 0.75, F * 0.6, side_vec(1) * 0.25).normalized())
                point("calf_r", n(D * 0.8, B * 0.6))
        return pose
    return [(0.0, spun(0, False)), (0.12, spun(-90)), (0.24, spun(-180)), (0.36, spun(-270)), (0.48, spun(-360, False)), (0.7, lambda: None)]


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
    def cock():
        drive(0.05, 0.34, -0.09, -16 * s)
        twist(-20 * s); lean(-7)
        point(f"upperarm_{sfx}", n(U * 0.75, B * 0.35, side_vec(s) * 0.35))
        point(f"lowerarm_{sfx}", n(U * 0.55, B * 0.7))
        point(f"hand_{sfx}", n(B, U * 0.3))
        point(f"upperarm_{'l' if s > 0 else 'r'}", n(F * 0.85, D * 0.4, side_vec(-s) * 0.2))
        point(f"lowerarm_{'l' if s > 0 else 'r'}", n(F * 0.8, U * 0.35))
    def snap(more):
        def pose():
            drive(0.12, 0.54, 0.11, (18 + more) * s, 26 if s > 0 else 8)
            twist((20 + more) * s); lean(12 + more)
            arm_out(s, n(F, D * (0.14 + more * 0.03), side_vec(s) * 0.08))
            point(f"hand_{sfx}", n(F, D * 0.5))
            balance(-s)
        return pose
    return [(0.0, stand_ready), (0.07, cock), (0.15, snap(0)), (0.27, snap(5)), (0.66, stand_ready)]


def overhead_slam():
    """Both arms swing up behind the head and he rises with them, then everything crashes down in front."""
    def raise_up():
        drive(0.0, 0.3, -0.06, 0.0, 12)
        lean(-16)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(U, B * 0.3, side_vec(s) * 0.15))
            point(f"lowerarm_{sfx}", n(U * 0.8, B * 0.6, -side_vec(s) * 0.15))
    def slam(more):
        def pose():
            drive(0.2 + more * 0.03, 0.62, 0.1, 0.0, 26)
            lean(26 + more * 4)
            for s in (1, -1):
                sfx = "r" if s > 0 else "l"
                point(f"upperarm_{sfx}", n(F * 0.8, D * (0.55 + more * 0.15), side_vec(s) * 0.1))
                point(f"lowerarm_{sfx}", n(F * 0.7, D * 0.7, -side_vec(s) * 0.1))
        return pose
    return [(0.0, stand_ready), (0.18, raise_up), (0.3, slam(0)), (0.46, slam(1)), (0.95, stand_ready)]


def flame_flip():
    """Fire's double jump: frog-leg split, both arms blasting flame down, a full front flip."""
    def tuck(flip):
        def pose():
            rotate("pelvis", (1, 0, 0), flip)
            for s in (1, -1):
                sfx = "r" if s > 0 else "l"
                point(f"thigh_{sfx}", n(F * 0.9, U * 0.4, side_vec(s) * 0.25))
                point(f"calf_{sfx}", n(D, B * 0.4))
                point(f"upperarm_{sfx}", n(D * 0.6, F * 0.6, side_vec(s) * 0.2))
                point(f"lowerarm_{sfx}", n(D, F * 0.3))
        return pose
    def frog(flip):
        def pose():
            rotate("pelvis", (1, 0, 0), flip)
            lean(10)
            for s in (1, -1):
                sfx = "r" if s > 0 else "l"
                # Knees out to the sides, feet kicked down and out.
                point(f"thigh_{sfx}", n(side_vec(s) * 0.85, F * 0.35, D * 0.25))
                point(f"calf_{sfx}", n(D, side_vec(s) * 0.35))
                # Arms straight down, palms to the ground: the flame boost.
                point(f"upperarm_{sfx}", n(D, side_vec(s) * 0.3, F * 0.1))
                point(f"lowerarm_{sfx}", n(D, side_vec(s) * 0.15))
                point(f"hand_{sfx}", n(D, B * 0.4))
        return pose
    return [(0.0, tuck(0)), (0.08, frog(20)), (0.18, frog(110)), (0.28, tuck(200)), (0.38, tuck(290)),
            (0.48, frog(350)), (0.62, lambda: None)]


def flame_spin():
    """Inferno Vortex: arms flung wide, low stance (the code spins the whole model)."""
    def wide(bob):
        def pose():
            lean(6 + bob)
            legs_squat(0.08 + bob * 0.01)
            twist(-12)
            for s in (1, -1):
                sfx = "r" if s > 0 else "l"
                arm_out(s, n(side_vec(s), U * (0.18 + bob * 0.02), B * 0.2))
                point(f"hand_{sfx}", n(side_vec(s), U * 0.6))
        return pose
    return [(0.0, lambda: (guard(1), guard(-1))), (0.12, wide(0)), (0.9, wide(3)), (1.8, wide(0)), (2.7, wide(3)), (3.2, wide(0))]


def ground_pull():
    """Sinkhole: crouch, claw both hands into the earth, then rip them upward."""
    def reach():
        lean(32)
        legs_squat(0.22)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(D * 0.8, F * 0.55, side_vec(s) * 0.15))
            point(f"lowerarm_{sfx}", n(D, F * 0.25))
            point(f"hand_{sfx}", n(D, F * 0.3))
    def twist_in():
        reach()
        twist(14)
    def rip():
        lean(-10)
        legs_squat(0.06)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(F * 0.55, U * 0.75, side_vec(s) * 0.2))
            point(f"lowerarm_{sfx}", n(U, F * 0.2))
    return [(0.0, lambda: (guard(1), guard(-1))), (0.16, reach), (0.3, twist_in), (0.42, rip), (0.58, rip),
            (0.9, lambda: (guard(1), guard(-1)))]


def side_tilt(degrees):
    """Leans the upper body sideways (positive = toward the character's right)."""
    for bone, share in (("spine_01", 0.3), ("spine_02", 0.35), ("spine_03", 0.35)):
        rotate(bone, (0, 1, 0), -degrees * share)


def launch_tumble():
    """Sent flying: a backward tumble with flailing arms and kicking legs (loops)."""
    def flail(angle, phase):
        def pose():
            rotate("pelvis", (1, 0, 0), -angle)
            lean(-14)
            rotate("Head", (1, 0, 0), -18)
            for s in (1, -1):
                sfx = "r" if s > 0 else "l"
                swing = phase * s
                point(f"upperarm_{sfx}", n(side_vec(s) * 0.7, U * 0.55, F * (0.35 * swing)))
                point(f"lowerarm_{sfx}", n(side_vec(s) * 0.4, U * 0.7, B * (0.3 * swing)))
                if swing > 0:
                    point(f"thigh_{sfx}", n(F * 0.75, D * 0.5, side_vec(s) * 0.2))
                    point(f"calf_{sfx}", n(D, B * 0.55))
                else:
                    point(f"thigh_{sfx}", n(D, B * 0.45, side_vec(s) * 0.25))
                    point(f"calf_{sfx}", n(D * 0.6, B * 0.8))
        return pose
    return [(0.0, flail(0, 1)), (0.2, flail(90, -1)), (0.4, flail(180, 1)), (0.6, flail(270, -1)), (0.8, flail(360, 1))]


def air_recover():
    """Flip upright out of a launch: tuck, a quick forward roll in the air, open into a ready stance."""
    def tuck(angle):
        def pose():
            rotate("pelvis", (1, 0, 0), angle)
            lean(25)
            for s in (1, -1):
                sfx = "r" if s > 0 else "l"
                point(f"thigh_{sfx}", n(F * 0.9, U * 0.35, side_vec(s) * 0.15))
                point(f"calf_{sfx}", n(D, B * 0.6))
                point(f"upperarm_{sfx}", n(F * 0.7, D * 0.4, -side_vec(s) * 0.2))
                point(f"lowerarm_{sfx}", n(-side_vec(s) * 0.7, U * 0.5))
        return pose
    def ready():
        legs_squat(0.12)
        lean(8)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"thigh_{sfx}", n(D, F * 0.25, side_vec(s) * 0.2))
            arm_out(s, n(side_vec(s) * 0.8, F * 0.4, D * 0.1), 0.2)
    return [(0.0, tuck(0)), (0.13, tuck(120)), (0.26, tuck(240)), (0.38, tuck(360)), (0.5, ready), (0.7, lambda: (guard(1), guard(-1)))]


def wall_splat():
    """Slammed into a wall: flattened against it, head snapping back, then slumping off it."""
    def splat():
        lean(-20)
        rotate("Head", (1, 0, 0), -28)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(side_vec(s) * 0.9, B * 0.35, U * 0.35))
            point(f"lowerarm_{sfx}", n(side_vec(s) * 0.6, U * 0.75, B * 0.2))
            point(f"thigh_{sfx}", n(D, side_vec(s) * 0.25, B * 0.15))
    def slump():
        lean(18)
        legs_squat(0.28)
        rotate("Head", (1, 0, 0), 22)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(D, side_vec(s) * 0.35, F * 0.15))
            point(f"lowerarm_{sfx}", n(D, F * 0.25))
    def shake():
        slump()
        rotate("Head", (0, 0, 1), 14)
    return [(0.0, splat), (0.12, splat), (0.45, slump), (0.65, shake), (0.8, slump), (1.05, lambda: (guard(1), guard(-1)))]


def skid_turn():
    """Reversing at speed: lean back, lead foot planted ahead, arms out, twisting toward the new way."""
    def plant(turn):
        def pose():
            lean(-34)
            twist(turn)
            legs_squat(0.2)
            point("thigh_r", n(F * 0.9, D * 0.55))
            point("calf_r", n(D * 0.8, F * 0.55))
            point("foot_r", n(F, U * 0.7))
            point("thigh_l", n(D * 0.8, B * 0.45))
            point("calf_l", n(D * 0.5, B * 0.85))
            for s in (1, -1):
                sfx = "r" if s > 0 else "l"
                point(f"upperarm_{sfx}", n(side_vec(s) * 0.85, U * 0.35, F * (0.35 if s > 0 else -0.25)))
                point(f"lowerarm_{sfx}", n(side_vec(s) * 0.7, U * 0.55))
        return pose
    return [(0.0, lambda: None), (0.06, plant(0)), (0.18, plant(-18)), (0.28, plant(-40)), (0.4, lambda: None)]


def run_stop():
    """Pulling up out of a run: the left foot (the one that leads his guard) brakes ahead with the weight held
    back, the chest carries on over it, then he straightens up over his feet."""
    def brake():
        lunge(0.1, 0.62, -0.1)
        lean(-12); twist(10)
        point("upperarm_r", n(F * 0.55, D * 0.65, side_vec(1) * 0.45))
        point("lowerarm_r", n(F * 0.8, U * 0.35))
        point("upperarm_l", n(B * 0.45, D * 0.7, side_vec(-1) * 0.5))
        point("lowerarm_l", n(F * 0.35, D * 0.45, side_vec(-1) * 0.35))
    def carry():
        lunge(0.16, 0.62, 0.05)
        lean(16); twist(4)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(D * 0.75, F * 0.35, side_vec(s) * 0.5))
            point(f"lowerarm_{sfx}", n(F * 0.8, D * 0.1, side_vec(s) * 0.1))
    def settle():
        lunge(0.04, 0.2)
        lean(3)
        guard(1); guard(-1)
    return [(0.0, brake), (0.14, carry), (0.38, settle), (0.46, settle)]


BACK_STANCE = 0.42    # share of the cycle a foot is planted: under half, so both feet are briefly off the ground
BACK_REACH = (-0.36, 0.48)   # the ball of the foot from under the hip: lands behind him, leaves in front (metres)


def back_run():
    """Running backwards (loops, one second; the game sets the pace): hips low, chest over the feet, quick short
    steps. The foot reaches back, lands on its ball, takes the weight flat and pushes off ahead of him."""
    ball = {sfx: REST_JOINT[f"ball_{sfx}"] for sfx in "lr"}
    to_ankle = {sfx: REST_JOINT[f"foot_{sfx}"] - ball[sfx] for sfx in "lr"}
    def smooth(u):
        return u * u * (3 - 2 * u)
    def leg(sfx, phase):
        land, leave = BACK_REACH
        if phase < BACK_STANCE:
            u = phase / BACK_STANCE
            along, height = land + (leave - land) * u, 0.0
            heel = 24.0 * (1 - smooth(min(u / 0.45, 1.0))) + 20.0 * smooth(max((u - 0.7) / 0.3, 0.0))
        else:
            u = (phase - BACK_STANCE) / (1 - BACK_STANCE)
            # Leaves and lands at the ground's own speed, so it neither drags nor stabs.
            pace = (leave - land) / BACK_STANCE * (1 - BACK_STANCE)
            along = ((2 * u**3 - 3 * u**2 + 1) * leave + (u**3 - 2 * u**2 + u) * pace
                     + (-2 * u**3 + 3 * u**2) * land + (u**3 - u**2) * pace)
            height = 0.15 * math.sin(math.pi * u) ** 1.5
            heel = 20.0 + 4.0 * u + 26.0 * math.sin(math.pi * u)
        pitch = Quaternion((1, 0, 0), math.radians(heel))
        side = side_vec(1 if sfx == "r" else -1)
        under = Vector((ball[sfx].x, REST_JOINT[f"thigh_{sfx}"].y, ball[sfx].z))
        point_down = under + F * along + U * height + side * 0.015
        place_foot(sfx, point_down + pitch @ to_ankle[sfx], point_down + F * 0.8 + U * 0.55 + side * 0.12)
        set_world_rotation(f"foot_{sfx}", pitch @ REST_FOOT[sfx])
    def pose_at(phase):
        def pose():
            swing = math.cos(2 * math.pi * (phase - 0.02))   # +1 with the left foot back
            bob = math.cos(4 * math.pi * (phase - BACK_STANCE * 0.5))   # lowest in the middle of each stance
            shift("pelvis", D * (0.1 + 0.018 * bob) + B * 0.03)
            turn_bone("pelvis", (0, 0, 1), 7.0 * swing)
            leg("l", phase % 1.0)
            leg("r", (phase + 0.5) % 1.0)
            lean(17.0 + 1.5 * bob)
            twist(-13.0 * swing)
            rotate("neck_01", (1, 0, 0), -7.0)
            rotate("Head", (1, 0, 0), -7.0)
            for s in (1, -1):
                sfx = "r" if s > 0 else "l"
                forward = 0.12 + 0.34 * swing * (1 if s < 0 else -1) * -1
                point(f"upperarm_{sfx}", n(D * 0.85, F * forward, side_vec(s) * 0.26))
                point(f"lowerarm_{sfx}", n(F * 0.85, U * (0.3 + 0.35 * forward), -side_vec(s) * 0.22))
        return pose
    return [(i / FPS, pose_at(i / FPS)) for i in range(FPS + 1)]


def turn_step(s):
    """Stepping round on the spot towards side s (loops): that foot opens out, the other one follows. The game
    turns the body meanwhile, so each foot swings ahead of the turn while lifted and drifts back while planted."""
    near, far = ("r", "l") if s > 0 else ("l", "r")
    def step(lifted, planted, ahead):
        def pose():
            shift("pelvis", D * 0.05 + side_vec(1 if planted == "r" else -1) * 0.035)
            for sfx, along, height in ((lifted, ahead, 0.1), (planted, -ahead * 0.5, 0.0)):
                side = 1 if sfx == "r" else -1
                # Turning towards s carries that side's foot back and the other one forward.
                way = B if side == s else F
                place_foot(sfx, REST_JOINT[f"foot_{sfx}"] + way * along + side_vec(side) * 0.04 + U * height)
                set_world_rotation(f"foot_{sfx}", Quaternion((0, 0, 1), math.radians(-s * along * 160)) @ REST_FOOT[sfx])
            twist(-14 * s); lean(4)
            rotate("Head", (0, 0, 1), -12 * s)
            guard(1); guard(-1)
        return pose
    return [(0.0, step(near, far, 0.04)), (0.1, step(near, far, 0.13)), (0.2, step(far, near, 0.04)),
            (0.3, step(far, near, 0.13)), (0.4, step(near, far, 0.04))]


def backstep():
    """A guarded hop backwards."""
    def push():
        lean(-10)
        legs_squat(0.2)
        point("thigh_r", n(D * 0.8, F * 0.6))
        point("calf_r", n(D, F * 0.25))
        point("thigh_l", n(D, B * 0.3))
        guard(1)
        guard(-1)
    def airborne():
        lean(-20)
        rotate("Head", (1, 0, 0), 10)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"thigh_{sfx}", n(D * 0.75, F * 0.6, side_vec(s) * 0.12))
            point(f"calf_{sfx}", n(D, B * 0.6))
            point(f"upperarm_{sfx}", n(F * 0.55, D * 0.5, side_vec(s) * 0.35))
            point(f"lowerarm_{sfx}", n(F * 0.6, U * 0.55))
    def land():
        lean(6)
        legs_squat(0.16)
        guard(1)
        guard(-1)
    return [(0.0, lambda: (guard(1), guard(-1))), (0.06, push), (0.16, airborne), (0.28, land), (0.42, lambda: (guard(1), guard(-1)))]


def sidestep(s):
    """A quick hop to side s while still facing forward, leaning into the move."""
    lead = "r" if s > 0 else "l"
    trail = "l" if s > 0 else "r"
    def push():
        side_tilt(10 * s)
        legs_squat(0.12)
        point(f"thigh_{trail}", n(D, -side_vec(s) * 0.45))
        point(f"calf_{trail}", n(D, -side_vec(s) * 0.2))
        point(f"thigh_{lead}", n(D * 0.85, side_vec(s) * 0.35, F * 0.1))
        guard(1)
        guard(-1)
    def glide():
        side_tilt(26 * s)
        legs_squat(0.08)
        point(f"thigh_{lead}", n(D * 0.7, side_vec(s) * 0.7, F * 0.1))
        point(f"calf_{lead}", n(D, side_vec(s) * 0.2))
        point(f"thigh_{trail}", n(D * 0.8, -side_vec(s) * 0.6))
        point(f"calf_{trail}", n(D, -side_vec(s) * 0.4, B * 0.2))
        arm_out(s, n(side_vec(s) * 0.7, F * 0.5, D * 0.2), 0.3)
        guard(-s)
    def land():
        side_tilt(4 * s)
        legs_squat(0.14)
        guard(1)
        guard(-1)
    return [(0.0, lambda: (guard(1), guard(-1))), (0.05, push), (0.15, glide), (0.27, land), (0.4, lambda: (guard(1), guard(-1)))]


def dash_charge():
    """Flame Dash: a low football-player charge, shoulder lowered, arms pumping."""
    def stride(sign):
        def pose():
            lean(34)
            twist(16)
            rotate("Head", (1, 0, 0), -22)
            front = "r" if sign > 0 else "l"
            back = "l" if sign > 0 else "r"
            point(f"thigh_{front}", n(F * 0.75, D * 0.6))
            point(f"calf_{front}", n(D, B * 0.45))
            point(f"thigh_{back}", n(D * 0.75, B * 0.65))
            point(f"calf_{back}", n(B * 0.8, D * 0.4))
            # Lead shoulder tucked behind a raised forearm, the other arm driving back.
            point("upperarm_r", n(D * 0.45, F * 0.65, -side_vec(1) * 0.2))
            point("lowerarm_r", n(U * 0.75, F * 0.35, -side_vec(1) * 0.3))
            point("upperarm_l", n(B * 0.7, D * 0.55) if sign > 0 else n(F * 0.5, D * 0.6))
            point("lowerarm_l", n(B * 0.4, U * 0.6) if sign > 0 else n(F * 0.4, U * 0.6))
        return pose
    def crouch():
        lean(26)
        legs_squat(0.18)
        guard(1)
        guard(-1)
    return [(0.0, crouch), (0.07, stride(1)), (0.16, stride(-1)), (0.25, stride(1)), (0.34, stride(-1)), (0.48, lambda: (guard(1), guard(-1)))]


def dash_glide():
    """Gust Dash: streamlined, body almost horizontal, arms and legs swept back."""
    def prep():
        lean(18)
        legs_squat(0.16)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(B * 0.6, D * 0.6, side_vec(s) * 0.2))
    def glide():
        lean(55)
        rotate("Head", (1, 0, 0), -35)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(B * 0.85, D * 0.35, side_vec(s) * 0.25))
            point(f"lowerarm_{sfx}", n(B, side_vec(s) * 0.15))
            point(f"hand_{sfx}", n(B, side_vec(s) * 0.3))
            point(f"thigh_{sfx}", n(D * 0.55, B * 0.75, side_vec(s) * 0.08))
            point(f"calf_{sfx}", n(B * 0.85, D * 0.35))
    return [(0.0, prep), (0.06, glide), (0.26, glide), (0.38, lambda: (guard(1), guard(-1)))]


def surf_ride():
    """Tidal Surf: a sideways surfer's stance, knees soft, arms out for balance, bobbing."""
    def stance(bob):
        def pose():
            twist(-35)
            lean(14)
            legs_squat(0.24 + bob)
            point("thigh_r", n(D * 0.7, F * 0.5))
            point("calf_r", n(D, B * 0.4))
            point("thigh_l", n(D * 0.75, B * 0.45))
            point("calf_l", n(D, B * 0.5))
            arm_out(1, n(side_vec(1), F * 0.45, U * (0.12 + bob)))
            arm_out(-1, n(side_vec(-1), B * 0.35, U * (0.12 - bob)))
            point("hand_r", n(side_vec(1), D * 0.3))
            point("hand_l", n(side_vec(-1), D * 0.3))
        return pose
    return [(0.0, lambda: None), (0.12, stance(0.0)), (0.45, stance(0.05)), (0.8, stance(0.0)), (1.15, stance(0.05)), (1.4, stance(0.0)), (1.6, lambda: None)]


def ult_gather():
    """Ultimate wind-up: crouch and draw the power in, then sweep it up overhead."""
    def draw_in():
        lean(18)
        legs_squat(0.2)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(D * 0.7, F * 0.65))
            point(f"lowerarm_{sfx}", n(-side_vec(s) * 0.75, D * 0.25, F * 0.45))
    def rise(tremble):
        def pose():
            lean(-12)
            legs_squat(0.06)
            rotate("Head", (1, 0, 0), -16)
            for s in (1, -1):
                sfx = "r" if s > 0 else "l"
                point(f"upperarm_{sfx}", n(U * 0.85, side_vec(s) * 0.45, F * 0.1))
                point(f"lowerarm_{sfx}", n(U, side_vec(s) * (0.25 + tremble)))
                point(f"hand_{sfx}", n(U, side_vec(s) * 0.4))
        return pose
    return [(0.0, lambda: (guard(1), guard(-1))), (0.25, draw_in), (0.5, rise(0.0)), (0.7, rise(0.06)), (0.9, rise(0.0))]


def air_dodge_fire():
    """Fire air dodge: leaning into the dash, both hands thrust back blasting flame, knees tucked."""
    def cock():
        lean(10)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(F * 0.5, D * 0.6, side_vec(s) * 0.3))
            point(f"lowerarm_{sfx}", n(F * 0.6, U * 0.5))
            point(f"thigh_{sfx}", n(F * 0.6, D * 0.7, side_vec(s) * 0.1))
            point(f"calf_{sfx}", n(D, B * 0.5))
    def thrust():
        lean(32)
        rotate("Head", (1, 0, 0), -18)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(B * 0.85, D * 0.35, side_vec(s) * 0.3))
            point(f"lowerarm_{sfx}", n(B, D * 0.2, side_vec(s) * 0.15))
            point(f"hand_{sfx}", n(B, U * 0.6))
            point(f"thigh_{sfx}", n(F * 0.7, D * 0.55, side_vec(s) * 0.12))
            point(f"calf_{sfx}", n(D * 0.7, B * 0.7))
    return [(0.0, cock), (0.06, thrust), (0.3, thrust), (0.46, lambda: (guard(1), guard(-1)))]


def air_dodge_spin():
    """Air air dodge: a streamlined screwdriver (the code spins the model along the dash)."""
    def stretch():
        lean(62)
        rotate("Head", (1, 0, 0), -30)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            # Arms crossed in front of the chest (one forearm outside the other), legs straight behind.
            point(f"upperarm_{sfx}", n(D * 0.9, F * 0.35, -side_vec(s) * 0.1))
            point(f"lowerarm_{sfx}", n(-side_vec(s) * 0.75, F * 0.5, D * (0.45 if s > 0 else 0.15)))
            point(f"thigh_{sfx}", n(D * 0.55, B * 0.8, -side_vec(s) * 0.05))
            point(f"calf_{sfx}", n(B * 0.85, D * 0.45))
    def prep():
        lean(20)
        legs_squat(0.1)
        guard(1)
        guard(-1)
    return [(0.0, prep), (0.05, stretch), (0.32, stretch), (0.46, lambda: (guard(1), guard(-1)))]


def air_dodge_water():
    """Water air dodge: a diving streamline on a jet of water, lead arm reaching ahead."""
    def dive():
        lean(46)
        rotate("Head", (1, 0, 0), -24)
        arm_out(1, n(F * 0.9, U * 0.15, side_vec(1) * 0.1))
        point("upperarm_l", n(B * 0.7, D * 0.6, side_vec(-1) * 0.2))
        point("lowerarm_l", n(B, D * 0.25))
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"thigh_{sfx}", n(D * 0.6, B * 0.7, side_vec(s) * 0.06))
            point(f"calf_{sfx}", n(B * 0.75, D * 0.6))
    def prep():
        lean(16)
        legs_squat(0.12)
        guard(1)
        guard(-1)
    return [(0.0, prep), (0.06, dive), (0.32, dive), (0.46, lambda: (guard(1), guard(-1)))]


def air_dodge():
    """Generic air dodge (Earth for now): a tucked, twisting leap with the guard up."""
    def tuck(turn):
        def pose():
            lean(22)
            twist(turn)
            side_tilt(10)
            for s in (1, -1):
                sfx = "r" if s > 0 else "l"
                point(f"thigh_{sfx}", n(F * 0.8, U * 0.25, side_vec(s) * 0.15))
                point(f"calf_{sfx}", n(D, B * 0.55))
            guard(1)
            guard(-1)
        return pose
    return [(0.0, lambda: (guard(1), guard(-1))), (0.08, tuck(-20)), (0.22, tuck(25)), (0.34, tuck(10)), (0.48, lambda: (guard(1), guard(-1)))]


def hit_front():
    """Struck from the front: torso and head snap back, arms flinch up, a stumble back."""
    def impact():
        lean(-24)
        rotate("Head", (1, 0, 0), -26)
        point("thigh_l", n(D, B * 0.35))
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(F * 0.4, U * 0.55, side_vec(s) * 0.35))
            point(f"lowerarm_{sfx}", n(U, B * 0.35, -side_vec(s) * 0.15))
    def settle():
        lean(-10)
        legs_squat(0.08)
        guard(1)
        guard(-1)
    return [(0.0, lambda: (guard(1), guard(-1))), (0.06, impact), (0.18, impact), (0.32, settle), (0.5, lambda: (guard(1), guard(-1)))]


def hit_back():
    """Struck from behind: chest driven forward, head whips back, arms flung behind."""
    def impact():
        lean(26)
        rotate("Head", (1, 0, 0), -22)
        point("thigh_r", n(D, F * 0.35))
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(B * 0.6, D * 0.45, side_vec(s) * 0.5))
            point(f"lowerarm_{sfx}", n(B * 0.5, D * 0.4, side_vec(s) * 0.4))
    def settle():
        lean(10)
        legs_squat(0.08)
        guard(1)
        guard(-1)
    return [(0.0, lambda: (guard(1), guard(-1))), (0.06, impact), (0.18, impact), (0.32, settle), (0.5, lambda: (guard(1), guard(-1)))]


def hit_side(s):
    """Struck from side s (+1 right, -1 left): knocked sideways away from it, near arm flinching up."""
    near = "r" if s > 0 else "l"
    far = "l" if s > 0 else "r"
    def impact():
        side_tilt(-20 * s)
        twist(-22 * s)
        rotate("Head", (0, 1, 0), 18 * s)
        point(f"upperarm_{near}", n(side_vec(s) * 0.35, U * 0.6, F * 0.35))
        point(f"lowerarm_{near}", n(U, -side_vec(s) * 0.45))
        arm_out(-s, n(side_vec(-s) * 0.8, D * 0.35), 0.2)
        point(f"thigh_{far}", n(D, side_vec(-s) * 0.4))
    def settle():
        side_tilt(-8 * s)
        legs_squat(0.08)
        guard(1)
        guard(-1)
    return [(0.0, lambda: (guard(1), guard(-1))), (0.06, impact), (0.18, impact), (0.32, settle), (0.5, lambda: (guard(1), guard(-1)))]


def shove_slide():
    """Heavy shove: crouched, leaning into the push, heels digging in, one arm up (loops)."""
    def brace(shake):
        def pose():
            lean(20 + shake)
            legs_squat(0.24)
            for s in (1, -1):
                sfx = "r" if s > 0 else "l"
                point(f"thigh_{sfx}", n(D * 0.7, F * 0.55, side_vec(s) * 0.22))
                point(f"calf_{sfx}", n(D, F * 0.35))
                point(f"foot_{sfx}", n(F, U * 0.6))
            arm_out(1, n(F * 0.75, U * (0.25 + shake * 0.01), side_vec(1) * 0.15), 0.45)
            arm_out(-1, n(B * 0.45, side_vec(-1) * 0.75, U * 0.1), 0.2)
        return pose
    return [(0.0, brace(0)), (0.15, brace(3)), (0.3, brace(0)), (0.45, brace(3)), (0.6, brace(0))]


def air_dodge_earth():
    """Earth air dodge: kick off a stone slab behind (back leg drives out), fists up ahead."""
    def tuck():
        lean(16)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"thigh_{sfx}", n(F * 0.75, D * 0.5, side_vec(s) * 0.12))
            point(f"calf_{sfx}", n(D, B * 0.55))
        guard(1)
        guard(-1)
    def kick():
        lean(28)
        point("thigh_r", n(B * 0.7, D * 0.65))
        point("calf_r", n(B * 0.85, D * 0.4))
        point("foot_r", n(B, D * 0.6))
        point("thigh_l", n(F * 0.8, U * 0.2))
        point("calf_l", n(D, B * 0.5))
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(F * 0.7, D * 0.3, side_vec(s) * 0.15))
            point(f"lowerarm_{sfx}", n(F, U * 0.35, -side_vec(s) * 0.1))
    return [(0.0, tuck), (0.06, kick), (0.22, kick), (0.34, tuck), (0.48, lambda: (guard(1), guard(-1)))]


def orb_charge():
    """Blazing Orb (upper body, held): hands cupped around a growing ball of fire, drawing it back."""
    def cup(pull):
        def pose():
            lean(-4)
            twist(10 + pull)
            for s in (1, -1):
                sfx = "r" if s > 0 else "l"
                point(f"upperarm_{sfx}", n(F * 0.35, D * 0.6, side_vec(s) * 0.5))
                point(f"lowerarm_{sfx}", n(F * 0.45, -side_vec(s) * 0.8, U * 0.2))
                point(f"hand_{sfx}", n(-side_vec(s), F * 0.3))
        return pose
    return [(0.0, lambda: (guard(1), guard(-1))), (0.15, cup(0)), (1.1, cup(18)), (2.3, cup(18))]


def guard_water():
    """Tide Guard (upper body, held): both arms pushed forward, palms out, holding the water up."""
    def hold(sway):
        def pose():
            lean(6)
            for s in (1, -1):
                sfx = "r" if s > 0 else "l"
                arm_out(s, n(F, side_vec(s) * 0.28, U * (0.12 + sway)), 0.15)
                point(f"hand_{sfx}", n(F * 0.3, U))
        return pose
    return [(0.0, lambda: (guard(1), guard(-1))), (0.12, hold(0.0)), (1.2, hold(0.05)), (2.6, hold(0.0))]


def guard_earth():
    """Boulder Shield (upper body, held): hugging a boulder up in front of the chest."""
    def hold(heave):
        def pose():
            lean(8)
            for s in (1, -1):
                sfx = "r" if s > 0 else "l"
                point(f"upperarm_{sfx}", n(F * 0.6, D * (0.55 - heave), side_vec(s) * 0.4))
                point(f"lowerarm_{sfx}", n(F * 0.7, U * (0.35 + heave), -side_vec(s) * 0.4))
                point(f"hand_{sfx}", n(-side_vec(s), F * 0.4))
        return pose
    def lift():
        lean(24)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(D * 0.8, F * 0.45, side_vec(s) * 0.3))
            point(f"lowerarm_{sfx}", n(D, F * 0.4))
    return [(0.0, lambda: (guard(1), guard(-1))), (0.1, lift), (0.25, hold(0.0)), (1.5, hold(0.05)), (3.1, hold(0.0))]


def vacuum_cast():
    """Vacuum: thrust an open palm out, then clench and yank it back."""
    def reach():
        lunge(0.07, 0.34, 0.06)
        twist(20)
        arm_out(1, n(F, U * 0.12), 0.0)
        point("hand_r", n(F * 0.2, U))
        guard(-1)
    def yank():
        lunge(0.09, 0.3, -0.07)
        twist(-10)
        lean(-6)
        point("upperarm_r", n(B * 0.25, D * 0.6, side_vec(1) * 0.45))
        point("lowerarm_r", n(F * 0.5, U * 0.65))
        guard(-1)
    return [(0.0, lambda: (guard(1), guard(-1))), (0.12, reach), (0.24, reach), (0.36, yank), (0.75, lambda: (lunge(0.03, 0.2), guard(1), guard(-1)))]


def thunder_clap():
    """Thunderclap: arms sweep up, hands clap overhead, then drive down into a crouch."""
    def raise_up():
        lean(-10)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(U * 0.8, side_vec(s) * 0.55))
            point(f"lowerarm_{sfx}", n(U, side_vec(s) * 0.2))
    def clap():
        lean(-6)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(U, side_vec(s) * 0.15, F * 0.15))
            point(f"lowerarm_{sfx}", n(U * 0.6, -side_vec(s) * 0.6))
    def slam():
        lean(28)
        legs_squat(0.24)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(F * 0.5, D * 0.8, side_vec(s) * 0.12))
            point(f"lowerarm_{sfx}", n(D, F * 0.3, -side_vec(s) * 0.1))
    return [(0.0, lambda: (guard(1), guard(-1))), (0.1, raise_up), (0.18, clap), (0.3, slam), (0.48, slam), (0.78, lambda: (guard(1), guard(-1)))]


def rail_charge():
    """Rail Shot (upper body, held): fist drawn back crackling, the other arm aiming ahead."""
    def draw(tense):
        def pose():
            twist(-26 - tense)
            point("upperarm_r", n(B * 0.5, D * 0.6, side_vec(1) * 0.35))
            point("lowerarm_r", n(F * 0.35, U * 0.65))
            arm_out(-1, n(F, U * 0.1, side_vec(-1) * 0.05), 0.0)
            point("hand_l", n(F, U * 0.15))
        return pose
    return [(0.0, lambda: (guard(1), guard(-1))), (0.15, draw(0)), (0.9, draw(8)), (1.9, draw(8))]


def bolt_throw():
    """Chain Lightning: arm cocked high behind, then snapped forward, two fingers pointing."""
    def cock():
        drive(0.08, 0.48, -0.03, -10, 10)
        twist(-18); lean(-3)
        point("upperarm_r", n(U * 0.6, B * 0.5, side_vec(1) * 0.3))
        point("lowerarm_r", n(U, B * 0.4))
        point("upperarm_l", n(F * 0.9, D * 0.2, side_vec(-1) * 0.2))
        point("lowerarm_l", n(F, U * 0.15))
    def snap(more):
        def pose():
            drive(0.11, 0.56, 0.1, 18 + more, 30)
            twist(24 + more); lean(13)
            arm_out(1, n(F, D * 0.05), 0.0)
            point("hand_r", n(F, D * 0.1))
            fist_at_hip(-1)
        return pose
    return [(0.0, stand_ready), (0.08, cock), (0.16, snap(0)), (0.3, snap(4)), (0.7, stand_ready)]


def blink_land():
    """Blink arrival: dropped into a low crouch, one hand on the ground, the other arm back."""
    def crouch():
        lean(30)
        legs_squat(0.32)
        point("thigh_r", n(F * 0.7, D * 0.6))
        point("calf_r", n(D, B * 0.1))
        point("thigh_l", n(D, B * 0.45))
        point("calf_l", n(B * 0.8, D * 0.35))
        point("upperarm_r", n(D, F * 0.35, side_vec(1) * 0.2))
        point("lowerarm_r", n(D, F * 0.2))
        point("upperarm_l", n(B * 0.7, side_vec(-1) * 0.5, U * 0.2))
        point("lowerarm_l", n(B, side_vec(-1) * 0.3))
    return [(0.0, crouch), (0.22, crouch), (0.46, lambda: (guard(1), guard(-1)))]


def power_up():
    """Overcharge: a tensed crouch, then a roaring double flex with the head thrown back."""
    def tense():
        lean(16)
        legs_squat(0.2)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(D * 0.8, side_vec(s) * 0.4))
            point(f"lowerarm_{sfx}", n(D * 0.6, F * 0.4, -side_vec(s) * 0.2))
    def flex():
        lean(-14)
        legs_squat(0.08)
        rotate("Head", (1, 0, 0), -24)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(side_vec(s) * 0.9, U * 0.25))
            point(f"lowerarm_{sfx}", n(U, side_vec(s) * 0.2))
    return [(0.0, lambda: (guard(1), guard(-1))), (0.18, tense), (0.32, flex), (0.62, flex), (0.85, lambda: (guard(1), guard(-1)))]


def storm_dive():
    """Storm Step: tuck rising, hang with arms flung wide, then a diving kick and a crouched landing."""
    def tuck():
        lean(10)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"thigh_{sfx}", n(F * 0.8, U * 0.2, side_vec(s) * 0.15))
            point(f"calf_{sfx}", n(D, B * 0.6))
            point(f"upperarm_{sfx}", n(U * 0.7, side_vec(s) * 0.5))
            point(f"lowerarm_{sfx}", n(U, side_vec(s) * 0.2))
    def hang():
        lean(-6)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            arm_out(s, n(side_vec(s), U * 0.25), 0.1)
            point(f"thigh_{sfx}", n(D, F * 0.25, side_vec(s) * 0.15))
            point(f"calf_{sfx}", n(D, B * 0.3))
    def kick():
        lean(22)
        point("thigh_r", n(F * 0.55, D * 0.85))
        point("calf_r", n(F * 0.3, D))
        point("foot_r", n(F, D * 0.4))
        point("thigh_l", n(F * 0.75, U * 0.1))
        point("calf_l", n(D, B * 0.7))
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(B * 0.7, U * 0.3, side_vec(s) * 0.35))
            point(f"lowerarm_{sfx}", n(B, side_vec(s) * 0.2))
    def land():
        lean(18)
        legs_squat(0.24)
        guard(1)
        guard(-1)
    return [(0.0, tuck), (0.3, tuck), (0.45, hang), (0.78, hang), (0.9, kick), (1.15, kick), (1.3, land), (1.55, lambda: (guard(1), guard(-1)))]


def counter_stance():
    """Counter Surge: forearms crossed in an X before the face, knees bent, braced to snap back."""
    def brace(tense):
        def pose():
            lean(6 + tense)
            legs_squat(0.16)
            for s in (1, -1):
                sfx = "r" if s > 0 else "l"
                point(f"upperarm_{sfx}", n(F * 0.65, D * 0.35, side_vec(s) * 0.35))
                point(f"lowerarm_{sfx}", n(U * 0.8, -side_vec(s) * 0.55, F * 0.15))
                point(f"hand_{sfx}", n(U, -side_vec(s) * 0.3))
        return pose
    return [(0.0, lambda: (guard(1), guard(-1))), (0.08, brace(0)), (0.4, brace(3)), (0.62, brace(0)), (0.8, lambda: (guard(1), guard(-1)))]


# ------------------------------------------------------------------ double jumps (one per element; Fire uses the Mixamo front flip)

def dj_water():
    """Water double jump: a diver's rise - arms sweep up overhead together, legs streamlined (code adds a corkscrew)."""
    def gather():
        lean(14)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(D * 0.8, F * 0.3, side_vec(s) * 0.4))
            point(f"lowerarm_{sfx}", n(D * 0.5, F * 0.8))
            point(f"thigh_{sfx}", n(F * 0.7, D * 0.6, side_vec(s) * 0.1))
            point(f"calf_{sfx}", n(D, B * 0.7))
    def rise(arch):
        def pose():
            lean(-arch)
            rotate("Head", (1, 0, 0), -10)
            for s in (1, -1):
                sfx = "r" if s > 0 else "l"
                point(f"upperarm_{sfx}", n(U, -side_vec(s) * 0.12, F * 0.08))
                point(f"lowerarm_{sfx}", n(U, -side_vec(s) * 0.2))
                point(f"hand_{sfx}", n(U, -side_vec(s) * 0.3))
                point(f"thigh_{sfx}", n(D, B * 0.12, -side_vec(s) * 0.04))
                point(f"calf_{sfx}", n(D, B * 0.3))
                point(f"foot_{sfx}", n(D, B * 0.4))
        return pose
    def open_up():
        lean(6)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            arm_out(s, n(side_vec(s), U * 0.35), 0.15)
            point(f"thigh_{sfx}", n(D, F * 0.3, side_vec(s) * 0.12))
            point(f"calf_{sfx}", n(D, B * 0.35))
    return [(0.0, gather), (0.08, rise(8)), (0.3, rise(12)), (0.46, open_up), (0.62, lambda: (guard(1), guard(-1)))]


def dj_earth():
    """Earth double jump: stamps off a conjured stone step - lead knee drives up, fists pulled down to the hips."""
    def coil():
        lean(18)
        point("thigh_r", n(F * 0.8, U * 0.35))
        point("calf_r", n(D, B * 0.2))
        point("thigh_l", n(D * 0.85, B * 0.2))
        point("calf_l", n(D, B * 0.6))
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"upperarm_{sfx}", n(D * 0.7, B * 0.3, side_vec(s) * 0.3))
            point(f"lowerarm_{sfx}", n(F * 0.6, U * 0.3))
    def stamp():
        lean(8)
        rotate("Head", (1, 0, 0), 8)
        point("thigh_r", n(D, F * 0.15))
        point("calf_r", n(D, B * 0.05))
        point("foot_r", n(F * 0.4, D))
        point("thigh_l", n(F * 0.85, U * 0.45, side_vec(-1) * 0.1))
        point("calf_l", n(D, B * 0.15))
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            # Fists punched down at the hips: driving the stone away.
            point(f"upperarm_{sfx}", n(D, side_vec(s) * 0.35))
            point(f"lowerarm_{sfx}", n(D, side_vec(s) * 0.25))
            point(f"hand_{sfx}", n(D, side_vec(s) * 0.1))
    def tuck():
        lean(16)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"thigh_{sfx}", n(F * 0.85, U * 0.3, side_vec(s) * 0.15))
            point(f"calf_{sfx}", n(D, B * 0.6))
        guard(1)
        guard(-1)
    return [(0.0, coil), (0.07, stamp), (0.22, stamp), (0.38, tuck), (0.6, lambda: (guard(1), guard(-1)))]


def dj_air():
    """Air double jump: a spread-eagle backflip - arms and legs flung wide like a pinwheel."""
    def eagle(flip):
        def pose():
            for s in (1, -1):
                sfx = "r" if s > 0 else "l"
                arm_out(s, n(side_vec(s), U * 0.45), 0.05)
                point(f"thigh_{sfx}", n(D, side_vec(s) * 0.55))
                point(f"calf_{sfx}", n(D, side_vec(s) * 0.5))
            rotate("pelvis", (1, 0, 0), flip)
        return pose
    def tuck(flip):
        def pose():
            for s in (1, -1):
                sfx = "r" if s > 0 else "l"
                point(f"thigh_{sfx}", n(F * 0.85, U * 0.45, side_vec(s) * 0.15))
                point(f"calf_{sfx}", n(D, B * 0.5))
                point(f"upperarm_{sfx}", n(F * 0.6, U * 0.2, side_vec(s) * 0.3))
                point(f"lowerarm_{sfx}", n(F * 0.4, U * 0.8))
            rotate("pelvis", (1, 0, 0), flip)
        return pose
    return [(0.0, eagle(0)), (0.1, eagle(-80)), (0.2, tuck(-170)), (0.3, tuck(-260)), (0.42, eagle(-345)),
            (0.6, lambda: None)]


def dj_lightning():
    """Lightning double jump: a rising uppercut - right fist rockets straight up, body stretched like a bolt."""
    def cock():
        lean(16)
        legs_squat(0.05)
        twist(25)
        point("upperarm_r", n(D * 0.8, B * 0.4, side_vec(1) * 0.2))
        point("lowerarm_r", n(F * 0.5, U * 0.8))
        guard(-1)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            point(f"thigh_{sfx}", n(F * 0.55, D * 0.8, side_vec(s) * 0.1))
            point(f"calf_{sfx}", n(D, B * 0.6))
    def bolt(turn):
        def pose():
            lean(-6)
            twist(turn)
            rotate("Head", (1, 0, 0), -16)
            point("upperarm_r", n(U, -side_vec(1) * 0.1))
            point("lowerarm_r", n(U, F * 0.05))
            point("hand_r", U)
            point("upperarm_l", n(D, B * 0.35, side_vec(-1) * 0.3))
            point("lowerarm_l", n(D, B * 0.4))
            point("thigh_r", n(D, B * 0.1))
            point("calf_r", n(D, B * 0.2))
            point("thigh_l", n(F * 0.6, D * 0.6))
            point("calf_l", n(D, B * 0.8))
        return pose
    return [(0.0, cock), (0.06, bolt(-20)), (0.24, bolt(-35)), (0.4, lambda: (guard(1), guard(-1))),
            (0.56, lambda: (guard(1), guard(-1)))]


def dj_shadow():
    """Shadow double jump: a low sideways barrel roll, arms wrapped close like a drawn cloak."""
    def wrap(roll):
        def pose():
            lean(20)
            for s in (1, -1):
                sfx = "r" if s > 0 else "l"
                point(f"upperarm_{sfx}", n(F * 0.4, D * 0.4, -side_vec(s) * 0.7))
                point(f"lowerarm_{sfx}", n(-side_vec(s), U * 0.5))
                point(f"thigh_{sfx}", n(F * 0.8, U * 0.2, side_vec(s) * 0.05))
                point(f"calf_{sfx}", n(D, B * 0.55))
            rotate("pelvis", (0, 1, 0), roll)
        return pose
    def unfurl():
        lean(12)
        rotate("Head", (1, 0, 0), 10)
        for s in (1, -1):
            sfx = "r" if s > 0 else "l"
            arm_out(s, n(side_vec(s), D * 0.35, B * 0.4), 0.0)
            point(f"thigh_{sfx}", n(D, F * 0.25, side_vec(s) * 0.15))
            point(f"calf_{sfx}", n(D, B * 0.4))
    return [(0.0, wrap(0)), (0.08, wrap(-90)), (0.18, wrap(-180)), (0.28, wrap(-270)), (0.38, wrap(-355)),
            (0.48, unfurl), (0.64, lambda: (guard(1), guard(-1)))]


MOVES = {
    "dj_water": dj_water(),
    "dj_earth": dj_earth(),
    "dj_air": dj_air(),
    "dj_lightning": dj_lightning(),
    "dj_shadow": dj_shadow(),
    "palm_strike_r": palm_strike(1),
    "palm_strike_l": palm_strike(-1),
    "sword_hurl": sword_hurl(),
    "earth_fist_r": earth_fist(1),
    "earth_fist_l": earth_fist(-1),
    "bolt_jab_r": bolt_jab(1),
    "bolt_jab_l": bolt_jab(-1),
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
    "flame_flip": flame_flip(),
    "flame_spin": flame_spin(),
    "ground_pull": ground_pull(),
    "launch_tumble": launch_tumble(),
    "air_recover": air_recover(),
    "wall_splat": wall_splat(),
    "skid_turn": skid_turn(),
    "run_stop": run_stop(),
    "back_run": back_run(),
    "turn_step_r": turn_step(1),
    "turn_step_l": turn_step(-1),
    "backstep": backstep(),
    "sidestep_r": sidestep(1),
    "sidestep_l": sidestep(-1),
    "dash_charge": dash_charge(),
    "dash_glide": dash_glide(),
    "surf_ride": surf_ride(),
    "ult_gather": ult_gather(),
    "air_dodge_fire": air_dodge_fire(),
    "air_dodge_spin": air_dodge_spin(),
    "air_dodge_water": air_dodge_water(),
    "air_dodge": air_dodge(),
    "hit_front": hit_front(),
    "hit_back": hit_back(),
    "hit_left": hit_side(-1),
    "hit_right": hit_side(1),
    "shove_slide": shove_slide(),
    "air_dodge_earth": air_dodge_earth(),
    "orb_charge": orb_charge(),
    "guard_water": guard_water(),
    "guard_earth": guard_earth(),
    "vacuum_cast": vacuum_cast(),
    "thunder_clap": thunder_clap(),
    "rail_charge": rail_charge(),
    "bolt_throw": bolt_throw(),
    "blink_land": blink_land(),
    "power_up": power_up(),
    "storm_dive": storm_dive(),
    "counter_stance": counter_stance(),
}
PEAKS = {"dj_water": 0.2, "dj_earth": 0.15, "dj_air": 0.25, "dj_lightning": 0.15, "dj_shadow": 0.22,
         "palm_strike_r": 0.12, "palm_strike_l": 0.12, "sword_hurl": 0.3, "earth_fist_r": 0.16, "earth_fist_l": 0.16, "bolt_jab_r": 0.1, "bolt_jab_l": 0.1, "double_push": 0.15, "whip_sweep_r": 0.28, "whip_sweep_l": 0.28,
         "earth_raise": 0.4, "earth_stomp": 0.35, "spin_sweep": 0.18, "breath_stance": 0.6, "burst_out": 0.4,
         "whip_crack_r": 0.15, "overhead_slam": 0.3,
         "flame_flip": 0.18, "flame_spin": 0.9, "ground_pull": 0.3,
         "launch_tumble": 0.3, "air_recover": 0.12, "wall_splat": 0.1, "skid_turn": 0.18, "backstep": 0.16,
         "run_stop": 0.13, "back_run": 0.1, "turn_step_r": 0.1, "turn_step_l": 0.1,
         "sidestep_r": 0.15, "sidestep_l": 0.15, "dash_charge": 0.16, "dash_glide": 0.15, "surf_ride": 0.45, "ult_gather": 0.6,
         "air_dodge_fire": 0.15, "air_dodge_spin": 0.15, "air_dodge_water": 0.15, "air_dodge": 0.22,
         "hit_front": 0.12, "hit_back": 0.12, "hit_left": 0.12, "hit_right": 0.12, "shove_slide": 0.15, "air_dodge_earth": 0.14,
         "orb_charge": 1.1, "guard_water": 0.6, "guard_earth": 0.8, "vacuum_cast": 0.2,
         "thunder_clap": 0.18, "rail_charge": 0.9, "bolt_throw": 0.16, "blink_land": 0.1, "power_up": 0.45, "storm_dive": 0.95, "counter_stance": 0.3}


# Clips that leave the ground: no foot planting (the game's floor check still keeps feet out of the ground).
UNPLANTED = {"flame_flip", "launch_tumble", "air_recover", "air_dodge_fire", "air_dodge_spin", "air_dodge_water", "air_dodge",
             "air_dodge_earth", "dj_water", "dj_earth", "dj_air", "dj_lightning", "dj_shadow", "storm_dive", "backstep",
             "sidestep_r", "sidestep_l", "dash_charge", "dash_glide", "spin_sweep", "shove_slide", "wall_splat",
             "turn_step_r", "turn_step_l", "back_run"}
LOOPED = {"launch_tumble", "shove_slide", "turn_step_r", "turn_step_l", "back_run"}   # as in PlayerAnimationController.LOOPED_BENDING_CLIPS
EXACT = {"back_run"}   # keyed at every frame from a formula: no springs, or planted feet would slip
# Strikes that place their own feet (`drive`): the back heel lifts and turns instead of staying flat.
PIVOT = {"sword_hurl", "palm_strike_r", "palm_strike_l", "earth_fist_r", "earth_fist_l", "bolt_jab_r", "bolt_jab_l", "whip_sweep_r", "whip_sweep_l",
         "whip_crack_r", "overhead_slam", "bolt_throw"}
TAIL = 0.12          # seconds after the last key, for the springs to come to rest
STEPS = 4            # spring steps per frame
# Spring per body part: (stiffness in Hz, damping ratio, seconds behind the pose). The body leads, the
# hands trail and swing through a little.
SPRINGS = {"body": (9.0, 0.85, 0.0), "arm": (8.5, 0.68, 0.008), "forearm": (8.0, 0.64, 0.018), "hand": (7.0, 0.6, 0.028)}


def part_of(bone):
    if bone.startswith(("clavicle", "upperarm")):
        return "arm"
    if bone.startswith("lowerarm"):
        return "forearm"
    if bone.startswith(("hand", "thumb", "index", "middle", "ring", "pinky")):
        return "hand"
    return "body"


def settle_on_floor():
    """Flattens the feet that carry the body and moves the hips so they stand on the floor."""
    balls = {sfx: ARM.pose.bones[f"ball_{sfx}"].head.z for sfx in "lr"}
    carrying = [sfx for sfx in "lr" if balls[sfx] < min(balls.values()) + 0.08]
    for sfx in carrying:
        set_world_rotation(f"foot_{sfx}", REST_FOOT[sfx])
    lowest = min(ARM.pose.bones[f"ball_{sfx}"].head.z for sfx in carrying)
    shift("pelvis", U * (SOLE - lowest))
    for sfx in carrying:
        ankle = ARM.pose.bones[f"foot_{sfx}"].head.copy()
        knee = ARM.pose.bones[f"calf_{sfx}"].head.copy()
        ankle.z = REST_JOINT[f"foot_{sfx}"].z
        place_foot(sfx, ankle, knee)
        set_world_rotation(f"foot_{sfx}", REST_FOOT[sfx])


def interpolate(times, values, at):
    """Monotone cubic through the keys: flat at holds and turning points, flowing through the rest."""
    h = np.diff(times)[:, None]
    slope = np.diff(values, axis=0) / h
    tangent = np.zeros_like(values)
    if len(times) > 2:
        before, after = slope[:-1], slope[1:]
        same = before * after > 0
        w1, w2 = 2 * h[1:] + h[:-1], h[1:] + 2 * h[:-1]
        safe_b, safe_a = np.where(same, before, 1.0), np.where(same, after, 1.0)
        tangent[1:-1] = np.where(same, (w1 + w2) / (w1 / safe_b + w2 / safe_a), 0.0)
    at = np.clip(at, times[0], times[-1])
    i = np.clip(np.searchsorted(times, at, side="right") - 1, 0, len(times) - 2)
    u = ((at - times[i]) / (times[i + 1] - times[i]))[:, None]
    span = h[i]
    return ((2 * u**3 - 3 * u**2 + 1) * values[i] + (u**3 - 2 * u**2 + u) * span * tangent[i]
            + (-2 * u**3 + 3 * u**2) * values[i + 1] + (u**3 - u**2) * span * tangent[i + 1])


def follow(times, values, part, quick, frames, loop):
    """One channel at every frame: a damped spring chasing the interpolated keys."""
    if len(values) == frames:
        return np.array(values)   # EXACT clips
    hertz, ratio, behind = SPRINGS[part]
    omega = 2 * math.pi * hertz * quick
    # Look ahead by the body spring's own delay so hits still land on their key.
    ahead = 2 * SPRINGS["body"][1] / (2 * math.pi * SPRINGS["body"][0] * quick)
    dt = 1.0 / (FPS * STEPS)
    length = times[-1] - times[0]
    laps = 3 if loop else 1
    steps = np.arange(((frames - 1) + (laps - 1) * round(length * FPS)) * STEPS + 1) * dt
    at = steps + ahead - behind / quick
    target = interpolate(times, values, np.mod(at, length) if loop else at)
    out = np.empty_like(target)
    position, speed = target[0].copy() if loop else values[0].copy(), np.zeros(values.shape[1])
    for i in range(len(steps)):
        out[i] = position
        speed = speed + (omega * omega * (target[i] - position) - 2 * ratio * omega * speed) * dt
        position = position + speed * dt
    return out[::STEPS][-frames:]


def continuous(quaternions):
    """Keeps neighbouring keys on the same side, so nothing turns the long way round."""
    values = np.array([list(q) for q in quaternions], dtype=float)
    for i in range(1, len(values)):
        if np.dot(values[i], values[i - 1]) < 0:
            values[i] = -values[i]
    return values


def write_curves(action, path, values):
    """One key per frame for every component of a property (keyframe_insert is far slower)."""
    for index in range(values.shape[1]):
        curve = action.fcurve_ensure_for_datablock(ARM, path, index=index)
        curve.keyframe_points.add(len(values))
        curve.keyframe_points.foreach_set("co", np.column_stack([np.arange(len(values)), values[:, index]]).ravel())
        curve.update()


def build(name, keys):
    ARM.animation_data.action = None   # or the previous clip is evaluated over the first pose
    action = bpy.data.actions.new(name)
    planted, loop = name not in UNPLANTED, name in LOOPED
    times = np.array([time for time, _ in keys])
    assert (name in EXACT) == (len(keys) == round(times[-1] * FPS) + 1), name
    frames = round((times[-1] + (0.0 if loop else TAIL)) * FPS) + 1
    quick = min(max(0.12 / np.diff(times).min(), 1.0), 1.8)
    rotations = {bone: [] for bone in HIERARCHY}
    hips, ankles, knees, soles = [], {"l": [], "r": []}, {"l": [], "r": []}, {"l": [], "r": []}
    for _, pose in keys:
        reset_pose()
        SPIN.clear()
        pose()
        for axis, degrees in SPIN:
            turn_bone("pelvis", axis, degrees)
        if planted and name not in PIVOT:
            settle_on_floor()
        for bone in HIERARCHY:
            rotations[bone].append(ARM.pose.bones[bone].matrix_basis.to_quaternion())
        hips.append(list(ARM.pose.bones["pelvis"].matrix_basis.translation))
        for sfx in "lr":
            ankles[sfx].append(list(ARM.pose.bones[f"foot_{sfx}"].head))
            knees[sfx].append(list(ARM.pose.bones[f"calf_{sfx}"].head))
            soles[sfx].append(ARM.pose.bones[f"foot_{sfx}"].matrix.to_quaternion())
    turned = {bone: follow(times, continuous(q), part_of(bone), quick, frames, loop) for bone, q in rotations.items()}
    hips = follow(times, np.array(hips), "body", quick, frames, loop)
    clock = np.arange(frames) / FPS
    for sfx in "lr":
        keyed = np.array(ankles[sfx])
        ankles[sfx] = follow(times, keyed, "body", quick, frames, loop)
        floor = REST_JOINT[f"foot_{sfx}"].z
        for i in range(len(times) - 1):
            # A foot moving along the floor is picked up and set down.
            distance = np.linalg.norm(keyed[i + 1][:2] - keyed[i][:2])
            if planted and distance > 0.04 and max(keyed[i][2], keyed[i + 1][2]) < floor + 0.03:
                u = np.clip((clock - times[i]) / (times[i + 1] - times[i]), 0.0, 1.0)
                ankles[sfx][:, 2] += min(0.07, distance * 0.3) * np.sin(math.pi * u) ** 2
        knees[sfx] = follow(times, np.array(knees[sfx]), "body", quick, frames, loop)
        soles[sfx] = follow(times, continuous(soles[sfx]), "body", quick, frames, loop)
    ARM.animation_data.action = None
    basis = []
    for frame in range(frames):
        for bone in HIERARCHY:
            pb = ARM.pose.bones[bone]
            pb.matrix_basis = Matrix.LocRotScale(hips[frame] if bone == "pelvis" else BASE[bone].translation,
                                                 Quaternion(turned[bone][frame]).normalized(), None)
        bpy.context.view_layer.update()
        if planted:
            for sfx in "lr":
                place_foot(sfx, Vector(ankles[sfx][frame]), Vector(knees[sfx][frame]))
                set_world_rotation(f"foot_{sfx}", Quaternion(soles[sfx][frame]).normalized())
        basis.append({bone: ARM.pose.bones[bone].matrix_basis.copy() for bone in HIERARCHY})
    ARM.animation_data.action = action
    for bone in HIERARCHY:
        path = f'pose.bones["{bone}"].'
        write_curves(action, path + "rotation_quaternion", continuous([pose[bone].to_quaternion() for pose in basis]))
        if bone == "pelvis":
            write_curves(action, path + "location", np.array([list(pose[bone].translation) for pose in basis]))
    action.use_fake_user = True
    return action


# The duel and signature moves live in their own files; they add to MOVES, PIVOT and UNPLANTED above.
for part in ("duel_moves.py", "signature_moves.py", "kit_moves.py", "guard_moves.py", "air_moves.py"):
    exec(compile(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), part), encoding="utf8").read(), part, "exec"))

built = [build(name, keys) for name, keys in MOVES.items() if not ONLY or name in ONLY]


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
        # BEND_SHEET=1: a picture at every key; otherwise one at the clip's peak.
        times = [time for time, _ in MOVES[action.name]] if os.environ.get("BEND_SHEET") else [PEAKS.get(action.name, 0.2)]
        for index, time in enumerate(times):
            scene.frame_set(round(time * FPS))
            suffix = f"_{index:02d}" if len(times) > 1 else ""
            scene.render.filepath = os.path.join(PREVIEW_DIR, f"anim_{action.name}{suffix}.png")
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
