class_name LavaZone
extends Node3D
## A lava river hazard. Fighters who end up in it get scorched: a damage tick, a burn, and a
## hot-foot hop toward the nearest bank so they don't stay in. Fire benders take half.
## It also tells the AI whether a straight run would cross the lava (so it uses the bridges).
##
## The river is described by a centre-line function z = river.call(x), a half width and the
## lava surface height. `bridges` are safe crossings: Vector4(centre x, centre z, deck
## direction x, deck direction z), each `bridge_half_length` long and `bridge_half_width` wide.

const TICK: float = 0.3
const TICK_DAMAGE: float = 5.0
const BURN_SECONDS: float = 1.5
const HOP_SPEED: float = 8.0
const PUSH_SPEED: float = 4.5

var river: Callable
var half_width: float = 2.6
var surface_y: float = -0.75
var reach: float = 34.0
var bridges: Array[Vector4] = []
var bridge_half_length: float = 5.0
var bridge_half_width: float = 2.0
var _ticks: Dictionary = {}

func _ready() -> void:
	add_to_group(&"terrain_hazards")

## True when `point` is in the lava (below the surface and inside the channel).
func contains(point: Vector3) -> bool:
	if Vector2(point.x, point.z).length() > reach:
		return false
	return point.y < surface_y + 0.5 and _over(point, 0.3)

## True when `point` is above the channel or within `margin` metres of its edge (height ignored).
func _over(point: Vector3, margin: float) -> bool:
	return absf(point.z - float(river.call(point.x))) < half_width + margin

## The hot-foot push out of the lava, along the ground.
func _push(from: Vector3) -> Vector3:
	return Vector3(0.0, 0.0, PUSH_SPEED if from.z >= float(river.call(from.x)) else -PUSH_SPEED)

## True when a straight line between two points would wade through lava (bridges excepted).
func crosses(from: Vector3, to: Vector3) -> bool:
	var steps := 16
	for i in range(steps + 1):
		var point := from.lerp(to, float(i) / steps)
		if Vector2(point.x, point.z).length() > reach:
			continue
		if not _over(point, 0.8):
			continue
		if not on_bridge(point):
			return true
	return false

func on_bridge(point: Vector3) -> bool:
	for bridge in bridges:
		var offset := Vector2(point.x - bridge.x, point.z - bridge.y)
		var axis := Vector2(bridge.z, bridge.w)
		if absf(offset.dot(axis)) < bridge_half_length and absf(offset.cross(axis)) < bridge_half_width:
			return true
	return false

func _physics_process(delta: float) -> void:
	for node in get_tree().get_nodes_in_group(&"fighters"):
		var body := node as CharacterMovement
		if body == null:
			continue
		if not contains(body.global_position):
			_ticks.erase(body.get_instance_id())
			continue
		var left: float = _ticks.get(body.get_instance_id(), 0.0) - delta
		if left > 0.0:
			_ticks[body.get_instance_id()] = left
			continue
		_ticks[body.get_instance_id()] = TICK
		_scorch(body)

func _scorch(body: CharacterMovement) -> void:
	var health := HealthComponent.find_on(body)
	if health == null or not health.is_alive():
		return
	if not HealthComponent.is_damage_blocked():
		var damage := TICK_DAMAGE
		var abilities := body.get_node_or_null("AbilityController") as AbilityController
		var element := abilities.get_element() if abilities != null else null
		if element != null and element.element_id == &"fire":
			damage *= 0.5
		DamageService.apply_damage(health, damage, null)
		StatusEffects.for_target(body).apply_burn(null, BURN_SECONDS, 2.0, 0.5)
	# Whoever drives this fighter's movement makes it hop out toward the nearer bank.
	if not body.net_puppet:
		var push := _push(body.global_position)
		body.velocity = Vector3(push.x if push.x != 0.0 else body.velocity.x * 0.3, HOP_SPEED, push.z)
	Vfx.burst(body.global_position + Vector3.UP * 0.3, Color(1.0, 0.45, 0.1), 10, 4.0, 0.08, 0.45, -6.0, Vector3.UP, 50.0, false)
