class_name WaterWhipDefinition
extends MeleeAttackDefinition
## A whip of water that grows out of the bender's hand(s). Reuses the melee fields:
## attack_range = whip length, hit_radius = how thick the whip hits, melee_damage = damage.

enum Style {
	## Snaps straight out at the aim point and cracks at the tip.
	CRACK,
	## Swings sideways across the front in a wide arc.
	SWEEP,
	## Rises overhead and crashes down on the ground in front with a splash.
	SLAM,
}

@export_group("Water Whip")
@export var style: Style = Style.CRACK
## 1 = right hand, -1 = left hand, 0 = both hands.
@export_range(-1, 1, 1) var hand: int = 1
@export_range(0.0, 0.5, 0.01) var windup_seconds: float = 0.06
@export_range(0.05, 0.6, 0.01) var strike_seconds: float = 0.14
@export_range(0.0, 0.6, 0.01) var hold_seconds: float = 0.04
@export_range(0.05, 0.8, 0.01) var retract_seconds: float = 0.18
## SWEEP: total angle the whip swings through.
@export_range(20.0, 220.0, 5.0) var sweep_degrees: float = 120.0
## SLAM: splash radius where the whip lands.
@export_range(0.5, 5.0, 0.1) var impact_radius: float = 2.0
@export_range(0.02, 0.4, 0.01) var whip_thickness: float = 0.09
