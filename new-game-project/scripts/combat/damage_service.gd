class_name DamageService
extends RefCounted
## Shared entry point for damage resolution; ability effects call this service.

static func apply_damage(target: Node, amount: float, source: Node = null) -> bool:
	if target == null or amount <= 0.0 or HealthComponent.is_damage_blocked():
		return false
	var health := target as HealthComponent
	if health == null:
		health = target.get_node_or_null("HealthComponent") as HealthComponent
	if health == null:
		return false
	if not can_damage(source, health):
		return false
	var element := _element_of(health.get_parent())
	if element != null:
		amount *= element.damage_taken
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
	var target_element := _element_of(target)
	if target_element != null and target_element.knockback_resistance > 0.0:
		var keep := 1.0 - target_element.knockback_resistance
		knockback *= keep
		knockup *= keep
		stun *= keep
	_apply_burn(target, source)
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
	var landed := apply_hit(target, amount, source, push_direction, definition.knockback_force,
		definition.knockup_force, definition.hitstun_seconds, color, definition.hit_feel * feel_scale)
	if landed and definition.knockdown_seconds > 0.0:
		var body := find_movement(target)
		if body != null:
			var target_element := _element_of(target)
			var keep := 1.0 - (target_element.knockback_resistance if target_element != null else 0.0)
			body.apply_knockdown(definition.knockdown_seconds * keep)
	return landed

## Fire's Heat passive bonus: every hit sets the target alight briefly.
static func _apply_burn(target: Node, source: Node) -> void:
	if source == null:
		return
	var element := _element_of(source)
	if element == null or element.burn_seconds <= 0.0:
		return
	var health := HealthComponent.find_on(target)
	if health == null or not health.is_alive():
		return
	StatusEffects.for_target(health.get_parent()).apply_burn(source, element.burn_seconds, element.burn_tick_damage, element.burn_tick_interval)

static func _element_of(node: Node) -> ElementDefinition:
	if node == null:
		return null
	var abilities := node.get_node_or_null("AbilityController") as AbilityController
	return abilities.get_element() if abilities != null else null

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
