class_name MainMenu
extends Control
## The front end: one long painted scroll (InkLandscape) with a screen at each stop along it.
## Going to another screen travels there, so the menus feel like one place.
## Main menu → element select → match setup → fight; or Play online → host or join → … → lobby.
## Also training, settings and credits.

const CAST_SOUNDS: Array[StringName] = [&"fire_burst", &"water_splash", &"rock_crack", &"wind_gust", &"zap", &"shadow_whoosh", &"blade_ring"]
## [heading, what] pairs.
const CREDITS: Array = [["Game design and development", "Osama"],
	["Fighters, arenas, bending animations and effects", "Made in Blender for Elemental Arena"],
	["Sound and music", "Generated for Elemental Arena"],
	["Animation libraries and base characters", "Quaternius (CC0)"],
	["Combat moves, idles and double jumps", "Mixamo (Adobe)"],
	["Lettering", "Protest Revolution, Yusei Magic, Yuji Boku and Cinzel (SIL Open Font License)"],
	["Engine", "Godot 4.4"]]
## Where each screen lies along the scroll (px at the nearest layer).
const PLACES: Dictionary = {Screen.MAIN: 0.0, Screen.SELECT: 1500.0, Screen.SETUP: 2500.0, Screen.CREDITS: -1300.0, Screen.LESSONS: 700.0}
const CONNECT_PLACE: float = -1200.0
const SETTINGS_PLACE: float = -1800.0
const LOBBY_PLACE: float = 3500.0

enum Screen { MAIN, SELECT, SETUP, CREDITS, LESSONS }

var screen: Screen = Screen.MAIN

var _landscape: InkLandscape
var _main_screen: MainScreen
var _select_screen: ElementSelectScreen
var _setup_screen: MatchSetupScreen
var _credits_screen: CreditsScreen
var _lesson_screen: LessonScreen
var _settings_panel: SettingsPanel
var _lobby_panel: OnlineLobbyPanel
var _connect_panel: OnlineConnectPanel
var _name_prompt: NamePrompt
var _online_mode: bool = false
## Training: element select goes straight into the training arena (no match setup).
var _training_mode: bool = false

func _ready() -> void:
	get_tree().paused = false
	var feel := get_tree().root.get_node_or_null(^"GameFeel")
	if feel != null:
		feel.call("reset_time")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	MatchSettings.training_mode = false
	MatchSettings.lesson = -1
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = InkKit.theme()
	_build()
	Sound.music("menu")
	_select_screen.select(MatchSettings.player_element, false)
	_landscape.pigment = _select_screen.accent
	_landscape.paint_in(1.9)
	# First launch: ask for the name other players will see online.
	if MatchSettings.player_name.is_empty():
		_landscape.calm = 0.75
		_name_prompt.enter()
		_name_prompt.ask()
	else:
		_show(MatchSettings.menu_opens_at as Screen)
	MatchSettings.menu_opens_at = Screen.MAIN
	# Coming back from a dropped online match: say why.
	var network := get_tree().root.get_node_or_null(^"Network")
	if network != null and not String(network.get("last_end_reason")).is_empty():
		_toast(String(network.get("last_end_reason")))
		network.set("last_end_reason", "")

func _build() -> void:
	_landscape = InkLandscape.new()
	add_child(_landscape)
	_main_screen = MainScreen.new(_landscape)
	add_child(_main_screen)
	_main_screen.chosen.connect(_on_main_choice)
	_select_screen = ElementSelectScreen.new()
	add_child(_select_screen)
	_select_screen.element_changed.connect(_on_element_changed)
	_select_screen.confirmed.connect(_on_fighter_confirmed)
	_select_screen.back.connect(_back_from_select)
	_select_screen.stage_clicked.connect(func() -> void: Sound.play(CAST_SOUNDS[MatchSettings.player_element], null, -2.0))
	_setup_screen = MatchSetupScreen.new()
	add_child(_setup_screen)
	_setup_screen.fight.connect(_on_fight)
	_setup_screen.back.connect(_back_from_setup)
	_credits_screen = CreditsScreen.new()
	add_child(_credits_screen)
	_credits_screen.back.connect(func() -> void: _show(Screen.MAIN))
	_lesson_screen = LessonScreen.new()
	add_child(_lesson_screen)
	_lesson_screen.back.connect(func() -> void: _show(Screen.MAIN))
	_lesson_screen.chosen.connect(func(lesson: int) -> void:
		MatchSettings.lesson = lesson
		_show(Screen.SELECT))
	_settings_panel = SettingsPanel.new()
	add_child(_settings_panel)
	_settings_panel.closed.connect(func() -> void: _show(Screen.MAIN))
	_lobby_panel = OnlineLobbyPanel.new()
	add_child(_lobby_panel)
	_lobby_panel.closed.connect(func() -> void: _show(Screen.MAIN))
	_lobby_panel.change_fighter.connect(func() -> void: _show(Screen.SELECT))
	# Play online: Host → setup → select → lobby; Join → select → lobby (playtest 2026-12-19).
	_connect_panel = OnlineConnectPanel.new()
	add_child(_connect_panel)
	_connect_panel.closed.connect(func() -> void: _show(Screen.MAIN))
	_connect_panel.hosted.connect(func() -> void: _show(Screen.SETUP))
	_connect_panel.joined.connect(func() -> void: _show(Screen.SELECT))
	_name_prompt = NamePrompt.new()
	add_child(_name_prompt)
	_name_prompt.named.connect(func() -> void:
		_name_prompt.leave()
		_show(Screen.MAIN))
	Network.session_ended.connect(func(reason: String) -> void:
		if _online_mode and (screen == Screen.SELECT or screen == Screen.SETUP) and not _lobby_panel.is_open:
			_show(Screen.MAIN)
			if not reason.is_empty():
				_toast(reason))

# --- Going from screen to screen --------------------------------------------------------

func _on_main_choice(what: StringName) -> void:
	_online_mode = what == &"online"
	_training_mode = what == &"training"
	match what:
		&"play":
			MatchSettings.lesson = -1
			_show(Screen.SELECT)
		&"training":
			_show(Screen.LESSONS)
		&"online":
			MatchSettings.game_mode = MatchSettings.GameMode.DUEL  # the lobby picks the online mode
			_main_screen.leave()
			_landscape.go(CONNECT_PLACE, 0.8)
			_connect_panel.open()
		&"settings":
			_main_screen.leave()
			_landscape.go(SETTINGS_PLACE, 0.85)
			_settings_panel.open()
		&"credits":
			_show(Screen.CREDITS)
		&"again":
			MatchSettings.restore_setup()
			_start_match()
		&"quit":
			get_tree().quit()

## Esc (or the controller's B / Start) always steps back one screen.
func _unhandled_input(event: InputEvent) -> void:
	if not (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		return
	if _settings_panel.is_open or _lobby_panel.is_open or _connect_panel.is_open or _name_prompt.is_open or screen == Screen.MAIN:
		return  # those handle their own Back
	get_viewport().set_input_as_handled()
	Sound.play(&"ui_click")
	match screen:
		Screen.SELECT:
			_back_from_select()
		Screen.SETUP:
			_back_from_setup()
		Screen.CREDITS, Screen.LESSONS:
			_show(Screen.MAIN)

func _show(target: Screen) -> void:
	var from := screen
	screen = target
	for other: InkScreen in [_main_screen, _select_screen, _setup_screen, _credits_screen, _lesson_screen, _settings_panel, _lobby_panel, _connect_panel]:
		if other != _screen_of(target):
			other.leave()
	_landscape.go(PLACES[target], 0.0 if target == Screen.MAIN else 0.9)
	match target:
		Screen.MAIN:
			_main_screen.enter()
			_main_screen.focus_on(&"credits" if from == Screen.CREDITS else (&"online" if _online_mode else (&"training" if _training_mode else &"play")))
		Screen.SELECT:
			_select_screen.enter()
			_select_screen.focus_selected()
		Screen.SETUP:
			_setup_screen.open(_online_mode, _select_screen.accent)
		Screen.CREDITS:
			_credits_screen.enter()
			_credits_screen.focus_back()
		Screen.LESSONS:
			_lesson_screen.enter()
			_lesson_screen.focus_next()

func _screen_of(target: Screen) -> InkScreen:
	return {Screen.MAIN: _main_screen, Screen.SELECT: _select_screen, Screen.SETUP: _setup_screen, Screen.CREDITS: _credits_screen, Screen.LESSONS: _lesson_screen}[target]

func _on_fighter_confirmed() -> void:
	if _training_mode:
		MatchSettings.training_mode = true
		_start_match()
	elif _online_mode:
		_select_screen.leave()
		_landscape.go(LOBBY_PLACE, 0.9)
		_lobby_panel.open()
	else:
		_show(Screen.SETUP)

func _on_fight() -> void:
	if _online_mode:
		_show(Screen.SELECT)   # the host picks a fighter after the map
	else:
		_start_match()

## Back out of element select: online the host returns to match setup and a joiner leaves the
## lobby; offline it's the main menu.
func _back_from_select() -> void:
	if _online_mode and bool(Network.is_host()):
		_show(Screen.SETUP)
		return
	if _online_mode:
		Network.leave()
	_show(Screen.LESSONS if _training_mode else Screen.MAIN)

func _back_from_setup() -> void:
	if _online_mode:
		Network.leave()
		_show(Screen.MAIN)
	else:
		_show(Screen.SELECT)

func _on_element_changed(index: int, celebrate: bool) -> void:
	_landscape.set_pigment(InkKit.pigment(MatchSettings.ELEMENT_IDS[index]))
	Network.update_local_element()
	if celebrate:
		Sound.play(CAST_SOUNDS[index], null, -2.0)

func _start_match() -> void:
	if LoadingScreen.is_busy():
		return
	# Headless runs are tests: they must not change what the player's own "Play again" does.
	if not MatchSettings.training_mode and DisplayServer.get_name() != "headless":
		MatchSettings.remember_setup()
	MatchSettings.start_new_match()
	LoadingScreen.change_scene(MatchSettings.get_map_scene())

func _toast(text: String) -> void:
	var toast := InkText.new(false, 20, InkKit.SEAL)
	toast.text = text
	toast.set_anchors_preset(Control.PRESET_TOP_WIDE)
	toast.offset_top = 22.0
	toast.offset_bottom = 54.0
	add_child(toast)
	toast.write(0.4, 0.4)
	var tween := toast.create_tween()
	tween.tween_interval(5.0)
	tween.tween_callback(toast.dry.bind(0.5))
	tween.tween_interval(0.6)
	tween.tween_callback(toast.queue_free)


## The title, the list, and the player's fighter in ink on the hill under the sun.
class MainScreen extends InkScreen:
	signal chosen(what: StringName)

	const ENTRIES: Array = [["Play", &"play", "Fight bots, alone or with allies."], ["Play online", &"online", "Host a match, or join a friend's."],
		["Training", &"training", "Lessons with Master Oru, or free training."], ["Settings", &"settings", "Controls, keys, sound, graphics, accessibility."],
		["Credits", &"credits", "Who and what made this."], ["Quit", &"quit", "Leave the arena."]]
	const FIGURE_HEIGHT: float = 236.0

	var _landscape: InkLandscape
	var _titles: Array[InkText] = []
	var _buttons: Dictionary = {}
	var _hint: Label
	var _version: Label
	var _tag: PatchNotes.UpdateTag
	var _notes: PatchNotes
	var _again: PlateButton
	var _again_about: Label
	var _figure: TextureRect
	var _brush: ShaderMaterial = ShaderMaterial.new()
	var _element: int = -1
	var _palette: int = 0

	func _init(landscape: InkLandscape) -> void:
		super()
		_landscape = landscape
		_figure = TextureRect.new()
		_figure.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_figure.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_figure.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_brush.shader = SplashArt.FIGHTER_SHADER
		_brush.set_shader_parameter("silhouette", 1.0)
		_brush.set_shader_parameter("rim", 0.0)
		_brush.set_shader_parameter("breath_px", 1.6)
		_figure.material = _brush
		add_child(_figure)
		for line in [["Elemental", 62.0], ["Arena", 158.0]]:
			var title := InkText.new(true, 104)
			title.text = line[0]
			title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			title.add_theme_constant_override("outline_size", 0)
			put(title, Rect2(62.0, line[1], 620.0, 126.0))
			_titles.append(title)
		for index in range(ENTRIES.size()):
			var entry: Array = ENTRIES[index]
			var button := PlateButton.new(entry[0], 31)
			button.pressed.connect(func() -> void: chosen.emit(entry[1]))
			button.focus_entered.connect(func() -> void: _hint.text = entry[2])
			put(button, Rect2(48.0, 306.0 + index * 50.0, 260.0, 48.0))
			_buttons[entry[1]] = button
		_hint = InkKit.label("", 16)
		put(_hint, Rect2(66.0, -86.0, 460.0, 26.0), Vector2(0.0, 1.0))
		_version = InkKit.label("Version %s" % Network.version, 13, false, Color(InkKit.INK, 0.5))
		put(_version, Rect2(66.0, -42.0, 300.0, 22.0), Vector2(0.0, 1.0))
		_tag = PatchNotes.UpdateTag.new()
		put(_tag, Rect2(352.0, 214.0, 208.0, 44.0))
		_notes = PatchNotes.new()
		put(_notes, Rect2(-PatchNotes.WIDTH - 22.0, -364.0, PatchNotes.WIDTH, 340.0), Vector2.ONE)
		_again = PlateButton.new("Play again", 28, InkKit.PAPER)
		_again.pressed.connect(func() -> void: chosen.emit(&"again"))
		_again.focus_entered.connect(func() -> void: _hint.text = "Your last match, set up the same way.")
		put(_again, Rect2(-282.0, -450.0, 250.0, 44.0), Vector2.ONE)
		_again_about = InkKit.label("", 15)
		_again_about.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		put(_again_about, Rect2(-532.0, -402.0, 490.0, 24.0), Vector2.ONE)

	func _arrive() -> void:
		_titles[0].write(0.55, 0.15)
		_titles[1].write(0.45, 0.40)
		InkMotion.arrive_all(_buttons.values(), 0.35)
		InkMotion.arrive_all([_hint, _version], 0.7)
		InkMotion.arrive(_tag, 0.85, Vector2(0.0, -18.0))
		InkMotion.arrive(_notes, 0.8, Vector2(26.0, 0.0))
		var last := MatchSettings.last_setup
		_again.visible = not last.is_empty()
		_again_about.visible = _again.visible
		if _again.visible:
			_again_about.text = "%s, %s, %s" % [MatchSettings.ELEMENT_NAMES[clampi(int(last.get("player_element", 0)), 0, MatchSettings.ELEMENT_NAMES.size() - 1)],
				MatchSettings.MODE_NAMES[clampi(int(last.get("game_mode", 0)), 0, MatchSettings.MODE_NAMES.size() - 1)],
				MatchSettings.MAP_NAMES[clampi(int(last.get("map_index", 0)), 0, MatchSettings.MAP_NAMES.size() - 1)]]
			InkMotion.arrive_all([_again, _again_about], 0.7, Vector2(26.0, 0.0))
		_stand_fighter()
		_brush.set_shader_parameter("arrived", 0.0)
		create_tween().set_ignore_time_scale(true).tween_property(_brush, "shader_parameter/arrived", 1.0, 1.1).set_delay(0.55)

	func focus_on(what: StringName) -> void:
		(_buttons[what] as Control).grab_focus()

	func _stand_fighter() -> void:
		_figure.texture = SplashArt.art(MatchSettings.player_element, MatchSettings.player_palette)
		for button: PlateButton in _buttons.values():
			button.accent = InkKit.pigment(MatchSettings.ELEMENT_IDS[MatchSettings.player_element])
		var texture := _figure.texture
		if texture == null:
			return
		_figure.size = Vector2(FIGURE_HEIGHT * texture.get_width() / texture.get_height(), FIGURE_HEIGHT)
		_brush.set_shader_parameter("width", 0.8 * texture.get_height() / FIGURE_HEIGHT)

	## The figure belongs to the hill: it leans and travels with it.
	func _process(_delta: float) -> void:
		if visible:
			_figure.position = _landscape.hill_top() + Vector2(-_figure.size.x * 0.5 - 14.0, 9.0 - _figure.size.y)


class CreditsScreen extends InkScreen:
	signal back

	var _title: InkText
	var _back: PlateButton
	var _lines: Array[Control] = []

	func _init() -> void:
		super()
		_back = PlateButton.new("Back", 18)
		_back.title = false
		_back.pressed.connect(func() -> void: back.emit())
		put(_back, Rect2(48, 26, 90, 34))
		_title = InkText.new(true, 64)
		_title.text = "Credits"
		_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		put(_title, Rect2(64, 74, 500, 84))
		for index in range(CREDITS.size()):
			var y := 184.0 + index * 62.0
			var heading := InkKit.label(CREDITS[index][0], 15, false, Color(InkKit.INK, 0.7))
			put(heading, Rect2(68, y, 800, 22))
			var who := InkKit.label(CREDITS[index][1], 21)
			put(who, Rect2(68, y + 20.0, 1000, 30))
			_lines.append_array([heading, who])

	func _arrive() -> void:
		_title.write(0.4, 0.05)
		InkMotion.arrive(_back)
		InkMotion.arrive_all(_lines, 0.1)

	func focus_back() -> void:
		_back.grab_focus()


## First launch: asks for the player's name (Settings can change it later).
class NamePrompt extends InkScreen:
	signal named

	var _title: InkText
	var _field: LineEdit
	var _parts: Array[Control] = []

	func _init() -> void:
		super()
		_title = InkText.new(true, 84)
		_title.text = "Welcome"
		_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		put(_title, Rect2(62, 150, 640, 110))
		var ask_line := InkKit.label("What should other players call you?", 21)
		put(ask_line, Rect2(68, 278, 600, 32))
		_field = LineEdit.new()
		_field.name = "NameField"
		_field.placeholder_text = "Your name"
		_field.max_length = MatchSettings.NAME_MAX_LENGTH
		_field.add_theme_font_size_override("font_size", 28)
		_field.text_submitted.connect(func(_text: String) -> void: _accept())
		put(_field, Rect2(66, 324, 420, 56))
		var later := InkKit.label("You can change it later in Settings.", 15, false, Color(InkKit.INK, 0.7))
		put(later, Rect2(68, 390, 500, 24))
		var enter_seal := SealButton.new("Enter", 26)
		enter_seal.hover_focuses = false
		enter_seal.pressed.connect(_accept)
		put(enter_seal, Rect2(66, 444, 88, 88))
		_parts = [ask_line, _field, later, enter_seal]

	func _arrive() -> void:
		_title.write(0.5, 0.3)
		InkMotion.arrive_all(_parts, 0.6)

	func ask() -> void:
		_field.grab_focus()

	func _accept() -> void:
		var name_now := MatchSettings.clean_name(_field.text)
		if name_now.is_empty():
			_field.placeholder_text = "Type a name first"
			_field.grab_focus()
			return
		MatchSettings.player_name = name_now
		MatchSettings.save_settings()
		named.emit()
