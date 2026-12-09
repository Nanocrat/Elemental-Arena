class_name HealthComponent
extends Node
## Shared health/damage endpoint for actors and future damageable structures.

signal health_changed(current: float, maximum: float)
signal damaged(amount: float, source: Node)
signal depleted

## 0 means "no team": damageable by everyone. Fighters on the same non-zero team
## cannot damage each other (see DamageService).
@export var team_id: int = 0

var current_health: float = 100.0

@export var maximum_health: float = 100.0:
	set(value):
		if not is_finite(value) or value < 1.0:
			push_warning("HealthComponent.maximum_health must be finite and at least 1.0; clamping to 1.0.")
			maximum_health = 1.0
		else:
			maximum_health = value
		current_health = minf(current_health, maximum_health)

func _init() -> void:
	current_health = maximum_health

func _ready() -> void:
	# Exported maximum_health is applied after _init, so start full here.
	current_health = maximum_health

func is_alive() -> bool:
	return current_health > 0.0

func apply_damage(amount: float, source: Node = null) -> void:
	if amount <= 0.0 or current_health <= 0.0 or is_damage_blocked():
		return
	current_health = maxf(current_health - amount, 0.0)
	damaged.emit(amount, source)
	health_changed.emit(current_health, maximum_health)
	if is_zero_approx(current_health):
		depleted.emit()

func heal(amount: float) -> void:
	if amount <= 0.0 or current_health <= 0.0 or is_damage_blocked():
		return
	current_health = minf(current_health + amount, maximum_health)
	health_changed.emit(current_health, maximum_health)

func reset_to_full() -> void:
	if is_equal_approx(current_health, maximum_health):
		return
	current_health = maximum_health
	health_changed.emit(current_health, maximum_health)

## Training mode's dev panel: set health directly (no damage/knockout signals).
func set_health(value: float) -> void:
	current_health = clampf(value, 1.0, maximum_health)
	health_changed.emit(current_health, maximum_health)

## Online: health arriving from the host. Emits the same signals a local hit would.
func set_networked_health(value: float) -> void:
	value = clampf(value, 0.0, maximum_health)
	if is_equal_approx(value, current_health):
		return
	var dropped := current_health - value
	current_health = value
	if dropped > 0.0:
		damaged.emit(dropped, null)
	health_changed.emit(current_health, maximum_health)
	if dropped > 0.0 and is_zero_approx(current_health):
		depleted.emit()

## True on online clients: only the host resolves damage and healing, then sends health out.
static func is_damage_blocked() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	var network := tree.root.get_node_or_null(^"Network") if tree != null else null
	return network != null and bool(network.call("blocks_local_damage"))

static func find_on(node: Node) -> HealthComponent:
	## Returns the HealthComponent on this node or the nearest ancestor that owns one.
	var current := node
	while current != null:
		var health := current as HealthComponent
		if health == null:
			health = current.get_node_or_null("HealthComponent") as HealthComponent
		if health != null:
			return health
		current = current.get_parent()
	return null
