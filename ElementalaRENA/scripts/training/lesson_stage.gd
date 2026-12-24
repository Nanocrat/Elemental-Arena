class_name LessonStage
extends CanvasLayer
## What the lessons put on screen (D91): the letterbox of a scene, the master's words written out in a paper box, the task
## with its keys and strokes to fill, and the choice at the end of a chapter.

const BAR: float = 92.0
const LETTERS_PER_SECOND: float = 46.0
const BOX := Vector2(920.0, 150.0)

var _root: Control
var _bars: Array[ColorRect] = []
var _box: PanelContainer
var _name: Label
var _words: Label
var _next: Label
var _task: PanelContainer
var _task_rows: VBoxContainer
var _fade: ColorRect
var _card: Control
var _choice: Control
var _written: float = 0.0
var _tick: int = 0
var _bars_tween: Tween

func _init() -> void:
	layer = 24

func _ready() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = InkKit.theme()
	add_child(_root)
	for top in [true, false]:
		var bar := ColorRect.new()
		bar.color = Color(0.05, 0.045, 0.04)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.set_anchors_preset(Control.PRESET_TOP_WIDE if top else Control.PRESET_BOTTOM_WIDE)
		_root.add_child(bar)
		_bars.append(bar)
	_set_bars(0.0)
	_box = InkKit.sheet()
	_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_box)
	_box.offset_left = -BOX.x * 0.5
	_box.offset_right = BOX.x * 0.5
	_box.offset_top = -BOX.y - 34.0
	_box.offset_bottom = -34.0
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	_box.add_child(column)
	_name = InkKit.label("", 24, true, InkKit.SEAL)
	column.add_child(_name)
	_words = InkKit.paragraph("", 23, BOX.x - 60.0)
	_words.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_words)
	_next = InkKit.label("", 15)
	_next.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	column.add_child(_next)
	_box.visible = false
	_task = InkKit.sheet()
	_task.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_task.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	_root.add_child(_task)
	_task.offset_left = 28.0
	_task.offset_right = 428.0
	_task.offset_top = -150.0
	_task_rows = VBoxContainer.new()
	_task_rows.add_theme_constant_override("separation", 9)
	_task.add_child(_task_rows)
	_task.visible = false
	_fade = ColorRect.new()
	_fade.color = Color(0.05, 0.045, 0.04, 0.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_fade)

# --- Scenes -----------------------------------------------------------------------------

func _set_bars(height: float) -> void:
	_bars[0].offset_bottom = height
	_bars[1].offset_top = -height

func letterbox(on: bool) -> void:
	if _bars_tween != null:
		_bars_tween.kill()
	_bars_tween = create_tween()
	_bars_tween.tween_method(_set_bars, _bars[0].offset_bottom, BAR if on else 0.0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func fade_to(alpha: float, seconds: float) -> void:
	create_tween().tween_property(_fade, "color:a", alpha, seconds)

## Starts writing `words` by `speaker`; the whole line is there once `is_written`.
func speak(speaker: String, words: String, next_key: String) -> void:
	_name.text = speaker
	_words.text = words
	_words.visible_characters = 0
	_written = 0.0
	_tick = 0
	_next.text = "%s: go on     Tab: skip the scene" % next_key
	_next.modulate.a = 0.0
	if not _box.visible:
		_box.visible = true
		InkMotion.arrive(_box, 0.0, Vector2(0.0, 24.0))

func is_written() -> bool:
	return _words.visible_characters < 0 or _words.visible_characters >= _words.text.length()

func write_all() -> void:
	_words.visible_characters = -1

func hush() -> void:
	_box.visible = false

func _process(delta: float) -> void:
	if _box.visible:
		if is_written():
			_next.modulate.a = move_toward(_next.modulate.a, 1.0, delta * 5.0)
		else:
			_written += delta * LETTERS_PER_SECOND
			_words.visible_characters = mini(int(_written), _words.text.length())
			if _words.visible_characters / 3 > _tick:   # a brush on paper, every few letters
				_tick = _words.visible_characters / 3
				Sound.play(&"ui_hover", null, -17.0, 0.18)

## A chapter's name across the middle of the screen.
func title_card(small: String, big: String) -> void:
	if _card != null:
		_card.queue_free()
	_card = Control.new()
	_card.set_anchors_preset(Control.PRESET_FULL_RECT)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_card)
	var lines: Array[InkText] = [InkText.new(false, 24, InkKit.INK), InkText.new(true, 84, InkKit.INK)]
	for index in range(2):
		var line := lines[index]
		line.text = [small, big][index]
		line.set_anchors_preset(Control.PRESET_HCENTER_WIDE)
		line.offset_top = -84.0 if index == 0 else -48.0
		line.offset_bottom = -46.0 if index == 0 else 62.0
		_card.add_child(line)
		line.write(0.5, index * 0.15)
	var tween := _card.create_tween()
	tween.tween_interval(2.6)
	for line in lines:
		tween.tween_callback(line.dry.bind(0.45))
	tween.tween_interval(0.5)
	tween.tween_callback(_card.queue_free)

# --- Tasks ------------------------------------------------------------------------------

## goals: [{text, need, got}]
func show_task(title: String, help: String, goals: Array) -> void:
	for child in _task_rows.get_children():
		child.queue_free()
	_task_rows.add_child(InkKit.label(title, 26, true))
	if help != "":
		_task_rows.add_child(InkKit.paragraph(help, 17, 350.0))
	for goal: Dictionary in goals:
		var row := GoalRow.new()
		row.goal = goal
		_task_rows.add_child(row)
	_task.reset_size()
	if not _task.visible:
		_task.visible = true
		InkMotion.arrive(_task)

func hide_task() -> void:
	_task.visible = false

## One goal: its words and a stroke for each time it still needs, struck red when done.
class GoalRow extends Control:
	var goal: Dictionary
	var _pop: float = 0.0
	var _seen: int = 0

	func _init() -> void:
		custom_minimum_size = Vector2(350.0, 44.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		var got := int(goal.got)
		if got > _seen:
			_pop = 1.0
		_seen = got
		_pop = maxf(_pop - delta * 3.0, 0.0)
		queue_redraw()

	func _draw() -> void:
		var done := int(goal.got) >= int(goal.need)
		InkKit.text(self, Vector2(0.0, 18.0), goal.text, 18, false, 350.0, HORIZONTAL_ALIGNMENT_LEFT, Color(InkKit.INK, 0.55 if done else 1.0))
		var parts := mini(int(goal.need), 8)
		var width := minf(44.0, 340.0 / parts - 8.0)
		var filled := float(goal.got) / float(goal.need) * parts
		for index in range(parts):
			var from := Vector2(index * (width + 8.0) + 2.0, 34.0)
			var to := from + Vector2(width, -3.0)
			InkKit.flick(self, from, to, 5.0, Color(InkKit.INK, 0.2))
			var share := clampf(filled - index, 0.0, 1.0)
			if share > 0.02:
				InkKit.flick(self, from, from.lerp(to, share), 6.0 + 5.0 * _pop, InkKit.SEAL if done else InkKit.INK)

# --- The end of a chapter ---------------------------------------------------------------

## Buttons in the middle of the screen; `picked` gets the index.
func choose(title: String, options: Array[String], picked: Callable) -> void:
	_choice = Control.new()
	_choice.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_choice)
	var sheet := InkKit.sheet()
	sheet.set_anchors_preset(Control.PRESET_CENTER)
	sheet.custom_minimum_size = Vector2(420.0, 0.0)
	_choice.add_child(sheet)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	sheet.add_child(column)
	column.add_child(InkKit.label(title, 34, true))
	for index in range(options.size()):
		var button := PlateButton.new(options[index], 26, InkKit.SEAL if index == 0 else InkKit.INK)
		button.pressed.connect(func() -> void:
			if _choice != null:
				_choice.queue_free()
				_choice = null
				picked.call(index))
		column.add_child(button)
		if index == 0:
			button.grab_focus.call_deferred()
	sheet.reset_size()
	sheet.position = (_root.size - sheet.get_combined_minimum_size()) * 0.5
	InkMotion.arrive(sheet)

func is_choosing() -> bool:
	return _choice != null
