class_name ProjectileAbilityExecutor
extends AbilityExecutor
## Creates one configured projectile and completes the ability activation. With a measured
## impact frame (AbilityDefinition.impact_seconds) it fires on that frame of the cast clip.

var _pending_aim: AimContext
var _release_left: float = 0.0

func activate(aim: AimContext) -> bool:
	if user == null or definition == null or aim == null or definition.projectile_scene == null:
		return false
	var delay := definition.impact_delay()
	if delay > 0.0:
		_pending_aim = aim
		_release_left = delay
		return true
	return _release(aim)

func is_winding_up() -> bool:
	return _pending_aim != null

func _physics_process(delta: float) -> void:
	if _pending_aim == null:
		return
	_release_left -= delta
	if _release_left <= 0.0:
		var aim := _pending_aim
		_pending_aim = null
		if not _release(aim):
			finish()

## Spawns the projectile from where the caster is now.
func _release(aim: AimContext) -> bool:
	if user == null or not is_instance_valid(user) or not user.is_inside_tree():
		return false
	var projectile := create_projectile()
	if projectile == null:
		return false
	var spawn_position := default_spawn_position(aim)
	if definition.release_vfx != &"" and definition.spawn_socket != &"":
		var burst := VfxSpawner.play_at(String(definition.release_vfx), spawn_position, 1.0, aim.direction)
		if burst == null:
			push_warning("release effect %s did not play" % definition.release_vfx)
	get_tree().current_scene.add_child(projectile)
	projectile.global_position = spawn_position
	projectile.velocity = launch_velocity(spawn_position, aim)
	if definition.homing_turn_degrees > 0.0:
		# Only an enemy in the narrow ranged cone, and the turn fades with distance (D46).
		var target := AutoAim.find_target(user, projectile.velocity, AutoAim.PROJECTILE_REACH, AutoAim.RANGED_CONE_DEGREES)
		if target != null:
			var strength := AutoAim.ranged_strength(target.global_position.distance_to(spawn_position))
			projectile.home_on(target, definition.homing_turn_degrees * strength)
	finish()
	return true

func create_projectile() -> ElementalProjectile:
	var instance := definition.projectile_scene.instantiate()
	if instance == null:
		push_error("Projectile scene for ability '%s' failed to instantiate." % definition.ability_id)
		return null
	var projectile := instance as ElementalProjectile
	if projectile == null:
		push_error("Projectile scene for ability '%s' must have ElementalProjectile as its root script." % definition.ability_id)
		instance.free()
		return null
	projectile.configure(
		user,
		definition.projectile_damage,
		definition.projectile_lifetime,
		Vector3.ZERO,
		definition.projectile_gravity,
		definition.impact_color
	)
	projectile.configure_reaction(definition)
	projectile.scale = Vector3.ONE * definition.projectile_scale
	return projectile

func horizontal_aim_direction(aim: AimContext) -> Vector3:
	var horizontal_direction := aim.direction
	horizontal_direction.y = 0.0
	if horizontal_direction.is_zero_approx():
		horizontal_direction = -user.global_transform.basis.z
	horizontal_direction.y = 0.0
	return horizontal_direction.normalized()

func default_spawn_position(aim: AimContext) -> Vector3:
	if definition.spawn_socket != &"":
		# From the striking hand or foot, so the shot leaves the limb that throws it.
		return VfxSockets.position_of(user, definition.spawn_socket)
	var spawn_position := user.global_position + Vector3.UP * definition.projectile_spawn_height
	return spawn_position + horizontal_aim_direction(aim) * definition.projectile_spawn_distance

func launch_velocity(spawn_position: Vector3, aim: AimContext) -> Vector3:
	var aim_position := aim.target_position if aim.has_target_position else aim.origin + aim.direction * definition.projectile_aim_distance
	var shot_direction := aim_position - spawn_position
	if shot_direction.is_zero_approx():
		shot_direction = aim.direction
	shot_direction = shot_direction.normalized()
	return shot_direction * definition.projectile_speed + Vector3.UP * definition.projectile_arc_velocity
