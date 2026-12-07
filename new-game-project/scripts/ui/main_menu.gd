class_name MainMenu
extends Node3D
## Title screen over a live valley backdrop with a showcase fighter.
## Main menu (Play / Play Online / Settings / Quit) leads to the fighter select screen:
## element cards, the chosen element's kit and passive, and the match options.

const ARENA_ENVIRONMENT: PackedScene = preload("res://scenes/arenas/valley_environment.tscn")
const SHOWCASE_FIGHTER: PackedScene = preload("res://scenes/actors/enemies/ai_fighter.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/actors/player/player.tscn")
const TAGLINES: Array[String] = ["Relentless pressure", "Flowing control", "Unbreakable force", "Untouchable movement", "Blinding speed"]
const KIT_ORDER: Array[StringName] = [&"rmb", &"q", &"e", &"r", &"f", &"c", &"x"]
const KIT_KEYS: Array[String] = ["RMB", "Q", "E", "R", "F", "C", "X"]
const CAST_CLIPS: Array[StringName] = [&"bend/palm_strike_r", &"bend/whip_crack_r", &"bend/earth_stomp", &"bend/spin_sweep", &"bend/thunder_clap"]
const VERSION_TEXT: String = "v0.7  ·  online alpha"

enum Screen { MAIN, SELECT }

var _settings: Node
var _camera: Camera3D
var _fighter: CharacterMovement
var _aura: OmniLight3D
var _orbit: float = 0.0
var _framing: float = -1.7
var _ui: Control
var _main_screen: Control
var _select_screen: Control
var _settings_panel: SettingsPanel
var _lobby_panel: OnlineLobbyPanel
var _fade: ColorRect
var _online_mode: bool = false
var _element_cards: Array[ElementCard] = []
var _kit_title: Label
var _kit_tagline: Label
var _kit_list: VBoxContainer
var _passive_title: Label
var _passive_text: Label
var _local_options: Control
var _go_button: Button
var _play_button: Button
var _online_button: Button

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
	_show(Screen.MAIN)
	# Coming back from a dropped online match: say why.
	var network := get_tree().root.get_node_or_null(^"Network")
	if network != null and not String(network.get("last_end_reason")).is_empty():
		_toast(String(network.get("last_end_reason")))
		network.set("last_end_reason", "")

func _process(delta: float) -> void:
	_orbit += delta * 0.1
	var focus := Vector3(0.0, 1.25, 0.0) + (Vector3(0.0, _fighter.global_position.y, 0.0) if _fighter != null else Vector3.ZERO)
	var offset := Vector3(sin(_orbit) * 5.0, 0.9, cos(_orbit) * 5.0)
	_camera.global_position = focus + offset
	_camera.look_at(focus, Vector3.UP)
	_camera.h_offset = _framing
	if _fighter != null:
		var to_camera := _camera.global_position - _fighter.global_position
		_fighter.face_direction(Vector3(to_camera.x, 0.0, to_camera.z), 0.5)

# --- Backdrop ---------------------------------------------------------------------------

func _build_backdrop() -> void:
	add_child(ARENA_ENVIRONMENT.instantiate())
	_camera = Camera3D.new()
	_camera.fov = 50.0
	_camera.current = true
	add_child(_camera)
	_fighter = SHOWCASE_FIGHTER.instantiate() as CharacterMovement
	# Show the player's own models (the showcase body is the rival scene with the player's models set).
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
	_aura.light_energy = 2.2
	_aura.omni_range = 6.0
	_fighter.add_child(_aura)
	_aura.position = Vector3(0.0, 1.2, 0.8)

# --- Screens ----------------------------------------------------------------------------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.theme = UiKit.theme()
	layer.add_child(_ui)
	# A soft dark gradient on the left keeps text readable over the bright valley.
	_ui.add_child(_side_shade())
	_main_screen = _build_main_screen()
	_ui.add_child(_main_screen)
	_select_screen = _build_select_screen()
	_ui.add_child(_select_screen)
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
	_lobby_panel.closed.connect(func() -> void: _show(Screen.SELECT))
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 1)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_fade)
	create_tween().tween_property(_fade, "color:a", 0.0, 0.6)

func _build_main_screen() -> Control:
	var screen := Control.new()
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column := VBoxContainer.new()
	column.anchor_top = 0.5
	column.anchor_bottom = 0.5
	column.offset_left = 90
	column.offset_top = -250
	column.offset_right = 560
	column.add_theme_constant_override("separation", 10)
	screen.add_child(column)
	var emblems := HBoxContainer.new()
	emblems.add_theme_constant_override("separation", 10)
	for index in range(MatchSettings.ELEMENT_IDS.size()):
		emblems.add_child(EmblemIcon.new(UiKit.ELEMENT_IDS[index], 18.0))
	column.add_child(emblems)
	var title := UiKit.label("ELEMENTAL", 92, Color(1.0, 0.9, 0.7), 0)
	title.add_theme_constant_override("line_spacing", -30)
	column.add_child(title)
	var title2 := UiKit.label("ARENA", 92, UiKit.ACCENT, 0)
	title2.position.y -= 30
	column.add_child(title2)
	column.add_child(UiKit.label("Master an element. Outfight your rival.", 20, UiKit.TEXT_DIM, 0))
	column.add_child(_spacer(24))
	_play_button = _menu_button("PLAY", "Duel the AI", func() -> void:
		_online_mode = false
		_show(Screen.SELECT))
	column.add_child(_play_button)
	_online_button = _menu_button("PLAY ONLINE", "Host or join a friend", func() -> void:
		_online_mode = true
		_show(Screen.SELECT))
	column.add_child(_online_button)
	column.add_child(_menu_button("SETTINGS", "Controls, camera, audio", func() -> void:
		_main_screen.visible = false
		_settings_panel.open()))
	column.add_child(_menu_button("QUIT", "", func() -> void: get_tree().quit()))
	var version := UiKit.label(VERSION_TEXT, 14, Color(UiKit.TEXT_DIM, 0.7), 0)
	version.anchor_top = 1.0
	version.anchor_bottom = 1.0
	version.offset_left = 90
	version.offset_top = -40
	screen.add_child(version)
	return screen

func _build_select_screen() -> Control:
	var screen := Control.new()
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Header: back + title.
	var header := HBoxContainer.new()
	header.offset_left = 40
	header.offset_top = 30
	header.add_theme_constant_override("separation", 20)
	screen.add_child(header)
	var back := UiKit.button("‹  BACK", UiKit.ACCENT, 18)
	back.pressed.connect(func() -> void: _show(Screen.MAIN))
	header.add_child(back)
	header.add_child(UiKit.label("CHOOSE YOUR ELEMENT", 34, UiKit.TEXT, 0))

	# Left: the selected element's kit.
	var kit := UiKit.panel(470.0)
	kit.anchor_top = 0.5
	kit.anchor_bottom = 0.5
	kit.offset_left = 40
	kit.offset_top = -365
	kit.offset_right = 510
	screen.add_child(kit)
	var kit_column := VBoxContainer.new()
	kit_column.add_theme_constant_override("separation", 8)
	kit.add_child(kit_column)
	_kit_title = UiKit.label("", 56, UiKit.ACCENT, 0)
	kit_column.add_child(_kit_title)
	_kit_tagline = UiKit.caption("")
	kit_column.add_child(_kit_tagline)
	kit_column.add_child(_spacer(4))
	kit_column.add_child(UiKit.divider())
	_kit_list = VBoxContainer.new()
	_kit_list.add_theme_constant_override("separation", 3)
	kit_column.add_child(_kit_list)
	kit_column.add_child(UiKit.divider())
	_passive_title = UiKit.caption("")
	kit_column.add_child(_passive_title)
	_passive_text = UiKit.label("", 15, UiKit.TEXT_DIM, 0)
	_passive_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_passive_text.custom_minimum_size.x = 410
	kit_column.add_child(_passive_text)

	# Right: match options and the big button.
	var options := UiKit.panel(380.0)
	options.anchor_left = 1.0
	options.anchor_right = 1.0
	options.anchor_top = 0.5
	options.anchor_bottom = 0.5
	options.offset_left = -420
	options.offset_right = -40
	options.offset_top = -190
	screen.add_child(options)
	var option_column := VBoxContainer.new()
	option_column.add_theme_constant_override("separation", 12)
	options.add_child(option_column)
	option_column.add_child(UiKit.caption("MATCH"))
	var local := VBoxContainer.new()
	local.add_theme_constant_override("separation", 10)
	option_column.add_child(local)
	_local_options = local
	local.add_child(_option_row("Rival", ["Random"] + MatchSettings.ELEMENT_NAMES, int(_settings.get("rival_element")) + 1,
		func(index: int) -> void: _settings.set("rival_element", index - 1)))
	local.add_child(_option_row("Difficulty", MatchSettings.DIFFICULTY_NAMES, int(_settings.get("ai_difficulty")),
		func(index: int) -> void: _settings.set("ai_difficulty", index)))
	option_column.add_child(_option_row("Map", MatchSettings.MAP_NAMES, int(_settings.get("map_index")),
		func(index: int) -> void: _settings.set("map_index", index)))
	var rounds_index := clampi(int(_settings.get("rounds_to_win")) - 1, 0, 2)
	option_column.add_child(_option_row("Length", ["Single round", "Best of 3", "Best of 5"], rounds_index,
		func(index: int) -> void: _settings.set("rounds_to_win", index + 1)))
	var switching := CheckBox.new()
	switching.text = "Switch elements mid-fight (1-%d)" % MatchSettings.ELEMENT_IDS.size()
	switching.button_pressed = bool(_settings.get("free_element_switching"))
	switching.add_theme_font_size_override("font_size", 16)
	switching.toggled.connect(func(on: bool) -> void: _settings.set("free_element_switching", on))
	option_column.add_child(switching)
	option_column.add_child(_spacer(6))
	_go_button = UiKit.primary_button("FIGHT", UiKit.ACCENT, 32)
	_go_button.custom_minimum_size = Vector2(0, 66)
	_go_button.pressed.connect(_on_go)
	option_column.add_child(_go_button)

	# Bottom: the four element cards.
	var cards := HBoxContainer.new()
	cards.anchor_left = 0.5
	cards.anchor_right = 0.5
	cards.anchor_top = 1.0
	cards.anchor_bottom = 1.0
	cards.grow_horizontal = Control.GROW_DIRECTION_BOTH
	cards.grow_vertical = Control.GROW_DIRECTION_BEGIN
	cards.offset_bottom = -30
	# Sit the cards in the gap between the kit panel and the match panel.
	cards.offset_left = 50
	cards.offset_right = 50
	cards.add_theme_constant_override("separation", 14)
	screen.add_child(cards)
	for index in range(MatchSettings.ELEMENT_IDS.size()):
		var card := ElementCard.new(index, MatchSettings.ELEMENT_NAMES[index], TAGLINES[index])
		card.pressed.connect(_select_element.bind(index, true))
		cards.add_child(card)
		_element_cards.append(card)
	return screen

## Esc (or the controller's B / Start) always steps back one screen.
func _unhandled_input(event: InputEvent) -> void:
	if not (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		return
	if _settings_panel.visible or _lobby_panel.visible:
		return  # those panels handle their own Back
	if _select_screen.visible:
		get_viewport().set_input_as_handled()
		Sound.play(&"ui_click")
		_show(Screen.MAIN)

func _show(screen: Screen) -> void:
	_settings_panel.visible = false
	_lobby_panel.visible = false
	_main_screen.visible = screen == Screen.MAIN
	_select_screen.visible = screen == Screen.SELECT
	_local_options.visible = not _online_mode
	_go_button.text = "CONTINUE" if _online_mode else "FIGHT"
	var framing := -1.7 if screen == Screen.MAIN else -0.15
	create_tween().tween_property(self, "_framing", framing, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if screen == Screen.MAIN:
		(_online_button if _online_mode else _play_button).grab_focus()
	else:
		_element_cards[int(_settings.get("player_element"))].grab_focus()

func _on_go() -> void:
	if _online_mode:
		_select_screen.visible = false
		_lobby_panel.open()
		create_tween().tween_property(self, "_framing", -2.6, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		_start_match()

# --- Element selection ------------------------------------------------------------------

func _select_element(index: int, celebrate: bool) -> void:
	_settings.set("player_element", index)
	for card_index in range(_element_cards.size()):
		_element_cards[card_index].set_selected(card_index == index)
	var element := load("res://resources/elements/%s.tres" % MatchSettings.ELEMENT_IDS[index]) as ElementDefinition
	var color: Color = UiKit.ELEMENT_COLORS[index]
	_kit_title.text = element.display_name.to_upper()
	_kit_title.add_theme_color_override("font_color", color.lightened(0.15))
	_kit_tagline.text = TAGLINES[index].to_upper()
	_kit_tagline.add_theme_color_override("font_color", Color(color, 0.85))
	for child in _kit_list.get_children():
		child.queue_free()
	for slot in range(KIT_ORDER.size()):
		for ability in element.abilities:
			if ability.ability_id == KIT_ORDER[slot]:
				_kit_list.add_child(_kit_row(KIT_KEYS[slot], ability, color, KIT_ORDER[slot] == &"x"))
	_passive_title.text = "PASSIVE  ·  %s" % element.passive_name.to_upper()
	_passive_title.add_theme_color_override("font_color", color.lightened(0.2))
	_passive_text.text = element.passive_description
	_aura.light_color = color
	var brain := _fighter.get_node("AIFighterBrain") as AIFighterBrain
	brain.select_element((index + 1) as AIFighterBrain.ElementChoice)
	var network := get_tree().root.get_node_or_null(^"Network")
	if network != null:
		network.call("update_local_element")
	if celebrate:
		var rig := _fighter.get_node("VisualRig") as PlayerAnimationController
		rig.play_action(CAST_CLIPS[index], 1.0, true)
		Sound.play([&"fire_burst", &"water_splash", &"rock_crack", &"wind_gust", &"zap"][index], _fighter.global_position + Vector3.UP, -2.0)
		Vfx.burst(_fighter.global_position + Vector3.UP * 1.2, color, 40, 6.0, 0.08, 0.6, 1.0, Vector3.UP, 180.0)
		Vfx.ring(_fighter.global_position, 2.4, color, 0.45)

func _kit_row(key: String, ability: AbilityDefinition, color: Color, ultimate: bool) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.add_child(GlyphIcon.new(ability, color, key, ultimate))
	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", -2)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text)
	var name_label := UiKit.label(ability.display_name.to_upper() + ("   ULTIMATE" if ultimate else ""), 18, color.lightened(0.35) if ultimate else UiKit.TEXT, 0)
	name_label.add_theme_font_override("font", UiKit.display_font())
	text.add_child(name_label)
	var description := UiKit.label(ability.description, 13, UiKit.TEXT_DIM, 0)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.custom_minimum_size.x = 340
	text.add_child(description)
	return row

func _start_match() -> void:
	_settings.call("start_new_match")
	var tween := create_tween()
	tween.tween_property(_fade, "color:a", 1.0, 0.35)
	await tween.finished
	get_tree().change_scene_to_file(String(_settings.call("get_map_scene")))

# --- Widgets ----------------------------------------------------------------------------

func _menu_button(title: String, hint: String, action: Callable) -> Button:
	var button := UiKit.button(title, UiKit.ACCENT, 26)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size = Vector2(380, 58)
	button.pressed.connect(action)
	if not hint.is_empty():
		var hint_label := UiKit.label(hint, 14, UiKit.TEXT_DIM, 0)
		hint_label.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
		hint_label.offset_left = -200
		hint_label.offset_right = -16
		hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		button.add_child(hint_label)
	return button

func _option_row(title: String, options: Array, selected: int, on_select: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var label := UiKit.label(title, 17, UiKit.TEXT_DIM, 0)
	label.custom_minimum_size.x = 96
	row.add_child(label)
	var picker := OptionButton.new()
	for option in options:
		picker.add_item(option)
	picker.select(clampi(selected, 0, options.size() - 1))
	picker.add_theme_font_size_override("font_size", 17)
	picker.custom_minimum_size = Vector2(0, 40)
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.item_selected.connect(on_select)
	row.add_child(picker)
	return row

func _side_shade() -> TextureRect:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0.02, 0.025, 0.04, 0.82))
	gradient.set_color(1, Color(0.02, 0.025, 0.04, 0.0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 256
	texture.height = 4
	var shade := TextureRect.new()
	shade.texture = texture
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.anchor_bottom = 1.0
	shade.anchor_right = 0.55
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return shade

func _toast(text: String) -> void:
	var toast := UiKit.label(text, 20, UiKit.ACCENT, 6)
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


## A selectable element card: emblem, name and a one-line tagline.
class ElementCard extends Button:
	var _index: int
	var _title: String
	var _tagline: String
	var _selected: bool = false
	var _hover: float = 0.0

	func _init(index: int, title: String, tagline: String) -> void:
		_index = index
		_title = title
		_tagline = tagline
		custom_minimum_size = Vector2(128, 138)
		focus_mode = Control.FOCUS_ALL
		flat = true
		var empty := StyleBoxEmpty.new()
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(state, empty)
		mouse_entered.connect(func() -> void: Sound.play(&"ui_hover", null, -6.0, 0.0))
		focus_entered.connect(func() -> void: Sound.play(&"ui_hover", null, -6.0, 0.0))
		pressed.connect(func() -> void: Sound.play(&"ui_click"))

	func set_selected(selected: bool) -> void:
		_selected = selected
		queue_redraw()

	func _process(delta: float) -> void:
		var target := 1.0 if (is_hovered() or has_focus()) else 0.0
		if not is_equal_approx(_hover, target):
			_hover = move_toward(_hover, target, delta * 6.0)
			queue_redraw()

	func _draw() -> void:
		var color: Color = UiKit.ELEMENT_COLORS[_index]
		var rect := Rect2(Vector2.ZERO, size)
		var lift := -6.0 * maxf(_hover, 1.0 if _selected else 0.0)
		rect.position.y += lift
		draw_rect(rect, Color(0.05, 0.06, 0.09, 0.92))
		if _selected:
			draw_rect(Rect2(rect.position, Vector2(rect.size.x, rect.size.y)), Color(color.darkened(0.6), 0.55))
		draw_rect(Rect2(rect.position + Vector2(0, rect.size.y - 4.0), Vector2(rect.size.x, 4.0)), color if _selected else Color(color, 0.35 + _hover * 0.4))
		draw_rect(rect, color if _selected else Color(1, 1, 1, 0.08 + _hover * 0.25), false, 2.0 if _selected else 1.0)
		var center := rect.position + Vector2(rect.size.x * 0.5, 48.0)
		draw_circle(center, 30.0, Color(0, 0, 0, 0.35))
		UiKit.draw_emblem(self, UiKit.ELEMENT_IDS[_index], center, 24.0, color if _selected or _hover > 0.0 else Color(color, 0.7))
		var font := UiKit.display_font()
		draw_string(font, rect.position + Vector2(0, 104.0), _title.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 21, UiKit.TEXT if _selected else UiKit.TEXT_DIM)
		draw_string(UiKit.body_font(), rect.position + Vector2(0, 124.0), _tagline, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 11, Color(color.lightened(0.3), 0.85))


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


## Ability glyph in a small square with its key, for the kit list.
class GlyphIcon extends Control:
	var _glyph: StringName
	var _icon: Texture2D
	var _color: Color
	var _key: String
	var _ultimate: bool

	func _init(ability: AbilityDefinition, color: Color, key: String, ultimate: bool) -> void:
		_glyph = UiKit.glyph_for(ability)
		_icon = UiKit.icon_for(ability)
		_color = color
		_key = key
		_ultimate = ultimate
		custom_minimum_size = Vector2(46, 46)
		size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var box := Rect2(Vector2.ZERO, Vector2(46, 46))
		if _ultimate:
			draw_circle(box.get_center(), 23.0, Color(0.04, 0.05, 0.07, 0.95))
			draw_arc(box.get_center(), 21.0, 0.0, TAU, 40, _color, 2.5, true)
		else:
			draw_rect(box, Color(0.04, 0.05, 0.07, 0.95))
			draw_rect(box, Color(_color, 0.7), false, 1.5)
		if _icon != null:
			draw_texture_rect(_icon, box.grow(-1.0), false)
		else:
			UiKit.draw_glyph(self, _glyph, box.get_center(), 15.0, _color)
		var cap := Rect2(Vector2(-5, -5), Vector2(maxf(18.0, 8.0 * _key.length() + 4.0), 16))
		draw_rect(cap, Color(0.03, 0.035, 0.05, 0.95))
		draw_string(UiKit.display_font(), cap.position + Vector2(0, 12.5), _key, HORIZONTAL_ALIGNMENT_CENTER, cap.size.x, 13, UiKit.ACCENT)
