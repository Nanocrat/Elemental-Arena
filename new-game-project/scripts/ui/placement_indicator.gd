class_name PlacementIndicator
extends Node3D
## Ground marker shown while holding a placed ability (Stone Wall, Sinkhole, Sunfall...).
## A flat marker drawn over the terrain (no depth test, so bumps never hide it). Circle, wall bar or line.

const SHAPE_CIRCLE: int = 0
const SHAPE_BAR: int = 1
const SHAPE_LINE: int = 2

static var _textures: Dictionary = {}

var _marker: MeshInstance3D
var _material: StandardMaterial3D
var _size: Vector2 = Vector2.ONE
var _shape: int = SHAPE_CIRCLE
var _color: Color = Color.WHITE
var _time: float = 0.0

func setup(ability: AbilityDefinition, color: Color) -> void:
	_shape = ability.placement_shape
	_color = color
	top_level = true
	match _shape:
		SHAPE_BAR:
			_size = Vector2(ability.placement_bar_size.x, ability.placement_bar_size.y + 0.4)
		SHAPE_LINE:
			_size = Vector2(ability.placement_radius * 2.0, ability.placement_range)
		_:
			_size = Vector2.ONE * ability.placement_radius * 2.0
	# A flat marker drawn over the ground (never hidden by bumps in the terrain).
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.albedo_texture = _texture(_shape)
	_material.albedo_color = Color(color.lightened(0.1), 1.0)
	_material.no_depth_test = true
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.render_priority = 2
	var quad := QuadMesh.new()
	quad.size = _size
	quad.orientation = PlaneMesh.FACE_Y
	quad.material = _material
	_marker = MeshInstance3D.new()
	_marker.mesh = quad
	_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_marker)

## Circle and bar sit on the target; a line runs from `origin` toward it.
func place(target: Vector3, origin: Vector3) -> void:
	var facing := target - origin
	facing.y = 0.0
	if facing.length_squared() < 0.01:
		facing = Vector3.FORWARD
	var basis := Basis.looking_at(facing.normalized(), Vector3.UP)
	var lift := Vector3.UP * 0.08
	if _shape == SHAPE_LINE:
		var ground_y := origin.y
		var ground := CombatQuery.ground_below(self, origin, null, 2.0, 6.0, 0.2)
		if not ground.is_empty():
			ground_y = (ground.position as Vector3).y
		var start := Vector3(origin.x, ground_y, origin.z)
		global_transform = Transform3D(basis, start + facing.normalized() * _size.y * 0.5 + lift)
	else:
		global_transform = Transform3D(basis, target + lift)

func _process(delta: float) -> void:
	_time += delta
	if _material != null:
		_material.albedo_color.a = 0.85 + 0.15 * sin(_time * 7.0)

static func _texture(shape: int) -> Texture2D:
	if _textures.has(shape):
		return _textures[shape]
	var size := 128
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center := Vector2(size, size) * 0.5
	for y in range(size):
		for x in range(size):
			var alpha := 0.0
			var point := Vector2(x + 0.5, y + 0.5)
			if shape == SHAPE_CIRCLE:
				var distance := point.distance_to(center) / (size * 0.5)
				# Bright rim, soft fill, faint centre dot.
				alpha = clampf(1.0 - absf(distance - 0.92) / 0.08, 0.0, 1.0)
				if distance < 0.88:
					alpha = maxf(alpha, 0.34 + 0.18 * smoothstep(0.3, 0.88, distance))
				if distance < 0.06:
					alpha = 0.9
			else:
				var edge := minf(minf(point.x, size - point.x), minf(point.y, size - point.y)) / (size * 0.5)
				alpha = 1.0 if edge < 0.1 else 0.4
				if shape == SHAPE_LINE and int(point.y / 12.0) % 2 == 0 and edge >= 0.06:
					alpha = 0.55  # banding along the line
			image.set_pixel(x, y, Color(1, 1, 1, alpha))
	var texture := ImageTexture.create_from_image(image)
	_textures[shape] = texture
	return texture
