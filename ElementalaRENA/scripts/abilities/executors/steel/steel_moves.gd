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
static func streak(from: Vector3, to: Vector3, _color: Color, seconds: float = 0.18) -> void:
	if from.distance_to(to) < 0.05:
		return
	var recipe := VfxSpawner.load_recipe("steel/streak")
	var player := VfxSpawner.play(recipe, span(from, to, 0.22))
	if player != null:
		player.speed = recipe.duration() / maxf(seconds, 0.05)

## The placement of a drawn line (steel/streak, steel/cable) running from `from` to `to`.
static func span(from: Vector3, to: Vector3, width: float) -> Transform3D:
	var axis := to - from
	var length := maxf(axis.length(), 0.02)
	var forward := axis / length if axis.length() > 0.02 else Vector3.FORWARD
	var up := Vector3.UP if absf(forward.y) < 0.95 else Vector3.FORWARD
	return Transform3D(Basis.looking_at(forward, up) * Basis.from_scale(Vector3(width, 1.0, length)), (from + to) * 0.5)
