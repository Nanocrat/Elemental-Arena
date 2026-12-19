class_name OnlineLobbyPanel
extends PanelContainer
## The online lobby room (playtest 2026-12-19): reached after Host → setup → element select or
## Join → element select. One card per player (name, element, host / you / team), empty seats up to
## the mode's size, the host's mode picker and START MATCH. Connecting happens earlier, in
## OnlineConnectPanel.

## Left the lobby (the connection is closed).
signal closed
## Back to element select to pick another fighter (still in the lobby).
signal change_fighter

const CARD_SIZE: Vector2 = Vector2(200, 150)

var _subtitle: Label
var _cards: HBoxContainer
var _status: Label
var _start_button: PlateButton
var _fighter_button: PlateButton
var _mode: OptionButton
var _mode_row: HBoxContainer
var _mode_hint: Label

func _init() -> void:
	add_theme_stylebox_override("panel", UiKit.facet_panel().get_theme_stylebox("panel"))
	custom_minimum_size = Vector2(900, 0)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	add_child(column)
	column.add_child(UiKit.header("Lobby", UiKit.CRIMSON, 26))
	_subtitle = UiKit.label("", 16, Color(1, 1, 1, 0.7), 4)
	column.add_child(_subtitle)
	_cards = HBoxContainer.new()
	_cards.name = "PlayerCards"
	_cards.add_theme_constant_override("separation", 14)
	_cards.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(_cards)

	# The host picks the mode (D47); everyone else sees it.
	_mode_row = HBoxContainer.new()
	_mode_row.add_theme_constant_override("separation", 10)
	column.add_child(_mode_row)
	var mode_label := UiKit.label("Mode", 18)
	mode_label.custom_minimum_size.x = 90
	_mode_row.add_child(mode_label)
	_mode = OptionButton.new()
	_mode.name = "ModePicker"
	_mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode.add_theme_font_size_override("font_size", 18)
	for game_mode in Network.ONLINE_MODES:
		var needed: Vector2i = Network.players_for(game_mode)
		var count := str(needed.x) if needed.x == needed.y else "%d-%d" % [needed.x, needed.y]
		_mode.add_item("%s  (%s players)" % [MatchSettings.MODE_NAMES[game_mode], count], game_mode)
	_mode.item_selected.connect(func(index: int) -> void: _network().call("set_mode", _mode.get_item_id(index)))
	_mode_row.add_child(_mode)
	_mode_hint = UiKit.label("", 14, Color(1, 1, 1, 0.6), 4)
	_mode_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mode_hint.custom_minimum_size = Vector2(840, 0)
	column.add_child(_mode_hint)

	_status = UiKit.label("", 17, Color.WHITE, 4)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(840, 0)
	column.add_child(_status)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	column.add_child(buttons)
	_start_button = PlateButton.new("START MATCH", UiKit.CRIMSON, 24, true)
	_start_button.custom_minimum_size = Vector2(0, 54)
	_start_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_start_button.pressed.connect(_on_start)
	buttons.add_child(_start_button)
	_fighter_button = PlateButton.new("CHANGE FIGHTER", UiKit.CRIMSON, 20)
	_fighter_button.custom_minimum_size = Vector2(0, 54)
	_fighter_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fighter_button.pressed.connect(func() -> void:
		visible = false
		change_fighter.emit())
	buttons.add_child(_fighter_button)
	var leave := PlateButton.new("LEAVE", UiKit.CRIMSON, 20)
	leave.custom_minimum_size = Vector2(0, 54)
	leave.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	leave.pressed.connect(_leave)
	buttons.add_child(leave)

func _ready() -> void:
	var network := _network()
	network.connect("lobby_changed", _refresh)
	network.connect("upnp_finished", func(ok: bool, public_ip: String, port: int) -> void:
		if not visible:
			return
		var lan := " / ".join(OnlineConnectPanel._lan_addresses())
		if ok and not public_ip.is_empty():
			_set_status("Port %d opened on your router. Internet friends join %s; Wi-Fi friends %s." % [port, public_ip, lan])
		else:
			_set_status("Wi-Fi friends join %s. Your router didn't open port %d itself: forward UDP %d or use a VPN for internet play." % [lan, port, port]))
	network.connect("session_ended", func(reason: String) -> void:
		if visible:
			visible = false
			closed.emit()
		if not reason.is_empty():
			_set_status(reason))
	_refresh()

func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		get_viewport().set_input_as_handled()
		visible = false
		change_fighter.emit()

func open() -> void:
	visible = true
	# Re-send the element (and name) in case they changed since joining.
	_network().call("update_local_element")
	_refresh()
	if bool(_network().call("is_host")):
		_start_button.grab_focus()
	else:
		_fighter_button.grab_focus()

## Player names in seat order, for tests.
func card_names() -> PackedStringArray:
	var names: PackedStringArray = []
	for card in _cards.get_children():
		if card.has_meta(&"player_name"):
			names.append(String(card.get_meta(&"player_name")))
	return names

func _on_start() -> void:
	if not bool(_network().call("start_match")):
		_set_status(String(_network().call("start_blocker")))

func _leave() -> void:
	_network().call("leave")
	visible = false
	closed.emit()

func _refresh() -> void:
	var network := _network()
	var host := bool(network.call("is_host"))
	var current_mode := int(network.get("mode"))
	var ids: Array[int] = network.call("get_peer_ids")
	var needed: Vector2i = Network.players_for(current_mode)
	_subtitle.text = "%s  ·  %s  ·  first to %d" % [MatchSettings.MODE_NAMES[current_mode], MatchSettings.MAP_NAMES[clampi(MatchSettings.map_index, 0, MatchSettings.MAP_NAMES.size() - 1)], MatchSettings.rounds_to_win] \
		if host else "%s  ·  the host picks the map" % MatchSettings.MODE_NAMES[current_mode]
	for child in _cards.get_children():
		child.queue_free()
	var teams := current_mode == MatchSettings.GameMode.TEAMS_2V2
	for index in range(maxi(ids.size(), needed.y)):
		if index < ids.size():
			var id := ids[index]
			var team := ("TEAM %s" % ("A" if index % 2 == 0 else "B")) if teams else ""
			_cards.add_child(_card(String(network.call("get_player_name", id)), int(network.call("get_element", id)), id == 1,
				id == int(network.call("local_id")), team))
		else:
			_cards.add_child(_empty_card())
	_start_button.visible = host
	_start_button.disabled = not bool(network.call("can_start"))
	_mode_row.visible = true
	_mode.disabled = not host
	for item in range(_mode.item_count):
		if _mode.get_item_id(item) == current_mode:
			_mode.select(item)
	_mode_hint.text = MatchSettings.MODE_HINTS[current_mode] if current_mode < MatchSettings.MODE_HINTS.size() else ""
	var blocker := String(network.call("start_blocker"))
	if host:
		_set_status("%d players in. Start when ready." % ids.size() if blocker.is_empty() else blocker)
	else:
		_set_status("Waiting for the host to start…")

func _card(player_name: String, element: int, is_host: bool, is_you: bool, team: String) -> Control:
	var element_id: StringName = MatchSettings.ELEMENT_IDS[clampi(element, 0, MatchSettings.ELEMENT_IDS.size() - 1)]
	var accent := UiKit.element_color(element_id)
	var card := PanelContainer.new()
	card.custom_minimum_size = CARD_SIZE
	card.set_meta(&"player_name", player_name)
	var style := UiKit.box_style(Color(accent.darkened(0.75), 0.85), 6, Color(accent, 0.9 if is_you else 0.45), 2 if is_you else 1)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	card.add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	card.add_child(column)
	var tags: PackedStringArray = []
	if is_host:
		tags.append("★ HOST")
	if is_you:
		tags.append("YOU")
	if not team.is_empty():
		tags.append(team)
	column.add_child(UiKit.label("  ·  ".join(tags), 13, Color(accent.lightened(0.4), 0.9), 3))
	var name_label := UiKit.label(player_name, 24, Color.WHITE, 5)
	name_label.add_theme_font_override("font", UiKit.title_font())
	name_label.clip_text = true
	column.add_child(name_label)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)
	column.add_child(UiKit.label(MatchSettings.ELEMENT_NAMES[clampi(element, 0, MatchSettings.ELEMENT_NAMES.size() - 1)].to_upper(), 18, accent.lightened(0.25), 4))
	return card

func _empty_card() -> Control:
	var card := PanelContainer.new()
	card.custom_minimum_size = CARD_SIZE
	card.add_theme_stylebox_override("panel", UiKit.box_style(Color(0, 0, 0, 0.3), 6, Color(UiKit.TEXT_DIM, 0.25), 1))
	var label := UiKit.label("Waiting for a player…", 15, Color(UiKit.TEXT_DIM, 0.7), 3)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	card.add_child(label)
	return card

func _set_status(text: String) -> void:
	_status.text = text

func _network() -> Node:
	return get_tree().root.get_node("Network")
