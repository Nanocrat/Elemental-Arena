class_name DashStrikeExecutor
extends AbilityExecutor
## Propels the user, hits enemies along the path, drops trail hazards and optionally bursts at the end.
## Fire's hot route: cast at high Heat, the trail is a wider, longer, harder-burning path.

var _dash: DashStrikeDefinition
var _movement: CharacterMovement
var _direction: Vector3
var _elapsed: float = 0.0
var _hit_ids: Dictionary = {}
var _trail: CPUParticles3D
var _fire_trail: FlipbookFx
## Flame Dash's wrap of streaking flame (fire/dash_wrap), sized to the strike sphere.
var _wrap: VfxPlayer
var _wind: VfxPlayer
var _distance_since_hazard: float = 0.0
var _last_position: Vector3
## Cast hot (Fire at high Heat): the trail burns harder.
var _hot: bool = false

func activate(aim: AimContext) -> bool:
	_dash = definition as DashStrikeDefinition
	_movement = user as CharacterMovement
	if _dash == null or _movement == null or aim == null:
		return false
	_direction = _pick_direction(aim)
	if _direction.is_zero_approx():
		return false
	_movement.dash_style = _dash.dash_style
	_movement.request_dash(_direction, _dash.dash_speed, _dash.dash_duration)
	if _dash.upward_boost > 0.0:
		_movement.velocity.y = maxf(_movement.velocity.y, _dash.upward_boost)
	if _dash.refunds_air_jump:
		_movement.refund_air_jump()
	_movement.face_direction(_direction, _dash.dash_duration)
	_last_position = user.global_position
	var abilities := user.get_node_or_null("AbilityController") as AbilityController
	_hot = _dash.hot_hazard_tick_damage > 0.0 and abilities != null and abilities.uses_heat() and abilities.get_heat_fraction() >= _dash.hot_heat_fraction
	_spawn_trail()
	if _fire():
		# Ignition at the feet: the flame tongues burst outward as the dash lights.
		VfxSpawner.play_at("fire/fireball_impact", user.global_position + Vector3.UP * 0.3, 1.6, _direction)
	elif _water():
		FlipbookFx.play(&"splash_hit", user.global_position + Vector3.UP * 0.6, 2.2)
	else:
		Vfx.burst(user.global_position + Vector3.UP * 0.6, _dash.trail_color, 18, 7.0, 0.09, 0.35, -3.0, -_direction, 50.0)
	_shake(0.12)
	return true

func _physics_process(delta: float) -> void:
	if _dash == null:
		return
	_elapsed += delta
	if _dash.steerable:
		var wanted := _movement.get_move_direction()
		if not wanted.is_zero_approx():
			_direction = _direction.slerp(wanted, minf(_dash.steer_rate * delta, 1.0)).normalized()
	var remaining := _dash.dash_duration - _elapsed
	var interrupted := _movement.movement_mode != CharacterMovement.MovementMode.DASH and _elapsed > 0.05
	if remaining <= 0.0 or interrupted:
		_end(not interrupted)
		return
	if _dash.steerable:
		_movement.request_dash(_direction, _dash.dash_speed, remaining)
		_movement.face_direction(_direction, 0.1)
	_strike()
	_drop_hazards()
	if _dash.trail_style == DashStrikeDefinition.TrailStyle.WATER:
		GrassFire.extinguish_at(get_tree(), user.global_position, 2.2)

func _pick_direction(aim: AimContext) -> Vector3:
	var direction := Vector3.ZERO
	if _dash.direction_source == DashStrikeDefinition.DirectionSource.MOVE_OR_AIM:
		direction = _movement.get_move_direction()
	if direction.is_zero_approx():
		direction = aim.target_position - user.global_position if aim.has_target_position else aim.direction
	direction.y = 0.0
	if direction.is_zero_approx():
		direction = -user.global_transform.basis.z
		direction.y = 0.0
	return direction.normalized()

func _strike() -> void:
	for target in CombatQuery.targets_in_sphere(user, user.global_position + Vector3.UP, _dash.strike_radius, user):
		var id := target.get_instance_id()
		if _hit_ids.has(id):
			continue
		_hit_ids[id] = true
		var side := (target.global_position - user.global_position).slide(_direction)
		var push := _direction + side.normalized() * 0.6
		DamageService.apply_ability_hit(target, _dash.strike_damage, user, push, _dash, _dash.trail_color)

func _drop_hazards() -> void:
	var moved := user.global_position.distance_to(_last_position)
	_last_position = user.global_position
	var tick := _dash.hot_hazard_tick_damage if _hot else _dash.hazard_tick_damage
	if tick <= 0.0:
		return
	_distance_since_hazard += moved
	if _distance_since_hazard < _dash.hazard_spacing:
		return
	_distance_since_hazard = 0.0
	var ground := CombatQuery.ground_below(user, user.global_position, user, 0.5, 3.0)
	if ground.is_empty():
		return
	var hazard := ElementalHazard.new()
	hazard.ignites_grass = _dash.trail_style == DashStrikeDefinition.TrailStyle.FIRE
	if _fire():
		hazard.vfx_recipe = &"fire/dash_trail_patch_hot" if _hot else &"fire/dash_trail_patch"
	hazard.configure(user, _dash.hazard_radius * (1.3 if _hot else 1.0), tick, _dash.hazard_tick_interval, _dash.hazard_duration * (1.5 if _hot else 1.0), _dash.trail_color)
	get_tree().current_scene.add_child(hazard)
	hazard.global_position = ground.position

func _end(completed_normally: bool) -> void:
	if completed_normally and _dash.end_burst_radius > 0.0:
		var center := user.global_position
		for target in CombatQuery.targets_in_sphere(user, center + Vector3.UP, _dash.end_burst_radius, user):
			DamageService.apply_hit(target, _dash.end_burst_damage, user, target.global_position - center,
				_dash.end_burst_knockback, _dash.end_burst_knockup, 0.45, _dash.trail_color, 1.0)
		if _fire():
			VfxSpawner.play_at("fire/overheat", center, _dash.end_burst_radius)
		elif _water():
			FlipbookFx.play(&"tidal_crash", center + Vector3.UP * 0.9, _dash.end_burst_radius * 2.0)
		else:
			Vfx.ring(center, _dash.end_burst_radius, _dash.trail_color, 0.4)
		Sound.play(&"water_impact" if _dash.trail_style == DashStrikeDefinition.TrailStyle.WATER else &"nova", center + Vector3.UP, 2.0)
		if not _fire() and not _water():
			Vfx.burst(center + Vector3.UP * 0.3, _dash.trail_color, 36, 9.0, 0.12, 0.6, -16.0, Vector3.UP, 55.0)
		_shake(0.3)
	if is_instance_valid(_trail):
		_trail.emitting = false
		get_tree().create_timer(0.8, false).timeout.connect(_trail.queue_free)
	if is_instance_valid(_fire_trail):
		_fire_trail.stop()
	if is_instance_valid(_wind):
		_wind.stop(0.2)
	if is_instance_valid(_wrap):
		_wrap.stop(0.15)
		VfxSpawner.play_at("fire/dash_end", user.global_position + Vector3.UP * 0.6, 1.0)
	_movement.dash_style = &"roll"
	finish()

func _spawn_trail() -> void:
	if _fire():
		# Fire wraps the dasher in streaking flame as big as the strike sphere; the ground trail is
		# the burning hazards behind.
		_wrap = VfxSpawner.play(VfxSpawner.load_recipe("fire/dash_wrap"), Transform3D(Basis(), Vector3.UP * 0.9),
				_dash.strike_radius * 2.0, user)
		return
	if _water():
		# Tidal Surf rides a drawn breaking wave (over the spray particles).
		_fire_trail = FlipbookFx.play(&"surf_wake", Vector3.ZERO, _dash.strike_radius * 2.0, user)
	else:
		_wind = VfxSpawner.play(VfxSpawner.load_recipe("air/trail"), Transform3D(Basis(), Vector3.UP * 0.9), 1.0, user)
	_trail = CPUParticles3D.new()
	_trail.amount = 48
	_trail.lifetime = 0.5
	_trail.local_coords = false
	_trail.direction = Vector3.UP
	_trail.spread = 35.0
	_trail.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_trail.emission_sphere_radius = 0.35
	match _dash.trail_style:
		DashStrikeDefinition.TrailStyle.FIRE:
			_trail.initial_velocity_min = 1.0
			_trail.initial_velocity_max = 2.5
			_trail.gravity = Vector3(0.0, 3.0, 0.0)
		DashStrikeDefinition.TrailStyle.WATER:
			_trail.initial_velocity_min = 2.5
			_trail.initial_velocity_max = 5.0
			_trail.gravity = Vector3(0.0, -12.0, 0.0)
			_trail.spread = 60.0
		DashStrikeDefinition.TrailStyle.AIR:
			_trail.initial_velocity_min = 0.3
			_trail.initial_velocity_max = 1.0
			_trail.gravity = Vector3.ZERO
	_trail.amount = 90
	Vfx.style_glow_particles(_trail, _dash.trail_color, 0.08)
	user.add_child(_trail)
	_trail.position = Vector3.UP * (0.25 if _dash.trail_style == DashStrikeDefinition.TrailStyle.WATER else 0.8)
	_trail.emitting = true

func _shake(strength: float) -> void:
	var feel := get_tree().root.get_node_or_null(^"GameFeel")
	if feel != null:
		feel.call("shake", strength, user.global_position)

## Flame Dash (the fire trail style) draws 3D recipes; water keeps its flipbooks, air its particles.
func _fire() -> bool:
	return _dash != null and _dash.trail_style == DashStrikeDefinition.TrailStyle.FIRE

func _water() -> bool:
	return _dash != null and _dash.trail_style == DashStrikeDefinition.TrailStyle.WATER
