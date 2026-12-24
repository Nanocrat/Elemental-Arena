class_name OnlineLobbyPanel
extends InkScreen
## The online lobby room, reached after Host → setup → element select or Join → element select.
## One broad stroke per player in their pigment (sides face each other across a line of ink in
## duels and teams), open seats up to the mode's size, the host's mode picker, the address to
## copy, and Start. Connecting happens earlier, in OnlineConnectPanel.

## Left the lobby (the connection is closed).
signal closed
## Back to element select to pick another fighter (still in the lobby).
signal change_fighter

const GROUND: float = 124.0
const SEAT: Vector2 = Vector2(500.0, 104.0)
const FIRST_SEAT: float = 196.0
const SEAT_STEP: float = 124.0

var _title: InkText
var _subtitle: Label
var _mode: InkPicker
var _mode_ids: Array[int] = []
var _mode_hint: Label
var _address: PlateButton
var _address_hint: Label
var _divider: InkBar
var _seats: Array[Seat] = []
var _status: Label
var _start_button: SealButton
var _fighter_button: PlateButton
var _leave_button: PlateButton
var _ground: InkBar
var _public_address: String = ""

func _init() -> void:
	super()
	_leave_button = PlateButton.new("Leave", 18)
	_leave_button.title = false
	_leave_button.pressed.connect(_leave_lobby)
	put(_leave_button, Rect2(48, 26, 100, 34))
	_title = InkText.new(true, 52)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	put(_title, Rect2(64, 62, 520, 70))
	_subtitle = InkKit.label("", 16)
	put(_subtitle, Rect2(68, 136, 560, 26))
	_address = PlateButton.new("", 26)
	_address.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(_address.text)
		_address_hint.text = "Copied. Send it to your friends")
	put(_address, Rect2(-330, 62, 290, 44), Vector2(1.0, 0.0))
	_address_hint = InkKit.label("", 15, false, Color(InkKit.INK, 0.72))
	put(_address_hint, Rect2(-312, 108, 280, 24), Vector2(1.0, 0.0))
	_divider = InkBar.new()
	_divider.track = 0.0
	_divider.stroke_seed = 4
	_divider.rotation = PI * 0.5
	put(_divider, Rect2(7, 186, 250, 14), Vector2(0.5, 0.0))
	for index in range(4):
		var seat := Seat.new(index % 2 == 1)
		put(seat, Rect2(56.0 if index % 2 == 0 else -56.0 - SEAT.x, FIRST_SEAT + floorf(index / 2.0) * SEAT_STEP, SEAT.x, SEAT.y),
			Vector2(float(index % 2), 0.0))
		_seats.append(seat)
	var names: Array[String] = []
	for game_mode: int in Network.ONLINE_MODES:
		_mode_ids.append(game_mode)
		names.append(MatchSettings.MODE_NAMES[game_mode])
	# The host picks the mode (D47); everyone else sees it.
	_mode = InkPicker.new("Mode", names, 0, func(index: int) -> void: Network.set_mode(_mode_ids[index]))
	_mode.name = "ModePicker"
	put(_mode, Rect2(-150, 456, 300, 62), Vector2(0.5, 0.0))
	_mode_hint = InkKit.label("", 15, false, Color(InkKit.INK, 0.75))
	_mode_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	put(_mode_hint, Rect2(-400, 528, 800, 24), Vector2(0.5, 0.0))
	_ground = put_ground(GROUND)
	_fighter_button = PlateButton.new("Change fighter", 24)
	_fighter_button.pressed.connect(_go_change_fighter)
	put(_fighter_button, Rect2(48, -86, 240, 42), Vector2(0.0, 1.0))
	_status = InkKit.paragraph("", 16, 700.0)
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	put(_status, Rect2(318, -100, 740, 70), Vector2(0.0, 1.0))
	_start_button = SealButton.new("Start", 27)
	_start_button.pressed.connect(func() -> void:
		if not Network.start_match():
			_status.text = Network.start_blocker())
	put(_start_button, Rect2(-148, -112, 88, 88), Vector2.ONE)

func _ready() -> void:
	Network.lobby_changed.connect(_refresh)
	Network.upnp_finished.connect(func(ok: bool, public_ip: String, port: int) -> void:
		_public_address = public_ip if ok else ""
		if not is_open:
			return
		_refresh()
		var lan := " or ".join(OnlineConnectPanel.lan_addresses())
		if ok and not public_ip.is_empty():
			_status.text = "Port %d is open on your router. Friends on your Wi-Fi join %s instead." % [port, lan]
		else:
			_status.text = "Your router didn't open port %d itself: for internet play, forward UDP %d or use a VPN." % [port, port])
	Network.session_ended.connect(func(reason: String) -> void:
		_public_address = ""
		if is_open:
			leave()
			closed.emit()
		if not reason.is_empty():
			_status.text = reason)
	_refresh()

func _unhandled_input(event: InputEvent) -> void:
	if is_open and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		get_viewport().set_input_as_handled()
		Sound.play(&"ui_click")
		_go_change_fighter()

func open() -> void:
	# Re-send the element (and name) in case they changed since joining.
	Network.update_local_element()
	enter()
	_refresh()
	(_start_button if Network.is_host() and not _start_button.disabled else _fighter_button).grab_focus()

func _arrive() -> void:
	_title.write(0.45, 0.05)
	InkMotion.arrive_all([_leave_button, _subtitle], 0.05)
	InkMotion.arrive_all([_address, _address_hint], 0.10, Vector2(26.0, 0.0))
	InkMotion.arrive_all([_mode, _mode_hint], 0.3, Vector2(0.0, 20.0))
	paint(_divider, 0.5, 0.15)
	paint(_ground, 0.8)
	InkMotion.arrive_all([_fighter_button, _status], 0.2, Vector2(0.0, 26.0))
	InkMotion.arrive(_start_button, 0.4, Vector2(0.0, 30.0))
	for index in range(_seats.size()):
		_seats[index].repaint(0.12 + index * 0.09)

## Player names in seat order, for tests.
func card_names() -> PackedStringArray:
	var names: PackedStringArray = []
	for seat in _seats:
		if seat.visible and not seat.player_name.is_empty():
			names.append(seat.player_name)
	return names

func _go_change_fighter() -> void:
	leave()
	change_fighter.emit()

func _leave_lobby() -> void:
	Network.leave()
	leave()
	closed.emit()

func _refresh() -> void:
	var host := bool(Network.is_host())
	var mode := int(Network.mode)
	var ids: Array[int] = Network.get_peer_ids()
	var needed: Vector2i = Network.players_for(mode)
	if _title.text != MatchSettings.MODE_NAMES[mode]:
		_title.text = MatchSettings.MODE_NAMES[mode]
		_title.write(0.35)
	_subtitle.text = "%s, first to %d" % [MatchSettings.MAP_NAMES[clampi(MatchSettings.map_index, 0, MatchSettings.MAP_NAMES.size() - 1)], MatchSettings.rounds_to_win] \
		if host else "The host picks the map"
	var teams := mode == MatchSettings.GameMode.TEAMS_2V2
	# Sides face each other when there are sides.
	_divider.visible = teams or needed.y == 2
	_divider.size.x = 250.0 if needed.y > 2 else 130.0
	var pigments: Array[Color] = []
	var elements: Array[StringName] = []
	for id in ids:
		elements.append(MatchSettings.ELEMENT_IDS[clampi(Network.get_element(id), 0, MatchSettings.ELEMENT_IDS.size() - 1)])
	pigments = InkKit.assign_pigments(elements)
	for index in range(_seats.size()):
		var seat := _seats[index]
		seat.visible = index < maxi(ids.size(), needed.y)
		if index < ids.size():
			var id := ids[index]
			var about: PackedStringArray = [String(elements[index]).capitalize()]
			if id == Network.local_id():
				about.append("you")
			if id == 1:
				about.append("host")
			seat.fill(Network.get_player_name(id), ", ".join(about), elements[index], pigments[index])
		else:
			seat.clear("Not needed" if index >= needed.x and ids.size() >= needed.x else "Waiting for a friend")
	_start_button.visible = host
	_start_button.disabled = not bool(Network.can_start())
	_mode.disabled = not host
	_mode.index = maxi(_mode_ids.find(mode), 0)
	_mode.queue_redraw()
	var players := str(needed.x) if needed.x == needed.y else "%d to %d" % [needed.x, needed.y]
	_mode_hint.text = "%s For %s players." % [MatchSettings.MODE_HINTS[mode] if mode < MatchSettings.MODE_HINTS.size() else "", players]
	var lan := OnlineConnectPanel.lan_addresses()
	_address.visible = host
	_address_hint.visible = host
	var shared := _public_address if not _public_address.is_empty() else (lan[0] if not lan.is_empty() else "127.0.0.1")
	if _address.text != shared:
		_address.text = shared
		_address_hint.text = "Your address. Press to copy it" if not _public_address.is_empty() else "Your Wi-Fi address. Press to copy it"
	var blocker := String(Network.start_blocker())
	if host:
		_status.text = "%d players in. Start when ready." % ids.size() if blocker.is_empty() else blocker
	else:
		_status.text = "Waiting for the host to start…"


## One player: a broad stroke in their pigment with their seal, name and element. An open seat is
## only a thin line until someone takes it and the stroke is painted.
class Seat extends Control:
	var player_name: String = ""
	var _about: String = ""
	var _element: StringName = &""
	var _pigment: Color = InkKit.WASH
	var _mirrored: bool
	var _stroke: InkBar
	var _painted: float = 0.0
	var _tween: Tween
	var _waiting: String = ""
	var _age: float = 0.0

	func _init(mirrored: bool) -> void:
		_mirrored = mirrored
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_stroke = InkBar.new()
		_stroke.track = 0.0
		_stroke.wet = 0.75
		_stroke.mirrored = mirrored
		_stroke.stroke_seed = 12 if mirrored else 3
		_stroke.show_behind_parent = true
		_stroke.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(_stroke)

	func fill(who: String, about: String, element: StringName, pigment: Color) -> void:
		var fresh := player_name.is_empty() or element != _element
		player_name = who
		_about = about
		_element = element
		_pigment = pigment
		if fresh:
			repaint(0.0)
		queue_redraw()

	func clear(waiting: String) -> void:
		player_name = ""
		_waiting = waiting
		_painted = 0.0
		_stroke.visible = false
		queue_redraw()

	func repaint(delay: float) -> void:
		if player_name.is_empty() or not is_inside_tree():
			return
		if _tween != null:
			_tween.kill()
		_stroke.visible = true
		var show := func(f: float) -> void:
			_painted = f
			_stroke.show_values(f, 0.0, 0.0, _pigment)
			queue_redraw()
		show.call(0.0)
		_tween = create_tween().set_ignore_time_scale(true)
		_tween.tween_method(show, 0.0, 1.0, 0.45).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	func _process(delta: float) -> void:
		if player_name.is_empty() and is_visible_in_tree():
			_age += delta
			queue_redraw()

	func _draw() -> void:
		var side := HORIZONTAL_ALIGNMENT_RIGHT if _mirrored else HORIZONTAL_ALIGNMENT_LEFT
		if player_name.is_empty():
			var breath := 0.45 + 0.2 * sin(_age * 2.0)
			draw_line(Vector2(20.0, size.y - 18.0), Vector2(size.x - 20.0, size.y - 18.0), Color(InkKit.INK, 0.3), 1.5, true)
			draw_string(InkKit.body_font(), Vector2(30.0, size.y * 0.5 + 8.0), _waiting, side, size.x - 60.0, 19, Color(InkKit.INK, breath + 0.15))
			return
		var shown := clampf(_painted * 2.0 - 0.8, 0.0, 1.0)
		var ink := Color(InkKit.lettering_on(_pigment), shown)
		var edge := 56.0
		var seal := Rect2(size.x - 36.0 - edge if _mirrored else 36.0, (size.y - edge) * 0.5, edge, edge)
		draw_string(InkKit.character_font(), Vector2(seal.position.x, seal.end.y - 8.0), InkKit.CHARACTERS.get(_element, ""), HORIZONTAL_ALIGNMENT_CENTER, edge, 52, ink)
		var room := size.x - 170.0
		var left := 60.0 if _mirrored else 110.0
		draw_string(InkKit.title_font(), Vector2(left, size.y * 0.5 - 3.0), InkKit.fit(player_name, InkKit.title_font(), 32, room), side, room, 32, ink)
		draw_string(InkKit.body_font(), Vector2(left, size.y * 0.5 + 19.0), _about, side, room, 16, ink)
