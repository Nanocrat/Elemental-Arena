class_name CinderEruption
extends Node3D
## The Cinder Caldera's eruption. The Ember Spire roars and the banks light up (WARNING); the lava rises over
## its banks while bombs rain down (SPILL); then it cools into ground anyone can cross (CRUST), which cracks
## and glows before it melts again.
## The host decides when and where the bombs land; every peer runs the same eruption from that moment.

enum Stage { CALM, WARNING, SPILL, CRUST }

const FIRST_AFTER: float = 30.0
const CALM_SECONDS: Vector2 = Vector2(42.0, 56.0)
const WARNING_SECONDS: float = 3.0
const SPILL_SECONDS: float = 6.0
const CRUST_SECONDS: float = 10.0
const MELT_WARNING: float = 2.0
const RISE_SECONDS: float = 1.2
const BOMBS: int = 6
const BOMB_EVERY: float = 0.8
const BOMB_SPACING: float = 6.0

var lava: Array[LavaChannel] = []
var art: CalderaArt
var stage: Stage = Stage.CALM

var _clock: float = 0.0
var _calm_for: float = FIRST_AFTER
var _targets := PackedVector3Array()
var _bombs_thrown: int = 0
var _zones: Array[ValleyHazard] = []
var _heat: float = 0.0
var _rise: float = 0.0
var _cooled: float = 0.0
var _flow: float = 0.0

func _ready() -> void:
	_show()

## Starts the warning on every peer (host or offline only).
func begin() -> void:
	if stage == Stage.CALM and multiplayer.is_server():
		_warn.rpc(_pick_targets())

## True while the cooled lava is about to melt.
func is_melting() -> bool:
	return stage == Stage.CRUST and _clock > CRUST_SECONDS - MELT_WARNING

## Where the bombs come down: open floor or terrace, spread out.
func _pick_targets() -> PackedVector3Array:
	var picked := PackedVector3Array()
	for attempt in 80:
		if picked.size() == BOMBS:
			break
		var at := Vector3(randf_range(-31.0, 31.0), 12.0, randf_range(-26.0, 26.0))
		var ground := CombatQuery.ground_below(self, at, null, 0.0, 16.0)
		if ground.is_empty() or (ground.normal as Vector3).y < 0.93:
			continue
		at = ground.position
		var near_lava := lava.any(func(channel: LavaChannel) -> bool: return channel.is_over(at, 1.5))
		var crowded := false
		for other in picked:
			crowded = crowded or other.distance_to(at) < BOMB_SPACING
		if at.y < 4.0 and not near_lava and not crowded:
			picked.append(at)
	return picked

@rpc("authority", "call_local", "reliable")
func _warn(targets: PackedVector3Array) -> void:
	_targets = targets
	_bombs_thrown = 0
	_enter(Stage.WARNING)
	_mark_banks()
	if art != null:
		art.erupt()
	Sound.play(&"earth_rumble", null, 0.0, 0.0)
	Sound.play(&"nova", null, -8.0, 0.0)
	ValleyHazard.shake(self, 0.5, Vector3.ZERO)

func _enter(next: Stage) -> void:
	stage = next
	_clock = 0.0

func _physics_process(delta: float) -> void:
	_clock += delta
	match stage:
		Stage.CALM:
			if _clock >= _calm_for:
				begin()
		Stage.WARNING:
			if _clock >= WARNING_SECONDS:
				_enter(Stage.SPILL)
				for channel in lava:
					channel.rise()
				Sound.play(&"flood_roar", null, -4.0, 0.0)
				ValleyHazard.shake(self, 0.4, Vector3.ZERO)
		Stage.SPILL:
			while _bombs_thrown < _targets.size() and _clock >= _bombs_thrown * BOMB_EVERY:
				CinderBomb.throw(self, _targets[_bombs_thrown], art)
				_bombs_thrown += 1
			if _clock >= SPILL_SECONDS:
				_enter(Stage.CRUST)
				_clear_zones()
				for channel in lava:
					channel.cool()
				Sound.play(&"stone_slide", null, -2.0, 0.0)
		Stage.CRUST:
			if is_melting() and _zones.is_empty():
				_mark_banks()
				Sound.play(&"rock_crack", null, 0.0, 0.0)
				ValleyHazard.shake(self, 0.2, Vector3.ZERO)
			if _clock >= CRUST_SECONDS:
				_enter(Stage.CALM)
				_calm_for = randf_range(CALM_SECONDS.x, CALM_SECONDS.y)
				_clear_zones()
				for channel in lava:
					channel.melt()

## Tells the AI to keep off the channels and their banks.
func _mark_banks() -> void:
	for channel in lava:
		for i in range(0, channel.course.size(), 3):
			var at := channel.course[i]
			_zones.append(ValleyHazard.make(self, Vector3(at.x, channel.surface_y, at.y), channel.half_at(at) + LavaChannel.SPILL))

func _clear_zones() -> void:
	for zone in _zones:
		zone.queue_free()
	_zones.clear()

func _process(delta: float) -> void:
	_heat = move_toward(_heat, 1.0 if stage in [Stage.WARNING, Stage.SPILL] else 0.0, delta / (WARNING_SECONDS if stage == Stage.WARNING else 2.0))
	_rise = move_toward(_rise, 1.0 if stage in [Stage.SPILL, Stage.CRUST] else 0.0, delta / RISE_SECONDS)
	_cooled = move_toward(_cooled, 1.0 if stage == Stage.CRUST else 0.0, delta / (1.0 if stage == Stage.CRUST else 0.3))
	_flow += delta * (1.0 - _cooled)
	_show()

func _show() -> void:
	if art == null:
		return
	art.set_eruption(_heat)
	var melt := clampf(1.0 - (CRUST_SECONDS - _clock) / MELT_WARNING, 0.0, 1.0) if stage == Stage.CRUST else 0.0
	art.set_risen_lava(_rise, _cooled, melt, _flow)
