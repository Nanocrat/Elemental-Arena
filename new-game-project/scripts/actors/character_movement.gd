class_name CharacterMovement
extends CharacterBody3D
## Physics and movement modes for a controllable third-person character.

signal wall_jump_started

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

var movement_mode: MovementMode = MovementMode.NORMAL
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
	return _sprint_active

func jump() -> void:
	if _input_locked:
		return
	_jump_held = true
	_jump_buffer_left = jump_buffer_time

func release_jump() -> void:
	_jump_held = false
	if velocity.y > 0.0:
		velocity.y *= jump_release_multiplier

func dodge() -> void:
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
	var grounded := is_on_floor()
	if grounded:
		_coyote_time_left = coyote_time
	else:
		_coyote_time_left = maxf(_coyote_time_left - delta, 0.0)

	_facing_time_left = maxf(_facing_time_left - delta, 0.0)
	var facing_target := _facing_direction if _facing_time_left > 0.0 else _requested_direction
	if facing_target.length_squared() > 0.001:
		var facing_angle := atan2(-facing_target.x, -facing_target.z)
		var turn_rate := turn_speed * 2.0 if _facing_time_left > 0.0 else turn_speed
		rotation.y = lerp_angle(rotation.y, facing_angle, minf(turn_rate * delta, 1.0))

	# Dash and skating take priority. Wall runs only start in normal airborne movement.
	if movement_mode == MovementMode.WALL_RUN:
		if grounded or not _refresh_wall_run(delta):
			_detach_from_wall(true)
	elif movement_mode == MovementMode.NORMAL and not grounded and _wall_reattach_left <= 0.0:
		_try_start_wall_run()

	var wall_jumped := false
	if _jump_buffer_left > 0.0 and movement_mode == MovementMode.WALL_RUN:
		_perform_wall_jump()
		wall_jumped = true
	elif _jump_buffer_left > 0.0 and (grounded or _coyote_time_left > 0.0):
		if movement_mode != MovementMode.NORMAL:
			end_movement_ability()
		velocity.y = jump_velocity
		if not _jump_held:
			velocity.y *= jump_release_multiplier
		_coyote_time_left = 0.0
		_jump_buffer_left = 0.0
	elif _jump_buffer_left > 0.0:
		_jump_buffer_left = maxf(_jump_buffer_left - delta, 0.0)

	if movement_mode == MovementMode.WALL_RUN:
		velocity.y = maxf(velocity.y - gravity_strength * wall_run_gravity_multiplier * delta, -2.0)
	elif not grounded:
		var gravity_multiplier := falling_gravity_multiplier if velocity.y < 0.0 else 1.0
		velocity.y -= gravity_strength * gravity_multiplier * delta
	elif velocity.y < 0.0:
		velocity.y = 0.0

	var acceleration := ground_acceleration if grounded else air_acceleration
	if movement_mode == MovementMode.DASH and _dash_time_left > 0.0:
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
		var target_speed := sprint_speed if _sprint_active else base_speed
		var target_velocity := _requested_direction * target_speed
		var has_move_input := _requested_direction.length_squared() > 0.001
		var deceleration := ground_deceleration if grounded else air_deceleration
		var rate := acceleration if has_move_input else deceleration
		velocity.x = move_toward(velocity.x, target_velocity.x, rate * delta)
		velocity.z = move_toward(velocity.z, target_velocity.z, rate * delta)
	move_and_slide()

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
