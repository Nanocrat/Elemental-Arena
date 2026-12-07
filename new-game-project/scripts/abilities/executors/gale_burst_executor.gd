class_name GaleBurstExecutor
extends AbilityExecutor
## Instant cone of wind: shoves enemies, sends enemy projectiles back, recoils the caster.

func activate(aim: AimContext) -> bool:
	var gale := definition as GaleBurstDefinition
	if gale == null or aim == null or user == null:
		return false
	var origin := user.global_position + Vector3.UP * 1.2
	var direction := (aim.target_position - origin) if aim.has_target_position else aim.direction
	if direction.is_zero_approx():
		direction = -user.global_transform.basis.z
	var movement := user as CharacterMovement
	var airborne := movement != null and not movement.is_on_floor()
	# From the air you can blast steeply down (a spike); on the ground it stays fairly level.
	direction = direction.normalized()
	direction.y = clampf(direction.y, -0.95 if airborne else -0.4, 0.5)
	direction = direction.normalized()
	var flat := Vector3(direction.x, 0.0, direction.z).normalized()
	if flat.is_zero_approx():
		flat = -user.global_transform.basis.z
	var spike := airborne and direction.y < -0.35
	var minimum_dot := cos(deg_to_rad(gale.cone_half_angle_degrees))

	for target in CombatQuery.targets_in_sphere(user, origin + direction * gale.cone_range * 0.5, gale.cone_range * 0.6, user):
		var to_target := target.global_position + Vector3.UP - origin
		if to_target.length() > gale.cone_range or (to_target.length() > 1.2 and to_target.normalized().dot(direction) < minimum_dot):
			continue
		if spike:
			# Hammer them into the ground along the aim, then they're knocked down.
			if DamageService.apply_hit(target, gale.burst_damage, user, Vector3.ZERO, 0.0, 0.0, 0.5, gale.gale_color, gale.hit_feel * 1.2):
				var body := DamageService.find_movement(target)
				if body != null:
					body.apply_knockback(direction * gale.spike_force, 0.6)
					body.apply_knockdown(gale.spike_knockdown_seconds)
		else:
			DamageService.apply_ability_hit(target, gale.burst_damage, user, flat, gale, gale.gale_color)

	var reflected := 0
	for node in get_tree().get_nodes_in_group(ElementalProjectile.GROUP):
		var projectile := node as ElementalProjectile
		if projectile == null or projectile.get_owner_node() == user:
			continue
		var to_projectile := projectile.global_position - origin
		if to_projectile.length() > gale.cone_range * 1.1:
			continue
		if to_projectile.length() > 1.5 and to_projectile.normalized().dot(direction) < cos(deg_to_rad(gale.cone_half_angle_degrees + 15.0)):
			continue
		var back_to := projectile.get_owner_node()
		var new_direction := direction
		if is_instance_valid(back_to):
			new_direction = ((back_to as Node3D).global_position + Vector3.UP - projectile.global_position).normalized()
		projectile.deflect(user, new_direction * projectile.velocity.length() * gale.reflect_multiplier, gale.reflect_multiplier)
		Sound.play(&"whoosh", projectile.global_position, 2.0)
		reflected += 1

	_recoil(gale, flat)
	_effects(gale, origin, direction, reflected)
	finish()
	return true

func _recoil(gale: GaleBurstDefinition, flat: Vector3) -> void:
	var movement := user as CharacterMovement
	if movement == null:
		return
	if movement.is_on_floor():
		movement.velocity.x -= flat.x * gale.ground_recoil
		movement.velocity.z -= flat.z * gale.ground_recoil
	else:
		movement.launch(-flat * gale.air_recoil + Vector3.UP * gale.air_recoil_up)

func _effects(gale: GaleBurstDefinition, origin: Vector3, direction: Vector3, reflected: int) -> void:
	var root := get_tree().current_scene
	var axis_basis := Basis.looking_at(direction, Vector3.UP if absf(direction.y) < 0.95 else Vector3.FORWARD)
	# Rings face along the blast and travel outward.
	for index in range(3):
		var mesh := TorusMesh.new()
		mesh.inner_radius = 0.85
		mesh.outer_radius = 1.0
		mesh.rings = 32
		mesh.ring_segments = 4
		var material := Vfx.glow_material(Color(gale.gale_color, 0.55), 1.4)
		mesh.material = material
		var ring := MeshInstance3D.new()
		ring.mesh = mesh
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(ring)
		var start := origin + direction * (0.6 + index * 0.6)
		ring.global_transform = Transform3D(axis_basis * Basis(Vector3.RIGHT, PI * 0.5), start)
		ring.scale = Vector3.ONE * (0.3 + index * 0.2)
		var tween := ring.create_tween().set_parallel(true)
		var duration := 0.28 + index * 0.05
		tween.tween_property(ring, "global_position", start + direction * gale.cone_range * 0.8, duration).set_ease(Tween.EASE_OUT)
		var spread := tan(deg_to_rad(gale.cone_half_angle_degrees)) * gale.cone_range * 0.8
		tween.tween_property(ring, "scale", Vector3.ONE * spread, duration).set_ease(Tween.EASE_OUT)
		tween.tween_property(material, "albedo_color:a", 0.0, duration)
		tween.chain().tween_callback(ring.queue_free)
	Vfx.burst(origin + direction * 0.8, gale.gale_color, 40, 20.0, 0.07, 0.35, 0.0, direction, gale.cone_half_angle_degrees * 0.8)
	var feel := get_tree().root.get_node_or_null(^"GameFeel")
	if feel != null:
		feel.call("shake", 0.2 + 0.1 * reflected, origin)
