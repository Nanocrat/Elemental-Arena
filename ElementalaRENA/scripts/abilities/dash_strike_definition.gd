class_name DashStrikeDefinition
extends AbilityDefinition
## A self-propelled dash that damages enemies it passes through, with optional trail hazards and end burst.

enum DirectionSource { AIM, MOVE_OR_AIM }
enum TrailStyle { FIRE, WATER, AIR }

@export_group("Dash")
@export var direction_source: DirectionSource = DirectionSource.AIM
@export_range(1.0, 60.0, 0.5) var dash_speed: float = 18.0
@export_range(0.05, 3.0, 0.01) var dash_duration: float = 0.3
## Steer the dash with movement input while it lasts (surfing).
@export var steerable: bool = false
@export_range(0.5, 20.0, 0.5) var steer_rate: float = 5.0
## &"roll" plays the roll animation, &"run" keeps running locomotion.
@export var dash_style: StringName = &"run"
@export var upward_boost: float = 0.0
@export var refunds_air_jump: bool = false
@export var strike_radius: float = 1.2
@export var strike_damage: float = 14.0
@export var trail_style: TrailStyle = TrailStyle.FIRE
@export var trail_color: Color = Color(1.0, 0.45, 0.1)

@export_group("Trail Hazard")
## Damage per tick of hazards dropped along the path (0 = none).
@export var hazard_tick_damage: float = 0.0
@export var hazard_spacing: float = 1.4
@export var hazard_radius: float = 1.0
@export var hazard_duration: float = 2.0
@export var hazard_tick_interval: float = 0.3

## Fire's hot route: cast at or above this Heat fraction, the dash drops hot_hazard_tick_damage
## patches instead (a burning trail). 0 damage = no hot route.
@export_range(0.0, 1.0, 0.05) var hot_heat_fraction: float = 0.7
@export var hot_hazard_tick_damage: float = 0.0

@export_group("End Burst")
## Radius of an area hit when the dash ends (0 = none).
@export var end_burst_radius: float = 0.0
@export var end_burst_damage: float = 0.0
@export var end_burst_knockback: float = 10.0
@export var end_burst_knockup: float = 5.0
