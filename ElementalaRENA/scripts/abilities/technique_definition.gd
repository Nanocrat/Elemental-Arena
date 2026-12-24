class_name TechniqueDefinition
extends SignatureDefinition
## A move written as a timeline (D90). Every light attack, ability and ultimate of the second kit is one of these:
## `beats` say what happens when, TechniqueExecutor plays them. A move may be held (`hold_max`, then `release_beats`),
## pressed again while it is out (`again`), or change when it starts in the air (`air_beats`).
##
## A beat is {t: seconds, do: what, ...}. Places: `from` "me" (default), "spot" (where the player aims, on the ground),
## "target", "mark" (the last thing it struck) or "shot" (its last shot), then `f` metres ahead, `x` to the right, `u` up.
## `rep` repeats a beat every `gap` seconds, adding `f_step`, `x_step`, `s_step`, `r_step`, `yaw_step` each time.
##   hit    dmg, r, reach (0 = all round), kb, ku, stun, kd, freeze, pull, strain, link, slow, root, wet, feel
##   shot   dmg, speed, life, r, recipe or prop, size, count, spread, yaw, up, home, pierce, back, stay, fall, burst, burst_dmg
##   zone   r, secs, every, dmg, recipe, size, slow, pull, root, wet, heal, grow, follow, end_dmg, end_r, end_ku, end_freeze
##   dash   dist, secs, dir (aim, move, back, target, up), rise, touch (a hit on contact)
##   lunge  dist, until, stop
##   leap   up, ahead / hover secs: stays up where it is / drop: speed (straight down; the clock waits for the floor)
##   blink  to (behind, spot, aim, move, mark, shot), dist
##   prop   mesh, size, from_u, to_u, secs, hold, tilt
##   fx id, s, dir, socket / ring r / warn r, secs / sound id, db / shake s / clip id, speed
##   beam dmg, len: a straight bolt from the hand, through fighters, stopped by walls
##   wear mesh, size, f, x, u, secs: a prop carried on the body / clear: props of this move vanish / decoy secs: his own shape stays behind
##   vent: Fire's Heat leaves at once and adds up to half again / grow by, secs: Steel's blade gets longer
##   armor secs / hide secs / fade secs / shell secs, cut / mirror secs / buff secs, speed, rate, dealt / heal hp / recall / burst

@export_group("Technique")
@export var beats: Array[Dictionary] = []
## Seconds until the fighter has the whole body back.
@export var duration: float = 0.6
## Started in the air, it plays these instead (empty: the same move).
@export var air_beats: Array[Dictionary] = []
@export var air_animation: StringName = &""
## The version of this move thrown from the air, when it is a whole move of its own (ultimates, D93). Its ability_id is this
## move's with `_air` behind it, and it must be in the element's abilities too.
@export var aerial: AbilityDefinition
## The last blow of an air string: a launched enemy is driven into the ground.
@export var spikes: bool = false
## How far off `spot` may be, and how wide off the aim an enemy still counts as the target.
@export var spot_range: float = 14.0
@export var pick_cone: float = 35.0
## The share of normal speed the fighter keeps while the move plays.
@export_range(0.0, 1.0, 0.05) var steady: float = 0.15
## A stagger doesn't break it off.
@export var unbreakable: bool = false
## Lightning's Charge goes into it (up to twice the damage); a full Umbra fades Shadow out.
@export var uses_gauge: bool = false
## Steel swings the greatsword in it, though it spends Temper instead of building it (unlike `sword_move`).
@export var wields: bool = false
@export var trail_bones: PackedStringArray = PackedStringArray()
@export var trail_width: float = 0.35

@export_group("Held")
## Longest hold (0 = not a held move) and what letting go plays. `beats` play while it is held.
@export var hold_max: float = 0.0
@export var release_beats: Array[Dictionary] = []
@export var release_animation: StringName = &""
@export var release_duration: float = 0.5
@export_range(0.0, 1.0, 0.05) var hold_speed: float = 0.45
## A tap is worth this much of a full hold.
@export_range(0.0, 1.0, 0.05) var min_power: float = 0.45

@export_group("Pressed again")
@export var again: Array[Dictionary] = []
@export var again_duration: float = 0.5
@export var again_from: float = 0.25
@export var again_until: float = 3.0
## Only while one of its shots is still out, or only after it struck someone.
@export var again_needs_shot: bool = false
@export var again_needs_mark: bool = false

## Seconds from the press to the first blow (0 when it has none).
func first_blow() -> float:
	var soonest := INF
	for beat in beats:
		if beat.do == "hit":
			soonest = minf(soonest, float(beat.t))
	return soonest if soonest < INF else 0.0
