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
const UAL2_EXTRA_CLIPS: Array[StringName] = [&"NinjaJump_Start", &"NinjaJump_Idle", &"Melee_Hook", &"OverhandThrow", &"Hit_Knockback", &"LayToIdle", &"Idle_FoldArms", &"Sword_Regular_A", &"Sword_Regular_B", &"Sword_Regular_C", &"Sword_Heavy_Combo"]
const STATE_KNOCKDOWN: StringName = &"Knockdown"
## Original bending moves keyed in Blender (tools/blender/build_bending_anims.py), played as "bend/<move>".
const BENDING_SOURCE: String = "res://assets/animations/bending/bending_moves.glb"
const BENDING_LIBRARY: StringName = &"bend"
const STATE_GETUP: StringName = &"GetUp"
const STATE_LAUNCHED: StringName = &"Launched"
## Bending clips that loop when played as a locomotion state.
const LOOPED_BENDING_CLIPS: Array[String] = ["launch_tumble", "shove_slide"]
const DODGE_CLIPS: Dictionary = {&"backstep": &"bend/backstep", &"sidestep_l": &"bend/sidestep_l", &"sidestep_r": &"bend/sidestep_r"}
## Each element's air dodge animation (Earth uses the generic one for now).
const AIR_DODGE_CLIPS: Dictionary = {&"fire": &"bend/air_dodge_fire", &"water": &"bend/air_dodge_water", &"air": &"bend/air_dodge_spin", &"earth": &"bend/air_dodge_earth"}
const STATE_SHOVED: StringName = &"Shoved"
## Directional flinches, picked by where the hit came from.
const HIT_CLIPS: Dictionary = {&"front": &"bend/hit_front", &"back": &"bend/hit_back", &"left": &"bend/hit_left", &"right": &"bend/hit_right"}
## Damage at or above this plays the full-body reaction (lighter hits only flinch the upper body).
const HEAVY_HIT_DAMAGE: float = 18.0
const SCREW_SECONDS: float = 0.32
## How much of the Roll clip a dodge roll plays before handing over to the run.
const ROLL_USED_FRACTION: float = 0.7
const SCREW_TURNS: float = 2.0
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
## Body roll (radians) while wall running, only when the wall-run clips are missing.
const WALL_RUN_LEAN: float = 0.45
## Wall-run clips retargeted onto the UAL rig (tools/blender/retarget_wall_run.py): "wallrun/WallRun_L|R".
const WALL_RUN_SOURCE: String = "res://assets/animations/wall_run/wall_run.glb"
const WALL_RUN_LIBRARY: StringName = &"wallrun"
## Mixamo clips retargeted onto the UAL rig (tools/blender/retarget_mixamo.py): "mixamo/<clip>"
## (FrontFlip, RoundhouseKick, HurricaneKick, SpinBackKick, Jab, Cross, Hook, Uppercut).
const MIXAMO_SOURCE: String = "res://assets/animations/mixamo/combat_moves.glb"
const MIXAMO_LIBRARY: StringName = &"mixamo"
const FRONT_FLIP: StringName = &"mixamo/FrontFlip"
## Mixamo wall moves (owner pick 2026-12-13): looping wall run and the leap off it, per wall side
## (_L = wall on the fighter's left), and the wall kick. They replace the "wallrun" loops and the
## shared NinjaJump wall jump when present.
const MIXAMO_WALL_RUN: Dictionary = {true: &"mixamo/WallRun_L", false: &"mixamo/WallRun_R"}
const MIXAMO_WALL_JUMP: Dictionary = {true: &"mixamo/WallJump_L", false: &"mixamo/WallJump_R"}
const MIXAMO_WALL_KICK: StringName = &"mixamo/WallKick"
## Each element stands in its own idle ("mixamo/Idle_<element>"), else the shared UAL "Idle".
var _idle_node: AnimationNodeAnimation
var _wall_run_node: AnimationNodeAnimation
var _has_wall_run_clips: bool = false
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
## Clip the next Wall_Jump plays (picked when the jump starts) and the state's clip node.
var _wall_jump_clip: StringName = &"Jump_Start"
var _wall_jump_node: AnimationNodeAnimation
var _source_player: AnimationPlayer
var _source_skeleton: Skeleton3D
var _action_clip: AnimationNodeAnimation
## The full-body clip playing now: one of two slots ("a"/"b") behind a crossfade, so a full-body
## move fired while another is still playing blends over it instead of snapping (greatsword chains).
var _full_clip: AnimationNodeAnimation
var _full_slots: Array[AnimationNodeAnimation] = []
var _full_slot: int = 0
## Ground-blend jog node: Steel's drawn greatsword swaps it (and the idle) for the sword stance.
var _jog_node: AnimationNodeAnimation
var _sword_stance: bool = false
const SWORD_IDLE: StringName = &"mixamo/GS_Idle"
const SWORD_RUN: StringName = &"mixamo/GS_Run"
## Mixamo clips that loop besides the "Idle_*" ones.
const LOOPED_MIXAMO: Array[StringName] = [&"GS_Idle", &"GS_Run"]
var _dead: bool = false
var _target_skeleton: Skeleton3D
var _character_root: Node3D
var _retarget_modifier: RetargetModifier3D
var _model_element: StringName = &""
## Colour shown (see set_palette).
var palette: int = 0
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
## Wind while Steel swings on his rope.
var _rope_loop: AudioStreamPlayer3D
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
	_movement.skidded.connect(func(_direction: Vector3) -> void:
		play_action(&"bend/skid_turn", 1.15, true)
		Sound.play(&"land", _movement.global_position, -8.0, 0.2)
		Vfx.burst(_movement.global_position + Vector3.UP * 0.1, Color(0.55, 0.5, 0.42), 10, 3.0, 0.06, 0.4, -6.0, Vector3.UP, 70.0, true))
	_movement.dodged.connect(func(style: StringName) -> void:
		if style == &"air_dodge":
			_air_dodge()
		elif DODGE_CLIPS.has(style):
			play_action(DODGE_CLIPS[style], 1.15, true)
			Sound.play(&"whoosh", _movement.global_position + Vector3.UP, -10.0))
	_movement.dash_finished.connect(_on_dash_finished)
	# Fire's heat shows on the body (hand flames, embers, flares) — see HeatAura.
	var heat_aura := HeatAura.new()
	heat_aura.name = "HeatAura"
	heat_aura.abilities = get_node_or_null(ability_controller_path) as AbilityController
	heat_aura.rig = self
	_movement.add_child.call_deferred(heat_aura)
	# Steel's greatsword: on his back, drawn for his swings — see SteelGreatsword.
	var greatsword := SteelGreatsword.new()
	greatsword.name = "SteelGreatsword"
	greatsword.abilities = heat_aura.abilities
	greatsword.rig = self
	_movement.add_child.call_deferred(greatsword)
	_movement.knocked_back.connect(func(impulse: Vector3) -> void:
		_last_knock_impulse = impulse
		_last_knock_time = GameClock.now_msec())
	_movement.ground_bounced.connect(func(fall_speed: float) -> void:
		Sound.play(&"land", _movement.global_position, clampf(-6.0 + fall_speed * 0.3, -6.0, 3.0))
		Vfx.burst(_movement.global_position + Vector3.UP * 0.2, Color(0.55, 0.5, 0.45), 18, 5.0, 0.1, 0.5, -10.0, Vector3.UP, 80.0, true)
		Vfx.ring(_movement.global_position, 1.8, Color(0.75, 0.7, 0.6), 0.3, 0.3))
	_movement.wall_splatted.connect(func(normal: Vector3) -> void:
		var spot := _movement.global_position + Vector3.UP * 1.1 - normal * 0.4
		Sound.play(&"rock_crack", spot, 2.0)
		Sound.play(&"hit_heavy", spot, 0.0)
		Vfx.burst(spot, Color(0.6, 0.55, 0.5), 26, 6.0, 0.1, 0.5, -10.0, normal, 70.0, true)
		Vfx.ring(spot, 1.6, Color(1, 1, 1, 0.8), 0.25, 0.3)
		var feel := get_tree().root.get_node_or_null(^"GameFeel")
		if feel != null:
			feel.call("shake", 0.5, spot))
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
	_recolour(character_root)
	ToonStyle.apply(character_root, 0.0026)
	GroundDecal.keep_off(character_root)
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
	_has_wall_run_clips = _register_wall_run_clips(source_player)
	_register_mixamo_clips(source_player)
	# Wall-run "stamina": the run ends as the clip does, instead of looping it.
	if _movement != null and source_player.has_animation(MIXAMO_WALL_RUN[true]):
		_movement.wall_run_max_duration = source_player.get_animation(MIXAMO_WALL_RUN[true]).length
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
	# Wading sink / surfing lift (High Tide), eased so the model settles into the water.
	_visual_y = lerpf(_visual_y, _movement.get_visual_offset(), minf(_delta * 10.0, 1.0))
	if absf(_visual_y) < 0.005:
		_visual_y = 0.0
	_update_lean(_delta)
	_update_movement_audio()
	if _update_hit_states():
		return
	if _movement.is_knocked_down():
		_animate_knockdown()
		return
	if _levitate_particles != null:
		_levitate_particles.emitting = _movement.is_levitating()

	var current_state := _playback.get_current_node()
	var grounded := _movement.is_grounded()
	# Wall run: bank the body like a turn (until a dedicated wall-run clip lands).
	var lean := 0.0
	if _movement.movement_mode == CharacterMovement.MovementMode.WALL_RUN:
		var right := _movement.global_transform.basis.x
		var wall_on_left := right.dot(_movement.get_wall_run_normal()) > 0.0
		if _source_player.has_animation(MIXAMO_WALL_RUN[wall_on_left]):
			_wall_run_node.animation = MIXAMO_WALL_RUN[wall_on_left]
		elif _has_wall_run_clips:
			_wall_run_node.animation = &"wallrun/WallRun_L" if wall_on_left else &"wallrun/WallRun_R"
		else:
			lean = (1.0 if not wall_on_left else -1.0) * -WALL_RUN_LEAN  # head away from the wall
	rotation.z = lerpf(rotation.z, lean, minf(12.0 * _delta, 1.0))
	if not _has_grounded_once:
		if not grounded:
			return
		_has_grounded_once = true
	if _movement.movement_mode == CharacterMovement.MovementMode.DASH and _movement.dash_style == &"roll":
		_wall_jump_pending = false
		_wall_jump_animation_active = false
		if current_state != STATE_ROLL:
			_roll_elapsed = 0.0
			# Play the whole roll clip in exactly the time the roll moves.
			var roll_length := _source_player.get_animation(&"Roll").length if _source_player.has_animation(&"Roll") else 1.0
			# Only the tumble part of the clip (its tail is a stand-up) — the run takes over from there.
			_animation_tree.set(LOCOMOTION_PATH + "Roll/RollTimeScale/scale", roll_length * ROLL_USED_FRACTION / maxf(_movement.roll_duration, 0.1))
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
		var clip := _source_player.get_animation(_wall_jump_clip)
		if clip != null:
			_wall_jump_node.animation = _wall_jump_clip
			_wall_jump_duration = clip.length
		if current_state == STATE_WALL_JUMP:
			_playback.start(STATE_WALL_JUMP)  # wall to wall: restart the clip
		else:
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
	# Steel's rope swing borrows the floating pose (arms out, legs loose) until it has its own clip.
	if _movement.is_levitating() or _movement.is_roped():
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
		# The roll is over as soon as its movement is: straight back to running or standing.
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
	var blend := _get_ground_blend_position()
	_animation_tree.set(LOCOMOTION_PATH + "Ground/Blend/blend_position", blend)
	_animation_tree.set(LOCOMOTION_PATH + "Ground/Cadence/scale", _ground_cadence(blend))
	if current_state != STATE_GROUND:
		_playback.travel(STATE_GROUND)

## Natural ground speed (m/s) of the walk, jog and sprint clips, measured from their foot travel.
const WALK_PACE: float = 1.3
const JOG_PACE: float = 2.7
const SPRINT_PACE: float = 4.6

## Blend by actual speed so dashes, surfing and knockback read correctly.
func _get_ground_blend_position() -> float:
	var speed := Vector2(_movement.velocity.x, _movement.velocity.z).length()
	if speed <= 0.1:
		return 0.0
	if speed < WALK_PACE:
		return 0.33 * speed / WALK_PACE
	if speed < JOG_PACE + 0.3:
		return lerpf(0.33, jog_speed_fraction, inverse_lerp(WALK_PACE, JOG_PACE + 0.3, speed))
	return lerpf(jog_speed_fraction, 1.0, clampf(inverse_lerp(JOG_PACE + 0.3, SPRINT_PACE + 0.9, speed), 0.0, 1.0))

## Plays the run cycle faster when the fighter moves faster than the clip's own stride,
## so the feet keep up with the ground instead of sliding.
func _ground_cadence(blend: float) -> float:
	var speed := Vector2(_movement.velocity.x, _movement.velocity.z).length()
	if blend <= 0.33:
		return 1.0
	var pace: float
	if blend < jog_speed_fraction:
		pace = lerpf(WALK_PACE, JOG_PACE, inverse_lerp(0.33, jog_speed_fraction, blend))
	else:
		pace = lerpf(JOG_PACE, SPRINT_PACE, inverse_lerp(jog_speed_fraction, 1.0, blend))
	return clampf(speed / pace, 0.75, 1.9)

func _on_wall_jump_started() -> void:
	_wall_jump_clip = _pick_wall_jump_clip()
	_wall_jump_pending = true

## Leaving a wall run leaps off the wall's side; a wall kick turns and dives away from the wall.
## Falls back to the shared wall-jump clip when the Mixamo wall moves are missing.
func _pick_wall_jump_clip() -> StringName:
	var clip: StringName = MIXAMO_WALL_KICK
	if _movement.last_wall_jump_from_run:
		var wall_on_left := _movement.global_transform.basis.x.dot(_movement.last_wall_jump_normal) > 0.0
		clip = MIXAMO_WALL_JUMP[wall_on_left]
	return clip if _source_player.has_animation(clip) else _wall_jump_animation

func _on_air_jump_started() -> void:
	var abilities := get_node_or_null(ability_controller_path) as AbilityController
	var element := abilities.get_element() if abilities != null else null
	var element_id: StringName = element.element_id if element != null else &""
	# Air and Fire flip the way they jump: a front flip forward, a back flip when the stick
	# points back (then they keep facing forward while travelling backwards, like the backstep).
	var backward := _movement.last_air_jump_backward and _source_player.has_animation(BACK_FLIP)
	if backward and element_id in DIRECTIONAL_FLIPPERS:
		_movement.rotation.y = atan2(-_movement.air_jump_forward.x, -_movement.air_jump_forward.z)
		_movement.face_direction(_movement.air_jump_forward, BACK_FLIP_FACING_SECONDS)
	if element_id == &"fire":
		_flame_boost(BACK_FLIP if backward else FRONT_FLIP)
		return
	if element_id == &"air":
		if play_action(BACK_FLIP if backward else FRONT_FLIP, BACK_FLIP_SPEED if backward else FRONT_FLIP_SPEED, true):
			_squash(Vector3(0.85, 1.18, 0.85), 0.22)
			Sound.play(DOUBLE_JUMP_SOUNDS.get(element_id, &"double_jump"), _movement.global_position, -3.0)
			_double_jump_effect(element_id, _movement.global_position)
			return
	var played := false
	var mixamo: Array = MIXAMO_DOUBLE_JUMPS.get(element_id, [])
	if not mixamo.is_empty() and _source_player.has_animation(mixamo[0]):
		played = play_action(mixamo[0], mixamo[1], true)
	if not played and DOUBLE_JUMP_CLIPS.has(element_id):
		played = play_action(DOUBLE_JUMP_CLIPS[element_id], 1.0, true)
	if not played and not play_action(FRONT_FLIP, FRONT_FLIP_SPEED, true):
		_wall_jump_clip = _wall_jump_animation
		_wall_jump_pending = true
	_squash(Vector3(0.85, 1.18, 0.85), 0.22)
	Sound.play(DOUBLE_JUMP_SOUNDS.get(element_id, &"double_jump"), _movement.global_position, -3.0)
	_double_jump_effect(element_id, _movement.global_position)

## Double jumps play the front flip this much faster than the clip (it's ~1.7 s long).
const FRONT_FLIP_SPEED: float = 1.9
## The back flip (Mixamo Stylish Flip, airborne part) and its speed.
const BACK_FLIP: StringName = &"mixamo/DJ_air"
const BACK_FLIP_SPEED: float = 1.6
## Fighters whose double jump follows its direction: front flip forward, back flip backward
## (owner, 2026-12-11). The others keep their own clip.
const DIRECTIONAL_FLIPPERS: Array[StringName] = [&"air", &"fire"]
## How long a back-flipping fighter keeps facing forward instead of turning to its travel.
const BACK_FLIP_FACING_SECONDS: float = 0.7
## Each element's Mixamo double jump (airborne part only, tools/blender/retarget_mixamo.py) and the
## speed that fits it into the double jump's air time: Water Front Twist Flip, Earth Mutant Jumping,
## Air Stylish Flip (now only its back flip, see DIRECTIONAL_FLIPPERS), Lightning Spin Flip Kick,
## Shadow Macaco Side. Fire flips in flame.
const MIXAMO_DOUBLE_JUMPS: Dictionary = {&"water": [&"mixamo/DJ_water", 1.8], &"earth": [&"mixamo/DJ_earth", 1.0],
		&"air": [&"mixamo/DJ_air", 1.6], &"lightning": [&"mixamo/DJ_lightning", 1.4], &"shadow": [&"mixamo/DJ_shadow", 1.0]}
## Each element's double-jump sound (Fire's comes from its flame boost).
const DOUBLE_JUMP_SOUNDS: Dictionary = {&"water": &"water_splash", &"earth": &"rock_crack", &"air": &"wind_gust",
		&"lightning": &"zap", &"shadow": &"shadow_whoosh", &"steel": &"blade_ring"}
## Fallback double-jump clips keyed in tools/blender/build_bending_anims.py.
const DOUBLE_JUMP_CLIPS: Dictionary = {&"water": &"bend/dj_water", &"earth": &"bend/dj_earth", &"air": &"bend/dj_air",
		&"lightning": &"bend/dj_lightning", &"shadow": &"bend/dj_shadow"}

## The element's mark left under the feet by a double jump.
func _double_jump_effect(element_id: StringName, feet: Vector3) -> void:
	match element_id:
		&"water":
			var water := Color(0.35, 0.7, 1.0)
			Vfx.burst(feet, water, 18, 5.0, 0.08, 0.45, -9.0, Vector3.DOWN, 50.0)
			Vfx.ring(feet, 1.5, Color(0.6, 0.85, 1.0, 0.8), 0.35, 0.3)
		&"earth":
			# A stone step pops up under the feet and crumbles.
			var stone := Color(0.5, 0.42, 0.33)
			Vfx.rock_spikes(feet - Vector3.UP * 0.6, 0.35, 3, stone, 0.6, 0.15)
			Vfx.burst(feet, stone, 12, 4.0, 0.12, 0.5, -12.0, Vector3.DOWN, 70.0, true)
		&"water":
			FlipbookFx.play(&"water_jump", feet, 2.6)
		&"lightning":
			var bolt := Color(0.7, 0.85, 1.0)
			FlipbookFx.play(&"jump_zap", feet, 2.4)
			Vfx.flash_light(feet, bolt, 3.0, 4.0, 0.12)
		&"shadow":
			var ink := Color(0.12, 0.05, 0.18)
			Vfx.burst(feet, ink, 16, 3.0, 0.14, 0.5, 1.0, Vector3.DOWN, 90.0, true)
			Vfx.ring(feet, 1.3, Color(0.35, 0.15, 0.5, 0.7), 0.3, 0.3)
		_:
			Vfx.ring(feet, 1.6, Color(0.85, 0.97, 1.0, 0.8), 0.3, 0.3)
			Vfx.burst(feet, Color(0.85, 0.97, 1.0), 12, 4.0, 0.06, 0.35, 0.0, Vector3.DOWN, 60.0)

## Fire's double jump: `clip` (front or back flip) wrapped in flame.
func _flame_boost(clip: StringName = FRONT_FLIP) -> void:
	if not play_action(clip, FRONT_FLIP_SPEED if clip == FRONT_FLIP else BACK_FLIP_SPEED, true):
		play_action(&"bend/flame_flip", 1.0, true)
	_squash(Vector3(0.88, 1.15, 0.88), 0.2)
	var feet := _movement.global_position
	var flame := Color(1.0, 0.5, 0.12)
	Sound.play(&"fire_burst", feet, -2.0)
	FlipbookFx.play(&"flame_jump", feet, 2.6)
	Vfx.flash_light(feet, flame, 3.0, 5.0, 0.2)

func _on_jumped() -> void:
	_squash(Vector3(0.9, 1.12, 0.9), 0.18)
	Sound.play(&"jump", _movement.global_position, -8.0)

func _on_landed(fall_speed: float) -> void:
	if _dead:
		return
	# Landing out of an air dodge / flame flip while already moving: go straight into the run.
	if _animation_tree != null and bool(_animation_tree.get("parameters/FullAction/active")):
		var airborne_clips := AIR_DODGE_CLIPS.values() + DOUBLE_JUMP_CLIPS.values() + MIXAMO_DOUBLE_JUMPS.values().map(func(entry: Array) -> StringName: return entry[0]) + [&"bend/air_dodge", &"bend/flame_flip", &"bend/air_recover", FRONT_FLIP]
		if _full_clip.animation in airborne_clips and _movement.get_move_direction().length_squared() > 0.01:
			_animation_tree.set("parameters/FullAction/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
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
	_rope_loop = _toggle_loop(_rope_loop, _movement.is_roped(), &"cyclone_loop", -10.0)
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

var _screw_left: float = 0.0

## Element air dodges: Fire blasts flame from its hands, Air screws through the air,
## Water rides a jet of water, Earth tucks and twists through a spray of rock.
func _air_dodge() -> void:
	var abilities := get_node_or_null(ability_controller_path) as AbilityController
	var element := abilities.get_element() if abilities != null else null
	var element_id: StringName = element.element_id if element != null else &""
	play_action(AIR_DODGE_CLIPS.get(element_id, &"bend/air_dodge"), 1.0, true)
	var travel := Vector3(_movement.velocity.x, 0.0, _movement.velocity.z).normalized()
	var center := _movement.global_position + Vector3.UP * 1.0
	match element_id:
		&"fire":
			Sound.play(&"fire_burst", center, -1.0)
			Vfx.flash_light(center, Color(1.0, 0.5, 0.15), 3.0, 5.0, 0.25)
			for pulse in range(4):
				var right := travel.cross(Vector3.UP)
				for side in [-1.0, 1.0]:
					var hand: Vector3 = _movement.global_position + Vector3.UP * 1.15 + right * 0.35 * float(side) - travel * 0.3
					Vfx.burst(hand, Color(1.0, 0.5, 0.12), 8, 9.0, 0.08, 0.3, 0.0, -travel, 14.0)
				await get_tree().create_timer(0.05).timeout
		&"air":
			Sound.play(&"wind_gust", center, -3.0)
			_screw_left = SCREW_SECONDS
			for pulse in range(4):
				Vfx.burst(_movement.global_position + Vector3.UP, Color(0.88, 0.97, 1.0), 6, 3.0, 0.06, 0.35, 0.0, -travel, 60.0)
				await get_tree().create_timer(0.06).timeout
		&"water":
			Sound.play(&"water_splash", center, -3.0)
			for pulse in range(4):
				Vfx.burst(_movement.global_position + Vector3.UP * 0.7 - travel * 0.4, Color(0.3, 0.75, 1.0), 9, 6.0, 0.07, 0.4, -9.0, -travel + Vector3.DOWN * 0.3, 30.0)
				await get_tree().create_timer(0.05).timeout
		&"earth":
			_stone_step(travel)
		_:
			Sound.play(&"rock_crack", center, -8.0)
			Vfx.burst(center, Color(0.55, 0.47, 0.38), 12, 4.0, 0.09, 0.45, -12.0, -travel, 70.0, true)
			Vfx.ring(center, 1.3, Color(0.8, 0.72, 0.6), 0.25, 0.3)

## Earth's air dodge: a stone slab juts out of thin air behind the feet; they kick off it and
## it crumbles away.
func _stone_step(travel: Vector3) -> void:
	var root := get_tree().current_scene
	if root == null:
		return
	var slab := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(1.3, 0.28, 1.0)
	mesh.material = Vfx.rock_material(Color(0.45, 0.37, 0.28))
	slab.mesh = mesh
	root.add_child(slab)
	var basis := Basis.looking_at(travel if not travel.is_zero_approx() else Vector3.FORWARD, Vector3.UP)
	slab.global_transform = Transform3D(basis * Basis(Vector3.RIGHT, -0.35), _movement.global_position - travel * 0.55 + Vector3.UP * 0.1)
	slab.scale = Vector3(0.2, 0.2, 0.2)
	Sound.play(&"rock_crack", slab.global_position, -2.0)
	Vfx.burst(slab.global_position, Color(0.6, 0.52, 0.42), 12, 4.0, 0.08, 0.4, -10.0, -travel, 60.0, true)
	var tween := slab.create_tween()
	tween.tween_property(slab, "scale", Vector3.ONE, 0.06).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(0.35)
	tween.tween_callback(func() -> void:
		Vfx.burst(slab.global_position, Color(0.55, 0.47, 0.38), 18, 4.0, 0.12, 0.6, -14.0, Vector3.DOWN, 90.0, true))
	tween.tween_property(slab, "scale", Vector3(0.05, 0.05, 0.05), 0.15).set_ease(Tween.EASE_IN)
	tween.tween_callback(slab.queue_free)

## Air's screwdriver spin: rolls the model around its waist along the direction of travel.
func _update_screw(delta: float) -> void:
	_screw_left = maxf(_screw_left - delta, 0.0)
	var angle := TAU * SCREW_TURNS * (1.0 - _screw_left / SCREW_SECONDS) if _screw_left > 0.0 else 0.0
	rotation.z = angle
	var pivot := Vector3.UP * 1.0
	position = (pivot - transform.basis.orthonormalized() * pivot if _screw_left > 0.0 else Vector3.ZERO) + Vector3.UP * _visual_y

## Wading sink / surfing lift applied to the model (CharacterMovement.get_visual_offset, eased).
var _visual_y: float = 0.0

func _update_lean(delta: float) -> void:
	if delta <= 0.0:
		return
	if _screw_left > 0.0 or position != Vector3.UP * _visual_y:
		_update_screw(delta)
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

## Adds every clip in the retargeted Mixamo file as library "mixamo" (one-shots).
func _register_mixamo_clips(source_player: AnimationPlayer) -> void:
	if source_player.has_animation_library(MIXAMO_LIBRARY) or not ResourceLoader.exists(MIXAMO_SOURCE):
		return
	var instance := (load(MIXAMO_SOURCE) as PackedScene).instantiate()
	var player := instance.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var library := AnimationLibrary.new()
	if player != null:
		for clip_name in player.get_animation_list():
			var clip := player.get_animation(clip_name).duplicate() as Animation
			# The wall run plays once: it lasts exactly one clip (playtest 2026-12-19), see below.
			var looped := String(clip_name).begins_with("Idle_") or clip_name in LOOPED_MIXAMO
			clip.loop_mode = Animation.LOOP_LINEAR if looped else Animation.LOOP_NONE
			library.add_animation(clip_name, clip)
	instance.free()
	source_player.add_animation_library(MIXAMO_LIBRARY, library)

## Adds the retargeted wall-run loops as library "wallrun" (false if the file is missing).
func _register_wall_run_clips(source_player: AnimationPlayer) -> bool:
	if source_player.has_animation_library(WALL_RUN_LIBRARY):
		return true
	var scene := load(WALL_RUN_SOURCE) as PackedScene if ResourceLoader.exists(WALL_RUN_SOURCE) else null
	if scene == null:
		return false
	var instance := scene.instantiate()
	var player := instance.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var library := AnimationLibrary.new()
	if player != null:
		for clip_name in [&"WallRun_L", &"WallRun_R"]:
			if player.has_animation(clip_name):
				var clip := player.get_animation(clip_name).duplicate() as Animation
				clip.loop_mode = Animation.LOOP_LINEAR
				library.add_animation(clip_name, clip)
	instance.free()
	if library.get_animation_list().size() < 2:
		push_warning("Wall-run clips missing from %s; falling back to Jog_Fwd." % WALL_RUN_SOURCE)
		return false
	return source_player.add_animation_library(WALL_RUN_LIBRARY, library) == OK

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
		var clip := ual2_player.get_animation(clip_name)
		if String(clip_name).begins_with("Idle_"):
			clip = clip.duplicate() as Animation
			clip.loop_mode = Animation.LOOP_LINEAR
		var clip_error: Error = library.add_animation(clip_name, clip)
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
		var chained := bool(_animation_tree.get("parameters/FullAction/active"))
		if chained:
			_full_slot = 1 - _full_slot   # crossfade from the clip still playing
		_full_clip = _full_slots[_full_slot]
		_full_clip.animation = animation_name
		var slot_name := "a" if _full_slot == 0 else "b"
		_animation_tree.set("parameters/FullSpeed_%s/scale" % slot_name, maxf(speed, 0.05))
		_animation_tree.set("parameters/FullSwitch/transition_request", slot_name)
		if not chained:
			_animation_tree.set("parameters/FullAction/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	else:
		_action_clip.animation = animation_name
		_animation_tree.set("parameters/ActionSpeed/scale", maxf(speed, 0.05))
		_animation_tree.set("parameters/Action/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	return true

## Cuts any playing action clip short (held abilities call this when they end).
func stop_actions() -> void:
	_abort_actions()

## When a dodge or dash ends, a clip still finishing must not freeze a fighter who is
## already running again (that read as sliding): fade it into the run.
func _on_dash_finished(style: StringName) -> void:
	if _animation_tree == null or not bool(_animation_tree.get("parameters/FullAction/active")):
		return
	var moving := _movement.get_move_direction().length_squared() > 0.01 or Vector2(_movement.velocity.x, _movement.velocity.z).length() > 2.0
	if style == &"air_dodge" and not _movement.is_grounded():
		return  # finish the air dodge pose while still airborne
	if moving or style in [&"pose", &"roll"]:
		_animation_tree.set("parameters/FullAction/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)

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
			clip.loop_mode = Animation.LOOP_LINEAR if String(clip_name).get_file() in LOOPED_BENDING_CLIPS else Animation.LOOP_NONE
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

## Training mode: stand back up after a knockout (rounds normally reload the arena instead).
func revive() -> void:
	if not _dead:
		return
	_dead = false
	if _playback != null:
		_playback.start(STATE_GROUND)

## A copy of this fighter's current model with its own AnimationPlayer (sharing every clip
## library), retargeted the same way as the rig, without shadows. Returns [root, player];
## empty if the rig isn't built. Used by Masquerade's shades (D45).
func make_animated_copy() -> Array:
	if _source_player == null or animation_source_scene == null:
		return []
	var root := Node3D.new()
	root.name = "AnimatedCopy"
	root.rotation.y = deg_to_rad(visual_yaw_offset_degrees)
	var animation_root := animation_source_scene.instantiate() as Node3D
	root.add_child(animation_root)
	var player := animation_root.get_node_or_null("AnimationPlayer") as AnimationPlayer
	var source_skeleton := animation_root.get_node_or_null("Armature/Skeleton3D") as Skeleton3D
	var scene: PackedScene = element_models.get(_model_element, character_scene) as PackedScene
	if player == null or source_skeleton == null or scene == null:
		root.free()
		return []
	for library in _source_player.get_animation_library_list():
		if not player.has_animation_library(library):
			player.add_animation_library(library, _source_player.get_animation_library(library))
	var mannequin := source_skeleton.get_node_or_null("Mannequin") as MeshInstance3D
	if mannequin != null:
		mannequin.visible = false
	var model := scene.instantiate() as Node3D
	_recolour(model)
	ToonStyle.apply(model, 0.0026)
	GroundDecal.keep_off(model)
	root.add_child(model)
	var target_skeleton := model.get_node_or_null("Armature/Skeleton3D") as Skeleton3D
	if target_skeleton == null:
		root.free()
		return []
	var retarget := RetargetModifier3D.new()
	retarget.profile = _make_matching_skeleton_profile(source_skeleton)
	source_skeleton.add_child(retarget)
	target_skeleton.reparent(retarget, true)
	for node in root.find_children("*", "GeometryInstance3D", true, false):
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return [root, player]

## The idle clip this fighter stands in.
## Steel's drawn greatsword: idle and jog in Mixamo's two-handed sword stance (the swings start and
## end in it), back to the element's own idle and jog when sheathed.
func set_sword_stance(on: bool) -> void:
	if _idle_node == null or _jog_node == null or on == _sword_stance:
		return
	if on and not (_source_player.has_animation(SWORD_IDLE) and _source_player.has_animation(SWORD_RUN)):
		return
	_sword_stance = on
	_idle_node.animation = SWORD_IDLE if on else _idle_for(_model_element)
	_jog_node.animation = SWORD_RUN if on else &"Jog_Fwd"

func is_sword_stance() -> bool:
	return _sword_stance

func get_idle_clip() -> StringName:
	return _idle_for(_model_element)

## Elements whose idle comes from another library (playtest 2026-12-19: Water folds her arms).
const IDLE_OVERRIDES: Dictionary = {&"water": &"ual2/Idle_FoldArms"}

func _idle_for(element_id: StringName) -> StringName:
	if IDLE_OVERRIDES.has(element_id) and _source_player != null and _source_player.has_animation(IDLE_OVERRIDES[element_id]):
		return IDLE_OVERRIDES[element_id]
	var clip := StringName("mixamo/Idle_%s" % element_id)
	return clip if _source_player != null and _source_player.has_animation(clip) else &"Idle"

## Swaps the whole character model for an element (models listed in element_models).
func apply_element_model(element_id: StringName) -> void:
	if _retarget_modifier == null or element_id == _model_element or not element_models.has(element_id):
		return
	var scene := element_models[element_id] as PackedScene
	if scene == null:
		return
	_model_element = element_id
	_swap_character(scene)

## Shows colour `index` (0 = the model's own colours, n = the element's alt_palettes[n - 1]),
## kept across element changes. Rebuilds the current model when the rig is already built.
func set_palette(index: int) -> void:
	if index == palette:
		return
	palette = index
	if _retarget_modifier != null and element_models.has(_model_element):
		_swap_character(element_models[_model_element])

## Recoloured copies of model materials, per source material and palette (shared by instances).
static var _palette_materials: Dictionary = {}

## Gives a freshly instanced model the current palette's colours (before ToonStyle converts it).
func _recolour(root: Node) -> void:
	if palette <= 0 or _model_element.is_empty():
		return
	var element := load("res://resources/elements/%s.tres" % _model_element) as ElementDefinition
	if element == null or palette > element.alt_palettes.size():
		return
	var colours: Dictionary = element.alt_palettes[palette - 1]
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh == null:
			continue
		for surface in range(mesh.mesh.get_surface_count()):
			var source := mesh.get_active_material(surface) as BaseMaterial3D
			if source == null or not colours.has(source.resource_name):
				continue
			var key := "%d:%s:%d" % [source.get_instance_id(), _model_element, palette]
			if not _palette_materials.has(key):
				var copy := source.duplicate() as BaseMaterial3D
				copy.resource_name = source.resource_name   # ToonStyle reads face_* names
				copy.albedo_color = colours[source.resource_name]
				if copy.emission_enabled:
					copy.emission = colours[source.resource_name]
				_palette_materials[key] = copy
			mesh.set_surface_override_material(surface, _palette_materials[key])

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
	_recolour(new_root)
	# Cel-shaded with an ink outline: the game's illustrated look.
	ToonStyle.apply(new_root, 0.0026)
	GroundDecal.keep_off(new_root)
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

## The visible model's skeleton (retargeted from the hidden animation source; swaps with the model).
func get_model_skeleton() -> Skeleton3D:
	return _target_skeleton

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
			var element_id: StringName = element.element_id if element != null else &""
			apply_element_model(element_id)
			_sword_stance = false
			if _jog_node != null:
				_jog_node.animation = &"Jog_Fwd"
			if _idle_node != null:
				_idle_node.animation = _idle_for(element_id))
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

var _was_launched: bool = false
var _dust_left: float = 0.0
var _last_knock_impulse: Vector3 = Vector3.ZERO
var _last_knock_time: int = -100000
var _was_wall_splatted: bool = false

## Launch tumbles, air recoveries and wall splats override everything else while they last.
## Edge-detected from movement state so it also works for online puppets.
func _update_hit_states() -> bool:
	var launched := _movement.is_launched()
	var splatted := _movement.is_wall_splatted()
	if splatted and not _was_wall_splatted:
		play_action(&"bend/wall_splat", 1.0, true)
	if _was_launched and not launched and not splatted and not _movement.is_grounded():
		play_action(&"bend/air_recover", 1.0, true)
		Sound.play(&"whoosh", _movement.global_position + Vector3.UP, -4.0)
		Vfx.ring(_movement.global_position + Vector3.UP * 0.8, 1.4, Color(1, 1, 1, 0.7), 0.25, 0.25)
	_was_launched = launched
	_was_wall_splatted = splatted
	if launched:
		_abort_actions()
		if _playback.get_current_node() != STATE_LAUNCHED:
			_playback.travel(STATE_LAUNCHED)
		_was_airborne = true
		return true
	if splatted:
		return true
	if _movement.is_shoved():
		# Dig in and skid back on the heels, kicking up a trail of dust.
		if _playback.get_current_node() != STATE_SHOVED:
			_abort_actions()
			_playback.travel(STATE_SHOVED)
		_dust_left -= get_physics_process_delta_time()
		if _dust_left <= 0.0:
			_dust_left = 0.05
			var feet := _movement.global_position + Vector3.UP * 0.08
			Vfx.burst(feet, Color(0.58, 0.52, 0.44), 5, 2.2, 0.09, 0.55, -2.0, Vector3.UP, 70.0, true)
		return true
	return false

## Async: waits a physics frame so the hit's knockback (and so its direction) is known.
func _on_damaged(amount: float, source: Node) -> void:
	if _animation_tree == null:
		return
	_flash_hit()
	# The hit fighter alone squashes from the blow (stronger for bigger hits); time never stops,
	# so they can still dodge out of the next attack (no hitstop, D40).
	if amount >= 4.0 and _screw_left <= 0.0:
		var squash := clampf(0.04 + amount * 0.003, 0.05, 0.12)
		_squash(Vector3(1.0 + squash * 0.6, 1.0 - squash, 1.0 + squash * 0.6), 0.32)
	if _movement != null and (_movement.is_knocked_down() or _movement.is_launched() or _movement.is_wall_splatted()):
		return
	# The knockback for this hit arrives right after the damage: decide once it has.
	var source_position := Vector3.INF
	var source_3d := source as Node3D
	if source_3d != null and is_instance_valid(source_3d):
		source_position = source_3d.global_position
	await get_tree().physics_frame
	if not is_inside_tree() or _dead or _movement.is_shoved() or _movement.is_launched() or _movement.is_knocked_down():
		return
	var side := _hit_side(source_position)
	var clip: StringName = HIT_CLIPS[side] if _source_player.has_animation(HIT_CLIPS[side]) else HIT_ANIMATION
	if amount >= HEAVY_HIT_DAMAGE:
		play_action(clip, 1.1, true)
		return
	# Don't let every chip of damage cancel the fighter's own attack animation.
	if bool(_animation_tree.get("parameters/Action/active")) and not (_action_clip.animation in HIT_CLIPS.values() or _action_clip.animation == HIT_ANIMATION):
		return
	play_action(clip, hit_reaction_speed)

## Which way a hit came from relative to where the fighter faces: front, back, left or right.
func _hit_side(source_position: Vector3) -> StringName:
	var from := Vector3.ZERO
	if source_position != Vector3.INF:
		from = source_position - _movement.global_position
	elif GameClock.now_msec() - _last_knock_time < 200 and not _last_knock_impulse.is_zero_approx():
		from = -_last_knock_impulse
	from.y = 0.0
	if from.length_squared() < 0.01:
		return &"front"
	from = from.normalized()
	var forward := -_movement.global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var along := from.dot(forward)
	var across := from.dot(forward.cross(Vector3.UP))
	if absf(along) >= absf(across):
		return &"front" if along > 0.0 else &"back"
	return &"right" if across > 0.0 else &"left"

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
	_idle_node = _animation_node(_idle_for(_model_element))
	ground_blend.add_blend_point(_idle_node, 0.0)
	ground_blend.add_blend_point(_animation_node("Walk"), 0.33)
	_jog_node = _animation_node("Jog_Fwd")
	ground_blend.add_blend_point(_jog_node, jog_speed_fraction)
	ground_blend.add_blend_point(_animation_node("Sprint"), 1.0)
	var ground_tree := AnimationNodeBlendTree.new()
	ground_tree.add_node("Blend", ground_blend, Vector2(-200.0, 0.0))
	ground_tree.add_node("Cadence", AnimationNodeTimeScale.new(), Vector2(0.0, 0.0))
	ground_tree.connect_node("Cadence", 0, "Blend")
	ground_tree.connect_node("output", 0, "Cadence")
	state_machine.add_node(STATE_GROUND, ground_tree)
	state_machine.add_node(STATE_JUMP_START, _animation_node("Jump_Start"))
	state_machine.add_node(STATE_JUMP, _animation_node("Jump"))
	state_machine.add_node(STATE_JUMP_LAND, _animation_node("Jump_Land"))
	# Mixamo wall run first, then the older "wallrun" loops, else forward jog as a placeholder.
	var wall_run_clip: StringName = &"wallrun/WallRun_L" if _has_wall_run_clips else &"Jog_Fwd"
	if _source_player.has_animation(MIXAMO_WALL_RUN[true]):
		wall_run_clip = MIXAMO_WALL_RUN[true]
	_wall_run_node = _animation_node(wall_run_clip)
	state_machine.add_node(STATE_WALL_RUN, _wall_run_node)
	_wall_jump_node = _animation_node(_wall_jump_animation)
	state_machine.add_node(STATE_WALL_JUMP, _wall_jump_node)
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
	var tumble_clip := &"bend/launch_tumble" if _source_player.has_animation(&"bend/launch_tumble") else &"Jump"
	state_machine.add_node(STATE_LAUNCHED, _animation_node(tumble_clip))
	var shove_clip := &"bend/shove_slide" if _source_player.has_animation(&"bend/shove_slide") else &"Idle"
	state_machine.add_node(STATE_SHOVED, _animation_node(shove_clip))

	var states: Array[StringName] = [STATE_GROUND, STATE_JUMP_START, STATE_JUMP, STATE_JUMP_LAND, STATE_ROLL, STATE_WALL_RUN, STATE_WALL_JUMP, STATE_DEATH, STATE_LEVITATE, STATE_SKATE, STATE_KNOCKDOWN, STATE_GETUP, STATE_LAUNCHED, STATE_SHOVED]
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
				# The controller exits Roll the moment the roll's movement ends; blend into the
				# run quickly so there's no upright pause in between.
				transition.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED
				transition.xfade_time = 0.07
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
	# Full-body layer on top (no bone filter) for moves that need the legs: two clip slots behind a
	# crossfade (see play_action) feeding one one-shot.
	var full_switch := AnimationNodeTransition.new()
	full_switch.xfade_time = 0.15
	for index in 2:
		var slot_name := "a" if index == 0 else "b"
		var clip := _animation_node(&"Idle")
		_full_slots.append(clip)
		full_switch.add_input(slot_name)
		root_tree.add_node("FullClip_" + slot_name, clip, Vector2(-200.0, 200.0 + 120.0 * index))
		root_tree.add_node("FullSpeed_" + slot_name, AnimationNodeTimeScale.new(), Vector2(0.0, 200.0 + 120.0 * index))
		root_tree.connect_node("FullSpeed_" + slot_name, 0, "FullClip_" + slot_name)
	_full_clip = _full_slots[0]
	root_tree.add_node("FullSwitch", full_switch, Vector2(200.0, 200.0))
	root_tree.connect_node("FullSwitch", 0, "FullSpeed_a")
	root_tree.connect_node("FullSwitch", 1, "FullSpeed_b")
	var full_action := AnimationNodeOneShot.new()
	full_action.fadein_time = 0.08
	full_action.fadeout_time = 0.2
	root_tree.add_node("FullAction", full_action, Vector2(400.0, 0.0))
	root_tree.connect_node("FullAction", 0, "Action")
	root_tree.connect_node("FullAction", 1, "FullSwitch")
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
