class_name ShadowDefinition
extends AbilityDefinition
## Tuning shared by Shadow's moves (Dusk Blades, Shadow Pool, Grasping Dark, Dread Mark,
## Shadow Double, Hungering Dark). Each executor reads the fields it needs; the rest are ignored.

@export_group("Shadow")
@export var shadow_color: Color = Color(0.5, 0.2, 0.9)
## Shadow Meld: sink into the ground (immune, faster, can't act) for a time set by Umbra, then
## rise with an uppercut that launches whoever is close and leaves a small slowing pool.
@export var meld_min_seconds: float = 0.8
@export var meld_max_seconds: float = 3.0
@export var meld_speed: float = 1.5
@export var uppercut_radius: float = 2.2
@export var uppercut_damage: float = 16.0
@export var exit_pool_radius: float = 2.0
@export var exit_pool_seconds: float = 2.5
## Hungering Dark's orb: how fast it drifts and how long before it bursts on its own.
@export var orb_speed: float = 7.0
@export var orb_seconds: float = 2.5
@export var orb_burst_radius: float = 1.6
## Dusk Blades: crescents fired in a fan (Hungering Dark spits its bolts the same way).
@export var blade_count: int = 3
@export var fan_degrees: float = 24.0
## Shadow Pool: a dark zone; enemies inside are slowed, the bender inside is tougher.
@export var zone_radius: float = 3.5
@export var zone_seconds: float = 6.0
@export_range(0.0, 1.0, 0.05) var enemy_slow: float = 0.75
@export var self_damage_taken: float = 0.85
## Grasping Dark: tendrils erupt after a warning, hurting and rooting whoever is caught.
@export var delay_seconds: float = 0.6
@export var strike_radius: float = 2.2
@export var strike_damage: float = 14.0
@export var root_seconds: float = 1.0
## Dread Mark: marks the enemy in front; it bursts later for damage per Dread stack.
@export var mark_range: float = 22.0
@export var mark_seconds: float = 3.0
@export var damage_per_stack: float = 6.0
@export var base_damage: float = 4.0
## Shadow Double: a shadow that copies his attacks; recast to swap into it (it bursts into mist).
@export var double_seconds: float = 6.0
@export var mirror_damage_scale: float = 0.5
## An enemy this close (after the double has armed) sets it off.
@export var trigger_radius: float = 1.3
@export var arm_seconds: float = 0.5
@export var mist_radius: float = 4.0
@export var mist_seconds: float = 3.0
@export var blind_seconds: float = 2.0
## Hungering Dark: hold to open maws that swallow enemy projectiles; release fires orbs that
## burst for spit_damage and send every swallowed projectile back (up to max_spit per maw).
@export var hold_seconds: float = 1.5
@export var maw_radius: float = 2.4
@export var spit_damage: float = 12.0
@export var max_spit: int = 6
