class_name ChargeShotDefinition
extends AbilityDefinition
## Hold to charge, release to fire (Fire's Blazing Orb). Everything scales from a tap
## (min_*) to a full charge (max_*). Uses projectile_scene / impact_color from the base.

@export_group("Charge Shot")
@export var charge_seconds: float = 1.1
## Fires on its own if held this long.
@export var max_hold_seconds: float = 2.2
@export var min_damage: float = 10.0
@export var max_damage: float = 34.0
@export var min_speed: float = 36.0
@export var max_speed: float = 28.0
@export var min_scale: float = 0.7
@export var max_scale: float = 2.2
@export var min_knockback: float = 3.0
@export var max_knockback: float = 12.0
## Full-charge shots explode for this radius (0 below full charge).
@export var full_explosion_radius: float = 3.0
@export var full_explosion_damage: float = 12.0
@export var min_heat: float = 4.0
@export var max_heat: float = 16.0
@export_range(0.1, 1.0, 0.05) var move_speed_multiplier: float = 0.6
@export var orb_color: Color = Color(1.0, 0.5, 0.12)
