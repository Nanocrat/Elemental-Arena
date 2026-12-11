class_name MatchSetupScreen
extends Control
## Match setup after element select: rival, difficulty, length and element switching as
## left/right pickers, the map as preview cards, then FIGHT (or CONTINUE to the online lobby).
## Writes straight into MatchSettings. Takes the selected element's accent.

signal fight
signal back

const LENGTH_NAMES: Array[String] = ["Single round", "Best of 3", "Best of 5"]
const MAP_PREVIEW: String = "res://assets/ui/maps/map_%d.png"

var online: bool = false
var accent: Color = UiKit.CRIMSON

var _header: HBoxContainer
var _panel: PanelContainer
var _mode: Picker
var _mode_hint: Label
var _rival: Picker
var _difficulty: Picker
var _length: Picker
var _switching: Picker
var _map_cards: Array[MapCard] = []
var _fight_button: PlateButton

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.025, 0.05, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	_header = UiKit.header("Match setup", accent, 20)
	_header.position = Vector2(44, 34)
	add_child(_header)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_panel = UiKit.facet_panel(accent)
	center.add_child(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	_panel.add_child(column)
	_mode = Picker.new("MODE", MatchSettings.MODE_NAMES, MatchSettings.game_mode, _set_mode)
	column.add_child(_mode)
	_mode_hint = UiKit.label("", 13, UiKit.TEXT_DIM, 4)
	_mode_hint.name = "ModeHint"
	_mode_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_mode_hint)
	_rival = Picker.new("RIVAL", ["Random"] + MatchSettings.ELEMENT_NAMES, MatchSettings.rival_element + 1,
		func(index: int) -> void: MatchSettings.rival_element = index - 1)
	column.add_child(_rival)
	_difficulty = Picker.new("DIFFICULTY", MatchSettings.DIFFICULTY_NAMES, MatchSettings.ai_difficulty,
		func(index: int) -> void: MatchSettings.ai_difficulty = index)
	column.add_child(_difficulty)
	_length = Picker.new("LENGTH", LENGTH_NAMES, clampi(MatchSettings.rounds_to_win - 1, 0, 2),
		func(index: int) -> void: MatchSettings.rounds_to_win = index + 1)
	column.add_child(_length)
	_switching = Picker.new("SWITCH ELEMENTS (1-%d)" % MatchSettings.ELEMENT_IDS.size(), ["Off", "On"], 1 if MatchSettings.free_element_switching else 0,
		func(index: int) -> void: MatchSettings.free_element_switching = index == 1)
	column.add_child(_switching)
	var map_caption := UiKit.label("ARENA", 13, UiKit.TEXT_DIM, 0)
	map_caption.add_theme_font_override("font", UiKit.title_font())
	column.add_child(_spacer(6))
	column.add_child(map_caption)
	var maps := HBoxContainer.new()
	maps.add_theme_constant_override("separation", 12)
	column.add_child(maps)
	for index in range(MatchSettings.MAP_NAMES.size()):
		var card := MapCard.new(index)
		card.pressed.connect(select_map.bind(index))
		# Keyboard/controller: moving onto a card picks it (no extra confirm needed).
		card.focus_entered.connect(select_map.bind(index))
		maps.add_child(card)
		_map_cards.append(card)
	column.add_child(_spacer(8))
	_fight_button = PlateButton.new("FIGHT", accent, 26, true)
	_fight_button.custom_minimum_size = Vector2(320, 56)
	_fight_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_fight_button.pressed.connect(func() -> void: fight.emit())
	column.add_child(_fight_button)
	var back_button := PlateButton.new("BACK", UiKit.CRIMSON, 16)
	back_button.custom_minimum_size = Vector2(150, 36)
	back_button.anchor_top = 1.0
	back_button.anchor_bottom = 1.0
	back_button.offset_left = 30
	back_button.offset_right = 180
	back_button.offset_top = -66
	back_button.offset_bottom = -30
	back_button.pressed.connect(func() -> void: back.emit())
	add_child(back_button)
	select_map(MatchSettings.map_index)

## Show the screen for vs AI or online (online hides Rival/Difficulty and says CONTINUE).
func open(is_online: bool, element_accent: Color) -> void:
	online = is_online
	accent = element_accent
	if online:
		MatchSettings.game_mode = MatchSettings.GameMode.DUEL
	_mode.index = MatchSettings.game_mode
	_mode.visible = not online
	_difficulty.visible = not online
	_fight_button.text = "CONTINUE" if online else "FIGHT"
	_fight_button.accent = accent
	(_header.get_child(0) as UiKit.Diamond).color = accent
	_header.get_child(0).queue_redraw()
	(_panel.get_theme_stylebox("panel") as StyleBoxFlat).border_color = Color(accent, 0.45)
	for picker in [_mode, _rival, _difficulty, _length, _switching]:
		(picker as Picker).accent = accent
	_set_mode(MatchSettings.game_mode)
	visible = true
	(_length if online else _mode).grab_focus()

func _set_mode(index: int) -> void:
	MatchSettings.game_mode = index
	var draft := index == MatchSettings.GameMode.ELEMENT_DRAFT
	var gauntlet := index == MatchSettings.GameMode.GAUNTLET
	# Draft and Gauntlet deal the rival's element; the Gauntlet is a run, not a best-of.
	_rival.visible = not online and not draft and not gauntlet
	_length.visible = not gauntlet
	_switching.visible = not draft
	_mode_hint.visible = not online
	_mode_hint.text = MatchSettings.MODE_HINTS[clampi(index, 0, MatchSettings.MODE_HINTS.size() - 1)]
	select_map(MatchSettings.map_index)

func select_map(index: int) -> void:
	MatchSettings.map_index = index
	for card in _map_cards:
		card.set_state(card.index == index, accent)

func _spacer(height: float) -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size.y = height
	return spacer


## A row you change with left/right (or click): "RIVAL      ‹ Random ›".
class Picker extends PlateButton:
	var options: Array
	var index: int
	var _on_change: Callable

	func _init(title: String, option_names: Array, selected: int, on_change: Callable) -> void:
		super(title, UiKit.CRIMSON, 17)
		options = option_names
		index = clampi(selected, 0, options.size() - 1)
		_on_change = on_change
		custom_minimum_size = Vector2(640, 42)
		pressed.connect(func() -> void: step(1))

	func step(direction: int) -> void:
		index = posmod(index + direction, options.size())
		_on_change.call(index)
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
			Sound.play(&"ui_click")
			step(-1 if event.is_action_pressed("ui_left") else 1)
			accept_event()

	func _draw() -> void:
		super()
		var font := UiKit.display_font()
		var value := "‹   %s   ›" % String(options[index]).to_upper()
		var baseline := size.y * 0.5 + 7.0
		draw_string(font, Vector2(size.x - 300.0, baseline), value, HORIZONTAL_ALIGNMENT_RIGHT, 260.0, 18,
			Color.WHITE if is_lit() else UiKit.TEXT_DIM)


## A map choice: preview image (if captured) and name; the chosen one is framed in the accent.
class MapCard extends Button:
	var index: int
	var _preview: Texture2D
	var _chosen: bool = false
	var _accent: Color = UiKit.CRIMSON

	func _init(map_index: int) -> void:
		index = map_index
		text = MatchSettings.MAP_NAMES[map_index]
		custom_minimum_size = Vector2(176, 128)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		focus_mode = Control.FOCUS_ALL
		flat = true
		var empty := StyleBoxEmpty.new()
		for state in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
			add_theme_stylebox_override(state, empty)
		for color_name in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
			add_theme_color_override(color_name, Color.TRANSPARENT)
		var path := MAP_PREVIEW % map_index
		if ResourceLoader.exists(path):
			_preview = load(path) as Texture2D
		mouse_entered.connect(func() -> void:
			Sound.play(&"ui_hover", null, -6.0, 0.0)
			queue_redraw())
		mouse_exited.connect(func() -> void: queue_redraw())
		focus_entered.connect(func() -> void: queue_redraw())
		focus_exited.connect(func() -> void: queue_redraw())
		pressed.connect(func() -> void: Sound.play(&"ui_click"))

	func set_state(chosen: bool, accent: Color) -> void:
		_chosen = chosen
		_accent = accent
		queue_redraw()

	func _draw() -> void:
		var image := Rect2(Vector2.ZERO, Vector2(size.x, size.y - 28.0))
		var lit := (_chosen or has_focus() or is_hovered()) and not disabled
		if _preview != null:
			# Crop to fill the card without squashing the 16:9 capture.
			var texture_size := _preview.get_size()
			var scale := maxf(image.size.x / texture_size.x, image.size.y / texture_size.y)
			var source_size := image.size / scale
			var source := Rect2((texture_size - source_size) * 0.5, source_size)
			draw_texture_rect_region(_preview, image, source, Color(1, 1, 1, 1.0 if lit or _chosen else (0.2 if disabled else 0.6)))
		else:
			draw_rect(image, Color(0.14, 0.13, 0.18))
		if _chosen:
			draw_rect(image.grow(2.0), _accent.lightened(0.25), false, 3.0)
		else:
			draw_rect(image, Color(UiKit.TEXT, 0.6) if lit else Color(1, 1, 1, 0.12), false, 1.0)
		var font := UiKit.title_font()
		var font_size := 13
		while font_size > 9 and font.get_string_size(text.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > size.x - 4.0:
			font_size -= 1
		draw_string(font, Vector2(0, size.y - 7.0), text.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size,
			Color.WHITE if _chosen else (UiKit.TEXT if lit else UiKit.TEXT_DIM))
