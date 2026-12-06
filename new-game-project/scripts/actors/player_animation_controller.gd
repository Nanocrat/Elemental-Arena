class_name PlayerAnimationController
extends Node3D
## Visual-only movement animation and runtime skeleton retargeting for the player.

@export var character_scene: PackedScene
@export var animation_source_scene: PackedScene
@export var movement_path: NodePath = NodePath("..")
@export var ability_controller_path: NodePath = NodePath("../AbilityController")
@export var health_path: NodePath = NodePath("../HealthComponent")
@export_range(0.5, 4.0, 0.05) var default_cast_speed: float = 1.7
@export_range(0.5, 4.0, 0.05) var hit_reaction_speed: float = 1.4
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
## Extra UAL2 clips copied into the UAL1 player so abilities can reference "ual2/<clip>".
const UAL2_EXTRA_CLIPS: Array[StringName] = [&"NinjaJump_Start", &"Melee_Hook", &"OverhandThrow", &"Hit_Knockback"]
const UPPER_BODY_ROOT_BONE: StringName = &"spine_01"
const HIT_ANIMATION: StringName = &"Hit_Chest"
const DEATH_ANIMATION: StringName = &"Death01"
const STATE_DEATH: StringName = &"Death"
const LOCOMOTION_PATH: String = "parameters/Locomotion/"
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
var _source_player: AnimationPlayer
var _source_skeleton: Skeleton3D
var _action_clip: AnimationNodeAnimation
var _dead: bool = false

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
	_source_player = source_player
	_source_skeleton = source_skeleton
	if _register_ual2_clips(source_player):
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

	var death_clip := source_player.get_animation(DEATH_ANIMATION)
	if death_clip != null:
		death_clip.loop_mode = Animation.LOOP_NONE
	_setup_animation_tree()
	if _playback != null:
		_playback.start(STATE_GROUND)
	_connect_combat_signals()

func _physics_process(_delta: float) -> void:
	if _playback == null or _movement == null or _dead:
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

	_animation_tree.set(LOCOMOTION_PATH + "Ground/blend_position", _get_ground_blend_position())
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

func _register_ual2_clips(source_player: AnimationPlayer) -> bool:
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
	if ual2_player == null:
		source_instance.free()
		push_error("UAL2 source is missing its AnimationPlayer.")
		return false
	var library := AnimationLibrary.new()
	for clip_name in UAL2_EXTRA_CLIPS:
		if not ual2_player.has_animation(clip_name):
			push_warning("UAL2 source is missing clip '%s'." % clip_name)
			continue
		var clip_error: Error = library.add_animation(clip_name, ual2_player.get_animation(clip_name))
		if clip_error != OK:
			push_warning("Could not add UAL2 clip '%s': %s" % [clip_name, error_string(clip_error)])
	var library_error: Error = source_player.add_animation_library(UAL2_LIBRARY_NAME, library)
	source_instance.free()
	if library_error != OK:
		push_error("Could not attach the UAL2 animation library to the existing UAL1 AnimationPlayer: %s" % error_string(library_error))
		return false
	return source_player.has_animation(UAL2_WALL_JUMP_PATH)

## Plays a one-shot upper-body animation over locomotion (attacks, casts, hit reactions).
func play_action(animation_name: StringName, speed: float = 1.0) -> bool:
	if _animation_tree == null or _dead or _source_player == null:
		return false
	if not _source_player.has_animation(animation_name):
		push_warning("Action animation '%s' not found." % animation_name)
		return false
	_action_clip.animation = animation_name
	_animation_tree.set("parameters/ActionSpeed/scale", maxf(speed, 0.05))
	_animation_tree.set("parameters/Action/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	return true

func play_death() -> void:
	if _playback == null or _dead:
		return
	_animation_tree.set("parameters/Action/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
	_dead = true
	_playback.travel(STATE_DEATH)

func is_dead() -> bool:
	return _dead

func _connect_combat_signals() -> void:
	var ability_controller := get_node_or_null(ability_controller_path) as AbilityController
	if ability_controller != null:
		ability_controller.ability_started.connect(_on_ability_started)
	var health := get_node_or_null(health_path) as HealthComponent
	if health != null:
		health.damaged.connect(_on_damaged)
		health.depleted.connect(play_death)

func _on_ability_started(ability: AbilityDefinition) -> void:
	if ability == null:
		return
	var clip := ability.cast_animation
	if clip.is_empty():
		clip = &"Spell_Simple_Shoot"
	var speed := ability.cast_animation_speed if ability.cast_animation_speed > 0.0 else default_cast_speed
	play_action(clip, speed)

func _on_damaged(_amount: float, _source: Node) -> void:
	if _animation_tree == null:
		return
	# Don't let every chip of damage cancel the fighter's own attack animation.
	if bool(_animation_tree.get("parameters/Action/active")) and _action_clip.animation != HIT_ANIMATION:
		return
	play_action(HIT_ANIMATION, hit_reaction_speed)

func _upper_body_bone_names() -> Array[StringName]:
	var names: Array[StringName] = []
	if _source_skeleton == null:
		return names
	var root_index := _source_skeleton.find_bone(UPPER_BODY_ROOT_BONE)
	if root_index < 0:
		return names
	for bone_index in range(_source_skeleton.get_bone_count()):
		var current := bone_index
		while current >= 0 and current != root_index:
			current = _source_skeleton.get_bone_parent(current)
		if current == root_index:
			names.append(StringName(_source_skeleton.get_bone_name(bone_index)))
	return names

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
	state_machine.add_node(STATE_DEATH, _animation_node(DEATH_ANIMATION))

	var states: Array[StringName] = [STATE_GROUND, STATE_JUMP_START, STATE_JUMP, STATE_JUMP_LAND, STATE_ROLL, STATE_WALL_RUN, STATE_WALL_JUMP, STATE_DEATH]
	for from_state in states:
		for to_state in states:
			if from_state == to_state or from_state == STATE_DEATH:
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

	# Root blend tree: locomotion state machine with an upper-body one-shot layered on top.
	var root_tree := AnimationNodeBlendTree.new()
	root_tree.add_node("Locomotion", state_machine, Vector2(-400.0, 0.0))
	_action_clip = _animation_node(&"Punch_Jab")
	root_tree.add_node("ActionClip", _action_clip, Vector2(-400.0, 200.0))
	root_tree.add_node("ActionSpeed", AnimationNodeTimeScale.new(), Vector2(-200.0, 200.0))
	var action := AnimationNodeOneShot.new()
	action.fadein_time = 0.06
	action.fadeout_time = 0.15
	action.filter_enabled = true
	for bone_name in _upper_body_bone_names():
		action.set_filter_path(NodePath("Armature/Skeleton3D:%s" % bone_name), true)
	root_tree.add_node("Action", action, Vector2(0.0, 0.0))
	root_tree.connect_node("ActionSpeed", 0, "ActionClip")
	root_tree.connect_node("Action", 0, "Locomotion")
	root_tree.connect_node("Action", 1, "ActionSpeed")
	root_tree.connect_node("output", 0, "Action")

	_animation_tree = AnimationTree.new()
	_animation_tree.name = "AnimationTree"
	_animation_tree.anim_player = NodePath("../AnimationSource/AnimationPlayer")
	_animation_tree.tree_root = root_tree
	add_child(_animation_tree)
	_animation_tree.set(LOCOMOTION_PATH + "Roll/RollTimeScale/scale", roll_playback_speed)
	_animation_tree.active = true
	_playback = _animation_tree.get(LOCOMOTION_PATH + "playback") as AnimationNodeStateMachinePlayback

func _animation_node(animation_name: StringName) -> AnimationNodeAnimation:
	var animation_node := AnimationNodeAnimation.new()
	animation_node.animation = animation_name
	return animation_node
