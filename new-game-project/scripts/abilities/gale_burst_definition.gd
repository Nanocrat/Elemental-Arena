class_name GaleBurstDefinition
extends AbilityDefinition
## Cone shockwave: blasts enemies away, reflects enemy projectiles, recoils the caster in the air.

@export_group("Gale Burst")
@export var cone_range: float = 8.0
@export_range(5.0, 90.0, 1.0) var cone_half_angle_degrees: float = 45.0
@export var burst_damage: float = 12.0
## Reflected projectiles get this speed and damage multiplier.
@export var reflect_multiplier: float = 1.3
## Recoil velocity applied to the caster when cast in the air (ground cast slides back less).
@export var air_recoil: float = 11.0
@export var air_recoil_up: float = 5.0
@export var ground_recoil: float = 4.0
@export var gale_color: Color = Color(0.85, 0.97, 1.0)
## Aimed steeply down from the air: drives the target into the ground and knocks them down.
@export var spike_force: float = 20.0
@export var spike_knockdown_seconds: float = 0.9
