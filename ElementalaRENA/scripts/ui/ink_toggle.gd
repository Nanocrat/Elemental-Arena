class_name InkToggle
extends PlateButton
## On or off, as a drop of ink that fills its ring, with a line under the name saying what it does.

var on: bool = false
var hint: String = ""
var wide: float = 560.0
var _on_change: Callable
var _filled: float = 0.0

func _init(caption: String, starts_on: bool, on_change: Callable, explanation: String = "") -> void:
	super(caption, 17)
	on = starts_on
	_filled = 1.0 if on else 0.0
	hint = explanation
	_on_change = on_change
	hover_focuses = false
	pressed.connect(func() -> void: turn(not on))

func turn(to: bool) -> void:
	if to == on:
		return
	on = to
	_on_change.call(on)

func _least_size() -> Vector2:
	return Vector2(wide, 40.0 if hint.is_empty() else 56.0)

func _fit_stroke() -> void:
	_stroke.visible = false

func _gui_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
		Sound.play(&"ui_click")
		turn(event.is_action_pressed("ui_right"))
		accept_event()

func _process(delta: float) -> void:
	super(delta)
	var target := 1.0 if on else 0.0
	if not is_equal_approx(_filled, target):
		_filled = move_toward(_filled, target, delta * 6.0)
		queue_redraw()

func _draw() -> void:
	var body := InkKit.body_font()
	var row := 24.0 if hint.is_empty() else 20.0
	var words := body.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	var lit := maxf(_lit, _hint * 0.5)
	if lit > 0.0:
		InkKit.flick(self, Vector2(2.0, row + 7.0), Vector2(6.0 + words * lit, row + 6.0), 6.0, Color(accent, lit), 1.5)
	draw_string(body, Vector2(4.0, row), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, InkKit.INK)
	if not hint.is_empty():
		draw_string(body, Vector2(4.0, row + 22.0), hint, HORIZONTAL_ALIGNMENT_LEFT, size.x - 90.0, 14, Color(InkKit.INK, 0.72))
	var at := Vector2(size.x - 18.0, row - 5.0)
	draw_circle(at, 11.0 + lit, InkKit.INK, true, -1.0, true)
	draw_circle(at, 8.6 + lit, InkKit.GROUND, true, -1.0, true)
	if _filled > 0.0:
		var overshoot := 1.0 + 0.25 * sin(_filled * PI)
		draw_circle(at, 10.0 * _filled * overshoot, InkKit.INK, true, -1.0, true)
	draw_string(body, Vector2(size.x - 80.0, row), "On" if on else "Off", HORIZONTAL_ALIGNMENT_RIGHT, 42.0, 16, InkKit.INK)
