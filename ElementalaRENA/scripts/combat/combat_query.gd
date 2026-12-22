class_name CombatQuery
extends RefCounted
## Finds damageable fighters/targets (nodes owning a HealthComponent) in a volume.

## Returns unique health owners whose colliders overlap the sphere, excluding `exclude_root` and its children.
static func targets_in_sphere(world_node: Node3D, center: Vector3, radius: float, exclude_root: Node = null,
		_collision_mask: int = 0xFFFFFFFF) -> Array[Node3D]:   # kept for callers; queries use the hurtbox layer
	var results: Array[Node3D] = []
	if world_node == null or not world_node.is_inside_tree() or radius <= 0.0:
		return results
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, center)
	# Only things with health can be targets: look at the hurtbox layer, not the whole level.
	query.collision_mask = HealthComponent.HURTBOX_MASK
	query.collide_with_bodies = true
	query.collide_with_areas = true
	if exclude_root != null:
		query.exclude = collect_rids(exclude_root)
	var seen: Dictionary = {}
	for hit in world_node.get_world_3d().direct_space_state.intersect_shape(query, 64):
		var collider := hit.get("collider") as Node
		var health := HealthComponent.find_on(collider)
		if health == null or seen.has(health.get_instance_id()):
			continue
		var owner_node := health.get_parent() as Node3D
		if owner_node == null:
			continue
		if exclude_root != null and (owner_node == exclude_root or exclude_root.is_ancestor_of(owner_node)):
			continue
		seen[health.get_instance_id()] = true
		results.append(owner_node)
	return results

static func collect_rids(node: Node) -> Array[RID]:
	var rids: Array[RID] = []
	_collect(node, rids)
	return rids

static func _collect(node: Node, rids: Array[RID]) -> void:
	var collision_object := node as CollisionObject3D
	if collision_object != null:
		rids.append(collision_object.get_rid())
	for child in node.get_children():
		_collect(child, rids)

## Ground point below `point` (ignores fighters). Returns {} when there is no walkable ground.
static func ground_below(world_node: Node3D, point: Vector3, exclude_root: Node = null, probe_up: float = 6.0,
		probe_down: float = 30.0, minimum_normal_y: float = 0.55) -> Dictionary:
	var exclusions: Array[RID] = []
	if exclude_root != null:
		exclusions = collect_rids(exclude_root)
	var space := world_node.get_world_3d().direct_space_state
	for _attempt in range(8):
		var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * probe_up, point - Vector3.UP * probe_down, 1, exclusions)
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			return {}
		var collider := hit.get("collider") as CollisionObject3D
		if HealthComponent.find_on(collider) != null and collider != null:
			exclusions.append(collider.get_rid())
			continue
		if (hit.normal as Vector3).y < minimum_normal_y:
			return {}
		return hit
	return {}

## The nearest living enemy anyone could plainly see, or null. For the camera and the fighters' own eyes: it skips
## melded Shadows, and a Shadow among his Masquerade copies, so neither can give him away.
static func nearest_visible_enemy(body: Node3D, reach: float) -> Node3D:
	var found := visible_enemies(body, reach)
	return null if found.is_empty() else found[0]

## Every enemy nearest_visible_enemy could pick, nearest first.
static func visible_enemies(body: Node3D, reach: float) -> Array[Node3D]:
	var own := HealthComponent.find_on(body)
	var found: Array[Node3D] = []
	for node in body.get_tree().get_nodes_in_group(&"fighters"):
		var other := node as Node3D
		if other == null or other == body or DamageService.is_untargetable(other) or other.has_meta(UltimateExecutor.MasqueradeEffect.META):
			continue
		var health := HealthComponent.find_on(other)
		if health == null or not health.is_alive() or (own != null and own.team_id != 0 and own.team_id == health.team_id):
			continue
		if other.global_position.distance_to(body.global_position) < reach:
			found.append(other)
	var here := body.global_position
	found.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_squared_to(here) < b.global_position.distance_squared_to(here))
	return found
