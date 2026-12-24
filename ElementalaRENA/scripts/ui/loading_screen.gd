extends CanvasLayer
## Autoload "LoadingScreen": covers every scene change (menu → match, round reloads, rematch,
## back to the menu, online starts) so the player never sees the empty grey frames between
## scenes or the first-frame shader stutter. Broad strokes lay paper over the screen (InkWipe);
## for a match the map is then painted onto it as it loads, over a ground line that grows with
## the progress, under who meets whom. The next scene loads on a background thread
## (ResourceLoader.load_threaded_request); after the switch the sheet stays up for
## SETTLE_FRAMES rendered frames, then is brushed off again.
##
## Use `LoadingScreen.change_scene(path)` instead of `get_tree().change_scene_to_file(path)`,
## and `LoadingScreen.reload_current()` instead of `reload_current_scene()`.

signal finished

const MAIN_MENU: String = "res://scenes/ui/main_menu.tscn"
## Shortest time the sheet stays up for a new match / for a round reload or menu (seconds,
## real time), so it never flashes by.
const MIN_MATCH_SECONDS: float = 1.2
const MIN_QUICK_SECONDS: float = 0.35
## Frames rendered under the sheet after the switch (the new scene's first frames compile
## shaders and settle physics; that hitch happens out of sight).
const SETTLE_FRAMES: int = 4
## Longest wait for the map to be painted once it has loaded.
const PAINT_SECONDS: float = 1.2
const COVER_SECONDS: float = 0.42
const CLEAR_SECONDS: float = 0.55
const GROUND: float = 118.0

var _root: Control
var _wipe: InkWipe
var _card: Control
var _picture: InkPicture
var _map_name: InkText
var _mode_line: Label
var _seals: Control
var _ground: InkBar
var _hint: Label
var _status: Label
var _round: InkText
var _progress: float = 0.0
## The ground line and the picture follow the progress smoothly.
var _shown: float = 0.0
var _age: float = 0.0
var _busy: bool = false
var _left: Array[StringName] = []
var _right: Array[StringName] = []

func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.theme = InkKit.theme()
	add_child(_root)
	_wipe = InkWipe.new()
	_root.add_child(_wipe)
	_build_card()
	_root.visible = false

## True while a scene change is in progress (callers ignore repeat requests).
func is_busy() -> bool:
	return _busy

## Covers the screen, loads `path` in the background, switches to it, lets it settle and uncovers
## it. Ignored while another change is running.
func change_scene(path: String) -> void:
	if _busy:
		return
	_busy = true
	var to_menu := path == MAIN_MENU
	var current := get_tree().current_scene
	var reload := current != null and current.scene_file_path == path
	_populate(to_menu, reload)
	var minimum := MIN_QUICK_SECONDS if (to_menu or reload) else MIN_MATCH_SECONDS
	_root.visible = true
	await _wipe.cover(COVER_SECONDS, InkKit.pigment(MatchSettings.ELEMENT_IDS[_element()])).finished
	_open_card(to_menu, reload)
	var shown_at := Time.get_ticks_msec()
	var packed := await _load(path)
	var left := minimum - (Time.get_ticks_msec() - shown_at) / 1000.0
	if left > 0.0:
		await get_tree().create_timer(left, true, false, true).timeout
	# Let the picture finish: the switch below may stall for a moment, better on a finished one.
	var painting := 0.0
	while _card.visible and _shown < 0.97 and painting < PAINT_SECONDS:
		await get_tree().process_frame
		painting += get_process_delta_time()
	if packed != null:
		get_tree().change_scene_to_packed(packed)
	else:
		push_error("LoadingScreen: could not load %s" % path)
		get_tree().change_scene_to_file(path)
	for frame in range(SETTLE_FRAMES):
		await get_tree().process_frame
	var fade := create_tween().set_ignore_time_scale(true)
	fade.tween_property(_card, "modulate:a", 0.0, 0.16)
	await _wipe.clear(CLEAR_SECONDS).finished
	_root.visible = false
	_busy = false
	finished.emit()

## Reloads the running scene behind the loading screen (rounds, rematches).
func reload_current() -> void:
	var current := get_tree().current_scene
	if current == null or current.scene_file_path.is_empty():
		get_tree().reload_current_scene()
		return
	change_scene(current.scene_file_path)

## Load progress of the current change, 0..1 (tests).
func progress() -> float:
	return _progress

func _load(path: String) -> PackedScene:
	_progress = 0.0
	if ResourceLoader.load_threaded_request(path, "PackedScene", true) != OK:
		return load(path) as PackedScene
	var report: Array = []
	while true:
		var status := ResourceLoader.load_threaded_get_status(path, report)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			_progress = 1.0
			return ResourceLoader.load_threaded_get(path) as PackedScene
		if status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return null
		if not report.is_empty():
			_progress = maxf(_progress, float(report[0]))
		await get_tree().process_frame
	return null

func _element() -> int:
	return clampi(MatchSettings.player_round_element(), 0, MatchSettings.ELEMENT_IDS.size() - 1)

func _process(delta: float) -> void:
	if not _root.visible:
		return
	var step := minf(delta / maxf(Engine.time_scale, 0.01), 0.05)
	_age += step
	# Never faster than the brush, never standing still.
	var goal := maxf(_progress, minf(_age * 0.12, 0.5))
	_shown = minf(lerpf(_shown, goal, 1.0 - exp(-step * 5.0)), _shown + step * 1.5)
	_picture.painted = _shown
	_ground.show_values(_shown, 0.0, 0.0, InkKit.INK)

func _populate(to_menu: bool, reload: bool) -> void:
	_progress = 0.0
	_shown = 0.0
	_age = 0.0
	_card.modulate.a = 0.0
	_card.visible = not to_menu and not reload
	_round.visible = reload and not to_menu and not MatchSettings.training_mode
	_round.modulate.a = 0.0
	if to_menu:
		return
	_round.text = "Round %d" % MatchSettings.round_number
	if MatchSettings.is_gauntlet():
		_round.text = "Stage %d" % MatchSettings.round_number
	var map := clampi(MatchSettings.training_map() if MatchSettings.training_mode else MatchSettings.map_index, 0, MatchSettings.MAP_NAMES.size() - 1)
	_picture.show_picture(InkPicture.of_map(map), 0.0, false)
	_picture.painted = 0.0
	_map_name.text = MatchSettings.MAP_NAMES[map]
	var mode := MatchSettings.active_mode()
	_left = [MatchSettings.ELEMENT_IDS[_element()]]
	_right.clear()
	if MatchSettings.training_mode:
		_mode_line.text = "Training" if not MatchSettings.is_lesson() else "The Path"
		_hint.text = "Take your time: the rival only does what you tell it to. F1 opens the tools."
		if MatchSettings.is_lesson():
			_hint.text = ThePath.CHAPTERS[MatchSettings.lesson][1]
	else:
		var length: String = "" if MatchSettings.is_gauntlet() else ", " + MatchSetupScreen.LENGTH_NAMES[clampi(MatchSettings.rounds_to_win - 1, 0, 2)].to_lower()
		_mode_line.text = MatchSettings.MODE_NAMES[mode] + length
		_hint.text = MatchSettings.MODE_HINTS[mode]
		if not MatchSettings.is_multi_fighter() and not Network.is_online() and MatchSettings.rival_element != MatchSettings.RANDOM_ELEMENT:
			_right = [MatchSettings.ELEMENT_IDS[MatchSettings.rival_element]]

func _open_card(to_menu: bool, reload: bool) -> void:
	if to_menu:
		return
	if reload:
		if _round.visible:
			_round.modulate.a = 1.0
			_round.write(0.25)
			_round.create_tween().set_ignore_time_scale(true).tween_callback(_round.dry.bind(0.3)).set_delay(0.5)
		return
	_card.modulate.a = 1.0
	_map_name.write(0.45)
	InkMotion.arrive(_mode_line, 0.12)
	InkMotion.arrive(_seals, 0.2, Vector2(26.0, 0.0))
	InkMotion.arrive(_hint, 0.25)
	InkMotion.arrive(_status, 0.3, Vector2(26.0, 0.0))
	_seals.queue_redraw()

func _build_card() -> void:
	_card = Control.new()
	_card.set_anchors_preset(Control.PRESET_FULL_RECT)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_card)
	_picture = InkPicture.new()
	_place(_picture, Vector4(0.0, 0.0, 1.0, 1.0), Rect2(-40.0, 176.0, 80.0, -176.0 - GROUND))
	_ground = InkBar.new()
	_ground.track = 0.35
	_ground.stroke_seed = 7
	_place(_ground, Vector4(0.0, 1.0, 1.0, 1.0), Rect2(-30.0, -GROUND - 12.0, 100.0, 24.0))
	_map_name = InkText.new(true, 72)
	_map_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_place(_map_name, Vector4.ZERO, Rect2(62.0, 36.0, 860.0, 94.0))
	_mode_line = InkKit.label("", 19)
	_place(_mode_line, Vector4.ZERO, Rect2(68.0, 130.0, 700.0, 28.0))
	_seals = Control.new()
	_seals.draw.connect(_draw_seals)
	_place(_seals, Vector4(1.0, 0.0, 1.0, 0.0), Rect2(-330.0, 62.0, 270.0, 60.0))
	_hint = InkKit.label("", 17)
	_place(_hint, Vector4(0.0, 1.0, 0.0, 1.0), Rect2(66.0, -76.0, 800.0, 28.0))
	_status = InkKit.label("The ground is being painted", 16, false, Color(InkKit.INK, 0.7))
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_place(_status, Vector4(1.0, 1.0, 1.0, 1.0), Rect2(-420.0, -76.0, 360.0, 28.0))
	_round = InkText.new(true, 84)
	_round.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_round)

## `anchors`: left, top, right, bottom. `box`: left and top offset, then how much wider and taller.
func _place(item: Control, anchors: Vector4, box: Rect2) -> void:
	_card.add_child(item)
	item.anchor_left = anchors.x
	item.anchor_top = anchors.y
	item.anchor_right = anchors.z
	item.anchor_bottom = anchors.w
	item.offset_left = box.position.x
	item.offset_top = box.position.y
	item.offset_right = box.end.x
	item.offset_bottom = box.end.y

## Who meets whom, where that is already known.
func _draw_seals() -> void:
	var edge := 52.0
	var x := _seals.size.x - edge
	for id in _right:
		InkKit.draw_seal(_seals, Rect2(x, 0.0, edge, edge), id, InkKit.assign_pigments([_left[0], id] as Array[StringName])[1])
		x -= 14.0
	if not _right.is_empty():
		var width := InkKit.title_font().get_string_size("against", HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
		x -= width
		_seals.draw_string(InkKit.title_font(), Vector2(x, 34.0), "against", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, InkKit.INK)
		x -= 14.0 + edge
	InkKit.draw_seal(_seals, Rect2(x, 0.0, edge, edge), _left[0], InkKit.pigment(_left[0]))
