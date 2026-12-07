class_name ArenaMatch
extends Node
## Runs a best-of-N duel: countdown, fight, slow-motion knockout, round results, match end,
## plus the HUD and pause menu. Rounds reload the arena scene; the score lives in MatchSettings.

enum State { COUNTDOWN, FIGHTING, KNOCKOUT, ROUND_OVER, MATCH_OVER }

const ELEMENT_COLORS: Dictionary = {
	&"fire": Color(1.0, 0.42, 0.12),
	&"water": Color(0.2, 0.7, 1.0),
	&"earth": Color(0.62, 0.48, 0.28),
	&"air": Color(0.82, 0.95, 1.0),
}
const ABILITY_KEYS: Array[String] = ["Q", "E", "R", "F", "C"]
const ABILITY_IDS: Array[StringName] = [&"q", &"e", &"r", &"f", &"c"]
const MAIN_MENU_SCENE: String = "res://scenes/ui/main_menu.tscn"

signal round_ended(player_won: bool)

@export var player_path: NodePath
@export var opponent_path: NodePath
@export var show_crosshair: bool = true
## Tests turn this off to start fighting immediately.
@export var countdown_enabled: bool = true
## Online duel: the pause menu doesn't stop the game, and leaving closes the connection.
@export var online: bool = false
@export_range(0.05, 1.0, 0.05) var knockout_time_scale: float = 0.2
@export_range(0.2, 4.0, 0.1) var knockout_real_seconds: float = 1.6

var player: Node3D
var opponent: Node3D
var state: State = State.COUNTDOWN
## Kept for older callers/tests: true once this round has been decided.
var match_over: bool = false

var _settings: Node
var _player_health: HealthComponent
var _opponent_health: HealthComponent
var _player_abilities: AbilityController
var _opponent_abilities: AbilityController
var _player_bar: ProgressBar
var _opponent_bar: ProgressBar
var _player_label: Label
var _opponent_label: Label
var _special_label: Label
var _heat_bar: ProgressBar
var _heat_fill: StyleBoxFlat
var _heat_label: Label
var _message: Label
var _sub_message: Label
var _round_label: Label
var _score_row: HBoxContainer
var _fade: ColorRect
var _hud_root: Control
var _pause_layer: CanvasLayer
var _pause_menu: Control
var _settings_panel: SettingsPanel
var _end_layer: CanvasLayer
var _message_token: int = 0

func _ready() -> void:
	player = get_node_or_null(player_path) as Node3D
	opponent = get_node_or_null(opponent_path) as Node3D
	if player == null or opponent == null:
		push_error("ArenaMatch needs both player_path and opponent_path.")
		return
	# Keep running while paused so the pause key can unpause; gameplay timers below opt out.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_settings = get_tree().root.get_node_or_null(^"MatchSettings")
	var feel := get_tree().root.get_node_or_null(^"GameFeel")
	if feel != null:
		feel.call("reset_time")
	_player_health = HealthComponent.find_on(player)
	_opponent_health = HealthComponent.find_on(opponent)
	_player_abilities = player.get_node_or_null("AbilityController") as AbilityController
	_opponent_abilities = opponent.get_node_or_null("AbilityController") as AbilityController
	_apply_rival_element()
	_build_hud()
	_build_pause_menu()
	_player_health.health_changed.connect(_on_health_changed.bind(_player_bar))
	_opponent_health.health_changed.connect(_on_health_changed.bind(_opponent_bar))
	_player_health.depleted.connect(_on_knockout.bind(false))
	_opponent_health.depleted.connect(_on_knockout.bind(true))
	_on_health_changed(_player_health.current_health, _player_health.maximum_health, _player_bar)
	_on_health_changed(_opponent_health.current_health, _opponent_health.maximum_health, _opponent_bar)
	_update_score_display()
	Sound.music("battle")
	create_tween().tween_property(_fade, "color:a", 0.0, 0.45)
	if countdown_enabled:
		_run_countdown()
	else:
		state = State.FIGHTING

func _apply_rival_element() -> void:
	var brain := opponent.get_node_or_null("AIFighterBrain") as AIFighterBrain
	if brain == null or _settings == null:
		return
	brain.select_element((int(_settings.call("get_rival_element")) + 1) as AIFighterBrain.ElementChoice)
	brain.apply_difficulty(int(_settings.get("ai_difficulty")))

# --- Round flow -------------------------------------------------------------------------

func _run_countdown() -> void:
	state = State.COUNTDOWN
	_set_fighters_active(false)
	var round_number := int(_settings.get("round_number")) if _settings != null else 1
	var final_round := _settings != null and int(_settings.get("player_score")) == int(_settings.get("rounds_to_win")) - 1 \
		and int(_settings.get("rival_score")) == int(_settings.get("rounds_to_win")) - 1
	await _wait(0.5)
	_flash_message("FINAL ROUND" if final_round else "ROUND %d" % round_number, 1.0, Color.WHITE, 60)
	await _wait(1.1)
	for count in ["3", "2", "1"]:
		Sound.play(&"countdown_beep", null, 0.0, 0.0)
		_flash_message(count, 0.55, UiKit.ACCENT, 96)
		await _wait(0.6)
	Sound.play(&"fight_go", null, 0.0, 0.0)
	_flash_message("FIGHT!", 0.7, Color(1.0, 0.85, 0.4), 96)
	state = State.FIGHTING
	_set_fighters_active(true)

func _on_knockout(player_won: bool) -> void:
	if state != State.FIGHTING and state != State.COUNTDOWN:
		return
	state = State.KNOCKOUT
	match_over = true
	_set_fighters_active(false)
	var feel := get_tree().root.get_node_or_null(^"GameFeel")
	if feel != null:
		feel.call("slow_motion", knockout_time_scale, knockout_real_seconds)
		feel.call("fov_kick", -14.0, knockout_real_seconds + 0.4)
		feel.call("shake", 0.55)
	Sound.play(&"ko_sting", null, 2.0, 0.0)
	_flash_message("K.O.", knockout_real_seconds, Color(1.0, 0.3, 0.2), 120)
	var match_decided := false
	if _settings != null:
		match_decided = bool(_settings.call("record_round", player_won))
	round_ended.emit(player_won)
	_update_score_display()
	await _wait_real(knockout_real_seconds + 0.3)
	if match_decided:
		_show_match_end(player_won)
		return
	state = State.ROUND_OVER
	_flash_message("ROUND TO YOU" if player_won else "ROUND TO RIVAL", 1.8, Color(0.5, 1.0, 0.6) if player_won else Color(1.0, 0.45, 0.4), 64)
	await _wait_real(1.9)
	await _fade_out()
	_reload_arena()

func _set_fighters_active(active: bool) -> void:
	for fighter in [player, opponent]:
		var movement := fighter as CharacterMovement
		if movement != null:
			movement.set_input_locked(not active)
		var abilities := fighter.get_node_or_null("AbilityController") as AbilityController
		if abilities != null:
			abilities.enabled = active
			if not active:
				for ability_id in [&"q", &"e", &"r"]:
					abilities.cancel_ability(ability_id)
	var brain := opponent.get_node_or_null("AIFighterBrain") as AIFighterBrain
	if brain != null:
		brain.active = active and _opponent_health.is_alive()

func _reload_arena() -> void:
	# Only change scenes when this arena *is* the running scene (not when embedded in a test).
	if not _is_scene_root_match():
		return
	get_tree().reload_current_scene()

func _is_scene_root_match() -> bool:
	var scene := get_tree().current_scene
	return scene != null and (owner == scene or (owner == null and get_parent() == scene))

func _go_to_main_menu() -> void:
	get_tree().paused = false
	var feel := get_tree().root.get_node_or_null(^"GameFeel")
	if feel != null:
		feel.call("reset_time")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var scene_root := _is_scene_root_match()
	if online:
		var network := get_tree().root.get_node_or_null(^"Network")
		if network != null:
			network.call("leave")
	if scene_root:
		get_tree().change_scene_to_file(MAIN_MENU_SCENE)

func _rematch() -> void:
	get_tree().paused = false
	if _settings != null:
		_settings.call("start_new_match")
	await _fade_out()
	_reload_arena()

# --- Match end --------------------------------------------------------------------------

func _show_match_end(player_won: bool) -> void:
	state = State.MATCH_OVER
	Sound.play(&"victory" if player_won else &"defeat", null, 0.0, 0.0)
	_message.visible = false
	_sub_message.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_set_camera_capture(false)
	_end_layer = CanvasLayer.new()
	_end_layer.layer = 20
	add_child(_end_layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.0)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end_layer.add_child(dim)
	create_tween().tween_property(dim, "color:a", 0.55, 0.4)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end_layer.add_child(center)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 18)
	center.add_child(column)
	var title := UiKit.label("VICTORY" if player_won else "DEFEAT", 110, Color(1.0, 0.85, 0.35) if player_won else Color(0.85, 0.3, 0.3), 16)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var score := UiKit.label("%d  —  %d" % [_score(true), _score(false)], 40, Color.WHITE, 10)
	score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(score)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	column.add_child(buttons)
	var rematch := UiKit.button("Rematch")
	rematch.custom_minimum_size = Vector2(200, 56)
	rematch.pressed.connect(_rematch)
	buttons.add_child(rematch)
	# Online rematches go back through the lobby.
	rematch.visible = not online
	var menu := UiKit.button("Main Menu")
	menu.custom_minimum_size = Vector2(200, 56)
	menu.pressed.connect(_go_to_main_menu)
	buttons.add_child(menu)
	column.modulate.a = 0.0
	column.scale = Vector2(0.9, 0.9)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(column, "modulate:a", 1.0, 0.35)
	tween.tween_property(column, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if online:
		menu.grab_focus()
	else:
		rematch.grab_focus()

func _score(for_player: bool) -> int:
	if _settings == null:
		return 0
	return int(_settings.get("player_score" if for_player else "rival_score"))

# --- Pause ------------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and state != State.MATCH_OVER:
		if _settings_panel != null and _settings_panel.visible:
			return
		get_viewport().set_input_as_handled()
		set_paused(not _pause_layer.visible)

func set_paused(paused: bool) -> void:
	# Online the world keeps running for the other player; the menu is just an overlay.
	if not online:
		get_tree().paused = paused
	_pause_layer.visible = paused
	if paused:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_settings_panel.visible = false
		_pause_menu.visible = true
		(_pause_menu.find_child("Resume", true, false) as Button).grab_focus()
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _build_pause_menu() -> void:
	_pause_layer = CanvasLayer.new()
	_pause_layer.layer = 30
	_pause_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	_pause_layer.visible = false
	add_child(_pause_layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_layer.add_child(center)
	_pause_menu = UiKit.panel(380.0)
	center.add_child(_pause_menu)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	_pause_menu.add_child(column)
	var title := UiKit.label("PAUSED", 40, UiKit.ACCENT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var entries := [["Resume", func() -> void: set_paused(false)],
		["Settings", func() -> void:
			_pause_menu.visible = false
			_settings_panel.open()],
		["Restart Match", func() -> void:
			get_tree().paused = false
			_pause_layer.visible = false
			_rematch()],
		["Main Menu", _go_to_main_menu],
		["Quit Game", func() -> void: get_tree().quit()]]
	for entry in entries:
		if online and entry[0] == "Restart Match":
			continue
		var button := UiKit.button(entry[0])
		button.name = String(entry[0]).replace(" ", "")
		button.pressed.connect(entry[1])
		column.add_child(button)
	_settings_panel = SettingsPanel.new()
	_settings_panel.visible = false
	center.add_child(_settings_panel)
	_settings_panel.closed.connect(func() -> void:
		_pause_menu.visible = true
		(_pause_menu.find_child("Settings", true, false) as Button).grab_focus())

func _set_camera_capture(enabled: bool) -> void:
	var camera := player.get_node_or_null("CameraRig") as ThirdPersonCamera
	if camera != null:
		camera.capture_on_click = enabled

# --- HUD messages -----------------------------------------------------------------------

func _flash_message(text: String, hold: float, color: Color, size: int) -> void:
	_message_token += 1
	var token := _message_token
	_message.text = text
	_message.add_theme_font_size_override("font_size", size)
	_message.add_theme_color_override("font_color", color)
	_message.visible = true
	_message.pivot_offset = _message.size * 0.5
	_message.scale = Vector2(1.6, 1.6)
	_message.modulate.a = 0.0
	var tween := create_tween().set_ignore_time_scale(true).set_parallel(true)
	tween.tween_property(_message, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_message, "modulate:a", 1.0, 0.12)
	await _wait_real(hold)
	if token == _message_token and state != State.MATCH_OVER:
		create_tween().set_ignore_time_scale(true).tween_property(_message, "modulate:a", 0.0, 0.15)

func _update_score_display() -> void:
	for child in _score_row.get_children():
		child.queue_free()
	if _settings == null:
		_round_label.text = ""
		return
	var to_win := int(_settings.get("rounds_to_win"))
	_round_label.text = "ROUND %d  ·  FIRST TO %d" % [mini(int(_settings.get("round_number")), to_win * 2 - 1), to_win]
	_score_row.add_child(_pips(_score(true), to_win, Color(0.35, 0.9, 0.5)))
	_score_row.add_child(_pips(_score(false), to_win, Color(0.95, 0.35, 0.3)))

## One round-win pip per round needed; filled ones are rounds already won.
func _pips(score: int, to_win: int, color: Color) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for index in range(to_win):
		var pip := Panel.new()
		pip.custom_minimum_size = Vector2(16, 16)
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var won := index < score
		pip.add_theme_stylebox_override("panel", UiKit.box_style(color if won else Color(0, 0, 0, 0.45), 8, Color(1, 1, 1, 0.85) if not won else color.lightened(0.4), 2))
		row.add_child(pip)
	return row

func _fade_out() -> void:
	var tween := create_tween().set_ignore_time_scale(true)
	tween.tween_property(_fade, "color:a", 1.0, 0.35)
	await tween.finished

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout

func _wait_real(seconds: float) -> void:
	await get_tree().create_timer(seconds, false, false, true).timeout

# --- HUD --------------------------------------------------------------------------------

func _process(_delta: float) -> void:
	if _player_label == null:
		return
	_update_fighter_label(_player_label, "YOU", _player_abilities)
	_update_fighter_label(_opponent_label, "RIVAL", _opponent_abilities)
	if _player_abilities != null:
		var parts: PackedStringArray = []
		for index in range(ABILITY_IDS.size()):
			var ability := _player_abilities.get_ability(ABILITY_IDS[index])
			if ability == null:
				continue
			var remaining := _player_abilities.get_cooldown_remaining(ABILITY_IDS[index])
			parts.append("[%s] %s %s" % [ABILITY_KEYS[index], ability.display_name, "✓" if remaining <= 0.0 else "%.1f" % remaining])
		var movement := player as CharacterMovement
		if movement != null and movement.can_levitate:
			parts.append("Float %d%%" % roundi(movement.get_levitate_fraction() * 100.0))
		if movement != null and movement.can_ice_rail:
			parts.append("Ice %d%%" % roundi(movement.get_rail_fraction() * 100.0))
		var element := _player_abilities.get_element()
		if element != null and not element.passive_name.is_empty() and not element.uses_heat:
			parts.append("· %s" % element.passive_name)
		_special_label.text = "   ".join(parts)
		_update_heat(_player_abilities)

func _update_heat(abilities: AbilityController) -> void:
	var row := _heat_bar.get_parent() as Control
	row.visible = abilities.uses_heat()
	if not row.visible:
		return
	var fraction := abilities.get_heat_fraction()
	_heat_bar.max_value = 1.0
	_heat_bar.value = fraction
	if abilities.is_overheated():
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.02)
		_heat_fill.bg_color = Color(1.0, 0.15 + 0.2 * pulse, 0.05)
		_heat_label.text = "OVERHEATED"
		_heat_label.add_theme_color_override("font_color", Color(1.0, 0.3, 0.1))
	else:
		_heat_fill.bg_color = Color(1.0, 0.85, 0.2).lerp(Color(1.0, 0.18, 0.05), fraction)
		_heat_label.text = "HEAT %d%%  ·  cooldowns x%.1f" % [roundi(fraction * 100.0), abilities.get_cooldown_rate()]
		_heat_label.add_theme_color_override("font_color", Color(1.0, 0.75, 0.4) if fraction < 0.8 else Color(1.0, 0.35, 0.15))

func _update_fighter_label(label: Label, title: String, abilities: AbilityController) -> void:
	var element := abilities.get_element() if abilities != null else null
	if element == null:
		label.text = title
		return
	label.text = "%s  ·  %s" % [title, element.display_name.to_upper()]
	label.add_theme_color_override("font_color", ELEMENT_COLORS.get(element.element_id, Color.WHITE))

func _on_health_changed(current: float, maximum: float, bar: ProgressBar) -> void:
	bar.max_value = maximum
	bar.value = current

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "HUD"
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)

	var left := _make_fighter_panel(root, false, Color(0.25, 0.85, 0.45), 620.0)
	_player_label = left[0]
	_player_bar = left[1]
	_special_label = _make_label(16)
	(left[2] as VBoxContainer).add_child(_special_label)
	var heat_row := HBoxContainer.new()
	heat_row.add_theme_constant_override("separation", 8)
	(left[2] as VBoxContainer).add_child(heat_row)
	_heat_bar = ProgressBar.new()
	_heat_bar.custom_minimum_size = Vector2(220, 12)
	_heat_bar.show_percentage = false
	_heat_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var heat_background := StyleBoxFlat.new()
	heat_background.bg_color = Color(0, 0, 0, 0.55)
	heat_background.set_corner_radius_all(3)
	_heat_fill = StyleBoxFlat.new()
	_heat_fill.set_corner_radius_all(3)
	_heat_bar.add_theme_stylebox_override("background", heat_background)
	_heat_bar.add_theme_stylebox_override("fill", _heat_fill)
	heat_row.add_child(_heat_bar)
	_heat_label = _make_label(15)
	heat_row.add_child(_heat_label)
	heat_row.visible = false
	var right := _make_fighter_panel(root, true, Color(0.9, 0.25, 0.25))
	_opponent_label = right[0]
	_opponent_bar = right[1]

	_message = _make_label(72)
	_message.set_anchors_preset(Control.PRESET_CENTER)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_message.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_message.grow_vertical = Control.GROW_DIRECTION_BOTH
	_message.position.y -= 90.0
	_message.add_theme_constant_override("outline_size", 14)
	_message.visible = false
	root.add_child(_message)
	_sub_message = _make_label(26)
	_sub_message.set_anchors_preset(Control.PRESET_CENTER)
	_sub_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub_message.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_sub_message.position.y -= 10.0
	_sub_message.visible = false
	root.add_child(_sub_message)

	var round_box := VBoxContainer.new()
	round_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	round_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	round_box.offset_top = 14.0
	round_box.alignment = BoxContainer.ALIGNMENT_CENTER
	round_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(round_box)
	_round_label = _make_label(18)
	_round_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	round_box.add_child(_round_label)
	_score_row = HBoxContainer.new()
	_score_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_score_row.add_theme_constant_override("separation", 40)
	_score_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	round_box.add_child(_score_row)

	var help := _make_label(14)
	help.text = "LMB combo · Q/RMB, E, R, F, C abilities · 1-4 element · Space jump · Shift sprint · Ctrl dodge · Water: skate + Space/Ctrl to ride an ice rail · Esc pause"
	help.modulate = Color(1, 1, 1, 0.6)
	help.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	help.grow_horizontal = Control.GROW_DIRECTION_BOTH
	help.grow_vertical = Control.GROW_DIRECTION_BEGIN
	help.position.y -= 12.0
	root.add_child(help)

	if show_crosshair:
		_build_crosshair(root)

	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 1)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_fade)
	_hud_root = root


func _build_crosshair(root: Control) -> void:
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_CENTER)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(holder)
	var dot := ColorRect.new()
	dot.color = Color(1, 1, 1, 0.9)
	dot.size = Vector2(4, 4)
	dot.position = Vector2(-2, -2)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(dot)
	for offset in [Vector2(-14, -1), Vector2(8, -1), Vector2(-1, -14), Vector2(-1, 8)]:
		var tick := ColorRect.new()
		tick.color = Color(1, 1, 1, 0.55)
		tick.size = Vector2(6, 2) if absf(offset.x) > 2.0 else Vector2(2, 6)
		tick.position = offset
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(tick)

func _make_fighter_panel(root: Control, right_side: bool, fill_color: Color, panel_width: float = 340.0) -> Array:
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(340, 0)
	box.add_theme_constant_override("separation", 4)
	var anchor := 1.0 if right_side else 0.0
	box.anchor_left = anchor
	box.anchor_right = anchor
	box.offset_left = -360.0 if right_side else 20.0
	box.offset_right = -20.0 if right_side else 20.0 + panel_width
	box.offset_top = 16.0
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(box)
	var label := _make_label(20)
	if right_side:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	box.add_child(label)
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(340, 22)
	bar.show_percentage = false
	bar.size_flags_horizontal = Control.SIZE_SHRINK_END if right_side else Control.SIZE_SHRINK_BEGIN
	bar.fill_mode = ProgressBar.FILL_END_TO_BEGIN if right_side else ProgressBar.FILL_BEGIN_TO_END
	var background := StyleBoxFlat.new()
	background.bg_color = Color(0, 0, 0, 0.55)
	background.set_corner_radius_all(4)
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("background", background)
	bar.add_theme_stylebox_override("fill", fill)
	box.add_child(bar)
	return [label, bar, box]

func _make_label(font_size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
