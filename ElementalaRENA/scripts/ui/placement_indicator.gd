class_name PlacementIndicator
extends Node3D
## Ground marker shown while holding a placed ability (Stone Wall, Sinkhole, Sunfall...).
## A decal projected onto the terrain, so it bends over slopes, steps and ledges instead of
## floating or clipping (it never paints the fighters: see GroundDecal). Circle, wall bar or line.

const SHAPE_CIRCLE: int = 0
const SHAPE_BAR: int = 1
const SHAPE_LINE: int = 2

static var _textures: Dictionary = {}

var _marker: Decal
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
	_marker = GroundDecal.make(_texture(_shape), _size, Color(color.lightened(0.1), 1.0))
	add_child(_marker)

## The projected marker (tests read its size and colour).
func get_decal() -> Decal:
	return _marker

## Circle and bar sit on the target; a line runs from `origin` toward it.
func place(target: Vector3, origin: Vector3) -> void:
	var facing := target - origin
	facing.y = 0.0
	if facing.length_squared() < 0.01:
		facing = Vector3.FORWARD
	var basis := Basis.looking_at(facing.normalized(), Vector3.UP)
	var lift := Vector3.ZERO   # the decal reaches the ground itself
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
	if _marker != null:
		_marker.modulate.a = 0.85 + 0.15 * sin(_time * 7.0)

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
			# Premultiplied: decals add the emission texture regardless of alpha, so empty texels
			# must be black too or the whole projection box glows.
			image.set_pixel(x, y, Color(alpha, alpha, alpha, alpha))
	var texture := ImageTexture.create_from_image(image)
	_textures[shape] = texture
	return texture
