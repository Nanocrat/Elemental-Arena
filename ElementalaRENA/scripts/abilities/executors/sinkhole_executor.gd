class_name SinkholeExecutor
extends AbilityExecutor
## Places a Sinkhole at the aimed ground point and finishes; the effect runs on its own.

func activate(aim: AimContext) -> bool:
	var sinkhole := definition as SinkholeDefinition
	if sinkhole == null or aim == null or user == null:
		return false
	var point := aim.target_position if aim.has_target_position else aim.origin + aim.direction * sinkhole.placement_range
	var offset := point - user.global_position
	offset.y = 0.0
	if offset.length() > sinkhole.placement_range:
		point = user.global_position + offset.normalized() * sinkhole.placement_range
	var ground := CombatQuery.ground_below(user, point + Vector3.UP * 2.0, user, 8.0, 30.0, 0.3)
	if ground.is_empty():
		return false
	var effect := SinkholeEffect.new()
	effect.setup(user, sinkhole)
	get_tree().current_scene.add_child(effect)
	effect.global_position = ground.position
	finish.call_deferred()
	return true


class SinkholeEffect extends Node3D:
	## How strongly each churn tick is felt: a light impact, hit sound and hit marker for the caster.
	const TICK_FEEL: float = 0.35
	var _source: Node3D
	var _sinkhole: SinkholeDefinition
	var _age: float = 0.0
	var _tick_left: float = 0.0
	var _erupted: bool = false
	## Frost Field: seconds each fighter has stood in it (instance id -> seconds); -1 once frozen.
	var _chill: Dictionary = {}
	var _pit: Node3D
	var _ground: VfxPlayer
	var danger_center: Vector3
	var danger_radius: float = 0.0

	func setup(source: Node3D, sinkhole: SinkholeDefinition) -> void:
		_source = source
		_sinkhole = sinkhole

	func _ready() -> void:
		add_to_group(&"danger_zone")
		danger_radius = _sinkhole.radius
		# The whole danger area is drawn, to its exact edge; it opens over the wind-up.
		_pit = Node3D.new()
		add_child(_pit)
		_pit.scale = Vector3.ONE * 0.05
		_ground = VfxSpawner.play(VfxSpawner.load_recipe("ice/field" if _sinkhole.freeze_after_seconds > 0.0 else "earth/sinkhole"),
				Transform3D.IDENTITY, _sinkhole.radius, _pit)
		create_tween().tween_property(_pit, "scale", Vector3.ONE, _sinkhole.windup_seconds).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		Sound.play(&"ice_cast" if _sinkhole.freeze_after_seconds > 0.0 else &"rock_crack", global_position, 0.0)
		danger_center = global_position

	func _physics_process(delta: float) -> void:
		_age += delta
		if _erupted:
			return
		var source := _source if is_instance_valid(_source) else null
		if _age < _sinkhole.windup_seconds:
			return
		if _age >= _sinkhole.windup_seconds + _sinkhole.churn_seconds:
			_erupt(source)
			return
		_tick_left -= delta
		if _tick_left > 0.0:
			return
		_tick_left = 0.2
		var damage_tick := fmod(_age, _sinkhole.tick_interval) < 0.2
		var present: Dictionary = {}
		for target in CombatQuery.targets_in_sphere(self, global_position + Vector3.UP * 0.6, _sinkhole.radius, source):
			var health := HealthComponent.find_on(target)
			if health == null or not DamageService.can_damage(source, health):
				continue
			StatusEffects.for_target(target).apply_slow(_sinkhole.slow_factor, 0.35)
			if _sinkhole.freeze_after_seconds > 0.0:
				var key := target.get_instance_id()
				present[key] = true
				var stood: float = _chill.get(key, 0.0)
				if stood >= 0.0:
					stood += 0.2
					_chill[key] = stood
					if stood >= _sinkhole.freeze_after_seconds:
						_chill[key] = -1.0  # one freeze per field
						DamageService.apply_ability_hit(target, maxf(_sinkhole.tick_damage * 3.0, 6.0), source, Vector3.ZERO, _sinkhole, _sinkhole.hit_color, 1.0, _sinkhole.freeze_seconds)
						FlipbookFx.play(&"ice_burst", target.global_position + Vector3.UP, 2.4)
			if damage_tick and _sinkhole.tick_damage > 0.0:
				DamageService.apply_hit(target, _sinkhole.tick_damage, source, Vector3.ZERO, 0.0, 0.0, 0.0, _sinkhole.sand_color, TICK_FEEL)
		for key in _chill.keys():
			if not present.has(key) and float(_chill[key]) >= 0.0:
				_chill.erase(key)  # stepped out: the chill resets

	func _erupt(source: Node3D) -> void:
		_erupted = true
		if _sinkhole.eruption_damage <= 0.0:
			# Frost Field: no eruption, the frost just thaws away.
			_fade_out(0.8)
			return
		for target in CombatQuery.targets_in_sphere(self, global_position + Vector3.UP * 0.6, _sinkhole.radius * 1.1, source):
			var push := target.global_position - global_position
			DamageService.apply_ability_hit(target, _sinkhole.eruption_damage, source, push, _sinkhole, _sinkhole.hit_color, 1.3)
		Vfx.rock_spikes(global_position, _sinkhole.radius * 0.9, 12, _sinkhole.stone_color, 2.2, 0.5)
		Vfx.rock_spikes(global_position, _sinkhole.radius * 0.35, 5, _sinkhole.stone_color.darkened(0.1), 2.8, 0.5)
		VfxSpawner.play_at("earth/quake", global_position, _sinkhole.radius * 1.1)
		Sound.play(&"rock_crack", global_position, 4.0)
		var feel := get_tree().root.get_node_or_null(^"GameFeel")
		if feel != null:
			feel.call("shake", 0.45, global_position)
		_fade_out(0.5)

	func _fade_out(seconds: float) -> void:
		if is_instance_valid(_ground):
			_ground.stop(seconds)
		get_tree().create_timer(seconds + 0.1, false).timeout.connect(queue_free)
