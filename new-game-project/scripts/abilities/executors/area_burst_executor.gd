class_name AreaBurstExecutor
extends AbilityExecutor
## Waits (or leaps and slams), then hits everything around the burst centre.

var _burst: AreaBurstDefinition
var _movement: CharacterMovement
var _center: Vector3
var _elapsed: float = 0.0
var _leaping: bool = false
var _slamming: bool = false
var _telegraph: Node3D
var _hover_left: float = 0.0
var _hovered: bool = false
## Read by the AI: where this burst will land and how big it is (group "danger_zone").
var danger_center: Vector3
var danger_radius: float = 0.0

func activate(aim: AimContext) -> bool:
	_burst = definition as AreaBurstDefinition
	_movement = user as CharacterMovement
	if _burst == null or aim == null:
		return false
	if _burst.center_mode == AreaBurstDefinition.CenterMode.AIM_GROUND:
		var point := aim.target_position if aim.has_target_position else aim.origin + aim.direction * _burst.max_range
		var offset := point - user.global_position
		offset.y = 0.0
		if offset.length() > _burst.max_range:
			point = user.global_position + offset.normalized() * _burst.max_range
		var ground := CombatQuery.ground_below(user, point, null, 6.0, 30.0)
		if ground.is_empty():
			return false
		_center = ground.position
	else:
		_center = user.global_position
	danger_center = _center
	danger_radius = _burst.radius
	add_to_group(&"danger_zone")
	if _burst.leap_up > 0.0 and _movement != null:
		var forward := aim.direction
		forward.y = 0.0
		forward = forward.normalized() if not forward.is_zero_approx() else -user.global_transform.basis.z
		_movement.launch(forward * _burst.leap_forward + Vector3.UP * _burst.leap_up)
		_movement.face_direction(forward, 1.0)
		_leaping = true
		Vfx.burst(user.global_position, _burst.burst_color, 14, 4.0, 0.12, 0.5, -10.0, Vector3.UP, 70.0, true)
	else:
		if _burst.self_hop > 0.0 and _movement != null and _movement.is_on_floor():
			_movement.velocity.y = maxf(_movement.velocity.y, _burst.self_hop)
		if _burst.windup_seconds > 0.0:
			_telegraph = Vfx.telegraph(_center, _burst.radius, _burst.burst_color)
			if _burst.burst_style == AreaBurstDefinition.BurstStyle.GEYSER:
				Sound.play(&"water_splash", _center, -6.0)
		if _burst.burst_style == AreaBurstDefinition.BurstStyle.FIRE_NOVA:
			Vfx.burst(user.global_position + Vector3.UP, _burst.burst_color, 20, 3.0, 0.08, _burst.windup_seconds, 0.0, Vector3.UP, 180.0)
	return true

func _physics_process(delta: float) -> void:
	if _burst == null:
		return
	_elapsed += delta
	if _leaping:
		danger_center = user.global_position
	elif _burst.center_mode == AreaBurstDefinition.CenterMode.SELF:
		danger_center = user.global_position
	if _leaping:
		if not _slamming and _movement.velocity.y <= 0.0 and _elapsed > 0.1:
			if _burst.hover_seconds > 0.0 and not _hovered:
				# Hang crackling at the apex (once), then dive.
				_hovered = true
				_hover_left = _burst.hover_seconds
				Sound.play(&"zap", user.global_position + Vector3.UP, 0.0)
			if _hover_left > 0.0:
				_hover_left -= delta
				_movement.velocity = Vector3.ZERO
				Vfx.burst(user.global_position + Vector3.UP, _burst.burst_color, 2, 2.0, 0.04, 0.2, 0.0, Vector3.UP, 180.0)
				return
			_slamming = true
			if _burst.dive_to_target:
				var dive := (_center - user.global_position).normalized()
				_movement.launch(dive * _burst.slam_speed)
				_movement.face_direction(Vector3(dive.x, 0.0, dive.z), 1.0)
			else:
				_movement.velocity.y = -_burst.slam_speed
		if (_movement.is_on_floor() and _elapsed > 0.15) or _elapsed > 2.5:
			_center = user.global_position
			_detonate()
		return
	if _elapsed >= _burst.windup_seconds:
		if _burst.center_mode == AreaBurstDefinition.CenterMode.SELF:
			_center = user.global_position
		_detonate()

func _detonate() -> void:
	if is_instance_valid(_telegraph):
		_telegraph.queue_free()
	var hit_center := _center + Vector3.UP * 0.9
	for target in CombatQuery.targets_in_sphere(user, hit_center, _burst.radius, user):
		var push := target.global_position - _center
		DamageService.apply_ability_hit(target, _burst.burst_damage, user, push, _burst, _burst.burst_color)
	var color := _burst.burst_color
	match _burst.burst_style:
		AreaBurstDefinition.BurstStyle.FIRE_NOVA:
			Sound.play(&"nova", _center + Vector3.UP, 3.0)
			Vfx.ring(_center, _burst.radius * 1.25, color, 0.4, 0.4)
			Vfx.ring(_center + Vector3.UP * 0.6, _burst.radius * 0.9, color.lightened(0.3), 0.3, 0.3)
			Vfx.burst(_center + Vector3.UP * 0.6, color, 60, 13.0, 0.16, 0.55, 2.0, Vector3.UP, 95.0)
			Vfx.flash_light(_center + Vector3.UP, color, 8.0, _burst.radius * 2.5, 0.35)
			_shake(0.4)
		AreaBurstDefinition.BurstStyle.GEYSER:
			Sound.play(&"geyser", _center + Vector3.UP, 3.0)
			GrassFire.extinguish_at(get_tree(), _center, _burst.radius * 2.0)
			Vfx.column(_center, _burst.radius * 0.75, 7.5, color, 0.9)
			Vfx.burst(_center + Vector3.UP * 0.5, color, 50, 16.0, 0.13, 1.0, -20.0, Vector3.UP, 22.0)
			Vfx.ring(_center, _burst.radius * 1.6, color.lightened(0.4), 0.35)
			_shake(0.3)
		AreaBurstDefinition.BurstStyle.THUNDER:
			Sound.play(&"thunder", _center + Vector3.UP, 2.0)
			Sound.play(&"zap", _center + Vector3.UP, 4.0)
			var origin := _center + Vector3.UP * 1.0
			for index in range(10):
				var angle := TAU * index / 10.0 + randf_range(-0.2, 0.2)
				LightningArc.strike(origin, _center + Vector3(cos(angle), 0.1, sin(angle)) * _burst.radius * randf_range(0.6, 1.0), color, 0.25, 0.05)
			for target in CombatQuery.targets_in_sphere(user, hit_center, _burst.radius, user):
				LightningArc.strike(origin, target.global_position + Vector3.UP, Color.WHITE, 0.3, 0.06)
			Vfx.ring(_center, _burst.radius * 1.3, color, 0.3, 0.35)
			Vfx.burst(origin, color.lightened(0.3), 40, 10.0, 0.06, 0.35, 0.0, Vector3.UP, 180.0)
			Vfx.flash_light(origin, color, 10.0, _burst.radius * 3.0, 0.25)
			_shake(0.45)
		AreaBurstDefinition.BurstStyle.SEISMIC_SLAM:
			Sound.play(&"boulder_impact", _center + Vector3.UP, 4.0)
			Sound.play(&"earth_rumble", _center, 0.0)
			Vfx.rock_spikes(_center, _burst.radius * 0.85, 12, color, 1.6, 0.5)
			Vfx.ring(_center, _burst.radius * 1.4, color.lightened(0.35), 0.45, 0.5)
			Vfx.burst(_center + Vector3.UP * 0.3, color, 30, 9.0, 0.16, 0.8, -18.0, Vector3.UP, 60.0, true)
			_shake(0.6)
			var feel := get_tree().root.get_node_or_null(^"GameFeel")
			if feel != null:
				feel.call("hitstop", 0.06)
	finish()

func cancel() -> void:
	if is_instance_valid(_telegraph):
		_telegraph.queue_free()
	super.cancel()

func _shake(strength: float) -> void:
	var feel := get_tree().root.get_node_or_null(^"GameFeel")
	if feel != null:
		feel.call("shake", strength, _center)
