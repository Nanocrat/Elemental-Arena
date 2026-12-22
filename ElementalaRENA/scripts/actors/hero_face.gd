class_name HeroFace
extends Node
## Blinking, wincing and effort on the hero faces. The models have no face bones: eyes, lids, brows and mouth are
## flat pieces in front of a closed head, one material each (face_eye, face_iris_*, face_lids_* ...). When a model
## is put on, its face mesh is swapped for a copy with two blend shapes built from those pieces. Looks only.

const SHUT: StringName = &"eyes_shut"
const EFFORT: StringName = &"effort"
const EYE_PIECES: Array[String] = ["face_eye", "face_iris", "face_pupil", "face_glint"]
## Where the closed lids meet, from the bottom of the eye (0) to its top (1).
const LID_LINE: float = 0.3
const BROW_DROP: float = 0.007
const SHOUT_HEIGHT: float = 0.008
const BLINK_SECONDS: float = 0.16

## Eyes stay shut (knocked out), or don't blink at all (frozen solid).
var asleep: bool = false
var frozen: bool = false
var _faces: Array[MeshInstance3D] = []
var _next_blink: float = 1.0
var _blink: float = 0.0
var _wince: float = 0.0
var _strain: float = 0.0
var _shut: float = 0.0
var _effort: float = 0.0
## Its own dice, so faces never change what a seeded match rolls.
var _dice := RandomNumberGenerator.new()

static var _built: Dictionary = {}

## Gives the faces under `root` their shapes. Call before the materials are converted.
static func prepare(root: Node) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var face := node as MeshInstance3D
		if face.mesh is ArrayMesh and face.mesh.get_blend_shape_count() == 0 and _surface(face.mesh, "face_eye") >= 0:
			if not _built.has(face.mesh):
				_built[face.mesh] = _with_shapes(face.mesh)
			face.mesh = _built[face.mesh]

## The model now worn.
func wear(root: Node) -> void:
	_faces.clear()
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var face := node as MeshInstance3D
		if face.mesh != null and face.find_blend_shape_by_name(SHUT) >= 0:
			_faces.append(face)
	_shut = 0.0
	_effort = 0.0

## Eyes squeezed shut and teeth gritted for a moment (a blow landing).
func wince(seconds: float) -> void:
	_wince = maxf(_wince, seconds)

## Brows down, mouth open: a shout behind a big move.
func strain(seconds: float) -> void:
	_strain = maxf(_strain, seconds)

func _process(delta: float) -> void:
	_wince -= delta
	_strain -= delta
	if frozen:
		return
	_next_blink -= delta
	_blink -= delta
	if _next_blink <= 0.0:
		_blink = BLINK_SECONDS
		_next_blink = _dice.randf_range(1.8, 5.0)
	var shut := 1.0 if asleep or _wince > 0.0 else 0.0
	if _blink > 0.0:
		shut = maxf(shut, sin(PI * _blink / BLINK_SECONDS))
	var effort := 0.0 if asleep else (1.0 if _strain > 0.0 else (0.5 if _wince > 0.0 else 0.0))
	_show(move_toward(_shut, shut, delta * 16.0), move_toward(_effort, effort, delta * 10.0))

func _show(shut: float, effort: float) -> void:
	if is_equal_approx(shut, _shut) and is_equal_approx(effort, _effort):
		return
	_shut = shut
	_effort = effort
	for face in _faces:
		if is_instance_valid(face):
			face.set_blend_shape_value(face.find_blend_shape_by_name(SHUT), shut)
			face.set_blend_shape_value(face.find_blend_shape_by_name(EFFORT), effort)

static func _surface(mesh: Mesh, piece: String) -> int:
	for surface in mesh.get_surface_count():
		var material := mesh.surface_get_material(surface)
		if material != null and material.resource_name.begins_with(piece):
			return surface
	return -1

static func _bounds(mesh: Mesh, piece: String) -> AABB:
	var points := mesh.surface_get_arrays(_surface(mesh, piece))[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var box := AABB(points[0], Vector3.ZERO)
	for point in points:
		box = box.expand(point)
	return box

static func _with_shapes(source: ArrayMesh) -> ArrayMesh:
	var copy := ArrayMesh.new()
	copy.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	copy.add_blend_shape(SHUT)
	copy.add_blend_shape(EFFORT)
	# The iris tells where the eyes are: Fire's grin has its teeth in the eye material too.
	var iris := _bounds(source, "face_iris") if _surface(source, "face_iris") >= 0 else _bounds(source, "face_eye")
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var material := source.surface_get_material(surface)
		var piece: String = material.resource_name if material != null else ""
		var points := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var shut := points.duplicate()
		var effort := points.duplicate()
		var box := AABB(points[0], Vector3.ZERO)
		for point in points:
			box = box.expand(point)
		var line := iris.position.y + iris.size.y * LID_LINE
		for index in points.size():
			var point := points[index]
			if EYE_PIECES.any(func(name: String) -> bool: return piece.begins_with(name)):
				if point.y > iris.position.y - iris.size.y:
					shut[index].y = line
			elif piece.begins_with("face_lids"):
				shut[index].y = line + (point.y - box.get_center().y) * 0.35
				shut[index].z += 0.001
			elif piece.begins_with("face_brows"):
				effort[index].y -= BROW_DROP * (1.0 - 0.7 * absf(point.x) / maxf(box.end.x, 0.001))   # the inner ends most
			elif piece.begins_with("face_mouth"):
				effort[index].y = box.get_center().y + (point.y - box.get_center().y) * maxf(SHOUT_HEIGHT / maxf(box.size.y, 0.001), 1.0)
				effort[index].z += 0.002
		var shapes: Array[Array] = []
		for moved: PackedVector3Array in [shut, effort]:
			var shape := []
			shape.resize(Mesh.ARRAY_MAX)
			shape[Mesh.ARRAY_VERTEX] = moved
			shape[Mesh.ARRAY_NORMAL] = arrays[Mesh.ARRAY_NORMAL]
			shape[Mesh.ARRAY_TANGENT] = arrays[Mesh.ARRAY_TANGENT]
			shapes.append(shape)
		copy.add_surface_from_arrays(source.surface_get_primitive_type(surface), arrays, shapes, {},
			source.surface_get_format(surface) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		copy.surface_set_material(surface, material)
	return copy
