class_name BarrierDefinition
extends AbilityDefinition
## Spinning wind shield around the caster: shoves enemies out and sends projectiles back.

@export_group("Barrier")
@export var barrier_duration: float = 3.0
@export var barrier_radius: float = 2.6
@export var push_force: float = 12.0
@export var push_damage: float = 4.0
@export var tick_interval: float = 0.2
@export var barrier_color: Color = Color(0.85, 0.97, 1.0)
