class_name RekindlePassive
extends ElementPassive
## Fire: a wound smoulders before it is really lost. Landing hits blows it back into flame (health), and while it
## smoulders his cooldowns run faster. Backdraft burns the rest for power. Every machine keeps its own count from the
## health it sees; the host does the healing.

const SHARE: float = 0.65
const MOST: float = 80.0
const LASTS: float = 4.0
const FADE: float = 22.0
## Health won back per point of damage dealt.
const WON_BACK: float = 0.42
const RATE: float = 0.4
const FULL_AT: float = 50.0

var smoulder: float = 0.0
var _left: float = 0.0
var _seen: float = 0.0
var _embers: float = 0.0

func begin() -> void:
	if health == null:
		return
	_seen = health.current_health
	health.health_changed.connect(_on_health_changed)

func reset() -> void:
	smoulder = 0.0

func _on_health_changed(current: float, maximum: float) -> void:
	var change := current - _seen
	_seen = current
	if change < 0.0 and change > -maximum * 0.9:
		smoulder = minf(smoulder - change * SHARE, MOST)
		_left = LASTS
	elif change > 0.0:
		smoulder = maxf(smoulder - change, 0.0)
	if current >= maximum - 0.01:
		smoulder = 0.0

func _process(delta: float) -> void:
	if smoulder <= 0.0:
		return
	_left -= delta
	if _left <= 0.0:
		smoulder = maxf(smoulder - FADE * delta, 0.0)
	_embers -= delta
	if _embers <= 0.0 and smoulder > 8.0:
		_embers = lerpf(0.5, 0.16, fraction())
		VfxSpawner.play_at("fire/pop", fighter.global_position + Vector3(randf_range(-0.3, 0.3), randf_range(0.6, 1.5), randf_range(-0.3, 0.3)), 0.3 + 0.35 * fraction())

## Where the smouldering part of `node`'s health bar ends (a share of the whole bar), or 0.
static func ember_end(node: Node) -> float:
	var passive := ElementPassive.of(node) as RekindlePassive
	if passive == null or passive.health == null or passive.smoulder < 0.5 or not passive.health.is_alive():
		return 0.0
	return (passive.health.current_health + passive.smoulder) / passive.health.maximum_health

func fraction() -> float:
	return clampf(smoulder / FULL_AT, 0.0, 1.0)

func dealt(amount: float) -> void:
	if smoulder > 0.0 and health != null and health.is_alive():
		health.heal(minf(amount * WON_BACK, smoulder))

func cooldown_rate() -> float:
	return 1.0 + RATE * fraction()

func spend(_move: AbilityDefinition) -> float:
	var power := 0.7 * fraction()
	smoulder = 0.0
	return power

func gauge() -> Array:
	var note := "x%.1f" % cooldown_rate() if smoulder > 1.0 else ""
	return ["Smoulder %d" % roundi(smoulder) if smoulder > 1.0 else "Rekindle", fraction(), Color("c8421c"), 1, note]
