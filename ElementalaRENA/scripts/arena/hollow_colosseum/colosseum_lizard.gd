class_name ColosseumLizard
extends Node3D
## A lizard on the terrace parapet: basks, turns to look, and when a fighter comes near darts along the stone,
## over the back edge and into a joint. It comes out again when things are quiet. Cosmetic only.

enum Mode { BASKING, FLEEING, HIDDEN, RETURNING }

const FRIGHT: float = 4.5
const QUIET: float = 8.0
const SPEED: float = 4.2
const HIDE_SECONDS: Vector2 = Vector2(7.0, 16.0)

var mode: Mode = Mode.BASKING

## Points it runs through, sunny spot first, joint in the wall last; and the way "up" on each leg.
var _path: Array[Vector3] = []
var _ups: Array[Vector3] = []
var _at: float = 0.0
var _clock: float = 0.0
var _hide_for: float = 0.0
var _skin: MeshInstance3D
var _heading := Vector3.FORWARD

func setup(mesh: Mesh, material: Material, path: Array[Vector3], ups: Array[Vector3]) -> void:
	_path = path
	_ups = ups
	_skin = MeshInstance3D.new()
	_skin.mesh = mesh
	_skin.material_override = material
	_skin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_skin.set_instance_shader_parameter("phase", randf())
	add_child(_skin)
	scale = Vector3.ONE * randf_range(0.5, 0.68)
	_heading = Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
	_place(_path[0], _heading, Vector3.UP)

## `nearest` is the distance to the closest fighter.
func watch(nearest: float) -> void:
	if nearest < FRIGHT and mode in [Mode.BASKING, Mode.RETURNING]:
		mode = Mode.FLEEING
		_skin.set_instance_shader_parameter("run", 1.0)
	elif mode == Mode.HIDDEN and _clock > _hide_for and nearest > QUIET:
		mode = Mode.RETURNING
		visible = true
		_skin.set_instance_shader_parameter("run", 0.6)

func _process(delta: float) -> void:
	_clock += delta
	match mode:
		Mode.FLEEING:
			_run(delta * SPEED)
			if _at >= _length():
				mode = Mode.HIDDEN
				visible = false
				_clock = 0.0
				_hide_for = randf_range(HIDE_SECONDS.x, HIDE_SECONDS.y)
		Mode.RETURNING:
			_run(-delta * SPEED * 0.4)
			if _at <= 0.0:
				mode = Mode.BASKING
				_skin.set_instance_shader_parameter("run", 0.0)

func _length() -> float:
	var total := 0.0
	for i in range(_path.size() - 1):
		total += _path[i].distance_to(_path[i + 1])
	return total

func _run(step: float) -> void:
	_at = clampf(_at + step, 0.0, _length())
	var left := _at
	for i in range(_path.size() - 1):
		var leg := _path[i].distance_to(_path[i + 1])
		if left <= leg or i == _path.size() - 2:
			var way := (_path[i + 1] - _path[i]).normalized() * signf(step)
			_heading = _heading.slerp(way, 0.4).normalized() if _heading.dot(way) > -0.95 else way
			_place(_path[i].lerp(_path[i + 1], clampf(left / leg, 0.0, 1.0)), way if _ups[i] != Vector3.UP else _heading, _ups[i])
			return
		left -= leg

func _place(at: Vector3, way: Vector3, up: Vector3) -> void:
	var size := scale
	position = at
	basis = Basis.looking_at(way, up)
	scale = size
