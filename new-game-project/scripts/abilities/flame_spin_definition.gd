class_name FlameSpinDefinition
extends AbilityDefinition
## Held fire tornado (Inferno Vortex): spin, sling fireballs at random, build heat fast.
## Uses projectile_scene / projectile_lifetime / projectile_scale / impact_* from the base for the fireballs.

@export_group("Flame Spin")
@export var max_duration: float = 3.0
## A tap still spins at least this long.
@export var min_duration: float = 0.5
@export var heat_per_second: float = 34.0
@export var spin_speed: float = 24.0
@export var shot_interval: float = 0.11
@export var fireball_damage: float = 7.0
@export var fireball_speed: float = 22.0
@export var contact_radius: float = 2.2
@export var contact_damage: float = 3.0
@export var contact_push: float = 6.0
@export_range(0.1, 1.0, 0.05) var move_speed_multiplier: float = 0.6
@export var flame_color: Color = Color(1.0, 0.45, 0.1)
