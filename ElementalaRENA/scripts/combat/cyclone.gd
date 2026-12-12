class_name Cyclone
extends Node3D
## A travelling whirlwind that drags enemies into its centre, lifts them, then flings them out.

var _source: Node3D
var _definition: CycloneDefinition
var _direction: Vector3 = Vector3.FORWARD
var _age: float = 0.0
var _tick_left: float = 0.0
var _rings: Array[Node3D] = []
var _spinner: Node3D
var _stopped: bool = false
var _loop: AudioStreamPlayer3D

## Typhoon bookkeeping: target instance id -> hits by the caster while caught.
var _hits: Dictionary = {}
var _ticking: bool = false

func configure(source: Node3D, definition: CycloneDefinition, direction: Vector3) -> void:
	_source = source
	_definition = definition
	direction.y = 0.0
	_direction = direction.normalized() if not direction.is_zero_approx() else Vector3.FORWARD

func _ready() -> void:
	_spinner = Node3D.new()
	add_child(_spinner)
	var color := _definition.cyclone_color
	for index in range(5):
		var ring_mesh := TorusMesh.new()
		var radius := lerpf(0.45, _definition.radius * 0.85, float(index) / 4.0)
		ring_mesh.inner_radius = radius * 0.86
		ring_mesh.outer_radius = radius
		ring_mesh.rings = 24
		ring_mesh.ring_segments = 4
		ring_mesh.material = Vfx.glow_material(Color(color.r, color.g, color.b, 0.35 - index * 0.04), 1.4)
		var ring := MeshInstance3D.new()
		ring.mesh = ring_mesh
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.position = Vector3(0.0, 0.3 + index * 0.75, 0.0)
		ring.rotation = Vector3(randf_range(-0.15, 0.15), 0.0, randf_range(-0.15, 0.15))
		_spinner.add_child(ring)
		_rings.append(ring)
	var debris := CPUParticles3D.new()
	debris.amount = 40
	debris.lifetime = 1.0
	debris.local_coords = true
	debris.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	debris.emission_ring_axis = Vector3.UP
	debris.emission_ring_radius = _definition.radius * 0.6
	debris.emission_ring_inner_radius = 0.3
	debris.emission_ring_height = 0.2
	debris.direction = Vector3.UP
	debris.spread = 10.0
	debris.initial_velocity_min = 2.0
	debris.initial_velocity_max = 4.0
	debris.gravity = Vector3.ZERO
	Vfx.style_glow_particles(debris, color, 0.07)
	_spinner.add_child(debris)
	debris.emitting = true
	_loop = Sound.loop(&"cyclone_loop", self, 0.0)
	scale = Vector3(0.2, 0.2, 0.2)
	create_tween().tween_property(self, "scale", Vector3.ONE, maxf(0.25, _definition.form_seconds)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _definition.form_seconds > 0.0:
		# The tell: where it will close, while it is still forming.
		Vfx.ring(global_position, _definition.radius, _definition.cyclone_color, _definition.form_seconds, 0.35)
	if _definition.hold_aloft and is_instance_valid(_source):
		var health := HealthComponent.find_on(_source)
		if health != null:
			health.damaged.connect(_on_source_damaged)

func _physics_process(delta: float) -> void:
	_age += delta
	_spinner.rotate_y(delta * 9.0)
	for index in range(_rings.size()):
		_rings[index].rotate_y(delta * (3.0 + index * 1.5) * (1.0 if index % 2 == 0 else -1.0))
	if not is_instance_valid(_source):
		queue_free()
		return
	if _age >= _definition.cyclone_duration:
		_finish()
		return
	_move(delta)
	if _age < _definition.form_seconds:
		return
	_tick_left -= delta
	if _tick_left > 0.0:
		return
	_tick_left = _definition.tick_interval
	var source := _source if is_instance_valid(_source) else null
	if _definition.hold_aloft:
		_hold_tick(source)
		return
	for target in CombatQuery.targets_in_sphere(self, global_position + Vector3.UP * 1.2, _definition.radius, source):
		var to_center := global_position - target.global_position
		to_center.y = 0.0
		var distance := to_center.length()
		var pull := to_center.normalized() * _definition.pull_strength * clampf(distance / _definition.radius, 0.35, 1.0) if distance > 0.2 else Vector3.ZERO
		var swirl := to_center.cross(Vector3.UP).normalized() * 3.0 if distance > 0.2 else Vector3.ZERO
		var body := DamageService.find_movement(target)
		_watch(target)
		_ticking = true
		var ticked := DamageService.apply_hit(target, _definition.tick_damage, source, Vector3.ZERO, 0.0, 0.0, 0.0, _definition.cyclone_color, 0.0)
		_ticking = false
		if ticked and body != null:
			body.apply_knockback(pull + swirl + Vector3.UP * _definition.lift_speed, _definition.tick_interval + 0.1)

## Typhoon targets that broke free by hitting the caster: instance id -> true.
var _released: Dictionary = {}
const HOLD_HEIGHT: float = 2.4

## Typhoon tick: chip damage and keep every caught enemy aloft in the eye (each fighter's own
## machine holds it, the host deals the damage). Air gets its air jumps back while inside.
func _hold_tick(source: Node3D) -> void:
	for target in CombatQuery.targets_in_sphere(self, global_position + Vector3.UP * 1.2, _definition.radius + 1.0, source):
		if _released.has(target.get_instance_id()):
			continue
		_watch(target)
		_ticking = true
		DamageService.apply_hit(target, _definition.tick_damage, source, Vector3.ZERO, 0.0, 0.0, 0.0, _definition.cyclone_color, 0.0)
		_ticking = false
		var body := DamageService.find_movement(target)
		if body != null:
			body.hold_aloft(global_position, global_position.y + HOLD_HEIGHT, _definition.tick_interval + 0.15)
	var caster := source as CharacterMovement
	if caster != null and not caster.net_puppet and caster.global_position.distance_to(global_position) <= _definition.radius * 1.4:
		caster.refund_air_jump()

## A caught enemy hit Air: they break free (no more hold, no slam).
func _on_source_damaged(_amount: float, from: Node) -> void:
	if not is_physics_processing() or _age < _definition.form_seconds:
		return
	for key in _hits.keys():
		var target := instance_from_id(key) as Node3D
		if target == null:
			continue
		var by_target := from != null and (from == target or target.is_ancestor_of(from))
		# Online clients get damage without its source; with one caught enemy it can only be them.
		if by_target or (from == null and HealthComponent.is_damage_blocked()):
			_released[key] = true
			var body := DamageService.find_movement(target)
			if body != null:
				body.release_hold()
			Vfx.burst(target.global_position + Vector3.UP, _definition.cyclone_color, 20, 7.0, 0.08, 0.4, -4.0, Vector3.UP, 120.0)

## The direction Air faces: Typhoon's slam goes that way (aim it at a wall for a splat).
func _slam_direction(target: Node3D) -> Vector3:
	if _definition.hold_aloft and is_instance_valid(_source):
		var facing := -_source.global_basis.z
		facing.y = 0.0
		if facing.length_squared() > 0.01:
			return facing.normalized()
	return target.global_position - global_position

## Typhoon: count the caster's own hits on everyone the storm has caught.
func _watch(target: Node3D) -> void:
	if _definition.final_per_hit <= 0.0 or _hits.has(target.get_instance_id()):
		return
	var health := HealthComponent.find_on(target)
	if health == null:
		return
	_hits[target.get_instance_id()] = 0
	health.damaged.connect(func(_amount: float, from: Node) -> void:
		if not _ticking and from != null and from == _source:
			_hits[target.get_instance_id()] = int(_hits.get(target.get_instance_id(), 0)) + 1)

## Hits the caster landed on `target` while it was caught (Typhoon).
func hits_on(target: Node) -> int:
	return int(_hits.get(target.get_instance_id(), 0))

func _move(delta: float) -> void:
	if _stopped:
		return
	var step := _direction * _definition.travel_speed * delta
	var space := get_world_3d().direct_space_state
	var exclusions: Array[RID] = []
	if is_instance_valid(_source):
		exclusions = CombatQuery.collect_rids(_source)
	var wall_query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP, global_position + Vector3.UP + _direction * 0.8, 1, exclusions)
	var wall_hit := space.intersect_ray(wall_query)
	if not wall_hit.is_empty() and HealthComponent.find_on(wall_hit.get("collider") as Node) == null:
		_stopped = true
		return
	var next := global_position + step
	var ground := CombatQuery.ground_below(self, next, _source, 2.0, 6.0)
	if not ground.is_empty():
		next.y = (ground.position as Vector3).y
	global_position = next

func _finish() -> void:
	set_physics_process(false)
	Sound.stop(_loop, 0.3)
	Sound.play(&"wind_gust", global_position + Vector3.UP, 3.0)
	var source := _source if is_instance_valid(_source) else null
	for target in CombatQuery.targets_in_sphere(self, global_position + Vector3.UP * 1.2, _definition.radius * 1.15, source):
		if _released.has(target.get_instance_id()):
			continue
		var held := DamageService.find_movement(target)
		if held != null:
			held.release_hold()
		var push := _slam_direction(target)
		var bonus := minf(hits_on(target) * _definition.final_per_hit, _definition.final_bonus_cap)
		_ticking = true
		DamageService.apply_hit(target, _definition.final_damage + bonus, source, push, _definition.final_knockback, 7.0, 0.5, _definition.cyclone_color, 1.0)
		_ticking = false
		if bonus > 0.0:
			Vfx.damage_number(target.global_position + Vector3.UP * 2.6, _definition.final_damage + bonus, _definition.cyclone_color.lightened(0.3))
	Vfx.ring(global_position, _definition.radius * 1.8, _definition.cyclone_color, 0.35)
	Vfx.burst(global_position + Vector3.UP, _definition.cyclone_color, 24, 9.0, 0.08, 0.5, -2.0, Vector3.UP, 90.0)
	var tween := create_tween()
	tween.tween_property(self, "scale", Vector3(1.6, 0.05, 1.6), 0.2).set_ease(Tween.EASE_IN)
	tween.tween_callback(queue_free)
