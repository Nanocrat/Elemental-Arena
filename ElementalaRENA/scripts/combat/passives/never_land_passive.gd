class_name NeverLandPassive
extends ElementPassive
## Air: a hit thrown from the air gives the jump and the dodge back and adds a Breath. Breaths make every hit harder
## and are let out one by one on the ground.

const MOST: int = 4
const GAIN: float = 0.08
## Breaths leave this long after landing, then one every so often.
const GROUND_SECONDS: float = 1.6
const NEXT_SECONDS: float = 0.7
## One Breath per this long, so a flurry doesn't fill it at once.
const EVERY: float = 0.25

var breaths: int = 0
var _down: float = 0.0
var _wait: float = 0.0

func reset() -> void:
	breaths = 0

func _process(delta: float) -> void:
	if is_remote():
		return
	_wait = maxf(_wait - delta, 0.0)
	if not fighter.is_grounded():
		_down = 0.0
		return
	_down += delta
	if _down > GROUND_SECONDS and breaths > 0:
		_down -= NEXT_SECONDS
		breaths -= 1

func dealing(_victim: CharacterMovement, _move: AbilityDefinition) -> float:
	return 1.0 + GAIN * breaths

func struck(_victim: CharacterMovement, _move: AbilityDefinition) -> void:
	if is_remote() or fighter.is_grounded() or _wait > 0.0:
		return
	_wait = EVERY
	fighter.refund_air_jump()
	fighter.refund_dodge()
	if breaths < MOST:
		breaths += 1
		Vfx.ring(fighter.global_position + Vector3.UP * 0.4, 0.8 + 0.25 * breaths, Color("dfe9ee"), 0.3, 0.2, &"air")
		say(&"whoosh", -10.0 + breaths)

func gauge() -> Array:
	return ["Breath", float(breaths) / MOST, Color("6f8f9c"), MOST, "+%d%%" % roundi(GAIN * breaths * 100.0) if breaths > 0 else "stay up"]

func pack() -> int:
	return breaths

func unpack(state: int) -> void:
	breaths = mini(state & 7, MOST)
