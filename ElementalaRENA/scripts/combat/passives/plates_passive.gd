class_name PlatesPassive
extends ElementPassive
## Earth: standing on the ground, stone climbs his back: up to three plates. Each takes one real blow for him (no
## stagger, half the damage) and bursts in the face of whoever threw it. His stone moves burn one for armour.

const MOST: int = 3
const GROW_SECONDS: float = 2.8
## After one breaks, the next takes this much longer.
const BROKEN_PAUSE: float = 1.8
const KEEP: float = 0.5
const LEAST: float = 9.0
const SHARD_DAMAGE: float = 6.0
const SHARD_RANGE: float = 4.0
const BRACE_SECONDS: float = 1.0

var plates: int = 1
var _grow: float = 0.0
var _shown: Array[Node3D] = []
var _turn: float = 0.0
## Host: a puppet's plates already used up here, until its own count catches up.
var _spent_msec: int = 0

func reset() -> void:
	plates = 0
	_grow = 0.0

func _process(delta: float) -> void:
	if not is_remote() and plates < MOST and fighter.is_grounded() and not fighter.is_launched() and not fighter.is_knocked_down():
		_grow += delta
		if _grow >= GROW_SECONDS:
			_grow = 0.0
			plates += 1
			say(&"rock_crack", -14.0)
	_turn += delta * 0.9
	_show_plates()

func _show_plates() -> void:
	while _shown.size() < plates:
		var stone := TechniqueProps.make(&"Rock", 0.34)
		fighter.add_child(stone)
		stone.scale = Vector3.ONE * 0.05
		stone.create_tween().tween_property(stone, "scale", Vector3(0.75, 1.25, 0.4), 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_shown.append(stone)
	while _shown.size() > plates:
		var gone: Node3D = _shown.pop_back()
		if is_instance_valid(gone):
			gone.queue_free()
	var hidden := bool(fighter.get_meta(&"untargetable", false))
	for index in range(_shown.size()):
		var angle := _turn + TAU * index / MOST
		_shown[index].position = Vector3(cos(angle) * 0.85, 1.15 + 0.08 * sin(_turn * 2.0 + index), sin(angle) * 0.85)
		_shown[index].rotation.y = -angle + PI * 0.5
		_shown[index].visible = not hidden

func _exit_tree() -> void:
	for stone in _shown:
		if is_instance_valid(stone):
			stone.queue_free()
	_shown.clear()   # the map may leave the tree and come back

func _lose_one() -> void:
	plates = maxi(plates - 1, 0)
	_grow = -BROKEN_PAUSE
	var at := fighter.global_position + Vector3.UP * 1.1
	Vfx.burst(at, Color(0.55, 0.46, 0.36), 20, 6.0, 0.1, 0.45, -12.0, Vector3.UP, 180.0, true)
	say(&"rock_crack", 1.0)

func taking(amount: float, heavy: bool, attacker: CharacterMovement) -> float:
	if plates <= 0 or not heavy and amount < LEAST:
		return 1.0
	_lose_one()
	if is_remote():
		_spent_msec = GameClock.now_msec() + 350
		var sync := fighter.get_node_or_null("NetSync") as NetworkFighterSync
		if sync != null:
			sync.send_duel(&"plate", attacker, 0.0)
	_shards.call_deferred(attacker)
	return KEEP

func _shards(attacker: CharacterMovement) -> void:
	if is_instance_valid(attacker) and attacker.global_position.distance_to(fighter.global_position) <= SHARD_RANGE:
		DamageService.apply_damage(attacker, SHARD_DAMAGE, fighter)

func brace() -> void:
	if is_remote() or plates <= 0:
		return
	_lose_one()
	fighter.set_meta(&"armor_until", GameClock.now_msec() + int(BRACE_SECONDS * 1000.0))

func gauge() -> Array:
	return ["Stone plates", (plates + clampf(_grow / GROW_SECONDS, 0.0, 1.0) * (1.0 if plates < MOST else 0.0)) / MOST, Color("7a5a34"), MOST, "%d" % plates]

func pack() -> int:
	return plates

func unpack(state: int) -> void:
	if GameClock.now_msec() < _spent_msec and state & 3 > plates:
		return
	plates = mini(state & 3, MOST)
