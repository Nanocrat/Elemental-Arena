"""Retarget the UE4-mannequin wall-run clips (uisco.itch.io/wall-running-animations) onto the
UAL1 rig and export them as assets/animations/wall_run/wall_run.glb (armature + 2 actions).

Usage: blender -b --python tools/blender/retarget_wall_run.py -- <folder with wall_run_left.FBX / wall_run_right.FBX>

Per frame, each UAL bone copies the matching source bone's world-space rotation relative to its
rest pose (rest-delta retarget), so the different rest poses of the two rigs don't matter. The
pelvis also copies its offset from rest, scaled by leg length. Bone names match (head/Head aside).
"""
import math
import sys

import bpy
from mathutils import Matrix, Vector

ROOT = "E:/Godot/ElementalaRENA"
UAL = ROOT + "/assets/animations/Universal Animation Library[Standard]/Unreal-Godot/UAL1_Standard.glb"
OUT = ROOT + "/assets/animations/wall_run/wall_run.glb"
SOURCE = sys.argv[sys.argv.index("--") + 1]
CLIPS = {"WallRun_L": "wall_run_left.FBX", "WallRun_R": "wall_run_right.FBX"}

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=UAL)
target = next(o for o in bpy.data.objects if o.type == "ARMATURE")
for obj in list(bpy.data.objects):
    if obj != target:
        bpy.data.objects.remove(obj, do_unlink=True)
if target.animation_data:
    target.animation_data.action = None
for action in list(bpy.data.actions):
    bpy.data.actions.remove(action)
for pose_bone in target.pose.bones:
    pose_bone.rotation_mode = "QUATERNION"


def forward_of(arm) -> Vector:
    """Facing direction in world space: from the heels toward the toes."""
    world = arm.matrix_world
    foot = (world @ arm.data.bones["foot_l"].head_local + world @ arm.data.bones["foot_r"].head_local) / 2
    ball = (world @ arm.data.bones["ball_l"].head_local + world @ arm.data.bones["ball_r"].head_local) / 2
    direction = ball - foot
    direction.z = 0.0
    return direction.normalized()


def rest_world(arm, name: str) -> Matrix:
    return arm.matrix_world @ arm.data.bones[name].matrix_local


made = []
for clip, file_name in CLIPS.items():
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=SOURCE + "/" + file_name)
    imported = [o for o in bpy.data.objects if o not in before]
    source = next(o for o in imported if o.type == "ARMATURE")
    source_action = source.animation_data.action
    start, end = (int(v) for v in source_action.frame_range)
    # Face the source the same way as the UAL rig before copying world rotations.
    angle = forward_of(source).to_2d().angle_signed(forward_of(target).to_2d())
    source.rotation_euler.z -= angle
    bpy.context.view_layer.update()
    names = {b.name.lower(): b.name for b in source.data.bones}
    leg_ratio = rest_world(target, "pelvis").translation.z / max(rest_world(source, "pelvis").translation.z, 1e-4)
    action = bpy.data.actions.new(clip)
    action.use_fake_user = True
    target.animation_data_create()
    target.animation_data.action = action
    order = [b.name for b in target.data.bones]  # parents come before children
    for frame in range(start, end + 1):
        bpy.context.scene.frame_set(frame)
        for name in order:
            src_name = names.get(name.lower())
            if src_name is None:
                continue
            target_bone = target.pose.bones[name]
            src_pose = source.matrix_world @ source.pose.bones[src_name].matrix
            delta = src_pose.to_quaternion() @ rest_world(source, src_name).to_quaternion().inverted()
            world_rot = delta @ rest_world(target, name).to_quaternion()
            bpy.context.view_layer.update()
            head = (target.matrix_world @ target_bone.matrix).translation
            if name == "pelvis":
                offset = src_pose.translation - rest_world(source, src_name).translation
                head = rest_world(target, name).translation + offset * leg_ratio
            desired = Matrix.Translation(head) @ world_rot.to_matrix().to_4x4()
            target_bone.matrix = target.matrix_world.inverted() @ desired
            bpy.context.view_layer.update()
            target_bone.keyframe_insert("rotation_quaternion", frame=frame - start)
            if name == "pelvis":
                target_bone.keyframe_insert("location", frame=frame - start)
    made.append(action)
    for obj in imported:
        bpy.data.objects.remove(obj, do_unlink=True)
    for pose_bone in target.pose.bones:
        pose_bone.matrix_basis = Matrix.Identity(4)

for action in list(bpy.data.actions):
    if action not in made:
        bpy.data.actions.remove(action)
target.animation_data.action = None
for track in list(target.animation_data.nla_tracks):
    target.animation_data.nla_tracks.remove(track)  # the UAL import's own clip tracks
bpy.context.scene.render.fps = 24
import os
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.object.select_all(action="DESELECT")
target.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True,
    export_animations=True, export_animation_mode="ACTIONS", export_force_sampling=True, export_skins=True)
def fcurve_count(action):
    try:
        return sum(len(bag.fcurves) for layer in action.layers for strip in layer.strips for bag in strip.channelbags)
    except AttributeError:
        return len(action.fcurves)
print("FCURVES", [(a.name, fcurve_count(a)) for a in made], "ACTIONS", [a.name for a in bpy.data.actions][:5], len(bpy.data.actions))
print("EXPORTED", OUT, [a.name for a in made], [tuple(a.frame_range) for a in made])
