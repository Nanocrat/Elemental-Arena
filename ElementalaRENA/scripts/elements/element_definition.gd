class_name ElementDefinition
extends Resource
## Data describing one independent elemental kit.

@export var element_id: StringName
@export var display_name: String = ""
@export var abilities: Array[AbilityDefinition] = []

@export_group("Menu")
## Three-beat motto under the name on element select ("Burn. Break. Overwhelm.").
@export var motto: String = ""
## One or two sentences on how the element plays, for the select screen.
@export_multiline var menu_description: String = ""
## Rough 1-10 ratings for the select screen's stat bars (presentation only, no gameplay effect).
@export_range(1, 10, 1) var stat_offense: int = 5
@export_range(1, 10, 1) var stat_defense: int = 5
@export_range(1, 10, 1) var stat_range: int = 5
@export_range(1, 10, 1) var stat_mobility: int = 5

@export_group("Movement Traits")
## Extra jumps available in the air (Air benders get one).
@export_range(0, 3, 1) var air_jumps: int = 0
## Height of the air jump relative to a normal one (Fire's flame boost is a bit lower).
@export_range(0.3, 1.5, 0.05) var air_jump_scale: float = 1.0
## Dodges you can chain before waiting on the cooldown (Lightning gets two).
@export_range(1, 3, 1) var dodge_charges: int = 1
## Seconds for a dodge to come back (0 = the fighter's default `dash_cooldown`). Shadow: 5.
@export var dodge_cooldown: float = 0.0
## Hold jump while falling to hover.
@export var can_levitate: bool = false
## Hold sprint on the ground to ice skate (fast, carving, momentum-based).
@export var can_ice_skate: bool = false

## Passive name/description shown in menus and the HUD.
@export var passive_name: String = ""
@export_multiline var passive_description: String = ""
## Gravity multiplier while airborne (Air's Featherweight < 1).
@export_range(0.2, 2.0, 0.05) var gravity_scale: float = 1.0
## Air-control multiplier.
@export_range(0.5, 4.0, 0.05) var air_control: float = 1.0
## Extra seconds of levitation energy.
@export var levitate_seconds: float = 2.5
## Incoming damage multiplier (Earth's Stone Skin < 1).
@export_range(0.1, 2.0, 0.05) var damage_taken: float = 1.0
## Fraction of knockback ignored (0 = none, 1 = immovable).
@export_range(0.0, 1.0, 0.05) var knockback_resistance: float = 0.0
## Water's Ice Rail: while skating, Jump climbs and Dodge dives on a self-made ice track.
@export var can_ice_rail: bool = false
@export var ice_rail_seconds: float = 4.0

@export_group("Burn")
## Hits from this element set enemies alight for this long (0 = no burn).
@export var burn_seconds: float = 0.0
@export var burn_tick_damage: float = 2.0
@export var burn_tick_interval: float = 0.25

@export_group("Static")
## Lightning's passive: each hit adds this many Static stacks to the target (0 = none).
@export var static_per_hit: int = 0
## Stacks needed to discharge: a short stun plus bonus damage.
@export var static_threshold: int = 5
@export var static_stun_seconds: float = 0.7
@export var static_discharge_damage: float = 14.0

@export_group("Dread")
## Shadow's passive: each hit adds this many Dread stacks to the target (0 = none).
@export var dread_per_hit: int = 0
## Reaching this many stacks Night-blinds the target (blind + cooldowns paused). Stacks stay
## (up to dread_max) for Dread Mark and Nightfall to cash in.
@export var dread_threshold: int = 4
@export var dread_max: int = 6
@export var night_blind_seconds: float = 1.5
## Shadow's Fade: after a dodge the fighter turns half-invisible this long; homing moves lose him.
@export var fade_seconds: float = 0.0
## Shadow's Umbra gauge (0-100): this much per point of damage he deals; Shadow Meld spends it.
## 0 = the element has no Umbra.
@export var umbra_per_damage: float = 0.0

@export_group("Heat")
## Casting builds heat; heat speeds up cooldowns; maxing it out overheats.
@export var uses_heat: bool = false
@export var heat_max: float = 100.0
@export var heat_decay_per_second: float = 14.0
@export var heat_decay_delay: float = 0.8
## At full heat cooldowns run (1 + bonus) times faster.
@export var heat_cooldown_bonus: float = 1.5
@export var overheat_seconds: float = 3.0
@export var overheat_self_damage: float = 15.0
## Overheating stuns the bender this long (they can't move or act).
@export var overheat_stun_seconds: float = 0.6
@export var overheat_blast_radius: float = 4.0
@export var overheat_blast_damage: float = 14.0

@export_group("Auto Energy")
## Left-click resource (Earth Grit, Air Breath, Lightning Charge). Each basic attack costs
## auto_energy_cost; running dry locks autos out until it refills to auto_energy_recover.
## 0 cost = no energy (Fire uses Heat, Water its Ice gauge).
@export var auto_energy_name: String = ""
@export var auto_energy_cost: float = 0.0
@export var auto_energy_max: float = 100.0
@export var auto_energy_regen: float = 25.0
## Regen while airborne (Air's Breath refills fast in the air; Earth's Grit not at all).
@export var auto_energy_regen_airborne: float = 25.0
## Regen while moving at speed (Lightning's Charge builds as you run).
@export var auto_energy_regen_moving: float = 25.0
@export_range(0.0, 1.0, 0.05) var auto_energy_recover: float = 0.6
