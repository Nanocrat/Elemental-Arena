class_name MatchSetupScreen
extends InkScreen
## Match setup after element select: the modes down the left, the map painted in the middle with
## its name, how the match is played on the right, the maps along the foot, then Fight (or Next,
## on the way to the online lobby). Writes straight into MatchSettings.

signal fight
signal back

const LENGTH_NAMES: Array[String] = ["Single round", "Best of 3", "Best of 5"]
## One line per map, in MatchSettings.MAP_NAMES order.
const MAP_LINES: Array[String] = ["Breakable branches and a river that carries you.", "The floor moves and the braziers fall.",
	"Lava underfoot and nowhere cool to stand.", "Thin ice, a whale beneath it, and a wind that carries you.", "Pillars, a gallery, and braziers waiting to tip."]
const PICTURE: Vector2 = Vector2(600.0, 340.0)
const GROUND: float = 124.0

var online: bool = false

var _title: InkText
var _back_button: PlateButton
var _modes: Array[PlateButton] = []
var _mode_hint: Label
var _picture: InkPicture
var _map_name: InkText
var _map_line: Label
var _maps: Array[PlateButton] = []
var _map_row: HBoxContainer
var _rival: InkPicker
var _difficulty: InkPicker
var _length: InkPicker
var _switching: InkPicker
var _ground: InkBar
var _fight_button: SealButton

func _init() -> void:
	super()
	_back_button = PlateButton.new("Back", 18)
	_back_button.title = false
	_back_button.pressed.connect(func() -> void: back.emit())
	put(_back_button, Rect2(48, 26, 90, 34))
	_title = InkText.new(true, 44)
	_title.text = "Set the match"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	put(_title, Rect2(64, 62, 420, 70))
	for index in range(MatchSettings.MODE_NAMES.size()):
		var button := PlateButton.new(MatchSettings.MODE_NAMES[index], 23)
		button.hover_focuses = false
		button.pressed.connect(set_mode.bind(index))
		# Keys and pad: walking the list picks as it goes.
		button.focus_entered.connect(set_mode.bind(index))
		put(button, Rect2(48, 152 + index * 42, 250, 38))
		_modes.append(button)
	_mode_hint = InkKit.paragraph("", 15, 230.0)
	_mode_hint.name = "ModeHint"
	put(_mode_hint, Rect2(66, 460, 230, 90))
	_picture = InkPicture.new()
	put(_picture, Rect2(-PICTURE.x * 0.5 - 10.0, 96, PICTURE.x, PICTURE.y), Vector2(0.5, 0.0))
	_map_name = InkText.new(true, 44)
	put(_map_name, Rect2(-330, 442, 640, 62), Vector2(0.5, 0.0))
	_map_line = InkKit.label("", 16)
	_map_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	put(_map_line, Rect2(-330, 508, 640, 26), Vector2(0.5, 0.0))
	_rival = _picker(0, "Rival", ["Random"] + MatchSettings.ELEMENT_NAMES, MatchSettings.rival_element + 1,
		func(index: int) -> void: MatchSettings.rival_element = index - 1)
	_difficulty = _picker(1, "Bots", MatchSettings.DIFFICULTY_NAMES, MatchSettings.ai_difficulty,
		func(index: int) -> void: MatchSettings.ai_difficulty = index)
	_length = _picker(2, "Length", LENGTH_NAMES, clampi(MatchSettings.rounds_to_win - 1, 0, 2),
		func(index: int) -> void: MatchSettings.rounds_to_win = index + 1)
	_switching = _picker(3, "Switch elements mid-fight", ["Off", "On"], 1 if MatchSettings.free_element_switching else 0,
		func(index: int) -> void: MatchSettings.free_element_switching = index == 1)
	_ground = put_ground(GROUND)
	_map_row = HBoxContainer.new()
	_map_row.add_theme_constant_override("separation", 6)
	put(_map_row, Rect2(48, -88, 1000, 44), Vector2(0.0, 1.0))
	for index in range(MatchSettings.MAP_NAMES.size()):
		var button := PlateButton.new(MatchSettings.MAP_NAMES[index], 20)
		button.hover_focuses = false
		button.pressed.connect(select_map.bind(index))
		button.focus_entered.connect(select_map.bind(index))
		_map_row.add_child(button)
		_maps.append(button)
	_fight_button = SealButton.new("Fight", 28)
	_fight_button.pressed.connect(func() -> void: fight.emit())
	put(_fight_button, Rect2(-148, -112, 88, 88), Vector2.ONE)
	ready.connect(func() -> void:
		for button in _maps:
			button.focus_neighbor_bottom = button.get_path_to(_fight_button)
		_maps[-1].focus_neighbor_right = _maps[-1].get_path_to(_fight_button)
		_fight_button.focus_neighbor_left = _fight_button.get_path_to(_maps[-1])
		for button in _modes:
			button.focus_neighbor_left = button.get_path_to(_back_button))
	select_map(MatchSettings.map_index)

func _picker(place: int, caption: String, names: Array, selected: int, on_change: Callable) -> InkPicker:
	var picker := InkPicker.new(caption, names, selected, on_change)
	put(picker, Rect2(-282, 128 + place * 84, 224, 62), Vector2(1.0, 0.0))
	return picker

## Show the screen for vs AI or online (online hides the modes, Rival and Bots, and says Next).
func open(is_online: bool, pigment: Color) -> void:
	online = is_online
	if online:
		MatchSettings.game_mode = MatchSettings.GameMode.DUEL
	for button in _modes:
		button.visible = not online
		button.accent = pigment
	for picker: InkPicker in [_rival, _difficulty, _length, _switching]:
		picker.accent = pigment
	for button in _maps:
		button.accent = pigment
	# What "Play again" may have changed since the pickers were made.
	_rival.index = MatchSettings.rival_element + 1
	_difficulty.index = MatchSettings.ai_difficulty
	_length.index = clampi(MatchSettings.rounds_to_win - 1, 0, 2)
	_switching.index = 1 if MatchSettings.free_element_switching else 0
	_difficulty.visible = not online
	_fight_button.text = "Next" if online else "Fight"
	set_mode(MatchSettings.game_mode)
	enter()
	(_length if online else _modes[MatchSettings.game_mode] as Control).grab_focus()

func _arrive() -> void:
	_title.write(0.45, 0.05)
	InkMotion.arrive(_back_button)
	InkMotion.arrive_all(_modes + [_mode_hint], 0.06)
	InkMotion.arrive_all([_rival, _difficulty, _length, _switching], 0.12, Vector2(26.0, 0.0))
	_picture.show_picture(_picture.picture, 0.9, false)
	_map_name.write(0.4, 0.25)
	InkMotion.arrive(_map_line, 0.35, Vector2(0.0, 12.0))
	paint(_ground, 0.8)
	InkMotion.arrive(_map_row, 0.2, Vector2(0.0, 26.0))
	InkMotion.arrive(_fight_button, 0.4, Vector2(0.0, 30.0))

func set_mode(index: int) -> void:
	MatchSettings.game_mode = index
	var draft := index == MatchSettings.GameMode.ELEMENT_DRAFT
	var gauntlet := index == MatchSettings.GameMode.GAUNTLET
	# Draft and Gauntlet deal the rival's element; the Gauntlet is a run, not a best-of.
	_rival.visible = not online and not draft and not gauntlet
	_length.visible = not gauntlet
	_switching.visible = not draft
	for place in range(_modes.size()):
		_modes[place].chosen = place == index
	var pickers := [_rival, _difficulty, _length, _switching].filter(func(picker: InkPicker) -> bool: return picker.visible)
	for button in _modes:
		button.focus_neighbor_right = button.get_path_to(pickers[0])
	# Left and right change a picker's value, so up is the way back to the modes.
	(pickers[0] as Control).focus_neighbor_top = pickers[0].get_path_to(_back_button if online else _modes[index])
	_mode_hint.text = "You choose the mode in the lobby, once your friends are in." if online \
		else MatchSettings.MODE_HINTS[clampi(index, 0, MatchSettings.MODE_HINTS.size() - 1)]

func select_map(index: int) -> void:
	var changed := MatchSettings.map_index != index or _picture.picture == null
	MatchSettings.map_index = index
	for place in range(_maps.size()):
		_maps[place].chosen = place == index
	if not changed and _map_name.text == MatchSettings.MAP_NAMES[index]:
		return
	_map_name.say(MatchSettings.MAP_NAMES[index], 44, InkKit.INK)
	_map_line.text = MAP_LINES[index] if index < MAP_LINES.size() else ""
	_picture.show_picture(InkPicture.of_map(index), 0.7 if is_open else 0.0)
	if is_open:
		_map_name.write(0.35)
