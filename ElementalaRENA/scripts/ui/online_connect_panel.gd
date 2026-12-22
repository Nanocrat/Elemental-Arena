class_name OnlineConnectPanel
extends PanelContainer
## PLAY ONLINE, first steps (playtest 2026-12-19): pick Host or Join, then the address step.
## Host: choose the port and open the lobby (`hosted`); the menu goes on to match setup.
## Join: type the host's IP and connect (`joined` once connected); the menu goes on to element select.

signal hosted
signal joined
signal closed

enum Step { CHOICE, HOST, JOIN }

var step: Step = Step.CHOICE
var _choice: VBoxContainer
var _form: VBoxContainer
var _title: HBoxContainer
var _address_row: HBoxContainer
var _address: LineEdit
var _port: SpinBox
var _status: Label
var _go_button: PlateButton
var _host_choice: PlateButton

func _init() -> void:
	add_theme_stylebox_override("panel", UiKit.facet_panel().get_theme_stylebox("panel"))
	custom_minimum_size = Vector2(520, 0)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	add_child(column)
	_title = UiKit.header("Play online")
	column.add_child(_title)

	_choice = VBoxContainer.new()
	_choice.add_theme_constant_override("separation", 10)
	column.add_child(_choice)
	_host_choice = _plate("HOST A MATCH", _choice, func() -> void: _open_step(Step.HOST))
	_plate("JOIN A MATCH", _choice, func() -> void: _open_step(Step.JOIN))
	_plate("BACK", _choice, _close)

	_form = VBoxContainer.new()
	_form.add_theme_constant_override("separation", 12)
	column.add_child(_form)
	_address_row = HBoxContainer.new()
	_address_row.add_theme_constant_override("separation", 10)
	_form.add_child(_address_row)
	_address_row.add_child(_field_label("Host IP"))
	_address = LineEdit.new()
	_address.text = "127.0.0.1"
	_address.placeholder_text = "e.g. 192.168.1.20"
	_address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_address.add_theme_font_size_override("font_size", 18)
	_address.text_submitted.connect(func(_text: String) -> void: _go())
	_address_row.add_child(_address)
	var port_row := HBoxContainer.new()
	port_row.add_theme_constant_override("separation", 10)
	_form.add_child(port_row)
	port_row.add_child(_field_label("Port"))
	_port = SpinBox.new()
	_port.min_value = 1024
	_port.max_value = 65535
	_port.value = 7777
	_port.custom_minimum_size = Vector2(160, 0)
	port_row.add_child(_port)
	_status = UiKit.label("", 16, Color(1, 1, 1, 0.75), 4)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(460, 0)
	_form.add_child(_status)
	_go_button = _plate("HOST", _form, _go)
	_plate("BACK", _form, func() -> void:
		_network().call("leave")
		_open_step(Step.CHOICE))

func _ready() -> void:
	var network := _network()
	network.connect("connection_succeeded", func() -> void:
		if visible and step == Step.JOIN:
			visible = false
			joined.emit())
	network.connect("connection_failed", func() -> void:
		if visible and step == Step.JOIN:
			var refused := String(network.get("connect_error"))
			_status.text = refused if not refused.is_empty() else "Couldn't reach that host. Check the IP, port and firewall."
			_go_button.disabled = false)

func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		get_viewport().set_input_as_handled()
		if step == Step.CHOICE:
			_close()
		else:
			_network().call("leave")
			_open_step(Step.CHOICE)

## Shows the Host / Join choice.
func open() -> void:
	visible = true
	_open_step(Step.CHOICE)

func _open_step(target: Step) -> void:
	step = target
	_choice.visible = target == Step.CHOICE
	_form.visible = target != Step.CHOICE
	_address_row.visible = target == Step.JOIN
	_go_button.disabled = false
	_go_button.text = "HOST" if target == Step.HOST else "CONNECT"
	(_title.get_child(1) as Label).text = {Step.CHOICE: "PLAY ONLINE", Step.HOST: "HOST A MATCH", Step.JOIN: "JOIN A MATCH"}[target]
	if target == Step.HOST:
		var lan := _lan_addresses()
		_status.text = "Friends on your Wi-Fi join %s. Over the internet: forward UDP %d on your router (or all join the same VPN) and share your public IP. See HOW_TO_PLAY_ONLINE.txt." \
			% [" / ".join(lan) if not lan.is_empty() else "your local IP", int(_port.value)]
	elif target == Step.JOIN:
		_status.text = "Type the address the host gave you."
	if target == Step.CHOICE:
		_host_choice.grab_focus()
	elif target == Step.JOIN:
		_address.grab_focus()
	else:
		_go_button.grab_focus()

func _go() -> void:
	if step == Step.HOST:
		var error := int(_network().call("host", int(_port.value)))
		if error != OK:
			_status.text = "Couldn't host on port %d (%s). Is it already in use?" % [int(_port.value), error_string(error)]
			return
		visible = false
		hosted.emit()
	elif step == Step.JOIN:
		var error := int(_network().call("join", _address.text, int(_port.value)))
		if error != OK:
			_status.text = "Couldn't start connecting (%s)." % error_string(error)
			return
		_go_button.disabled = true
		_status.text = "Connecting to %s:%d…" % [_address.text.strip_edges(), int(_port.value)]

func _close() -> void:
	visible = false
	closed.emit()

## This machine's IPv4 addresses on the local network (what friends on the same Wi-Fi type in).
static func _lan_addresses() -> PackedStringArray:
	var found: PackedStringArray = []
	for address in IP.get_local_addresses():
		if address.count(".") == 3 and not address.begins_with("127.") and not address.begins_with("169.254."):
			found.append(address)
	return found

func _network() -> Node:
	return get_tree().root.get_node("Network")

func _plate(text: String, parent: Control, action: Callable) -> PlateButton:
	var button := PlateButton.new(text, UiKit.CRIMSON, 21)
	button.custom_minimum_size = Vector2(0, 50)
	button.pressed.connect(func() -> void:
		Sound.play(&"ui_click")
		action.call())
	parent.add_child(button)
	return button

func _field_label(text: String) -> Label:
	var label := UiKit.label(text, 18)
	label.custom_minimum_size.x = 90
	return label
