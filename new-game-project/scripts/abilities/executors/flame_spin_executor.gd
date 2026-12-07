class_name FlameSpinExecutor
extends AbilityExecutor
## Inferno Vortex: hold to spin inside a tornado of fire, slinging fireballs in every direction.
## Heat climbs fast while spinning (like Dragon's Breath); it stops when released, at max
## duration, or on overheating. The model itself spins; anyone close gets singed and shoved.

var _spin: FlameSpinDefinition
var _movement: CharacterMovement
var _rig: Node3D
var _rig_yaw: float = 0.0
var _spin_speed: float = 0.0
var _elapsed: float = 0.0
var _shot_left: float = 0.0
var _touch_left: float = 0.0
var _released: bool = false
var _rng := RandomNumberGenerator.new()
var _vortex: Node3D
var _rings: Array[MeshInstance3D] = []
var _light: OmniLight3D
var _loop: AudioStreamPlayer3D
var danger_center: Vector3
var danger_radius: float = 0.0

func activate(_aim: AimContext) -> bool:
	_spin = definition as FlameSpinDefinition
	if _spin == null or user == null:
		return false
	_movement = user as CharacterMovement
	if _movement != null:
		_movement.speed_multiplier = _spin.move_speed_multiplier
	_rig = user.get_node_or_null("VisualRig") as Node3D
	if _rig != null:
		_rig_yaw = _rig.rotation.y
	# Same fireball pattern on every machine: seeded from the caster and how often they've spun.
	var casts := int(user.get_meta(&"vortex_casts", 0)) + 1
	user.set_meta(&"vortex_casts", casts)
	_rng.seed = hash(String(user.name)) + casts * 7919
	_build_vortex()
	add_to_group(&"danger_zone")
	danger_radius = _spin.contact_radius + 1.0
	_loop = Sound.loop(&"fire_loop", user, 2.0)
	return true

func release(_aim: AimContext) -> void:
	_released = true

func _physics_process(delta: float) -> void:
	if _spin == null:
		return
	_elapsed += delta
	var abilities := user.get_node_or_null("AbilityController") as AbilityController
	var overheated := abilities != null and abilities.is_overheated()
	if _elapsed >= _spin.max_duration or (_released and _elapsed >= _spin.min_duration) or overheated:
		_stop()
		return
	add_heat(_spin.heat_per_second * delta)
	danger_center = user.global_position
	# Spin up quickly, then whirl.
	_spin_speed = move_toward(_spin_speed, _spin.spin_speed, _spin.spin_speed * 4.0 * delta)
	if _rig != null:
		_rig.rotation.y += _spin_speed * delta
	_vortex.global_position = user.global_position
	for index in range(_rings.size()):
		_rings[index].rotate_y(delta * (9.0 + index * 3.0) * (1.0 if index % 2 == 0 else -1.0))
	_shot_left -= delta
	while _shot_left <= 0.0:
		_shot_left += _spin.shot_interval
		_throw_fireball()
	_touch_left -= delta
	if _touch_left <= 0.0:
		_touch_left = 0.25
		_singe_nearby()

func _throw_fireball() -> void:
	if _spin.projectile_scene == null:
		return
	var projectile := _spin.projectile_scene.instantiate() as ElementalProjectile
	if projectile == null:
		return
	var angle := _rng.randf() * TAU
	var direction := Vector3(cos(angle), _rng.randf_range(0.05, 0.3), sin(angle)).normalized()
	projectile.configure(user, _spin.fireball_damage, _spin.projectile_lifetime, direction * _spin.fireball_speed,
		Vector3(0.0, -7.0, 0.0), _spin.impact_color)
	projectile.configure_reaction(_spin)
	get_tree().current_scene.add_child(projectile)
	projectile.global_position = user.global_position + Vector3.UP * 1.2 + direction * 0.9
	projectile.scale = Vector3.ONE * _spin.projectile_scale
	Vfx.burst(projectile.global_position, _spin.flame_color, 4, 3.0, 0.06, 0.2, 0.0, direction, 30.0)

func _singe_nearby() -> void:
	for target in CombatQuery.targets_in_sphere(user, user.global_position + Vector3.UP, _spin.contact_radius, user):
		var push := target.global_position - user.global_position
		DamageService.apply_hit(target, _spin.contact_damage, user, push, _spin.contact_push, 1.5, 0.15, _spin.flame_color, 0.4)

func _build_vortex() -> void:
	_vortex = Node3D.new()
	_vortex.top_level = true
	user.add_child(_vortex)
	_vortex.global_position = user.global_position
	for index in range(3):
		var mesh := TorusMesh.new()
		var radius := 1.0 + index * 0.35
		mesh.inner_radius = radius * 0.8
		mesh.outer_radius = radius
		mesh.rings = 24
		mesh.ring_segments = 4
		var material := Vfx.glow_material(Color(_spin.flame_color, 0.45 - index * 0.1), 2.2)
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mesh.material = material
		var ring := MeshInstance3D.new()
		ring.mesh = mesh
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.position.y = 0.3 + index * 0.75
		ring.rotation = Vector3(randf_range(-0.2, 0.2), 0.0, randf_range(-0.2, 0.2))
		_vortex.add_child(ring)
		_rings.append(ring)
	var flames := CPUParticles3D.new()
	flames.amount = 70
	flames.lifetime = 0.7
	flames.local_coords = false
	flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	flames.emission_ring_axis = Vector3.UP
	flames.emission_ring_radius = 1.2
	flames.emission_ring_inner_radius = 0.6
	flames.emission_ring_height = 0.3
	flames.direction = Vector3.UP
	flames.spread = 20.0
	flames.initial_velocity_min = 2.5
	flames.initial_velocity_max = 5.0
	flames.orbit_velocity_min = 1.2
	flames.orbit_velocity_max = 1.8
	flames.gravity = Vector3(0.0, 2.0, 0.0)
	Vfx.style_glow_particles(flames, _spin.flame_color, 0.12)
	_vortex.add_child(flames)
	flames.emitting = true
	_light = OmniLight3D.new()
	_light.light_color = _spin.flame_color
	_light.light_energy = 3.0
	_light.omni_range = 6.0
	_light.position.y = 1.2
	_vortex.add_child(_light)

func _stop() -> void:
	if _spin == null:
		return
	if _movement != null:
		_movement.speed_multiplier = 1.0
	if _rig != null and is_instance_valid(_rig):
		_rig.rotation.y = _rig_yaw
		if _rig.has_method("stop_actions"):
			_rig.call("stop_actions")
	if is_instance_valid(_vortex):
		Vfx.burst(_vortex.global_position + Vector3.UP, _spin.flame_color, 24, 6.0, 0.08, 0.4, 0.0, Vector3.UP, 120.0)
		_vortex.queue_free()
	Sound.stop(_loop, 0.2)
	_spin = null
	finish()

func cancel() -> void:
	if _spin != null:
		_stop()
	else:
		super.cancel()
