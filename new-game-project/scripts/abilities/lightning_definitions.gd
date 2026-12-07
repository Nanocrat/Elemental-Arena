class_name LightningDefinition
extends AbilityDefinition
## Tuning shared by Lightning's custom moves (Rail Shot, Chain Lightning, Blink, Overcharge).
## Each executor reads the fields it needs; the rest are ignored.

@export_group("Lightning")
@export var bolt_color: Color = Color(0.7, 0.62, 1.0)
## Rail Shot: hold to charge, release to fire a piercing beam.
@export var charge_seconds: float = 0.9
@export var max_hold_seconds: float = 1.8
@export var beam_range: float = 32.0
@export var min_damage: float = 12.0
@export var max_damage: float = 30.0
@export var min_knockback: float = 4.0
@export var max_knockback: float = 12.0
## Chain Lightning: first target within range/cone, then jumps.
@export var bolt_range: float = 16.0
@export var jumps: int = 2
@export var jump_range: float = 7.0
@export var jump_damage_scale: float = 0.6
@export var first_damage: float = 16.0
## Blink: teleport distance and the afterimage's zap.
@export var blink_distance: float = 8.0
@export var afterimage_delay: float = 0.35
@export var afterimage_radius: float = 2.5
@export var afterimage_damage: float = 10.0
## Overcharge: a self-buff.
@export var buff_seconds: float = 4.0
@export var buff_move_speed: float = 1.3
@export var buff_cooldown_rate: float = 1.6
@export var buff_damage_taken: float = 1.15
## Ball Lightning: a drifting orb that zaps nearby enemies; recast (press again) to detonate.
@export var orb_speed: float = 7.0
@export var orb_lifetime: float = 3.5
@export var zap_radius: float = 3.2
@export var zap_interval: float = 0.45
@export var zap_damage: float = 5.0
@export var burst_radius: float = 4.2
@export var burst_damage: float = 18.0
## Counter Surge: a short guard; get hit in it and you blink behind the attacker and zap them.
@export var counter_window: float = 0.6
@export var counter_damage: float = 16.0
