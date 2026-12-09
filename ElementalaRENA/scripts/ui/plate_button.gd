class_name PlateButton
extends Button
## Menu button from the owner's concept: a diamond bullet and serif caps; when hovered or
## focused (or always, for call-to-action buttons) it sits on an angled, glowing plate.
## The text is drawn here, so `text` stays the real button text for code and tests.

## Plate and bullet colour. Element select swaps it live.
var accent: Color = UiKit.CRIMSON:
	set(value):
		accent = value
		queue_redraw()
## Always show the plate (SELECT / FIGHT); otherwise only when highlighted.
var always_lit: bool = false
## Centre the text (call-to-action buttons) instead of leaving it after the bullet.
var centered: bool = false
var font_size: int = 22

var _glow: float = 0.0
var _drawn_text: String = ""

func _init(label_text: String = "", plate_accent: Color = UiKit.CRIMSON, text_size: int = 22, lit: bool = false) -> void:
	text = label_text
	accent = plate_accent
	font_size = text_size
	always_lit = lit
	centered = lit
	focus_mode = Control.FOCUS_ALL
	flat = true
	custom_minimum_size = Vector2(300, 46)
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(state, empty)
	for color_name in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color", "font_disabled_color"]:
		add_theme_color_override(color_name, Color.TRANSPARENT)
	pressed.connect(func() -> void: Sound.play(&"ui_click"))
	mouse_entered.connect(func() -> void:
		Sound.play(&"ui_hover", null, -6.0, 0.0)
		grab_focus())
	focus_entered.connect(func() -> void: Sound.play(&"ui_hover", null, -6.0, 0.0))

func is_lit() -> bool:
	return always_lit or has_focus() or is_hovered()

func _process(delta: float) -> void:
	if text != _drawn_text:
		_drawn_text = text
		queue_redraw()
	var target := 1.0 if is_lit() else 0.0
	if not is_equal_approx(_glow, target):
		_glow = move_toward(_glow, target, delta * 7.0)
		queue_redraw()

func _draw() -> void:
	var h := size.y
	var point := h * 0.42
	if _glow > 0.01:
		var plate := _hex(Rect2(Vector2.ZERO, size), point)
		var halo := _hex(Rect2(Vector2(-4, -4), size + Vector2(8, 8)), point + 3.0)
		draw_colored_polygon(halo, Color(accent, 0.16 * _glow))
		draw_colored_polygon(plate, Color(UiKit.plate_fill(accent), 0.92 * _glow))
		# Brighter band through the middle reads as the concept's lit plate.
		var band := _hex(Rect2(Vector2(point * 0.6, h * 0.3), Vector2(size.x - point * 1.2, h * 0.4)), h * 0.2)
		draw_colored_polygon(band, Color(accent, 0.18 * _glow))
		plate.append(plate[0])
		draw_polyline(plate, Color(accent.lightened(0.25), _glow), 2.0, true)
	var font := UiKit.title_font()
	var text_color := Color.WHITE if is_lit() else Color(UiKit.TEXT, 0.82 if not disabled else 0.35)
	var baseline := h * 0.5 + font_size * 0.36
	var bullet_x := point + 6.0
	var text_x := bullet_x + 26.0
	var width := size.x - text_x - point
	if centered:
		var text_width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		text_x = (size.x - text_width) * 0.5 + 14.0
		bullet_x = text_x - 26.0
		width = text_width + 4.0
	_diamond(Vector2(bullet_x + 8.0, h * 0.5), 7.0, is_lit())
	draw_string_outline(font, Vector2(text_x, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, width, font_size, 4, Color(0, 0, 0, 0.6))
	draw_string(font, Vector2(text_x, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, width, font_size, text_color)

func _diamond(center: Vector2, radius: float, filled: bool) -> void:
	var points := PackedVector2Array([center + Vector2(0, -radius), center + Vector2(radius, 0), center + Vector2(0, radius), center + Vector2(-radius, 0)])
	if filled:
		draw_colored_polygon(points, Color(Color.WHITE, 0.95))
	points.append(points[0])
	draw_polyline(points, Color.WHITE if filled else Color(UiKit.TEXT_DIM, 0.8), 1.5, true)

## A rectangle with pointed left and right ends.
static func _hex(rect: Rect2, point: float) -> PackedVector2Array:
	var p := rect.position
	var s := rect.size
	return PackedVector2Array([p + Vector2(point, 0), p + Vector2(s.x - point, 0), p + Vector2(s.x, s.y * 0.5),
		p + Vector2(s.x - point, s.y), p + Vector2(point, s.y), p + Vector2(0, s.y * 0.5)])
