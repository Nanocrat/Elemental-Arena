extends Node3D
## Isolated preview: parkour GLB skeleton -> RetargetModifier3D -> player character skeleton.

const CHARACTER_SCENE: PackedScene = preload("res://assets/characters/Universal Base Characters[Standard]/Base Characters/Godot - UE/Superhero_Male_FullBody.gltf")
const UAL1_SCENE: PackedScene = preload("res://assets/animations/Universal Animation Library[Standard]/Unreal-Godot/UAL1_Standard.glb")
const SOURCE_SCENES: Array[PackedScene] = [
	preload("res://assets/animations/Wall_Parkour/Move_-_wall_run_left.glb"),
	preload("res://assets/animations/Wall_Parkour/Move_-_wall_run_right.glb"),
	preload("res://assets/animations/Wall_Parkour/Jump_-_off_a_wall_left.glb"),
	preload("res://assets/animations/Wall_Parkour/Jump_-_off_a_wall_right.glb"),
]
const PREVIEW_NAMES: Array[String] = ["Wall Run Left", "Wall Run Right", "Wall Jump Left", "Wall Jump Right"]
const PREVIEW_LIBRARY: StringName = &"preview"
const PREVIEW_CLIP: StringName = &"Parkour"

@onready var _status: Label = $UI/Status
@onready var _camera: Camera3D = $Camera3D

var _character: Node3D
var _character_armature: Node3D
var _character_skeleton: Skeleton3D
var _character_meshes: Array[MeshInstance3D] = []
var _source_root: Node3D
var _source_skeleton: Skeleton3D
var _source_player: AnimationPlayer
var _source_clip_name: StringName
var _ual1_root: Node3D
var _ual1_armature: Node3D
var _ual1_skeleton: Skeleton3D
var _retarget_modifier: RetargetModifier3D
var _retarget_to_ual1: RetargetModifier3D
var _is_switching: bool = false
var _baseline_poses: Array[Transform3D] = []
var _character_root_start: Vector3 = Vector3.ZERO

func _ready() -> void:
	_camera.look_at(Vector3(0.0, 1.0, 0.0), Vector3.UP)
	_character = CHARACTER_SCENE.instantiate() as Node3D
	if _character == null:
		_fail("Could not instantiate the player character scene.")
		return
	_character.name = "PlayerCharacter"
	_character.rotation.y = PI
	$PreviewRoot.add_child(_character)
	_character_skeleton = _character.get_node_or_null("Armature/Skeleton3D") as Skeleton3D
	if _character_skeleton == null:
		_fail("Player model is missing Armature/Skeleton3D.")
		return
	_character_armature = _character_skeleton.get_parent() as Node3D
	for character_mesh in _character.find_children("*", "MeshInstance3D", true, false):
		_character_meshes.append(character_mesh as MeshInstance3D)
	if _character_meshes.is_empty():
		_fail("The male character scene has no MeshInstance3D nodes.")
		return
	_character_root_start = _character.global_position
	_status.text = "Loading isolated retarget preview..."
	if OS.get_cmdline_user_args().has("--validate-wall-parkour"):
		_validate_all_clips()
	else:
		_select_animation(0)

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_1: _select_animation(0)
		KEY_2: _select_animation(1)
		KEY_3: _select_animation(2)
		KEY_4: _select_animation(3)
		KEY_ESCAPE: get_tree().quit()

func _select_animation(index: int) -> void:
	if _is_switching or index < 0 or index >= SOURCE_SCENES.size():
		return
	_is_switching = true
	_clear_current_source()
	_source_root = SOURCE_SCENES[index].instantiate() as Node3D
	if _source_root == null:
		_fail("Could not instantiate %s." % PREVIEW_NAMES[index])
		_is_switching = false
		return
	_source_root.name = "ParkourAnimationSource"
	$PreviewRoot.add_child(_source_root)
	_source_skeleton = _source_root.find_child("Skeleton3D", true, false) as Skeleton3D
	_source_player = _source_root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _source_skeleton == null or _source_player == null:
		_fail("%s is missing its Skeleton3D or AnimationPlayer." % PREVIEW_NAMES[index])
		_is_switching = false
		return
	_source_clip_name = _source_player.get_animation_list()[0]
	var imported_clip := _source_player.get_animation(_source_clip_name)
	if imported_clip == null:
		_fail("%s has no loadable animation clip." % PREVIEW_NAMES[index])
		_is_switching = false
		return

	# Hide this asset's render meshes before placing the player skeleton beneath it.
	# After retargeting, the player mesh may itself be a child of that skeleton.
	for source_mesh in _source_root.find_children("*", "MeshInstance3D", true, false):
		(source_mesh as MeshInstance3D).visible = false

	_ual1_root = UAL1_SCENE.instantiate() as Node3D
	if _ual1_root == null:
		_fail("Could not instantiate the UAL1 intermediate skeleton.")
		_is_switching = false
		return
	_ual1_root.name = "UAL1RetargetIntermediate"
	$PreviewRoot.add_child(_ual1_root)
	_ual1_skeleton = _ual1_root.get_node_or_null("Armature/Skeleton3D") as Skeleton3D
	if _ual1_skeleton == null:
		_fail("UAL1 source is missing Armature/Skeleton3D.")
		_is_switching = false
		return
	_ual1_armature = _ual1_skeleton.get_parent() as Node3D
	for intermediate_mesh in _ual1_root.find_children("*", "MeshInstance3D", true, false):
		(intermediate_mesh as MeshInstance3D).visible = false

	# Stage one converts each parkour clip's pose/rest to the existing UAL1 rest pose.
	_retarget_to_ual1 = RetargetModifier3D.new()
	_retarget_to_ual1.name = "ParkourToUAL1Retarget"
	_retarget_to_ual1.profile = _make_profile(_source_skeleton)
	_source_skeleton.add_child(_retarget_to_ual1)
	_ual1_skeleton.reparent(_retarget_to_ual1, true)

	# Stage two is the same UAL1-to-player retarget relationship as the live controller.
	_retarget_modifier = RetargetModifier3D.new()
	_retarget_modifier.name = "UAL1ToPlayerRetarget"
	_retarget_modifier.profile = _make_profile(_ual1_skeleton)
	_ual1_skeleton.add_child(_retarget_modifier)
	_character_skeleton.reparent(_retarget_modifier, true)

	var preview_clip := imported_clip.duplicate(true) as Animation
	if index < 2:
		preview_clip.loop_mode = Animation.LOOP_LINEAR
	else:
		preview_clip.loop_mode = Animation.LOOP_NONE
	var preview_library := AnimationLibrary.new()
	var add_error := preview_library.add_animation(PREVIEW_CLIP, preview_clip)
	if add_error != OK:
		_fail("Could not create the isolated preview AnimationLibrary: %s" % error_string(add_error))
		_is_switching = false
		return
	var library_error := _source_player.add_animation_library(PREVIEW_LIBRARY, preview_library)
	if library_error != OK:
		_fail("Could not attach the isolated preview AnimationLibrary: %s" % error_string(library_error))
		_is_switching = false
		return

	# Let the modifier establish its rest-pose output before measuring animation changes.
	_source_player.stop()
	await get_tree().process_frame
	await get_tree().process_frame
	_baseline_poses.clear()
	for bone_index in range(_character_skeleton.get_bone_count()):
		_baseline_poses.append(_character_skeleton.get_bone_pose(bone_index))
	_frame_camera_to_character()
	_source_player.play(StringName("%s/%s" % [PREVIEW_LIBRARY, PREVIEW_CLIP]))
	_status.text = _make_status(index, _source_clip_name, "playing")
	_is_switching = false

func _clear_current_source() -> void:
	if _source_root == null:
		return
	if is_instance_valid(_character_skeleton) and is_instance_valid(_retarget_modifier):
		if _character_skeleton.get_parent() == _retarget_modifier:
			_character_skeleton.reparent(_character_armature, true)
	if is_instance_valid(_ual1_skeleton) and is_instance_valid(_retarget_to_ual1):
		if _ual1_skeleton.get_parent() == _retarget_to_ual1:
			_ual1_skeleton.reparent(_ual1_armature, true)
	if is_instance_valid(_source_root):
		_source_root.free()
	if is_instance_valid(_ual1_root):
		_ual1_root.free()
	_source_root = null
	_source_skeleton = null
	_source_player = null
	_ual1_root = null
	_ual1_skeleton = null
	_ual1_armature = null
	_retarget_modifier = null
	_retarget_to_ual1 = null

func _make_profile(source_skeleton: Skeleton3D) -> SkeletonProfile:
	var profile := SkeletonProfile.new()
	profile.bone_size = source_skeleton.get_bone_count()
	profile.root_bone = "root" if source_skeleton.find_bone("root") >= 0 else source_skeleton.get_bone_name(0)
	profile.scale_base_bone = "pelvis" if source_skeleton.find_bone("pelvis") >= 0 else profile.root_bone
	for bone_index in range(source_skeleton.get_bone_count()):
		var bone_name := source_skeleton.get_bone_name(bone_index)
		profile.set_bone_name(bone_index, bone_name)
		var parent_index := source_skeleton.get_bone_parent(bone_index)
		var parent_name: StringName = source_skeleton.get_bone_name(parent_index) if parent_index >= 0 else &""
		profile.set_bone_parent(bone_index, parent_name)
	return profile

func _make_status(index: int, clip_name: StringName, result: String) -> String:
	var shared_count := 0
	var extra_bones: Array[String] = []
	for source_bone in range(_source_skeleton.get_bone_count()):
		var bone_name := _source_skeleton.get_bone_name(source_bone)
		if _character_skeleton.find_bone(bone_name) >= 0:
			shared_count += 1
		else:
			extra_bones.append(bone_name)
	var extra_tracks: Array[String] = []
	var non_skeleton_tracks: Array[String] = []
	var clip := _source_player.get_animation(StringName("%s/%s" % [PREVIEW_LIBRARY, PREVIEW_CLIP]))
	for track_index in range(clip.get_track_count()):
		var path := String(clip.track_get_path(track_index))
		if not _is_source_bone_track(clip.track_get_path(track_index)):
			non_skeleton_tracks.append(path)
		for extra_bone in extra_bones:
			if path.ends_with(":" + extra_bone):
				extra_tracks.append(extra_bone)
	var summary := "%s | %s\nRetarget chain: parkour source -> UAL1 -> player (%d shared bones).\n" % [PREVIEW_NAMES[index], clip_name, shared_count]
	if extra_bones.is_empty():
		summary += "Unmatched source bones: none.\n"
	else:
		summary += "Unmatched source bone(s): %s; animated track(s): %s.\n" % [", ".join(extra_bones), ", ".join(extra_tracks) if not extra_tracks.is_empty() else "none"]
	if non_skeleton_tracks.is_empty():
		summary += "Root/node transform tracks: none.\n"
	else:
		summary += "Non-bone tracks (inspect for root motion): %s.\n" % ", ".join(non_skeleton_tracks)
	summary += "Pose check: %s.\n" % result
	summary += "1 Wall Run Left   2 Wall Run Right\n3 Wall Jump Left   4 Wall Jump Right\nEsc: Quit"
	return summary

func _validate_all_clips() -> void:
	for index in range(SOURCE_SCENES.size()):
		_select_animation(index)
		while _is_switching:
			await get_tree().process_frame
		await get_tree().create_timer(0.2).timeout
		var changed_bones := _count_changed_poses()
		var root_delta := _character.global_position.distance_to(_character_root_start)
		var visible_player_meshes := _count_visible_character_meshes()
		var outcome := "PASS" if changed_bones > 0 and root_delta < 0.001 and visible_player_meshes > 0 else "CHECK"
		print("PARKOUR_PREVIEW %s clip=%s shared_bones=%d/%d changed_target_bones=%d visible_player_meshes=%d/%d extra_bones=%s animated_extra_bones=%s source_to_ual1_rest_differences=%s non_bone_tracks=%s character_root_delta=%.6f result=%s" % [
			PREVIEW_NAMES[index],
			_source_clip_name,
			_count_shared_bones(),
			_character_skeleton.get_bone_count(),
			changed_bones,
			visible_player_meshes,
			_character_meshes.size(),
			_get_unmatched_bone_details(),
			_get_unmapped_animated_bones(),
			_get_rest_difference_summary(_source_skeleton, _ual1_skeleton),
			_get_non_skeleton_tracks(),
			root_delta,
			outcome,
		])
		_status.text = _make_status(index, _source_clip_name, "%s: %d animated player bones" % [outcome, changed_bones])
	if _character.global_position.distance_to(_character_root_start) >= 0.001:
		push_error("The preview animation moved the character root unexpectedly.")
	get_tree().quit()

func _count_changed_poses() -> int:
	var changed := 0
	var count := mini(_baseline_poses.size(), _character_skeleton.get_bone_count())
	for bone_index in range(count):
		if not _character_skeleton.get_bone_pose(bone_index).is_equal_approx(_baseline_poses[bone_index]):
			changed += 1
	return changed

func _count_shared_bones() -> int:
	var count := 0
	for bone_index in range(_source_skeleton.get_bone_count()):
		if _character_skeleton.find_bone(_source_skeleton.get_bone_name(bone_index)) >= 0:
			count += 1
	return count

func _count_visible_character_meshes() -> int:
	var count := 0
	for mesh in _character_meshes:
		if is_instance_valid(mesh) and mesh.is_visible_in_tree():
			count += 1
	return count

func _frame_camera_to_character() -> void:
	var has_bounds := false
	var world_bounds := AABB()
	for mesh_instance in _character_meshes:
		if not is_instance_valid(mesh_instance) or mesh_instance.mesh == null:
			continue
		var local_bounds := mesh_instance.get_aabb()
		for x in range(2):
			for y in range(2):
				for z in range(2):
					var corner := local_bounds.position + Vector3(
						local_bounds.size.x * float(x),
						local_bounds.size.y * float(y),
						local_bounds.size.z * float(z)
					)
					var world_corner := mesh_instance.global_transform * corner
					world_bounds = world_bounds.expand(world_corner) if has_bounds else AABB(world_corner, Vector3.ZERO)
					has_bounds = true
	var focus := world_bounds.get_center() if has_bounds else _character.global_position + Vector3.UP
	# The imported mannequin's mesh bounds are slightly asymmetric; offset the view target
	# toward its torso so the visible silhouette sits near the center of the viewport.
	focus += Vector3(0.16, 0.0, 0.0)
	_camera.global_position = focus + Vector3(0.15, 0.15, 3.9)
	_camera.fov = 34.0
	_camera.look_at(focus, Vector3.UP)

func _get_unmatched_bones() -> String:
	var names: Array[String] = []
	for bone_index in range(_source_skeleton.get_bone_count()):
		var bone_name := _source_skeleton.get_bone_name(bone_index)
		if _character_skeleton.find_bone(bone_name) < 0:
			names.append(bone_name)
	return ",".join(names)

func _get_unmatched_bone_details() -> String:
	var details: Array[String] = []
	for bone_index in range(_source_skeleton.get_bone_count()):
		var bone_name := _source_skeleton.get_bone_name(bone_index)
		if _character_skeleton.find_bone(bone_name) >= 0:
			continue
		var parent_index := _source_skeleton.get_bone_parent(bone_index)
		var parent_name := _source_skeleton.get_bone_name(parent_index) if parent_index >= 0 else "<root>"
		details.append("%s(parent=%s)" % [bone_name, parent_name])
	return ",".join(details)

func _get_rest_difference_summary(source: Skeleton3D, target: Skeleton3D) -> String:
	var shared := 0
	var different := 0
	var maximum_origin_delta := 0.0
	for source_index in range(source.get_bone_count()):
		var target_index := target.find_bone(source.get_bone_name(source_index))
		if target_index < 0:
			continue
		shared += 1
		var source_rest := source.get_bone_rest(source_index)
		var target_rest := target.get_bone_rest(target_index)
		if not source_rest.is_equal_approx(target_rest):
			different += 1
			maximum_origin_delta = maxf(maximum_origin_delta, source_rest.origin.distance_to(target_rest.origin))
	return "%d/%d max_local_origin_delta=%.6f" % [different, shared, maximum_origin_delta]

func _get_non_skeleton_tracks() -> String:
	var names: Array[String] = []
	var animation := _source_player.get_animation(_source_clip_name)
	for track_index in range(animation.get_track_count()):
		var node_path := animation.track_get_path(track_index)
		if not _is_source_bone_track(node_path):
			names.append(String(node_path))
	return ",".join(names)

func _get_unmapped_animated_bones() -> String:
	var names: Array[String] = []
	var animation := _source_player.get_animation(_source_clip_name)
	for bone_index in range(_source_skeleton.get_bone_count()):
		var bone_name := _source_skeleton.get_bone_name(bone_index)
		if _character_skeleton.find_bone(bone_name) >= 0:
			continue
		for track_index in range(animation.get_track_count()):
			if String(animation.track_get_path(track_index)).ends_with(":" + bone_name):
				names.append(bone_name)
				break
	return ",".join(names)

func _is_source_bone_track(node_path: NodePath) -> bool:
	return node_path.get_subname_count() == 1 and _source_skeleton.find_bone(node_path.get_subname(0)) >= 0

func _fail(message: String) -> void:
	push_error(message)
	_status.text = "PREVIEW ERROR\n" + message
