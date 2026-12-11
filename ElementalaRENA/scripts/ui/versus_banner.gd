class_name VersusBanner
extends Control
## The versus intro before round 1: your side's element emblems on the left, the other side's on
## the right, "VS" between, sliding in over a dark band, then fading out by itself.
## Timed with its own clamped clock: the first frames after a level loads have huge deltas that
## would finish a tween at once.

const SHOW_SECONDS: float = 1.7
const EMBLEM_RADIUS: float = 46.0
const SLIDE_SECONDS: float = 0.35
const FADE_SECONDS: float = 0.3

var _left: Array[StringName] = []
var _right: Array[StringName] = []
var _age: float = 0.0

## `left`/`right`: element ids per fighter on each side.
func setup(left: Array[StringName], right: Array[StringName]) -> void:
	_left = left
	_right = right
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 0.0

func _process(delta: float) -> void:
	_age += minf(delta, 1.0 / 30.0)
	position = Vector2.ZERO
	size = get_viewport_rect().size
	modulate.a = clampf(minf(_age / 0.15, (SHOW_SECONDS - _age) / FADE_SECONDS), 0.0, 1.0)
	if _age >= SHOW_SECONDS:
		queue_free()
	queue_redraw()

## 0 → 1 with a little overshoot (back-out easing).
func _slide() -> float:
	var t := clampf(_age / SLIDE_SECONDS, 0.0, 1.0) - 1.0
	return 1.0 + 2.2 * t * t * t + 1.2 * t * t

func _draw() -> void:
	var middle := size * 0.5
	draw_rect(Rect2(0.0, middle.y - 90.0, size.x, 180.0), Color(0.02, 0.015, 0.04, 0.78))
	_draw_side(_left, -1.0, middle)
	_draw_side(_right, 1.0, middle)
	var font := UiKit.title_font()
	draw_string_outline(font, Vector2(0.0, middle.y + 22.0), "VS", HORIZONTAL_ALIGNMENT_CENTER, size.x, 64, 8, Color(0, 0, 0, 0.9))
	draw_string(font, Vector2(0.0, middle.y + 22.0), "VS", HORIZONTAL_ALIGNMENT_CENTER, size.x, 64, UiKit.ACCENT)

func _draw_side(elements: Array[StringName], side: float, middle: Vector2) -> void:
	var font := UiKit.title_font()
	var spacing := EMBLEM_RADIUS * 2.4
	var offscreen := (1.0 - _slide()) * size.x * 0.5 * side
	for index in range(elements.size()):
		var element_id := elements[index]
		var color := UiKit.element_color(element_id)
		var x := middle.x + side * (150.0 + spacing * index) + offscreen
		var centre := Vector2(x, middle.y - 14.0)
		draw_circle(centre, EMBLEM_RADIUS + 6.0, Color(color, 0.25))
		UiKit.draw_emblem(self, element_id, centre, EMBLEM_RADIUS, color)
		draw_string(font, Vector2(x - 80.0, middle.y + 62.0), String(element_id).to_upper(), HORIZONTAL_ALIGNMENT_CENTER, 160.0, 16, Color(UiKit.TEXT, 0.9))
