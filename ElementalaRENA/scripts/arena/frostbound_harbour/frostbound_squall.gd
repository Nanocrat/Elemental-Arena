class_name FrostboundSquall
extends Node3D
## The squall over Frostbound Harbour. A foghorn, flags and lanterns swinging round for a few seconds, then three
## gusts across the line between the spawns that push fighters along the ice; no damage. A ridge, a hull, a cliff or
## Earth's wall upwind gives shelter. It changes side every time, and an Air fighter's gust can turn it.
## The host starts and turns it; each fighter is pushed by the peer that drives them.

signal blew(way: Vector3)

enum Stage { CALM, WARNING, GUSTS }

const WARNING_SECONDS: float = 3.0
const GUSTS: int = 3
const GUST_SECONDS: float = 1.2
const LULL_SECONDS: float = 0.8
const PUSH: float = 4.0
## Anything solid this close upwind of a fighter's chest shelters them.
const SHELTER: float = 5.0

var stage: Stage = Stage.CALM
## The way it blows.
var way: Vector3 = Vector3.LEFT
## How hard it blows as drawn, 0 = a breeze.
var strength: float = 0.0
var art: FrostboundArt

var _clock: float = 0.0
var _drawn: float = -1.0
var _wind_sound: AudioStreamPlayer3D
var _gust: int = -1

## Starts it on every peer, from the other side than last time (host or offline only).
func begin() -> void:
	if stage == Stage.CALM and multiplayer.is_server():
		_blow.rpc(Vector3.RIGHT if way.x < 0.0 else Vector3.LEFT)

@rpc("authority", "call_local", "reliable")
func _blow(toward: Vector3) -> void:
	stage = Stage.WARNING
	_clock = 0.0
	_gust = -1
	way = toward
	Sound.play(&"frostbound_foghorn", Vector3(0.0, 10.0, -40.0), 4.0, 0.0)
	if _wind_sound == null:
		_wind_sound = Sound.loop(&"frostbound_gale_loop", self, -24.0)
	blew.emit(way)

## Air: the wind goes the way they aim (host or offline only). True if there was a wind to turn.
func turn(toward: Vector3) -> bool:
	if stage == Stage.CALM or toward.is_zero_approx() or not multiplayer.is_server():
		return false
	_turn.rpc(toward.normalized())
	return true

@rpc("authority", "call_local", "reliable")
func _turn(toward: Vector3) -> void:
	way = toward
	blew.emit(way)

## True during a gust itself, not in the lulls.
func is_gusting() -> bool:
	return stage == Stage.GUSTS and fmod(_clock, GUST_SECONDS + LULL_SECONDS) < GUST_SECONDS

func is_sheltered(fighter: CharacterMovement) -> bool:
	var chest := fighter.global_position + Vector3.UP * 0.8
	var query := PhysicsRayQueryParameters3D.create(chest, chest - way * SHELTER, 1, [fighter.get_rid()])
	for _try in 4:
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			return false
		if not hit.collider is CharacterMovement:
			return true
		query.exclude = query.exclude + [hit.rid]                # nobody hides behind a fighter
	return false

func _physics_process(delta: float) -> void:
	_clock += delta
	match stage:
		Stage.WARNING:
			if _clock >= WARNING_SECONDS:
				stage = Stage.GUSTS
				_clock = 0.0
		Stage.GUSTS:
			var gust := int(_clock / (GUST_SECONDS + LULL_SECONDS))
			if gust >= GUSTS:
				stage = Stage.CALM
			elif gust != _gust:
				_gust = gust
				Sound.play(&"wind_gust", null, -5.0, 0.08)
			if is_gusting():
				_push(delta)
	_draw(delta)

func _push(delta: float) -> void:
	for node in get_tree().get_nodes_in_group(&"fighters"):
		var fighter := node as CharacterMovement
		if fighter != null and not fighter.net_puppet and not fighter.is_knocked_down() and not is_sheltered(fighter):
			fighter.carry(way * PUSH, delta * 3.0)

func _draw(delta: float) -> void:
	var wanted := 0.0
	if stage == Stage.WARNING:
		wanted = 0.22 + 0.28 * _clock / WARNING_SECONDS
	elif stage == Stage.GUSTS:
		wanted = 1.0 if is_gusting() else 0.6
	strength = move_toward(strength, wanted, delta * (2.4 if wanted > strength else 0.5))
	if _wind_sound != null:
		_wind_sound.volume_db = lerpf(-26.0, -5.0, sqrt(strength))
		if stage == Stage.CALM and strength <= 0.01:
			Sound.stop(_wind_sound, 0.5)
			_wind_sound = null
	if art != null and not is_equal_approx(strength, _drawn):
		_drawn = strength
		art.set_gale(strength, way)
