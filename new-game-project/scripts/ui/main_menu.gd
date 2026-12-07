class_name MainMenu
extends Node3D
## Title screen: live arena backdrop with a showcase fighter, element pick, match options.

const DUEL_SCENE: String = "res://scenes/arenas/duel_arena.tscn"
const ARENA_ENVIRONMENT: PackedScene = preload("res://scenes/arenas/valley_environment.tscn")
const SHOWCASE_FIGHTER: PackedScene = preload("res://scenes/actors/enemies/ai_fighter.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/actors/player/player.tscn")
const ELEMENT_FILES: Array[String] = ["fire", "water", "earth", "air"]
const PASSIVES: Array[String] = [
	"Heat: every move heats you up and speeds up your cooldowns. Max it out and you overheat.",
	"Hold Sprint to ice skate: carve fast turns and glide on momentum.",
	"Your stone walls stay standing for the whole match.",
	"Double jump, and hold Jump while falling to float.",
]
const CAST_CLIPS: Array[StringName] = [&"Punch_Cross", &"Spell_Simple_Shoot", &"ual2/OverhandThrow", &"Spell_Simple_Shoot"]

var _settings: Node
var _camera: Camera3D
var _fighter: CharacterMovement
var _aura: OmniLight3D
var _orbit: float = 0.0
var _element_buttons: Array[Button] = []
var _kit_label: Label
var _passive_label: Label
var _menu_panel: Control
var _settings_panel: SettingsPanel
var _lobby_panel: OnlineLobbyPanel
var _fade: ColorRect

func _ready() -> void:
	_settings = get_tree().root.get_node("MatchSettings")
	get_tree().paused = false
	var feel := get_tree().root.get_node_or_null(^"GameFeel")
	if feel != null:
		feel.call("reset_time")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_backdrop()
	_build_ui()
	Sound.music("menu")
	_select_element(int(_settings.get("player_element")), false)

func _process(delta: float) -> void:
	_orbit += delta * 0.12
	var focus := Vector3(0.0, 1.3, 0.0) + (Vector3(0.0, _fighter.global_position.y, 0.0) if _fighter != null else Vector3.ZERO)
	var offset := Vector3(sin(_orbit) * 5.2, 1.0, cos(_orbit) * 5.2)
	_camera.global_position = focus + offset
	_camera.look_at(focus, Vector3.UP)
	# Shift the framing so the fighter sits right of the menu panel.
	_camera.h_offset = -1.6
	if _fighter != null:
		var to_camera := _camera.global_position - _fighter.global_position
		_fighter.face_direction(Vector3(to_camera.x, 0.0, to_camera.z), 0.5)

func _build_backdrop() -> void:
	add_child(ARENA_ENVIRONMENT.instantiate())
	_camera = Camera3D.new()
	_camera.fov = 55.0
	_camera.current = true
	add_child(_camera)
	_fighter = SHOWCASE_FIGHTER.instantiate() as CharacterMovement
	# Show the player's own models (the showcase body is the rival scene with the player's model set).
	var rig := _fighter.get_node("VisualRig") as PlayerAnimationController
	var player_rig := PLAYER_SCENE.instantiate()
	rig.element_models = (player_rig.get_node("VisualRig") as PlayerAnimationController).element_models
	player_rig.free()
	add_child(_fighter)
	_fighter.global_position = Vector3(0.0, 3.0, 0.0)
	var brain := _fighter.get_node("AIFighterBrain") as AIFighterBrain
	brain.active = false
	brain.set_physics_process(false)
	_aura = OmniLight3D.new()
	_aura.light_energy = 2.0
	_aura.omni_range = 6.0
	_fighter.add_child(_aura)
	_aura.position = Vector3(0.0, 1.2, 0.8)

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(root)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	margin.offset_right = 600.0
	for side in ["left", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 36)
	root.add_child(margin)
	_menu_panel = UiKit.panel()
	margin.add_child(_menu_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	_menu_panel.add_child(column)

	column.add_child(UiKit.label("ELEMENTAL ARENA", 54, Color(1.0, 0.86, 0.55), 10))
	column.add_child(UiKit.label("Master an element. Outfight your rival.", 18, Color(1, 1, 1, 0.65), 4))
	column.add_child(_spacer(6))
	column.add_child(UiKit.label("CHOOSE YOUR ELEMENT", 18, UiKit.ACCENT))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	column.add_child(grid)
	for index in range(4):
		var button := UiKit.button(MatchSettings.ELEMENT_NAMES[index], MatchSettings.ELEMENT_COLORS[index], 20)
		button.toggle_mode = true
		button.custom_minimum_size = Vector2(118, 52)
		button.pressed.connect(_select_element.bind(index, true))
		grid.add_child(button)
		_element_buttons.append(button)
	_kit_label = UiKit.label("", 17, Color.WHITE, 4)
	_kit_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_kit_label.custom_minimum_size = Vector2(500, 0)
	column.add_child(_kit_label)
	_passive_label = UiKit.label("", 16, Color(1, 1, 1, 0.75), 4)
	_passive_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_passive_label.custom_minimum_size = Vector2(500, 0)
	column.add_child(_passive_label)
	column.add_child(_spacer(4))

	column.add_child(_option_row("Rival", ["Random", "Fire", "Water", "Earth", "Air"], int(_settings.get("rival_element")) + 1,
		func(index: int) -> void: _settings.set("rival_element", index - 1)))
	column.add_child(_option_row("Map", MatchSettings.MAP_NAMES, int(_settings.get("map_index")),
		func(index: int) -> void: _settings.set("map_index", index)))
	column.add_child(_option_row("Rival AI", MatchSettings.DIFFICULTY_NAMES, int(_settings.get("ai_difficulty")),
		func(index: int) -> void: _settings.set("ai_difficulty", index)))
	var rounds_index := clampi(int(_settings.get("rounds_to_win")) - 1, 0, 2)
	column.add_child(_option_row("Match", ["Single round", "Best of 3", "Best of 5"], rounds_index,
		func(index: int) -> void: _settings.set("rounds_to_win", index + 1)))
	var switching := CheckBox.new()
	switching.text = "Allow switching elements mid-fight (1-4 / D-pad)"
	switching.button_pressed = bool(_settings.get("free_element_switching"))
	switching.add_theme_font_size_override("font_size", 16)
	switching.toggled.connect(func(on: bool) -> void: _settings.set("free_element_switching", on))
	column.add_child(switching)
	column.add_child(_spacer(6))

	var fight := UiKit.button("FIGHT", Color(1.0, 0.6, 0.25), 30)
	fight.custom_minimum_size = Vector2(0, 64)
	fight.pressed.connect(_start_match)
	column.add_child(fight)
	var online_button := UiKit.button("PLAY ONLINE", Color(0.45, 0.8, 1.0), 22)
	online_button.custom_minimum_size = Vector2(0, 48)
	online_button.pressed.connect(func() -> void:
		_menu_panel.visible = false
		_lobby_panel.open())
	column.add_child(online_button)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	column.add_child(row)
	var settings_button := UiKit.button("Settings")
	settings_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings_button.pressed.connect(func() -> void:
		_menu_panel.visible = false
		_settings_panel.open())
	row.add_child(settings_button)
	var quit := UiKit.button("Quit")
	quit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quit.pressed.connect(func() -> void: get_tree().quit())
	row.add_child(quit)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	_settings_panel = SettingsPanel.new()
	_settings_panel.visible = false
	center.add_child(_settings_panel)
	_settings_panel.closed.connect(func() -> void:
		_menu_panel.visible = true
		settings_button.grab_focus())
	_lobby_panel = OnlineLobbyPanel.new()
	_lobby_panel.visible = false
	center.add_child(_lobby_panel)
	_lobby_panel.closed.connect(func() -> void:
		_menu_panel.visible = true
		online_button.grab_focus())

	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 1)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_fade)
	create_tween().tween_property(_fade, "color:a", 0.0, 0.6)
	fight.grab_focus()

func _select_element(index: int, celebrate: bool) -> void:
	_settings.set("player_element", index)
	for button_index in range(_element_buttons.size()):
		_element_buttons[button_index].set_pressed_no_signal(button_index == index)
	var element := load("res://resources/elements/%s.tres" % ELEMENT_FILES[index]) as ElementDefinition
	var names := {}
	for ability in element.abilities:
		names[ability.ability_id] = ability.display_name
	_kit_label.text = "Q  %s     E  %s     R  %s
F  %s     C  %s" % [names.get(&"q", "-"), names.get(&"e", "-"), names.get(&"r", "-"), names.get(&"f", "-"), names.get(&"c", "-")]
	_passive_label.text = "%s: %s" % [element.passive_name, element.passive_description] if not element.passive_name.is_empty() else PASSIVES[index]
	var color: Color = MatchSettings.ELEMENT_COLORS[index]
	_aura.light_color = color
	var brain := _fighter.get_node("AIFighterBrain") as AIFighterBrain
	brain.select_element((index + 1) as AIFighterBrain.ElementChoice)
	if celebrate:
		var rig := _fighter.get_node("VisualRig") as PlayerAnimationController
		rig.play_action(CAST_CLIPS[index], 1.4)
		Sound.play([&"fire_burst", &"water_splash", &"rock_crack", &"wind_gust"][index], _fighter.global_position + Vector3.UP, -2.0)
		Vfx.burst(_fighter.global_position + Vector3.UP * 1.2, color, 40, 6.0, 0.08, 0.6, 1.0, Vector3.UP, 180.0)
		Vfx.ring(_fighter.global_position, 2.4, color, 0.45)

func _start_match() -> void:
	_settings.call("start_new_match")
	var tween := create_tween()
	tween.tween_property(_fade, "color:a", 1.0, 0.35)
	await tween.finished
	get_tree().change_scene_to_file(String(_settings.call("get_map_scene")))

func _option_row(title: String, options: Array, selected: int, on_select: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var label := UiKit.label(title, 18)
	label.custom_minimum_size.x = 90
	row.add_child(label)
	var picker := OptionButton.new()
	for option in options:
		picker.add_item(option)
	picker.select(clampi(selected, 0, options.size() - 1))
	picker.add_theme_font_size_override("font_size", 18)
	picker.custom_minimum_size = Vector2(220, 40)
	picker.item_selected.connect(on_select)
	row.add_child(picker)
	return row

func _spacer(height: float) -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size.y = height
	return spacer
