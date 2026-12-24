class_name ElementDefinition
extends Resource
## Data describing one independent elemental kit.

@export var element_id: StringName
@export var display_name: String = ""
@export var abilities: Array[AbilityDefinition] = []

## This element's heavy, launcher, slam, Final Stroke and returned shot (D88).
@export var duel_moves: DuelMoveset
## How much more Balance it takes to break this fighter (1 = normal).
@export_range(0.5, 2.0, 0.05) var poise: float = 1.0

@export_group("Menu")
## Shows a WORK IN PROGRESS badge on element select (a fighter still being built, e.g. Steel).
@export var work_in_progress: bool = false
## Three-beat motto under the name on element select ("Burn. Break. Overwhelm.").
@export var motto: String = ""
## One or two sentences on how the element plays, for the select screen.
@export_multiline var menu_description: String = ""
## Rough 1-10 ratings for the select screen's stat bars (presentation only, no gameplay effect).
@export_range(1, 10, 1) var stat_offense: int = 5
@export_range(1, 10, 1) var stat_defense: int = 5
@export_range(1, 10, 1) var stat_range: int = 5
@export_range(1, 10, 1) var stat_mobility: int = 5
## Control (D22 budget axis): roots, freezes, launches, zoning. The five stats sum to 30.
@export_range(1, 10, 1) var stat_control: int = 5
## Alternate colours picked on element select (owner 2026-12-19). Colour 0 is the model's own;
## colour n is entry n - 1 here: model material name -> albedo (sRGB). Unlisted materials keep
## their colour. See PlayerAnimationController.set_palette.
@export var alt_palettes: Array[Dictionary] = []

@export_group("Movement Traits")
## Ground jump strength multiplier (Air's low gravity already makes its jumps much higher).
@export_range(0.5, 1.5, 0.01) var jump_scale: float = 1.0
## Extra jumps available in the air (every fighter has one since D29).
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

## The passive that runs in the fight (ElementPassive.KINDS); empty = only the traits below.
@export var passive_id: StringName = &""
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

@export_group("Hit Feel")
## Peak alpha of a white screen flash on this element's hits (reached at 20+ damage; 0 = none).
@export_range(0.0, 0.6, 0.01) var hit_flash: float = 0.0
## Multiplies the shared camera shake on this element's hits.
@export_range(0.5, 2.0, 0.05) var hit_shake_scale: float = 1.0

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
## Seconds after a Fade before a dodge can Fade again (dodges in between are ordinary dodges).
@export var fade_cooldown: float = 0.0

@export_group("Temper")
## Steel's passive (D65): each sword hit (AbilityDefinition.sword_move) fills 1 / temper_hits of the
## gauge. Full, the blade glows and his next other ability (not the ultimate) deals temper_bonus more
## damage and empties it. It fades temper_seconds after the last sword hit.
@export_range(1, 10, 1) var temper_hits: int = 3
@export_range(0.0, 2.0, 0.05) var temper_bonus: float = 0.0
@export var temper_seconds: float = 6.0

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

@export_group("Wet")
## Water (Roster Design Philosophy): every hit leaves the target Wet for wet_seconds. With
## freeze_needs_wet, Water's freezing hits only freeze a Wet target (and dry it); a dry target
## is just chilled (slowed). Her hits on a frozen target Shatter it: shatter_bonus damage and a
## shatter_launch knock-up, and her Ice gauge refills. (0 = the generic shatter: +14 and a
## knockdown, for everyone else.)
@export var wet_seconds: float = 0.0
@export var freeze_needs_wet: bool = false
@export_range(0.0, 1.0, 0.05) var chill_slow: float = 0.55
@export var chill_seconds: float = 1.5
@export var shatter_bonus: float = 0.0
@export var shatter_launch: float = 0.0

@export_group("Juggle")
## Air: hits on a launched (airborne) enemy deal juggle_bonus more damage per second they have
## been in the air (capped at 2 s) and lift them at least juggle_lift, so a good juggle is his burst.
@export var juggle_bonus: float = 0.0
@export var juggle_lift: float = 0.0

@export_group("Signature Gauge")
## One signature gauge per fighter (Roster Design Philosophy, D22): 0-100, filled by the
## fighter's verb, spent on its signature effect, never needed for basic attacks.
## Shadow's Umbra (damage dealt -> Meld time), Earth's Fortitude (damage taken -> armour),
## Lightning's Charge (running -> Rail Shot power).
## TEMPER (Steel): filled by sword hits, see "Temper".
enum GaugeSource { NONE, DAMAGE_DEALT, DAMAGE_TAKEN, MOVING, TEMPER }
@export var gauge_name: String = ""
@export var gauge_source: GaugeSource = GaugeSource.NONE
## Gauge per point of damage (DAMAGE_*) or per second at speed (MOVING).
@export var gauge_rate: float = 0.0
