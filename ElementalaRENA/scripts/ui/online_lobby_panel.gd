class_name OnlineLobbyPanel
extends PanelContainer
## Title-screen panel for online duels: host a lobby or join one by IP, then the host starts.
## Uses the element, map and match length already picked on the title screen.

signal closed

var _address: LineEdit
var _port: SpinBox
var _status: Label
var _players: Label
var _host_button: Button
var _join_button: Button
var _start_button: Button
var _leave_button: Button
var _mode: OptionButton
var _mode_hint: Label

func _init() -> void:
	add_theme_stylebox_override("panel", UiKit.facet_panel().get_theme_stylebox("panel"))
	custom_minimum_size = Vector2(520, 0)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 26)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)
	column.add_child(UiKit.header("Play online"))
	var hint := UiKit.label("Host a match and give friends your address, or join a friend's. Same Wi-Fi: use the LAN address shown when you host. Over the internet: forward UDP port 7777 on the host's router (share your public IP), or all join the same VPN (Tailscale, ZeroTier, Radmin) and use its address. See HOW_TO_PLAY_ONLINE.txt.", 15, Color(1, 1, 1, 0.7), 4)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(460, 0)
	column.add_child(hint)

	var address_row := HBoxContainer.new()
	address_row.add_theme_constant_override("separation", 10)
	column.add_child(address_row)
	address_row.add_child(_field_label("Host IP"))
	_address = LineEdit.new()
	_address.text = "127.0.0.1"
	_address.placeholder_text = "e.g. 192.168.1.20"
	_address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_address.add_theme_font_size_override("font_size", 18)
	address_row.add_child(_address)
	var port_row := HBoxContainer.new()
	port_row.add_theme_constant_override("separation", 10)
	column.add_child(port_row)
	port_row.add_child(_field_label("Port"))
	_port = SpinBox.new()
	_port.min_value = 1024
	_port.max_value = 65535
	_port.value = 7777
	_port.custom_minimum_size = Vector2(160, 0)
	port_row.add_child(_port)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	column.add_child(buttons)
	_host_button = _wide_button("Host", buttons)
	_host_button.pressed.connect(_on_host)
	_join_button = _wide_button("Join", buttons)
	_join_button.pressed.connect(_on_join)

	_status = UiKit.label("Not connected.", 17, Color.WHITE, 4)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(460, 0)
	column.add_child(_status)
	_players = UiKit.label("", 17, Color(1, 1, 1, 0.85), 4)
	column.add_child(_players)
	# The host picks the mode (D47); everyone else sees it.
	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 10)
	column.add_child(mode_row)
	mode_row.add_child(_field_label("Mode"))
	_mode = OptionButton.new()
	_mode.name = "ModePicker"
	_mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode.add_theme_font_size_override("font_size", 18)
	for game_mode in Network.ONLINE_MODES:
		var needed: Vector2i = Network.players_for(game_mode)
		var count := str(needed.x) if needed.x == needed.y else "%d-%d" % [needed.x, needed.y]
		_mode.add_item("%s  (%s players)" % [MatchSettings.MODE_NAMES[game_mode], count], game_mode)
	_mode.item_selected.connect(func(index: int) -> void: _network().call("set_mode", _mode.get_item_id(index)))
	mode_row.add_child(_mode)
	_mode_hint = UiKit.label("", 14, Color(1, 1, 1, 0.6), 4)
	_mode_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mode_hint.custom_minimum_size = Vector2(460, 0)
	column.add_child(_mode_hint)

	_start_button = PlateButton.new("START MATCH", UiKit.CRIMSON, 24, true)
	_start_button.custom_minimum_size = Vector2(0, 54)
	_start_button.pressed.connect(_on_start)
	column.add_child(_start_button)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 10)
	column.add_child(bottom)
	_leave_button = _wide_button("Leave Lobby", bottom)
	_leave_button.pressed.connect(func() -> void: _network().call("leave"))
	var back := _wide_button("Back", bottom)
	back.pressed.connect(func() -> void:
		visible = false
		closed.emit())

func _ready() -> void:
	var network := _network()
	network.connect("lobby_changed", _refresh)
	network.connect("connection_succeeded", func() -> void: _set_status("Connected. Waiting for the host to start…"))
	network.connect("connection_failed", func() -> void:
		_set_status("Couldn't reach that host. Check the IP, port and firewall.")
		_refresh())
	network.connect("upnp_finished", func(ok: bool, public_ip: String, port: int) -> void:
		var lan := " / ".join(_lan_addresses())
		if ok and not public_ip.is_empty():
			_set_status("Port %d opened automatically on your router. Friends over the internet join %s; on your Wi-Fi: %s." % [port, public_ip, lan])
		else:
			_set_status("Your router didn't open port %d automatically (UPnP off or not supported). Wi-Fi friends join %s; over the internet forward UDP %d yourself or use a VPN (see HOW_TO_PLAY_ONLINE.txt)." % [port, lan, port]))
	network.connect("session_ended", func(reason: String) -> void:
		_set_status(reason if not reason.is_empty() else "Not connected.")
		_refresh())
	_refresh()

func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		get_viewport().set_input_as_handled()
		visible = false
		closed.emit()

func open() -> void:
	visible = true
	# Re-send the element in case it changed on the title screen since joining.
	_network().call("update_local_element")
	_refresh()
	_host_button.grab_focus()

func _on_host() -> void:
	var error := int(_network().call("host", int(_port.value)))
	if error != OK:
		_set_status("Couldn't host on port %d (%s). Is it already in use?" % [int(_port.value), error_string(error)])
		return
	var lan := _lan_addresses()
	_set_status("Hosting on port %d. Friends on your Wi-Fi join %s. Asking your router to open the port for internet play…" % [int(_port.value), " / ".join(lan) if not lan.is_empty() else "your local IP"])
	_refresh()

## This machine's IPv4 addresses on the local network (what friends on the same Wi-Fi type in).
func _lan_addresses() -> PackedStringArray:
	var found: PackedStringArray = []
	for address in IP.get_local_addresses():
		if address.count(".") == 3 and not address.begins_with("127.") and not address.begins_with("169.254."):
			found.append(address)
	return found

func _on_join() -> void:
	var error := int(_network().call("join", _address.text, int(_port.value)))
	if error != OK:
		_set_status("Couldn't start connecting (%s)." % error_string(error))
		return
	_set_status("Connecting to %s:%d…" % [_address.text, int(_port.value)])
	_refresh()

func _on_start() -> void:
	if not bool(_network().call("start_match")):
		_set_status(String(_network().call("start_blocker")))

func _refresh() -> void:
	var network := _network()
	var online := bool(network.call("is_online"))
	var host := bool(network.call("is_host"))
	_host_button.disabled = online
	_join_button.disabled = online
	_address.editable = not online
	_port.editable = not online
	_leave_button.disabled = not online
	_start_button.visible = host
	_start_button.disabled = not bool(network.call("can_start"))
	var lines: PackedStringArray = []
	var ids: Array[int] = network.call("get_peer_ids")
	var current_mode := int(network.get("mode"))
	var teams := current_mode == MatchSettings.GameMode.TEAMS_2V2
	for index in range(ids.size()):
		var id := ids[index]
		var element := int(network.call("get_element", id))
		var who := "You" if id == int(network.call("local_id")) else ("Host" if id == 1 else "Player %d" % (index + 1))
		var team := ("  ·  Team %s" % ("A" if index % 2 == 0 else "B")) if teams else ""
		lines.append("%s %s  ·  %s%s" % ["★" if id == 1 else "•", who, MatchSettings.ELEMENT_NAMES[element], team])
	_players.text = "\n".join(lines)
	# Mode picker: the host chooses, everyone sees the choice.
	_mode.visible = online
	_mode.disabled = not host
	for item in range(_mode.item_count):
		if _mode.get_item_id(item) == current_mode:
			_mode.select(item)
	_mode_hint.visible = online
	_mode_hint.text = MatchSettings.MODE_HINTS[current_mode] if current_mode < MatchSettings.MODE_HINTS.size() else ""
	if host:
		var blocker := String(network.call("start_blocker"))
		if blocker.is_empty() and ids.size() >= 2:
			_set_status("%d players in. Start when ready." % ids.size())
		elif ids.size() >= 2:
			_set_status(blocker)

func _set_status(text: String) -> void:
	_status.text = text

func _network() -> Node:
	return get_tree().root.get_node("Network")

func _field_label(text: String) -> Label:
	var label := UiKit.label(text, 18)
	label.custom_minimum_size.x = 90
	return label

func _wide_button(text: String, parent: Control) -> Button:
	var button := UiKit.button(text)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(button)
	return button
