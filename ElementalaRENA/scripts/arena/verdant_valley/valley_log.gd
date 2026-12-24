class_name ValleyLog
extends Node3D
## The fallen log over the river. Attacks break it (it owns a HealthComponent, group "structures"): it
## snaps, the halves drift off, and the crossing is gone until the next flash flood washes a new one in.
## The host decides the break and when the new log is solid; every peer plays the drifting itself.

const HEALTH: float = 90.0
const DRIFT_SECONDS: float = 5.0
const DRIFT_SPEED: float = 3.2
## The new log rides this far behind the front of the wave, and swings into place over the last metres.
const BEHIND: float = 2.5
const SWING: float = 8.0
const WOOD: Color = Color(0.62, 0.45, 0.28)

var river: RiverZone
var broken: bool = false
## A new log is on its way down (`_riding` metres from the pool), then waiting for a clear spot (`_arrived`).
var _incoming: bool = false
var _riding: float = 0.0
var _arrived: bool = false
var _along: float = 0.0
var _visual := Node3D.new()
var _halves: Array[Node3D] = []
var _rest: Array[Transform3D] = []
var _body: StaticBody3D
var _layer: int = 0
var _health: HealthComponent
var _drift: float = 0.0
var _retry: float = 0.0

## `block` is the greybox log (its collision moves here), `look` what players see; `halves` may be empty.
func setup(block: MeshInstance3D, look: Node3D, halves: Array[Node3D], zone: RiverZone) -> void:
	river = zone
	global_position = block.global_transform * block.get_aabb().get_center()
	_along = river.locate(global_position).x
	_body = block.find_children("*", "StaticBody3D", true, false)[0] as StaticBody3D
	_body.reparent(self)
	add_child(_visual)
	Vfx.glide(_visual)
	look.reparent(_visual)
	for half in halves:
		_halves.append(half)
		half.reparent(self)
		_rest.append(half.transform)
		half.visible = false
		Vfx.glide(half)
	add_to_group(&"structures")
	_health = HealthComponent.new()
	_health.name = "HealthComponent"
	_health.maximum_health = HEALTH
	add_child(_health)
	_layer = _body.collision_layer                             # now with the hurtbox bit
	_health.depleted.connect(func() -> void: _snap.rpc())

@rpc("authority", "call_local", "reliable")
func _snap() -> void:
	if broken:
		return
	broken = true
	_body.collision_layer = 0
	_visual.visible = false
	_drift = DRIFT_SECONDS
	for i in range(_halves.size()):
		_halves[i].transform = _rest[i]
		_halves[i].visible = true
		_halves[i].reset_physics_interpolation()
	Vfx.burst(global_position + Vector3.UP * 0.4, WOOD, 34, 8.0, 0.13, 0.8, -14.0, Vector3.UP, 110.0, true)
	Vfx.burst(global_position, Color(0.8, 0.95, 1.0), 24, 6.0, 0.12, 0.7, -10.0, Vector3.UP, 60.0)
	Sound.play(&"hit_heavy", global_position, 0.0, 0.1)
	Sound.play(&"wood_crack", global_position, 2.0, 0.1)
	ValleyHazard.shake(self, 0.3, global_position)

## Called on every peer as the flood breaks out: a new log comes down with the wave if this one is gone.
func wash_in() -> void:
	if not broken:
		return
	_incoming = true
	_riding = -BEHIND
	_arrived = false

func _physics_process(delta: float) -> void:
	if _drift > 0.0:
		_float_halves(delta)
	if _incoming and not _arrived:
		_ride(delta)
	elif _incoming and multiplayer.is_server():
		_retry -= delta
		if _retry <= 0.0:
			_retry = 0.3
			if _is_clear():
				_lodge.rpc()

func _float_halves(delta: float) -> void:
	_drift -= delta
	var age := DRIFT_SECONDS - _drift
	for i in range(_halves.size()):
		var half := _halves[i]
		var start := to_global(_rest[i].origin)
		var way := river.flow_at(_along + age * DRIFT_SPEED)
		var sink := -0.35 - maxf(age - DRIFT_SECONDS * 0.55, 0.0) * 0.9
		half.global_position = start + way * DRIFT_SPEED * maxf(age - 0.25 * i, 0.0) \
			+ Vector3.UP * (maxf(-4.5 * age * age, sink) + sin(age * 3.1 + i * 2.0) * 0.07)
		half.rotation = _rest[i].basis.get_euler() + Vector3(0.10 * sin(age * 2.0 + i), (0.22 if i == 0 else -0.3) * age, 0.12 * sin(age * 1.7))
		half.visible = _drift > 0.0

func _ride(delta: float) -> void:
	_riding = minf(_riding + ValleyFlood.SPEED * delta, _along)
	var left := _along - _riding
	var turn := smoothstep(0.0, SWING, left)
	if not _visual.visible:
		_visual.visible = true
		_visual.global_position = river.point_at(_riding)
		_visual.reset_physics_interpolation()
	var at := river.point_at(_riding)
	at.y = lerpf(global_position.y, river.surface_height + 0.55 + 0.12 * sin(_riding * 0.7), turn)
	_visual.global_position = at if left > 0.05 else global_position
	# Nose first down the current, then across the banks: relative to how it lies when lodged.
	var home := river.flow_at(_along)
	var now := river.flow_at(_riding)
	_visual.rotation = Vector3(0.0, atan2(now.x, now.z) - atan2(home.x, home.z) + turn * PI * 0.45, 0.06 * sin(_riding * 0.9) * turn)
	if left <= 0.0:
		_arrived = true
		_retry = 0.0
		Sound.play(&"boulder_impact", global_position, 0.0, 0.1)
		Vfx.burst(global_position, WOOD, 16, 5.0, 0.1, 0.6, -12.0, Vector3.UP, 110.0, true)

## Nobody stands where the log would become solid.
func _is_clear() -> bool:
	var across := river.flow_at(_along)
	for node in get_tree().get_nodes_in_group(&"fighters"):
		var offset := (node as Node3D).global_position - global_position
		if absf(offset.dot(across)) < 1.7 and Vector2(offset.x, offset.z).length() < 9.5 and offset.y > -2.6 and offset.y < 0.9:
			return false
	return true

@rpc("authority", "call_local", "reliable")
func _lodge() -> void:
	broken = false
	_incoming = false
	_arrived = false
	_visual.visible = true
	_visual.transform = Transform3D.IDENTITY
	_body.collision_layer = _layer
	_health.reset_to_full()
