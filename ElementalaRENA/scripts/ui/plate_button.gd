class_name PlateButton
extends Button
## A word in ink. Focused, hovered or chosen, a brush stroke in its accent is painted behind it;
## left, the stroke dries away. The words are drawn here, so `text` stays the real button text
## for code and tests.

const PAINT_SECONDS: float = 0.20
const DRY_SECONDS: float = 0.28
## From the left edge to the first letter; the stroke starts further out.
const INSET: float = 18.0

## The stroke's colour. Screens swap it live.
var accent: Color = InkKit.INK:
	set(value):
		accent = value
		queue_redraw()
## The pick of a group: keeps its stroke without focus.
var chosen: bool = false:
	set(value):
		chosen = value
		queue_redraw()
var centered: bool = false
var font_size: int = 26
var title: bool = true
## Off for lists where moving the mouse across must not change anything: hovering then only
## hints at the stroke.
var hover_focuses: bool = true

var _stroke: InkBar
var _painted: float = 0.0
var _dried: float = 0.0
var _lit: float = 0.0
var _hint: float = 0.0
var _press: float = 0.0
var _drawn_text: String = ""

func _init(label_text: String = "", text_size: int = 26, stroke_accent: Color = InkKit.INK) -> void:
	text = label_text
	accent = stroke_accent
	font_size = text_size
	focus_mode = Control.FOCUS_ALL
	flat = true
	clip_text = true   # its width comes from _least_size, not from the hidden text
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	silence(self)
	_drawn_text = label_text
	ready.connect(func() -> void: custom_minimum_size = _least_size())
	_stroke = InkBar.new()
	_stroke.track = 0.0
	_stroke.wet = 1.0
	_stroke.stroke_seed = absi(hash(label_text)) % 40
	_stroke.show_behind_parent = true
	_stroke.visible = false
	add_child(_stroke)
	pressed.connect(func() -> void:
		_press = 1.0
		Sound.play(&"ui_click"))
	mouse_entered.connect(func() -> void:
		if disabled:
			return
		Sound.play(&"ui_hover", null, -6.0, 0.0)
		if hover_focuses:
			grab_focus())
	focus_entered.connect(func() -> void: Sound.play(&"ui_hover", null, -6.0, 0.0))

## Takes away a button's own look: it draws itself.
static func silence(button: Button) -> void:
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		button.add_theme_stylebox_override(state, empty)
	for color_name in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color", "font_disabled_color"]:
		button.add_theme_color_override(color_name, Color.TRANSPARENT)

func font() -> Font:
	return InkKit.title_font() if title else InkKit.body_font()

func words_width() -> float:
	return font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x

func _least_size() -> Vector2:
	return Vector2(words_width() + INSET * 2.0, font_size * 1.55)

func is_lit() -> bool:
	return not disabled and (chosen or has_focus())

func _process(delta: float) -> void:
	var step := delta / maxf(Engine.time_scale, 0.01)
	if text != _drawn_text:
		_drawn_text = text
		custom_minimum_size = _least_size()
		queue_redraw()
	var lit := is_lit()
	var hint := 1.0 if is_hovered() and not lit and not disabled else 0.0
	var before := [_painted, _dried, _lit, _hint, _press]
	if lit:
		if _dried > 0.0 or _painted <= 0.0:
			_painted = 0.0
			_dried = 0.0
		_painted = minf(_painted + step / PAINT_SECONDS, 1.0)
	elif _painted > 0.0:
		_dried = minf(_dried + step / DRY_SECONDS, 1.0)
		if _dried >= 1.0:
			_painted = 0.0
	_lit = move_toward(_lit, 1.0 if lit else 0.0, step / 0.14)
	_hint = move_toward(_hint, hint, step / 0.14)
	_press = maxf(_press - step * 5.0, 0.0)
	if before != [_painted, _dried, _lit, _hint, _press]:
		_fit_stroke()
		queue_redraw()

func _fit_stroke() -> void:
	_stroke.visible = _painted > 0.0
	if not _stroke.visible:
		return
	var width := minf(words_width() + 62.0, size.x + 40.0)
	var left := (size.x - width) * 0.5 if centered else INSET - 26.0
	var tall := font_size * 1.72 * (1.0 - 0.10 * _press)
	_stroke.size = Vector2(width, tall)
	_stroke.position = Vector2(left, (size.y - tall) * 0.5)
	_stroke.dried = _dried
	_stroke.show_values(1.0 - pow(1.0 - _painted, 3.0), 0.0, 0.0, accent)

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _stroke != null:
		_fit_stroke()

func _draw() -> void:
	var color := InkKit.INK.lerp(InkKit.lettering_on(accent), _lit)
	if disabled:
		color = Color(InkKit.INK, 0.35)
	var x := (size.x - words_width()) * 0.5 if centered else INSET + 4.0 * _lit
	var base := size.y * 0.5 + font_size * 0.34 + _press * 1.5
	if _hint > 0.0:
		InkKit.flick(self, Vector2(x, base + 6.0), Vector2(x + words_width() * _hint + 6.0, base + 5.0), 4.0, Color(InkKit.WASH, _hint))
	draw_string(font(), Vector2(x, base), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
