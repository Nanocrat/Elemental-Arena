class_name DojoV3Bird
extends ValleyPercher
## The valley's perching bird in the Grand Dojo: some live on the hall's roof beams, some in the garden. They
## behave as in the valley but keep to the open air of their own place.

## Where it may fly (metres): centre and half size.
var air := AABB(Vector3(-10.0, 9.0, -17.0), Vector3(20.0, 4.0, 32.0))

func _over(near: Vector3) -> Vector3:
	var low := air.position
	var high := air.end
	return Vector3(clampf(near.x + randf_range(-5.0, 5.0), low.x, high.x), randf_range(low.y, high.y), clampf(near.z + randf_range(-8.0, 8.0), low.z, high.z))
