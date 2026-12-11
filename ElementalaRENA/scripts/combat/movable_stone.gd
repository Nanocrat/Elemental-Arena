class_name MovableStone
extends StaticBody3D
## Earth stone that Stone Command can take hold of: Stone Walls and Pillar Leap pillars.
## Subclasses override what differs; the defaults describe a single upright column.

## The Earth fighter who raised it (null once they are gone).
func get_source() -> Node3D:
	var raw: Variant = get_meta(&"stone_source") if has_meta(&"stone_source") else null
	return raw as Node3D if is_instance_valid(raw) else null

## Finished rising and not crumbling.
func is_movable() -> bool:
	return is_inside_tree()

func is_crumbling() -> bool:
	return false

func get_width() -> float:
	return 1.5

func get_thickness() -> float:
	return 1.5

func get_stone_color() -> Color:
	return get_meta(&"stone_color", Color(0.42, 0.34, 0.26))

## Points across the stone at chest height (contact checks).
func footprint_points() -> Array[Vector3]:
	var centre := global_position + Vector3.UP * 1.0
	return [centre, centre, centre, centre, centre]

## Slides the stone to a new ground point.
func move_to(ground: Vector3) -> void:
	global_position = ground
