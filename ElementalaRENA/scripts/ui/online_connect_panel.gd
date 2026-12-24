class_name OnlineConnectPanel
extends InkScreen
## Play online, first steps: host or join, then the address.
## Host: choose the port and open the lobby (`hosted`); the menu goes on to match setup.
## Join: type the host's IP and connect (`joined` once connected); the menu goes on to element select.

signal hosted
signal joined
signal closed

enum Step { CHOICE, HOST, JOIN }

const TITLES: Dictionary = {Step.CHOICE: "Play online", Step.HOST: "Host a match", Step.JOIN: "Join a match"}

var step: Step = Step.CHOICE
var _title: InkText
var _back: PlateButton
var _choice: Array[Control] = []
var _host_choice: PlateButton
var _address_label: Label
var _address: LineEdit
var _port_label: Label
var _port: LineEdit
var _status: Label
var _go_button: SealButton

func _init() -> void:
	super()
	_back = PlateButton.new("Back", 18)
	_back.title = false
	_back.pressed.connect(_step_back)
	put(_back, Rect2(48, 26, 90, 34))
	_title = InkText.new(true, 64)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	put(_title, Rect2(64, 74, 620, 84))
	_host_choice = PlateButton.new("Host a match", 34)
	_host_choice.pressed.connect(func() -> void: _open_step(Step.HOST))
	put(_host_choice, Rect2(48, 206, 330, 56))
	var host_line := InkKit.label("You pick the map and the mode; friends join you.", 16, false, Color(InkKit.INK, 0.75))
	put(host_line, Rect2(68, 262, 460, 24))
	var join := PlateButton.new("Join a match", 34)
	join.pressed.connect(func() -> void: _open_step(Step.JOIN))
	put(join, Rect2(48, 312, 330, 56))
	var join_line := InkKit.label("Type the address a friend gives you.", 16, false, Color(InkKit.INK, 0.75))
	put(join_line, Rect2(68, 368, 460, 24))
	_choice = [_host_choice, host_line, join, join_line]

	_address_label = InkKit.label("The host's address", 16)
	put(_address_label, Rect2(66, 190, 300, 24))
	_address = _field("e.g. 192.168.1.20", "127.0.0.1", Rect2(66, 218, 330, 46))
	_port_label = InkKit.label("Port", 16)
	put(_port_label, Rect2(66, 284, 300, 24))
	_port = _field("7777", "7777", Rect2(66, 312, 140, 46))
	_port.max_length = 5
	_status = InkKit.paragraph("", 16, 560.0)
	put(_status, Rect2(66, 384, 560, 130))
	_go_button = SealButton.new("Host", 25)
	_go_button.pressed.connect(_go)
	put(_go_button, Rect2(-148, -112, 88, 88), Vector2.ONE)

func _field(hint: String, start: String, box: Rect2) -> LineEdit:
	var field := LineEdit.new()
	field.placeholder_text = hint
	field.text = start
	field.add_theme_font_size_override("font_size", 22)
	field.text_submitted.connect(func(_text: String) -> void: _go())
	put(field, box)
	return field

func _ready() -> void:
	Network.connection_succeeded.connect(func() -> void:
		if is_open and step == Step.JOIN:
			leave()
			joined.emit())
	Network.connection_failed.connect(func() -> void:
		if is_open and step == Step.JOIN:
			var refused := String(Network.get("connect_error"))
			_status.text = refused if not refused.is_empty() else "Couldn't reach that host. Check the address, the port and the firewall."
			_go_button.disabled = false)

func _unhandled_input(event: InputEvent) -> void:
	if is_open and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		get_viewport().set_input_as_handled()
		Sound.play(&"ui_click")
		_step_back()

## Shows the Host / Join choice.
func open() -> void:
	enter()
	_open_step(Step.CHOICE)

func _step_back() -> void:
	if step == Step.CHOICE:
		leave()
		closed.emit()
	else:
		Network.leave()
		_open_step(Step.CHOICE)

func port() -> int:
	return clampi(_port.text.to_int(), 1024, 65535) if _port.text.is_valid_int() else Network.DEFAULT_PORT

func _open_step(target: Step) -> void:
	step = target
	var choosing := target == Step.CHOICE
	for item in _choice:
		item.visible = choosing
	for item: Control in [_address_label, _address]:
		item.visible = target == Step.JOIN
	for item: Control in [_port_label, _port, _status, _go_button]:
		item.visible = not choosing
	_go_button.disabled = false
	_go_button.text = "Host" if target == Step.HOST else "Join"
	_title.text = TITLES[target]
	_title.write(0.35)
	InkMotion.arrive(_back)
	if choosing:
		InkMotion.arrive_all(_choice, 0.06)
	else:
		InkMotion.arrive_all([_address_label, _address, _port_label, _port, _status], 0.04)
		InkMotion.arrive(_go_button, 0.25, Vector2(0.0, 30.0))
	if target == Step.HOST:
		var lan := lan_addresses()
		_status.text = "Friends on your Wi-Fi join %s.\nOver the internet, forward UDP %d on your router (or all join the same VPN) and share your public address. HOW_TO_PLAY_ONLINE.txt explains it step by step." \
			% [" or ".join(lan) if not lan.is_empty() else "your local address", port()]
		_go_button.grab_focus()
	elif target == Step.JOIN:
		_status.text = "The host sees their address in the lobby and can copy it for you."
		_address.grab_focus()
		_address.select_all()
	else:
		_host_choice.grab_focus()

func _go() -> void:
	if step == Step.HOST:
		var error := int(Network.host(port()))
		if error != OK:
			_status.text = "Couldn't host on port %d (%s). Is it already in use?" % [port(), error_string(error)]
			return
		leave()
		hosted.emit()
	elif step == Step.JOIN:
		var error := int(Network.join(_address.text, port()))
		if error != OK:
			_status.text = "Couldn't start connecting (%s)." % error_string(error)
			return
		_go_button.disabled = true
		_status.text = "Connecting to %s, port %d…" % [_address.text.strip_edges(), port()]

## This machine's IPv4 addresses on the local network (what friends on the same Wi-Fi type in).
static func lan_addresses() -> PackedStringArray:
	var found: PackedStringArray = []
	for address in IP.get_local_addresses():
		if address.count(".") == 3 and not address.begins_with("127.") and not address.begins_with("169.254."):
			found.append(address)
	return found
