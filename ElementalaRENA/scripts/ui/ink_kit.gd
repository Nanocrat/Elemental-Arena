class_name InkKit
extends RefCounted
## The brush-and-ink look ("Stillness"): colours, one pigment per fighter, fonts, element seals
## and outlined text. A new fighter needs a line in PIGMENTS and a character in CHARACTERS.

const INK: Color = Color("14171a")
const PAPER: Color = Color("fdfefd")
## The menus' sheet of paper, a little warmer than the lettering's edge.
const GROUND: Color = Color("fbfaf6")
## Red is for warnings only.
const SEAL: Color = Color("b3202a")
## The pale wash of a recovering ability and of health just lost.
const WASH: Color = Color("aeb8b8")
const PIGMENTS: Dictionary = {&"fire": Color("e8391b"), &"water": Color("1e6fd0"), &"earth": Color("a8691c"), &"air": Color("4db8b4"),
	&"lightning": Color("efae00"), &"shadow": Color("6a2bb5"), &"steel": Color("6d7f90")}
## For a second fighter with the same element.
const SPARES: Array[Color] = [Color("c23a74"), Color("0f7f86"), Color("4a5bc4"), Color("8b4a2b")]
## One character per element, carved into its seal.
const CHARACTERS: Dictionary = {&"fire": "火", &"water": "水", &"earth": "土", &"air": "風", &"lightning": "雷", &"shadow": "影", &"steel": "鋼"}

static var _title: Font
static var _body: Font
static var _character: Font
static var _theme: Theme

static func pigment(id: StringName) -> Color:
	return PIGMENTS.get(id, INK)

## One pigment per fighter, no two alike while spares last: whoever comes later takes the spare.
static func assign_pigments(ids: Array[StringName]) -> Array[Color]:
	var result: Array[Color] = []
	for id in ids:
		var color := pigment(id)
		if result.has(color):
			for spare in SPARES:
				if not result.has(spare):
					color = spare
					break
		result.append(color)
	return result

## Protest Revolution, a dry brush: element names, big numbers and headlines.
static func title_font() -> Font:
	if _title == null:
		_title = _with_fallback("res://assets/ui/fonts/ProtestRevolution-Regular.ttf")
	return _title

## Yusei Magic, a soft pen: everything small.
static func body_font() -> Font:
	if _body == null:
		_body = _with_fallback("res://assets/ui/fonts/YuseiMagic-Regular.ttf")
	return _body

## Yuji Boku, a calligrapher's brush: the elements' characters.
static func character_font() -> Font:
	if _character == null:
		_character = load("res://assets/ui/fonts/YujiBoku-Regular.ttf") as Font
	return _character

## Player names can hold any letters, so both faces fall back to the system's fonts.
static func _with_fallback(path: String) -> Font:
	var font := FontVariation.new()
	font.base_font = load(path) as Font
	font.fallbacks = [UiKit.body_font()]
	return font

## What to write in on top of a pigment: only the darkest take paper.
static func carved_on(color: Color) -> Color:
	return INK if color.get_luminance() > 0.35 else PAPER

## Words on a broad stroke of `color` in the menus: paper on all but the palest pigments.
static func lettering_on(color: Color) -> Color:
	return INK if color.get_luminance() > 0.5 else PAPER

## An element's seal stamp: a worn square of pigment with its character carved out.
static func draw_seal(canvas: CanvasItem, rect: Rect2, id: StringName, color: Color) -> void:
	draw_stamp(canvas, rect, hash(id), color)
	var size := roundi(rect.size.y * 0.8)
	var font := character_font()
	var drop := (font.get_ascent(size) - font.get_descent(size)) * 0.5
	canvas.draw_string(font, Vector2(rect.position.x, rect.get_center().y + drop), CHARACTERS.get(id, ""), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, size,
		Color(carved_on(color), color.a))

## A worn block of pigment with a paper edge: the ground of a seal.
static func draw_stamp(canvas: CanvasItem, rect: Rect2, seed_value: int, color: Color) -> void:
	canvas.draw_colored_polygon(_worn_block(rect.grow(1.5), seed_value), Color(PAPER, 0.9 * color.a))
	canvas.draw_colored_polygon(_worn_block(rect, seed_value), color)

## One quick flick of the brush: lands wide at `from`, lifts off to a point at `to`.
static func flick(canvas: CanvasItem, from: Vector2, to: Vector2, width: float, color: Color, bow: float = 0.0) -> void:
	for layer in [[1.6, Color(PAPER, 0.9 * color.a)], [0.0, color]]:
		var upper := PackedVector2Array()
		var lower := PackedVector2Array()
		var side := (to - from).orthogonal().normalized()
		for step in range(13):
			var t := step / 12.0
			var middle := from.lerp(to, t) + side * bow * sin(t * PI)
			var half := width * 0.5 * minf(sqrt(t * 7.0 + 0.12), 1.0) * lerpf(1.0, 0.22, t * t) + float(layer[0])
			upper.append(middle + side * half)
			lower.append(middle - side * half)
		lower.reverse()
		canvas.draw_colored_polygon(upper + lower, layer[1])

## A block with soft corners and edges that never printed quite straight.
static func _worn_block(rect: Rect2, seed_value: int) -> PackedVector2Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var points := PackedVector2Array()
	var middle := rect.get_center()
	for step in range(56):
		var way := Vector2.from_angle(step * TAU / 56.0)
		# A superellipse: between a square and a circle.
		var reach := pow(pow(absf(way.x), 16.0) + pow(absf(way.y), 16.0), -1.0 / 16.0)
		points.append(middle + way * reach * rect.size * 0.5 * rng.randf_range(0.93, 1.0))
	return points

## Width of the paper edge around lettering of this size.
static func outline(size: int) -> int:
	return roundi(size * 0.2) + 6

## `value`, shortened with "…" until it is at most `width` wide.
static func fit(value: String, font: Font, size: int, width: float) -> String:
	if font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= width:
		return value
	for length in range(value.length() - 1, 0, -1):
		var shorter := value.left(length).strip_edges() + "…"
		if font.get_string_size(shorter, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= width:
			return shorter
	return "…"

## Ink lettering with a paper outline, readable on dark and light ground.
static func text(canvas: CanvasItem, at: Vector2, value: String, size: int, title: bool = false, width: float = -1.0,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, color: Color = INK) -> void:
	var font := title_font() if title else body_font()
	canvas.draw_string_outline(font, at, value, align, width, size, outline(size), Color(PAPER, color.a))
	canvas.draw_string(font, at, value, align, width, size, color)

## Plain ink on paper, for the menus (no edge: the paper is already there).
static func label(value: String, size: int = 16, title: bool = false, color: Color = INK) -> Label:
	var result := Label.new()
	result.text = value
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result.add_theme_font_override("font", title_font() if title else body_font())
	result.add_theme_font_size_override("font_size", size)
	result.add_theme_color_override("font_color", color)
	return result

## The same, wrapped to `width`.
static func paragraph(value: String, size: int, width: float, color: Color = INK) -> Label:
	var result := label(value, size, false, color)
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result.custom_minimum_size.x = width
	result.size.x = width
	result.add_theme_constant_override("line_spacing", 4)
	return result

## Theme for the root of every menu and overlay.
static func theme() -> Theme:
	if _theme != null:
		return _theme
	_theme = Theme.new()
	_theme.default_font = body_font()
	_theme.default_font_size = 16
	for type in ["Label", "LineEdit", "CheckBox", "Button", "OptionButton", "PopupMenu", "TooltipLabel"]:
		for kind in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
			_theme.set_color(kind, type, INK)
	_theme.set_color("font_placeholder_color", "LineEdit", Color(INK, 0.45))
	_theme.set_color("font_uneditable_color", "LineEdit", Color(INK, 0.6))
	_theme.set_color("font_selected_color", "LineEdit", INK)
	_theme.set_color("caret_color", "LineEdit", SEAL)
	_theme.set_color("selection_color", "LineEdit", Color(WASH, 0.8))
	_theme.set_stylebox("normal", "LineEdit", _underlined(2, Color(INK, 0.45)))
	_theme.set_stylebox("focus", "LineEdit", _underlined(4, INK))
	for part in ["scroll", "scroll_focus"]:
		_theme.set_stylebox(part, "VScrollBar", _flat(Color(WASH, 0.35), 3))
	for part in ["grabber", "grabber_highlight", "grabber_pressed"]:
		_theme.set_stylebox(part, "VScrollBar", _flat(INK, 3))
	for type in ["Button", "OptionButton"]:
		_theme.set_stylebox("normal", type, _flat(Color(WASH, 0.35), 4))
		_theme.set_stylebox("hover", type, _flat(Color(WASH, 0.7), 4))
		_theme.set_stylebox("pressed", type, _flat(WASH, 4))
		var ring := _flat(Color.TRANSPARENT, 4)
		ring.border_color = INK
		ring.set_border_width_all(2)
		_theme.set_stylebox("focus", type, ring)
	_theme.set_stylebox("panel", "PopupMenu", _flat(GROUND, 4))
	_theme.set_stylebox("hover", "PopupMenu", _flat(WASH, 4))
	_theme.set_stylebox("panel", "TooltipPanel", _flat(GROUND, 4))
	return _theme

## A small sheet of paper for panels over the game.
static func sheet() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", sheet_style())
	panel.theme = theme()
	return panel

static func sheet_style() -> StyleBoxFlat:
	var box := _flat(Color(GROUND, 0.92), 3)
	box.set_content_margin_all(14.0)
	box.border_width_left = 5
	box.border_color = INK
	return box

static func _flat(color: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(5.0)
	return box

static func _underlined(width: int, color: Color) -> StyleBoxFlat:
	var box := _flat(Color(WASH, 0.18), 2)
	box.border_width_bottom = width
	box.border_color = color
	box.set_content_margin_all(6.0)
	return box
