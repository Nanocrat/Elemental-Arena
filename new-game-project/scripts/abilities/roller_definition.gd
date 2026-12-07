class_name RollerDefinition
extends AbilityDefinition
## A boulder that rolls along the ground and flattens anyone in its path.

@export_group("Roller")
@export var roll_speed: float = 13.0
@export var roll_duration: float = 2.4
@export var boulder_radius: float = 0.95
@export var roll_damage: float = 26.0
@export var stone_color: Color = Color(0.45, 0.38, 0.3)
