class_name AreaBurstDefinition
extends AbilityDefinition
## A delayed area hit around the caster or an aimed ground point, optionally after a leap.

enum CenterMode { SELF, AIM_GROUND }
enum BurstStyle { FIRE_NOVA, GEYSER, SEISMIC_SLAM, THUNDER }

@export_group("Area Burst")
@export var center_mode: CenterMode = CenterMode.SELF
@export var burst_style: BurstStyle = BurstStyle.FIRE_NOVA
@export var max_range: float = 16.0
@export_range(0.0, 3.0, 0.01) var windup_seconds: float = 0.35
@export var radius: float = 4.0
@export var burst_damage: float = 30.0
@export var burst_color: Color = Color(1.0, 0.4, 0.1)
## Small upward hop when cast (0 = none).
@export var self_hop: float = 0.0
## Leap before bursting on landing (leap_up 0 = no leap).
@export var leap_forward: float = 0.0
@export var leap_up: float = 0.0
@export var slam_speed: float = 26.0
## Leaps only: hang at the top this long, then dive at the aimed point instead of straight down.
@export var hover_seconds: float = 0.0
@export var dive_to_target: bool = false
