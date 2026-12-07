class_name SettingsPanel
extends PanelContainer
## Mouse/controller sensitivity, invert Y and field of view. Saved via MatchSettings.

signal closed

var _first_focus: Control

func _ready() -> void:
	var style := UiKit.box_style(UiKit.PANEL_COLOR, 10, Color(1, 1, 1, 0.08), 1)
	style.content_margin_left = 28
	style.content_margin_right = 28
	style.content_margin_top = 22
	style.content_margin_bottom = 22
	add_theme_stylebox_override("panel", style)
	var settings := get_tree().root.get_node("MatchSettings")
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	add_child(column)
	column.add_child(UiKit.label("SETTINGS", 30, UiKit.ACCENT))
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
	var controls := UiKit.label("Controller: LS move · RS look · A jump · B dodge · RT attack · LB special · X/RB/Y abilities · LT sprint · D-pad elements · Start pause", 14, Color(1, 1, 1, 0.6), 4)
	controls.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	controls.custom_minimum_size.x = 560
	column.add_child(controls)
	var back := UiKit.button("Back")
	back.pressed.connect(_close)
	column.add_child(back)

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
