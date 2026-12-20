class_name MainMenu
extends Node3D
## Front end in the owner's concept style (Documentation: Menu UI Design), over the live
## valley at dusk. Main menu (crimson) → element select (2D splash art, ElementSelectScreen /
## SplashArt, drawn over everything 3D) → match setup (the chosen fighter alone on a stage that
## represents them, ShowcaseStage) → fight, or the online lobby. Also credits and settings.

const ARENA_ENVIRONMENT: PackedScene = preload("res://scenes/arenas/valley_environment.tscn")
const SHOWCASE_FIGHTER: PackedScene = preload("res://scenes/actors/enemies/ai_fighter.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/actors/player/player.tscn")
const CAST_CLIPS: Array[StringName] = [&"bend/palm_strike_r", &"bend/whip_crack_r", &"bend/earth_stomp", &"bend/spin_sweep", &"bend/thunder_clap", &"mixamo/PalmStrike", &"bend/bolt_throw"]
const CAST_SOUNDS: Array[StringName] = [&"fire_burst", &"water_splash", &"rock_crack", &"wind_gust", &"zap", &"shadow_whoosh", &"blade_ring"]
const VERSION_TEXT: String = "v0.8  ·  online alpha"
const TAGLINE: String = "FIGHT.  MASTER.  DOMINATE."
## Camera shots per screen: [position, look-at point].
const SHOT_MAIN: Array[Vector3] = [Vector3(-7.0, 2.6, 4.0), Vector3(3.5, 8.5, -40.0)]
## Element select / match setup: the camera is shifted (h_offset) so the fighter sits left of
## the panels (ShowcaseStage gives the shot itself). The fighter is staged during element select
## too (hidden under the splash) so match setup opens on them at once.
const SELECT_SHIFT: float = 1.4
const CREDITS: Array[String] = ["ELEMENTAL ARENA", "", "Game design and development — Osama",
	"Fighters, arenas, bending animations and effects — made in Blender for Elemental Arena",
	"Sound effects — generated for Elemental Arena", "",
	"Animation libraries and base characters — Quaternius (CC0)",
	"Combat moves, idles and double jumps — Mixamo (Adobe)",
	"Cinzel typeface — SIL Open Font License", "Made with Godot 4.4"]

enum Screen { MAIN, SELECT, SETUP, CREDITS }

var screen: Screen = Screen.MAIN

var _camera: Camera3D
var _shot: Array[Vector3] = SHOT_MAIN.duplicate()
var _look: Vector3 = SHOT_MAIN[1]
var _shift: float = 0.0
var _fighters: Array[CharacterMovement] = []
var _aura: OmniLight3D
var _stage: ShowcaseStage
var _shown: int = -1
var _ui: Control
var _main_screen: Control
var _select_screen: ElementSelectScreen
var _setup_screen: MatchSetupScreen
var _credits_screen: Control
var _settings_panel: SettingsPanel
var _lobby_panel: OnlineLobbyPanel
var _connect_panel: OnlineConnectPanel
var _name_prompt: PanelContainer
var _fade: ColorRect
var _online_mode: bool = false
## TRAINING: element select goes straight into the training arena (no match setup).
var _training_mode: bool = false
var _play_button: PlateButton
var _online_button: PlateButton
var _credits_button: PlateButton

func _ready() -> void:
	get_tree().paused = false
	var feel := get_tree().root.get_node_or_null(^"GameFeel")
	if feel != null:
		feel.call("reset_time")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	MatchSettings.training_mode = false
	_build_backdrop()
	_build_ui()
	Sound.music("menu")
	_select_screen.select(MatchSettings.player_element, false)
	_show(Screen.MAIN)
	_camera.global_position = _shot[0]
	# First launch: ask for the name other players will see online.
	if MatchSettings.player_name.is_empty():
		_open_name_prompt()
	# Coming back from a dropped online match: say why.
	var network := get_tree().root.get_node_or_null(^"Network")
	if network != null and not String(network.get("last_end_reason")).is_empty():
		_toast(String(network.get("last_end_reason")))
		network.set("last_end_reason", "")

func _process(delta: float) -> void:
	var blend := 1.0 - exp(-delta * 4.0)
	_camera.global_position = _camera.global_position.lerp(_shot[0], blend)
	_look = _look.lerp(_shot[1], blend)
	_camera.look_at(_look, Vector3.UP)
	_camera.h_offset = lerpf(_camera.h_offset, _shift, blend)
	if _shown >= 0:
		_fighters[_shown].rotation.y = ShowcaseStage.facing_yaw(_shown)

# --- Backdrop ---------------------------------------------------------------------------

func _build_backdrop() -> void:
	var environment := ARENA_ENVIRONMENT.instantiate() as Node3D
	add_child(environment)
	var extras := _dusk(environment)
	_stage = ShowcaseStage.new()
	_stage.name = "ShowcaseStage"
	add_child(_stage)
	_stage.setup(environment, extras)
	_camera = Camera3D.new()
	_camera.fov = 50.0
	_camera.current = true
	add_child(_camera)
	var player_rig := PLAYER_SCENE.instantiate()
	var player_models: Variant = (player_rig.get_node("VisualRig") as PlayerAnimationController).element_models
	player_rig.free()
	for index in range(MatchSettings.ELEMENT_IDS.size()):
		# Showcase bodies are the rival scene wearing the player's models, with the AI switched off.
		var fighter := SHOWCASE_FIGHTER.instantiate() as CharacterMovement
		(fighter.get_node("VisualRig") as PlayerAnimationController).element_models = player_models
		add_child(fighter)
		fighter.global_position = Vector3(0.0, -50.0, 0.0)   # placed on its stage when shown
		var brain := fighter.get_node("AIFighterBrain") as AIFighterBrain
		brain.active = false
		brain.set_physics_process(false)
		brain.select_element((index + 1) as AIFighterBrain.ElementChoice)
		_fighters.append(fighter)
		_park(fighter)
	_aura = OmniLight3D.new()
	_aura.light_energy = 2.4
	_aura.omni_range = 4.5
	add_child(_aura)

## The valley scene itself is lit for dusk (violet sky, low warm sun), shared with the match;
## the menu only adds the braziers' glow at the castle gate. Returns those lights (they belong
## to the valley, so ShowcaseStage hides them on the other stages).
func _dusk(_environment: Node) -> Array[Node3D]:
	var lights: Array[Node3D] = []
	# Braziers' glow at the castle gate (the light only; the castle kit supplies the stonework).
	for side in [-1.0, 1.0]:
		var glow := OmniLight3D.new()
		glow.light_color = Color(1.0, 0.45, 0.2)
		glow.light_energy = 3.0
		glow.omni_range = 9.0
		glow.position = Vector3(side * 5.0, 2.5, -27.0)
		add_child(glow)
		lights.append(glow)
	return lights

## A fighter off stage: hidden and frozen (the arena under it may leave the tree).
func _park(fighter: CharacterMovement) -> void:
	fighter.visible = false
	fighter.process_mode = Node.PROCESS_MODE_DISABLED

## Puts fighter `index` alone on its stage and frames the shot.
func _stage_fighter(index: int) -> void:
	for fighter in _fighters:
		_park(fighter)
	var shot := _stage.show_element(index, UiKit.menu_accent(index))
	var fighter := _fighters[index]
	(fighter.get_node("VisualRig") as PlayerAnimationController).set_palette(MatchSettings.player_palette)
	fighter.process_mode = Node.PROCESS_MODE_INHERIT
	fighter.global_position = (shot[0] as Vector3) + Vector3.UP * 0.05
	fighter.velocity = Vector3.ZERO
	fighter.visible = true
	_shown = index
	_shot = [shot[1], shot[2]]
	_aura.global_position = fighter.global_position + Vector3(0.0, 1.4, 1.2)

# --- Screens ----------------------------------------------------------------------------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.theme = UiKit.theme()
	layer.add_child(_ui)
	_ui.add_child(_shade())
	_main_screen = _build_main_screen()
	_ui.add_child(_main_screen)
	_select_screen = ElementSelectScreen.new()
	_select_screen.element_changed.connect(_on_element_changed)
	_select_screen.palette_changed.connect(func(colour: int) -> void:
		if _shown >= 0:
			(_fighters[_shown].get_node("VisualRig") as PlayerAnimationController).set_palette(colour))
	_select_screen.confirmed.connect(func() -> void:
		if _training_mode:
			MatchSettings.training_mode = true
			_start_match()
		elif _online_mode:
			_open_lobby()
		else:
			_show(Screen.SETUP))
	_select_screen.back.connect(_back_from_select)
	_select_screen.stage_clicked.connect(func() -> void: _on_element_changed(MatchSettings.player_element, true))
	_ui.add_child(_select_screen)
	_setup_screen = MatchSetupScreen.new()
	_setup_screen.fight.connect(_on_fight)
	_setup_screen.back.connect(_back_from_setup)
	_ui.add_child(_setup_screen)
	_credits_screen = _build_credits_screen()
	_ui.add_child(_credits_screen)
	var overlay := CenterContainer.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(overlay)
	_settings_panel = SettingsPanel.new()
	_settings_panel.visible = false
	overlay.add_child(_settings_panel)
	_settings_panel.closed.connect(func() -> void: _show(Screen.MAIN))
	_lobby_panel = OnlineLobbyPanel.new()
	_lobby_panel.visible = false
	overlay.add_child(_lobby_panel)
	_lobby_panel.closed.connect(func() -> void: _show(Screen.MAIN))
	_lobby_panel.change_fighter.connect(func() -> void: _show(Screen.SELECT))
	# PLAY ONLINE: Host → setup → select → lobby; Join → select → lobby (playtest 2026-12-19).
	_connect_panel = OnlineConnectPanel.new()
	_connect_panel.visible = false
	overlay.add_child(_connect_panel)
	_connect_panel.closed.connect(func() -> void: _show(Screen.MAIN))
	_connect_panel.hosted.connect(func() -> void: _show(Screen.SETUP))
	_connect_panel.joined.connect(func() -> void: _show(Screen.SELECT))
	_name_prompt = _build_name_prompt()
	_name_prompt.visible = false
	overlay.add_child(_name_prompt)
	Network.session_ended.connect(func(reason: String) -> void:
		if _online_mode and (screen == Screen.SELECT or screen == Screen.SETUP):
			_show(Screen.MAIN)
			if not reason.is_empty():
				_toast(reason))
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 1)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_fade)
	create_tween().tween_property(_fade, "color:a", 0.0, 0.6)

func _build_main_screen() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sigil := Sigil.new()
	sigil.position = Vector2(150, 30)
	root.add_child(sigil)
	var title := UiKit.label("ELEMENTAL", 76, Color(0.92, 0.9, 0.95), 10)
	title.add_theme_font_override("font", UiKit.title_font())
	title.position = Vector2(70, 70)
	root.add_child(title)
	var title2 := UiKit.label("ARENA", 76, Color(0.92, 0.9, 0.95), 10)
	title2.add_theme_font_override("font", UiKit.title_font())
	title2.position = Vector2(150, 148)
	root.add_child(title2)
	# The six elements as small emblems under the title: the roster at a glance.
	var roster := HBoxContainer.new()
	roster.position = Vector2(84, 240)
	roster.add_theme_constant_override("separation", 14)
	roster.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(roster)
	for element_id in MatchSettings.ELEMENT_IDS:
		var emblem := EmblemIcon.new(element_id, 10.0)
		emblem.modulate = Color(1, 1, 1, 0.75)
		roster.add_child(emblem)
	var column := VBoxContainer.new()
	column.position = Vector2(60, 296)
	column.add_theme_constant_override("separation", 8)
	root.add_child(column)
	_play_button = _menu_entry(column, "PLAY", func() -> void:
		_online_mode = false
		_training_mode = false
		_show(Screen.SELECT))
	_online_button = _menu_entry(column, "PLAY ONLINE", func() -> void:
		_online_mode = true
		_training_mode = false
		MatchSettings.game_mode = MatchSettings.GameMode.DUEL  # the lobby picks the online mode
		_main_screen.visible = false
		_connect_panel.open())
	_menu_entry(column, "TRAINING", func() -> void:
		_online_mode = false
		_training_mode = true
		_show(Screen.SELECT))
	_menu_entry(column, "SETTINGS", func() -> void:
		_main_screen.visible = false
		_settings_panel.open())
	_credits_button = _menu_entry(column, "CREDITS", func() -> void: _show(Screen.CREDITS))
	_menu_entry(column, "QUIT", func() -> void: get_tree().quit())
	var tagline := HBoxContainer.new()
	tagline.add_theme_constant_override("separation", 14)
	tagline.anchor_left = 1.0
	tagline.anchor_right = 1.0
	tagline.offset_left = -420
	tagline.offset_right = -40
	tagline.offset_top = 34
	tagline.alignment = BoxContainer.ALIGNMENT_END
	tagline.add_child(UiKit.Diamond.new(Color(UiKit.TEXT_DIM, 0.8), 5.0))
	var tagline_text := UiKit.label(TAGLINE, 15, Color(0.8, 0.78, 0.85), 3)
	tagline_text.add_theme_font_override("font", UiKit.title_font())
	tagline.add_child(tagline_text)
	tagline.add_child(UiKit.Diamond.new(Color(UiKit.TEXT_DIM, 0.8), 5.0))
	root.add_child(tagline)
	var version := UiKit.label(VERSION_TEXT, 13, Color(UiKit.TEXT_DIM, 0.7), 0)
	version.anchor_top = 1.0
	version.anchor_bottom = 1.0
	version.offset_left = 40
	version.offset_top = -40
	root.add_child(version)
	var hints := UiKit.key_hints([["Enter", "Select"], ["Esc", "Back"]])
	hints.anchor_left = 1.0
	hints.anchor_right = 1.0
	hints.anchor_top = 1.0
	hints.anchor_bottom = 1.0
	hints.offset_left = -260
	hints.offset_right = -40
	hints.offset_top = -46
	hints.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(hints)
	return root

func _menu_entry(column: VBoxContainer, title: String, action: Callable) -> PlateButton:
	var button := PlateButton.new(title, UiKit.CRIMSON, 21)
	button.custom_minimum_size = Vector2(300, 42)
	button.pressed.connect(action)
	column.add_child(button)
	return button

func _build_credits_screen() -> Control:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	var panel := UiKit.facet_panel(UiKit.CRIMSON)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	column.add_child(UiKit.header("Credits"))
	column.add_child(_spacer(6))
	for line in CREDITS:
		var label := UiKit.label(line, 17, UiKit.TEXT if line == line.to_upper() else UiKit.TEXT_DIM, 0)
		label.custom_minimum_size.x = 640
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(label)
	column.add_child(_spacer(10))
	var back := PlateButton.new("BACK", UiKit.CRIMSON, 18)
	back.custom_minimum_size = Vector2(200, 40)
	back.pressed.connect(func() -> void: _show(Screen.MAIN))
	column.add_child(back)
	return center

## Esc (or the controller's B / Start) always steps back one screen.
func _unhandled_input(event: InputEvent) -> void:
	if not (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		return
	if _settings_panel.visible or _lobby_panel.visible or _connect_panel.visible or _name_prompt.visible:
		return  # those panels handle their own Back
	if _online_mode and (screen == Screen.SELECT or screen == Screen.SETUP):
		get_viewport().set_input_as_handled()
		Sound.play(&"ui_click")
		if screen == Screen.SELECT:
			_back_from_select()
		else:
			_back_from_setup()
		return
	var previous := {Screen.SELECT: Screen.MAIN, Screen.SETUP: Screen.SELECT, Screen.CREDITS: Screen.MAIN}
	if previous.has(screen):
		get_viewport().set_input_as_handled()
		Sound.play(&"ui_click")
		_show(previous[screen])

func _show(target: Screen) -> void:
	var from := screen
	screen = target
	_settings_panel.visible = false
	_lobby_panel.visible = false
	_connect_panel.visible = false
	_main_screen.visible = target == Screen.MAIN
	_select_screen.visible = target == Screen.SELECT
	_setup_screen.visible = false
	_credits_screen.visible = target == Screen.CREDITS
	var on_stage := target == Screen.SELECT or target == Screen.SETUP
	_aura.visible = on_stage
	if on_stage:
		if _shown != MatchSettings.player_element:
			_stage_fighter(MatchSettings.player_element)
	else:
		for fighter in _fighters:
			_park(fighter)
		_shown = -1
		_stage.show_valley()
		_shot = SHOT_MAIN.duplicate()
	_shift = SELECT_SHIFT if on_stage else 0.0
	match target:
		Screen.MAIN:
			if from == Screen.CREDITS:
				_credits_button.grab_focus()
			else:
				(_online_button if _online_mode else _play_button).grab_focus()
		Screen.SELECT:
			_select_screen.focus_selected()
		Screen.SETUP:
			_setup_screen.open(_online_mode, _select_screen.accent)
		Screen.CREDITS:
			(_credits_screen.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n is PlateButton)[0] as Control).grab_focus()

func _on_fight() -> void:
	if _online_mode:
		_show(Screen.SELECT)   # the host picks a fighter after the map
	else:
		_start_match()

func _open_lobby() -> void:
	_select_screen.visible = false
	_setup_screen.visible = false
	_lobby_panel.open()

## Back out of element select: online the host returns to match setup and a joiner leaves the
## lobby; offline it's the main menu.
func _back_from_select() -> void:
	if _online_mode and bool(Network.is_host()):
		_show(Screen.SETUP)
	elif _online_mode:
		Network.leave()
		_show(Screen.MAIN)
	else:
		_show(Screen.MAIN)

func _back_from_setup() -> void:
	if _online_mode:
		Network.leave()
		_show(Screen.MAIN)
	else:
		_show(Screen.SELECT)

## First launch: a small card asking for the player's name (Settings can change it later).
func _build_name_prompt() -> PanelContainer:
	var panel := UiKit.facet_panel()
	panel.custom_minimum_size = Vector2(480, 0)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)
	column.add_child(UiKit.header("Welcome"))
	var hint := UiKit.label("What should other players call you online? You can change it later in Settings.", 16, Color(1, 1, 1, 0.75), 4)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = 430
	column.add_child(hint)
	var field := LineEdit.new()
	field.name = "NameField"
	field.placeholder_text = "Your name"
	field.max_length = MatchSettings.NAME_MAX_LENGTH
	field.add_theme_font_size_override("font_size", 22)
	column.add_child(field)
	var confirm := PlateButton.new("CONTINUE", UiKit.CRIMSON, 21, true)
	confirm.custom_minimum_size = Vector2(0, 50)
	column.add_child(confirm)
	var accept := func() -> void:
		var chosen := MatchSettings.clean_name(field.text)
		if chosen.is_empty():
			field.placeholder_text = "Type a name first"
			field.grab_focus()
			return
		MatchSettings.player_name = chosen
		MatchSettings.save_settings()
		Sound.play(&"ui_click")
		_name_prompt.visible = false
		_show(Screen.MAIN)
	confirm.pressed.connect(accept)
	field.text_submitted.connect(func(_text: String) -> void: accept.call())
	return panel

func _open_name_prompt() -> void:
	_main_screen.visible = false
	_name_prompt.visible = true
	(_name_prompt.find_child("NameField", true, false) as LineEdit).grab_focus()

## The 3D side of element select: centre the camera on the chosen fighter, light them, and
## let them show off.
func _on_element_changed(index: int, celebrate: bool) -> void:
	if (screen == Screen.SELECT or screen == Screen.SETUP) and index != _shown:
		_stage_fighter(index)
	var fighter := _fighters[index]
	var color := UiKit.menu_accent(index)
	_aura.light_color = color
	var network := get_tree().root.get_node_or_null(^"Network")
	if network != null:
		network.call("update_local_element")
	if celebrate:
		var rig := fighter.get_node("VisualRig") as PlayerAnimationController
		rig.play_action(CAST_CLIPS[index], 1.0, true)
		Sound.play(CAST_SOUNDS[index], fighter.global_position + Vector3.UP, -2.0)
		Vfx.burst(fighter.global_position + Vector3.UP * 1.2, color, 40, 6.0, 0.08, 0.6, 1.0, Vector3.UP, 180.0)
		Vfx.ring(fighter.global_position, 1.6, color, 0.45)

func _start_match() -> void:
	MatchSettings.start_new_match()
	var tween := create_tween()
	tween.tween_property(_fade, "color:a", 1.0, 0.35)
	await tween.finished
	LoadingScreen.change_scene(MatchSettings.get_map_scene())

# --- Widgets ----------------------------------------------------------------------------

## Darkens the left side (title and list) and the bottom (plates) over the bright valley.
func _shade() -> Control:
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for vertical in [false, true]:
		var gradient := Gradient.new()
		gradient.set_color(0, Color(0.03, 0.025, 0.05, 0.85))
		gradient.set_color(1, Color(0.03, 0.025, 0.05, 0.0))
		var texture := GradientTexture2D.new()
		texture.gradient = gradient
		texture.width = 4 if vertical else 256
		texture.height = 256 if vertical else 4
		if vertical:
			texture.fill_from = Vector2(0, 1)
			texture.fill_to = Vector2(0, 0)
		var shade := TextureRect.new()
		shade.texture = texture
		shade.stretch_mode = TextureRect.STRETCH_SCALE
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if vertical:
			shade.anchor_right = 1.0
			shade.anchor_top = 0.72
			shade.anchor_bottom = 1.0
		else:
			shade.anchor_bottom = 1.0
			shade.anchor_right = 0.5
		holder.add_child(shade)
	return holder

func _toast(text: String) -> void:
	var toast := UiKit.label(text, 20, UiKit.CRIMSON.lightened(0.3), 6)
	toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	toast.offset_top = 30
	_ui.add_child(toast)
	var tween := toast.create_tween()
	tween.tween_interval(4.0)
	tween.tween_property(toast, "modulate:a", 0.0, 0.6)
	tween.tween_callback(toast.queue_free)

func _spacer(height: float) -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size.y = height
	return spacer


## The crimson sigil behind the title: a thin ring crossed by a long vertical spike.
class Sigil extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(220, 240)
		size = custom_minimum_size
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := Vector2(110, 130)
		var red := Color(UiKit.CRIMSON, 0.75)
		draw_arc(c, 86.0, 0.0, TAU, 64, Color(UiKit.CRIMSON, 0.35), 3.0, true)
		draw_arc(c, 74.0, 0.0, TAU, 64, Color(UiKit.CRIMSON, 0.2), 1.5, true)
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -130), c + Vector2(9, -50), c + Vector2(0, -36), c + Vector2(-9, -50)]), red)
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, 110), c + Vector2(7, 50), c + Vector2(0, 40), c + Vector2(-7, 50)]), red)


class EmblemIcon extends Control:
	var _element_id: StringName
	var _radius: float

	func _init(element_id: StringName, radius: float) -> void:
		_element_id = element_id
		_radius = radius
		custom_minimum_size = Vector2(radius * 2.0, radius * 2.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		UiKit.draw_emblem(self, _element_id, size * 0.5, _radius, UiKit.element_color(_element_id))
