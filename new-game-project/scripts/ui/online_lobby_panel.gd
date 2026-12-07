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

func _init() -> void:
	add_theme_stylebox_override("panel", UiKit.box_style(Color(0.05, 0.06, 0.09, 0.92), 12, Color(1, 1, 1, 0.12), 1))
	custom_minimum_size = Vector2(520, 0)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 26)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)
	column.add_child(UiKit.label("PLAY ONLINE", 36, UiKit.ACCENT, 8))
	var hint := UiKit.label("Host a duel and share your IP, or join a friend's. Hosting needs UDP port forwarding (or a LAN / VPN like Tailscale) when playing over the internet.", 15, Color(1, 1, 1, 0.7), 4)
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

	_start_button = UiKit.button("START DUEL", Color(1.0, 0.6, 0.25), 26)
	_start_button.custom_minimum_size = Vector2(0, 56)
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
	_set_status("Hosting on port %d. Waiting for an opponent…" % int(_port.value))
	_refresh()

func _on_join() -> void:
	var error := int(_network().call("join", _address.text, int(_port.value)))
	if error != OK:
		_set_status("Couldn't start connecting (%s)." % error_string(error))
		return
	_set_status("Connecting to %s:%d…" % [_address.text, int(_port.value)])
	_refresh()

func _on_start() -> void:
	if not bool(_network().call("start_match")):
		_set_status("Need exactly two players to start.")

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
	for id in ids:
		var element := int(network.call("get_element", id))
		var who := "You" if id == int(network.call("local_id")) else "Opponent"
		lines.append("%s %s  ·  %s" % ["★" if id == 1 else "•", who, MatchSettings.ELEMENT_NAMES[element]])
	_players.text = "\n".join(lines)
	if host and ids.size() >= 2:
		_set_status("Opponent joined. Start when ready.")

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
