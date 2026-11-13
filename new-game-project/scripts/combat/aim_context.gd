class_name AimContext
extends RefCounted
## A resolved aim direction and optional world-space target point.

var origin: Vector3
var direction: Vector3 = Vector3.FORWARD
var target_position: Vector3
var has_target_position: bool = false
var hit_node: Node

func _init(aim_origin: Vector3 = Vector3.ZERO, aim_direction: Vector3 = Vector3.FORWARD) -> void:
	origin = aim_origin
	direction = aim_direction.normalized()
