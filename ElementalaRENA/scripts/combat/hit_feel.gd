class_name HitFeel
extends RefCounted
## What makes a landed blow feel like one (D91), on top of HitFx's pictures: the attacker's pose bites into the target and
## springs on, the victim's body is thrown back and holds, the camera punches the way the fist goes, and three layers of
## sound climb through a string. Only poses and the view move: never the game, its time or where anyone stands (D40).

## [least damage, attacker's bite, victim's hold, victim's recoil (m), camera shove, zoom, trauma] by weight.
const WEIGHTS: Array = [
	[0.0, 0.055, 0.07, 0.16, 0.8, 1.6, 0.1],
	[8.0, 0.08, 0.1, 0.24, 1.35, 2.8, 0.18],
	[14.0, 0.115, 0.14, 0.34, 2.1, 4.8, 0.3],
	[26.0, 0.15, 0.18, 0.46, 3.0, 7.0, 0.46]]
const LEAST: float = 2.6
## Blows closer together than this (a stream, a zone) share one.
const EVERY_MSEC: int = 55
## A string goes on while the next blow lands within this long.
const STRING_MSEC: int = 1500

static var _last_msec: Dictionary = {}
static var _strings: Dictionary = {}

## Blows in a row by `fighter`, for the HUD and the climbing pitch.
static func string_of(fighter: Node) -> int:
	var string: Array = _strings.get(fighter.get_instance_id(), [0, 0]) if fighter != null else [0, 0]
	return int(string[0]) if GameClock.now_msec() - int(string[1]) <= STRING_MSEC else 0

static func string_damage(fighter: Node) -> float:
	var string: Array = _strings.get(fighter.get_instance_id(), [0, 0, 0.0]) if fighter != null else [0, 0, 0.0]
	return float(string[2])

## Share of the time left in which the string can still go on.
static func string_left(fighter: Node) -> float:
	var string: Array = _strings.get(fighter.get_instance_id(), [0, 0]) if fighter != null else [0, 0]
	return clampf(1.0 - float(GameClock.now_msec() - int(string[1])) / STRING_MSEC, 0.0, 1.0) if int(string[0]) > 0 else 0.0

static func weight_of(amount: float, last: bool) -> int:
	var weight := 0
	for index in range(WEIGHTS.size()):
		if amount >= float(WEIGHTS[index][0]):
			weight = index
	return mini(weight + 1, WEIGHTS.size() - 1) if last else weight

## A blow of `amount` landed on `victim` (every machine calls this once for each hit it shows).
static func land(victim: Node3D, source: Node, amount: float, push: Vector3, move: AbilityDefinition) -> void:
	var hitter := DamageService.find_movement(source) if source != null and is_instance_valid(source) else null
	if hitter == null or amount < LEAST or not GameFeel.enabled:
		return
	var id := hitter.get_instance_id()
	var now := GameClock.now_msec()
	var string: Array = [string_of(hitter) + 1, now, string_damage(hitter) + amount if string_of(hitter) > 0 else amount]
	_strings[id] = string
	if now - int(_last_msec.get(id, -1000)) < EVERY_MSEC:
		return
	_last_msec[id] = now
	var last := move != null and (String(move.ability_id).ends_with("light_4") or DuelMoveset.IDS.has(move.ability_id))
	var weight := weight_of(amount, last)
	var feel: Array = WEIGHTS[weight]
	var way := push if push.length_squared() > 0.01 else victim.global_position - hitter.global_position
	way.y = 0.0
	way = way.normalized() if way.length_squared() > 0.001 else -hitter.global_basis.z
	var near := hitter.global_position.distance_to(victim.global_position) < 5.5
	var struck := DamageService.find_movement(victim)
	var guarded := Duelist.of(struck) != null and Duelist.of(struck).is_guarding()
	var own_rig := DuelFx.rig_of(hitter)
	if near and own_rig != null:
		own_rig.hold_pose(float(feel[1]))
	var their_rig := DuelFx.rig_of(struck)
	if their_rig != null:
		their_rig.recoil(way, float(feel[3]) * (0.45 if guarded else 1.0), float(feel[2]))
	_sounds(victim.global_position + Vector3.UP, weight, int(string[0]), last, guarded)
	if hitter.get_node_or_null("PlayerInput") != null and not hitter.net_puppet:
		GameFeel.punch.emit(way, float(feel[4]) * (1.0 if near else 0.6), float(feel[5]) * (1.0 if near else 0.6))
		GameFeel.shake(float(feel[6]))

static func _sounds(at: Vector3, weight: int, count: int, last: bool, guarded: bool) -> void:
	if guarded:
		return   # the guard answers with its own
	# A string climbs a tone at a time, so the ear hears it build.
	var pitch := pow(2.0, minf(count - 1, 7) * 1.5 / 12.0)
	Sound.play_at_pitch(&"imp_crack", at, -4.0 + weight * 1.5, pitch * randf_range(0.97, 1.03))
	Sound.play_at_pitch(&"imp_body", at, -1.0 + weight * 1.5, lerpf(1.0, pitch, 0.35) * randf_range(0.95, 1.05) * (1.0 - weight * 0.05))
	if last:
		Sound.play_at_pitch(&"imp_final", at, 1.0, randf_range(0.96, 1.04))
	elif weight >= 2:
		Sound.play_at_pitch(&"imp_crunch", at, -1.0 + weight, randf_range(0.94, 1.06))
