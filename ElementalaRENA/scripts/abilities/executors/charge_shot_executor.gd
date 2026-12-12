class_name ChargeShotExecutor
extends AbilityExecutor
## Blazing Orb / Ice Snipe: a ball of fire (or an icicle) grows while held; release throws it.

var _shot: ChargeShotDefinition
var _movement: CharacterMovement
var _aim_provider: AimProvider
var _elapsed: float = 0.0
var _orb: MeshInstance3D
var _orb_material: StandardMaterial3D
var _sparks: CPUParticles3D
var _light: OmniLight3D
var _full_announced: bool = false
var _fired: bool = false
var _frost: CPUParticles3D

func activate(_aim: AimContext) -> bool:
	_shot = definition as ChargeShotDefinition
	if _shot == null or user == null:
		return false
	_movement = user as CharacterMovement
	_aim_provider = user.get_node_or_null("AimProvider") as AimProvider
	if _movement != null:
		_movement.speed_multiplier = _shot.move_speed_multiplier
	var mesh: PrimitiveMesh
	if _shot.icicle:
		var shard := CylinderMesh.new()
		shard.top_radius = 0.0
		shard.bottom_radius = 0.09
		shard.height = 0.9
		shard.radial_segments = 6
		mesh = shard
	else:
		var sphere := SphereMesh.new()
		sphere.radius = 0.2
		sphere.height = 0.4
		mesh = sphere
	_orb_material = Vfx.glow_material(Color(_shot.orb_color, 0.95), 3.0, false)
	mesh.material = _orb_material
	_orb = MeshInstance3D.new()
	# Blazing Orb: the drawn fireball is the orb (the icicle keeps its mesh until Water's pass).
	if _shot.icicle:
		_orb.mesh = mesh
	if _shot.icicle:
		_orb.rotation.x = -PI * 0.5  # tip points along the aim (-Z)
	_orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	user.add_child(_orb)
	_orb.position = Vector3(0.0, 1.2, -0.55)
	if not _shot.icicle:
		FlipbookFx.play(&"fireball", Vector3.ZERO, 1.6, _orb)
	_sparks = CPUParticles3D.new()
	_sparks.amount = 24
	_sparks.lifetime = 0.5
	_sparks.local_coords = false
	_sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_sparks.emission_sphere_radius = 0.6
	_sparks.direction = Vector3.ZERO
	_sparks.spread = 180.0
	_sparks.initial_velocity_min = 0.2
	_sparks.initial_velocity_max = 0.6
	_sparks.radial_accel_min = -6.0
	_sparks.radial_accel_max = -4.0
	_sparks.gravity = Vector3.ZERO
	Vfx.style_glow_particles(_sparks, _shot.orb_color, 0.05)
	_orb.add_child(_sparks)
	_sparks.emitting = _shot.icicle
	_light = OmniLight3D.new()
	_light.light_color = _shot.orb_color
	_light.light_energy = 1.0
	_light.omni_range = 3.0
	_orb.add_child(_light)
	if _shot.icicle:
		_build_frost()
		FlipbookFx.play(&"icicle_frost", Vector3.ZERO, 1.4, _orb)
	Sound.play(_shot.charge_sound, user.global_position + Vector3.UP, -10.0)
	return true

## Ice Snipe: a cold mist curling around the drawing arm and frost spreading at the feet.
func _build_frost() -> void:
	_sparks.amount = 40
	_sparks.emission_sphere_radius = 0.9
	_frost = CPUParticles3D.new()
	_frost.amount = 36
	_frost.lifetime = 0.9
	_frost.local_coords = false
	_frost.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	_frost.emission_ring_axis = Vector3.UP
	_frost.emission_ring_radius = 0.9
	_frost.emission_ring_inner_radius = 0.3
	_frost.emission_ring_height = 0.05
	_frost.direction = Vector3.UP
	_frost.spread = 20.0
	_frost.initial_velocity_min = 0.3
	_frost.initial_velocity_max = 0.9
	_frost.gravity = Vector3(0.0, 0.4, 0.0)
	Vfx.style_glow_particles(_frost, Color(0.8, 0.95, 1.0), 0.06)
	user.add_child(_frost)
	_frost.position = Vector3.UP * 0.1
	_frost.emitting = true
	Vfx.ring(user.global_position + Vector3.UP * 0.05, 1.4, _shot.orb_color, 0.4, 0.25)

func charge() -> float:
	return clampf(_elapsed / maxf(_shot.charge_seconds, 0.01), 0.0, 1.0) if _shot != null else 0.0

func _physics_process(delta: float) -> void:
	if _shot == null or _fired:
		return
	_elapsed += delta
	var amount := charge()
	var size := lerpf(_shot.min_scale, _shot.max_scale, amount)
	if _shot.icicle:
		size = lerpf(0.7, 2.6, amount)  # the drawn icicle grows far past the shot's size so the draw reads
		_orb_material.emission_energy_multiplier = lerpf(1.5, 5.0, amount)
		_orb.position = Vector3(0.15, 1.3, -0.3 - 0.45 * size)  # keep the butt of the icicle at the hands
		if randf() < 0.3:
			Vfx.burst(_orb.global_position, Color(0.85, 0.97, 1.0), 2, 1.2, 0.04, 0.35, -2.0, Vector3.UP, 180.0)
	var pulse := 1.0 + (0.08 * sin(_elapsed * 22.0) if amount >= 1.0 else 0.0)
	_orb.scale = Vector3.ONE * size * pulse
	_light.light_energy = lerpf(1.0, 4.0, amount)
	if _shot.aim_zoom_degrees > 0.0:
		user.set_meta(&"aim_zoom", _shot.aim_zoom_degrees * amount)
	if _aim_provider != null and _movement != null:
		var direction := _aim_provider.get_aim_context().direction
		_movement.face_direction(Vector3(direction.x, 0.0, direction.z), 0.15)
	if amount >= 1.0 and not _full_announced:
		_full_announced = true
		Sound.play(&"nova", user.global_position + Vector3.UP, -6.0)
		if _shot.icicle:
			Vfx.ring(_orb.global_position, 1.2, _shot.orb_color, 0.25, 0.3)
		else:
			FlipbookFx.play(&"fire_jab", _orb.global_position, 1.6)
		if _shot.icicle:
			Vfx.burst(_orb.global_position, Color(0.85, 0.97, 1.0), 24, 5.0, 0.06, 0.4, -6.0, Vector3.UP, 180.0)
			Vfx.ring(user.global_position + Vector3.UP * 0.05, 2.2, _shot.orb_color, 0.35, 0.3)
	if _elapsed >= _shot.max_hold_seconds:
		release(_aim_provider.get_aim_context() if _aim_provider != null else AimContext.new(user.global_position, -user.global_transform.basis.z))

func release(aim: AimContext) -> void:
	if _shot == null or _fired:
		return
	_fired = true
	var amount := charge()
	var origin := _orb.global_position
	var direction := aim.direction if aim != null else -user.global_transform.basis.z
	if aim != null and aim.has_target_position and aim.target_position.distance_to(origin) > 1.5:
		direction = aim.target_position - origin
	direction = direction.normalized()
	# A per-shot copy so knockback and the full-charge explosion scale with the charge.
	var reaction := _shot.duplicate() as ChargeShotDefinition
	reaction.knockback_force = lerpf(_shot.min_knockback, _shot.max_knockback, amount)
	reaction.knockup_force = 2.0 if amount < 1.0 else 3.0
	reaction.explosion_radius = _shot.full_explosion_radius if amount >= 1.0 else 0.0
	reaction.explosion_damage = _shot.full_explosion_damage if amount >= 1.0 else 0.0
	reaction.freeze_seconds = _shot.full_freeze_seconds if amount >= 1.0 else _shot.partial_freeze_seconds
	var projectile := _shot.projectile_scene.instantiate() as ElementalProjectile if _shot.projectile_scene != null else null
	if projectile != null:
		projectile.configure(user, lerpf(_shot.min_damage, _shot.max_damage, amount), _shot.projectile_lifetime,
			direction * lerpf(_shot.min_speed, _shot.max_speed, amount), Vector3.ZERO, _shot.impact_color)
		projectile.configure_reaction(reaction)
		get_tree().current_scene.add_child(projectile)
		projectile.global_position = origin
		projectile.scale = Vector3.ONE * lerpf(_shot.min_scale, _shot.max_scale, amount) * 1.2
	add_heat(lerpf(_shot.min_heat, _shot.max_heat, amount))
	var rig := user.get_node_or_null("VisualRig") as PlayerAnimationController
	if rig != null:
		rig.play_action(_shot.release_animation, 1.6)
	Sound.play(_shot.release_sound, origin, lerpf(-4.0, 4.0, amount))
	if _shot.icicle:
		FlipbookFx.play(&"ice_burst", origin, lerpf(1.0, 1.8, amount))
	else:
		FlipbookFx.play(&"fire_jab", origin, lerpf(1.2, 2.2, amount))
	var feel := get_tree().root.get_node_or_null(^"GameFeel")
	if feel != null and amount >= 1.0:
		feel.call("shake", 0.25, origin)
	_end()

func _end() -> void:
	if is_instance_valid(user):
		user.remove_meta(&"aim_zoom")
	if _movement != null:
		_movement.speed_multiplier = 1.0
	if is_instance_valid(_orb):
		_orb.queue_free()
	if is_instance_valid(_frost):
		_frost.emitting = false
		get_tree().create_timer(1.0).timeout.connect(_frost.queue_free)
	_shot = null
	finish()

func cancel() -> void:
	if _shot != null:
		_end()
	else:
		super.cancel()
