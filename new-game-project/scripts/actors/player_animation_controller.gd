class_name PlayerAnimationController
extends Node3D
## Visual-only movement animation and runtime skeleton retargeting for the player.

@export var character_scene: PackedScene
@export var animation_source_scene: PackedScene
@export var movement_path: NodePath = NodePath("..")
@export_range(-180.0, 180.0, 1.0) var visual_yaw_offset_degrees: float = 180.0
@export_range(0.0, 1.0, 0.01) var jog_speed_fraction: float = 0.78
@export_range(0.0, 1.0, 0.01) var sprint_speed_fraction: float = 0.82
@export_range(0.0, 1.0, 0.01) var transition_fade_seconds: float = 0.12
@export_range(0.05, 1.0, 0.01) var jump_start_duration: float = 0.28
@export_range(0.05, 1.5, 0.01) var landing_animation_duration: float = 0.45
@export_range(1.0, 4.0, 0.05) var roll_playback_speed: float = 2.0
@export_range(0.1, 1.5, 0.01) var roll_animation_duration: float = 0.75

const UAL2_ANIMATION_SOURCE: String = "res://assets/animations/Universal Animation Library 2[Standard]/Unreal-Godot/UAL2_Standard.glb"
const UAL2_LIBRARY_NAME: StringName = &"ual2"
const UAL2_WALL_JUMP_CLIP: StringName = &"NinjaJump_Start"
const UAL2_WALL_JUMP_PATH: StringName = &"ual2/NinjaJump_Start"
const STATE_GROUND: StringName = &"Ground"
const STATE_JUMP_START: StringName = &"Jump_Start"
const STATE_JUMP: StringName = &"Jump"
const STATE_JUMP_LAND: StringName = &"Jump_Land"
const STATE_ROLL: StringName = &"Roll"
const STATE_WALL_RUN: StringName = &"Wall_Run"
const STATE_WALL_JUMP: StringName = &"Wall_Jump"

var _movement: CharacterMovement
var _animation_tree: AnimationTree
var _playback: AnimationNodeStateMachinePlayback
var _was_airborne: bool = false
var _has_grounded_once: bool = false
var _jump_start_elapsed: float = 0.0
var _landing_elapsed: float = 0.0
var _roll_elapsed: float = 0.0
var _wall_jump_animation: StringName = &"Jump_Start"
var _wall_jump_pending: bool = false
var _wall_jump_animation_active: bool = false
var _wall_jump_elapsed: float = 0.0
var _wall_jump_duration: float = 0.0

func _ready() -> void:
	_movement = get_node_or_null(movement_path) as CharacterMovement
	if _movement == null or character_scene == null or animation_source_scene == null:
		push_error("PlayerAnimationController needs CharacterMovement and both imported Quaternius scenes.")
		return
	if not _movement.wall_jump_started.is_connected(_on_wall_jump_started):
		_movement.wall_jump_started.connect(_on_wall_jump_started)

	# The imported Quaternius character faces +Z; the controller's forward is -Z.
	rotation.y = deg_to_rad(visual_yaw_offset_degrees)
	var character_root := character_scene.instantiate() as Node3D
	character_root.name = "CharacterModel"
	add_child(character_root)
	var animation_root := animation_source_scene.instantiate() as Node3D
	animation_root.name = "AnimationSource"
	add_child(animation_root)

	var source_skeleton := animation_root.get_node_or_null("Armature/Skeleton3D") as Skeleton3D
	var target_skeleton := character_root.get_node_or_null("Armature/Skeleton3D") as Skeleton3D
	var source_player := animation_root.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if source_skeleton == null or target_skeleton == null or source_player == null:
		push_error("Quaternius character or UAL animation scene is missing its expected skeleton/player nodes.")
		return
	if _register_ual2_wall_jump(source_player):
		_wall_jump_animation = UAL2_WALL_JUMP_PATH
	else:
		push_warning("UAL2 NinjaJump_Start could not be registered; wall jumps will use the existing Jump_Start clip.")
	var wall_jump_clip := source_player.get_animation(_wall_jump_animation)
	if wall_jump_clip != null:
		_wall_jump_duration = wall_jump_clip.length

	# Keep the animation rig as an invisible pose source. The target model remains visible.
	var source_mesh := source_skeleton.get_node_or_null("Mannequin") as MeshInstance3D
	if source_mesh != null:
		source_mesh.visible = false

	# RetargetModifier3D maps these identically named bones while accounting for their
	# different rest transforms. Both imported source assets remain unchanged.
	var retarget_modifier := RetargetModifier3D.new()
	retarget_modifier.name = "RetargetModifier3D"
	retarget_modifier.profile = _make_matching_skeleton_profile(source_skeleton)
	source_skeleton.add_child(retarget_modifier)
	target_skeleton.reparent(retarget_modifier, true)

	_setup_animation_tree()
	if _playback != null:
		_playback.start(STATE_GROUND)

func _physics_process(_delta: float) -> void:
	if _playback == null or _movement == null:
		return

	var current_state := _playback.get_current_node()
	var grounded := _movement.is_on_floor()
	if not _has_grounded_once:
		if not grounded:
			return
		_has_grounded_once = true
	if _movement.movement_mode == CharacterMovement.MovementMode.DASH:
		_wall_jump_pending = false
		_wall_jump_animation_active = false
		if current_state != STATE_ROLL:
			_roll_elapsed = 0.0
			_playback.travel(STATE_ROLL)
		else:
			_roll_elapsed += _delta
		if not grounded:
			_was_airborne = true
		return
	if _wall_jump_pending:
		_wall_jump_pending = false
		_wall_jump_animation_active = true
		_wall_jump_elapsed = 0.0
		_was_airborne = true
		_jump_start_elapsed = 0.0
		_playback.travel(STATE_WALL_JUMP)
		return
	if _wall_jump_animation_active:
		if grounded:
			_wall_jump_animation_active = false
		else:
			_wall_jump_elapsed += _delta
			if _wall_jump_elapsed >= _wall_jump_duration:
				_wall_jump_animation_active = false
				_playback.travel(STATE_JUMP)
			# Keep ordinary Jump_Start logic from interrupting Wall_Jump or its exit.
			return
	if _movement.movement_mode == CharacterMovement.MovementMode.WALL_RUN:
		_was_airborne = true
		if current_state != STATE_WALL_RUN:
			_playback.travel(STATE_WALL_RUN)
		return

	if not grounded:
		_was_airborne = true
		if current_state == STATE_WALL_JUMP:
			return
		if current_state == STATE_JUMP_START:
			_jump_start_elapsed += _delta
			if _jump_start_elapsed >= jump_start_duration:
				_playback.travel(STATE_JUMP)
			return
		if current_state == STATE_JUMP:
			return
		if _movement.velocity.y > 0.0:
			_jump_start_elapsed = 0.0
			_playback.travel(STATE_JUMP_START)
		else:
			_playback.travel(STATE_JUMP)
		return

	if _was_airborne:
		_was_airborne = false
		_landing_elapsed = 0.0
		_playback.travel(STATE_JUMP_LAND)
		return
	if current_state == STATE_JUMP_LAND:
		_landing_elapsed += _delta
		if _landing_elapsed >= landing_animation_duration:
			_playback.travel(STATE_GROUND)
		return
	if current_state == STATE_ROLL:
		_roll_elapsed += _delta
		if _roll_elapsed >= roll_animation_duration:
			_playback.travel(STATE_GROUND)
		return

	_animation_tree.set("parameters/Ground/blend_position", _get_ground_blend_position())
	if current_state != STATE_GROUND:
		_playback.travel(STATE_GROUND)

func _get_ground_blend_position() -> float:
	var planar_speed := Vector2(_movement.velocity.x, _movement.velocity.z).length()
	if planar_speed <= 0.1:
		return 0.0
	if not _movement.is_sprint_active():
		return 0.33
	var speed_fraction := planar_speed / maxf(_movement.sprint_speed, 0.01)
	return 1.0 if speed_fraction >= sprint_speed_fraction else jog_speed_fraction

func _on_wall_jump_started() -> void:
	_wall_jump_pending = true

func _register_ual2_wall_jump(source_player: AnimationPlayer) -> bool:
	if source_player.has_animation(UAL2_WALL_JUMP_PATH):
		return true
	if source_player.has_animation_library(UAL2_LIBRARY_NAME):
		push_error("AnimationPlayer already has a 'ual2' library without the expected wall-jump clip.")
		return false
	var source_scene := load(UAL2_ANIMATION_SOURCE) as PackedScene
	if source_scene == null:
		push_error("Could not load the UAL2 standard animation scene.")
		return false
	var source_instance: Node = source_scene.instantiate()
	var ual2_player := source_instance.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ual2_player == null or not ual2_player.has_animation(UAL2_WALL_JUMP_CLIP):
		source_instance.free()
		push_error("UAL2 source is missing its AnimationPlayer or NinjaJump_Start clip.")
		return false
	var library := AnimationLibrary.new()
	var clip := ual2_player.get_animation(UAL2_WALL_JUMP_CLIP)
	var clip_error: Error = library.add_animation(UAL2_WALL_JUMP_CLIP, clip)
	if clip_error != OK:
		source_instance.free()
		push_error("Could not add UAL2 NinjaJump_Start to the animation library: %s" % error_string(clip_error))
		return false
	var library_error: Error = source_player.add_animation_library(UAL2_LIBRARY_NAME, library)
	source_instance.free()
	if library_error != OK:
		push_error("Could not attach the UAL2 animation library to the existing UAL1 AnimationPlayer: %s" % error_string(library_error))
		return false
	return source_player.has_animation(UAL2_WALL_JUMP_PATH)

func _make_matching_skeleton_profile(source_skeleton: Skeleton3D) -> SkeletonProfile:
	var profile := SkeletonProfile.new()
	profile.bone_size = source_skeleton.get_bone_count()
	profile.root_bone = "root"
	profile.scale_base_bone = "pelvis"
	for bone_index in range(source_skeleton.get_bone_count()):
		var bone_name := source_skeleton.get_bone_name(bone_index)
		profile.set_bone_name(bone_index, bone_name)
		var parent_index := source_skeleton.get_bone_parent(bone_index)
		var parent_name: StringName = source_skeleton.get_bone_name(parent_index) if parent_index >= 0 else &""
		profile.set_bone_parent(bone_index, parent_name)
	return profile

func _setup_animation_tree() -> void:
	var state_machine := AnimationNodeStateMachine.new()
	var ground_blend := AnimationNodeBlendSpace1D.new()
	ground_blend.add_blend_point(_animation_node("Idle"), 0.0)
	ground_blend.add_blend_point(_animation_node("Walk"), 0.33)
	ground_blend.add_blend_point(_animation_node("Jog_Fwd"), jog_speed_fraction)
	ground_blend.add_blend_point(_animation_node("Sprint"), 1.0)
	state_machine.add_node(STATE_GROUND, ground_blend)
	state_machine.add_node(STATE_JUMP_START, _animation_node("Jump_Start"))
	state_machine.add_node(STATE_JUMP, _animation_node("Jump"))
	state_machine.add_node(STATE_JUMP_LAND, _animation_node("Jump_Land"))
	# No dedicated wall-run clip is present in UAL1_Standard.glb; use forward jog as a placeholder.
	state_machine.add_node(STATE_WALL_RUN, _animation_node("Jog_Fwd"))
	state_machine.add_node(STATE_WALL_JUMP, _animation_node(_wall_jump_animation))
	var roll_tree := AnimationNodeBlendTree.new()
	var roll_time_scale := AnimationNodeTimeScale.new()
	roll_tree.add_node("RollAnimation", _animation_node("Roll"), Vector2(-180.0, 0.0))
	roll_tree.add_node("RollTimeScale", roll_time_scale, Vector2(0.0, 0.0))
	roll_tree.connect_node("RollTimeScale", 0, "RollAnimation")
	roll_tree.connect_node("output", 0, "RollTimeScale")
	state_machine.add_node(STATE_ROLL, roll_tree)

	var states: Array[StringName] = [STATE_GROUND, STATE_JUMP_START, STATE_JUMP, STATE_JUMP_LAND, STATE_ROLL, STATE_WALL_RUN, STATE_WALL_JUMP]
	for from_state in states:
		for to_state in states:
			if from_state == to_state:
				continue
			var transition := AnimationNodeStateMachineTransition.new()
			transition.xfade_time = 0.0 if to_state == STATE_ROLL else transition_fade_seconds
			if (from_state == STATE_JUMP_START and to_state == STATE_JUMP) \
				or (from_state == STATE_JUMP_LAND and to_state == STATE_GROUND):
				transition.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
			elif from_state == STATE_WALL_JUMP and to_state == STATE_JUMP:
				# The imported clip's length is tracked by this controller; avoid premature auto-advance.
				transition.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED
			elif from_state == STATE_ROLL and to_state == STATE_GROUND:
				# The controller exits Roll after its scaled playback duration.
				transition.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED
			state_machine.add_transition(from_state, to_state, transition)

	_animation_tree = AnimationTree.new()
	_animation_tree.name = "AnimationTree"
	_animation_tree.anim_player = NodePath("../AnimationSource/AnimationPlayer")
	_animation_tree.tree_root = state_machine
	add_child(_animation_tree)
	_animation_tree.set("parameters/Roll/RollTimeScale/scale", roll_playback_speed)
	_animation_tree.active = true
	_playback = _animation_tree.get("parameters/playback") as AnimationNodeStateMachinePlayback

func _animation_node(animation_name: StringName) -> AnimationNodeAnimation:
	var animation_node := AnimationNodeAnimation.new()
	animation_node.animation = animation_name
	return animation_node
