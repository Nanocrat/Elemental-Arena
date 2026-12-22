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
## The fire tornado (fire/vortex), as wide as the contact sphere.
var _tornado: VfxPlayer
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
	_loop = Sound.loop(&"fire_breath_loop", user, 2.0)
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
	if _spin == null:   # that overheated him, which ends the move
		return
	danger_center = user.global_position
	# Spin up quickly, then whirl.
	_spin_speed = move_toward(_spin_speed, _spin.spin_speed, _spin.spin_speed * 4.0 * delta)
	if _rig != null:
		_rig.rotation.y += _spin_speed * delta
	_vortex.global_position = user.global_position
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

func _singe_nearby() -> void:
	for target in CombatQuery.targets_in_sphere(user, user.global_position + Vector3.UP, _spin.contact_radius, user):
		var push := target.global_position - user.global_position
		DamageService.apply_hit(target, _spin.contact_damage, user, push, _spin.contact_push, 1.5, 0.15, _spin.flame_color, 0.4)

func _build_vortex() -> void:
	_vortex = Node3D.new()
	_vortex.top_level = true
	user.add_child(_vortex)
	_vortex.global_position = user.global_position
	# The fire tornado standing on the ground, as wide as the contact sphere that singes.
	_tornado = VfxSpawner.play(VfxSpawner.load_recipe("fire/vortex"), Transform3D.IDENTITY, _spin.contact_radius, _vortex)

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
		VfxSpawner.play_at("fire/vortex_end", _vortex.global_position, _spin.contact_radius)
		_vortex.queue_free()
	Sound.stop(_loop, 0.2)
	_spin = null
	finish()

func cancel() -> void:
	if _spin != null:
		_stop()
	else:
		super.cancel()
