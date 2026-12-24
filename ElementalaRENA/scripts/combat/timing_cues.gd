class_name TimingCues
extends Node
## Tells the local player by ear when to press (D94): a ting before a blow that can be parried, two low knocks before one that
## can only be dodged, two rising notes for an opening, a pluck when the next ability may follow. Only this player hears
## them. Duelist adds it to the player's own fighter; Paper Sun's ring ticks for itself (PaperSunExecutor).

## The warning comes this long before the blow lands: time to hear it and press, inside both windows of Duelist.
const LEAD: float = 0.38
## With less than this left there is no time to do anything about it.
const TOO_LATE: float = 0.09
## Two warnings are never closer than this, so a flurry doesn't rattle.
const APART: float = 0.24
const SAME_BLOW: float = 0.12

## A lesson that gives its own warning before the wind-up starts.
var muted: bool = false
## The last warning given and when (tests).
var last_cue: StringName = &""
var given: int = 0

var _duel: Duelist
var _clock: float = 0.0
var _last: float = -1.0
## Blow or shot -> when it was due the last time it was announced.
var _announced: Dictionary = {}
var _was_open: bool = false
var _was_tied: bool = false

static func of(fighter: Node) -> TimingCues:
	var duel := Duelist.of(fighter)
	return duel.get_node_or_null(^"TimingCues") as TimingCues if duel != null else null

static func sound(cue: StringName, volume_db: float = 0.0) -> void:
	if MatchSettings.timing_sounds:
		Sound.play(cue, null, volume_db, 0.0)

func _init() -> void:
	name = "TimingCues"

func _ready() -> void:
	_duel = get_parent() as Duelist

func _physics_process(delta: float) -> void:
	if _duel == null or _duel.fighter == null or _duel.abilities == null:
		return
	_clock += delta
	_openings()
	_link()
	var body := _duel.fighter
	if muted or body.is_staggered() or body.is_knocked_down() or body.is_launched() or not _duel.abilities.enabled:
		return
	_blows(body)
	_shots(body)

func _blows(body: CharacterMovement) -> void:
	for node in get_tree().get_nodes_in_group(&"fighters"):
		var rival := node as CharacterMovement
		if rival == null or rival == body or not DamageService.can_damage(rival, HealthComponent.find_on(body)):
			continue
		var kit := rival.get_node_or_null(^"AbilityController") as AbilityController
		if kit == null or rival.is_staggered() or rival.is_stilled():
			continue
		var gap := rival.global_position.distance_to(body.global_position)
		for blow: Array in kit.coming_blows(LEAD, gap):
			_warn(blow[0], blow[1], (blow[2] as AbilityDefinition).catchable and not blow[2] is UltimateDefinition)

func _shots(body: CharacterMovement) -> void:
	var here := body.global_position + Vector3.UP
	for node in get_tree().get_nodes_in_group(ElementalProjectile.GROUP):
		var shot := node as ElementalProjectile
		if shot == null or shot.velocity.length_squared() < 1.0:
			continue
		var from := DamageService.find_movement(shot.get_owner_node())
		if from == null or from == body or not DamageService.can_damage(from, HealthComponent.find_on(body)):
			continue
		var offset := here - shot.global_position
		var arrives := offset.dot(shot.velocity) / shot.velocity.length_squared()
		if arrives > 0.0 and arrives <= LEAD and (offset - shot.velocity * arrives).length() < 1.2:
			_warn(shot.get_instance_id(), arrives, shot.is_catchable())

func _warn(id: int, left: float, can_parry: bool) -> void:
	var due := _clock + left
	if left < TOO_LATE or absf(due - float(_announced.get(id, -9.0))) < SAME_BLOW:
		return
	if _announced.size() > 40:
		_announced.clear()
	_announced[id] = due
	if _clock - _last < APART:
		return
	_last = _clock
	give(&"cue_parry" if can_parry else &"cue_dodge")

func give(cue: StringName, volume_db: float = 0.0) -> void:
	last_cue = cue
	given += 1
	TimingCues.sound(cue, volume_db)

func _openings() -> void:
	var open := _duel.can_answer() or _duel.can_chase() or _duel.find_finishable() != null
	if open and not _was_open:
		give(&"cue_open")
	_was_open = open

## The ability landed and lets go: the next one flows out of it if pressed now.
func _link() -> void:
	var tied := _duel.abilities.is_committed()
	if _was_tied and not tied and _duel.abilities.has_connected():
		give(&"cue_link")
	_was_tied = tied
