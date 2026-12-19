class_name UltimateDefinition
extends AbilityDefinition
## An element's ultimate: unlocked by a full meter (see AbilityController.ULTIMATE_*).
## Every ultimate has a visible tell and a real answer (D44): see each Style below.

## The integer values are stored in the ultimate .tres files, so new styles go at the end.
enum Style {
	## Fire: a ring of flame rises around the bender (escape before it closes, or pay to cross it).
	## Inside, Fire's cooldowns run faster; the ring shrinks and erupts on whoever is still in it.
	CRUCIBLE,
	## Water: the arena floods ankle-deep. Enemies wade (slowed, Wet, sunk to the shins), Water
	## surfs; after a countdown the flood freezes everyone still standing in it.
	## Answer: be airborne or on high ground when it freezes.
	HIGH_TIDE,
	## Earth: the ground splits toward the aim and rock spires erupt one after another; they stand
	## a while as solid walls to splat enemies into.
	FAULT_LINE,
	## Air: Typhoon. The vortex forms from the edges in (dash out), then holds enemies aloft; they
	## can still act, and one hit on Air breaks them free. Air flies inside and aims the slam.
	STORM,
	## Lightning: a dodgeable bolt marks the enemy as a lightning rod; a storm charge grows over
	## them and strikes when it runs out. Answer: hit Lightning to send it back, or get under cover.
	LIGHTNING_ROD,
	## Shadow: Masquerade. Shadow splits into identical copies that move with him; only the real
	## one casts a ground shadow. Hitting a copy pops it, hitting him ends it; else an Eclipse
	## cashes in the enemy's Dread.
	MASQUERADE,
}

@export_group("Ultimate")
## Wind-up before the ultimate goes off: the caster is rooted and everyone sees a warning
## marker, so the opponent has time to react. Knockdowns and freezes cancel it (half refund).
@export_range(0.0, 2.0, 0.05) var cast_seconds: float = 0.8
@export var style: Style = Style.CRUCIBLE
@export var ult_range: float = 20.0
## Ring / flood / typhoon radius, spire hit radius (Fault Line), strike radius (Lightning Rod).
@export var ult_radius: float = 6.0
## The ultimate's main hit: Crucible's closing eruption, High Tide's freeze, Fault Line's spires,
## Typhoon's slam base, Lightning Rod's strike, the Eclipse with enough Dread.
@export var ult_damage: float = 50.0
@export var ult_color: Color = Color(1.0, 0.5, 0.15)
## Warning before it bites: Crucible's ring rising, High Tide's freeze countdown, Typhoon forming.
@export_range(0.0, 3.0, 0.05) var ult_windup: float = 1.0
## How long the effect lasts (ring, flood, storm, spires standing, rod charge, copies).
@export_range(0.2, 10.0, 0.1) var ult_duration: float = 2.0
## Secondary damage: crossing Crucible's flames, Lightning Rod's marking bolt.
@export var ult_minor_damage: float = 0.0
## Crucible: how small the ring gets before it erupts.
@export var ult_end_radius: float = 2.5
## Crucible: the caster's cooldown rate inside the ring. High Tide: the caster's surf speed.
@export var ult_caster_buff: float = 1.5
## Crucible: basic-attack speed multiplier for the caster inside the ring.
@export var ult_attack_speed: float = 1.35
## Masquerade: copies made. Eclipse damage without enough Dread.
@export var copy_count: int = 3
## Held ultimates (Lightning Rod, playtest 2026-12-19): hold the key up to this long to aim and charge
## (its aim line shows to everyone), release to fire. 0 = cast on press as before.
@export var ult_hold_max: float = 0.0
## A held ultimate released at once deals this fraction of its damage; a full charge deals all of it.
@export var ult_min_charge_scale: float = 0.5
## Masquerade: each shade's own health (playtest 2026-12-19: shades take a few hits, with overhead bars).
@export var copy_health: float = 40.0
@export var eclipse_weak_damage: float = 12.0
