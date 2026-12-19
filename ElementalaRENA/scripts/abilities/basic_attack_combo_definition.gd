class_name BasicAttackComboDefinition
extends Resource
## Reusable ordered attack actions and timing for one element's basic combo.

@export var attacks: Array[AbilityDefinition] = []
@export var attack_durations: Array[float] = []
@export_range(0.1, 5.0, 0.05) var combo_reset_seconds: float = 0.9
@export_range(0.0, 0.5, 0.01) var input_buffer_seconds: float = 0.16
@export var element_id: StringName = &""
## Optional: a hold-and-release attack the click starts instead while airborne or on a rope
## (Steel's Momentum Strike). Must also be in the element's abilities.
@export var air_charge_attack: AbilityDefinition

func duration_for(index: int) -> float:
	if index >= 0 and index < attack_durations.size():
		return maxf(attack_durations[index], 0.01)
	return 0.3
