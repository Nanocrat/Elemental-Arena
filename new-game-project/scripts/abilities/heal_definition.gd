class_name HealDefinition
extends AbilityDefinition
## Heal over time with a swirling aura.

@export_group("Heal")
@export var heal_total: float = 45.0
@export var heal_duration: float = 3.0
@export var heal_ticks: int = 10
@export var heal_color: Color = Color(0.3, 0.8, 1.0)
