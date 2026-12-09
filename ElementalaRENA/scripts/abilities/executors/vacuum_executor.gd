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
	var _core: MeshInstance3D
	var _rings: Array[MeshInstance3D] = []
	var _loop: AudioStreamPlayer3D
	var danger_center: Vector3
	var danger_radius: float = 0.0

	func setup(source: Node3D, vacuum: VacuumDefinition) -> void:
		_source = source
		_vacuum = vacuum

	func _ready() -> void:
		add_to_group(&"danger_zone")
		danger_radius = _vacuum.radius
		# A dark, glassy core with rings collapsing inward and air streaming into it.
		var core_mesh := SphereMesh.new()
		core_mesh.radius = 0.45
		core_mesh.height = 0.9
		var core_material := StandardMaterial3D.new()
		core_material.albedo_color = Color(0.12, 0.14, 0.2, 0.85)
		core_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		core_material.metallic = 0.6
		core_material.roughness = 0.05
		core_material.rim_enabled = true
		core_material.rim = 1.0
		core_mesh.material = core_material
		_core = MeshInstance3D.new()
		_core.mesh = core_mesh
		add_child(_core)
		for index in range(3):
			var ring_mesh := TorusMesh.new()
			ring_mesh.inner_radius = 0.92
			ring_mesh.outer_radius = 1.0
			ring_mesh.rings = 32
			ring_mesh.ring_segments = 4
			var material := Vfx.glow_material(Color(_vacuum.vacuum_color, 0.5), 1.6)
			material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			ring_mesh.material = material
			var ring := MeshInstance3D.new()
			ring.mesh = ring_mesh
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ring.rotation = Vector3(randf() * PI, randf() * PI, 0.0)
			add_child(ring)
			_rings.append(ring)
		var inflow := CPUParticles3D.new()
		inflow.amount = 80
		inflow.lifetime = 0.6
		inflow.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE
		inflow.emission_sphere_radius = _vacuum.radius
		inflow.direction = Vector3.ZERO
		inflow.spread = 180.0
		inflow.initial_velocity_min = 0.0
		inflow.initial_velocity_max = 0.0
		inflow.radial_accel_min = -24.0
		inflow.radial_accel_max = -18.0
		inflow.gravity = Vector3.ZERO
		Vfx.style_glow_particles(inflow, _vacuum.vacuum_color, 0.05)
		add_child(inflow)
		inflow.emitting = true
		_loop = Sound.loop(&"cyclone_loop", self, -2.0)
		Sound.play(&"wind_gust", global_position, 0.0)
		danger_center = global_position

	func _physics_process(delta: float) -> void:
		_age += delta
		var t := _age / _vacuum.duration
		for index in range(_rings.size()):
			var ring := _rings[index]
			# Rings start wide and keep collapsing into the core.
			var phase := fmod(t * 2.5 + index / 3.0, 1.0)
			ring.scale = Vector3.ONE * lerpf(_vacuum.radius, 0.4, phase)
			ring.rotate_y(delta * 4.0)
		_core.scale = Vector3.ONE * (1.0 + 0.15 * sin(_age * 30.0))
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
		Sound.play(&"wind_gust", global_position, 4.0)
		Vfx.ring(global_position - Vector3.UP * 1.2, _vacuum.radius * 1.3, _vacuum.vacuum_color, 0.35, 0.35)
		Vfx.burst(global_position, _vacuum.vacuum_color, 50, 10.0, 0.08, 0.5, 0.0, Vector3.UP, 180.0)
		Vfx.flash_light(global_position, _vacuum.vacuum_color, 5.0, 8.0, 0.2)
		var feel := get_tree().root.get_node_or_null(^"GameFeel")
		if feel != null:
			feel.call("shake", 0.3, global_position)
		var tween := create_tween()
		tween.tween_property(self, "scale", Vector3(1.8, 1.8, 1.8), 0.15).set_ease(Tween.EASE_OUT)
		tween.tween_callback(queue_free)
