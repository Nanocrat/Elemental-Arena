class_name InkTrail
extends Node3D
## Shadow's strike effect: a ribbon of dark ink with a violet edge that follows the striking limb
## (named skeleton bones) for the length of the swing, then dries up. Each bone draws its own
## ribbon, and a point only shows ink while that limb moves fast, so listing both hands or both
## feet still traces just the one that strikes. Replaces the generic purple arc for INK attacks.

const SAMPLES: int = 14
## Below this limb speed (m/s) no ink is laid.
const MIN_SPEED: float = 1.2
const FULL_SPEED: float = 6.0
const DRY_SECONDS: float = 0.22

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
var _ink: StandardMaterial3D
var _edge: StandardMaterial3D

## Starts a trail on `skeleton` for `bone_names` lasting `seconds` (plus drying time).
static func follow(skeleton: Skeleton3D, bone_names: PackedStringArray, seconds: float, color: Color, width: float = 0.2) -> InkTrail:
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
	trail._width = width
	root.add_child(trail)
	return trail

func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_mesh = ImmediateMesh.new()
	_ink = _material(Color(0.02, 0.008, 0.04, 1.0), false)
	_edge = _material(Color(_color.r, _color.g, _color.b, 1.0), true)
	_ink.render_priority = 1   # the ink core always draws over its violet rim
	var instance := MeshInstance3D.new()
	instance.mesh = _mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	for bone in _bones:
		_points.append([])
		_last.append(_bone_position(bone))

func _material(color: Color, glow: bool) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	material.albedo_color = color
	return material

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
			points.append([now, clampf(inverse_lerp(MIN_SPEED, FULL_SPEED, speed), 0.0, 1.0)])
			if points.size() > SAMPLES:
				points.pop_front()
		elif not points.is_empty():
			points.pop_front()   # dries from the tail
	_rebuild()
	if _age > _seconds + DRY_SECONDS:
		queue_free()

## Two ribbons per limb: a slightly wider violet rim, then the dark ink core on top.
func _rebuild() -> void:
	_mesh.clear_surfaces()
	var camera := get_viewport().get_camera_3d()
	var eye := camera.global_position if camera != null else Vector3(0.0, 10.0, 10.0)
	for pass_index in range(2):
		var glow := pass_index == 0
		var began := false
		for points in _points:
			if (points as Array).size() < 2:
				continue
			if not began:
				_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _edge if glow else _ink)
				began = true
			_ribbon(points, eye, glow)
		if began:
			_mesh.surface_end()

func _ribbon(points: Array, eye: Vector3, glow: bool) -> void:
	var count := points.size()
	var fade := clampf(1.0 - (_age - _seconds) / DRY_SECONDS, 0.0, 1.0) if _age > _seconds else 1.0
	var left: Array[Vector3] = []
	var right: Array[Vector3] = []
	var colors: Array[Color] = []
	for index in range(count):
		var position: Vector3 = points[index][0]
		var strength: float = points[index][1]
		var ahead: Vector3 = points[mini(index + 1, count - 1)][0]
		var behind: Vector3 = points[maxi(index - 1, 0)][0]
		var along := (ahead - behind)
		var side := along.cross(eye - position)
		side = side.normalized() if side.length_squared() > 0.000001 else Vector3.UP
		var taper := float(index) / float(count - 1)   # thin old tail, full at the limb
		var half := _width * (0.25 + 0.75 * taper) * strength * (1.35 if glow else 1.0)
		left.append(position + side * half)
		right.append(position - side * half)
		var alpha := strength * taper * fade * (0.6 if glow else 1.0)
		colors.append(Color(_color.r, _color.g, _color.b, alpha) if glow else Color(0.02, 0.008, 0.04, alpha))
	for index in range(count - 1):
		for corner in [[left, index], [right, index], [left, index + 1], [right, index], [right, index + 1], [left, index + 1]]:
			_mesh.surface_set_color(colors[corner[1]])
			_mesh.surface_add_vertex((corner[0] as Array)[corner[1]])
