class_name PlateButton
extends Button
## Menu button in the HUD's tile language: a diamond bullet and serif caps on a dark rounded
## tile; hovered or focused (or always, for call-to-action buttons) it lights up in its accent
## colour (see _draw).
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

## HUD tile look (2026-12-10): a dark translucent rounded tile like the ability slots; lit = a
## brighter tile, a filled accent diamond and a thin accent bar along the bottom that grows
## (as a cooldown bar refills); call-to-action buttons (always_lit) add a hairline outline.
func _draw() -> void:
	var h := size.y
	var font := UiKit.title_font()
	var lit := is_lit()
	var tile := StyleBoxFlat.new()
	tile.bg_color = Color(0.035, 0.035, 0.05, 0.34 + 0.3 * _glow)
	tile.set_corner_radius_all(8)
	tile.anti_aliasing = true
	if always_lit:
		tile.set_border_width_all(1)
		tile.border_color = Color(accent.lightened(0.3), 0.45 + 0.45 * _glow)
	draw_style_box(tile, Rect2(Vector2.ZERO, size))
	var bar_width := (size.x - 28.0) * (0.0 if not always_lit else 0.25) + (size.x - 28.0) * (0.75 if always_lit else 1.0) * _glow
	if bar_width > 0.5:
		draw_rect(Rect2(14.0, h - 4.0, bar_width, 2.0), Color(accent.lightened(0.2), 0.5 + 0.5 * _glow))
	var text_color := Color.WHITE if lit else Color(UiKit.TEXT, 0.72 if not disabled else 0.35)
	var baseline := h * 0.5 + font_size * 0.34
	var bullet_x := 14.0
	var text_x := bullet_x + 20.0
	var text_width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var width := size.x - text_x - 8.0
	if centered:
		text_x = (size.x - text_width) * 0.5 + 10.0
		bullet_x = text_x - 20.0
		width = text_width + 4.0
	_diamond(Vector2(bullet_x + 5.0, h * 0.5 - 1.0), 4.5, lit)
	draw_string(font, Vector2(text_x, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, width, font_size, text_color)

func _diamond(center: Vector2, radius: float, filled: bool) -> void:
	var points := PackedVector2Array([center + Vector2(0, -radius), center + Vector2(radius, 0), center + Vector2(0, radius), center + Vector2(-radius, 0)])
	if filled:
		draw_colored_polygon(points, accent.lightened(0.35))
	points.append(points[0])
	draw_polyline(points, accent.lightened(0.35) if filled else Color(UiKit.TEXT_DIM, 0.7), 1.2, true)

## A rectangle with pointed left and right ends.
static func _hex(rect: Rect2, point: float) -> PackedVector2Array:
	var p := rect.position
	var s := rect.size
	return PackedVector2Array([p + Vector2(point, 0), p + Vector2(s.x - point, 0), p + Vector2(s.x, s.y * 0.5),
		p + Vector2(s.x - point, s.y), p + Vector2(point, s.y), p + Vector2(0, s.y * 0.5)])
