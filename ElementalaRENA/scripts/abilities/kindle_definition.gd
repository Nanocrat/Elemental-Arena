class_name KindleDefinition
extends AbilityDefinition
## Fire's Kindle (C, playtest 2026-12-19, replaces Meteor): heat up for `warmup_seconds`, then for
## `buff_seconds` his attacks and abilities cost no heat and deal `damage_bonus` times damage.

@export_group("Kindle")
@export var warmup_seconds: float = 2.0
@export var buff_seconds: float = 6.0
@export var damage_bonus: float = 1.25
@export var kindle_color: Color = Color(1.0, 0.5, 0.15)
