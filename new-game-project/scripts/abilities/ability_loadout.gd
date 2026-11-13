class_name AbilityLoadout
extends Resource
## The element and abilities granted to one character instance.

@export var element: ElementDefinition

func get_abilities() -> Array[AbilityDefinition]:
	if element == null:
		return []
	return element.abilities
