class_name TrainingPanel
extends CanvasLayer
## Developer training mode (main menu TRAINING, Stone Arena). Always shows a damage readout;
## F1 opens a dev panel (mouse freed, player input paused) to change the rival, set health,
## toggle god mode / no cooldowns / infinite ultimate, spawn extra AI fighters and dummies,
## slow time down and reset positions. Offline only (ArenaMatch adds it when
## MatchSettings.training_mode is on).

const AI_SCENE: PackedScene = preload("res://scenes/actors/enemies/ai_fighter.tscn")
const DUMMY_SCENE: PackedScene = preload("res://scenes/actors/enemies/training_dummy.tscn")
const TOGGLE_KEY: Key = KEY_F1
## Hits closer together than this (seconds) count as one combo.
const COMBO_GAP: float = 1.6
## Rolling DPS window (seconds).
const DPS_WINDOW: float = 5.0
## With "Refill rival HP" on, the rival refills after this long without taking damage.
const REFILL_DELAY: float = 3.0
const BEHAVIOURS: Array[String] = ["Fight (Easy)", "Fight (Normal)", "Fight (Hard)", "Stand still"]
const SPEEDS: Array[float] = [1.0, 0.5, 0.25]

var god_mode: bool = false
var no_cooldowns: bool = false
var infinite_ultimate: bool = false
var refill_rival: bool = true
## Index into BEHAVIOURS; 3 = the rival stands still.
var rival_behaviour: int = 1

var _match: ArenaMatch
var _player: CharacterMovement
var _rival: CharacterMovement
var _player_health: HealthComponent
var _rival_health: HealthComponent
var _player_abilities: AbilityController
var _spawn_player: Transform3D
var _spawn_rival: Transform3D
var _spawned: Array[Node3D] = []
## [msec, amount] for every hit the player landed on any enemy.
var _hits: Array = []
var _last_hit: float = 0.0
var _combo_hits: int = 0
var _combo_damage: float = 0.0
var _total: float = 0.0
var _last_hit_msec: int = -100000
var _rival_hurt_msec: int = -100000

var _panel: Control
var _readout: Label
var _rival_element: OptionButton

func _init(arena_match: ArenaMatch) -> void:
	_match = arena_match
	layer = 25

func _ready() -> void:
	_player = _match.player as CharacterMovement
	_rival = _match.opponent as CharacterMovement
	_player_health = HealthComponent.find_on(_player)
	_rival_health = HealthComponent.find_on(_rival)
	_player_abilities = _player.get_node_or_null("AbilityController") as AbilityController
	_spawn_player = _player.global_transform
	_spawn_rival = _rival.global_transform
	_player_health.damaged.connect(_on_player_damaged)
	_track_enemy(_rival_health)
	_rival_health.damaged.connect(func(_amount: float, _source: Node) -> void: _rival_hurt_msec = GameClock.now_msec())
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiKit.theme()
	add_child(root)
	root.add_child(_build_readout())
	_panel = _build_panel()
	_panel.visible = false
	root.add_child(_panel)

func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == TOGGLE_KEY and not get_tree().paused:
		get_viewport().set_input_as_handled()
		set_open(not _panel.visible)

## Opening frees the mouse and pauses the player's own input; closing gives both back.
func set_open(open: bool) -> void:
	_panel.visible = open
	var input := _player.get_node_or_null("PlayerInput")
	if input != null:
		input.set_process(not open)
		input.set_process_unhandled_input(not open)
	if open:
		_player.set_move_direction(Vector3.ZERO)
		_player.set_sprint_active(false)
	var camera := _player.get_node_or_null("CameraRig") as ThirdPersonCamera
	if camera != null:
		camera.capture_on_click = not open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED

func is_open() -> bool:
	return _panel.visible

func _process(_delta: float) -> void:
	if _player_abilities != null:
		if no_cooldowns:
			_player_abilities.reset_cooldowns()
			_player_abilities.auto_energy = _player_abilities.get_element().auto_energy_max if _player_abilities.get_element() != null else 100.0
			_player_abilities.heat = 0.0
		if infinite_ultimate:
			_player_abilities.set_ultimate_charge(AbilityController.ULTIMATE_MAX)
	_apply_rival_behaviour()
	var now := GameClock.now_msec()
	if refill_rival and _rival_health.is_alive() and _rival_health.current_health < _rival_health.maximum_health \
			and now - _rival_hurt_msec > int(REFILL_DELAY * 1000.0):
		_rival_health.set_health(_rival_health.maximum_health)
	_spawned = _spawned.filter(func(node: Node3D) -> bool: return is_instance_valid(node))
	_update_readout(now)

# --- Damage readout -----------------------------------------------------------------------

func _track_enemy(health: HealthComponent) -> void:
	if health != null:
		health.damaged.connect(_on_enemy_damaged)

func _on_enemy_damaged(amount: float, _source: Node) -> void:
	var now := GameClock.now_msec()
	if now - _last_hit_msec > int(COMBO_GAP * 1000.0):
		_combo_hits = 0
		_combo_damage = 0.0
	_combo_hits += 1
	_combo_damage += amount
	_last_hit = amount
	_total += amount
	_last_hit_msec = now
	_hits.append([now, amount])

## God mode: the hit still lands (stagger, knockback) but health snaps back before a knockout.
func _on_player_damaged(_amount: float, _source: Node) -> void:
	if god_mode:
		_player_health.current_health = _player_health.maximum_health

## DPS over the last DPS_WINDOW seconds (0 once you stop hitting).
func get_dps() -> float:
	var now := GameClock.now_msec()
	var sum := 0.0
	for hit in _hits:
		if now - int(hit[0]) <= int(DPS_WINDOW * 1000.0):
			sum += float(hit[1])
	return sum / DPS_WINDOW

func get_total_damage() -> float:
	return _total

func reset_stats() -> void:
	_hits.clear()
	_last_hit = 0.0
	_combo_hits = 0
	_combo_damage = 0.0
	_total = 0.0

func _update_readout(now: int) -> void:
	_hits = _hits.filter(func(hit: Array) -> bool: return now - int(hit[0]) <= int(DPS_WINDOW * 1000.0))
	var combo_live := now - _last_hit_msec <= int(COMBO_GAP * 1000.0)
	var flags: Array[String] = []
	if god_mode:
		flags.append("GOD")
	if no_cooldowns:
		flags.append("NO CD")
	if infinite_ultimate:
		flags.append("INF ULT")
	if not is_equal_approx(Engine.time_scale, 1.0):
		flags.append("%sx" % str(snappedf(Engine.time_scale, 0.01)))
	_readout.text = "TRAINING   F1 dev panel%s\nLast hit   %.1f\nCombo   %d hits · %.1f%s\nDPS (%d s)   %.1f\nTotal   %.0f" % [
		("   [" + " · ".join(flags) + "]") if not flags.is_empty() else "",
		_last_hit, _combo_hits, _combo_damage, "" if combo_live else " (ended)", int(DPS_WINDOW), get_dps(), _total]

# --- Actions --------------------------------------------------------------------------------

## Rival element: 0..5 = MatchSettings.ELEMENT_IDS order.
func set_rival_element(index: int) -> void:
	var brain := _rival.get_node_or_null("AIFighterBrain") as AIFighterBrain
	if brain != null:
		brain.select_element((index + 1) as AIFighterBrain.ElementChoice)
	_rival_health.set_health(_rival_health.maximum_health)

func set_rival_behaviour(index: int) -> void:
	rival_behaviour = index
	var brain := _rival.get_node_or_null("AIFighterBrain") as AIFighterBrain
	if brain != null and index < 3:
		brain.apply_difficulty(index)
	_apply_rival_behaviour()

func _apply_rival_behaviour() -> void:
	var brain := _rival.get_node_or_null("AIFighterBrain") as AIFighterBrain
	if brain == null:
		return
	var still := rival_behaviour == 3
	if still and brain.active:
		brain.active = false
		_rival.set_move_direction(Vector3.ZERO)
		_rival.set_sprint_active(false)
	elif not still and not brain.active and _match.state == ArenaMatch.State.FIGHTING and _rival_health.is_alive():
		brain.active = true

func set_health_fraction(health: HealthComponent, fraction: float) -> void:
	health.set_health(maxf(health.maximum_health * fraction, 1.0))

## An extra AI fighter (rival team) of the rival dropdown's element, 6 m in front of the player.
## It is removed a moment after it is knocked out.
func spawn_ai() -> Node3D:
	var fighter := AI_SCENE.instantiate() as Node3D
	_match.get_parent().add_child(fighter)
	fighter.global_position = _in_front(6.0)
	var brain := fighter.get_node_or_null("AIFighterBrain") as AIFighterBrain
	if brain != null:
		brain.select_element((_rival_element.selected + 1) as AIFighterBrain.ElementChoice)
		brain.apply_difficulty(mini(rival_behaviour, 2))
		brain.active = rival_behaviour != 3
	var health := HealthComponent.find_on(fighter)
	_track_enemy(health)
	if health != null:
		health.depleted.connect(func() -> void:
			get_tree().create_timer(2.0).timeout.connect(func() -> void:
				if is_instance_valid(fighter):
					fighter.queue_free()))
	_spawned.append(fighter)
	ShadowFx.puff(fighter.global_position + Vector3.UP, 20)
	return fighter

## A training dummy (stationary target) 4 m in front of the player.
func spawn_dummy() -> Node3D:
	var dummy := DUMMY_SCENE.instantiate() as Node3D
	_match.get_parent().add_child(dummy)
	dummy.global_position = _in_front(4.0)
	dummy.look_at(Vector3(_player.global_position.x, dummy.global_position.y, _player.global_position.z), Vector3.UP, true)
	_track_enemy(HealthComponent.find_on(dummy))
	_spawned.append(dummy)
	return dummy

func clear_spawned() -> void:
	for node in _spawned:
		if is_instance_valid(node):
			node.queue_free()
	_spawned.clear()

func reset_positions() -> void:
	for pair in [[_player, _spawn_player], [_rival, _spawn_rival]]:
		var body := pair[0] as CharacterMovement
		body.global_transform = pair[1]
		body.velocity = Vector3.ZERO
	_player_health.set_health(_player_health.maximum_health)
	_rival_health.set_health(_rival_health.maximum_health)

func set_speed(scale: float) -> void:
	Engine.time_scale = scale

func _exit_tree() -> void:
	Engine.time_scale = 1.0

func _in_front(distance: float) -> Vector3:
	var forward := -_player.global_basis.z
	forward.y = 0.0
	forward = forward.normalized() if forward.length() > 0.01 else Vector3.FORWARD
	return _player.global_position + forward * distance + Vector3.UP * 0.05

# --- Layout ---------------------------------------------------------------------------------

func _build_readout() -> Control:
	var box := UiKit.panel(300.0)
	box.anchor_left = 1.0
	box.anchor_right = 1.0
	box.offset_left = -320.0
	box.offset_right = -10.0
	box.offset_top = 100.0
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_readout = UiKit.label("", 15, UiKit.TEXT, 3)
	box.add_child(_readout)
	return box

func _build_panel() -> Control:
	var panel := UiKit.facet_panel(UiKit.ACCENT)
	panel.offset_left = 12.0
	panel.offset_top = 130.0
	panel.custom_minimum_size = Vector2(360.0, 0.0)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(340.0, 440.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 6)
	scroll.add_child(column)
	column.add_child(UiKit.header("Dev Panel  (F1)", UiKit.ACCENT, 20))

	column.add_child(UiKit.caption("RIVAL"))
	_rival_element = OptionButton.new()
	for element_name in MatchSettings.ELEMENT_NAMES:
		_rival_element.add_item(element_name)
	_rival_element.selected = clampi(MatchSettings.get_rival_element(), 0, MatchSettings.ELEMENT_NAMES.size() - 1)
	_rival_element.item_selected.connect(set_rival_element)
	column.add_child(_row("Element", _rival_element))
	var behaviour := OptionButton.new()
	for entry in BEHAVIOURS:
		behaviour.add_item(entry)
	rival_behaviour = clampi(MatchSettings.ai_difficulty, 0, 2)
	behaviour.selected = rival_behaviour
	behaviour.item_selected.connect(set_rival_behaviour)
	column.add_child(_row("Behaviour", behaviour))
	column.add_child(_health_buttons(_rival_health))
	column.add_child(_toggle("Refill rival HP after 3 s", refill_rival, func(on: bool) -> void: refill_rival = on))

	column.add_child(UiKit.caption("YOU"))
	column.add_child(_health_buttons(_player_health))
	column.add_child(_toggle("God mode (take no damage)", god_mode, func(on: bool) -> void: god_mode = on))
	column.add_child(_toggle("No cooldowns, full energy", no_cooldowns, func(on: bool) -> void: no_cooldowns = on))
	column.add_child(_toggle("Infinite ultimate", infinite_ultimate, func(on: bool) -> void: infinite_ultimate = on))
	column.add_child(_buttons([["Fill ultimate", func() -> void: _player_abilities.set_ultimate_charge(AbilityController.ULTIMATE_MAX)]]))
	column.add_child(UiKit.label("Switch your element with keys 1-6.", 13, UiKit.TEXT_DIM, 2))

	column.add_child(UiKit.caption("SPAWN"))
	column.add_child(_buttons([["AI fighter", spawn_ai], ["Dummy", spawn_dummy], ["Clear", clear_spawned]]))

	column.add_child(UiKit.caption("WORLD"))
	var speeds: Array = []
	for speed in SPEEDS:
		speeds.append(["%sx" % str(speed), set_speed.bind(speed)])
	column.add_child(_buttons(speeds))
	column.add_child(_buttons([["Reset positions", reset_positions], ["Reset stats", reset_stats]]))
	column.add_child(_buttons([["Close", func() -> void: set_open(false)]]))
	return panel

func _row(title: String, control: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	var label := UiKit.label(title, 15, UiKit.TEXT_DIM, 2)
	label.custom_minimum_size.x = 100.0
	row.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	return row

func _health_buttons(health: HealthComponent) -> HBoxContainer:
	var row := _buttons([["Full", set_health_fraction.bind(health, 1.0)], ["50%", set_health_fraction.bind(health, 0.5)],
		["25%", set_health_fraction.bind(health, 0.25)], ["1 HP", set_health_fraction.bind(health, 0.0)]])
	var label := UiKit.label("HP", 15, UiKit.TEXT_DIM, 2)
	label.custom_minimum_size.x = 34.0
	row.add_child(label)
	row.move_child(label, 0)
	return row

func _buttons(entries: Array) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	for entry in entries:
		var button := Button.new()
		button.text = String(entry[0])
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(entry[1])
		row.add_child(button)
	return row

func _toggle(title: String, value: bool, changed: Callable) -> CheckBox:
	var box := CheckBox.new()
	box.text = title
	box.button_pressed = value
	box.focus_mode = Control.FOCUS_NONE
	box.toggled.connect(changed)
	return box
