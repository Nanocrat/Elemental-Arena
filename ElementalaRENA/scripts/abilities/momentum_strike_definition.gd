class_name MomentumStrikeDefinition
extends AbilityDefinition
## Steel's momentum strike (playtest 2026-12-19): left click while airborne or swinging winds up a
## blow (hold), release lunges and slashes. Damage grows with the charge and with his speed, on top
## of the usual Momentum bonus DamageService applies.

@export_group("Momentum Strike")
@export var base_damage: float = 8.0
## Hold this long for a full charge (x2 damage); it fires on its own at max_hold_seconds.
@export var charge_seconds: float = 0.8
@export var max_hold_seconds: float = 1.5
## Up to this much more damage at momentum_full_speed (on top of DamageService's Momentum).
@export var speed_bonus: float = 1.0
@export var strike_radius: float = 2.4
@export var strike_reach: float = 1.6
@export var lunge_speed: float = 8.0
@export var strike_color: Color = Color(0.62, 0.8, 1.0)
