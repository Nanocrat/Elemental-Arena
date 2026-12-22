class_name VacuumExecutor
extends AbilityExecutor
## Places a Vacuum at the aimed ground point (lifted to chest height) and finishes.

func activate(aim: AimContext) -> bool:
	var vacuum := definition as VacuumDefinition
	if vacuum == null or aim == null or user == null:
		return false
	var point := aim.target_position if aim.has_target_position else aim.origin + aim.direction * vacuum.placement_range
	var offset := point - user.global_position
	offset.y = 0.0
	if offset.length() > vacuum.placement_range:
		point = user.global_position + offset.normalized() * vacuum.placement_range
	var ground := CombatQuery.ground_below(user, point + Vector3.UP * 2.0, user, 8.0, 30.0, 0.2)
	var spot: Vector3 = ground.position if not ground.is_empty() else Vector3(point.x, user.global_position.y, point.z)
	var effect := VacuumEffect.new()
	effect.setup(user, vacuum)
	get_tree().current_scene.add_child(effect)
	effect.global_position = spot + Vector3.UP * 1.3
	finish.call_deferred()
	return true


class VacuumEffect extends Node3D:
	var _source: Node3D
	var _vacuum: VacuumDefinition
	var _age: float = 0.0
	var _pull_left: float = 0.0
	var _visual: VfxPlayer
	var _loop: AudioStreamPlayer3D
	var danger_center: Vector3
	var danger_radius: float = 0.0

	func setup(source: Node3D, vacuum: VacuumDefinition) -> void:
		_source = source
		_vacuum = vacuum

	func _ready() -> void:
		add_to_group(&"danger_zone")
		danger_radius = _vacuum.radius
		# Air rushing in from exactly the pull radius to a tight core.
		_visual = VfxSpawner.play(VfxSpawner.load_recipe("air/vacuum"), Transform3D.IDENTITY, _vacuum.radius, self)
		_loop = Sound.loop(&"cyclone_loop", self, -2.0)
		Sound.play(&"wind_gust", global_position, 0.0)
		danger_center = global_position

	func _physics_process(delta: float) -> void:
		_age += delta
		if _age >= _vacuum.duration:
			_pop()
			return
		_pull_projectiles(delta)
		_pull_left -= delta
		if _pull_left > 0.0:
			return
		_pull_left = 0.12  # each pull is a network message online, so not every frame
		var source := _source if is_instance_valid(_source) else null
		for target in CombatQuery.targets_in_sphere(self, global_position, _vacuum.radius, source):
			var health := HealthComponent.find_on(target)
			if health == null or not DamageService.can_damage(source, health):
				continue
			var body := DamageService.find_movement(target)
			if body == null:
				continue
			var toward := global_position - (target.global_position + Vector3.UP)
			var distance := toward.length()
			var speed := _vacuum.pull_speed * clampf(distance / _vacuum.radius + 0.3, 0.4, 1.0)
			body.apply_knockback(toward.normalized() * speed + Vector3.UP * 1.2, 0.2)

	func _pull_projectiles(delta: float) -> void:
		for node in get_tree().get_nodes_in_group(ElementalProjectile.GROUP):
			var projectile := node as ElementalProjectile
			if projectile == null or projectile.is_queued_for_deletion() or projectile.get_owner_node() == _source:
				continue
			var offset := global_position - projectile.global_position
			if offset.length() > _vacuum.radius:
				continue
			if offset.length() < 0.6:
				Vfx.burst(projectile.global_position, _vacuum.vacuum_color, 8, 3.0, 0.05, 0.3, 0.0, Vector3.UP, 180.0)
				projectile.queue_free()
				continue
			projectile.velocity = projectile.velocity.lerp(offset.normalized() * projectile.velocity.length(), minf(delta * 6.0, 1.0))

	func _pop() -> void:
		set_physics_process(false)
		Sound.stop(_loop, 0.1)
		var source := _source if is_instance_valid(_source) else null
		for target in CombatQuery.targets_in_sphere(self, global_position, _vacuum.radius * 0.9, source):
			var push := target.global_position - global_position
			DamageService.apply_ability_hit(target, _vacuum.pop_damage, source, push, _vacuum, _vacuum.vacuum_color, 1.2)
		Sound.play(&"air_pop", global_position, 4.0)
		Vfx.ring(global_position - Vector3.UP * 1.2, _vacuum.radius * 0.9, _vacuum.vacuum_color, 0.35, 0.35, &"air")
		VfxSpawner.play_at("air/pop", global_position, _vacuum.radius * 0.9)
		Vfx.flash_light(global_position, _vacuum.vacuum_color, 5.0, 8.0, 0.2)
		var feel := get_tree().root.get_node_or_null(^"GameFeel")
		if feel != null:
			feel.call("shake", 0.3, global_position)
		if is_instance_valid(_visual):
			_visual.stop(0.12)
		get_tree().create_timer(0.2, false).timeout.connect(queue_free)
