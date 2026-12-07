class_name ChainLightningExecutor
extends AbilityExecutor
## Chain Lightning: an instant bolt to the enemy nearest the aim, which then jumps to more
## enemies nearby. Enemy projectiles near the path are fried along the way.

func activate(aim: AimContext) -> bool:
	var bolt := definition as LightningDefinition
	if bolt == null or aim == null or user == null:
		return false
	var origin := user.global_position + Vector3.UP * 1.35 - user.global_transform.basis.z * 0.5
	var direction := aim.direction
	if aim.has_target_position and aim.target_position.distance_to(origin) > 1.0:
		direction = (aim.target_position - origin).normalized()
	var first := _best_target(origin, direction, bolt)
	var end := origin + direction * bolt.bolt_range
	if first != null:
		end = first.global_position + Vector3.UP
	_fry_projectiles(origin, end)
	LightningArc.strike(origin, end, bolt.bolt_color, 0.25, 0.07)
	LightningArc.strike(origin, end, Color.WHITE, 0.14, 0.03)
	Sound.play(&"zap", origin, 2.0)
	if first != null:
		DamageService.apply_ability_hit(first, bolt.first_damage, user, direction, bolt, bolt.bolt_color)
		var hit: Array[Node3D] = [first]
		var from := end
		var damage := bolt.first_damage
		for jump in range(bolt.jumps):
			damage *= bolt.jump_damage_scale
			var next: Node3D = null
			var best := INF
			for target in CombatQuery.targets_in_sphere(user, from, bolt.jump_range, user):
				if target in hit:
					continue
				var distance := from.distance_to(target.global_position)
				if distance < best:
					best = distance
					next = target
			if next == null:
				break
			var to := next.global_position + Vector3.UP
			LightningArc.strike(from, to, bolt.bolt_color, 0.25, 0.05)
			DamageService.apply_ability_hit(next, damage, user, to - from, bolt, bolt.bolt_color, 0.7)
			hit.append(next)
			from = to
	Vfx.flash_light(origin, bolt.bolt_color, 4.0, 6.0, 0.12)
	finish()
	return true

## The enemy closest to the aim line within range (a forgiving cone).
func _best_target(origin: Vector3, direction: Vector3, bolt: LightningDefinition) -> Node3D:
	var best: Node3D = null
	var best_score := INF
	for target in CombatQuery.targets_in_sphere(user, origin + direction * bolt.bolt_range * 0.5, bolt.bolt_range * 0.6, user):
		var to_target := target.global_position + Vector3.UP - origin
		if to_target.length() > bolt.bolt_range or to_target.normalized().dot(direction) < 0.85:
			continue
		var score := to_target.length() * (2.0 - to_target.normalized().dot(direction))
		if score < best_score:
			best_score = score
			best = target
	return best

func _fry_projectiles(from: Vector3, to: Vector3) -> void:
	for node in get_tree().get_nodes_in_group(ElementalProjectile.GROUP):
		var projectile := node as ElementalProjectile
		if projectile == null or projectile.get_owner_node() == user or projectile.is_queued_for_deletion():
			continue
		var closest := Geometry3D.get_closest_point_to_segment(projectile.global_position, from, to)
		if closest.distance_to(projectile.global_position) < 1.5:
			LightningArc.strike(closest, projectile.global_position, Color.WHITE, 0.15, 0.03)
			Vfx.burst(projectile.global_position, Color(0.8, 0.78, 1.0), 8, 4.0, 0.05, 0.25, 0.0, Vector3.UP, 180.0)
			projectile.queue_free()
