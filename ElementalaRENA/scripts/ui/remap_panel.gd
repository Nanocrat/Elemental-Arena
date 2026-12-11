class_name RemapPanel
extends PanelContainer
## Rebinding: one row per action ("JUMP · SPACE / A"); press a row, then the new key, mouse button or
## controller button (a key/mouse press replaces the keyboard binding, a controller button the pad
## one; sticks and triggers stay). Esc cancels a pending rebind. Saved via MatchSettings ("input").

signal closed

## Action -> label, in the order shown.
const ACTIONS: Array = [
	["move_forward", "Move forward"], ["move_back", "Move back"], ["move_left", "Move left"], ["move_right", "Move right"],
	["jump", "Jump"], ["dodge", "Dodge"], ["sprint", "Sprint"], ["basic_attack", "Attack"], ["secondary", "Special (RMB)"],
	["special_ability", "Ability Q"], ["ability_e", "Ability E"], ["ability_r", "Ability R"], ["ability_f", "Ability F"],
	["ability_c", "Ability C"], ["ultimate", "Ultimate"]]

var _buttons: Dictionary = {}   # action -> PlateButton
var _waiting: String = ""
var _first: Control

func _ready() -> void:
	add_theme_stylebox_override("panel", UiKit.facet_panel().get_theme_stylebox("panel"))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	add_child(column)
	column.add_child(UiKit.header("Rebind keys"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 4)
	column.add_child(grid)
	for entry in ACTIONS:
		var action: String = entry[0]
		var button := PlateButton.new("", UiKit.CRIMSON, 15)
		button.custom_minimum_size = Vector2(440, 34)
		button.pressed.connect(_begin_rebind.bind(action))
		grid.add_child(button)
		_buttons[action] = button
		if _first == null:
			_first = button
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	column.add_child(row)
	var reset := PlateButton.new("RESET DEFAULTS", UiKit.CRIMSON, 16)
	reset.custom_minimum_size = Vector2(240, 38)
	reset.pressed.connect(func() -> void:
		MatchSettings.reset_bindings()
		_refresh())
	row.add_child(reset)
	var back := PlateButton.new("BACK", UiKit.CRIMSON, 16)
	back.custom_minimum_size = Vector2(160, 38)
	back.pressed.connect(_close)
	row.add_child(back)
	_refresh()

func open() -> void:
	visible = true
	_waiting = ""
	_refresh()
	if _first != null:
		_first.grab_focus()

func _refresh() -> void:
	for entry in ACTIONS:
		var action: String = entry[0]
		var button := _buttons[action] as PlateButton
		var key := "PRESS A KEY OR BUTTON…" if action == _waiting else "%s  /  %s" % [MatchSettings.binding_text(action), MatchSettings.pad_binding_text(action)]
		button.text = "%s   ·   %s" % [String(entry[1]).to_upper(), key]
		button.queue_redraw()

func _begin_rebind(action: String) -> void:
	_waiting = action
	_refresh()

func _input(event: InputEvent) -> void:
	if not visible or _waiting.is_empty():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		if (event as InputEventKey).physical_keycode == KEY_ESCAPE:
			_waiting = ""
		else:
			MatchSettings.rebind(_waiting, event)
			_waiting = ""
		_refresh()
	elif event is InputEventMouseButton and event.pressed:
		get_viewport().set_input_as_handled()
		MatchSettings.rebind(_waiting, event)
		_waiting = ""
		_refresh()
	elif event is InputEventJoypadButton and event.pressed:
		get_viewport().set_input_as_handled()
		MatchSettings.rebind_pad(_waiting, int((event as InputEventJoypadButton).button_index))
		_waiting = ""
		_refresh()

func _close() -> void:
	MatchSettings.save_settings()
	visible = false
	closed.emit()

func _unhandled_input(event: InputEvent) -> void:
	if visible and _waiting.is_empty() and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		get_viewport().set_input_as_handled()
		_close()
