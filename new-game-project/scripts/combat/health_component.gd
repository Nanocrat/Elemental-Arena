class_name HealthComponent
extends Node
## Shared health/damage endpoint for actors and future damageable structures.

signal health_changed(current: float, maximum: float)
signal depleted

var current_health: float = 100.0

@export var maximum_health: float = 100.0:
	set(value):
		if not is_finite(value) or value < 1.0:
			push_warning("HealthComponent.maximum_health must be finite and at least 1.0; clamping to 1.0.")
			maximum_health = 1.0
		else:
			maximum_health = value
		current_health = minf(current_health, maximum_health)

func apply_damage(amount: float, _source: Node = null) -> void:
	if amount <= 0.0 or current_health <= 0.0:
		return
	current_health = maxf(current_health - amount, 0.0)
	health_changed.emit(current_health, maximum_health)
	if is_zero_approx(current_health):
		depleted.emit()

func heal(amount: float) -> void:
	if amount <= 0.0 or current_health <= 0.0:
		return
	current_health = minf(current_health + amount, maximum_health)
	health_changed.emit(current_health, maximum_health)

func reset_to_full() -> void:
	if is_equal_approx(current_health, maximum_health):
		return
	current_health = maximum_health
	health_changed.emit(current_health, maximum_health)
