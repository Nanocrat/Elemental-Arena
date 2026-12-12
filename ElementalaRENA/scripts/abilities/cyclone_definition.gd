class_name CycloneDefinition
extends AbilityDefinition
## Travelling whirlwind that pulls, lifts and finally flings enemies.

@export_group("Cyclone")
@export var travel_speed: float = 7.0
@export var cyclone_duration: float = 3.0
@export var radius: float = 3.2
@export var pull_strength: float = 8.0
@export var lift_speed: float = 2.5
@export var tick_interval: float = 0.25
@export var tick_damage: float = 3.0
@export var final_damage: float = 14.0
## Typhoon (Air's ultimate): the final slam on a caught enemy grows by this much for every hit
## the caster lands on them while the storm holds them (up to final_bonus_cap).
@export var final_per_hit: float = 0.0
@export var final_bonus_cap: float = 0.0
@export var final_knockback: float = 15.0
## Typhoon (D44): seconds it takes to form (no pull yet, so enemies can dash out of it).
@export var form_seconds: float = 0.0
## Typhoon (D44): caught enemies are held aloft but can still act; a hit on the caster frees
## them (and they miss the slam). The caster gets air jumps back inside and aims the slam.
@export var hold_aloft: bool = false
@export var cyclone_color: Color = Color(0.85, 0.97, 1.0)
@export var spawn_distance: float = 2.0
