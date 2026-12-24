"""Retarget Mixamo clips (front flip, kicks, punches) onto the UAL1 rig and export them as
assets/animations/mixamo/combat_moves.glb (armature + one action per clip).

Usage: blender -b --python tools/blender/retarget_mixamo.py -- <folder with the Mixamo FBXs>

Same rest-delta retarget as retarget_wall_run.py: each UAL bone copies the matching Mixamo bone's
world rotation relative to its rest pose. The pelvis copies its offset from rest scaled by leg
length; horizontal travel is removed (the game moves the fighter) and vertical travel is kept only
where the clip says so.
Clips come from mixamo.com (free with an Adobe account; usable in games, not redistributable raw).
Clips whose FBX isn't in the source folder are kept from the existing combat_moves.glb, so new clips
can be added without the old raw downloads (they aren't kept, see the licence note above).
"""
import math
import os
import sys

import bpy
from mathutils import Matrix, Quaternion, Vector

ROOT = "E:/Godot/ElementalaRENA"
UAL = ROOT + "/assets/animations/Universal Animation Library[Standard]/Unreal-Godot/UAL1_Standard.glb"
OUT = ROOT + "/assets/animations/mixamo/combat_moves.glb"
SOURCE = sys.argv[sys.argv.index("--") + 1]
# action name: (file, keep vertical pelvis travel, trim)
# trim = None keeps the whole clip, or (frames before, frames after) the moment a foot is highest
# (the kick's strike), cutting the long wind-up and recovery.
CLIPS = {
    "FrontFlip": ("front_flip.fbx", False, None),
    "RoundhouseKick": ("roundhouse_kick.fbx", True, (14, 14)),
    "HurricaneKick": ("hurricane_kick.fbx", False, None),
    "SpinBackKick": ("spin_back_kick.fbx", True, None),
    "MeiaLua": ("meia_lua.fbx", True, (20, 14)),
    "MmaHighKick": ("mma_high_kick.fbx", True, (12, 12)),
    "Jab": ("jab.fbx", True, None),
    "Cross": ("cross.fbx", True, None),
    "Hook": ("hook.fbx", True, None),
    "Uppercut": ("uppercut.fbx", True, None),
    # Per-element idles (looped in game).
    "Idle_air": ("idle_air.fbx", True, None),
    "Idle_fire": ("idle_fire.fbx", True, None),
    "Idle_lightning": ("idle_lightning.fbx", True, None),
    "Idle_earth": ("earth_cand_ready.fbx", True, None),  # "Idle" (Ready Pose To Adjusting Stance); owner's pick over the Orc idle
    "Idle_water": ("idle_water.fbx", True, None),
    # Shadow: an elbow, the open-palm finisher of "Uppercut Jab" (frames picked by hand), fight-stance idle.
    "Elbow": ("Illegal Elbow Punch.fbx", True, None),
    "PalmStrike": ("Uppercut Jab.fbx", True, "PALM"),
    "Idle_shadow": ("Fight Idle.fbx", True, None),
    # Double jumps (2026-12-10, owner): only the airborne part ("AIR" = both feet off the ground);
    # the game moves the body, so no vertical travel. Fire keeps FrontFlip.
    "DJ_water": ("Front Twist Flip.fbx", False, "AIR"),
    "DJ_earth": ("Mutant Jumping.fbx", False, "AIR"),
    "DJ_air": ("Stylish Flip.fbx", False, "AIR"),
    "DJ_lightning": ("Spin Flip Kick.fbx", False, "AIR"),
    "DJ_shadow": ("Macaco Side.fbx", False, "AIR"),
    # Wall moves (2026-12-13, owner): a looping wall run cut from one full stride of "Diagonal Wall Run"
    # (wall on the fighter's left; mirrored for the right), the leap off the wall from "Wall Run"
    # (Wall Run To Jump Pose), and "Jump From Wall" turned around so the push-off dives forward
    # (the game turns a wall-kicking fighter away from the wall).
    # Optional 4th item: {"mirror": swap left/right, "turn": face the clip the other way,
    # "unspin": cancel the body's turning so the hips face forward on every frame}.
    "WallRun_L": ("Diagonal Wall Run.fbx", False, "WALLRUN"),
    "WallRun_R": ("Diagonal Wall Run.fbx", False, "WALLRUN", {"mirror": True}),
    "WallJump_L": ("Wall Run.fbx", False, "WALLJUMP"),
    "WallJump_R": ("Wall Run.fbx", False, "WALLJUMP", {"mirror": True}),
    # The source spins ~150 degrees off the wall; "unspin" keeps the hips facing forward so the
    # in-game turn (and the held facing) isn't doubled by a spin in the clip.
    "WallKick": ("Jump From Wall.fbx", False, "WALLKICK", {"unspin": True}),
    # Steel's greatsword (2026-12-19, D61): candidates from Mixamo's Great Sword Pack, exported for
    # X Bot without skin; files renamed gs_*.fbx (several pack clips share the name "great sword slash").
    "GS_SlashQuick": ("gs_slash_quick.fbx", True, None),
    "GS_Attack": ("gs_attack.fbx", True, None),
    "GS_SlashWide": ("gs_slash_wide.fbx", True, None),
    "GS_SlashStep": ("gs_slash_step.fbx", True, None),
    "GS_HighSpin": ("gs_high_spin.fbx", True, None),
    # Steel's autos since 2026-12-20: the pack's long "great sword slash" (renamed gs_combo.fbx), one
    # continuous take of three heavy swings (overhead diagonal, low sweep, rising diagonal, then back to
    # guard). Hits start at its calm frames 4 / 36 / 62; each clip runs 8 frames past the next hit's
    # start, so a chained hit (fired on that frame, see the combo's attack_durations) crossfades from
    # the very same pose before the full-body layer's 0.2 s fade-out begins. The take steps forward
    # ~3 m; the game carries him instead (MeleeAttackDefinition.swing_travel).
    "GS_Combo1": ("gs_combo.fbx", True, "GSC1"),
    "GS_Combo2": ("gs_combo.fbx", True, "GSC2"),
    "GS_Combo3": ("gs_combo.fbx", True, "GSC3"),
    # Stance while the sword is out (looped in game, see PlayerAnimationController.LOOPED_MIXAMO).
    # Not "_Loop" names: Godot's glTF import strips that suffix.
    "GS_Idle": ("gs_idle.fbx", True, None),
    "GS_Run": ("gs_run.fbx", True, None),
    # Sheath = "draw a great sword 1" + "2" (reach behind the right shoulder, then pull it over into
    # the stance) baked back to back and reversed. The hand lets go at the join (frame 24 of 40).
    "GS_Sheath": (("gs_draw_1.fbx", "gs_draw_2.fbx"), True, None, {"reverse": True}),
    # Shadow's autos (2026-12-21, D64), cut like Steel's: each hit starts on a calm frame of one
    # continuous take, "Uppercut Jab And Open Palm Strike Combo" (left uppercut, right rising strike,
    # left palm thrust), and its clip runs 8 frames past the next hit's start, so a chained hit
    # crossfades from the same pose. Source in the owner's Downloads/mixamo_fire_shadow.
    "Shadow_Combo1": ("uppercut_jab_palm.fbx", True, "SHADOW1"),
    "Shadow_Combo2": ("uppercut_jab_palm.fbx", True, "SHADOW2"),
    "Shadow_Combo3": ("uppercut_jab_palm.fbx", True, "SHADOW3"),
    # Fire's duel moves (D88): the whole flip kick (its airborne part is Lightning's double jump), a barrage
    # of eight punches for the Final Stroke and the big advancing roundhouse.
    "Fire_FlipKick": ("flip_kick.fbx", True, None),
    "Fire_Barrage": ("eight_punch.fbx", True, None),
    "Fire_Roundhouse": ("roundhouse_adv.fbx", True, None),
    # Splash-art poses (single frame, never played in a match). Steel (2026-12-19): "Male Sitting Pose",
    # leaning back with the hands behind the head.
    "Pose_Lounge": ("lounge_pose.fbx", True, None),
}
# Hand-picked frame windows (first, last) for clips whose strike isn't a kick.
WINDOWS = {"SHADOW1": (12, 38), "SHADOW2": (30, 53), "SHADOW3": (45, 72), "GSC1": (4, 44), "GSC2": (36, 70), "GSC3": (62, 107), "PALM": (64, 94), "WALLRUN": (7, 23), "WALLJUMP": (19, 29), "WALLKICK": (7, 39)}
SIDES = {"Left": "l", "Right": "r"}
MAP = {"Hips": "pelvis", "Spine": "spine_01", "Spine1": "spine_02", "Spine2": "spine_03", "Neck": "neck_01", "Head": "Head"}
for side, s in SIDES.items():
    MAP.update({
        side + "Shoulder": "clavicle_" + s, side + "Arm": "upperarm_" + s, side + "ForeArm": "lowerarm_" + s,
        side + "Hand": "hand_" + s, side + "UpLeg": "thigh_" + s, side + "Leg": "calf_" + s,
        side + "Foot": "foot_" + s, side + "ToeBase": "ball_" + s,
    })
    for finger, ue in (("Thumb", "thumb"), ("Index", "index"), ("Middle", "middle"), ("Ring", "ring"), ("Pinky", "pinky")):
        for joint in (1, 2, 3):
            MAP["%sHand%s%d" % (side, finger, joint)] = "%s_0%d_%s" % (ue, joint, s)

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=UAL)
target = next(o for o in bpy.data.objects if o.type == "ARMATURE")
for obj in list(bpy.data.objects):
    if obj != target:
        bpy.data.objects.remove(obj, do_unlink=True)
target.animation_data_create()
target.animation_data.action = None
for track in list(target.animation_data.nla_tracks):
    target.animation_data.nla_tracks.remove(track)
for action in list(bpy.data.actions):
    bpy.data.actions.remove(action)
for pose_bone in target.pose.bones:
    pose_bone.rotation_mode = "QUATERNION"


def rest_world(arm, name: str) -> Matrix:
    return arm.matrix_world @ arm.data.bones[name].matrix_local


def forward_of(arm, foot_l, foot_r, ball_l, ball_r) -> Vector:
    foot = (rest_world(arm, foot_l).translation + rest_world(arm, foot_r).translation) / 2
    ball = (rest_world(arm, ball_l).translation + rest_world(arm, ball_r).translation) / 2
    direction = ball - foot
    direction.z = 0.0
    return direction.normalized()


def files_of(spec) -> list:
    """A clip's source FBX files: one name, or a tuple baked back to back (each file's first frame
    overlapping the previous one's last, e.g. the two halves of the greatsword draw)."""
    return list(spec[0]) if isinstance(spec[0], (list, tuple)) else [spec[0]]


def fcurves_of(action) -> list:
    """All F-curves of an action (Blender 5 keeps them in layered channel bags)."""
    if hasattr(action, "fcurves"):
        return list(action.fcurves)
    curves = []
    for layer in action.layers:
        for strip in layer.strips:
            for bag in strip.channelbags:
                curves.extend(bag.fcurves)
    return curves


def have_sources(spec) -> bool:
    return all(os.path.exists(os.path.join(SOURCE, f)) for f in files_of(spec))


made = []
# Keep clips already baked into the existing file when their FBX isn't here.
bpy.context.scene.render.fps = 30   # before importing: glTF keys land on frames at the scene's rate
if os.path.exists(OUT):
    before_actions = set(bpy.data.actions)
    before_objects = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=OUT)
    for action in [a for a in bpy.data.actions if a not in before_actions]:
        name = action.name.split("_Armature")[0]
        if name in CLIPS and have_sources(CLIPS[name]):
            bpy.data.actions.remove(action)
            continue
        action.name = name
        action.use_fake_user = True
        made.append(action)
        print("KEPT", name)
    for obj in [o for o in bpy.data.objects if o not in before_objects]:
        bpy.data.objects.remove(obj, do_unlink=True)

def air_window(arm, names, start: int, end: int) -> tuple:
    """First and last frame with both feet clearly off the ground (padded by 2 frames)."""
    heights = []
    for frame in range(start, end + 1):
        bpy.context.scene.frame_set(frame)
        heights.append(min((arm.matrix_world @ arm.pose.bones[names[foot]].matrix).translation.z for foot in ("ball_l", "ball_r")))
    floor = min(heights)
    airborne = [start + i for i, h in enumerate(heights) if h > floor + 0.15]
    if not airborne:
        return start, end
    return max(start, airborne[0] - 2), min(end, airborne[-1] + 2)


def strike_frame(arm, names, start: int, end: int) -> int:
    """Frame where either foot is highest (the kick lands)."""
    best, best_height = start, -1e9
    for frame in range(start, end + 1):
        bpy.context.scene.frame_set(frame)
        for foot in ("ball_l", "ball_r"):
            height = (arm.matrix_world @ arm.pose.bones[names[foot]].matrix).translation.z
            if height > best_height:
                best, best_height = frame, height
    return best


def mirrored(name: str) -> str:
    """UAL bone name on the other side (thigh_l <-> thigh_r)."""
    if name.endswith("_l"):
        return name[:-2] + "_r"
    if name.endswith("_r"):
        return name[:-2] + "_l"
    return name


for clip, spec in CLIPS.items():
    _, keep_vertical, trim = spec[:3]
    options = spec[3] if len(spec) > 3 else {}
    if not have_sources(spec):
        continue
    action = None
    base = 0
    for file_name in files_of(spec):
        before = set(bpy.data.objects)
        bpy.ops.import_scene.fbx(filepath=os.path.join(SOURCE, file_name))
        imported = [o for o in bpy.data.objects if o not in before]
        source = next(o for o in imported if o.type == "ARMATURE")
        # "mixamorig:Hips" (or "mixamorig1:Hips") -> UAL name
        names = {}
        for bone in source.data.bones:
            short = bone.name.split(":")[-1]
            if short in MAP:
                names[MAP[short]] = bone.name
        source_action = source.animation_data.action
        start, end = (int(v) for v in source_action.frame_range)
        if trim == "AIR":
            start, end = air_window(source, names, start, end)
            print("AIR", clip, start, end)
        elif isinstance(trim, str):
            start, end = max(start, WINDOWS[trim][0]), min(end, WINDOWS[trim][1])
        elif trim is not None:
            peak = strike_frame(source, names, start, end)
            start, end = max(start, peak - trim[0]), min(end, peak + trim[1])
            print("TRIM", clip, "strike at", peak, "->", start, end)
        angle = forward_of(source, names["foot_l"], names["foot_r"], names["ball_l"], names["ball_r"]).to_2d().angle_signed(
            forward_of(target, "foot_l", "foot_r", "ball_l", "ball_r").to_2d())
        source.rotation_euler.z -= angle + (math.pi if options.get("turn") else 0.0)
        bpy.context.view_layer.update()
        mirror = options.get("mirror", False)
        if mirror:
            # Each bone follows its opposite-side source bone, reflected across the body's side plane.
            names = {name: names[mirrored(name)] for name in names if mirrored(name) in names}
            side_axis = forward_of(target, "foot_l", "foot_r", "ball_l", "ball_r").cross(Vector((0.0, 0.0, 1.0))).normalized()
        leg_ratio = rest_world(target, "pelvis").translation.z / max(rest_world(source, names["pelvis"]).translation.z, 1e-4)
        if action is None:
            action = bpy.data.actions.new(clip)
            action.use_fake_user = True
        target.animation_data.action = action
        order = [b.name for b in target.data.bones]  # parents before children
        target_hips = rest_world(target, "thigh_r").translation - rest_world(target, "thigh_l").translation
        target_facing = Vector((0.0, 0.0, 1.0)).cross(target_hips).to_2d()
        for frame in range(start, end + 1):
            bpy.context.scene.frame_set(frame)
            unspin = Quaternion()
            if options.get("unspin"):
                hips = (source.matrix_world @ source.pose.bones[names["thigh_r"]].matrix).translation                 - (source.matrix_world @ source.pose.bones[names["thigh_l"]].matrix).translation
                facing = Vector((0.0, 0.0, 1.0)).cross(hips).to_2d()
                unspin = Quaternion(Vector((0.0, 0.0, 1.0)), -facing.angle_signed(target_facing))
            for name in order:
                src_name = names.get(name)
                if src_name is None:
                    continue
                target_bone = target.pose.bones[name]
                src_pose = source.matrix_world @ source.pose.bones[src_name].matrix
                delta = src_pose.to_quaternion() @ rest_world(source, src_name).to_quaternion().inverted()
                if mirror:
                    axis = Vector((delta.x, delta.y, delta.z))
                    axis = 2.0 * axis.dot(side_axis) * side_axis - axis
                    delta = Quaternion((delta.w, axis.x, axis.y, axis.z))
                world_rot = unspin @ delta @ rest_world(target, name).to_quaternion()
                bpy.context.view_layer.update()
                head = (target.matrix_world @ target_bone.matrix).translation
                if name == "pelvis":
                    offset = (src_pose.translation - rest_world(source, src_name).translation) * leg_ratio
                    offset.x = 0.0
                    offset.y = 0.0
                    if not keep_vertical:
                        offset.z = 0.0
                    head = rest_world(target, name).translation + offset
                desired = Matrix.Translation(head) @ world_rot.to_matrix().to_4x4()
                target_bone.matrix = target.matrix_world.inverted() @ desired
                bpy.context.view_layer.update()
                target_bone.keyframe_insert("rotation_quaternion", frame=frame - start + base)
                if name == "pelvis":
                    target_bone.keyframe_insert("location", frame=frame - start + base)
        target.animation_data.action = None
        for obj in imported:
            bpy.data.objects.remove(obj, do_unlink=True)
        for action_left in list(bpy.data.actions):
            if action_left not in made and action_left != action:
                bpy.data.actions.remove(action_left)
        for pose_bone in target.pose.bones:
            pose_bone.matrix_basis = Matrix.Identity(4)
        base += end - start
    if options.get("reverse"):
        # Played backwards (the sheath is the draw reversed): mirror every key in time.
        for fcurve in fcurves_of(action):
            for point in fcurve.keyframe_points:
                point.co.x = base - point.co.x
                point.handle_left.x = base - point.handle_left.x
                point.handle_right.x = base - point.handle_right.x
            fcurve.keyframe_points.sort()
            fcurve.update()
    made.append(action)
    print("BAKED", clip, base + 1, "frames", len(names), "bones")

bpy.context.scene.render.fps = 30
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.object.select_all(action="DESELECT")
target.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_animations=True,
    export_animation_mode="ACTIONS", export_force_sampling=True, export_skins=True)
print("EXPORTED", OUT, [a.name for a in made])
