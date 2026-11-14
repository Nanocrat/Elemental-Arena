class_name ProjectileAbilityExecutor
extends AbilityExecutor
## Creates one configured projectile and completes the ability activation.

func activate(aim: AimContext) -> bool:
	if user == null or definition == null or aim == null or definition.projectile_scene == null:
		return false
	var instance := definition.projectile_scene.instantiate()
	if instance == null:
		push_error("Projectile scene for ability '%s' failed to instantiate." % definition.ability_id)
		return false
	var projectile := instance as ElementalProjectile
	if projectile == null:
		push_error("Projectile scene for ability '%s' must have ElementalProjectile as its root script." % definition.ability_id)
		instance.free()
		return false

	var horizontal_direction := aim.direction
	horizontal_direction.y = 0.0
	if horizontal_direction.is_zero_approx():
		horizontal_direction = -user.global_transform.basis.z
	horizontal_direction.y = 0.0
	horizontal_direction = horizontal_direction.normalized()
	var spawn_position := user.global_position + Vector3.UP * definition.projectile_spawn_height
	spawn_position += horizontal_direction * definition.projectile_spawn_distance
	var aim_position := aim.target_position if aim.has_target_position else aim.origin + aim.direction * definition.projectile_aim_distance
	var shot_direction := aim_position - spawn_position
	if shot_direction.is_zero_approx():
		shot_direction = aim.direction
	shot_direction = shot_direction.normalized()
	var initial_velocity := shot_direction * definition.projectile_speed
	initial_velocity += Vector3.UP * definition.projectile_arc_velocity
	projectile.configure(
		user,
		definition.projectile_damage,
		definition.projectile_lifetime,
		initial_velocity,
		definition.projectile_gravity,
		definition.impact_color
	)
	projectile.scale = Vector3.ONE * definition.projectile_scale
	get_tree().current_scene.add_child(projectile)
	projectile.global_position = spawn_position
	finish()
	return true
