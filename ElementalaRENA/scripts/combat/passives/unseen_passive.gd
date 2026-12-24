class_name UnseenPassive
extends ElementPassive
## Shadow: a blow they never saw. Hits on someone who isn't facing him (or is blind, broken, or can't see him for a
## Fade) land far harder and leave Dread; from the front they are only blows. Out of sight, Umbra gathers.

const GAIN: float = 0.35
## Their facing against the way to him: below this (about 65 degrees off) he is out of sight.
const SIDE: float = 0.42
const GATHER: float = 0.2
const GATHER_RANGE: float = 24.0
const PER_HIT: float = 0.12

var umbra: float = 0.0
var unseen: bool = false
var _look: float = 0.0
var _wait: float = 0.0

static func is_behind(attacker: CharacterMovement, victim: CharacterMovement) -> bool:
	if attacker == null or victim == null:
		return false
	if ShadowFx.is_faded(attacker) or StatusEffects.is_blind(victim):
		return true
	var duel := Duelist.of(victim)
	if duel != null and duel.is_broken():
		return true
	var way := attacker.global_position - victim.global_position
	way.y = 0.0
	return way.length_squared() > 0.01 and (-victim.global_basis.z).dot(way.normalized()) < SIDE

func reset() -> void:
	umbra = 0.0

func _process(delta: float) -> void:
	if is_remote():
		return
	_wait = maxf(_wait - delta, 0.0)
	_look -= delta
	if _look <= 0.0:
		_look = 0.1
		unseen = _nobody_looks()
	if unseen:
		umbra = minf(umbra + GATHER * delta, 1.0)

func _nobody_looks() -> bool:
	var near := false
	for node in get_tree().get_nodes_in_group(&"fighters"):
		var other := node as CharacterMovement
		var other_health := HealthComponent.find_on(other) if other != null else null
		if other == null or other == fighter or other_health == null or not other_health.is_alive() or not DamageService.can_damage(fighter, other_health):
			continue
		if other.global_position.distance_to(fighter.global_position) > GATHER_RANGE:
			continue
		near = true
		if not is_behind(fighter, other):
			return false
	return near

func dealing(victim: CharacterMovement, _move: AbilityDefinition) -> float:
	return 1.0 + GAIN if is_behind(fighter, victim) else 1.0

func struck(victim: CharacterMovement, _move: AbilityDefinition) -> void:
	if is_remote() or _wait > 0.0 or victim == null or not is_behind(fighter, victim):
		return
	_wait = 0.2
	umbra = minf(umbra + PER_HIT, 1.0)
	VfxSpawner.play_at("shadow/pop", victim.global_position + Vector3.UP * 1.2, 1.1)
	say(&"shadow_impact", -3.0)

## Back of the Moon with a full Umbra: he fades as he goes.
func spend(_move: AbilityDefinition) -> float:
	if umbra >= 0.99:
		umbra = 0.0
		ShadowFx.fade(fighter, 2.0)
	return 0.0

func gauge() -> Array:
	return ["Umbra, full" if umbra >= 0.99 else "Umbra", umbra, Color("4a3470"), 1, "unseen" if unseen else "seen"]

func pack() -> int:
	return roundi(umbra * 100.0)

func unpack(state: int) -> void:
	umbra = float(state & 127) / 100.0
