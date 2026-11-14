extends Node3D
## Isolated first-stage test: original KinemIQ rig -> UAL1 rig only.

const UAL1_SCENE: PackedScene = preload("res://assets/animations/Universal Animation Library[Standard]/Unreal-Godot/UAL1_Standard.glb")
const SOURCE_SCENES: Array[PackedScene] = [
	preload("res://assets/animations/Wall_Parkour/Move_-_wall_run_left.glb"),
	preload("res://assets/animations/Wall_Parkour/Move_-_wall_run_right.glb"),
	preload("res://assets/animations/Wall_Parkour/Jump_-_off_a_wall_left.glb"),
	preload("res://assets/animations/Wall_Parkour/Jump_-_off_a_wall_right.glb"),
]
const CLIP_LABELS: Array[String] = ["Wall Run Left", "Wall Run Right", "Wall Jump Left", "Wall Jump Right"]
const SOURCE_X := -1.25
const TARGET_X := 1.25

@onready var _camera: Camera3D = $Camera3D
@onready var _status: Label = $UI/Status

var _source_root: Node3D
var _source_skeleton: Skeleton3D
var _source_player: AnimationPlayer
var _current_clip: Animation
var _ual1_player: AnimationPlayer
var _source_meshes: Array[MeshInstance3D] = []
var _ual1_root: Node3D
var _ual1_skeleton: Skeleton3D
var _ual1_meshes: Array[MeshInstance3D] = []
var _modifier: RetargetModifier3D
var _ual1_original_parent: Node3D
var _is_switching := false

func _ready() -> void:
	_camera.look_at(Vector3(0.0, 1.05, 0.0), Vector3.UP)
	_select_clip(0)

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode >= KEY_1 and event.keycode <= KEY_4:
		_select_clip(event.keycode - KEY_1)
	elif event.keycode == KEY_G and is_instance_valid(_modifier):
		_modifier.use_global_pose = not _modifier.use_global_pose
		print("FIRST_STAGE_MODE use_global_pose=%s" % str(_modifier.use_global_pose))
	elif event.keycode == KEY_H and is_instance_valid(_source_player) and _current_clip != null:
		_source_player.seek(_current_clip.length * 0.5, true)
		_source_player.pause()
		print("FIRST_STAGE_HOLD clip_midpoint=%.3f" % (_current_clip.length * 0.5))
	elif event.keycode == KEY_SPACE and is_instance_valid(_source_player):
		if _source_player.is_playing():
			_source_player.pause()
		else:
			_source_player.play()
	elif event.keycode == KEY_ESCAPE:
		get_tree().quit()

func _select_clip(index: int) -> void:
	if _is_switching or index < 0 or index >= SOURCE_SCENES.size():
		return
	_is_switching = true
	_clear_pair()
	_source_root = SOURCE_SCENES[index].instantiate() as Node3D
	_ual1_root = UAL1_SCENE.instantiate() as Node3D
	if _source_root == null or _ual1_root == null:
		_fail("Could not instantiate the source or UAL1 scene.")
		_is_switching = false
		return
	_source_root.name = "KinemIQ_Original_Visible"
	_source_root.position.x = SOURCE_X
	_ual1_root.name = "UAL1_Retargeted_Visible"
	_ual1_root.position.x = TARGET_X
	$PreviewRoot.add_child(_source_root)
	$PreviewRoot.add_child(_ual1_root)
	_source_skeleton = _source_root.find_child("Skeleton3D", true, false) as Skeleton3D
	_source_player = _source_root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_ual1_player = _ual1_root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_ual1_skeleton = _ual1_root.get_node_or_null("Armature/Skeleton3D") as Skeleton3D
	if _source_skeleton == null or _source_player == null or _ual1_skeleton == null:
		_fail("A source/UAL1 Skeleton3D or source AnimationPlayer is missing.")
		_is_switching = false
		return
	if _ual1_player != null:
		_ual1_player.stop()
		print("FIRST_STAGE_TARGET_PLAYER playing=%s autoplay=%s current=%s" % [str(_ual1_player.is_playing()), str(_ual1_player.autoplay), str(_ual1_player.current_animation)])
	_source_meshes = _collect_meshes(_source_root)
	_ual1_meshes = _collect_meshes(_ual1_root)
	if _source_meshes.is_empty() or _ual1_meshes.is_empty():
		_fail("The KinemIQ and UAL1 scenes must both include a visible mesh.")
		_is_switching = false
		return
	
	var clip_name: StringName = _source_player.get_animation_list()[0]
	var imported_clip := _source_player.get_animation(clip_name)
	if imported_clip == null:
		_fail("The KinemIQ scene has no loadable animation.")
		_is_switching = false
		return
	var clip := imported_clip.duplicate(true) as Animation
	_current_clip = clip
	clip.loop_mode = Animation.LOOP_LINEAR if index < 2 else Animation.LOOP_NONE
	var library := AnimationLibrary.new()
	if library.add_animation(&"KinemIQ", clip) != OK or _source_player.add_animation_library(&"first_stage", library) != OK:
		_fail("Could not install the source clip under the isolated first_stage library.")
		_is_switching = false
		return

	# Match the existing implementation: profile is built from the KinemIQ/source rig;
	# the modifier is its child, and UAL1's Skeleton3D is the modifier's child target.
	_modifier = RetargetModifier3D.new()
	_modifier.name = "KinemIQToUAL1_RetargetModifier"
	_modifier.profile = _make_profile(_source_skeleton)
	_modifier.use_global_pose = false
	_source_skeleton.add_child(_modifier)
	_ual1_original_parent = _ual1_skeleton.get_parent() as Node3D
	_ual1_skeleton.reparent(_modifier, true)
	
	# The imported UAL1 mesh is a sibling of its Skeleton3D. Repair its runtime path
	# after reparenting so it remains skinned to the target skeleton in this test only.
	for mesh in _ual1_meshes:
		mesh.skeleton = mesh.get_path_to(_ual1_skeleton)
	
	_source_player.stop()
	await get_tree().process_frame
	await get_tree().process_frame
	_log_mapping_and_rest(index, clip_name, clip)
	var target_baseline: Array[Transform3D] = []
	for target_bone in range(_ual1_skeleton.get_bone_count()):
		target_baseline.append(_ual1_skeleton.get_bone_pose(target_bone))
	_source_player.play(StringName("first_stage/KinemIQ"))
	_status.text = "%s  |  KinemIQ -> UAL1 only\nLEFT: original KinemIQ   RIGHT: retargeted UAL1\n1-4 select   Space pause/play   Esc quit" % CLIP_LABELS[index]
	await _probe_clip(index, clip_name, clip, target_baseline)
	_is_switching = false

func _make_profile(source: Skeleton3D) -> SkeletonProfile:
	var profile := SkeletonProfile.new()
	profile.bone_size = source.get_bone_count()
	profile.root_bone = "root" if source.find_bone("root") >= 0 else source.get_bone_name(0)
	profile.scale_base_bone = "pelvis" if source.find_bone("pelvis") >= 0 else profile.root_bone
	for bone_index in range(source.get_bone_count()):
		var bone_name := source.get_bone_name(bone_index)
		profile.set_bone_name(bone_index, bone_name)
		var parent_index := source.get_bone_parent(bone_index)
		var parent_name: StringName = source.get_bone_name(parent_index) if parent_index >= 0 else &""
		profile.set_bone_parent(bone_index, parent_name)
	return profile

func _log_mapping_and_rest(index: int, clip_name: StringName, clip: Animation) -> void:
	var shared := 0
	var missing_target: Array[String] = []
	var hierarchy_mismatches: Array[String] = []
	var max_local_origin_delta := 0.0
	var max_local_rotation_delta := 0.0
	var max_global_origin_delta := 0.0
	var max_local_rotation_bone := ""
	var max_local_origin_bone := ""
	var max_global_origin_bone := ""
	for source_index in range(_source_skeleton.get_bone_count()):
		var bone_name := _source_skeleton.get_bone_name(source_index)
		var target_index := _ual1_skeleton.find_bone(bone_name)
		if target_index < 0:
			missing_target.append(bone_name)
			continue
		shared += 1
		var source_parent := _source_skeleton.get_bone_parent(source_index)
		var target_parent := _ual1_skeleton.get_bone_parent(target_index)
		var source_parent_name := String(_source_skeleton.get_bone_name(source_parent)) if source_parent >= 0 else "<root>"
		var target_parent_name := String(_ual1_skeleton.get_bone_name(target_parent)) if target_parent >= 0 else "<root>"
		if source_parent_name != target_parent_name:
			hierarchy_mismatches.append("%s:%s!=%s" % [bone_name, source_parent_name, target_parent_name])
		var source_rest := _source_skeleton.get_bone_rest(source_index)
		var target_rest := _ual1_skeleton.get_bone_rest(target_index)
		var local_origin_delta := source_rest.origin.distance_to(target_rest.origin)
		var local_rotation_delta := source_rest.basis.get_rotation_quaternion().angle_to(target_rest.basis.get_rotation_quaternion())
		if local_origin_delta > max_local_origin_delta:
			max_local_origin_delta = local_origin_delta
			max_local_origin_bone = String(bone_name)
		if local_rotation_delta > max_local_rotation_delta:
			max_local_rotation_delta = local_rotation_delta
			max_local_rotation_bone = String(bone_name)
		var source_global_rest := _source_skeleton.get_bone_global_rest(source_index)
		var target_global_rest := _ual1_skeleton.get_bone_global_rest(target_index)
		var global_origin_delta := source_global_rest.origin.distance_to(target_global_rest.origin)
		if global_origin_delta > max_global_origin_delta:
			max_global_origin_delta = global_origin_delta
			max_global_origin_bone = String(bone_name)
	var pelvis_track_summary := _pelvis_track_summary(clip)
	print("FIRST_STAGE clip=%s name=%s source_bones=%d target_bones=%d shared=%d missing_target=%s hierarchy_mismatches=%s profile_bones=%d profile_root=%s profile_scale_base=%s use_global_pose=%s modifier_active=%s max_rest_local_origin_delta=%.6f local_origin_bone=%s max_rest_local_rotation_delta_deg=%.3f local_rotation_bone=%s max_rest_global_origin_delta=%.6f global_origin_bone=%s pelvis_track=%s" % [
		CLIP_LABELS[index], clip_name, _source_skeleton.get_bone_count(), _ual1_skeleton.get_bone_count(), shared,
		",".join(missing_target), ",".join(hierarchy_mismatches), _modifier.profile.bone_size,
		_modifier.profile.root_bone, _modifier.profile.scale_base_bone, str(_modifier.use_global_pose),
		str(_modifier.active), max_local_origin_delta, max_local_origin_bone, rad_to_deg(max_local_rotation_delta),
		max_local_rotation_bone, max_global_origin_delta, max_global_origin_bone, pelvis_track_summary
	])
	print("FIRST_STAGE_TRANSFORMS clip=%s source_skeleton_global=%s target_skeleton_global=%s source_parent=%s target_parent=%s target_mesh_skeleton_path=%s" % [
		CLIP_LABELS[index], str(_source_skeleton.global_transform), str(_ual1_skeleton.global_transform),
		str(_source_skeleton.get_parent().get_path()), str(_ual1_skeleton.get_parent().get_path()),
		str(_ual1_meshes[0].skeleton)
	])

func _probe_clip(index: int, clip_name: StringName, clip: Animation, target_baseline: Array[Transform3D]) -> void:
	var source_pelvis := _source_skeleton.find_bone("pelvis")
	var target_pelvis := _ual1_skeleton.find_bone("pelvis")
	if source_pelvis < 0 or target_pelvis < 0:
		return
	var sample_times := [0.0, clip.length * 0.25, clip.length * 0.5, clip.length * 0.75, clip.length]
	for sample_time in sample_times:
		_source_player.seek(sample_time, true)
		await get_tree().process_frame
		await get_tree().process_frame
		var source_pose := _source_skeleton.get_bone_pose(source_pelvis)
		var target_pose := _ual1_skeleton.get_bone_pose(target_pelvis)
		var expected_target_pose := _expected_local_retarget_pose(source_pelvis, target_pelvis, source_pose)
		var max_pose_origin_error := 0.0
		var max_pose_rotation_error := 0.0
		var max_global_delta_origin_error := 0.0
		var max_global_delta_rotation_error := 0.0
		var changed_target_bones := 0
		var largest_bone_errors: Array[String] = []
		for source_bone in range(_source_skeleton.get_bone_count()):
			var bone_name := _source_skeleton.get_bone_name(source_bone)
			var target_bone := _ual1_skeleton.find_bone(bone_name)
			if target_bone < 0:
				continue
			var src_pose := _source_skeleton.get_bone_pose(source_bone)
			var dst_pose := _ual1_skeleton.get_bone_pose(target_bone)
			var expected_pose := _expected_local_retarget_pose(source_bone, target_bone, src_pose)
			var origin_error := expected_pose.origin.distance_to(dst_pose.origin)
			var rotation_error := expected_pose.basis.get_rotation_quaternion().angle_to(dst_pose.basis.get_rotation_quaternion())
			max_pose_origin_error = maxf(max_pose_origin_error, origin_error)
			max_pose_rotation_error = maxf(max_pose_rotation_error, rotation_error)
			var src_global_rest := _source_skeleton.get_bone_global_rest(source_bone)
			var dst_global_rest := _ual1_skeleton.get_bone_global_rest(target_bone)
			var src_global_delta := src_global_rest.affine_inverse() * _source_skeleton.get_bone_global_pose(source_bone)
			var dst_global_delta := dst_global_rest.affine_inverse() * _ual1_skeleton.get_bone_global_pose(target_bone)
			max_global_delta_origin_error = maxf(max_global_delta_origin_error, src_global_delta.origin.distance_to(dst_global_delta.origin))
			max_global_delta_rotation_error = maxf(max_global_delta_rotation_error, src_global_delta.basis.get_rotation_quaternion().angle_to(dst_global_delta.basis.get_rotation_quaternion()))
			if origin_error > 0.001 or rad_to_deg(rotation_error) > 5.0:
				largest_bone_errors.append("%s(pos=%.4f,rot=%.2fdeg)" % [bone_name, origin_error, rad_to_deg(rotation_error)])
			if not dst_pose.is_equal_approx(target_baseline[target_bone]):
				changed_target_bones += 1
		print("FIRST_STAGE_POSE clip=%s name=%s t=%.3f changed_target_bones=%d/%d max_pose_origin_error=%.6f max_pose_rotation_error_deg=%.4f max_global_delta_origin_error=%.6f max_global_delta_rotation_error_deg=%.4f pelvis_source=%s pelvis_target=%s pelvis_expected_target=%s pelvis_tracks=%s" % [
			CLIP_LABELS[index], clip_name, sample_time, changed_target_bones, _ual1_skeleton.get_bone_count(),
			max_pose_origin_error, rad_to_deg(max_pose_rotation_error), max_global_delta_origin_error,
			rad_to_deg(max_global_delta_rotation_error), str(source_pose.origin),
			str(target_pose.origin), str(expected_target_pose.origin), _pelvis_track_summary(clip)
		])
		print("FIRST_STAGE_BONE_ERRORS clip=%s t=%.3f mismatches=%s" % [CLIP_LABELS[index], sample_time, ",".join(largest_bone_errors)])
	_source_player.play(StringName("first_stage/KinemIQ"))

func _expected_local_retarget_pose(source_bone: int, target_bone: int, source_pose: Transform3D) -> Transform3D:
	var source_parent := _source_skeleton.get_bone_parent(source_bone)
	var target_parent := _ual1_skeleton.get_bone_parent(target_bone)
	var source_parent_rest := _source_skeleton.get_bone_global_rest(source_parent) if source_parent >= 0 else Transform3D.IDENTITY
	var target_parent_rest := _ual1_skeleton.get_bone_global_rest(target_parent) if target_parent >= 0 else Transform3D.IDENTITY
	var source_rest := _source_skeleton.get_bone_rest(source_bone)
	var target_rest := _ual1_skeleton.get_bone_rest(target_bone)
	var pre_basis := target_parent_rest.basis.inverse() * source_parent_rest.basis
	var post_basis := source_rest.basis.inverse() * source_parent_rest.basis.inverse() * target_parent_rest.basis * target_rest.basis
	var expected := Transform3D(pre_basis * source_pose.basis * post_basis, Vector3.ZERO)
	expected.origin = target_parent_rest.basis.inverse() * (source_parent_rest.basis * (source_pose.origin - source_rest.origin)) + target_rest.origin
	return expected

func _pelvis_track_summary(animation: Animation) -> String:
	var tracks: Array[String] = []
	for track_index in range(animation.get_track_count()):
		var track_path := String(animation.track_get_path(track_index))
		if track_path.ends_with(":pelvis"):
			var track_type := animation.track_get_type(track_index)
			var first_value: Variant = animation.track_get_key_value(track_index, 0) if animation.track_get_key_count(track_index) > 0 else null
			var last_value: Variant = animation.track_get_key_value(track_index, animation.track_get_key_count(track_index) - 1) if animation.track_get_key_count(track_index) > 0 else null
			tracks.append("%s(type=%d,first=%s,last=%s)" % [track_path, track_type, str(first_value), str(last_value)])
	return ";".join(tracks)

func _collect_meshes(root: Node) -> Array[MeshInstance3D]:
	var meshes: Array[MeshInstance3D] = []
	for node in root.find_children("*", "MeshInstance3D", true, false):
		meshes.append(node as MeshInstance3D)
	return meshes

func _clear_pair() -> void:
	if is_instance_valid(_ual1_skeleton) and is_instance_valid(_ual1_original_parent):
		if _ual1_skeleton.get_parent() == _modifier:
			_ual1_skeleton.reparent(_ual1_original_parent, true)
	if is_instance_valid(_source_root):
		_source_root.free()
	if is_instance_valid(_ual1_root):
		_ual1_root.free()
	_source_root = null
	_source_skeleton = null
	_source_player = null
	_current_clip = null
	_ual1_player = null
	_source_meshes.clear()
	_ual1_root = null
	_ual1_skeleton = null
	_ual1_meshes.clear()
	_modifier = null
	_ual1_original_parent = null

func _fail(message: String) -> void:
	push_error(message)
	_status.text = "FIRST STAGE ERROR\n" + message
