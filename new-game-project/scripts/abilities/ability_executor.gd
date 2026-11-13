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

func finish() -> void:
	if _is_complete:
		return
	_is_complete = true
	queue_free()
	completed.emit()
