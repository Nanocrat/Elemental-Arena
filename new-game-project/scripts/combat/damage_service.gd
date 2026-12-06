class_name DamageService
extends RefCounted
## Shared entry point for damage resolution; ability effects call this service.

static func apply_damage(target: Node, amount: float, source: Node = null) -> bool:
	if target == null or amount <= 0.0:
		return false
	var health := target as HealthComponent
	if health == null:
		health = target.get_node_or_null("HealthComponent") as HealthComponent
	if health == null:
		return false
	if not can_damage(source, health):
		return false
	health.apply_damage(amount, source)
	return true

## Damage plus knockback, hitstun and hit feedback. push_direction is the horizontal shove.
static func apply_hit(target: Node, amount: float, source: Node, push_direction: Vector3,
		knockback: float = 0.0, knockup: float = 0.0, stun: float = 0.0,
		color: Color = Color.WHITE, feel: float = 1.0) -> bool:
	if not apply_damage(target, amount, source):
		return false
	var body := find_movement(target)
	var target_3d := target as Node3D
	if body != null and (knockback > 0.0 or knockup > 0.0):
		push_direction.y = 0.0
		var impulse := push_direction.normalized() * knockback if not push_direction.is_zero_approx() else Vector3.ZERO
		impulse.y = knockup
		body.apply_knockback(impulse, stun)
	if target_3d != null:
		var tree := Engine.get_main_loop() as SceneTree
		var feel_node := tree.root.get_node_or_null(^"GameFeel") if tree != null else null
		if feel_node != null:
			feel_node.call("on_hit", target_3d.global_position, amount, color, feel)
	return true

## Same as apply_hit, reading knockback/knockup/stun/feel from an ability definition.
static func apply_ability_hit(target: Node, amount: float, source: Node, push_direction: Vector3,
		definition: AbilityDefinition, color: Color = Color.WHITE, feel_scale: float = 1.0) -> bool:
	if definition == null:
		return apply_hit(target, amount, source, push_direction, 0.0, 0.0, 0.0, color, feel_scale)
	return apply_hit(target, amount, source, push_direction, definition.knockback_force,
		definition.knockup_force, definition.hitstun_seconds, color, definition.hit_feel * feel_scale)

static func find_movement(node: Node) -> CharacterMovement:
	var current := node
	while current != null:
		if current is CharacterMovement:
			return current as CharacterMovement
		current = current.get_parent()
	return null

## False when source and target share a non-zero team (no friendly fire, no self-hits).
static func can_damage(source: Node, target_health: HealthComponent) -> bool:
	if source == null or target_health == null:
		return true
	var source_health := HealthComponent.find_on(source)
	if source_health == null:
		return true
	if source_health == target_health:
		return false
	return source_health.team_id == 0 or source_health.team_id != target_health.team_id
