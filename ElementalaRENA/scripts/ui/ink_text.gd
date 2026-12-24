class_name InkText
extends Label
## Headline lettering in ink with a paper edge. It can write itself, land like a stamp and dry
## away. Runs in real time, so a K.O. in slow motion still lands hard.

const SHADER: Shader = preload("res://shaders/ink_text.gdshader")

var written: float = 1.0:
	set(value):
		written = value
		_brush.set_shader_parameter("written", value)
var dried: float = 0.0:
	set(value):
		dried = value
		_brush.set_shader_parameter("dried", value)
var _brush: ShaderMaterial = ShaderMaterial.new()
var _tween: Tween

func _init(title: bool, font_size: int, color: Color = InkKit.INK) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_brush.shader = SHADER
	material = _brush
	add_theme_font_override("font", InkKit.title_font() if title else InkKit.body_font())
	add_theme_color_override("font_outline_color", InkKit.PAPER)
	add_theme_constant_override("line_spacing", 0)
	say("", font_size, color)
	resized.connect(_fit_brush)

func say(value: String, font_size: int, color: Color) -> void:
	text = value
	add_theme_font_size_override("font_size", font_size)
	add_theme_constant_override("outline_size", InkKit.outline(font_size))
	add_theme_color_override("font_color", color)
	_fit_brush()

func text_width() -> float:
	return get_theme_font("font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, get_theme_font_size("font_size")).x

## Written from left to right.
func write(seconds: float, delay: float = 0.0) -> void:
	_start()
	written = 0.0
	_tween.tween_property(self, "written", 1.0, seconds).set_delay(delay)

## Comes down like a stamp: `landed` runs as it hits.
func slam(seconds: float, delay: float = 0.0, landed: Callable = Callable()) -> void:
	_start()
	scale = Vector2.ONE * 2.6
	modulate.a = 0.0
	_tween.tween_property(self, "scale", Vector2.ONE * 0.94, seconds).set_delay(delay).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tween.parallel().tween_property(self, "modulate:a", 1.0, seconds * 0.6).set_delay(delay)
	if landed.is_valid():
		_tween.tween_callback(landed)
	_tween.tween_property(self, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func dry(seconds: float) -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_ignore_time_scale(true)
	_tween.tween_property(self, "dried", 1.0, seconds)

func _start() -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_ignore_time_scale(true)
	_fit_brush()   # `text` may have been set directly
	written = 1.0
	dried = 0.0
	scale = Vector2.ONE
	modulate.a = 1.0

func _fit_brush() -> void:
	var width := text_width()
	var start := (size.x - width) * 0.5
	if horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT:
		start = 0.0
	elif horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT:
		start = size.x - width
	pivot_offset = Vector2(start + width * 0.5, size.y * 0.5)
	_brush.set_shader_parameter("span", Vector2(start, start + width))
	_brush.set_shader_parameter("height", maxf(size.y, 1.0))
