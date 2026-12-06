class_name UiKit
extends RefCounted
## Shared look for menus and overlays, built in code so every screen matches.

const PANEL_COLOR: Color = Color(0.06, 0.07, 0.1, 0.88)
const ACCENT: Color = Color(1.0, 0.78, 0.4)

static func label(text: String, size: int = 18, color: Color = Color.WHITE, outline: int = 6) -> Label:
	var result := Label.new()
	result.text = text
	result.add_theme_font_size_override("font_size", size)
	result.add_theme_color_override("font_color", color)
	result.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	result.add_theme_constant_override("outline_size", outline)
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result

static func box_style(color: Color, radius: int = 6, border: Color = Color.TRANSPARENT, border_width: int = 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.border_color = border
	style.set_border_width_all(border_width)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style

static func button(text: String, accent: Color = ACCENT, size: int = 22) -> Button:
	var result := Button.new()
	result.text = text
	result.focus_mode = Control.FOCUS_ALL
	result.add_theme_font_size_override("font_size", size)
	result.add_theme_color_override("font_color", Color(0.92, 0.92, 0.95))
	result.add_theme_color_override("font_hover_color", Color.WHITE)
	result.add_theme_color_override("font_focus_color", Color.WHITE)
	result.add_theme_stylebox_override("normal", box_style(Color(0.12, 0.13, 0.18, 0.92), 6, Color(accent, 0.35), 2))
	result.add_theme_stylebox_override("hover", box_style(Color(0.18, 0.19, 0.26, 0.95), 6, accent, 2))
	result.add_theme_stylebox_override("focus", box_style(Color(0.18, 0.19, 0.26, 0.0), 6, accent, 3))
	result.add_theme_stylebox_override("pressed", box_style(Color(accent.darkened(0.55), 0.95), 6, accent, 2))
	result.pressed.connect(func() -> void: Sound.play(&"ui_click"))
	result.mouse_entered.connect(func() -> void: Sound.play(&"ui_hover", null, -6.0, 0.0))
	result.focus_entered.connect(func() -> void: Sound.play(&"ui_hover", null, -6.0, 0.0))
	return result

static func panel(min_width: float = 0.0) -> PanelContainer:
	var result := PanelContainer.new()
	var style := box_style(PANEL_COLOR, 10, Color(1, 1, 1, 0.08), 1)
	style.content_margin_left = 28
	style.content_margin_right = 28
	style.content_margin_top = 22
	style.content_margin_bottom = 22
	result.add_theme_stylebox_override("panel", style)
	result.custom_minimum_size.x = min_width
	return result

static func slider_row(title: String, minimum: float, maximum: float, step: float, value: float, format: String) -> Array:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var name_label := label(title, 18)
	name_label.custom_minimum_size.x = 230
	row.add_child(name_label)
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = step
	slider.value = value
	slider.custom_minimum_size = Vector2(260, 24)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.focus_mode = Control.FOCUS_ALL
	row.add_child(slider)
	var value_label := label(format % value, 18, ACCENT)
	value_label.custom_minimum_size.x = 70
	row.add_child(value_label)
	slider.value_changed.connect(func(new_value: float) -> void: value_label.text = format % new_value)
	return [row, slider]
