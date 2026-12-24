class_name BasicAttackComboDefinition
extends Resource
## Reusable ordered attack actions and timing for one element's basic combo.

@export var attacks: Array[AbilityDefinition] = []
@export var attack_durations: Array[float] = []
@export_range(0.1, 5.0, 0.05) var combo_reset_seconds: float = 0.9
@export_range(0.0, 0.5, 0.01) var input_buffer_seconds: float = 0.16
@export var element_id: StringName = &""
## Optional: a hold-and-release attack the click starts instead while airborne
## (Steel's Sky Cleave). Must also be in the element's abilities.
@export var air_charge_attack: AbilityDefinition
## Openers (D90): the click out of a sprint, just after a dodge, and in the air. All must be in the element's abilities.
@export var rush_attack: AbilityDefinition
@export var dodge_attack: AbilityDefinition
@export var air_attack: AbilityDefinition
## Blows in the air at an enemy who is up there too (D93), in order; the last one drives them down.
@export var air_string: Array[AbilityDefinition] = []

## Every light attack: the string and its openers.
func all_attacks() -> Array[AbilityDefinition]:
	var every := attacks.duplicate()
	for opener: AbilityDefinition in [rush_attack, dodge_attack, air_attack]:
		if opener != null:
			every.append(opener)
	every.append_array(air_string)
	return every

func duration_for(index: int) -> float:
	if index >= 0 and index < attack_durations.size():
		return maxf(attack_durations[index], 0.01)
	return 0.3
