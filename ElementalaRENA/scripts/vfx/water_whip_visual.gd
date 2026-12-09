class_name WaterWhipVisual
extends MeshInstance3D
## A tapered, glowing tube of water drawn through a list of points (rebuilt every frame).
## A brighter thin core runs inside a translucent outer skin, so it reads as moving water.

const SIDES: int = 7

var thickness: float = 0.09
var _mesh := ImmediateMesh.new()
var _skin: StandardMaterial3D
var _core: StandardMaterial3D
var _time: float = 0.0

func _init(color: Color = Color(0.2, 0.7, 1.0), whip_thickness: float = 0.09) -> void:
	thickness = whip_thickness
	mesh = _mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_level = true
	_skin = Vfx.glow_material(Color(color.r, color.g, color.b, 0.55), 1.3)
	_core = Vfx.glow_material(Color(color.lightened(0.55), 0.9), 2.2)
	_core.blend_mode = BaseMaterial3D.BLEND_MODE_ADD

func _process(delta: float) -> void:
	_time += delta

## Points run from the hand (index 0) to the tip.
func draw(points: PackedVector3Array) -> void:
	_mesh.clear_surfaces()
	if points.size() < 2:
		return
	global_transform = Transform3D.IDENTITY
	_tube(points, thickness, _skin, true)
	_tube(points, thickness * 0.42, _core, false)

func _tube(points: PackedVector3Array, radius: float, material: Material, ripple: bool) -> void:
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, material)
	var count := points.size()
	var rings: Array[PackedVector3Array] = []
	var reference := Vector3.UP
	for index in range(count):
		var along := float(index) / float(count - 1)
		var tangent := (points[mini(index + 1, count - 1)] - points[maxi(index - 1, 0)]).normalized()
		if tangent.is_zero_approx():
			tangent = Vector3.FORWARD
		if absf(tangent.dot(reference)) > 0.95:
			reference = Vector3.RIGHT
		var side := tangent.cross(reference).normalized()
		var up := side.cross(tangent).normalized()
		reference = up
		# Thick at the hand, a small bulb near the tip, and a ripple travelling outward.
		var taper := lerpf(1.0, 0.45, along) + 0.35 * exp(-pow((along - 0.93) * 12.0, 2.0))
		var wave := 1.0 + (0.18 * sin(along * 26.0 - _time * 30.0) if ripple else 0.0)
		var ring := PackedVector3Array()
		for corner in range(SIDES):
			var angle := TAU * float(corner) / float(SIDES)
			ring.append(points[index] + (side * cos(angle) + up * sin(angle)) * radius * taper * wave)
		rings.append(ring)
	for index in range(count - 1):
		for corner in range(SIDES):
			var next := (corner + 1) % SIDES
			var a := rings[index][corner]
			var b := rings[index][next]
			var c := rings[index + 1][corner]
			var d := rings[index + 1][next]
			_mesh.surface_add_vertex(a)
			_mesh.surface_add_vertex(c)
			_mesh.surface_add_vertex(b)
			_mesh.surface_add_vertex(b)
			_mesh.surface_add_vertex(c)
			_mesh.surface_add_vertex(d)
	_mesh.surface_end()
