class_name ArenaMatch
extends Node
## Runs a best-of-N duel: countdown, fight, slow-motion knockout, round results, match end,
## plus the HUD and pause menu. Rounds reload the arena scene; the score lives in MatchSettings.

enum State { COUNTDOWN, FIGHTING, KNOCKOUT, ROUND_OVER, MATCH_OVER }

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
var _hud: MatchHud
var _message: Label
var _sub_message: Label
var _fade: ColorRect
var _pause_layer: CanvasLayer
var _pause_menu: Control
var _settings_panel: SettingsPanel
var _end_layer: CanvasLayer
var _message_token: int = 0
var _rematch_button: Button
## Training mode (offline only): no countdown or rounds; a knockout just refills both fighters.
var _training: bool = false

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
	if _settings != null and int(_settings.get("round_number")) > 1:
		if _player_abilities != null:
			_player_abilities.set_ultimate_charge(float(_settings.get("player_ultimate_charge")))
		if _opponent_abilities != null:
			_opponent_abilities.set_ultimate_charge(float(_settings.get("rival_ultimate_charge")))
	_training = not online and _settings != null and bool(_settings.get("training_mode"))
	_build_hud()
	_build_pause_menu()
	if _training:
		add_child(TrainingPanel.new(self))
	_player_health.depleted.connect(_on_knockout.bind(false))
	_opponent_health.depleted.connect(_on_knockout.bind(true))
	_update_score_display()
	Sound.music("battle")
	create_tween().tween_property(_fade, "color:a", 0.0, 0.45)
	if online:
		# Wait until both players have loaded this round, then everyone counts down together.
		_set_fighters_active(false)
		var network := get_tree().root.get_node(^"Network")
		network.connect("round_start", _begin_online_round, CONNECT_ONE_SHOT)
		network.connect("rematch_votes_changed", _on_rematch_votes)
		_sub_message.text = "Waiting for your opponent…"
		_sub_message.visible = true
		network.call("mark_round_ready")
	elif countdown_enabled and not _training:
		_run_countdown()
	else:
		state = State.FIGHTING

func _begin_online_round() -> void:
	_sub_message.visible = false
	if countdown_enabled:
		_run_countdown()
	else:
		state = State.FIGHTING
		_set_fighters_active(true)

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
	if _training:
		_training_knockout(player_won)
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
	if _settings != null:
		_settings.set("player_ultimate_charge", _player_abilities.ultimate_charge if _player_abilities != null else 0.0)
		_settings.set("rival_ultimate_charge", _opponent_abilities.ultimate_charge if _opponent_abilities != null else 0.0)
	_reload_arena()

## Training: flash K.O., then both fighters get back up at full health; nothing is scored.
func _training_knockout(player_won: bool) -> void:
	state = State.KNOCKOUT
	Sound.play(&"ko_sting", null, 0.0, 0.0)
	_flash_message("K.O.", 1.0, Color(1.0, 0.3, 0.2), 96)
	await _wait(1.4)
	for health in [_player_health, _opponent_health]:
		health.current_health = health.maximum_health
		health.health_changed.emit(health.maximum_health, health.maximum_health)
	var fallen := opponent if player_won else player
	var rig := fallen.get_node_or_null("VisualRig") as PlayerAnimationController
	if rig != null:
		rig.revive()
	state = State.FIGHTING
	_set_fighters_active(true)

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
	center.theme = UiKit.theme()
	_end_layer.add_child(center)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 18)
	center.add_child(column)
	var title := UiKit.label("VICTORY" if player_won else "DEFEAT", 104, Color(0.95, 0.92, 0.97) if player_won else UiKit.CRIMSON.lightened(0.15), 14)
	title.add_theme_font_override("font", UiKit.title_font())
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var score := UiKit.label("%d  —  %d" % [_score(true), _score(false)], 40, Color.WHITE, 10)
	score.add_theme_font_override("font", UiKit.title_font())
	score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(score)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	column.add_child(buttons)
	var rematch := PlateButton.new("REMATCH", UiKit.CRIMSON, 22, true)
	rematch.name = "Rematch"
	rematch.custom_minimum_size = Vector2(260, 54)
	_rematch_button = rematch
	if online:
		rematch.pressed.connect(func() -> void:
			rematch.disabled = true
			rematch.text = "WAITING…"
			get_tree().root.get_node(^"Network").call("request_rematch"))
	else:
		rematch.pressed.connect(_rematch)
	buttons.add_child(rematch)
	var menu := PlateButton.new("MAIN MENU", UiKit.CRIMSON, 22)
	menu.centered = true
	menu.custom_minimum_size = Vector2(260, 54)
	menu.pressed.connect(_go_to_main_menu)
	buttons.add_child(menu)
	column.modulate.a = 0.0
	column.scale = Vector2(0.9, 0.9)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(column, "modulate:a", 1.0, 0.35)
	tween.tween_property(column, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	rematch.grab_focus()

func _on_rematch_votes(votes: int, needed: int) -> void:
	if _rematch_button != null and is_instance_valid(_rematch_button):
		_rematch_button.text = "REMATCH  %d/%d" % [votes, needed]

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
	center.theme = UiKit.theme()
	_pause_layer.add_child(center)
	_pause_menu = UiKit.facet_panel()
	_pause_menu.custom_minimum_size.x = 380.0
	center.add_child(_pause_menu)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	_pause_menu.add_child(column)
	column.add_child(UiKit.header("Paused", UiKit.CRIMSON, 26))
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
		var button := PlateButton.new(String(entry[0]).to_upper(), UiKit.CRIMSON, 20)
		button.custom_minimum_size = Vector2(330, 44)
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
	if _settings == null:
		_hud.set_score(1, 1, 0, 0)
		return
	_hud.set_score(int(_settings.get("round_number")), int(_settings.get("rounds_to_win")), _score(true), _score(false))

func _fade_out() -> void:
	var tween := create_tween().set_ignore_time_scale(true)
	tween.tween_property(_fade, "color:a", 1.0, 0.35)
	await tween.finished

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout

func _wait_real(seconds: float) -> void:
	await get_tree().create_timer(seconds, false, false, true).timeout

# --- HUD --------------------------------------------------------------------------------

func _build_hud() -> void:
	_hud = MatchHud.new()
	_hud.name = "HUD"
	add_child(_hud)
	_hud.setup(player, opponent, show_crosshair, online)
	_message = _hud.message
	_sub_message = _hud.sub_message
	_fade = _hud.fade
