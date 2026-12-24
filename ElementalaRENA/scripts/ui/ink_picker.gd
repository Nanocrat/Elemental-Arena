class_name InkPicker
extends PlateButton
## One of several values, changed with left and right, a click on either side, or the pad:
## a small title over the value (`stacked`), or the title on the left and the value on the right.

var options: Array
var index: int = 0
var stacked: bool = true

var _on_change: Callable
## The value slides in from the side it came from.
var _slide: float = 0.0
var _by_mouse: bool = false

func _init(caption: String, option_names: Array, selected: int, on_change: Callable, is_stacked: bool = true) -> void:
	super(caption, 22)
	options = option_names
	index = clampi(selected, 0, options.size() - 1)
	stacked = is_stacked
	_on_change = on_change
	hover_focuses = false
	pressed.connect(func() -> void:
		step(-1 if _by_mouse and get_local_mouse_position().x < _value_box().get_center().x else 1)
		_by_mouse = false)

func step(direction: int) -> void:
	if options.size() < 2 or disabled:
		return
	index = posmod(index + direction, options.size())
	_slide = float(direction)
	_on_change.call(index)
	queue_redraw()

func value() -> String:
	return String(options[index])

func _least_size() -> Vector2:
	return Vector2(210.0, 58.0) if stacked else Vector2(460.0, 40.0)

func _fit_stroke() -> void:
	_stroke.visible = false

func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed:
		_by_mouse = true
	if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
		Sound.play(&"ui_click")
		step(-1 if event.is_action_pressed("ui_left") else 1)
		accept_event()

func _process(delta: float) -> void:
	super(delta)
	if absf(_slide) > 0.001:
		_slide *= exp(-delta * 14.0)
		queue_redraw()

func _value_box() -> Rect2:
	return Rect2(0.0, 20.0, size.x, size.y - 20.0) if stacked else Rect2(size.x - 230.0, 0.0, 230.0, size.y)

func _draw() -> void:
	var box := _value_box()
	var ink := Color(InkKit.INK, 0.4 if disabled else 1.0)
	var body := InkKit.body_font()
	if stacked:
		draw_string(body, Vector2(0.0, 13.0), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, 14, Color(ink, 0.75 * ink.a))
	else:
		draw_string(body, Vector2(4.0, size.y * 0.5 + 6.0), text, HORIZONTAL_ALIGNMENT_LEFT, box.position.x - 8.0, 17, ink)
	var lit := maxf(_lit, _hint * 0.5)
	var middle := box.get_center()
	if lit > 0.0:
		var reach := (box.size.x * 0.5 - 26.0) * lit
		InkKit.flick(self, middle + Vector2(-reach, 17.0), middle + Vector2(reach, 16.0), 6.0, Color(accent, lit), 2.0)
	var shown := value()
	var letters := InkKit.fit(shown, InkKit.title_font(), 22, box.size.x - 52.0)
	draw_string(InkKit.title_font(), Vector2(box.position.x + _slide * 34.0, middle.y + 8.0), letters, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 22,
		Color(ink, ink.a * (1.0 - minf(absf(_slide), 1.0) * 0.8)))
	if options.size() < 2 or disabled:
		return
	# Two strokes of the brush each: < and >.
	for side in [-1.0, 1.0]:
		var push := 4.0 * clampf(_slide * side, 0.0, 1.0) + 2.0 * _lit
		var tip := middle + Vector2(side * (box.size.x * 0.5 - 8.0 + push), 0.0)
		for up in [-1.0, 1.0]:
			draw_line(tip, tip + Vector2(-side * 7.0, up * 7.0), Color(InkKit.INK, 0.55 + 0.45 * lit), 2.6, true)
