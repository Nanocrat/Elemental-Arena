class_name RiverZone
extends WaterZone
## Flowing water along a centre line (upstream first) plus the pool that feeds it. Fighters inside
## wade exactly as in a lake (WaterZone); only the shape differs.

var course := PackedVector2Array()
var half_width: float = 3.7

func contains(point: Vector3) -> bool:
	if super.contains(point):
		return true
	var at := Vector2(point.x, point.z)
	for i in range(course.size() - 1):
		if Geometry2D.get_closest_point_to_segment(at, course[i], course[i + 1]).distance_to(at) < half_width:
			return true
	return false

func length() -> float:
	var total := 0.0
	for i in range(course.size() - 1):
		total += course[i].distance_to(course[i + 1])
	return total

## Where `point` is along the river: x = metres from the pool, y = metres from the centre line.
func locate(point: Vector3) -> Vector2:
	var at := Vector2(point.x, point.z)
	var best := Vector2(0.0, INF)
	var run := 0.0
	for i in range(course.size() - 1):
		var on := Geometry2D.get_closest_point_to_segment(at, course[i], course[i + 1])
		if on.distance_to(at) < best.y:
			best = Vector2(run + course[i].distance_to(on), on.distance_to(at))
		run += course[i].distance_to(course[i + 1])
	return best

## Centre of the water's surface `along` metres downstream of the pool.
func point_at(along: float) -> Vector3:
	var left := maxf(along, 0.0)
	for i in range(course.size() - 1):
		var step := course[i].distance_to(course[i + 1])
		if left <= step:
			var at := course[i].lerp(course[i + 1], left / step)
			return Vector3(at.x, surface_height, at.y)
		left -= step
	return Vector3(course[-1].x, surface_height, course[-1].y)

## Which way the current runs `along` metres downstream (flat, unit length).
func flow_at(along: float) -> Vector3:
	var way := point_at(along + 1.0) - point_at(along - 1.0)
	return way.normalized() if way.length_squared() > 0.0001 else Vector3.BACK
