class_name FlameStreamExecutor
extends AbilityExecutor
## Channelled fire breath. Release the key (or hit max duration / overheat) to stop.

var _stream: FlameStreamDefinition
var _movement: CharacterMovement
var _aim_provider: AimProvider
var _direction: Vector3
var _elapsed: float = 0.0
var _tick_left: float = 0.0
## The stream cone (fire/breath_stream), stretched to the hitbox cone and re-aimed every frame,
## and the flames, embers, soot and light blown down it (fire/breath_flames).
var _cone: VfxPlayer
var _flames: VfxPlayer
## Where the drawn cone starts, ahead of the mouth (so it doesn't come out of the head).
const VISUAL_START: float = 0.3
## Cone_Open's end radius at unit length.
const CONE_MESH_RADIUS: float = 0.48
var _released: bool = false
## While the stream touches someone, one tick in every CONTACT_SECONDS is felt (impact, hit sound, hit
## marker); the first touch always is. The other ticks only show their damage.
const CONTACT_SECONDS: float = 0.2
const CONTACT_FEEL: float = 0.35
var _contact_left: float = 0.0
var danger_center: Vector3
var danger_radius: float = 0.0
var _scorch_points: Array[Vector3] = []
const SCORCH_SPACING: float = 1.2
var _loop: AudioStreamPlayer3D

func activate(aim: AimContext) -> bool:
	_stream = definition as FlameStreamDefinition
	if _stream == null or aim == null or user == null:
		return false
	_movement = user as CharacterMovement
	_aim_provider = user.get_node_or_null("AimProvider") as AimProvider
	_direction = _aim_direction(aim)
	if _movement != null:
		_movement.speed_multiplier = _stream.move_speed_multiplier
	_build_effects()
	add_to_group(&"danger_zone")
	_loop = Sound.loop(&"fire_breath_loop", user, 0.0)
	return true

func release(_aim: AimContext) -> void:
	# Keep a minimum burst so a tap still produces a short puff of flame.
	_released = true

func _physics_process(delta: float) -> void:
	if _stream == null:
		return
	_elapsed += delta
	if _elapsed >= _stream.max_duration or (_released and _elapsed >= 0.25):
		_stop()
		return
	if _aim_provider != null:
		_direction = _direction.slerp(_aim_direction(_aim_provider.get_aim_context()), minf(delta * 14.0, 1.0)).normalized()
	if _movement != null:
		_movement.face_direction(Vector3(_direction.x, 0.0, _direction.z), 0.15)
	_orient_effects()
	danger_center = _mouth() + _direction * _stream.stream_range * 0.5
	danger_radius = _stream.stream_range * 0.55
	add_heat(_stream.heat_per_second * delta)
	if _stream == null:   # that overheated him, which ends the move
		return
	_tick_left -= delta
	if _tick_left > 0.0:
		return
	_tick_left = _stream.tick_interval
	_burn()

func _aim_direction(aim: AimContext) -> Vector3:
	var origin := _mouth()
	var direction := (aim.target_position - origin) if aim.has_target_position else aim.direction
	if direction.is_zero_approx():
		direction = -user.global_transform.basis.z
	direction = direction.normalized()
	# Keep the stream roughly level so it doesn't just scorch the floor.
	direction.y = clampf(direction.y, -0.35, 0.5)
	return direction.normalized()

func _mouth() -> Vector3:
	return user.global_position + Vector3.UP * 1.3

## Where the stream meets the ground (or the ground under its tip) catches fire.
func _scorch_ground() -> void:
	var origin := _mouth()
	var tip := origin + _direction * _stream.stream_range
	var hit := user.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(origin, tip, 1, CombatQuery.collect_rids(user)))
	var point: Vector3
	if not hit.is_empty() and (hit.normal as Vector3).y > 0.5 and HealthComponent.find_on(hit.get("collider") as Node) == null:
		point = hit.position
	else:
		var reach := tip if hit.is_empty() else (hit.position as Vector3) - _direction * 0.3
		var ground := CombatQuery.ground_below(user, reach, user, 0.5, 2.5)
		if ground.is_empty():
			return
		point = ground.position
	# Scatter across the cone so a burst lights a patch, not a single spot.
	var side := _direction.cross(Vector3.UP).normalized()
	point += side * randf_range(-1.2, 1.2) - Vector3(_direction.x, 0.0, _direction.z).normalized() * randf_range(0.0, 2.0)
	var ground_again := CombatQuery.ground_below(user, point, user, 1.5, 3.0)
	if ground_again.is_empty():
		return
	point = ground_again.position
	for previous in _scorch_points:
		if previous.distance_to(point) < SCORCH_SPACING:
			return
	_scorch_points.append(point)
	var hazard := ElementalHazard.new()
	hazard.ignites_grass = true
	hazard.configure(user, 0.9, 3.0, 0.3, 2.0, _stream.flame_color)
	get_tree().current_scene.add_child(hazard)
	hazard.global_position = point

func _burn() -> void:
	_scorch_ground()
	var origin := _mouth()
	var half_range := _stream.stream_range * 0.5
	_contact_left -= _stream.tick_interval
	var feel := CONTACT_FEEL if _contact_left <= 0.001 else 0.0
	var touched := false
	var minimum_dot := cos(deg_to_rad(_stream.cone_half_angle_degrees))
	for target in CombatQuery.targets_in_sphere(user, origin + _direction * half_range, half_range + 0.8, user):
		var to_target := target.global_position + Vector3.UP - origin
		var distance := to_target.length()
		if distance > _stream.stream_range + 0.5:
			continue
		# Generous near the mouth (anything in front of it), the cone further out; never behind.
		var facing := to_target.normalized().dot(_direction)
		if facing < (minimum_dot if distance > 1.5 else 0.0):
			continue
		if DamageService.apply_hit(target, _stream.tick_damage, user, _direction, _stream.push_speed, 0.0, 0.15, _stream.flame_color, feel):
			touched = true
	if not touched:
		_contact_left = 0.0
	elif feel > 0.0:
		_contact_left = CONTACT_SECONDS

func _build_effects() -> void:
	_cone = VfxSpawner.play(VfxSpawner.load_recipe("fire/breath_stream"), Transform3D(Basis(), _mouth()))
	_flames = VfxSpawner.play(VfxSpawner.load_recipe("fire/breath_flames"), Transform3D(Basis(), _mouth()))
	_orient_effects()

func _orient_effects() -> void:
	var start := _mouth() + _direction * VISUAL_START
	var look := Basis.looking_at(_direction, Vector3.UP if absf(_direction.y) < 0.98 else Vector3.FORWARD)
	if is_instance_valid(_cone):
		# The unit cone stretched to the hitbox: as long as the stream, as wide as its angle at range.
		var length := _stream.stream_range - VISUAL_START
		var end_radius := tan(deg_to_rad(_stream.cone_half_angle_degrees)) * _stream.stream_range
		var across := end_radius / CONE_MESH_RADIUS
		_cone.global_transform = Transform3D(look * Basis.from_scale(Vector3(across, across, length)), start)
	if is_instance_valid(_flames):
		_flames.global_transform = Transform3D(look, start)

func _stop() -> void:
	Sound.stop(_loop, 0.2)
	if _movement != null:
		_movement.speed_multiplier = 1.0
	if is_instance_valid(_cone):
		_cone.stop(0.08)
	if is_instance_valid(_flames):
		_flames.stop(0.08)
	_stream = null
	finish()

func cancel() -> void:
	if _stream != null:
		_stop()
	else:
		super.cancel()
