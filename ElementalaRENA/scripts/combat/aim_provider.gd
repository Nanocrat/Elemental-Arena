class_name AimProvider
extends Node3D
## Resolves cursor or center-screen aim and reports the first physics hit.

@export var camera_path: NodePath
@export var aim_collision_owner_path: NodePath = NodePath("..")
@export var additional_excluded_paths: Array[NodePath] = []
@export_flags_3d_physics var aim_collision_mask: int = 0xFFFFFFFF
@export var collide_with_bodies: bool = true
@export var collide_with_areas: bool = true
@export_range(0.1, 1000.0, 0.1, "or_greater") var maximum_aim_distance: float = 200.0

func get_aim_context(screen_position: Vector2 = Vector2(-1.0, -1.0)) -> AimContext:
	var camera := get_node_or_null(camera_path) as Camera3D if not camera_path.is_empty() else null
	if camera == null:
		camera = get_viewport().get_camera_3d()
	if camera == null:
		return AimContext.new(global_position, -global_transform.basis.z)
	var viewport := camera.get_viewport()
	var aim_position := screen_position
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		aim_position = viewport.get_visible_rect().size * 0.5
	elif aim_position.x < 0.0 or aim_position.y < 0.0:
		aim_position = viewport.get_mouse_position()
	var origin := camera.project_ray_origin(aim_position)
	var direction := camera.project_ray_normal(aim_position).normalized()
	var context := AimContext.new(origin, direction)
	var exclusions: Array[RID] = []
	_add_excluded_collision(aim_collision_owner_path, exclusions)
	for excluded_path in additional_excluded_paths:
		_add_excluded_collision(excluded_path, exclusions)
	var query := PhysicsRayQueryParameters3D.create(
		origin,
		origin + direction * maximum_aim_distance,
		aim_collision_mask,
		exclusions
	)
	query.collide_with_bodies = collide_with_bodies
	query.collide_with_areas = collide_with_areas
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		context.target_position = hit.position
		context.has_target_position = true
		context.hit_node = hit.get("collider") as Node
	return context

func _add_excluded_collision(path: NodePath, exclusions: Array[RID]) -> void:
	if path.is_empty():
		return
	var excluded_root := get_node_or_null(path)
	if excluded_root != null:
		_add_collision_rids(excluded_root, exclusions)

func _add_collision_rids(node: Node, exclusions: Array[RID]) -> void:
	var collision_object := node as CollisionObject3D
	if collision_object != null:
		exclusions.append(collision_object.get_rid())
	for child in node.get_children():
		_add_collision_rids(child, exclusions)
