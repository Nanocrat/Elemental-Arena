class_name TidesPassive
extends ElementPassive
## Water: every ability turns the tide. At high tide her hits land harder; at low tide they give her back some of what
## they take. The tide also swells the longer it stands, so when to turn it is the question.

const HIGH_GAIN: float = 0.12
const HIGH_SWELL: float = 0.18
const LOW_HEAL: float = 0.16
const LOW_SWELL: float = 0.2
const SWELL_SECONDS: float = 5.0

var high: bool = true
var _stood: float = 0.0

func begin() -> void:
	abilities.ability_started.connect(_on_ability)

func reset() -> void:
	high = true
	_stood = 0.0

func _process(delta: float) -> void:
	_stood = minf(_stood + delta, SWELL_SECONDS)

func _on_ability(move: AbilityDefinition) -> void:
	if is_remote() or move == null or move.basic_attack or DuelMoveset.IDS.has(move.ability_id):
		return
	high = not high
	_stood = 0.0
	_show_turn()

func _show_turn() -> void:
	Vfx.ring(fighter.global_position, 1.9 if high else 1.3, Color("2f7fc4") if high else Color("9fd8e6"), 0.35, 0.25, &"water")
	say(&"water_splash", -9.0)

func swell() -> float:
	return _stood / SWELL_SECONDS

func dealing(_victim: CharacterMovement, _move: AbilityDefinition) -> float:
	return 1.0 + HIGH_GAIN + HIGH_SWELL * swell() if high else 1.0

func dealt(amount: float) -> void:
	if not high and health != null and health.is_alive():
		health.heal(amount * (LOW_HEAL + LOW_SWELL * swell()))

func gauge() -> Array:
	return ["High tide" if high else "Low tide", 0.35 + 0.65 * swell(), Color("22619c") if high else Color("4fa3b5"), 1, "hits harder" if high else "hits heal"]

func pack() -> int:
	return (1 if high else 0) | roundi(swell() * 15.0) << 1

func unpack(state: int) -> void:
	var now := state & 1 == 1
	if now != high:
		high = now
		_show_turn()
	_stood = float(state >> 1 & 15) / 15.0 * SWELL_SECONDS
