class_name EarthEruptionExecutor
extends AbilityExecutor
## Validates a ground point, raises procedural rocks, then applies one occlusion-aware AoE.

const AFTERGLOW_SECONDS: float = 0.8
const FADE_SECONDS: float = 0.32

var _attack: EarthAttackDefinition
var _impact_position: Vector3
var _ground_normal: Vector3
var _ground_rid: RID
var _elapsed: float = 0.0
var _dust_spawned: bool = false
var _hit_target_ids: Dictionary = {}
var _excluded_rids: Array[RID] = []
var _effect_root: Node3D
var _rocks: Array[Dictionary] = []
var _rock_material: StandardMaterial3D

func activate(aim: AimContext) -> bool:
	if user == null or not (definition is EarthAttackDefinition) or aim == null:
		return false
	_attack = definition as EarthAttackDefinition
	_collect_excluded_rids(user)
	var intended_point: Variant = _get_intended_point(aim)
	if intended_point == null:
		return false
	var ground: Dictionary = _resolve_ground_surface(intended_point)
	if ground.is_empty():
		return false
	_impact_position = ground["position"]
	_ground_normal = ground["normal"]
	_ground_rid = ground["collider_rid"]
	_create_eruption_formation()
	if _rocks.is_empty():
		_effect_root.queue_free()
		_effect_root = null
		return false
	return true

func _physics_process(delta: float) -> void:
	if _attack == null:
		return
	_elapsed += delta
	var rise_ratio := clampf(_elapsed / maxf(_attack.startup_seconds, 0.01), 0.0, 1.0)
	var eased_ratio := 1.0 - pow(1.0 - rise_ratio, 3.0)
	_update_rock_positions(eased_ratio)
	var damage_window_end := _attack.startup_seconds + _attack.damage_window_seconds
	if _elapsed >= _attack.startup_seconds and _elapsed <= damage_window_end:
		_apply_impact_damage()
		if not _dust_spawned:
			_dust_spawned = true
			_spawn_dust()
			Sound.play(&"rock_crack", _impact_position + Vector3.UP * 0.5, -2.0 + 3.0 * _attack.rock_scale)
			Sound.play(&"earth_rumble", _impact_position, -4.0)
			Vfx.ring(_impact_position, _attack.impact_radius * 1.3, _attack.stone_color.lightened(0.35), 0.35)
			var feel := get_tree().root.get_node_or_null(^"GameFeel")
			if feel != null:
				feel.call("shake", 0.15 + 0.08 * _attack.rock_scale, _impact_position)
	if _elapsed > damage_window_end:
		_finish_visual_lifetime()
		finish()

func _get_intended_point(aim: AimContext) -> Variant:
	var intended: Vector3
	if aim.has_target_position:
		intended = aim.target_position
	else:
		var direction := aim.direction
		direction.y = 0.0
		if direction.is_zero_approx():
			direction = -user.global_transform.basis.z
			direction.y = 0.0
		if direction.is_zero_approx():
			return null
		intended = user.global_position + direction.normalized() * minf(_attack.target_range, 8.0)
	var horizontal_offset := intended - user.global_position
	horizontal_offset.y = 0.0
	var distance := horizontal_offset.length()
	if distance > _attack.target_range:
		return null
	if distance < _attack.minimum_target_distance:
		var direction := horizontal_offset.normalized()
		if direction.is_zero_approx():
			direction = aim.direction
			direction.y = 0.0
		if direction.is_zero_approx():
			direction = -user.global_transform.basis.z
			direction.y = 0.0
		if direction.is_zero_approx():
			return null
		intended = user.global_position + direction.normalized() * _attack.minimum_target_distance
	return intended

func _resolve_ground_surface(intended: Vector3) -> Dictionary:
	var start := intended + Vector3.UP * _attack.ground_probe_height
	var finish_position := intended - Vector3.UP * _attack.ground_probe_depth
	var exclusions := _excluded_rids.duplicate()
	for _attempt in range(16):
		var query := PhysicsRayQueryParameters3D.create(start, finish_position, _attack.ground_collision_mask, exclusions)
		query.collide_with_bodies = true
		query.collide_with_areas = true
		var hit := user.get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			return {}
		var collider := hit.get("collider") as Node
		if _find_health_component(collider) != null:
			var target_object := collider as CollisionObject3D
			if target_object != null:
				exclusions.append(target_object.get_rid())
				continue
		var normal: Vector3 = hit.normal
		if normal.dot(Vector3.UP) < _attack.minimum_ground_normal_y:
			return {}
		return {
			"position": hit.position,
			"normal": normal.normalized(),
			"collider_rid": (collider as CollisionObject3D).get_rid() if collider is CollisionObject3D else RID()
		}
	return {}

func _create_eruption_formation() -> void:
	_effect_root = Node3D.new()
	_effect_root.name = "EarthEruptionEffect"
	get_tree().current_scene.add_child(_effect_root)
	_rock_material = StandardMaterial3D.new()
	_rock_material.albedo_color = _attack.stone_color
	_rock_material.roughness = 0.94
	_rock_material.metallic = 0.0
	_rock_material.emission_enabled = true
	_rock_material.emission = _attack.stone_color.darkened(0.65)
	_rock_material.emission_energy_multiplier = 0.12 * _attack.dust_intensity
	var rock_mesh := SphereMesh.new()
	rock_mesh.radial_segments = 7
	rock_mesh.rings = 4
	rock_mesh.radius = 0.5
	rock_mesh.height = 0.9
	rock_mesh.material = _rock_material
	for offset in _get_formation_offsets():
		var candidate := _impact_position + offset
		var to_rock := candidate - user.global_position
		to_rock.y = 0.0
		var safe_radius := _attack.minimum_target_distance + maxf(_attack.rock_scale * 0.45, 0.55)
		if to_rock.length() < safe_radius:
			if offset.is_zero_approx():
				var away := to_rock.normalized()
				if away.is_zero_approx():
					away = -user.global_transform.basis.z
					away.y = 0.0
				candidate = user.global_position + away.normalized() * safe_radius
				candidate.y = _impact_position.y
			else:
				continue
		var surface := _resolve_ground_surface(candidate)
		if surface.is_empty():
			continue
		var scale_variation := 1.0 + 0.08 * float(_rocks.size() % 3 - 1)
		var scale := Vector3(0.8, 1.15, 0.85) * _attack.rock_scale * scale_variation
		var align_basis := Basis(Quaternion(Vector3.UP, surface.normal))
		var rotation_basis := Basis(surface.normal, float(_rocks.size()) * 0.83)
		var final_position: Vector3 = surface.position + surface.normal * (0.3 * scale.y)
		var rock := MeshInstance3D.new()
		rock.mesh = rock_mesh
		rock.scale = scale
		rock.global_transform = Transform3D(rotation_basis * align_basis, surface.position - surface.normal * _attack.rise_height)
		_effect_root.add_child(rock)
		_rocks.append({
			"node": rock,
			"start": surface.position - surface.normal * _attack.rise_height,
			"finish": final_position
		})

func _get_formation_offsets() -> Array[Vector3]:
	var offsets: Array[Vector3] = [Vector3.ZERO]
	if _attack.rock_count <= 1:
		return offsets
	var away_direction := _impact_position - user.global_position
	away_direction.y = 0.0
	if away_direction.is_zero_approx():
		away_direction = -user.global_transform.basis.z
		away_direction.y = 0.0
	away_direction = away_direction.normalized()
	var right_direction := away_direction.rotated(Vector3.UP, PI * 0.5)
	for rock_index in range(1, _attack.rock_count):
		var ratio := float(rock_index - 1) / float(maxi(_attack.rock_count - 2, 1))
		var angle := deg_to_rad(lerpf(-80.0, 80.0, ratio))
		var direction := away_direction * cos(angle) + right_direction * sin(angle)
		offsets.append(direction * _attack.formation_radius)
	return offsets

func _update_rock_positions(rise_ratio: float) -> void:
	for rock_data in _rocks:
		var rock := rock_data.node as MeshInstance3D
		if is_instance_valid(rock):
			var start_position: Vector3 = rock_data.start
			var final_position: Vector3 = rock_data.finish
			rock.global_position = start_position.lerp(final_position, rise_ratio)

func _apply_impact_damage() -> void:
	var query := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = _attack.impact_radius
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, _impact_position + _ground_normal * (_attack.impact_radius * 0.45))
	query.collision_mask = HealthComponent.HURTBOX_MASK   # candidates must have health anyway
	query.collide_with_bodies = true
	query.collide_with_areas = true
	query.exclude = _excluded_rids
	var candidates := user.get_world_3d().direct_space_state.intersect_shape(query, 64)
	for candidate in candidates:
		var collider := candidate.get("collider") as Node
		var health := _find_health_component(collider)
		if health == null or _hit_target_ids.has(health.get_instance_id()):
			continue
		var target := _find_health_owner(collider)
		if target == null or not _target_is_in_impact_area(target) or not _has_clear_path(target):
			continue
		var push := target.global_position - _impact_position
		if DamageService.apply_ability_hit(target, _attack.eruption_damage, user, push, _attack, _attack.stone_color.lightened(0.3)):
			_hit_target_ids[health.get_instance_id()] = true

func _target_is_in_impact_area(target: Node3D) -> bool:
	var target_offset := target.global_position - _impact_position
	target_offset -= _ground_normal * target_offset.dot(_ground_normal)
	return target_offset.length() <= _attack.impact_radius

func _has_clear_path(target: Node3D) -> bool:
	var ray_start := _impact_position + _ground_normal * 0.12
	var ray_end := target.global_position + Vector3.UP * 0.9
	var exclusions := _excluded_rids.duplicate()
	if _ground_rid.is_valid():
		exclusions.append(_ground_rid)
	var query := PhysicsRayQueryParameters3D.create(ray_start, ray_end, _attack.target_collision_mask, exclusions)
	query.collide_with_bodies = true
	query.collide_with_areas = true
	var hit := user.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return true
	var hit_health := _find_health_component(hit.get("collider") as Node)
	return hit_health != null and hit_health.get_instance_id() == _find_health_component(target).get_instance_id()

func _spawn_dust() -> void:
	for rock_data in _rocks:
		var rock := rock_data.node as MeshInstance3D
		if not is_instance_valid(rock):
			continue
		var dust := CPUParticles3D.new()
		dust.amount = int(10.0 * _attack.dust_intensity)
		dust.lifetime = 0.38
		dust.one_shot = true
		dust.explosiveness = 0.9
		dust.emitting = true
		dust.direction = _ground_normal
		dust.spread = 48.0
		dust.initial_velocity_min = 0.8
		dust.initial_velocity_max = 2.3 * _attack.dust_intensity
		dust.gravity = Vector3(0.0, -3.0, 0.0)
		dust.scale_amount_min = 0.06
		dust.scale_amount_max = 0.16 * _attack.dust_intensity
		dust.color = _attack.stone_color.lightened(0.25)
		var dust_mesh := SphereMesh.new()
		dust_mesh.radius = 0.08
		dust_mesh.height = 0.16
		dust_mesh.material = _rock_material
		dust.mesh = dust_mesh
		_effect_root.add_child(dust)
		dust.global_position = rock.global_position

func _finish_visual_lifetime() -> void:
	if not is_instance_valid(_effect_root):
		return
	var material := _rock_material
	var tween := _effect_root.create_tween()
	tween.tween_interval(AFTERGLOW_SECONDS)
	# Rocks stay opaque while standing; alpha blending is only enabled for the fade-out.
	tween.tween_callback(func() -> void:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS)
	tween.tween_property(material, "albedo_color:a", 0.0, FADE_SECONDS)
	tween.tween_callback(_effect_root.queue_free)

func _find_health_component(node: Node) -> HealthComponent:
	var current := node
	while current != null:
		var health := current as HealthComponent
		if health == null:
			health = current.get_node_or_null("HealthComponent") as HealthComponent
		if health != null:
			return health
		current = current.get_parent()
	return null

func _find_health_owner(node: Node) -> Node3D:
	var current := node
	while current != null:
		if _find_health_component(current) != null:
			return current as Node3D
		current = current.get_parent()
	return null

func _collect_excluded_rids(node: Node) -> void:
	var collision_object := node as CollisionObject3D
	if collision_object != null:
		_excluded_rids.append(collision_object.get_rid())
	for child in node.get_children():
		_collect_excluded_rids(child)
