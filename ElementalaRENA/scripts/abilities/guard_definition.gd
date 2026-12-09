class_name GuardDefinition
extends AbilityDefinition
## Hold to guard the front (Water's Tide Guard, Earth's Boulder Shield): enemy projectiles that
## reach the guard are destroyed, and hits from the front lose most of their damage and push.
## With throw_on_release, letting go hurls the guard as a projectile (projectile_scene etc.).

enum Look { WATER, BOULDER }

@export_group("Guard")
@export var look: Look = Look.WATER
@export var max_hold_seconds: float = 2.5
@export_range(0.0, 1.0, 0.05) var damage_reduction: float = 0.7
@export_range(10.0, 90.0, 1.0) var guard_half_angle_degrees: float = 70.0
@export var guard_radius: float = 2.4
@export_range(0.1, 1.0, 0.05) var move_speed_multiplier: float = 0.5
@export var guard_color: Color = Color(0.3, 0.75, 1.0)
@export_group("Throw")
@export var throw_on_release: bool = false
@export var throw_damage: float = 24.0
@export var throw_speed: float = 24.0
@export var throw_lift: float = 2.5
