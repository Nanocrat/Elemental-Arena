class_name GroundStroke
extends Node3D
## A brush stroke through a list of points, lying on the ground (Closed Circuit's path, Shadow Stitch's thread).

const BRUSH: String = "res://resources/vfx/materials/%s_brush.tres"

var _mesh := ImmediateMesh.new()
var _brush: StringName
var _width: float

static func make(brush: StringName, width: float) -> GroundStroke:
	var root := Vfx.scene_root()
	if root == null:
		return null
	var stroke := GroundStroke.new()
	stroke._brush = brush
	stroke._width = width
	root.add_child(stroke)
	return stroke

func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	var instance := MeshInstance3D.new()
	instance.mesh = _mesh
	instance.material_override = load(BRUSH % _brush) as Material
	instance.layers = VfxPlayer.RENDER_LAYER
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.extra_cull_margin = 40.0
	add_child(instance)

## Redraws it through `points`; `strength` 0..1 is how wet the ink is. `width` replaces the usual width if given.
func draw(points: PackedVector3Array, strength: float = 1.0, width: float = 0.0) -> void:
	_mesh.clear_surfaces()
	if points.size() < 2:
		return
	var half := (_width if width <= 0.0 else width) * 0.5
	var last := points.size() - 1
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var corners := PackedVector3Array()
	for index in range(points.size()):
		var along := points[mini(index + 1, last)] - points[maxi(index - 1, 0)]
		var side := along.cross(Vector3.UP)
		side = side.normalized() * half * lerpf(0.55, 1.0, sin(PI * index / last)) if side.length_squared() > 0.000001 else Vector3.RIGHT * half
		corners.append(points[index] + side)
		corners.append(points[index] - side)
	for index in range(last):
		for corner: int in [0, 1, 2, 1, 3, 2]:
			_mesh.surface_set_color(Color(1.0, 1.0, 1.0, strength))
			_mesh.surface_set_uv(Vector2(float(index + corner / 2) / last, corner % 2))
			_mesh.surface_add_vertex(corners[index * 2 + corner])
	_mesh.surface_end()

## Dries away along `points`.
func dry(points: PackedVector3Array, seconds: float = 0.35) -> void:
	var tween := create_tween()
	tween.tween_method(func(wet: float) -> void: draw(points, wet), 1.0, 0.0, seconds)
	tween.tween_callback(queue_free)
