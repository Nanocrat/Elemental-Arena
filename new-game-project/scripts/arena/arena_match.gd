class_name ArenaMatch
extends Node
## Runs a 1v1 round: builds the HUD, watches both fighters' health, and handles restart.

const ELEMENT_COLORS: Dictionary = {
	&"fire": Color(1.0, 0.42, 0.12),
	&"water": Color(0.2, 0.7, 1.0),
	&"earth": Color(0.62, 0.48, 0.28),
	&"air": Color(0.82, 0.95, 1.0),
}
const ABILITY_KEYS: Array[String] = ["Q", "E", "R"]
const ABILITY_IDS: Array[StringName] = [&"q", &"e", &"r"]

@export var player_path: NodePath
@export var opponent_path: NodePath
@export var show_crosshair: bool = true

var player: Node3D
var opponent: Node3D
var match_over: bool = false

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

func _ready() -> void:
	player = get_node_or_null(player_path) as Node3D
	opponent = get_node_or_null(opponent_path) as Node3D
	if player == null or opponent == null:
		push_error("ArenaMatch needs both player_path and opponent_path.")
		return
	_player_health = HealthComponent.find_on(player)
	_opponent_health = HealthComponent.find_on(opponent)
	_player_abilities = player.get_node_or_null("AbilityController") as AbilityController
	_opponent_abilities = opponent.get_node_or_null("AbilityController") as AbilityController
	_build_hud()
	_player_health.health_changed.connect(_on_health_changed.bind(_player_bar))
	_opponent_health.health_changed.connect(_on_health_changed.bind(_opponent_bar))
	_player_health.depleted.connect(_end_match.bind(false))
	_opponent_health.depleted.connect(_end_match.bind(true))
	_on_health_changed(_player_health.current_health, _player_health.maximum_health, _player_bar)
	_on_health_changed(_opponent_health.current_health, _opponent_health.maximum_health, _opponent_bar)
	_show_message("FIGHT!", 1.2)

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
		_special_label.text = "   ".join(parts)
		_update_heat(_player_abilities)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart_match"):
		restart()

func restart() -> void:
	get_tree().reload_current_scene()

func _end_match(player_won: bool) -> void:
	if match_over:
		return
	match_over = true
	for fighter in [player, opponent]:
		var movement := fighter as CharacterMovement
		if movement != null:
			movement.set_input_locked(true)
	var brain := opponent.get_node_or_null("AIFighterBrain") as AIFighterBrain
	if brain != null:
		brain.active = false
	_show_message(("VICTORY" if player_won else "DEFEAT") + "\nPress Enter to fight again", 0.0)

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

func _show_message(text: String, hide_after: float) -> void:
	_message.text = text
	_message.visible = true
	if hide_after > 0.0:
		get_tree().create_timer(hide_after).timeout.connect(func() -> void:
			if not match_over:
				_message.visible = false)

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

	_message = _make_label(44)
	_message.set_anchors_preset(Control.PRESET_CENTER)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_message.grow_vertical = Control.GROW_DIRECTION_BOTH
	_message.position.y -= 80.0
	_message.visible = false
	root.add_child(_message)

	var help := _make_label(14)
	help.text = "LMB combo · Q/RMB, E, R abilities · 1-4 element · Space jump (Air: double jump, hold to float) · Shift sprint (Water: ice skate) · Ctrl dodge · Enter restart"
	help.modulate = Color(1, 1, 1, 0.6)
	help.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	help.grow_horizontal = Control.GROW_DIRECTION_BOTH
	help.grow_vertical = Control.GROW_DIRECTION_BEGIN
	help.position.y -= 12.0
	root.add_child(help)

	if show_crosshair:
		var crosshair := ColorRect.new()
		crosshair.color = Color(1, 1, 1, 0.8)
		crosshair.custom_minimum_size = Vector2(4, 4)
		crosshair.size = Vector2(4, 4)
		crosshair.set_anchors_preset(Control.PRESET_CENTER)
		crosshair.position -= Vector2(2, 2)
		crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(crosshair)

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
