class_name UltimateDefinition
extends AbilityDefinition
## An element's ultimate: unlocked by a full meter (see AbilityController.ULTIMATE_*).

enum Style {
	## Fire: a small sun falls from the sky on the aim point and sets the ground ablaze.
	SUNFALL,
	## Water: a towering wave rolls forward and carries everyone in its way.
	TIDAL_WAVE,
	## Earth: the ground splits toward the aim and rock spires erupt one after another.
	FAULT_LINE,
	## Air: a huge tornado drags enemies into its eye, then hurls them skyward.
	STORM,
	## Lightning: a thundercloud follows the enemy, calling down strikes with warning circles.
	THUNDERSTORM,
	## Shadow: the arena goes dark; the bender is faster with quicker cooldowns, and at the end
	## an Eclipse bursts on every enemy, much harder on those carrying enough Dread.
	NIGHTFALL,
}

@export_group("Ultimate")
## Wind-up before the ultimate goes off: the caster is rooted and everyone sees a warning
## marker, so the opponent has time to react. Knockdowns and freezes cancel it (half refund).
@export_range(0.0, 2.0, 0.05) var cast_seconds: float = 0.8
@export var style: Style = Style.SUNFALL
@export var ult_range: float = 20.0
## Impact radius (Sunfall, Storm), half-width of the wave, or spire hit radius (Fault Line).
@export var ult_radius: float = 6.0
@export var ult_damage: float = 50.0
@export var ult_color: Color = Color(1.0, 0.5, 0.15)
## Wind-up before the hit lands (Sunfall drop time).
@export_range(0.0, 3.0, 0.05) var ult_windup: float = 1.0
## How long the effect lasts (wave travel, storm lifetime, spires standing).
@export_range(0.2, 10.0, 0.1) var ult_duration: float = 2.0
## Nightfall: the caster's buffs while it lasts, and the Eclipse's damage without enough Dread.
@export var night_move_speed: float = 1.3
@export var night_cooldown_rate: float = 2.0
@export var eclipse_weak_damage: float = 12.0
