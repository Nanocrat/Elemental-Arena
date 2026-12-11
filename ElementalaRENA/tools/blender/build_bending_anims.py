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
    return [(0.0, tuck(0)), (0.1, tuck(140)), (0.2, tuck(280)), (0.28, tuck(360)), (0.36, ready), (0.5, lambda: (guard(1), guard(-1)))]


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
            point(f"upperarm_{sfx}", n(D * 0.8, F * 0.4, -side_vec(s) * 0.2))
            point(f"lowerarm_{sfx}", n(-side_vec(s) * 0.8, D * 0.3, F * 0.2))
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
            # Arms crossed tight over the chest, legs together and straight behind.
            point(f"upperarm_{sfx}", n(D * 0.45, F * 0.3, -side_vec(s) * 0.6))
            point(f"lowerarm_{sfx}", n(-side_vec(s), U * 0.45))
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
        twist(20)
        arm_out(1, n(F, U * 0.12), 0.0)
        point("hand_r", n(F * 0.2, U))
        guard(-1)
    def yank():
        twist(-10)
        lean(-6)
        point("upperarm_r", n(B * 0.25, D * 0.6, side_vec(1) * 0.45))
        point("lowerarm_r", n(F * 0.5, U * 0.65))
        guard(-1)
    return [(0.0, lambda: (guard(1), guard(-1))), (0.12, reach), (0.24, reach), (0.36, yank), (0.62, lambda: (guard(1), guard(-1)))]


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
        twist(-24)
        lean(-4)
        point("upperarm_r", n(U * 0.6, B * 0.5, side_vec(1) * 0.3))
        point("lowerarm_r", n(U, B * 0.4))
        guard(-1)
    def snap():
        twist(30)
        lean(12)
        arm_out(1, n(F, D * 0.05), 0.0)
        point("hand_r", n(F, D * 0.1))
        point("upperarm_l", n(B * 0.4, D * 0.7, side_vec(-1) * 0.3))
        point("lowerarm_l", n(F * 0.3, U * 0.5))
    return [(0.0, lambda: (guard(1), guard(-1))), (0.08, cock), (0.16, snap), (0.28, snap), (0.42, lambda: (guard(1), guard(-1)))]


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
         "palm_strike_r": 0.12, "palm_strike_l": 0.12, "double_push": 0.15, "whip_sweep_r": 0.28, "whip_sweep_l": 0.28,
         "earth_raise": 0.4, "earth_stomp": 0.35, "spin_sweep": 0.18, "breath_stance": 0.6, "burst_out": 0.4,
         "whip_crack_r": 0.15, "overhead_slam": 0.3,
         "flame_flip": 0.18, "flame_spin": 0.9, "ground_pull": 0.3,
         "launch_tumble": 0.3, "air_recover": 0.12, "wall_splat": 0.1, "skid_turn": 0.18, "backstep": 0.16,
         "sidestep_r": 0.15, "sidestep_l": 0.15, "dash_charge": 0.16, "dash_glide": 0.15, "surf_ride": 0.45, "ult_gather": 0.6,
         "air_dodge_fire": 0.15, "air_dodge_spin": 0.15, "air_dodge_water": 0.15, "air_dodge": 0.22,
         "hit_front": 0.12, "hit_back": 0.12, "hit_left": 0.12, "hit_right": 0.12, "shove_slide": 0.15, "air_dodge_earth": 0.14,
         "orb_charge": 1.1, "guard_water": 0.6, "guard_earth": 0.8, "vacuum_cast": 0.2,
         "thunder_clap": 0.18, "rail_charge": 0.9, "bolt_throw": 0.16, "blink_land": 0.1, "power_up": 0.45, "storm_dive": 0.95, "counter_stance": 0.3}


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
