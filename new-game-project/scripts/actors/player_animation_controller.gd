class_name PlayerAnimationController
extends Node3D
## Visual-only movement animation and runtime skeleton retargeting for the player.

@export var character_scene: PackedScene
## Whole-character model per element id (e.g. &"fire" -> fire_hero.glb). Swapped when the element changes;
## character_scene is used when the current element has no entry.
@export var element_models: Dictionary = {}
## Optional rigged hair (same skeleton) attached to character_scene at startup.
@export var hair_scene: PackedScene
## The pack's hair textures are pale; this colour multiplies them.
@export var hair_tint: Color = Color(0.28, 0.18, 0.12)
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
const UAL2_EXTRA_CLIPS: Array[StringName] = [&"NinjaJump_Start", &"NinjaJump_Idle", &"Melee_Hook", &"OverhandThrow", &"Hit_Knockback", &"LayToIdle"]
const STATE_KNOCKDOWN: StringName = &"Knockdown"
## Original bending moves keyed in Blender (tools/blender/build_bending_anims.py), played as "bend/<move>".
const BENDING_SOURCE: String = "res://assets/animations/bending/bending_moves.glb"
const BENDING_LIBRARY: StringName = &"bend"
const STATE_GETUP: StringName = &"GetUp"
const GETUP_ANIMATION: StringName = &"ual2/LayToIdle"
const LEVITATE_ANIMATION: StringName = &"ual2/NinjaJump_Idle"
const STATE_LEVITATE: StringName = &"Levitate"
const STATE_SKATE: StringName = &"Skate"
const SKATE_ANIMATION: StringName = &"Crouch_Idle"
const ICE_TRAIL_SPACING: float = 0.55
const ICE_TRAIL_SECONDS: float = 2.5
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
var _full_clip: AnimationNodeAnimation
var _dead: bool = false
var _target_skeleton: Skeleton3D
var _character_root: Node3D
var _retarget_modifier: RetargetModifier3D
var _model_element: StringName = &""
var _character_meshes: Array[MeshInstance3D] = []
var _flash_material: StandardMaterial3D
var _levitate_particles: CPUParticles3D
var _previous_yaw: float = 0.0
var _squash_tween: Tween
var _ice_distance: float = 0.0
var _last_ice_position: Vector3
var _ice_material: StandardMaterial3D
var _ice_mesh: CylinderMesh
var _ice_spray: CPUParticles3D
var _step_distance: float = 0.0
var _last_step_position: Vector3
var _levitate_loop: AudioStreamPlayer3D
var _skate_loop: AudioStreamPlayer3D
var _was_rolling: bool = false
@export_group("Feel")
@export_range(0.0, 0.6, 0.01) var max_lean_radians: float = 0.22
@export_range(0.0, 0.2, 0.005) var lean_per_turn_speed: float = 0.05

func _ready() -> void:
	_movement = get_node_or_null(movement_path) as CharacterMovement
	if _movement == null or character_scene == null or animation_source_scene == null:
		push_error("PlayerAnimationController needs CharacterMovement and both imported Quaternius scenes.")
		return
	if not _movement.wall_jump_started.is_connected(_on_wall_jump_started):
		_movement.wall_jump_started.connect(_on_wall_jump_started)
	_movement.air_jump_started.connect(_on_air_jump_started)
	_movement.jumped.connect(_on_jumped)
	_movement.landed.connect(_on_landed)
	_movement.knocked_down.connect(func() -> void:
		Sound.play(&"land", _movement.global_position, 0.0)
		Vfx.burst(_movement.global_position + Vector3.UP * 0.2, Color(0.55, 0.5, 0.45), 12, 3.0, 0.1, 0.5, -8.0, Vector3.UP, 80.0, true))

	# The imported Quaternius character faces +Z; the controller's forward is -Z.
	rotation.y = deg_to_rad(visual_yaw_offset_degrees)
	# Start directly with the current element's model when there is one.
	var start_scene := character_scene
	var abilities := get_node_or_null(ability_controller_path) as AbilityController
	var start_element: ElementDefinition = abilities.get_element() if abilities != null else null
	if start_element != null and element_models.has(start_element.element_id):
		start_scene = element_models[start_element.element_id]
		_model_element = start_element.element_id
	var character_root := start_scene.instantiate() as Node3D
	character_root.name = "CharacterModel"
	add_child(character_root)
	for node in character_root.find_children("*", "MeshInstance3D", true, false):
		_character_meshes.append(node as MeshInstance3D)
	_flash_material = StandardMaterial3D.new()
	_flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_material.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
	_setup_levitate_particles()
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
	_register_bending_moves(source_player)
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
	_target_skeleton = target_skeleton
	_character_root = character_root
	_retarget_modifier = retarget_modifier
	if hair_scene != null and _model_element.is_empty():
		var hair := _attach_skinned_meshes(hair_scene)
		for mesh in hair:
			_tint_mesh(mesh, hair_tint)
		_character_meshes.append_array(hair)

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
	_update_lean(_delta)
	_update_movement_audio()
	if _movement.is_knocked_down():
		_animate_knockdown()
		return
	if _levitate_particles != null:
		_levitate_particles.emitting = _movement.is_levitating()

	var current_state := _playback.get_current_node()
	var grounded := _movement.is_grounded()
	if not _has_grounded_once:
		if not grounded:
			return
		_has_grounded_once = true
	if _movement.movement_mode == CharacterMovement.MovementMode.DASH and _movement.dash_style == &"roll":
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
	if _movement.is_rail_skating():
		_was_airborne = false
		if current_state != STATE_SKATE:
			_playback.travel(STATE_SKATE)
		if _ice_spray != null:
			_ice_spray.emitting = true
		return
	if _movement.is_levitating():
		_was_airborne = true
		if current_state != STATE_LEVITATE:
			_playback.travel(STATE_LEVITATE)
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

	var skating := _movement.is_skating() or _movement.is_gliding()
	if _ice_spray != null:
		_ice_spray.emitting = skating
	if skating:
		if current_state != STATE_SKATE:
			_playback.travel(STATE_SKATE)
		_leave_ice_trail()
		return
	_last_ice_position = _movement.global_position
	_animation_tree.set(LOCOMOTION_PATH + "Ground/blend_position", _get_ground_blend_position())
	if current_state != STATE_GROUND:
		_playback.travel(STATE_GROUND)

func _get_ground_blend_position() -> float:
	var planar_speed := Vector2(_movement.velocity.x, _movement.velocity.z).length()
	if planar_speed <= 0.1:
		return 0.0
	# Blend by actual speed so dashes, surfing and knockback read correctly.
	if planar_speed < _movement.base_speed * 0.6:
		return 0.33 * planar_speed / maxf(_movement.base_speed * 0.6, 0.01)
	if planar_speed < _movement.base_speed * 1.1:
		return lerpf(0.33, jog_speed_fraction, inverse_lerp(_movement.base_speed * 0.6, _movement.base_speed * 1.1, planar_speed))
	if not _movement.is_sprint_active() and planar_speed < _movement.sprint_speed * 0.9:
		return jog_speed_fraction
	return 1.0

func _on_wall_jump_started() -> void:
	_wall_jump_pending = true

func _on_air_jump_started() -> void:
	_wall_jump_pending = true
	_squash(Vector3(0.85, 1.18, 0.85), 0.22)
	Sound.play(&"double_jump", _movement.global_position, -3.0)
	var feet := _movement.global_position
	Vfx.ring(feet, 1.6, Color(0.85, 0.97, 1.0, 0.8), 0.3, 0.3)
	Vfx.burst(feet, Color(0.85, 0.97, 1.0), 12, 4.0, 0.06, 0.35, 0.0, Vector3.DOWN, 60.0)

func _on_jumped() -> void:
	_squash(Vector3(0.9, 1.12, 0.9), 0.18)
	Sound.play(&"jump", _movement.global_position, -8.0)

func _on_landed(fall_speed: float) -> void:
	if _dead:
		return
	if fall_speed > 2.0:
		Sound.play(&"land", _movement.global_position, clampf(-14.0 + fall_speed, -14.0, 0.0))
	if fall_speed < 5.0:
		return
	var amount := clampf((fall_speed - 5.0) / 15.0, 0.0, 1.0)
	_squash(Vector3(1.0 + 0.14 * amount, 1.0 - 0.18 * amount, 1.0 + 0.14 * amount), 0.2)
	if fall_speed > 10.0:
		Vfx.burst(_movement.global_position + Vector3.UP * 0.05, Color(0.55, 0.6, 0.65), 10, 3.0, 0.08, 0.4, -4.0, Vector3.UP, 80.0, true)

## Footsteps by distance travelled, roll whooshes and the float/skate loops.
func _update_movement_audio() -> void:
	var position := _movement.global_position
	var grounded := _movement.is_grounded()
	var rolling := _movement.movement_mode == CharacterMovement.MovementMode.DASH and _movement.dash_style == &"roll"
	if rolling and not _was_rolling:
		Sound.play(&"whoosh", position + Vector3.UP * 0.5, -4.0)
	_was_rolling = rolling
	var skating := _movement.is_skating() or _movement.is_gliding() or _movement.is_rail_skating()
	if grounded and not skating and _movement.movement_mode == CharacterMovement.MovementMode.NORMAL:
		var planar := Vector2(_movement.velocity.x, _movement.velocity.z).length()
		_step_distance += Vector2(position.x - _last_step_position.x, position.z - _last_step_position.z).length()
		var stride := 1.15 if planar < _movement.base_speed * 0.7 else 1.7 if planar < _movement.sprint_speed * 0.9 else 2.2
		if planar > 0.5 and _step_distance >= stride:
			_step_distance = 0.0
			if _movement.is_wading():
				Sound.play(&"water_splash", position, -16.0, 0.2)
				Vfx.burst(position + Vector3.UP * 0.9, Color(0.6, 0.8, 0.95), 8, 2.5, 0.05, 0.4, -9.0, Vector3.UP, 50.0)
			else:
				Sound.play(&"footstep", position, -12.0 + minf(planar * 0.6, 6.0), 0.15)
	else:
		_step_distance = 0.0
	_last_step_position = position
	_levitate_loop = _toggle_loop(_levitate_loop, _movement.is_levitating(), &"levitate_loop", -6.0)
	_skate_loop = _toggle_loop(_skate_loop, skating, &"ice_skate_loop", -8.0)

func _toggle_loop(player: AudioStreamPlayer3D, active: bool, sound: StringName, volume_db: float) -> AudioStreamPlayer3D:
	if active and (player == null or not is_instance_valid(player)):
		return Sound.loop(sound, _movement, volume_db)
	if not active and player != null and is_instance_valid(player):
		Sound.stop(player, 0.2)
		return null
	return player if active else null

func _squash(target_scale: Vector3, duration: float) -> void:
	if _squash_tween != null and _squash_tween.is_valid():
		_squash_tween.kill()
	scale = target_scale
	_squash_tween = create_tween()
	_squash_tween.tween_property(self, "scale", Vector3.ONE, duration).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

func _update_lean(delta: float) -> void:
	if delta <= 0.0:
		return
	var yaw := _movement.rotation.y
	var yaw_rate := angle_difference(_previous_yaw, yaw) / delta
	_previous_yaw = yaw
	var planar_speed := Vector2(_movement.velocity.x, _movement.velocity.z).length()
	var speed_factor := clampf(planar_speed / maxf(_movement.sprint_speed, 0.1), 0.0, 1.2)
	var grounded := _movement.is_grounded()
	var target := clampf(-yaw_rate * lean_per_turn_speed * speed_factor, -max_lean_radians, max_lean_radians) if grounded else 0.0
	rotation.z = lerpf(rotation.z, target, 1.0 - exp(-10.0 * delta))

func _flash_hit() -> void:
	for mesh in _character_meshes:
		if is_instance_valid(mesh):
			mesh.material_overlay = _flash_material
	_flash_material.albedo_color.a = 0.75
	var tween := create_tween()
	tween.tween_property(_flash_material, "albedo_color:a", 0.0, 0.16)
	tween.tween_callback(func() -> void:
		for mesh in _character_meshes:
			if is_instance_valid(mesh):
				mesh.material_overlay = null)

func _leave_ice_trail() -> void:
	var position := _movement.global_position
	_ice_distance += position.distance_to(_last_ice_position)
	_last_ice_position = position
	if _ice_distance < ICE_TRAIL_SPACING:
		return
	_ice_distance = 0.0
	var root := get_tree().current_scene
	if root == null:
		return
	if _ice_material == null:
		_ice_material = StandardMaterial3D.new()
		_ice_material.albedo_color = Color(0.82, 0.95, 1.0, 0.55)
		_ice_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_ice_material.metallic = 0.3
		_ice_material.roughness = 0.05
		_ice_material.emission_enabled = true
		_ice_material.emission = Color(0.5, 0.8, 1.0)
		_ice_material.emission_energy_multiplier = 0.3
		_ice_mesh = CylinderMesh.new()
		_ice_mesh.top_radius = 0.55
		_ice_mesh.bottom_radius = 0.55
		_ice_mesh.height = 0.02
		_ice_mesh.radial_segments = 10
	var patch := MeshInstance3D.new()
	var material := _ice_material.duplicate() as StandardMaterial3D
	var mesh := _ice_mesh.duplicate() as CylinderMesh
	mesh.material = material
	patch.mesh = mesh
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(patch)
	var heading := Vector3(_movement.velocity.x, 0.0, _movement.velocity.z)
	var yaw := atan2(heading.x, heading.z) if heading.length() > 0.1 else 0.0
	patch.global_transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(0.7, 1.0, 1.5)), position + Vector3.UP * 0.02)
	var tween := patch.create_tween()
	tween.tween_interval(ICE_TRAIL_SECONDS)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.6)
	tween.tween_callback(patch.queue_free)

func _setup_levitate_particles() -> void:
	_ice_spray = CPUParticles3D.new()
	_ice_spray.amount = 30
	_ice_spray.lifetime = 0.35
	_ice_spray.local_coords = false
	_ice_spray.direction = Vector3.UP
	_ice_spray.spread = 60.0
	_ice_spray.initial_velocity_min = 1.5
	_ice_spray.initial_velocity_max = 3.0
	_ice_spray.gravity = Vector3(0.0, -9.0, 0.0)
	Vfx.style_glow_particles(_ice_spray, Color(0.8, 0.95, 1.0), 0.04)
	_ice_spray.emitting = false
	add_child(_ice_spray)
	_ice_spray.position = Vector3(0.0, 0.05, 0.0)

	_levitate_particles = CPUParticles3D.new()
	_levitate_particles.amount = 24
	_levitate_particles.lifetime = 0.5
	_levitate_particles.local_coords = false
	_levitate_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	_levitate_particles.emission_ring_axis = Vector3.UP
	_levitate_particles.emission_ring_radius = 0.6
	_levitate_particles.emission_ring_inner_radius = 0.3
	_levitate_particles.emission_ring_height = 0.05
	_levitate_particles.direction = Vector3.DOWN
	_levitate_particles.spread = 25.0
	_levitate_particles.initial_velocity_min = 2.0
	_levitate_particles.initial_velocity_max = 3.5
	_levitate_particles.gravity = Vector3.ZERO
	Vfx.style_glow_particles(_levitate_particles, Color(0.75, 0.92, 1.0), 0.06)
	_levitate_particles.emitting = false
	add_child(_levitate_particles)
	_levitate_particles.position = Vector3(0.0, 0.05, 0.0)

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

## Plays a one-shot animation over locomotion: upper body only (attacks while running) or the whole
## body (stomps, spins, bursts that need the legs).
func play_action(animation_name: StringName, speed: float = 1.0, full_body: bool = false) -> bool:
	if _animation_tree == null or _dead or _source_player == null:
		return false
	if not _source_player.has_animation(animation_name):
		push_warning("Action animation '%s' not found." % animation_name)
		return false
	if full_body:
		_full_clip.animation = animation_name
		_animation_tree.set("parameters/FullSpeed/scale", maxf(speed, 0.05))
		_animation_tree.set("parameters/FullAction/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	else:
		_action_clip.animation = animation_name
		_animation_tree.set("parameters/ActionSpeed/scale", maxf(speed, 0.05))
		_animation_tree.set("parameters/Action/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	return true

func _abort_actions() -> void:
	_animation_tree.set("parameters/Action/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
	_animation_tree.set("parameters/FullAction/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)

## Adds the hand-keyed bending moves to the animation source as library "bend".
func _register_bending_moves(source_player: AnimationPlayer) -> void:
	if source_player.has_animation_library(BENDING_LIBRARY) or not ResourceLoader.exists(BENDING_SOURCE):
		return
	var scene := load(BENDING_SOURCE) as PackedScene
	if scene == null:
		return
	var instance := scene.instantiate()
	var player := instance.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if player != null:
		var library := AnimationLibrary.new()
		for clip_name in player.get_animation_list():
			var clip := player.get_animation(clip_name).duplicate() as Animation
			clip.loop_mode = Animation.LOOP_NONE
			library.add_animation(StringName(String(clip_name).get_file()), clip)
		source_player.add_animation_library(BENDING_LIBRARY, library)
	instance.free()

func play_death() -> void:
	if _playback == null or _dead:
		return
	_abort_actions()
	_dead = true
	_playback.travel(STATE_DEATH)

func is_dead() -> bool:
	return _dead

## Swaps the whole character model for an element (models listed in element_models).
func apply_element_model(element_id: StringName) -> void:
	if _retarget_modifier == null or element_id == _model_element or not element_models.has(element_id):
		return
	var scene := element_models[element_id] as PackedScene
	if scene == null:
		return
	_model_element = element_id
	_swap_character(scene)

func _swap_character(scene: PackedScene) -> void:
	var new_root := scene.instantiate() as Node3D
	var new_skeleton: Skeleton3D = null
	if new_root != null:
		new_skeleton = new_root.get_node_or_null("Armature/Skeleton3D") as Skeleton3D
	if new_skeleton == null:
		push_warning("Character model %s has no Armature/Skeleton3D." % scene.resource_path)
		if new_root != null:
			new_root.free()
		return
	new_root.name = "CharacterModel"
	add_child(new_root)
	new_skeleton.reparent(_retarget_modifier, true)
	if is_instance_valid(_target_skeleton):
		_target_skeleton.queue_free()
	if is_instance_valid(_character_root):
		_character_root.queue_free()
	_target_skeleton = new_skeleton
	_character_root = new_root
	_character_meshes.clear()
	for node in new_skeleton.find_children("*", "MeshInstance3D", true, false):
		_character_meshes.append(node as MeshInstance3D)

func _tint_mesh(mesh: MeshInstance3D, tint: Color) -> void:
	for surface in range(mesh.get_surface_override_material_count()):
		var material := mesh.get_active_material(surface) as StandardMaterial3D
		if material == null:
			continue
		var tinted := material.duplicate() as StandardMaterial3D
		tinted.albedo_color = tint
		mesh.set_surface_override_material(surface, tinted)

func get_model_element() -> StringName:
	return _model_element

## Moves every skinned mesh from a rigged scene onto our animated skeleton (same bone names).
func _attach_skinned_meshes(scene: PackedScene) -> Array[MeshInstance3D]:
	var attached: Array[MeshInstance3D] = []
	var instance := scene.instantiate()
	for node in instance.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.skin == null:
			continue
		mesh.get_parent().remove_child(mesh)
		mesh.owner = null
		_target_skeleton.add_child(mesh)
		mesh.transform = Transform3D.IDENTITY
		mesh.skeleton = NodePath("..")
		attached.append(mesh)
	instance.free()
	return attached

func _connect_combat_signals() -> void:
	var ability_controller := get_node_or_null(ability_controller_path) as AbilityController
	if ability_controller != null:
		ability_controller.ability_started.connect(_on_ability_started)
		ability_controller.loadout_changed.connect(func(element: ElementDefinition) -> void:
			apply_element_model(element.element_id if element != null else &""))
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
	play_action(clip, speed, ability.cast_full_body)

func _on_damaged(_amount: float, _source: Node) -> void:
	if _animation_tree == null:
		return
	_flash_hit()
	if _movement != null and _movement.is_knocked_down():
		return
	# Don't let every chip of damage cancel the fighter's own attack animation.
	if bool(_animation_tree.get("parameters/Action/active")) and _action_clip.animation != HIT_ANIMATION:
		return
	play_action(HIT_ANIMATION, hit_reaction_speed)

## Fall over while knocked (even mid-air), lie still, then the get-up clip.
func _animate_knockdown() -> void:
	var state := _playback.get_current_node()
	if _movement.is_getting_up():
		if state != STATE_GETUP:
			_playback.travel(STATE_GETUP)
		_was_airborne = false
		return
	if state != STATE_KNOCKDOWN:
		_abort_actions()
		_playback.travel(STATE_KNOCKDOWN)
	_was_airborne = false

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
	var levitate_clip := LEVITATE_ANIMATION if _source_player.has_animation(LEVITATE_ANIMATION) else &"Jump"
	state_machine.add_node(STATE_LEVITATE, _animation_node(levitate_clip))
	state_machine.add_node(STATE_SKATE, _animation_node(SKATE_ANIMATION))
	state_machine.add_node(STATE_KNOCKDOWN, _scaled_node(DEATH_ANIMATION, "KnockdownScale"))
	var getup_clip := GETUP_ANIMATION if _source_player.has_animation(GETUP_ANIMATION) else &"Jump_Land"
	state_machine.add_node(STATE_GETUP, _scaled_node(getup_clip, "GetUpScale"))

	var states: Array[StringName] = [STATE_GROUND, STATE_JUMP_START, STATE_JUMP, STATE_JUMP_LAND, STATE_ROLL, STATE_WALL_RUN, STATE_WALL_JUMP, STATE_DEATH, STATE_LEVITATE, STATE_SKATE, STATE_KNOCKDOWN, STATE_GETUP]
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
	# Full-body layer on top (no bone filter) for moves that need the legs.
	_full_clip = _animation_node(&"Idle")
	root_tree.add_node("FullClip", _full_clip, Vector2(0.0, 200.0))
	root_tree.add_node("FullSpeed", AnimationNodeTimeScale.new(), Vector2(200.0, 200.0))
	var full_action := AnimationNodeOneShot.new()
	full_action.fadein_time = 0.08
	full_action.fadeout_time = 0.2
	root_tree.add_node("FullAction", full_action, Vector2(400.0, 0.0))
	root_tree.connect_node("FullSpeed", 0, "FullClip")
	root_tree.connect_node("FullAction", 0, "Action")
	root_tree.connect_node("FullAction", 1, "FullSpeed")
	root_tree.connect_node("output", 0, "FullAction")

	_animation_tree = AnimationTree.new()
	_animation_tree.name = "AnimationTree"
	_animation_tree.anim_player = NodePath("../AnimationSource/AnimationPlayer")
	_animation_tree.tree_root = root_tree
	add_child(_animation_tree)
	_animation_tree.set(LOCOMOTION_PATH + "Roll/RollTimeScale/scale", roll_playback_speed)
	_animation_tree.set(LOCOMOTION_PATH + "%s/KnockdownScale/scale" % STATE_KNOCKDOWN, 1.7)
	var getup_length := 1.5
	if _source_player.has_animation(GETUP_ANIMATION):
		getup_length = _source_player.get_animation(GETUP_ANIMATION).length
	_animation_tree.set(LOCOMOTION_PATH + "%s/GetUpScale/scale" % STATE_GETUP, getup_length / maxf(_movement.knockdown_getup_seconds, 0.1))
	_animation_tree.active = true
	_playback = _animation_tree.get(LOCOMOTION_PATH + "playback") as AnimationNodeStateMachinePlayback

## A clip wrapped in a blend tree with an adjustable TimeScale (parameter: <state>/<scale_name>/scale).
func _scaled_node(animation_name: StringName, scale_name: String) -> AnimationNodeBlendTree:
	var tree := AnimationNodeBlendTree.new()
	tree.add_node("Clip", _animation_node(animation_name), Vector2(-180.0, 0.0))
	tree.add_node(scale_name, AnimationNodeTimeScale.new(), Vector2(0.0, 0.0))
	tree.connect_node(scale_name, 0, "Clip")
	tree.connect_node("output", 0, scale_name)
	return tree

func _animation_node(animation_name: StringName) -> AnimationNodeAnimation:
	var animation_node := AnimationNodeAnimation.new()
	animation_node.animation = animation_name
	return animation_node
