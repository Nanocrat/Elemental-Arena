class_name WaterZone
extends Node3D
## Elliptical body of water. Each physics frame it tells fighters inside where the surface is,
## so CharacterMovement can slow waders down (Water benders stand on the surface instead).

@export var surface_height: float = 0.0
@export var center: Vector2 = Vector2.ZERO
@export var radii: Vector2 = Vector2(10.0, 10.0)

func contains(position: Vector3) -> bool:
	return Vector2((position.x - center.x) / radii.x, (position.z - center.y) / radii.y).length() < 1.0

func _physics_process(_delta: float) -> void:
	for node in get_tree().get_nodes_in_group(&"fighters"):
		var body := node as CharacterMovement
		if body != null and contains(body.global_position):
			body.water_surface_y = surface_height
