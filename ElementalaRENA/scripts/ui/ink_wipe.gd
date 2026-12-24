class_name InkWipe
extends ColorRect
## Lays paper over the whole screen in broad brush strokes (`cover`) and takes it off again
## (`clear`). The way into and out of a match.

const SHADER: Shader = preload("res://shaders/ink_wipe.gdshader")

var _brush: ShaderMaterial = ShaderMaterial.new()

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_brush.shader = SHADER
	material = _brush
	resized.connect(func() -> void: _brush.set_shader_parameter("size_px", size))

## Both return their tween, to await.
func cover(seconds: float, pigment: Color) -> Tween:
	_brush.set_shader_parameter("pigment", pigment)
	_brush.set_shader_parameter("cleared", 0.0)
	return _run("covered", seconds)

func clear(seconds: float) -> Tween:
	return _run("cleared", seconds)

func _run(what: String, seconds: float) -> Tween:
	_brush.set_shader_parameter(what, 0.0)
	var tween := create_tween().set_ignore_time_scale(true)
	tween.tween_property(_brush, "shader_parameter/" + what, 1.0, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return tween
