class_name AbilityExecutor
extends Node
## Runtime behavior for one activation. Override lifecycle methods in abilities.

signal completed

var user: Node3D
var definition: AbilityDefinition
## Steel's Temper: his executors multiply their damage by this (set by AbilityController before activate).
var damage_scale: float = 1.0
var _is_complete: bool = false

func setup(ability_user: Node3D, ability_definition: AbilityDefinition) -> void:
	user = ability_user
	definition = ability_definition

func activate(_aim: AimContext) -> bool:
	return false

func release(_aim: AimContext) -> void:
	pass

## True until the blow lands or the shot leaves the hand: cancelled before that, nothing comes out.
func is_winding_up() -> bool:
	return false

## Seconds until the next blow lands (INF: none coming), and how far it reaches. A dodge just before
## that is a last-moment one (Duelist).
func seconds_to_impact() -> float:
	return INF

func threat_range() -> float:
	return 0.0

## True while the fighter is tied up in this move (D93): no other ability starts until it has landed or run its course.
func commits() -> bool:
	return false

## It landed, and the next move may come straight out of it.
func has_connected() -> bool:
	return false

func has_fumbled() -> bool:
	return false

## The next button came far too early: this move now runs its full course, hit or not.
func fumble() -> void:
	pass

## Seconds that pass for this fighter in a physics step (next to none while someone holds them in Stillness).
func paced(delta: float) -> float:
	var movement := user as CharacterMovement
	return delta * movement.get_pace() if movement != null else delta

## True while the player holds the button to charge it up.
func is_charging() -> bool:
	return false

func cancel() -> void:
	finish()

## Full-body strikes: slows the attacker for the clip (self_slow_*) and carries them forward with
## its footwork (swing_travel), at most `room` metres (how far they may go before reaching the enemy).
func begin_swing(forward: Vector3, room: float = INF) -> void:
	var movement := user as CharacterMovement
	if movement == null or definition.self_slow_seconds <= 0.0:
		return
	movement.begin_swing(definition.self_slow_factor, definition.self_slow_seconds)
	var travel := minf(definition.swing_travel, maxf(room, 0.0))
	if travel > 0.01:
		movement.carry(forward * travel / definition.self_slow_seconds, definition.self_slow_seconds)

## Adds heat to the caster's AbilityController (for channelled heat costs).
func add_heat(amount: float) -> void:
	var controller := user.get_node_or_null("AbilityController") as AbilityController if user != null else null
	if controller != null:
		controller.add_heat(amount)

func finish() -> void:
	if _is_complete:
		return
	_is_complete = true
	set_physics_process(false)   # freed at the end of the frame: a cut blow mustn't land in what's left of it
	queue_free()
	completed.emit()
