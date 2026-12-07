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
	var was_alive := health.is_alive()
	health.apply_damage(amount, source)
	if was_alive:
		_charge_ultimate(source, amount * AbilityController.ULTIMATE_PER_DAMAGE_DEALT)
		_charge_ultimate(health.get_parent(), amount * AbilityController.ULTIMATE_PER_DAMAGE_TAKEN)
	return true

static func _charge_ultimate(node: Node, amount: float) -> void:
	var fighter := find_movement(node)
	var abilities := fighter.get_node_or_null("AbilityController") as AbilityController if fighter != null else null
	if abilities != null and abilities.get_ability(AbilityController.ULTIMATE_ID) != null:
		abilities.add_ultimate_charge(amount)

## Damage plus knockback, hitstun and hit feedback. push_direction is the horizontal shove.
static func apply_hit(target: Node, amount: float, source: Node, push_direction: Vector3,
		knockback: float = 0.0, knockup: float = 0.0, stun: float = 0.0,
		color: Color = Color.WHITE, feel: float = 1.0) -> bool:
	return resolve_hit(target, amount, source, push_direction, knockback, knockup, stun, color, feel, 0.0, 0.0)

## Same as apply_hit, reading knockback/knockup/stun/feel/knockdown from an ability definition.
## direct_freeze encases the target in ice (only for direct hits, not splash).
static func apply_ability_hit(target: Node, amount: float, source: Node, push_direction: Vector3,
		definition: AbilityDefinition, color: Color = Color.WHITE, feel_scale: float = 1.0, direct_freeze: float = 0.0) -> bool:
	if definition == null:
		return resolve_hit(target, amount, source, push_direction, 0.0, 0.0, 0.0, color, feel_scale, 0.0, direct_freeze)
	var landed := resolve_hit(target, amount, source, push_direction, definition.knockback_force, definition.knockup_force,
		definition.hitstun_seconds, color, definition.hit_feel * feel_scale, definition.knockdown_seconds, direct_freeze)
	if landed and definition.heat_on_hit != 0.0:
		var fighter := find_movement(source)
		var abilities := fighter.get_node_or_null("AbilityController") as AbilityController if fighter != null else null
		if abilities != null:
			if definition.heat_on_hit < 0.0:
				abilities.cool_heat(-definition.heat_on_hit)
			else:
				abilities.add_heat(definition.heat_on_hit)
	return landed

## Frostbind payoff: extra damage the first time a frozen fighter is hit (plus a knockdown).
const SHATTER_BONUS_DAMAGE: float = 14.0
const SHATTER_KNOCKDOWN: float = 1.0

const ROUTE_APPLY: int = 0
const ROUTE_SENT: int = 1
const ROUTE_DROP: int = 2

## Every direct hit goes through here. Online, the attacker's own machine decides whether a
## hit landed (so it feels instant for both players) and the host applies it (see Network.route_hit).
static func resolve_hit(target: Node, amount: float, source: Node, push_direction: Vector3,
		knockback: float, knockup: float, stun: float, color: Color, feel: float,
		knockdown: float, freeze: float) -> bool:
	if target == null:
		return false
	var tree := Engine.get_main_loop() as SceneTree
	var network := tree.root.get_node_or_null(^"Network") if tree != null else null
	# Hitting a frozen fighter shatters the ice: bonus damage and a knockdown, once per freeze.
	# (A hit the host is replaying already includes the bonus; it just breaks the ice there.)
	var replaying := network != null and bool(network.get("applying_remote_hit"))
	var frozen_health := HealthComponent.find_on(target)
	if frozen_health != null and freeze <= 0.0 and can_damage(source, frozen_health):
		var status := frozen_health.get_parent().get_node_or_null("StatusEffects") as StatusEffects
		if status != null and status.frozen_left > 0.0:
			if replaying:
				status.shatter()
			elif status.try_shatter():
				amount += SHATTER_BONUS_DAMAGE
				knockdown = maxf(knockdown, SHATTER_KNOCKDOWN)
				if tree != null:
					Vfx.damage_number((frozen_health.get_parent() as Node3D).global_position + Vector3.UP * 2.3, SHATTER_BONUS_DAMAGE, Color(0.7, 0.95, 1.0))
	if network != null:
		var route := int(network.call("route_hit", target, amount, source, push_direction, knockback, knockup, stun, color, feel, knockdown, freeze))
		if route == ROUTE_SENT:
			return true
		if route == ROUTE_DROP:
			return false
	if not apply_damage(target, amount, source):
		return false
	var body := find_movement(target)
	var target_3d := target as Node3D
	var target_element := _element_of(target)
	var keep := 1.0 - (target_element.knockback_resistance if target_element != null else 0.0)
	knockback *= keep
	knockup *= keep
	stun *= keep
	_apply_burn(target, source)
	if body != null and (knockback > 0.0 or knockup > 0.0):
		push_direction.y = 0.0
		var impulse := push_direction.normalized() * knockback if not push_direction.is_zero_approx() else Vector3.ZERO
		impulse.y = knockup
		body.apply_knockback(impulse, stun)
	if body != null and knockdown > 0.0:
		body.apply_knockdown(knockdown * keep)
	if freeze > 0.0:
		var health := HealthComponent.find_on(target)
		if health != null and health.is_alive():
			StatusEffects.for_target(health.get_parent()).apply_freeze(freeze)
	if target_3d != null:
		var feel_node := tree.root.get_node_or_null(^"GameFeel") if tree != null else null
		if feel_node != null:
			feel_node.call("on_hit", target_3d.global_position, amount, color, feel)
	return true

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
