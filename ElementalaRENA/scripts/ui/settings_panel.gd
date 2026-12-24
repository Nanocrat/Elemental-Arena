class_name SettingsPanel
extends InkScreen
## Settings, as chapters down the left and the chosen chapter's page beside them: Controls, Keys
## (RemapPanel), Sound, Graphics, Accessibility and Name. Everything takes effect at once and is
## saved on the way out. Used by the main menu and, over a match, by the pause menu.

signal closed

const PAGE: Rect2 = Rect2(400, 150, 640, 470)

var _title: InkText
var _back: PlateButton
var _tabs: Array[PlateButton] = []
var _pages: Array[Control] = []
var _remap: RemapPanel
var _page: int = -1

func _ready() -> void:
	theme = InkKit.theme()
	_back = PlateButton.new("Back", 18)
	_back.title = false
	_back.pressed.connect(_close)
	put(_back, Rect2(48, 26, 90, 34))
	_title = InkText.new(true, 52)
	_title.text = "Settings"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	put(_title, Rect2(64, 62, 420, 70))
	_remap = RemapPanel.new()
	_chapter("Controls", _controls_page())
	_chapter("Keys", _remap)
	_chapter("Sound", _sound_page())
	_chapter("Graphics", _graphics_page())
	_chapter("Accessibility", _accessibility_page())
	_chapter("Name", _name_page())
	put(InkKit.label("Changes take effect as you make them.", 15, false, Color(InkKit.INK, 0.7)), Rect2(66, -62, 400, 24), Vector2(0.0, 1.0))
	_turn_to(0)

func _chapter(caption: String, page: Control) -> void:
	var place := _tabs.size()
	var tab := PlateButton.new(caption, 25)
	tab.name = caption
	tab.hover_focuses = false
	tab.pressed.connect(func() -> void:
		_turn_to(place)
		_enter_page())
	tab.focus_entered.connect(_turn_to.bind(place))
	put(tab, Rect2(48, 156 + place * 46, 240, 42))
	_tabs.append(tab)
	put(page, PAGE)
	page.visible = false
	_pages.append(page)

func _turn_to(place: int) -> void:
	if place == _page:
		return
	_page = place
	for index in range(_pages.size()):
		_tabs[index].chosen = index == place
		_pages[index].visible = index == place
	var parts := _parts_of(_pages[place])
	var first: Control = parts.front()
	parts.back().focus_neighbor_bottom = parts.back().get_path_to(_tabs[place])
	for tab in _tabs:
		tab.focus_neighbor_right = tab.get_path_to(first)
	first.focus_neighbor_top = first.get_path_to(_tabs[place])
	if is_open:
		InkMotion.arrive(_pages[place], 0.0, Vector2(24.0, 0.0), 0.3)

## Pressing a chapter goes on into its page.
func _enter_page() -> void:
	(_parts_of(_pages[_page]).front() as Control).grab_focus()

## What can take focus on a page, top to bottom.
func _parts_of(page: Control) -> Array:
	return page.find_children("*", "Control", true, false).filter(func(node: Control) -> bool: return node.focus_mode == Control.FOCUS_ALL)

func _column() -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	return column

func _controls_page() -> Control:
	var column := _column()
	# Shown as a friendly 1-20 scale; stored as radians per pixel.
	_slider(column, "Mouse sensitivity", 1.0, 20.0, 0.5, MatchSettings.mouse_sensitivity * 4000.0, "%.1f",
		func(v: float) -> void: MatchSettings.mouse_sensitivity = v / 4000.0)
	_slider(column, "Controller look speed", 1.0, 8.0, 0.25, MatchSettings.controller_look_speed, "%.2f",
		func(v: float) -> void: MatchSettings.controller_look_speed = v)
	_slider(column, "Field of view", 60.0, 100.0, 1.0, MatchSettings.field_of_view, "%d°",
		func(v: float) -> void: MatchSettings.field_of_view = v)
	column.add_child(InkToggle.new("Invert look up and down", MatchSettings.invert_y, func(on: bool) -> void: MatchSettings.invert_y = on))
	column.add_child(InkToggle.new("Quick cast", MatchSettings.quick_cast, func(on: bool) -> void: MatchSettings.quick_cast = on,
		"Placed abilities are cast at once, without aiming them first."))
	column.add_child(InkToggle.new("Controller vibration", MatchSettings.vibration, func(on: bool) -> void: MatchSettings.vibration = on))
	var pad := InkKit.paragraph("Controller: left stick move, right stick look, A jump, B dodge, RT attack, LB special, X, RB and Y abilities, LT sprint, D-pad elements, Start pause.",
		14, 600.0, Color(InkKit.INK, 0.72))
	column.add_child(pad)
	return column

func _sound_page() -> Control:
	var column := _column()
	for entry in [["Everything", "master_volume"], ["Music", "music_volume"], ["Effects", "sfx_volume"]]:
		var key: String = entry[1]
		_slider(column, entry[0], 0.0, 100.0, 1.0, float(MatchSettings.get(key)) * 100.0, "%d%%", func(v: float) -> void:
			MatchSettings.set(key, v / 100.0)
			var sfx := get_tree().root.get_node_or_null(^"Sfx")
			if sfx != null:
				sfx.call("apply_volumes"))
	column.add_child(InkToggle.new("Timing sounds", MatchSettings.timing_sounds, func(on: bool) -> void: MatchSettings.timing_sounds = on,
		"A ting: parry. Two low knocks: dodge. Two rising notes: your turn."))
	return column

func _graphics_page() -> Control:
	var column := _column()
	for entry in [
			["Anti-aliasing", MatchSettings.AA_NAMES, MatchSettings.anti_aliasing, func(i: int) -> void: MatchSettings.anti_aliasing = i],
			["Shadows", MatchSettings.SHADOW_NAMES, MatchSettings.shadow_quality, func(i: int) -> void: MatchSettings.shadow_quality = i],
			["Render scale", MatchSettings.SCALE_NAMES, MatchSettings.render_scale_index, func(i: int) -> void: MatchSettings.render_scale_index = i],
			["Fullscreen", ["Off", "On"], 1 if MatchSettings.fullscreen else 0, func(i: int) -> void: MatchSettings.fullscreen = i == 1],
			["V-sync", ["Off", "On"], 1 if MatchSettings.vsync else 0, func(i: int) -> void: MatchSettings.vsync = i == 1]]:
		var on_change: Callable = entry[3]
		column.add_child(InkPicker.new(entry[0], entry[1], entry[2], func(i: int) -> void:
			on_change.call(i)
			MatchSettings.apply_graphics(), false))
	return column

func _accessibility_page() -> Control:
	var column := _column()
	var flashes := InkToggle.new("Reduce flashes", MatchSettings.reduce_flashes, func(on: bool) -> void: MatchSettings.reduce_flashes = on,
		"Softens screen flashes, the edges during ultimates and the flash on a hit fighter.")
	flashes.name = "ReduceFlashes"
	column.add_child(flashes)
	var shake := _slider(column, "Screen shake", 0.0, 100.0, 5.0, MatchSettings.screen_shake * 100.0, "%d%%",
		func(v: float) -> void: MatchSettings.screen_shake = v / 100.0)
	shake.name = "ScreenShake"
	var marks := InkToggle.new("Team marks", MatchSettings.team_marks, func(on: bool) -> void: MatchSettings.team_marks = on,
		"A disc for you and your allies, a cross for enemies: no need to tell colours apart.")
	marks.name = "TeamMarks"
	column.add_child(marks)
	return column

func _name_page() -> Control:
	var column := _column()
	column.add_child(InkKit.label("What other players call you online", 17))
	var field := LineEdit.new()
	field.name = "PlayerName"
	field.text = MatchSettings.player_name
	field.max_length = MatchSettings.NAME_MAX_LENGTH
	field.custom_minimum_size = Vector2(320, 44)
	field.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	field.add_theme_font_size_override("font_size", 22)
	field.text_changed.connect(func(text: String) -> void: MatchSettings.player_name = MatchSettings.clean_name(text))
	column.add_child(field)
	return column

func _slider(column: Control, caption: String, low: float, high: float, by: float, start: float, format: String, on_change: Callable) -> InkSlider:
	var made := InkSlider.row(caption, low, high, by, start, format)
	column.add_child(made[0] as Control)
	(made[1] as InkSlider).value_changed.connect(on_change)
	return made[1] as InkSlider

func open() -> void:
	enter()
	_tabs[_page].grab_focus()

func _arrive() -> void:
	_title.write(0.4, 0.05)
	InkMotion.arrive(_back)
	InkMotion.arrive_all(_tabs, 0.05)
	InkMotion.arrive(_pages[_page], 0.18, Vector2(24.0, 0.0))

func _close() -> void:
	MatchSettings.save_settings()
	leave()
	closed.emit()

func _unhandled_input(event: InputEvent) -> void:
	if is_open and not _remap.is_waiting() and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		get_viewport().set_input_as_handled()
		Sound.play(&"ui_click")
		_close()
