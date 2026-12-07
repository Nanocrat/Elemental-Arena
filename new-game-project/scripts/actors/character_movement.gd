class_name CharacterMovement
extends CharacterBody3D
## Physics and movement modes for a controllable third-person character.

signal wall_jump_started
signal jumped
signal air_jump_started
signal landed(fall_speed: float)
signal knocked_back(impulse: Vector3)
signal knocked_down
signal got_up
## Online: emitted on a remote player's fighter when a hit would push it; the owner applies it.
signal remote_hit(impulse: Vector3, stun: float, knockdown_seconds: float)

const NET_GROUNDED: int = 1
const NET_SKATING: int = 2
const NET_SPRINT: int = 4
const NET_LEVITATING: int = 8
const NET_STAGGERED: int = 16
const NET_KNOCKED_DOWN: int = 32
const NET_LYING: int = 64
const NET_GETTING_UP: int = 128
## Online: true on a fighter another peer controls. Its state is streamed in, not simulated.
var net_puppet: bool = false
var net_flags: int = NET_GROUNDED

enum MovementMode { NORMAL, DASH, ICE_SKATE, WALL_RUN }

@export var gravity_strength: float = 24.0
@export var falling_gravity_multiplier: float = 1.35
@export var ground_acceleration: float = 32.0
@export var ground_deceleration: float = 45.0
@export var air_acceleration: float = 9.0
@export var air_deceleration: float = 1.8
@export var base_speed: float = 6.5
@export var sprint_speed: float = 10.0
@export var jump_velocity: float = 9.5
@export var coyote_time: float = 0.12
@export var jump_buffer_time: float = 0.14
@export_range(0.0, 1.0, 0.05) var jump_release_multiplier: float = 0.45
@export var turn_speed: float = 12.0
@export var dash_speed: float = 16.0
@export var dash_duration: float = 0.22
@export var dash_cooldown: float = 0.65
@export_group("Wall Movement")
@export_range(0.3, 2.0, 0.05) var wall_detection_distance: float = 0.9
@export_range(0.3, 2.0, 0.05) var wall_run_wall_distance: float = 0.52
@export_range(1.0, 16.0, 0.1) var wall_run_speed: float = 8.0
@export_range(1.0, 12.0, 0.1) var wall_run_minimum_momentum: float = 4.0
@export_range(0.2, 4.0, 0.05) var wall_run_max_duration: float = 1.4
@export_range(0.0, 1.0, 0.01) var wall_run_gravity_multiplier: float = 0.15
@export_range(0.1, 20.0, 0.1) var wall_run_wall_correction: float = 8.0
@export_range(0.0, 1.0, 0.01) var wall_run_input_threshold: float = 0.3
@export_range(1.0, 20.0, 0.1) var wall_jump_upward_force: float = 10.0
@export_range(1.0, 20.0, 0.1) var wall_jump_outward_force: float = 7.0
@export_range(0.0, 1.0, 0.01) var wall_reattachment_delay: float = 0.3

@export_group("Air Traits")
@export_range(1.0, 20.0, 0.1) var air_jump_velocity: float = 9.0
@export_range(0.1, 10.0, 0.1) var levitate_max_seconds: float = 2.5
@export_range(0.0, 5.0, 0.05) var levitate_fall_speed: float = 0.5
@export_range(0.1, 5.0, 0.05) var levitate_regen_per_second: float = 1.25
@export_range(1.0, 4.0, 0.05) var levitate_air_control: float = 2.2
@export_group("Ice Skating")
@export_range(1.0, 30.0, 0.5) var ice_skate_speed: float = 13.5
@export_range(1.0, 60.0, 0.5) var ice_skate_acceleration: float = 9.0
## How fast the skate direction can carve toward the stick (radians-ish per second).
@export_range(0.5, 20.0, 0.1) var ice_skate_turn_rate: float = 4.0
## Momentum bleed while gliding faster than normal speed on the ground.
@export_range(0.5, 30.0, 0.5) var ice_glide_deceleration: float = 4.0
@export_group("Hit Reaction")
@export_range(0.0, 40.0, 0.5) var stagger_ground_friction: float = 9.0

## Set from the active element (ElementDefinition.air_jumps / can_levitate).
var max_air_jumps: int = 0
var can_levitate: bool = false
var can_ice_skate: bool = false
var can_ice_rail: bool = false
## Element traits (Air is floaty).
var gravity_scale: float = 1.0
var air_control: float = 1.0
@export_group("Ice Rail")
@export_range(0.5, 15.0, 0.25) var ice_rail_climb_speed: float = 6.0
var ice_rail_max_seconds: float = 4.0
var _railing: bool = false
var _rail_energy: float = 4.0
var _descend_held: bool = false
var _rail_time: float = 0.0
@export_group("Knockdown")
@export_range(0.1, 2.0, 0.05) var knockdown_getup_seconds: float = 0.8
var _knockdown_pending: bool = false
var _knockdown_wait: float = 0.0
var _knockdown_duration: float = 0.0
var _lying_left: float = 0.0
var _getup_left: float = 0.0
var _rail_track: IceTrack
var _rail_last_point: Vector3
signal ice_rail_started
signal ice_rail_ended
## Scales normal movement speed (e.g. slowed while channelling).
var speed_multiplier: float = 1.0
## Set every physics frame by a WaterZone the fighter is standing in (-INF when on land).
var water_surface_y: float = -INF
@export_group("Water")
@export_range(0.1, 1.0, 0.05) var wading_speed_multiplier: float = 0.6
const WATER_SURFACE_LAYER: int = 2
var _wading: bool = false
## How DASH mode should look: &"roll" plays the roll animation, &"run" keeps locomotion.
var dash_style: StringName = &"roll"

var movement_mode: MovementMode = MovementMode.NORMAL
var _air_jumps_left: int = 0
var _jump_fresh: bool = false
var _levitating: bool = false
var _skating: bool = false
var _levitate_energy: float = 2.5
var _stagger_left: float = 0.0
var _was_grounded: bool = true
var _last_vertical_speed: float = 0.0
var _requested_direction: Vector3 = Vector3.ZERO
var _sprint_active: bool = false
var _jump_held: bool = false
var _jump_buffer_left: float = 0.0
var _coyote_time_left: float = 0.0
var _dash_velocity: Vector3 = Vector3.ZERO
var _dash_time_left: float = 0.0
var _dash_cooldown_left: float = 0.0
var _skate_time_left: float = 0.0
var _wall_normal: Vector3 = Vector3.ZERO
var _wall_run_time_left: float = 0.0
var _wall_reattach_left: float = 0.0
var _input_locked: bool = false
var _facing_direction: Vector3 = Vector3.ZERO
var _facing_time_left: float = 0.0

func apply_element_traits(element: ElementDefinition) -> void:
	max_air_jumps = element.air_jumps if element != null else 0
	can_levitate = element.can_levitate if element != null else false
	can_ice_skate = element.can_ice_skate if element != null else false
	can_ice_rail = element.can_ice_rail if element != null else false
	gravity_scale = element.gravity_scale if element != null else 1.0
	air_control = element.air_control if element != null else 1.0
	levitate_max_seconds = element.levitate_seconds if element != null else 2.5
	ice_rail_max_seconds = element.ice_rail_seconds if element != null else 4.0
	_levitate_energy = minf(_levitate_energy, levitate_max_seconds)
	if not can_ice_rail:
		_end_rail()
	if not can_ice_skate:
		_skating = false
	# Water benders collide with lake surfaces (layer 2) and can stand/skate on them.
	set_collision_mask_value(WATER_SURFACE_LAYER, can_ice_skate)
	_air_jumps_left = mini(_air_jumps_left, max_air_jumps) if not is_on_floor() else max_air_jumps
	if not can_levitate:
		_levitating = false

## Knockback/launch from a hit. Cancels dashes and levitation and briefly removes control.
func apply_knockback(impulse: Vector3, stun: float = 0.0) -> void:
	if net_puppet:
		remote_hit.emit(impulse, stun, 0.0)
		return
	end_movement_ability()
	_end_rail()
	_levitating = false
	velocity.x = impulse.x
	velocity.z = impulse.z
	if impulse.y > 0.0:
		velocity.y = impulse.y
	_stagger_left = maxf(_stagger_left, stun)
	knocked_back.emit(impulse)

## Knocks the fighter off their feet: they fall, stay down `seconds` after landing, then get up.
func apply_knockdown(seconds: float) -> void:
	if seconds <= 0.0:
		return
	if net_puppet:
		remote_hit.emit(Vector3.ZERO, 0.0, seconds)
		return
	end_movement_ability()
	_end_rail()
	_levitating = false
	_knockdown_pending = true
	_knockdown_wait = 0.0
	_knockdown_duration = maxf(_knockdown_duration if is_knocked_down() else 0.0, seconds)
	_lying_left = 0.0
	_getup_left = 0.0
	_stagger_left = maxf(_stagger_left, 0.2)

## True from the hit until the fighter is back on their feet.
func is_knocked_down() -> bool:
	if net_puppet:
		return net_flags & NET_KNOCKED_DOWN != 0
	return _knockdown_pending or _lying_left > 0.0 or _getup_left > 0.0

func is_lying_down() -> bool:
	if net_puppet:
		return net_flags & NET_LYING != 0
	return _lying_left > 0.0

func is_getting_up() -> bool:
	if net_puppet:
		return net_flags & NET_GETTING_UP != 0
	return _getup_left > 0.0 and _lying_left <= 0.0

func _update_knockdown(delta: float, grounded: bool) -> void:
	if not is_knocked_down():
		return
	if _knockdown_pending:
		_knockdown_wait += delta
		if grounded and _knockdown_wait > 0.15 and velocity.y <= 0.1:
			_knockdown_pending = false
			_lying_left = _knockdown_duration
			knocked_down.emit()
	elif _lying_left > 0.0:
		_lying_left -= delta
		if _lying_left <= 0.0:
			_getup_left = knockdown_getup_seconds
			got_up.emit()
	else:
		_getup_left = maxf(_getup_left - delta, 0.0)
		if _getup_left <= 0.0:
			_knockdown_duration = 0.0
	# Downed fighters can't act until they're up (stagger also blocks abilities).
	if is_knocked_down():
		_stagger_left = maxf(_stagger_left, 0.05)

## Directly sets velocity for self-propelled moves (leaps, slams).
func launch(new_velocity: Vector3) -> void:
	end_movement_ability()
	_end_rail()
	_levitating = false
	velocity = new_velocity

func refund_air_jump() -> void:
	_air_jumps_left = max_air_jumps

func is_staggered() -> bool:
	if net_puppet:
		return net_flags & NET_STAGGERED != 0
	return _stagger_left > 0.0

## Dodge key held: dives while ice-railing.
func set_descend_held(held: bool) -> void:
	_descend_held = held and not _input_locked

func is_rail_skating() -> bool:
	return _railing

func get_rail_fraction() -> float:
	return clampf(_rail_energy / maxf(ice_rail_max_seconds, 0.01), 0.0, 1.0)

func _end_rail() -> void:
	if not _railing:
		return
	_railing = false
	set_collision_mask_value(WATER_SURFACE_LAYER, can_ice_skate)
	if is_instance_valid(_rail_track):
		_rail_track.finish()
	_rail_track = null
	ice_rail_ended.emit()

## Lays track under the rider every ~0.5 m.
func _lay_track() -> void:
	if not is_inside_tree():
		return
	var feet := global_position - Vector3.UP * 0.02
	if _rail_track == null or not is_instance_valid(_rail_track):
		_rail_track = IceTrack.new()
		var root := get_tree().current_scene if get_tree().current_scene != null else get_tree().root
		root.add_child(_rail_track)
		_rail_track.add_point(feet)
		_rail_last_point = feet
		return
	if feet.distance_to(_rail_last_point) >= 0.5:
		_rail_track.add_point(feet)
		_rail_last_point = feet

func is_wading() -> bool:
	return _wading

func is_skating() -> bool:
	return net_flags & NET_SKATING != 0 if net_puppet else _skating

## is_on_floor() for local fighters; the streamed flag for online puppets.
func is_grounded() -> bool:
	return net_flags & NET_GROUNDED != 0 if net_puppet else is_on_floor()

## Packs the state an online puppet needs to animate (see NET_* flags).
func get_net_flags() -> int:
	var flags := 0
	if is_on_floor():
		flags |= NET_GROUNDED
	if _skating:
		flags |= NET_SKATING
	if _sprint_active:
		flags |= NET_SPRINT
	if _levitating:
		flags |= NET_LEVITATING
	if _stagger_left > 0.0:
		flags |= NET_STAGGERED
	if is_knocked_down():
		flags |= NET_KNOCKED_DOWN
	if is_lying_down():
		flags |= NET_LYING
	if is_getting_up():
		flags |= NET_GETTING_UP
	return flags

## Sliding on ice momentum after letting go of sprint.
func is_gliding() -> bool:
	return can_ice_skate and not _skating and movement_mode == MovementMode.NORMAL and is_grounded() \
		and Vector2(velocity.x, velocity.z).length() > base_speed * 1.25

func is_levitating() -> bool:
	return net_flags & NET_LEVITATING != 0 if net_puppet else _levitating

func get_levitate_fraction() -> float:
	return clampf(_levitate_energy / maxf(levitate_max_seconds, 0.01), 0.0, 1.0)

func get_move_direction() -> Vector3:
	return _requested_direction

## Temporarily turns the character toward a direction (e.g. while attacking) regardless of movement.
func face_direction(direction: Vector3, duration: float) -> void:
	direction.y = 0.0
	if direction.is_zero_approx() or duration <= 0.0:
		return
	_facing_direction = direction.normalized()
	_facing_time_left = duration

## Locks all player/AI-driven movement (used for death, stuns, match end).
func set_input_locked(locked: bool) -> void:
	_input_locked = locked
	if locked:
		_requested_direction = Vector3.ZERO
		_sprint_active = false
		_jump_held = false
		_jump_buffer_left = 0.0
		end_movement_ability()

func is_input_locked() -> bool:
	return _input_locked

func set_move_direction(direction: Vector3) -> void:
	if _input_locked:
		direction = Vector3.ZERO
	direction.y = 0.0
	_requested_direction = direction.normalized()

func set_move_input(input_vector: Vector2) -> void:
	set_move_direction(Vector3(input_vector.x, 0.0, input_vector.y).rotated(Vector3.UP, rotation.y))

func set_sprint_active(active: bool) -> void:
	_sprint_active = active and not _input_locked

func is_sprint_active() -> bool:
	return net_flags & NET_SPRINT != 0 if net_puppet else _sprint_active

func jump() -> void:
	if _input_locked:
		return
	_jump_held = true
	_jump_fresh = true
	_jump_buffer_left = jump_buffer_time

func release_jump() -> void:
	_jump_held = false
	_levitating = false
	if velocity.y > 0.0:
		velocity.y *= jump_release_multiplier

func dodge() -> void:
	if is_knocked_down():
		return
	if _railing:
		return  # Ctrl dives instead while ice-railing.
	if _input_locked or _dash_cooldown_left > 0.0:
		return
	var direction := _requested_direction
	if direction.is_zero_approx():
		direction = -global_transform.basis.z
		direction.y = 0.0
	request_dash(direction, dash_speed, dash_duration)
	if movement_mode == MovementMode.DASH:
		_dash_cooldown_left = dash_cooldown

func request_dash(direction: Vector3, speed: float, duration: float) -> void:
	direction.y = 0.0
	if duration <= 0.0 or speed <= 0.0 or direction.is_zero_approx():
		end_movement_ability()
		return
	if movement_mode == MovementMode.WALL_RUN:
		_wall_reattach_left = wall_reattachment_delay
	_dash_velocity = direction.normalized() * speed
	_dash_time_left = duration
	_skate_time_left = 0.0
	_wall_run_time_left = 0.0
	_wall_normal = Vector3.ZERO
	movement_mode = MovementMode.DASH

func begin_ice_skate(duration: float) -> void:
	if duration <= 0.0:
		end_movement_ability()
		return
	_skate_time_left = duration
	_dash_time_left = 0.0
	_wall_run_time_left = 0.0
	_wall_normal = Vector3.ZERO
	movement_mode = MovementMode.ICE_SKATE

func end_movement_ability() -> void:
	movement_mode = MovementMode.NORMAL
	_dash_time_left = 0.0
	_skate_time_left = 0.0
	_wall_run_time_left = 0.0
	_wall_normal = Vector3.ZERO

func _physics_process(delta: float) -> void:
	_dash_cooldown_left = maxf(_dash_cooldown_left - delta, 0.0)
	_wall_reattach_left = maxf(_wall_reattach_left - delta, 0.0)
	_stagger_left = maxf(_stagger_left - delta, 0.0)
	_update_knockdown(delta, is_on_floor())
	_wading = global_position.y < water_surface_y - 0.25
	water_surface_y = -INF
	var grounded := is_on_floor()
	if grounded:
		_coyote_time_left = coyote_time
		_air_jumps_left = max_air_jumps
		_levitating = false
		_levitate_energy = minf(_levitate_energy + levitate_regen_per_second * delta, levitate_max_seconds)
		if not _railing:
			_rail_energy = minf(_rail_energy + 1.0 * delta, ice_rail_max_seconds)
		if not _was_grounded:
			landed.emit(maxf(-_last_vertical_speed, 0.0))
	else:
		_coyote_time_left = maxf(_coyote_time_left - delta, 0.0)
	_was_grounded = grounded

	_facing_time_left = maxf(_facing_time_left - delta, 0.0)
	var facing_target := _facing_direction if _facing_time_left > 0.0 else _requested_direction
	if facing_target.length_squared() > 0.001 and _stagger_left <= 0.0:
		var facing_angle := atan2(-facing_target.x, -facing_target.z)
		var turn_rate := turn_speed * 2.0 if _facing_time_left > 0.0 else turn_speed
		rotation.y = lerp_angle(rotation.y, facing_angle, minf(turn_rate * delta, 1.0))

	# Dash and skating take priority. Wall runs only start in normal airborne movement.
	if movement_mode == MovementMode.WALL_RUN:
		if grounded or not _refresh_wall_run(delta):
			_detach_from_wall(true)
	elif movement_mode == MovementMode.NORMAL and not grounded and _wall_reattach_left <= 0.0 and not _railing:
		_try_start_wall_run()

	_update_ice_rail(delta, grounded)
	var wall_jumped := false
	if _jump_buffer_left > 0.0 and movement_mode == MovementMode.WALL_RUN:
		_perform_wall_jump()
		wall_jumped = true
	elif _jump_buffer_left > 0.0 and (grounded or _coyote_time_left > 0.0) and not _railing and not is_knocked_down():
		if movement_mode != MovementMode.NORMAL:
			end_movement_ability()
		velocity.y = jump_velocity
		if not _jump_held:
			velocity.y *= jump_release_multiplier
		_coyote_time_left = 0.0
		_jump_buffer_left = 0.0
		jumped.emit()
	elif _jump_fresh and _air_jumps_left > 0 and _stagger_left <= 0.0 \
			and (movement_mode == MovementMode.NORMAL or movement_mode == MovementMode.DASH):
		_perform_air_jump()
	elif _jump_buffer_left > 0.0:
		_jump_buffer_left = maxf(_jump_buffer_left - delta, 0.0)
	_jump_fresh = false

	# Hold jump while falling to levitate (element trait).
	_levitating = can_levitate and _jump_held and not grounded and not _input_locked \
		and movement_mode == MovementMode.NORMAL and _stagger_left <= 0.0 \
		and velocity.y <= 0.5 and _levitate_energy > 0.0

	if _railing:
		# Rail riding: Jump climbs, Dodge dives, neither holds the height.
		var climb := (1.0 if _jump_held else 0.0) - (1.0 if _descend_held else 0.0)
		velocity.y = move_toward(velocity.y, climb * ice_rail_climb_speed, 40.0 * delta)
	elif movement_mode == MovementMode.WALL_RUN:
		velocity.y = maxf(velocity.y - gravity_strength * wall_run_gravity_multiplier * delta, -2.0)
	elif _levitating:
		velocity.y = move_toward(velocity.y, -levitate_fall_speed, 45.0 * delta)
		_levitate_energy = maxf(_levitate_energy - delta, 0.0)
	elif not grounded:
		var gravity_multiplier := falling_gravity_multiplier if velocity.y < 0.0 else 1.0
		if gravity_scale < 1.0:
			gravity_multiplier = minf(gravity_multiplier, 1.1)  # floaty fighters don't plummet
		velocity.y -= gravity_strength * gravity_multiplier * gravity_scale * delta
	elif velocity.y < 0.0:
		velocity.y = 0.0

	var acceleration := ground_acceleration if grounded else air_acceleration * air_control
	if _levitating:
		acceleration *= levitate_air_control
	if _stagger_left > 0.0 and movement_mode == MovementMode.NORMAL:
		var friction := stagger_ground_friction if grounded else 1.0
		if _lying_left > 0.0 or _getup_left > 0.0:
			friction = 40.0  # a downed fighter skids to a stop instead of sliding along the ground
		velocity.x = move_toward(velocity.x, 0.0, friction * delta)
		velocity.z = move_toward(velocity.z, 0.0, friction * delta)
	elif movement_mode == MovementMode.DASH and _dash_time_left > 0.0:
		velocity.x = _dash_velocity.x
		velocity.z = _dash_velocity.z
		_dash_time_left -= delta
		if _dash_time_left <= 0.0:
			end_movement_ability()
	elif movement_mode == MovementMode.ICE_SKATE and _skate_time_left > 0.0:
		var skate_target := _requested_direction * base_speed * 1.6
		velocity.x = move_toward(velocity.x, skate_target.x, acceleration * 0.45 * delta)
		velocity.z = move_toward(velocity.z, skate_target.z, acceleration * 0.45 * delta)
		_skate_time_left -= delta
		if _skate_time_left <= 0.0:
			end_movement_ability()
	elif movement_mode == MovementMode.WALL_RUN and not wall_jumped:
		_apply_wall_run_movement(delta)
	else:
		var has_move_input := _requested_direction.length_squared() > 0.001
		_skating = can_ice_skate and (grounded or _railing) and _sprint_active and has_move_input and not _input_locked
		if _skating:
			_apply_ice_skate(delta)
		else:
			var target_speed := (sprint_speed if _sprint_active else base_speed) * speed_multiplier
			if _wading:
				target_speed *= wading_speed_multiplier
			var target_velocity := _requested_direction * target_speed
			var deceleration := ground_deceleration if grounded else air_deceleration
			var rate := acceleration if has_move_input else deceleration
			# Ice benders keep their momentum: bleed speed slowly instead of stopping dead.
			var planar_speed := Vector2(velocity.x, velocity.z).length()
			if can_ice_skate and grounded and planar_speed > target_speed + 0.5:
				rate = ice_glide_deceleration
				if has_move_input:
					_carve_toward(_requested_direction, delta)
			velocity.x = move_toward(velocity.x, target_velocity.x, rate * delta)
			velocity.z = move_toward(velocity.z, target_velocity.z, rate * delta)
	_last_vertical_speed = velocity.y
	move_and_slide()
	if _railing:
		_lay_track()

## Skating carves: the velocity turns gradually toward the stick while speed builds up.
func _apply_ice_skate(delta: float) -> void:
	var planar := Vector3(velocity.x, 0.0, velocity.z)
	var speed := planar.length()
	if speed < 1.0:
		planar = _requested_direction * maxf(speed, 1.0)
		speed = planar.length()
	_carve_toward(_requested_direction, delta)
	planar = Vector3(velocity.x, 0.0, velocity.z)
	var direction := planar.normalized() if planar.length() > 0.01 else _requested_direction
	speed = move_toward(speed, ice_skate_speed * speed_multiplier, ice_skate_acceleration * delta)
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed

func _carve_toward(wanted: Vector3, delta: float) -> void:
	var planar := Vector3(velocity.x, 0.0, velocity.z)
	var speed := planar.length()
	if speed < 0.5 or wanted.is_zero_approx():
		velocity.x = wanted.x * maxf(speed, 1.0)
		velocity.z = wanted.z * maxf(speed, 1.0)
		return
	var current := planar / speed
	var angle := current.signed_angle_to(wanted, Vector3.UP)
	var step := clampf(angle, -ice_skate_turn_rate * delta, ice_skate_turn_rate * delta)
	var turned := current.rotated(Vector3.UP, step)
	velocity.x = turned.x * speed
	velocity.z = turned.z * speed

## Starts/maintains/ends the Water bender's ice rail.
func _update_ice_rail(delta: float, grounded: bool) -> void:
	if not can_ice_rail:
		return
	var skating_now := can_ice_skate and _sprint_active and _requested_direction.length_squared() > 0.001 and not _input_locked
	if not _railing:
		# Jump while skating on the ground starts climbing a rail instead of a normal jump.
		if _jump_fresh and grounded and skating_now and _rail_energy > 0.4 and _stagger_left <= 0.0 \
				and movement_mode == MovementMode.NORMAL:
			_railing = true
			_rail_time = 0.0
			# Ride through our own fresh track; it becomes solid again when the ride ends.
			set_collision_mask_value(WATER_SURFACE_LAYER, false)
			_jump_fresh = false
			_jump_buffer_left = 0.0
			ice_rail_started.emit()
		return
	_rail_energy = maxf(_rail_energy - delta, 0.0)
	_rail_time += delta
	# Back on real ground (diving down, or just levelled out at ground height): normal skating resumes.
	var touched_ground := not _jump_held and velocity.y <= 0.05 and _rail_time > 0.3 and _ground_distance() < 0.2
	if not skating_now or _rail_energy <= 0.0 or _stagger_left > 0.0 or movement_mode != MovementMode.NORMAL or touched_ground:
		_end_rail()

## Distance to real ground (layer 1) below the feet, ignoring ice tracks.
func _ground_distance() -> float:
	var world := get_world_3d()
	if world == null:
		return INF
	var origin := global_position + Vector3.UP * 0.1
	var query := PhysicsRayQueryParameters3D.create(origin, origin + Vector3.DOWN * 3.0, 1, [get_rid()])
	var hit := world.direct_space_state.intersect_ray(query)
	return INF if hit.is_empty() else origin.distance_to(hit.position) - 0.1

func _perform_air_jump() -> void:
	_air_jumps_left -= 1
	if movement_mode == MovementMode.DASH:
		end_movement_ability()
	velocity.y = air_jump_velocity
	# Redirect momentum toward the stick so the double jump can change course.
	if _requested_direction.length_squared() > 0.001:
		var planar_speed := maxf(Vector2(velocity.x, velocity.z).length(), base_speed)
		velocity.x = _requested_direction.x * planar_speed
		velocity.z = _requested_direction.z * planar_speed
	_jump_buffer_left = 0.0
	air_jump_started.emit()

func _try_start_wall_run() -> void:
	if _requested_direction.length_squared() < 0.001:
		return
	var planar_velocity := Vector3(velocity.x, 0.0, velocity.z)
	if planar_velocity.length() < wall_run_minimum_momentum:
		return
	var wall_hit := _find_side_wall()
	if wall_hit.is_empty():
		return
	var normal: Vector3 = wall_hit.normal
	var along_wall := _requested_direction.slide(normal)
	if along_wall.length() < wall_run_input_threshold:
		return
	_wall_normal = normal
	_wall_run_time_left = wall_run_max_duration
	_air_jumps_left = max_air_jumps
	movement_mode = MovementMode.WALL_RUN

func _find_side_wall() -> Dictionary:
	var side := global_transform.basis.x.normalized()
	var left_hit := _raycast_wall(-side, wall_detection_distance)
	var right_hit := _raycast_wall(side, wall_detection_distance)
	if left_hit.is_empty():
		return right_hit
	if right_hit.is_empty():
		return left_hit
	return left_hit if left_hit.distance <= right_hit.distance else right_hit

func _raycast_wall(direction: Vector3, distance: float) -> Dictionary:
	var world := get_world_3d()
	if world == null:
		return {}
	var origin := global_position + Vector3.UP * 0.9
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * distance, collision_mask, [get_rid()])
	query.collide_with_areas = false
	var hit := world.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return {}
	var normal: Vector3 = hit.normal
	# Reject floors, ceilings, steep ledges, and non-static actors as run surfaces.
	if absf(normal.y) > 0.35 or not (hit.collider is StaticBody3D):
		return {}
	hit["distance"] = origin.distance_to(hit.position)
	return hit

func _refresh_wall_run(_delta: float) -> bool:
	if _requested_direction.length_squared() < 0.001:
		return false
	if _requested_direction.dot(_wall_normal) > 0.45:
		return false
	var along_wall := _requested_direction.slide(_wall_normal)
	if along_wall.length() < wall_run_input_threshold:
		return false
	var hit := _raycast_wall(-_wall_normal, wall_detection_distance + 0.25)
	if hit.is_empty():
		return false
	var hit_normal: Vector3 = hit.normal
	# Detach at sharp corners rather than snapping to a different wall normal.
	if hit_normal.dot(_wall_normal) < 0.65:
		return false
	_wall_normal = _wall_normal.slerp(hit_normal, 0.2).normalized()
	return true

func _apply_wall_run_movement(delta: float) -> void:
	var tangent := _requested_direction.slide(_wall_normal).normalized()
	if tangent.is_zero_approx():
		_detach_from_wall(true)
		return
	var planar_velocity := Vector3(velocity.x, 0.0, velocity.z)
	var current_tangent_speed := planar_velocity.dot(tangent)
	var target_speed := maxf(wall_run_speed, current_tangent_speed)
	var next_planar_velocity := tangent * move_toward(current_tangent_speed, target_speed, air_acceleration * delta)
	var wall_hit := _raycast_wall(-_wall_normal, wall_detection_distance + 0.25)
	if not wall_hit.is_empty():
		var distance_error: float = wall_hit.distance - wall_run_wall_distance
		var correction := clampf(distance_error * wall_run_wall_correction, -2.0, 2.0)
		next_planar_velocity -= _wall_normal * correction
	velocity.x = next_planar_velocity.x
	velocity.z = next_planar_velocity.z
	_wall_run_time_left -= delta
	if _wall_run_time_left <= 0.0:
		_detach_from_wall(true)

func _perform_wall_jump() -> void:
	var tangent_momentum := Vector3(velocity.x, 0.0, velocity.z).slide(_wall_normal)
	velocity.x = tangent_momentum.x + _wall_normal.x * wall_jump_outward_force
	velocity.z = tangent_momentum.z + _wall_normal.z * wall_jump_outward_force
	velocity.y = wall_jump_upward_force
	_jump_buffer_left = 0.0
	_coyote_time_left = 0.0
	_detach_from_wall(true)
	wall_jump_started.emit()

func _detach_from_wall(apply_reattach_delay: bool) -> void:
	if movement_mode == MovementMode.WALL_RUN:
		movement_mode = MovementMode.NORMAL
	_wall_normal = Vector3.ZERO
	_wall_run_time_left = 0.0
	if apply_reattach_delay:
		_wall_reattach_left = wall_reattachment_delay
