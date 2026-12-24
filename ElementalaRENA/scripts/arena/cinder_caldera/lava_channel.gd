class_name LavaChannel
extends LavaZone
## A lava channel along a centre line (lavafall first) that widens into a pool at its end. Behaves like
## LavaZone; only the shape differs. The hop always goes to the `bank` line, because the other side
## of the channel is a terrace wall. In an eruption it rises over its banks (`rise`), cools into ground anyone can
## cross (`cool`) and melts again (`melt`). Sizes match `tools/blender/cinder_caldera/greybox.py`.

const POOL_HALF: float = 3.5
const POOL_BLEND: float = 6.0
## How long a hop out carries; the push is sized to land just past the bank.
const HOP_SECONDS: float = 0.55
const MAX_PUSH: float = 9.0
## Room a fighter needs beside the arch.
const BODY: float = 0.5
## Risen lava: how far it spills past its banks and its level (tools/blender/cinder_caldera/hazards.py).
const SPILL: float = 2.9
const RISEN_Y: float = -0.22

var course := PackedVector2Array()
## The walkable edge of the channel, along the middle floor.
var bank := PackedVector2Array()
## The risen lava's sheet as ground; solid only while it is crust.
var crust: StaticBody3D
var crusted: bool = false

var _spill: float = 0.0
var _calm_y: float = 0.0

func rise() -> void:
	_calm_y = surface_y
	surface_y = RISEN_Y
	_spill = SPILL

func cool() -> void:
	crusted = true
	if crust == null:
		return
	crust.process_mode = Node.PROCESS_MODE_INHERIT
	for node in get_tree().get_nodes_in_group(&"fighters"):     # whoever is in the lava ends up on top of it
		var fighter := node as CharacterMovement
		if fighter != null and not fighter.net_puppet and fighter.global_position.y < RISEN_Y and is_over(fighter.global_position, 0.0):
			fighter.global_position.y = RISEN_Y + 0.05

func melt() -> void:
	crusted = false
	surface_y = _calm_y
	_spill = 0.0
	if crust != null:
		crust.process_mode = Node.PROCESS_MODE_DISABLED

func contains(point: Vector3) -> bool:
	return not crusted and super(point)

func crosses(from: Vector3, to: Vector3) -> bool:
	return not crusted and super(from, to)

## True when `point` is above the lava as it is now, or within `margin` metres of its edge (height ignored).
func is_over(point: Vector3, margin: float) -> bool:
	return _over(point, margin)

## The centre-line point nearest to `point`, by number.
func nearest_index(point: Vector3) -> int:
	var at := Vector2(point.x, point.z)
	var best := 0
	for i in course.size():
		if course[i].distance_squared_to(at) < course[best].distance_squared_to(at):
			best = i
	return best

## Which way the lava runs at a centre-line point (x, z).
func flow_at(index: int) -> Vector2:
	return (course[mini(index + 1, course.size() - 1)] - course[maxi(index - 1, 0)]).normalized()

func _over(point: Vector3, margin: float) -> bool:
	var at := Vector2(point.x, point.z)
	var on := _closest(course, at)
	return on.distance_to(at) < half_at(on) + _spill + margin

## Half width of the lava at a point of its centre line.
func half_at(on: Vector2) -> float:
	return lerpf(POOL_HALF, half_width, minf(on.distance_to(course[-1]) / POOL_BLEND, 1.0))

func _push(from: Vector3) -> Vector3:
	var at := Vector2(from.x, from.z)
	for bridge in bridges:                                     # under the arch: out from beneath it first
		var offset := at - Vector2(bridge.x, bridge.y)
		var axis := Vector2(bridge.z, bridge.w)
		var across := axis.cross(offset)
		if absf(offset.dot(axis)) < bridge_half_length and absf(across) < bridge_half_width + BODY:
			var aside := axis.orthogonal() * (-1.0 if across >= 0.0 else 1.0) * PUSH_SPEED
			return Vector3(aside.x, 0.0, aside.y)
	var edge := _closest(bank, at)
	var out := edge + (edge - _closest(course, edge)).normalized() * _spill - at
	var speed := clampf(out.length() / HOP_SECONDS, PUSH_SPEED, MAX_PUSH)
	var way := out.normalized() * speed
	return Vector3(way.x, 0.0, way.y)

func _closest(line: PackedVector2Array, at: Vector2) -> Vector2:
	var best := line[0]
	for i in range(line.size() - 1):
		var on := Geometry2D.get_closest_point_to_segment(at, line[i], line[i + 1])
		if on.distance_squared_to(at) < best.distance_squared_to(at):
			best = on
	return best
