class_name LaunchDefinition
extends AbilityDefinition
## Self-launch (leaps, updrafts) with a takeoff blast; optionally raises a stone pillar underneath.

enum LaunchStyle { FIRE, EARTH, AIR }

@export_group("Launch")
@export var launch_style: LaunchStyle = LaunchStyle.FIRE
@export var launch_forward: float = 10.0
@export var launch_up: float = 10.0
@export var takeoff_radius: float = 2.5
@export var takeoff_damage: float = 10.0
@export var launch_color: Color = Color(1.0, 0.45, 0.1)
@export var trail_seconds: float = 0.8
@export var pillar_height: float = 0.0
## Seconds the pillar stands (0 = the whole match).
@export var pillar_lifetime: float = 8.0
