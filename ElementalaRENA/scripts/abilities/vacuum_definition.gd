class_name VacuumDefinition
extends AbilityDefinition
## Air's Vacuum: a pocket of low pressure at the aimed spot that drags enemies and
## projectiles in, then pops and throws everyone caught upward (base knockback fields).

@export_group("Vacuum")
@export var radius: float = 4.5
@export var duration: float = 1.6
@export var pull_speed: float = 8.0
@export var pop_damage: float = 14.0
@export var vacuum_color: Color = Color(0.78, 0.9, 1.0)
