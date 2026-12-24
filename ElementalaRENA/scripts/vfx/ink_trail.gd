class_name InkTrail
extends Node3D
## Shadow's strike effect: a wet brush stroke (vfx_brush.gdshader) that follows the striking limb
## (named skeleton bones) for the length of the swing, then dries up. Each bone draws its own
## ribbon, and a point only shows ink while that limb moves fast, so listing both hands or both
## feet still traces just the one that strikes. Replaces the generic purple arc for INK attacks.

const SAMPLES: int = 24
const KEEP_SECONDS: float = 0.16
## A stroke is never longer than this (m): a dash would paint one across the arena.
const MAX_LENGTH: float = 2.4
## Share of the authored width that is drawn.
const WIDTH_SCALE: float = 0.6
## Below this limb speed (m/s) no ink is laid.
const MIN_SPEED: float = 1.2
const FULL_SPEED: float = 6.0
const DRY_SECONDS: float = 0.14

var _skeleton: Skeleton3D
var _bones: Array[int] = []
var _seconds: float = 0.0
var _width: float = 0.2
var _color: Color = Color(0.55, 0.22, 0.9)
var _age: float = 0.0
## Per bone: Array of [position, strength] newest last.
var _points: Array = []
var _last: Array[Vector3] = []
var _mesh: ImmediateMesh
const BRUSH: String = "res://resources/vfx/materials/%s_brush.tres"
var _brush: StringName = &"ink"

## Starts a trail on `skeleton` for `bone_names` lasting `seconds` (plus drying time), painted with
## `brush`: "ink" (Shadow) or another element's id.
static func follow(skeleton: Skeleton3D, bone_names: PackedStringArray, seconds: float, color: Color, width: float = 0.2, brush: StringName = &"ink") -> InkTrail:
	var root := Vfx.scene_root()
	if root == null or skeleton == null or not skeleton.is_inside_tree():
		return null
	var trail := InkTrail.new()
	trail._skeleton = skeleton
	for bone_name in bone_names:
		var index := skeleton.find_bone(bone_name)
		if index >= 0:
			trail._bones.append(index)
	if trail._bones.is_empty():
		trail.free()
		return null
	trail._seconds = seconds
	trail._color = color
	trail._width = width * WIDTH_SCALE
	trail._brush = &"ink" if brush == &"shadow" else brush
	root.add_child(trail)
	return trail

func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_mesh = ImmediateMesh.new()
	var instance := MeshInstance3D.new()
	instance.mesh = _mesh
	instance.material_override = load(BRUSH % _brush) as Material
	instance.layers = VfxPlayer.RENDER_LAYER
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.set_instance_shader_parameter(&"dressing", 1.0)
	add_child(instance)
	for bone in _bones:
		_points.append([])
		_last.append(_bone_position(bone))

func _bone_position(bone: int) -> Vector3:
	return _skeleton.global_transform * _skeleton.get_bone_global_pose(bone).origin

func _process(delta: float) -> void:
	_age += delta
	var drawing := _age <= _seconds and is_instance_valid(_skeleton) and _skeleton.is_inside_tree()
	for index in range(_bones.size()):
		var points: Array = _points[index]
		if drawing:
			var now := _bone_position(_bones[index])
			var speed := now.distance_to(_last[index]) / maxf(delta, 0.001)
			_last[index] = now
			points.append([now, clampf(inverse_lerp(MIN_SPEED, FULL_SPEED, speed), 0.0, 1.0), _age])
			# As long as the last KEEP_SECONDS, whatever the frame rate.
			while points.size() > SAMPLES or (points.size() > 2 and _age - float(points[0][2]) > KEEP_SECONDS):
				points.pop_front()
			while points.size() > 2 and length_of(points) > MAX_LENGTH:
				points.pop_front()
		elif not points.is_empty():
			points.pop_front()   # dries from the tail
	_rebuild()
	if _age > _seconds + DRY_SECONDS:
		queue_free()

static func length_of(points: Array) -> float:
	var length := 0.0
	for index in range(1, points.size()):
		length += (points[index][0] as Vector3).distance_to(points[index - 1][0])
	return length

func _rebuild() -> void:
	_mesh.clear_surfaces()
	var camera := get_viewport().get_camera_3d()
	var eye := camera.global_position if camera != null else Vector3(0.0, 10.0, 10.0)
	var began := false
	for points in _points:
		if (points as Array).size() < 2:
			continue
		if not began:
			_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			began = true
		_ribbon(_smoothed(points), eye)
	if began:
		_mesh.surface_end()

## The limb's path with extra points on a curve through it, so a fast swing stays round.
func _smoothed(points: Array) -> Array:
	var out: Array = []
	var last := points.size() - 1
	for index in range(last):
		var a: Vector3 = points[maxi(index - 1, 0)][0]
		var b: Vector3 = points[index][0]
		var c: Vector3 = points[index + 1][0]
		var d: Vector3 = points[mini(index + 2, last)][0]
		for step in range(4):
			var t := step / 4.0
			out.append([b.cubic_interpolate(c, a, d, t), lerpf(points[index][1], points[index + 1][1], t)])
	out.append(points[last])
	return out

func _ribbon(points: Array, eye: Vector3) -> void:
	var count := points.size()
	var fade := clampf(1.0 - (_age - _seconds) / DRY_SECONDS, 0.0, 1.0) if _age > _seconds else 1.0
	var left: Array[Vector3] = []
	var right: Array[Vector3] = []
	var colors: Array[Color] = []
	var half_shape := 0.0
	for index in range(count):
		var position: Vector3 = points[index][0]
		var strength: float = points[index][1]
		var ahead: Vector3 = points[mini(index + 1, count - 1)][0]
		var behind: Vector3 = points[maxi(index - 1, 0)][0]
		var along := (ahead - behind)
		var side := along.cross(eye - position)
		side = side.normalized() if side.length_squared() > 0.000001 else Vector3.UP
		var taper := float(index) / float(count - 1)   # thin old tail, full at the limb
		# A brush point: swells behind the limb and closes to a tip on it.
		half_shape = sin(PI * pow(taper, 1.6)) * 0.85 + 0.15 * taper
		var half := _width * 1.05 * half_shape * (0.3 + 0.7 * strength)
		left.append(position + side * half)
		right.append(position - side * half)
		colors.append(Color(1.0, 1.0, 1.0, strength * minf(taper * 1.6, 1.0) * fade))
	for index in range(count - 1):
		for corner in [[left, index], [right, index], [left, index + 1], [right, index], [right, index + 1], [left, index + 1]]:
			_mesh.surface_set_color(colors[corner[1]])
			_mesh.surface_set_uv(Vector2(float(corner[1]) / float(count - 1), 0.0 if corner[0] == left else 1.0))
			_mesh.surface_add_vertex((corner[0] as Array)[corner[1]])
