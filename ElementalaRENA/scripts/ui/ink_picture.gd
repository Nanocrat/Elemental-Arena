class_name InkPicture
extends Control
## A map painted on the paper. A new one is painted over the old.

const SHADER: Shader = preload("res://shaders/ink_picture.gdshader")

var picture: Texture2D
var painted: float = 1.0:
	set(value):
		painted = value
		_brush.set_shader_parameter("painted", value)
## Runs off the edges of the control instead of ending in torn strokes.
var full: bool = false:
	set(value):
		full = value
		_brush.set_shader_parameter("full", 1.0 if value else 0.0)
var _brush: ShaderMaterial = ShaderMaterial.new()
var _tween: Tween

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_brush.shader = SHADER
	material = _brush
	resized.connect(func() -> void: _brush.set_shader_parameter("size_px", size))

static func of_map(map: int) -> Texture2D:
	var path := "res://assets/ui/maps/map_%d.png" % map
	return load(path) as Texture2D if ResourceLoader.exists(path) else null

## Shows `texture`, painted over `seconds` (0: at once).
func show_picture(texture: Texture2D, seconds: float, over_old: bool = true) -> void:
	if _tween != null:
		_tween.kill()
	_brush.set_shader_parameter("under", 1.0 if over_old and picture != null and seconds > 0.0 else 0.0)
	if picture != null:
		_brush.set_shader_parameter("before", picture)
	picture = texture
	_brush.set_shader_parameter("picture", texture)
	queue_redraw()
	if seconds <= 0.0:
		painted = 1.0
		return
	painted = 0.0
	_tween = create_tween().set_ignore_time_scale(true)
	_tween.tween_property(self, "painted", 1.0, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.tween_callback(_brush.set_shader_parameter.bind("under", 0.0))

func _draw() -> void:
	if picture != null:
		draw_rect(Rect2(Vector2.ZERO, size), Color.WHITE)
