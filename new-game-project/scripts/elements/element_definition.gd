class_name ElementDefinition
extends Resource
## Data describing one independent elemental kit.

@export var element_id: StringName
@export var display_name: String = ""
@export var abilities: Array[AbilityDefinition] = []

@export_group("Movement Traits")
## Extra jumps available in the air (Air benders get one).
@export_range(0, 3, 1) var air_jumps: int = 0
## Hold jump while falling to hover.
@export var can_levitate: bool = false
