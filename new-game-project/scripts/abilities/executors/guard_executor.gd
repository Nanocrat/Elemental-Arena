class_name GuardExecutor
extends AbilityExecutor
## Holds a guard in front of the fighter (see GuardDefinition). While active the fighter
## carries a "guard" meta that DamageService reads to soften hits from the front.

const GUARD_META: StringName = &"guard"

var _guard: GuardDefinition
var _movement: CharacterMovement
var _aim_provider: AimProvider
var _elapsed: float = 0.0
var _shield: Node3D
var _forward: Vector3 = Vector3.FORWARD
var _released: bool = false

func activate(_aim: AimContext) -> bool:
	_guard = definition as GuardDefinition
	if _guard == null or user == null:
		return false
	_movement = user as CharacterMovement
	_aim_provider = user.get_node_or_null("AimProvider") as AimProvider
	if _movement != null:
		_movement.speed_multiplier = _guard.move_speed_multiplier
	_forward = -user.global_transform.basis.z
	_build_shield()
	_update_guard()
	if _guard.look == GuardDefinition.Look.BOULDER:
		Sound.play(&"rock_crack", user.global_position, -2.0)
		Vfx.burst(user.global_position + Vector3.UP * 0.2 - _forward * -0.8, Color(0.55, 0.46, 0.36), 18, 5.0, 0.1, 0.5, -12.0, Vector3.UP, 50.0, true)
	else:
		Sound.play(&"water_splash", user.global_position + Vector3.UP, -4.0)
	return true

func release(aim: AimContext) -> void:
	if _guard == null or _released:
		return
	_released = true
	if _guard.throw_on_release:
		_throw(aim)
	_end()

func _physics_process(delta: float) -> void:
	if _guard == null:
		return
	_elapsed += delta
	if _elapsed >= _guard.max_hold_seconds:
		release(_aim_provider.get_aim_context() if _aim_provider != null else null)
		return
	if _aim_provider != null:
		var direction := _aim_provider.get_aim_context().direction
		direction.y = 0.0
		if direction.length_squared() > 0.01:
			_forward = _forward.slerp(direction.normalized(), minf(delta * 12.0, 1.0)).normalized()
	elif _movement != null:
		_forward = -user.global_transform.basis.z
	if _movement != null:
		_movement.face_direction(_forward, 0.15)
	_update_guard()
	_block_projectiles()
	if _shield != null:
		_shield.global_transform = Transform3D(Basis.looking_at(_forward, Vector3.UP), user.global_position + Vector3.UP * 1.1 + _forward * 0.85)
		if _guard.look == GuardDefinition.Look.WATER:
			_shield.rotate_object_local(Vector3.FORWARD, delta * 3.0)

func _update_guard() -> void:
	user.set_meta(GUARD_META, {"forward": _forward, "cos": cos(deg_to_rad(_guard.guard_half_angle_degrees)), "reduction": _guard.damage_reduction})

## Enemy projectiles that reach the guard are stopped dead.
func _block_projectiles() -> void:
	var center := user.global_position + Vector3.UP * 1.1
	for node in get_tree().get_nodes_in_group(ElementalProjectile.GROUP):
		var projectile := node as ElementalProjectile
		if projectile == null or projectile.is_queued_for_deletion() or projectile.get_owner_node() == user:
			continue
		var offset := projectile.global_position - center
		if offset.length() > _guard.guard_radius:
			continue
		var flat := Vector3(offset.x, 0.0, offset.z)
		if flat.length() > 0.3 and flat.normalized().dot(_forward) < cos(deg_to_rad(_guard.guard_half_angle_degrees)):
			continue
		Vfx.burst(projectile.global_position, _guard.guard_color, 16, 5.0, 0.08, 0.35, -8.0, _forward, 70.0, _guard.look == GuardDefinition.Look.BOULDER)
		Sound.play(&"rock_crack" if _guard.look == GuardDefinition.Look.BOULDER else &"water_impact", projectile.global_position, -2.0)
		projectile.queue_free()

func _throw(aim: AimContext) -> void:
	if _guard.projectile_scene == null or _shield == null:
		return
	var origin := _shield.global_position
	var direction := _forward
	if aim != null:
		direction = aim.direction
		if aim.has_target_position and aim.target_position.distance_to(origin) > 1.5:
			direction = (aim.target_position - origin).normalized()
	var projectile := _guard.projectile_scene.instantiate() as ElementalProjectile
	if projectile == null:
		return
	projectile.configure(user, _guard.throw_damage, _guard.projectile_lifetime,
		direction.normalized() * _guard.throw_speed + Vector3.UP * _guard.throw_lift, _guard.projectile_gravity, _guard.impact_color)
	projectile.configure_reaction(_guard)
	get_tree().current_scene.add_child(projectile)
	projectile.global_position = origin
	projectile.scale = Vector3.ONE * _guard.projectile_scale
	var rig := user.get_node_or_null("VisualRig") as PlayerAnimationController
	if rig != null:
		rig.play_action(&"ual2/OverhandThrow", 1.6)
	Sound.play(&"rock_crack", origin, 2.0)

func _build_shield() -> void:
	_shield = Node3D.new()
	_shield.top_level = true
	user.add_child(_shield)
	if _guard.look == GuardDefinition.Look.BOULDER:
		var rock := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radius = 0.7
		mesh.height = 1.25
		mesh.radial_segments = 7
		mesh.rings = 4
		mesh.material = Vfx.rock_material(_guard.guard_color)
		rock.mesh = mesh
		rock.rotation = Vector3(randf(), randf(), randf())
		_shield.add_child(rock)
		rock.scale = Vector3(0.2, 0.2, 0.2)
		rock.create_tween().tween_property(rock, "scale", Vector3.ONE, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		# A curved, rippling disc of water with a bright rim.
		var disc := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radius = 1.0
		mesh.height = 0.5
		mesh.radial_segments = 24
		mesh.rings = 8
		var material := Vfx.glow_material(Color(_guard.guard_color, 0.42), 1.2)
		mesh.material = material
		disc.mesh = mesh
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		disc.rotation.x = PI * 0.5
		disc.scale = Vector3(1.1, 1.0, 1.35)
		_shield.add_child(disc)
		var rim := MeshInstance3D.new()
		var rim_mesh := TorusMesh.new()
		rim_mesh.inner_radius = 1.0
		rim_mesh.outer_radius = 1.1
		rim_mesh.rings = 32
		rim_mesh.ring_segments = 6
		rim_mesh.material = Vfx.glow_material(Color(0.8, 0.95, 1.0, 0.8), 2.0)
		rim.mesh = rim_mesh
		rim.rotation.x = PI * 0.5
		rim.scale = Vector3(1.1, 1.0, 1.35)
		_shield.add_child(rim)
		_shield.scale = Vector3(0.1, 0.1, 0.1)
		_shield.create_tween().tween_property(_shield, "scale", Vector3.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _end() -> void:
	if _movement != null:
		_movement.speed_multiplier = 1.0
	if user != null and user.has_meta(GUARD_META):
		user.remove_meta(GUARD_META)
	if is_instance_valid(_shield):
		if _guard.look == GuardDefinition.Look.WATER:
			Vfx.burst(_shield.global_position, _guard.guard_color, 18, 4.0, 0.07, 0.4, -10.0, Vector3.DOWN, 80.0)
		_shield.queue_free()
	_guard = null
	finish()

func cancel() -> void:
	if _guard != null:
		_end()
	else:
		super.cancel()
