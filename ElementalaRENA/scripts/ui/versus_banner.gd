class_name VersusBanner
extends Control
## The versus intro before round 1: a broad stroke of paper is painted across the screen, your
## side's element seals are stamped onto it one by one, "against" is written, the other side's
## follow, and it all dries away.
## Timed with its own clamped clock: the first frames after a level loads have huge deltas that
## would finish a tween at once.

const SHOW_SECONDS: float = 2.3
const SEAL: float = 84.0
const BAND_HEIGHT: float = 210.0
const PAINT_SECONDS: float = 0.4
const DRY_SECONDS: float = 0.45
## When each side's first seal comes down, the time between seals, and how long one takes to fall.
const LEFT_AT: float = 0.3
const RIGHT_AT: float = 0.8
const BETWEEN: float = 0.1
const FALL: float = 0.13

var _left: Array[StringName] = []
var _right: Array[StringName] = []
## In the same order, the colours their plates have.
var _left_colors: Array[Color] = []
var _right_colors: Array[Color] = []
var _age: float = 0.0
var _landed: int = 0
## The whole sheet jolts a little when a seal hits it.
var _jolt: float = 0.0
var _band: InkBar
var _against: InkText

## `left`/`right`: element ids per fighter on each side, with their colours in the HUD.
func setup(left: Array[StringName], right: Array[StringName], left_colors: Array[Color], right_colors: Array[Color]) -> void:
	_left = left
	_right = right
	_left_colors = left_colors
	_right_colors = right_colors
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_band = InkBar.new()
	_band.track = 0.0
	_band.show_behind_parent = true
	add_child(_band)
	_against = InkText.new(true, 32)
	_against.text = "against"
	add_child(_against)

func _process(delta: float) -> void:
	var step := minf(delta, 1.0 / 30.0)
	_age += step
	_jolt = move_toward(_jolt, 0.0, step * 40.0)
	position = Vector2(0.0, _jolt * sin(_age * 90.0))
	size = get_viewport_rect().size
	if _age >= SHOW_SECONDS:
		queue_free()
	var drying := clampf((_age - SHOW_SECONDS + DRY_SECONDS) / DRY_SECONDS, 0.0, 1.0)
	_band.size = Vector2(size.x + 120.0, BAND_HEIGHT)
	_band.position = Vector2(-60.0, size.y * 0.5 - BAND_HEIGHT * 0.5)
	_band.show_values(1.0 - pow(1.0 - clampf(_age / PAINT_SECONDS, 0.03, 1.0), 2.0), 0.0, 0.0, InkKit.PAPER)
	_band.dried = drying
	_against.size = Vector2(240.0, 60.0)
	_against.position = size * 0.5 - Vector2(120.0, 30.0)
	_against.written = clampf((_age - RIGHT_AT + 0.28) / 0.25, 0.0, 1.0)
	_against.dried = drying
	var landed := 0
	for side in [[_left.size(), LEFT_AT], [_right.size(), RIGHT_AT]]:
		for index in range(side[0]):
			landed += int(_fall(side[1], index) >= 1.0)
	if landed > _landed:
		_jolt = 5.0
	_landed = landed
	queue_redraw()

## From 0 (still in the air) to 1 (stamped) for the seal `index` places out from the middle.
func _fall(side_at: float, index: int) -> float:
	return clampf((_age - side_at - index * BETWEEN) / FALL, 0.0, 1.0)

func _draw() -> void:
	_draw_side(_left, _left_colors, -1.0, LEFT_AT)
	_draw_side(_right, _right_colors, 1.0, RIGHT_AT)

func _draw_side(elements: Array[StringName], colors: Array[Color], side: float, side_at: float) -> void:
	var fading := clampf((SHOW_SECONDS - _age) / (DRY_SECONDS * 0.7), 0.0, 1.0)
	for index in range(elements.size()):
		var fall := _fall(side_at, index)
		if fall <= 0.0:
			continue
		var at := size * 0.5 + Vector2(side * (150.0 + SEAL * 1.35 * index), -16.0)
		var edge := SEAL * lerpf(2.3, 1.0, fall * fall)
		InkKit.draw_seal(self, Rect2(at - Vector2.ONE * edge * 0.5, Vector2.ONE * edge), elements[index], Color(colors[index], fall * fading))
		InkKit.text(self, at + Vector2(-80.0, 72.0), String(elements[index]).capitalize(), 20, true, 160.0, HORIZONTAL_ALIGNMENT_CENTER,
			Color(InkKit.INK, _fall(side_at + FALL, index) * fading))
