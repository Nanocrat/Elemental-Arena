class_name InkSplash
extends Control
## Drops of ink thrown out where a stroke or a stamp lands. Frees itself. Real time, like InkText.

const SECONDS: float = 0.6

var _color: Color
var _age: float = 0.0
## [direction and reach, radius] per drop.
var _drops: Array = []

## Throws `count` drops up to `reach` px from `at` (in `parent`'s space), drawn behind its other children.
static func throw(parent: Control, at: Vector2, color: Color, reach: float, count: int = 14) -> void:
	var splash := InkSplash.new()
	splash._color = color
	splash.position = at
	splash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for index in range(count):
		var way := Vector2.from_angle(randf() * TAU) * Vector2(1.0, 0.6)
		splash._drops.append([way * reach * randf_range(0.45, 1.0), reach * lerpf(0.004, 0.024, pow(randf(), 2.0))])
	parent.add_child(splash)
	parent.move_child(splash, 0)

func _process(delta: float) -> void:
	_age += delta / maxf(Engine.time_scale, 0.01) / SECONDS
	if _age >= 1.0:
		queue_free()
	queue_redraw()

func _draw() -> void:
	var age := minf(_age, 1.0)
	var out := 1.0 - pow(1.0 - age, 4.0)
	var left := 1.0 - smoothstep(0.55, 1.0, age)
	for layer in [[1.6, InkKit.PAPER], [0.0, _color]]:
		for drop in _drops:
			# A tail behind each drop while it is still fast.
			for tail in range(3):
				var at: Vector2 = drop[0] * (out - tail * 0.05 * (1.0 - out) * 2.4) + Vector2(0.0, 26.0 * age * age)
				draw_circle(at, (float(drop[1]) * (1.0 - tail * 0.28) + float(layer[0])) * left, layer[1], true, -1.0, true)
