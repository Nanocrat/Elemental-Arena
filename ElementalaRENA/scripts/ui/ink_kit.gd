class_name InkKit
extends RefCounted
## The brush-and-ink look ("Stillness"): colours, one pigment per fighter, fonts, element seals
## and outlined text. A new fighter needs a line in PIGMENTS and a character in CHARACTERS.

const INK: Color = Color("14171a")
const PAPER: Color = Color("fdfefd")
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

## An element's seal stamp: a worn square of pigment with its character carved out.
static func draw_seal(canvas: CanvasItem, rect: Rect2, id: StringName, color: Color) -> void:
	canvas.draw_colored_polygon(_worn_square(rect.grow(1.5), hash(id)), Color(PAPER, 0.9 * color.a))
	canvas.draw_colored_polygon(_worn_square(rect, hash(id)), color)
	var size := roundi(rect.size.y * 0.8)
	var font := character_font()
	var drop := (font.get_ascent(size) - font.get_descent(size)) * 0.5
	canvas.draw_string(font, Vector2(rect.position.x, rect.get_center().y + drop), CHARACTERS.get(id, ""), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, size,
		Color(carved_on(color), color.a))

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

## A square with soft corners and edges that never printed quite straight.
static func _worn_square(rect: Rect2, seed_value: int) -> PackedVector2Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var points := PackedVector2Array()
	var middle := rect.get_center()
	for step in range(56):
		var way := Vector2.from_angle(step * TAU / 56.0)
		# A superellipse: between a square and a circle.
		var reach := pow(pow(absf(way.x), 16.0) + pow(absf(way.y), 16.0), -1.0 / 16.0)
		points.append(middle + way * reach * rect.size.x * 0.5 * rng.randf_range(0.93, 1.0))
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
