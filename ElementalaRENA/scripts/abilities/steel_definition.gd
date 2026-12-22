class_name SteelDefinition
extends AbilityDefinition
## Tuning shared by Steel's moves (D56, E/R/F rework 2026-12-19, Sword Throw D65): Shrapnel Fan,
## Wrecking Swing, Razor Orbit, Anvil Drop, Tether, Sword Throw and The Forge Wheel. Each executor
## reads the fields it needs.

@export_group("Steel")
@export var steel_color: Color = Color(0.62, 0.8, 1.0)
## Shrapnel Fan: blades thrown in a fan; they plant where they stop.
@export var blade_count: int = 5
@export var fan_degrees: float = 40.0
@export var plant_seconds: float = 6.0
## Sword Throw / Tether: how far the sword flies or a target can be.
@export var reach: float = 22.0

@export_group("Sword Throw")
## The greatsword flies at `sword_speed`, hits within `sword_hit_radius` of its path, then waits
## `sword_stuck_seconds` where it stuck. Pressing again pulls Steel to it at `travel_speed`.
@export var sword_speed: float = 45.0
@export var sword_hit_radius: float = 0.8
@export var sword_damage: float = 8.0
@export var sword_stuck_seconds: float = 3.0
@export var travel_speed: float = 30.0

@export_group("Tether")
## The cable flies at cable_speed; an enemy within latch_radius of where it lands is tied to the
## nearest wall/pillar within anchor_search (else a stake in the ground) for tether_seconds.
@export var cable_speed: float = 45.0
@export var latch_radius: float = 1.6
@export var anchor_search: float = 9.0
@export var tether_seconds: float = 4.0
## The cable is never longer than this: an enemy further from the anchor is dragged in to it.
@export var tether_max_length: float = 5.0
@export var tether_damage: float = 6.0
## Steel passing through the cable at clothesline_speed or faster yanks the enemy into the anchor.
@export var clothesline_speed: float = 10.0
@export var clothesline_damage: float = 10.0
@export var clothesline_force: float = 13.0

@export_group("Wrecking Swing")
## A rolling dash of `wreck_dash_speed` for `wreck_dash_seconds`: anyone within `wreck_radius` while he
## moves at `wreck_min_speed` or faster takes `wreck_damage` and is knocked along his path.
@export var wreck_radius: float = 1.7
@export var wreck_min_speed: float = 9.0
@export var wreck_damage: float = 8.0
@export var wreck_force: float = 12.0
@export var wreck_dash_speed: float = 18.0
@export var wreck_dash_seconds: float = 0.35

@export_group("Razor Orbit")
## `orbit_blades` blades circle Steel at `orbit_radius` for `orbit_seconds`, cutting anyone they
## touch (`orbit_damage`, each enemy at most every `orbit_hit_interval`). Each blade stops one enemy
## projectile. His planted blades within `orbit_join_radius` join (up to `orbit_max_blades`).
## Pressing again launches the remaining blades at the aim (piercing, `orbit_launch_damage` each).
@export var orbit_blades: int = 4
@export var orbit_max_blades: int = 8
@export var orbit_seconds: float = 4.0
@export var orbit_radius: float = 1.8
@export var orbit_damage: float = 5.0
@export var orbit_hit_interval: float = 0.5
@export var orbit_join_radius: float = 6.0
@export var orbit_launch_damage: float = 6.0

@export_group("Anvil Drop")
## A marker warns for `anvil_warn_seconds`, then a steel anvil slams down at the aimed spot (within
## `anvil_range`): `anvil_damage` in `anvil_radius` (knockdown). It stays `anvil_seconds` as cover
## and a Tether anchor. Cast in the air, Steel rides it down and it lands beside him.
@export var anvil_range: float = 18.0
@export var anvil_warn_seconds: float = 0.6
@export var anvil_damage: float = 18.0
@export var anvil_radius: float = 2.5
@export var anvil_seconds: float = 5.0
@export var dive_speed: float = 32.0

@export_group("Forge Wheel")
## The Forge Wheel (ultimate, to be replaced by Hammer Throw): blades ring the target, form (the
## tell), then close in. Touching a blade costs `wheel_cross_damage` and throws you out; inside the
## final ring at the end costs `wheel_crush_damage`. Any hit from an enemy knocks a blade out.
@export var wheel_range: float = 30.0
@export var wheel_radius: float = 7.0
@export var wheel_final_radius: float = 1.6
@export var wheel_form_seconds: float = 0.8
@export var wheel_close_seconds: float = 4.0
@export var wheel_cross_damage: float = 30.0
@export var wheel_crush_damage: float = 80.0
