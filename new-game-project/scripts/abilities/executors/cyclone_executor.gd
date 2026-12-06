class_name CycloneExecutor
extends AbilityExecutor
## Spawns a Cyclone in front of the user travelling along the aim.

func activate(aim: AimContext) -> bool:
	var cyclone_definition := definition as CycloneDefinition
	if cyclone_definition == null or aim == null or user == null:
		return false
	var direction := aim.target_position - user.global_position if aim.has_target_position else aim.direction
	direction.y = 0.0
	if direction.is_zero_approx():
		direction = -user.global_transform.basis.z
		direction.y = 0.0
	direction = direction.normalized()
	var cyclone := Cyclone.new()
	cyclone.configure(user, cyclone_definition, direction)
	get_tree().current_scene.add_child(cyclone)
	var spawn := user.global_position + direction * cyclone_definition.spawn_distance
	var ground := CombatQuery.ground_below(user, spawn, user, 2.0, 6.0)
	cyclone.global_position = ground.position if not ground.is_empty() else user.global_position
	Vfx.burst(user.global_position + Vector3.UP, cyclone_definition.cyclone_color, 20, 8.0, 0.07, 0.4, 0.0, direction, 40.0)
	finish()
	return true
