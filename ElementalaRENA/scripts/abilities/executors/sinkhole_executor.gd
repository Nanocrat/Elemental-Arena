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
	const SAND_SHADER: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
uniform vec4 sand : source_color = vec4(0.55, 0.43, 0.27, 1.0);
uniform float fade = 1.0;
uniform float spin = 5.0;
void fragment() {
	// A spiral of darker grooves turning toward the middle reads as sand draining away.
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float swirl = sin(a * 3.0 + r * 14.0 + TIME * spin);
	float grooves = smoothstep(0.2, 1.0, swirl);
	vec3 colour = mix(sand.rgb, sand.rgb * 0.45, grooves * 0.6 + (1.0 - r) * 0.35);
	ALBEDO = colour;
	ALPHA = smoothstep(1.0, 0.85, r) * fade;
}
"""
	var _source: Node3D
	var _sinkhole: SinkholeDefinition
	var _age: float = 0.0
	var _tick_left: float = 0.0
	var _erupted: bool = false
	## Frost Field: seconds each fighter has stood in it (instance id -> seconds); -1 once frozen.
	var _chill: Dictionary = {}
	var _sand: MeshInstance3D
	var _sand_material: ShaderMaterial
	var _dust: CPUParticles3D
	var danger_center: Vector3
	var danger_radius: float = 0.0

	func setup(source: Node3D, sinkhole: SinkholeDefinition) -> void:
		_source = source
		_sinkhole = sinkhole

	func _ready() -> void:
		add_to_group(&"danger_zone")
		danger_radius = _sinkhole.radius
		var shader := Shader.new()
		shader.code = SAND_SHADER
		_sand_material = ShaderMaterial.new()
		_sand_material.shader = shader
		_sand_material.set_shader_parameter("sand", _sinkhole.sand_color)
		_sand_material.set_shader_parameter("spin", _sinkhole.swirl_speed)
		var disc := QuadMesh.new()
		disc.size = Vector2.ONE * _sinkhole.radius * 2.0
		disc.orientation = PlaneMesh.FACE_Y
		disc.material = _sand_material
		_sand = MeshInstance3D.new()
		_sand.mesh = disc
		_sand.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_sand.position.y = 0.06
		_sand.scale = Vector3(0.05, 1.0, 0.05)
		add_child(_sand)
		_dust = CPUParticles3D.new()
		_dust.amount = 40
		_dust.lifetime = 1.0
		_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		_dust.emission_ring_axis = Vector3.UP
		_dust.emission_ring_radius = _sinkhole.radius * 0.9
		_dust.emission_ring_inner_radius = _sinkhole.radius * 0.3
		_dust.emission_ring_height = 0.05
		_dust.direction = Vector3.UP
		_dust.spread = 30.0
		_dust.initial_velocity_min = 0.4
		_dust.initial_velocity_max = 1.2
		_dust.orbit_velocity_min = 0.3
		_dust.orbit_velocity_max = 0.6
		_dust.gravity = Vector3(0.0, -0.5, 0.0)
		var grain := BoxMesh.new()
		grain.size = Vector3.ONE * 0.08
		grain.material = Vfx.rock_material(_sinkhole.sand_color)
		_dust.mesh = grain
		add_child(_dust)
		_dust.emitting = true
		create_tween().tween_property(_sand, "scale", Vector3.ONE, _sinkhole.windup_seconds).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		Vfx.ring(global_position, _sinkhole.radius, _sinkhole.sand_color, 0.3, 0.2)
		Sound.play(&"rock_crack", global_position, 0.0)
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
						Vfx.burst(target.global_position + Vector3.UP, Color(0.8, 0.95, 1.0), 30, 6.0, 0.1, 0.5, -10.0, Vector3.UP, 120.0, true)
			if damage_tick and _sinkhole.tick_damage > 0.0:
				DamageService.apply_hit(target, _sinkhole.tick_damage, source, Vector3.ZERO, 0.0, 0.0, 0.0, _sinkhole.sand_color, 0.0)
		for key in _chill.keys():
			if not present.has(key) and float(_chill[key]) >= 0.0:
				_chill.erase(key)  # stepped out: the chill resets

	func _erupt(source: Node3D) -> void:
		_erupted = true
		_dust.emitting = false
		if _sinkhole.eruption_damage <= 0.0:
			# Frost Field: no eruption, the frost just thaws away.
			var thaw := create_tween()
			thaw.tween_method(func(value: float) -> void: _sand_material.set_shader_parameter("fade", value), 1.0, 0.0, 0.8)
			thaw.tween_callback(queue_free)
			return
		for target in CombatQuery.targets_in_sphere(self, global_position + Vector3.UP * 0.6, _sinkhole.radius * 1.1, source):
			var push := target.global_position - global_position
			DamageService.apply_ability_hit(target, _sinkhole.eruption_damage, source, push, _sinkhole, _sinkhole.hit_color, 1.3)
		Vfx.rock_spikes(global_position, _sinkhole.radius * 0.9, 12, _sinkhole.stone_color, 2.2, 0.5)
		Vfx.rock_spikes(global_position, _sinkhole.radius * 0.35, 5, _sinkhole.stone_color.darkened(0.1), 2.8, 0.5)
		Vfx.burst(global_position + Vector3.UP * 0.4, _sinkhole.sand_color, 40, 9.0, 0.12, 0.7, -14.0, Vector3.UP, 50.0, true)
		Vfx.ring(global_position, _sinkhole.radius * 1.5, _sinkhole.sand_color, 0.4, 0.35)
		Sound.play(&"rock_crack", global_position, 4.0)
		var feel := get_tree().root.get_node_or_null(^"GameFeel")
		if feel != null:
			feel.call("shake", 0.45, global_position)
		var tween := create_tween()
		tween.tween_method(func(value: float) -> void: _sand_material.set_shader_parameter("fade", value), 1.0, 0.0, 0.6)
		tween.tween_callback(queue_free)
