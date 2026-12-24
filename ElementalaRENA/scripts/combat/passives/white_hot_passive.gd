class_name WhiteHotPassive
extends ElementPassive
## Steel: every blow given, blocked or parried heats the blade. White-hot it reaches farther, bites deeper and goes
## through guards, for a few seconds; then it has to be worked again. The sword also makes the best guard.

const PER_BLOW: float = 0.14
const PER_BLOCK: float = 0.18
const PER_PARRY: float = 0.4
const COOL: float = 0.05
const COOL_WAIT: float = 3.0
const HOT_SECONDS: float = 6.0
const GAIN: float = 0.22
const REACH: float = 1.22
const EVERY: float = 0.12

var heat: float = 0.0
var hot_left: float = 0.0
var _idle: float = 0.0
var _wait: float = 0.0

func begin() -> void:
	var duel := Duelist.of(fighter)
	if duel != null:
		duel.blocked.connect(func(_attacker: Node3D) -> void: warm(PER_BLOCK))
		duel.caught.connect(func(_attacker: Node3D, _energy: bool) -> void: warm(PER_PARRY))

func reset() -> void:
	heat = 0.0
	hot_left = 0.0
	fighter.tempered = false

func is_hot() -> bool:
	return hot_left > 0.0

func warm(amount: float) -> void:
	if is_remote() or is_hot():
		return
	_idle = 0.0
	heat = minf(heat + amount, 1.0)
	if heat >= 1.0:
		hot_left = HOT_SECONDS
		fighter.tempered = true
		_flare()

func _flare() -> void:
	var sword := fighter.find_children("*", "SteelGreatsword", true, false)
	if not sword.is_empty():
		(sword[0] as SteelGreatsword).grow(REACH, hot_left)
	VfxSpawner.play_at("fire/pop", fighter.global_position + Vector3.UP * 1.3, 1.6)
	say(&"blade_ring", 4.0)

func _process(delta: float) -> void:
	_wait = maxf(_wait - delta, 0.0)
	if is_hot():
		hot_left -= delta
		heat = maxf(hot_left / HOT_SECONDS, 0.0)
		if hot_left <= 0.0 and not is_remote():
			reset()
		return
	_idle += delta
	if _idle > COOL_WAIT:
		heat = maxf(heat - COOL * delta, 0.0)

func struck(_victim: CharacterMovement, _move: AbilityDefinition) -> void:
	if _wait <= 0.0:
		_wait = EVERY
		warm(PER_BLOW)

func dealing(_victim: CharacterMovement, _move: AbilityDefinition) -> float:
	return 1.0 + GAIN if is_hot() else 1.0

func reach() -> float:
	return REACH if is_hot() else 1.0

func guard_cost() -> float:
	return 0.55

func gauge() -> Array:
	return ["White-hot" if is_hot() else "Blade heat", heat, Color("d8641e") if is_hot() else Color("5a5f68"), 1, "through guards" if is_hot() else ""]

func pack() -> int:
	return roundi(heat * 100.0) | (128 if is_hot() else 0)

func unpack(state: int) -> void:
	heat = float(state & 127) / 100.0
	var hot := state & 128 != 0
	if hot and not is_hot():
		hot_left = heat * HOT_SECONDS
		_flare()
	hot_left = maxf(heat * HOT_SECONDS, 0.05) if hot else 0.0
