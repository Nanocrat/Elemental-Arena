class_name SettingsPanel
extends PanelContainer
## Mouse/controller sensitivity, invert Y, field of view, graphics; key bindings and accessibility
## open as panels of their own. Saved via MatchSettings.

signal closed
## In a match: UNSTUCK was pressed (ArenaMatch respawns the player after a countdown).
signal unstuck_requested

## Set before adding to the tree: shows the UNSTUCK button (only in a match).
var show_unstuck: bool = false
var _first_focus: Control

func _ready() -> void:
	add_theme_stylebox_override("panel", UiKit.facet_panel().get_theme_stylebox("panel"))
	var settings := get_tree().root.get_node("MatchSettings")
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	add_child(column)
	column.add_child(UiKit.header("Settings"))
	# The name other players see online.
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	column.add_child(name_row)
	name_row.add_child(UiKit.label("Player name", 18))
	var name_field := LineEdit.new()
	name_field.name = "PlayerName"
	name_field.text = settings.player_name
	name_field.max_length = MatchSettings.NAME_MAX_LENGTH
	name_field.custom_minimum_size.x = 260
	name_field.add_theme_font_size_override("font_size", 18)
	name_field.text_changed.connect(func(text: String) -> void: settings.player_name = MatchSettings.clean_name(text))
	name_row.add_child(name_field)
	# Controls and audio on the left, graphics on the right (one tall column won't fit 720p).
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 28)
	column.add_child(body)
	var outer := column
	column = VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	body.add_child(column)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 10)
	body.add_child(right)
	# Shown as a friendly 1-20 scale; stored as radians per pixel.
	var mouse := UiKit.slider_row("Mouse sensitivity", 1.0, 20.0, 0.5, settings.mouse_sensitivity * 4000.0, "%.1f")
	column.add_child(mouse[0])
	(mouse[1] as HSlider).value_changed.connect(func(v: float) -> void: settings.mouse_sensitivity = v / 4000.0)
	_first_focus = mouse[1]
	var stick := UiKit.slider_row("Controller look speed", 1.0, 8.0, 0.25, settings.controller_look_speed, "%.2f")
	column.add_child(stick[0])
	(stick[1] as HSlider).value_changed.connect(func(v: float) -> void: settings.controller_look_speed = v)
	var fov := UiKit.slider_row("Field of view", 60.0, 100.0, 1.0, settings.field_of_view, "%d°")
	column.add_child(fov[0])
	(fov[1] as HSlider).value_changed.connect(func(v: float) -> void: settings.field_of_view = v)
	for entry in [["Master volume", "master_volume"], ["Music volume", "music_volume"], ["Effects volume", "sfx_volume"]]:
		var row := UiKit.slider_row(entry[0], 0.0, 100.0, 1.0, float(settings.get(entry[1])) * 100.0, "%d%%")
		column.add_child(row[0])
		var key: String = entry[1]
		(row[1] as HSlider).value_changed.connect(func(v: float) -> void:
			settings.set(key, v / 100.0)
			var sfx := get_tree().root.get_node_or_null(^"Sfx")
			if sfx != null:
				sfx.call("apply_volumes"))
	var invert := CheckBox.new()
	invert.text = "Invert look Y"
	invert.button_pressed = settings.invert_y
	invert.add_theme_font_size_override("font_size", 18)
	invert.toggled.connect(func(on: bool) -> void: settings.invert_y = on)
	column.add_child(invert)
	var quick := CheckBox.new()
	quick.text = "Quick cast (placed abilities cast instantly, no aim preview)"
	quick.button_pressed = settings.quick_cast
	quick.add_theme_font_size_override("font_size", 18)
	quick.toggled.connect(func(on: bool) -> void: settings.quick_cast = on)
	column.add_child(quick)
	var vibration := CheckBox.new()
	vibration.text = "Controller vibration"
	vibration.button_pressed = settings.vibration
	vibration.add_theme_font_size_override("font_size", 18)
	vibration.toggled.connect(func(on: bool) -> void: settings.vibration = on)
	column.add_child(vibration)
	right.add_child(UiKit.label("GRAPHICS", 13, UiKit.TEXT_DIM, 0))
	var graphics := [
		["ANTI-ALIASING", MatchSettings.AA_NAMES, settings.anti_aliasing, func(i: int) -> void: settings.anti_aliasing = i],
		["SHADOWS", MatchSettings.SHADOW_NAMES, settings.shadow_quality, func(i: int) -> void: settings.shadow_quality = i],
		["RENDER SCALE", MatchSettings.SCALE_NAMES, settings.render_scale_index, func(i: int) -> void: settings.render_scale_index = i],
		["FULLSCREEN", ["Off", "On"], 1 if settings.fullscreen else 0, func(i: int) -> void: settings.fullscreen = i == 1],
		["V-SYNC", ["Off", "On"], 1 if settings.vsync else 0, func(i: int) -> void: settings.vsync = i == 1]]
	for entry in graphics:
		var on_change: Callable = entry[3]
		var picker := MatchSetupScreen.Picker.new(entry[0], entry[1], entry[2], func(i: int) -> void:
			on_change.call(i)
			settings.apply_graphics())
		picker.custom_minimum_size = Vector2(440, 38)
		right.add_child(picker)
	var rebind := PlateButton.new("REBIND KEYS", UiKit.CRIMSON, 17)
	rebind.custom_minimum_size = Vector2(440, 38)
	right.add_child(rebind)
	_opens(rebind, RemapPanel)
	var accessibility := PlateButton.new("ACCESSIBILITY", UiKit.CRIMSON, 17)
	accessibility.name = "Accessibility"
	accessibility.custom_minimum_size = Vector2(440, 38)
	right.add_child(accessibility)
	_opens(accessibility, AccessibilityPanel)
	var controls := UiKit.label("Controller: LS move · RS look · A jump · B dodge · RT attack · LB special · X/RB/Y abilities · LT sprint · D-pad elements · Start pause", 14, Color(1, 1, 1, 0.6), 4)
	controls.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	controls.custom_minimum_size.x = 900
	outer.add_child(controls)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 12)
	outer.add_child(bottom)
	var back := PlateButton.new("BACK", UiKit.CRIMSON, 18)
	back.custom_minimum_size = Vector2(200, 40)
	back.pressed.connect(_close)
	bottom.add_child(back)
	if show_unstuck:
		var unstuck := PlateButton.new("UNSTUCK", UiKit.CRIMSON, 18)
		unstuck.name = "Unstuck"
		unstuck.custom_minimum_size = Vector2(200, 40)
		unstuck.tooltip_text = "Stuck in the level? Respawn at your start point after a %d-second countdown." % int(ArenaMatch.UNSTUCK_SECONDS)
		unstuck.pressed.connect(func() -> void:
			_close()
			unstuck_requested.emit())
		bottom.add_child(unstuck)
		bottom.add_child(UiKit.label("Stuck? Respawn at your start after %d s." % int(ArenaMatch.UNSTUCK_SECONDS), 14, Color(1, 1, 1, 0.6), 3))

## `button` swaps this panel for one of `kind` (made on first use) until that one is closed.
func _opens(button: PlateButton, kind: GDScript) -> void:
	var made: Array[PanelContainer] = []
	button.pressed.connect(func() -> void:
		if made.is_empty():
			made.append(kind.new() as PanelContainer)
			made[0].connect("closed", func() -> void:
				visible = true
				button.grab_focus())
			get_parent().add_child(made[0])
		visible = false
		made[0].call("open"))

func open() -> void:
	visible = true
	if _first_focus != null:
		_first_focus.grab_focus()

func _close() -> void:
	get_tree().root.get_node("MatchSettings").save_settings()
	visible = false
	closed.emit()

func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		get_viewport().set_input_as_handled()
		_close()


## Flashes, screen shake and team marks. Each says what it does under it.
class AccessibilityPanel extends PanelContainer:
	signal closed

	var _first: Control

	func _ready() -> void:
		add_theme_stylebox_override("panel", UiKit.facet_panel().get_theme_stylebox("panel"))
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 8)
		add_child(column)
		column.add_child(UiKit.header("Accessibility"))
		_first = _switch(column, "ReduceFlashes", "REDUCE FLASHES", MatchSettings.reduce_flashes, func(on: bool) -> void: MatchSettings.reduce_flashes = on,
			"Softens screen flashes, the edges of the screen during ultimates and the white flash on a fighter who is hit.")
		var shake := UiKit.slider_row("Screen shake", 0.0, 100.0, 5.0, MatchSettings.screen_shake * 100.0, "%d%%")
		(shake[1] as HSlider).name = "ScreenShake"
		(shake[1] as HSlider).value_changed.connect(func(v: float) -> void: MatchSettings.screen_shake = v / 100.0)
		column.add_child(shake[0])
		_hint(column, "How much the camera shakes and is pushed by hits and landings. 0% turns both off.")
		_switch(column, "TeamMarks", "TEAM MARKS", MatchSettings.team_marks, func(on: bool) -> void: MatchSettings.team_marks = on,
			"Tell sides apart without relying on colour: a disc for you and your allies, a cross for enemies, one light and one dark.")
		var back := PlateButton.new("BACK", UiKit.CRIMSON, 18)
		back.custom_minimum_size = Vector2(200, 40)
		back.pressed.connect(_close)
		column.add_child(back)

	func open() -> void:
		visible = true
		_first.grab_focus()

	func _switch(column: VBoxContainer, id: String, title: String, on: bool, change: Callable, hint: String) -> Control:
		var picker := MatchSetupScreen.Picker.new(title, ["Off", "On"], 1 if on else 0, func(index: int) -> void: change.call(index == 1))
		picker.name = id
		picker.custom_minimum_size = Vector2(600, 40)
		column.add_child(picker)
		_hint(column, hint)
		return picker

	func _hint(column: VBoxContainer, text: String) -> void:
		var hint := UiKit.label(text, 15, Color(1, 1, 1, 0.7), 4)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.custom_minimum_size = Vector2(600, 0)
		column.add_child(hint)

	func _close() -> void:
		MatchSettings.save_settings()
		visible = false
		closed.emit()

	func _unhandled_input(event: InputEvent) -> void:
		if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
			get_viewport().set_input_as_handled()
			_close()
