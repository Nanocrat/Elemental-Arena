class_name SinkholeDefinition
extends AbilityDefinition
## Earth: turn a patch of ground into quicksand that slows anyone in it, then collapses in an
## eruption of rock that throws them into the air. Knockup/knockdown come from the base fields.
## Water's Frost Field reuses it: freeze_after_seconds > 0 freezes (base freeze_seconds) anyone
## who stays in it that long, and eruption_damage 0 means it just thaws away.

@export_group("Sinkhole")
@export var radius: float = 3.6
@export var windup_seconds: float = 0.3
## How long the quicksand churns before it erupts.
@export var churn_seconds: float = 2.0
@export_range(0.05, 1.0, 0.05) var slow_factor: float = 0.35
@export var tick_damage: float = 2.0
@export var tick_interval: float = 0.4
@export var eruption_damage: float = 22.0
@export var sand_color: Color = Color(0.55, 0.43, 0.27)
@export var stone_color: Color = Color(0.42, 0.34, 0.25)
## Frost Field: seconds a fighter must stay in the field before it freezes them (0 = off).
@export var freeze_after_seconds: float = 0.0
## How fast the surface pattern turns (quicksand churns, frost barely drifts).
@export var swirl_speed: float = 5.0
