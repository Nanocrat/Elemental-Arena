class_name NeverTwicePassive
extends ElementPassive
## Lightning: never strikes twice from the same place. The spot he last struck from is scorched into the ground; a hit
## from anywhere else calls a second bolt and charges him. Thunder Needle fires the charge.

const APART: float = 3.0
const BOLT_DAMAGE: float = 9.0
const CHARGE: float = 0.34
const EVERY: float = 0.35

var charge: float = 0.0
var _spot: Vector3 = Vector3.INF
var _mark: Node3D
var _wait: float = 0.0

func reset() -> void:
	charge = 0.0
	_spot = Vector3.INF
	_clear_mark()

func _process(delta: float) -> void:
	_wait = maxf(_wait - delta, 0.0)

func _clear_mark() -> void:
	if is_instance_valid(_mark):
		_mark.queue_free()
	_mark = null

func _exit_tree() -> void:
	_clear_mark()

func is_fresh() -> bool:
	return _spot == Vector3.INF or Vector2(fighter.global_position.x - _spot.x, fighter.global_position.z - _spot.z).length() >= APART

func struck(victim: CharacterMovement, _move: AbilityDefinition) -> void:
	if is_remote() or victim == null or _wait > 0.0 or not is_fresh():
		return
	_wait = EVERY
	_spot = fighter.global_position
	charge = minf(charge + CHARGE, 1.0)
	_draw_mark()
	_bolt.call_deferred(victim)

func _bolt(victim: CharacterMovement) -> void:
	if not is_instance_valid(victim) or not victim.is_inside_tree():
		return
	var head := victim.global_position + Vector3.UP * 1.2
	LightningArc.strike(head + Vector3(randf_range(-1.5, 1.5), 7.0, randf_range(-1.5, 1.5)), head, Color("ffe27a"), 0.18, 0.09)
	DamageService.apply_hit(victim, BOLT_DAMAGE, fighter, Vector3.ZERO, 0.0, 0.0, 0.0, Color("ffe27a"), 0.8)
	say(&"zap", 0.0)

## Only he sees his own mark: it tells him where not to stand.
func _draw_mark() -> void:
	_clear_mark()
	var root := Vfx.scene_root()
	if root == null or fighter.get_node_or_null("PlayerInput") == null:
		return
	var ring := GroundDecal.make(PlacementIndicator._texture(PlacementIndicator.SHAPE_CIRCLE), Vector2.ONE * APART * 2.0, Color(1.0, 0.85, 0.35, 0.22), 0.7)
	root.add_child(ring)
	ring.global_position = _spot
	_mark = ring

func spend(_move: AbilityDefinition) -> float:
	var power := charge
	charge = 0.0
	return power

func gauge() -> Array:
	return ["Charge", charge, Color("b8860b"), 3, "move on" if not is_fresh() else "ready to strike"]

func pack() -> int:
	return roundi(charge * 15.0)

func unpack(state: int) -> void:
	charge = float(state & 15) / 15.0
