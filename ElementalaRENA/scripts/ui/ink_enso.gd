class_name InkEnso
extends Control
## The brush circle behind the chosen fighter. `paint` sweeps a new one round.

const SHADER: Shader = preload("res://shaders/ink_enso.gdshader")

var _brush: ShaderMaterial = ShaderMaterial.new()
var _tween: Tween

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_brush.shader = SHADER
	material = _brush
	resized.connect(func() -> void:
		pivot_offset = size * 0.5
		_brush.set_shader_parameter("size_px", size.x))

func paint(pigment: Color, seconds: float = 0.75) -> void:
	if _tween != null:
		_tween.kill()
	_brush.set_shader_parameter("pigment", pigment)
	_brush.set_shader_parameter("stroke_seed", float(randi() % 12))
	_brush.set_shader_parameter("painted", 0.0)
	_tween = create_tween().set_ignore_time_scale(true)
	_tween.tween_property(_brush, "shader_parameter/painted", 1.0, seconds).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color.WHITE)
