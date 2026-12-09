class_name FlameStreamDefinition
extends AbilityDefinition
## Held flamethrower: a cone of fire that follows the aim while the key is held.

@export_group("Flame Stream")
@export var max_duration: float = 1.5
@export var stream_range: float = 7.5
@export_range(2.0, 60.0, 1.0) var cone_half_angle_degrees: float = 16.0
@export var tick_interval: float = 0.1
@export var tick_damage: float = 4.0
@export var push_speed: float = 3.0
## Heat added per second while breathing fire.
@export var heat_per_second: float = 30.0
## Movement speed multiplier while channelling.
@export_range(0.1, 1.0, 0.05) var move_speed_multiplier: float = 0.55
@export var flame_color: Color = Color(1.0, 0.45, 0.08)
