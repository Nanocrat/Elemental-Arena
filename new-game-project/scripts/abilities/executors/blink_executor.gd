class_name BlinkExecutor
extends AbilityExecutor
## Blink: vanish in a crack of lightning and reappear a few metres away (where you're moving,
## else where you aim). The afterimage left behind zaps anyone who walks into it.

func activate(aim: AimContext) -> bool:
	var bolt := definition as LightningDefinition
	var movement := user as CharacterMovement
	if bolt == null or movement == null:
		return false
	var direction := movement.get_move_direction()
	if direction.length_squared() < 0.01 and aim != null:
		direction = aim.direction
	direction.y = 0.0
	if direction.length_squared() < 0.01:
		direction = -user.global_transform.basis.z
	direction = direction.normalized()
	var start := user.global_position
	# Stop short of walls.
	var chest := start + Vector3.UP * 1.0
	var distance := bolt.blink_distance
	# Stop short of walls (teleporting straight through fighters is fine).
	var exclusions := CombatQuery.collect_rids(user)
	var wall := user.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(chest, chest + direction * distance, 1, exclusions))
	while not wall.is_empty() and HealthComponent.find_on(wall.get("collider") as Node) != null:
		exclusions.append((wall.get("collider") as CollisionObject3D).get_rid())
		wall = user.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(chest, chest + direction * distance, 1, exclusions))
	if not wall.is_empty():
		distance = maxf(chest.distance_to(wall.position) - 0.6, 0.0)
	var destination := start + direction * distance
	var ground := CombatQuery.ground_below(user, destination + Vector3.UP * 1.5, user, 3.0, 6.0, 0.3)
	if not ground.is_empty() and movement.is_on_floor():
		destination.y = (ground.position as Vector3).y + 0.05
	movement.end_movement_ability()
	movement.global_position = destination
	movement.velocity = direction * movement.base_speed
	movement.face_direction(direction, 0.2)
	movement.rotation.y = atan2(-direction.x, -direction.z)
	LightningArc.strike(start + Vector3.UP, destination + Vector3.UP, bolt.bolt_color, 0.22, 0.08)
	LightningArc.strike(start + Vector3.UP * 0.5, destination + Vector3.UP * 1.4, Color.WHITE, 0.15, 0.03)
	Vfx.burst(start + Vector3.UP, bolt.bolt_color, 24, 5.0, 0.05, 0.3, 0.0, Vector3.UP, 180.0)
	Vfx.burst(destination + Vector3.UP, bolt.bolt_color.lightened(0.3), 24, 6.0, 0.05, 0.3, 0.0, Vector3.UP, 180.0)
	Vfx.flash_light(destination + Vector3.UP, bolt.bolt_color, 4.0, 5.0, 0.15)
	Sound.play(&"zap", destination, 2.0)
	_afterimage(start, bolt)
	finish()
	return true

func _afterimage(spot: Vector3, bolt: LightningDefinition) -> void:
	var root := get_tree().current_scene
	var ghost := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.35
	mesh.height = 1.8
	var material := Vfx.glow_material(Color(bolt.bolt_color, 0.35), 2.0)
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mesh.material = material
	ghost.mesh = mesh
	root.add_child(ghost)
	ghost.global_position = spot + Vector3.UP * 0.9
	var source := user
	var tween := ghost.create_tween()
	tween.tween_interval(bolt.afterimage_delay)
	tween.tween_callback(func() -> void:
		var origin := ghost.global_position
		for target in CombatQuery.targets_in_sphere(ghost, origin, bolt.afterimage_radius, source if is_instance_valid(source) else null):
			LightningArc.strike(origin, target.global_position + Vector3.UP, bolt.bolt_color, 0.2, 0.05)
			DamageService.apply_ability_hit(target, bolt.afterimage_damage, source if is_instance_valid(source) else null, target.global_position - origin, bolt, bolt.bolt_color, 0.6)
		Vfx.burst(origin, bolt.bolt_color, 20, 5.0, 0.05, 0.3, 0.0, Vector3.UP, 180.0)
		Sound.play(&"zap", origin, -2.0))
	tween.tween_property(material, "albedo_color:a", 0.0, 0.2)
	tween.tween_callback(ghost.queue_free)
