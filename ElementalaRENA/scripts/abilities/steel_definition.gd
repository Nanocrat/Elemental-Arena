class_name SteelDefinition
extends AbilityDefinition
## Tuning shared by Steel's moves (D56, swing rework 2026-12-17, E/R/F rework 2026-12-19): Shrapnel
## Fan, Wrecking Swing, Razor Orbit, Anvil Drop, Tether, Grapple and The Forge Wheel. Each executor
## reads the fields it needs.

@export_group("Steel")
@export var steel_color: Color = Color(0.62, 0.8, 1.0)
## Shrapnel Fan: blades thrown in a fan; they plant where they stop (blades stuck in walls are
## also Grapple anchors).
@export var blade_count: int = 5
@export var fan_degrees: float = 40.0
@export var plant_seconds: float = 6.0
## Grapple / Tether: how far a target or anchor can be, and zip speed.
@export var reach: float = 22.0
@export var travel_speed: float = 30.0
@export_group("Grapple")
## Longest time on one rope; a press shorter than tap_seconds zips to the crosshair point instead of swinging.
@export var rope_seconds: float = 5.0
@export var tap_seconds: float = 0.2
## The lasso wind-up: the rope spins this long before the hook flies (tap, swing or enemy hook).
@export var lasso_seconds: float = 0.35
## With no surface in reach, a magnetic spike hangs this far ahead and up and he swings from it.
@export var spike_ahead: float = 8.0
@export var spike_height: float = 9.0
## Hooking an enemy instead of a surface: pulls Steel to them for this much damage.
@export var hook_damage: float = 4.0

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
## On a rope: for the rest of the swing (and `wreck_fling_seconds` after letting go, at most
## `wreck_seconds`) Steel is a spinning steel ball: anyone within `wreck_radius` while he moves at
## `wreck_min_speed` or faster takes `wreck_damage` (Momentum scales it) and is knocked along his path.
## Off the rope: a rolling dash of `wreck_dash_speed` for `wreck_dash_seconds` that hits the same way.
@export var wreck_seconds: float = 3.5
@export var wreck_fling_seconds: float = 0.6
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
## and a Grapple anchor. Cast in the air, Steel rides it down: it lands under him, plus
## `anvil_per_speed` x his speed at the cast.
@export var anvil_range: float = 18.0
@export var anvil_warn_seconds: float = 0.6
@export var anvil_damage: float = 18.0
@export var anvil_radius: float = 2.5
@export var anvil_per_speed: float = 0.4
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
