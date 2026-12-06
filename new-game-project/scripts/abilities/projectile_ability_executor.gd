class_name ProjectileAbilityExecutor
extends AbilityExecutor
## Creates one configured projectile and completes the ability activation.

func activate(aim: AimContext) -> bool:
	if user == null or definition == null or aim == null or definition.projectile_scene == null:
		return false
	var projectile := create_projectile()
	if projectile == null:
		return false
	var spawn_position := default_spawn_position(aim)
	get_tree().current_scene.add_child(projectile)
	projectile.global_position = spawn_position
	projectile.velocity = launch_velocity(spawn_position, aim)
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
	var spawn_position := user.global_position + Vector3.UP * definition.projectile_spawn_height
	return spawn_position + horizontal_aim_direction(aim) * definition.projectile_spawn_distance

func launch_velocity(spawn_position: Vector3, aim: AimContext) -> Vector3:
	var aim_position := aim.target_position if aim.has_target_position else aim.origin + aim.direction * definition.projectile_aim_distance
	var shot_direction := aim_position - spawn_position
	if shot_direction.is_zero_approx():
		shot_direction = aim.direction
	shot_direction = shot_direction.normalized()
	return shot_direction * definition.projectile_speed + Vector3.UP * definition.projectile_arc_velocity
