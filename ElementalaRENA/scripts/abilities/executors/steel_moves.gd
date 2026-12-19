class_name SteelMoves
extends RefCounted
## Helpers shared by Steel's executors (D56): finding enemies, cable streaks.

## Living enemies of `user` within `radius` of `center`.
static func enemies_near(user: Node3D, center: Vector3, radius: float) -> Array[Node3D]:
	var result: Array[Node3D] = []
	for target in CombatQuery.targets_in_sphere(user, center, radius, user):
		var health := HealthComponent.find_on(target)
		if health != null and health.is_alive() and DamageService.can_damage(user, health) and not DamageService.is_structure(target):
			result.append(target)
	return result

## The enemy best lined up with the aim within `reach` (dot of at least `min_dot`).
static func pick_enemy(user: Node3D, aim: AimContext, reach: float, min_dot: float) -> Node3D:
	var forward := aim.direction
	forward.y = 0.0
	forward = forward.normalized() if forward.length_squared() > 0.0001 else -user.global_transform.basis.z
	var best: Node3D
	var best_score := -INF
	for target in enemies_near(user, user.global_position, reach):
		var to := target.global_position - user.global_position
		to.y = 0.0
		var dot := to.normalized().dot(forward) if to.length_squared() > 0.0001 else 1.0
		if dot < min_dot:
			continue
		var score := dot * 2.0 - to.length() / reach
		if score > best_score:
			best_score = score
			best = target
	return best

## The fighter's AbilityController.
static func controller_of(user: Node) -> AbilityController:
	return user.get_node_or_null("AbilityController") as AbilityController if user != null else null

## A short steel-blue streak between two points (procedural gameplay effect).
static func streak(from: Vector3, to: Vector3, color: Color, seconds: float = 0.18) -> void:
	var root := Vfx.scene_root()
	if root == null or from.distance_to(to) < 0.05:
		return
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.03
	mesh.bottom_radius = 0.03
	mesh.height = from.distance_to(to)
	mesh.radial_segments = 6
	mesh.rings = 1
	mesh.material = Vfx.glow_material(Color(color, 0.8), 2.5)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)
	orient_between(node, from, to)
	var tween := node.create_tween()
	tween.tween_property(node, "scale", Vector3(0.1, 1.0, 0.1), seconds)
	tween.tween_callback(node.queue_free)

## Places a Y-up cylinder so it spans from `from` to `to`.
static func orient_between(node: Node3D, from: Vector3, to: Vector3) -> void:
	var axis := to - from
	var length := axis.length()
	if length < 0.0001:
		return
	var y := axis / length
	var x := y.cross(Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT).normalized()
	var z := x.cross(y).normalized()
	node.global_transform = Transform3D(Basis(x, y, z), (from + to) * 0.5)
