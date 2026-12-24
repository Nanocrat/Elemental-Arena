class_name InkSlider
extends HSlider
## A slider painted as a stroke on a thin line, ending in a drop of ink.

var _stroke: InkBar
var _shown: float = 0.0
var _lit: float = 0.0

func _init() -> void:
	custom_minimum_size = Vector2(230.0, 26.0)
	focus_mode = Control.FOCUS_ALL
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var empty := StyleBoxEmpty.new()
	for part in ["slider", "grabber_area", "grabber_area_highlight"]:
		add_theme_stylebox_override(part, empty)
	var nothing := ImageTexture.create_from_image(Image.create_empty(18, 18, false, Image.FORMAT_RGBA8))
	for part in ["grabber", "grabber_highlight", "grabber_disabled"]:
		add_theme_icon_override(part, nothing)
	_stroke = InkBar.new()
	_stroke.track = 0.0
	_stroke.wet = 0.6
	_stroke.show_behind_parent = true
	add_child(_stroke)

## [row, slider]: name, slider and the value as text.
static func row(caption: String, minimum: float, maximum: float, by: float, start: float, format: String) -> Array:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	line.custom_minimum_size.y = 40.0
	var name_label := InkKit.label(caption, 17)
	name_label.custom_minimum_size.x = 228.0
	line.add_child(name_label)
	var slider := InkSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = by
	slider.value = start
	slider._shown = slider.ratio
	line.add_child(slider)
	var value_label := InkKit.label(format % start, 17)
	value_label.custom_minimum_size.x = 60.0
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(value_label)
	slider.value_changed.connect(func(new_value: float) -> void: value_label.text = format % new_value)
	return [line, slider]

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_shown = lerpf(_shown, ratio, 1.0 - exp(-delta * 22.0))
	_lit = move_toward(_lit, 1.0 if has_focus() else 0.0, delta * 7.0)
	var tall := 15.0 + 3.0 * _lit
	_stroke.size = Vector2(size.x - 18.0, tall)
	_stroke.position = Vector2(4.0, (size.y - tall) * 0.5)
	_stroke.show_values(_shown, 0.0, 0.0, InkKit.INK)
	queue_redraw()

func _draw() -> void:
	var y := size.y * 0.5
	var x := 6.0 + (size.x - 18.0) * _shown
	draw_line(Vector2(6.0, y), Vector2(size.x - 6.0, y), Color(InkKit.INK, 0.35), 1.5, true)
	draw_circle(Vector2(x, y), 9.0 + 2.0 * _lit, InkKit.GROUND, true, -1.0, true)
	draw_circle(Vector2(x, y), 7.0 + 1.5 * _lit, InkKit.INK.lerp(InkKit.SEAL, _lit), true, -1.0, true)
