class_name WaterWhipVisual
extends MeshInstance3D
## A rope of water drawn through a list of points (rebuilt every frame): a brush stroke turned to
## the camera (resources/vfx/materials/water_brush.tres), full at the hand, narrower toward the tip
## with a heavy bead just behind it, foam running along both edges.

const BRUSH: String = "res://resources/vfx/materials/water_brush.tres"

var thickness: float = 0.09
var _mesh := ImmediateMesh.new()
var _time: float = 0.0

func _init(_color: Color = Color(0.2, 0.7, 1.0), whip_thickness: float = 0.09) -> void:
	thickness = whip_thickness
	mesh = _mesh
	material_override = load(BRUSH) as Material
	layers = VfxPlayer.RENDER_LAYER
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_level = true

func _process(delta: float) -> void:
	_time += delta

## Points run from the hand (index 0) to the tip.
func draw(points: PackedVector3Array) -> void:
	_mesh.clear_surfaces()
	if points.size() < 2:
		return
	global_transform = Transform3D.IDENTITY
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var eye := camera.global_position if camera != null else Vector3(0.0, 10.0, 10.0)
	var count := points.size()
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for index in range(count):
		var along := float(index) / float(count - 1)
		var tangent := points[mini(index + 1, count - 1)] - points[maxi(index - 1, 0)]
		var side := tangent.cross(eye - points[index])
		side = side.normalized() if side.length_squared() > 0.000001 else Vector3.UP
		var shape := lerpf(1.0, 0.55, along) + 0.9 * exp(-pow((along - 0.9) * 9.0, 2.0))
		shape *= 1.0 + 0.16 * sin(along * 24.0 - _time * 28.0)
		var half := side * thickness * 2.1 * shape * smoothstep(0.0, 0.04, 1.0 - along + 0.02)
		for edge in [-1.0, 1.0]:
			_mesh.surface_set_color(Color.WHITE)
			_mesh.surface_set_uv(Vector2(0.75 + along * 0.25 + _time * 0.0, 0.5 + 0.5 * float(edge)))
			_mesh.surface_add_vertex(points[index] + half * float(edge))
	_mesh.surface_end()
