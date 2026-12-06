class_name AbilityExecutor
extends Node
## Runtime behavior for one activation. Override lifecycle methods in abilities.

signal completed

var user: Node3D
var definition: AbilityDefinition
var _is_complete: bool = false

func setup(ability_user: Node3D, ability_definition: AbilityDefinition) -> void:
	user = ability_user
	definition = ability_definition

func activate(_aim: AimContext) -> bool:
	return false

func release(_aim: AimContext) -> void:
	pass

func cancel() -> void:
	finish()

## Adds heat to the caster's AbilityController (for channelled heat costs).
func add_heat(amount: float) -> void:
	var controller := user.get_node_or_null("AbilityController") as AbilityController if user != null else null
	if controller != null:
		controller.add_heat(amount)

func finish() -> void:
	if _is_complete:
		return
	_is_complete = true
	queue_free()
	completed.emit()
