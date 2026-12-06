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
