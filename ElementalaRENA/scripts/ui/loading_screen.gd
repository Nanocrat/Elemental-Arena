extends CanvasLayer
## Autoload "LoadingScreen": covers every scene change (menu → match, round reloads, rematch,
## back to the menu, online starts) so the player never sees the empty grey frames between
## scenes or the first-frame shader stutter. It shows the player's fighter in the element
## select splash style (SplashArt), and for matches a card on the right: the map preview, map
## name, mode and round, the mode's one-line hint and a progress bar. The next scene loads on
## a background thread (ResourceLoader.load_threaded_request); after the switch the screen
## stays up for SETTLE_FRAMES rendered frames, then fades out.
##
## Use `LoadingScreen.change_scene(path)` instead of `get_tree().change_scene_to_file(path)`,
## and `LoadingScreen.reload_current()` instead of `reload_current_scene()`.

signal finished

const MAIN_MENU: String = "res://scenes/ui/main_menu.tscn"
## Shortest time the screen stays up for a new match / for a round reload or menu (seconds,
## real time), so it never flashes by.
const MIN_MATCH_SECONDS: float = 0.9
const MIN_QUICK_SECONDS: float = 0.45
## Frames rendered under the screen after the switch (the new scene's first frames compile
## shaders and settle physics; that hitch happens out of sight).
const SETTLE_FRAMES: int = 4
const FADE_IN: float = 0.18
const FADE_OUT: float = 0.35
const CARD_WIDTH: float = 400.0

var _root: Control
var _splash: SplashArt
var _card: VBoxContainer
var _map_art: TextureRect
var _map_frame: StyleBoxFlat
var _map_name: Label
var _mode_line: Label
var _hint: Label
var _status: Label
var _bar: Control
var _progress: float = 0.0
var _spin: float = 0.0
var _busy: bool = false

func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.theme = UiKit.theme()
	add_child(_root)
	_splash = SplashArt.new()
	_splash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_splash)
	_build_card()
	_root.visible = false

## True while a scene change is in progress (callers ignore repeat requests).
func is_busy() -> bool:
	return _busy

## Shows the loading screen, loads `path` in the background, switches to it, lets it settle
## and fades out. Ignored while another change is running.
func change_scene(path: String) -> void:
	if _busy:
		return
	_busy = true
	var to_menu := path == MAIN_MENU
	var current := get_tree().current_scene
	var reload := current != null and current.scene_file_path == path
	_populate(to_menu, reload)
	var minimum := MIN_QUICK_SECONDS if (to_menu or reload) else MIN_MATCH_SECONDS
	await _fade(1.0, FADE_IN)
	var shown_at := Time.get_ticks_msec()
	var packed := await _load(path)
	var left := minimum - (Time.get_ticks_msec() - shown_at) / 1000.0
	if left > 0.0:
		await get_tree().create_timer(left, true, false, true).timeout
	if packed != null:
		get_tree().change_scene_to_packed(packed)
	else:
		push_error("LoadingScreen: could not load %s" % path)
		get_tree().change_scene_to_file(path)
	for frame in range(SETTLE_FRAMES):
		await get_tree().process_frame
	await _fade(0.0, FADE_OUT)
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

func _fade(alpha: float, seconds: float) -> void:
	if alpha > 0.0 and not _root.visible:
		_root.modulate.a = 0.0
		_root.visible = true
	var tween := create_tween().set_ignore_time_scale(true)
	tween.tween_property(_root, "modulate:a", alpha, seconds)
	await tween.finished
	if alpha <= 0.0:
		_root.visible = false

## Fills the screen for this change: the player's fighter, and the match card unless heading
## to the menu.
func _populate(to_menu: bool, reload: bool) -> void:
	_progress = 0.0
	var element := clampi(MatchSettings.player_round_element(), 0, MatchSettings.ELEMENT_IDS.size() - 1)
	_splash.index = -1   # always slide the art in
	_splash.show_element(element, false, MatchSettings.player_palette)
	var accent := UiKit.menu_accent(element)
	_card.visible = not to_menu
	_status.text = "RETURNING TO MENU" if to_menu else "LOADING"
	if to_menu:
		return
	var map := clampi(MatchSettings.TRAINING_MAP if MatchSettings.training_mode else MatchSettings.map_index, 0, MatchSettings.MAP_NAMES.size() - 1)
	_map_art.texture = load("res://assets/ui/maps/map_%d.png" % map) as Texture2D
	_map_frame.border_color = accent
	_map_name.text = MatchSettings.MAP_NAMES[map].to_upper()
	var mode := MatchSettings.active_mode()
	if MatchSettings.training_mode:
		_mode_line.text = "TRAINING"
		_hint.text = "Practise your kit on the Stone Arena; F1 opens the developer panel."
	else:
		var round_text := ("ROUND %d" % MatchSettings.round_number) if reload else "NEW MATCH"
		_mode_line.text = "%s   ·   %s" % [MatchSettings.MODE_NAMES[mode].to_upper(), round_text]
		_hint.text = MatchSettings.MODE_HINTS[mode]
	_mode_line.add_theme_color_override("font_color", accent.lightened(0.35))

func _build_card() -> void:
	_card = VBoxContainer.new()
	_card.add_theme_constant_override("separation", 10)
	_card.anchor_left = 1.0
	_card.anchor_right = 1.0
	_card.anchor_top = 0.5
	_card.anchor_bottom = 0.5
	_card.offset_left = -CARD_WIDTH - 56.0
	_card.offset_right = -56.0
	_card.offset_top = -210.0
	_card.offset_bottom = 150.0
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_card)
	_card.add_child(UiKit.caption("ENTERING THE ARENA", UiKit.TEXT_DIM))
	_map_name = UiKit.label("", 40, UiKit.TEXT, 0)
	_map_name.add_theme_font_override("font", UiKit.title_font())
	_map_name.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_map_name.add_theme_constant_override("shadow_offset_x", 3)
	_map_name.add_theme_constant_override("shadow_offset_y", 3)
	_card.add_child(_map_name)
	var frame := PanelContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_frame = UiKit.box_style(Color(0, 0, 0, 0.6), 6, UiKit.CRIMSON, 2)
	_map_frame.content_margin_left = 3
	_map_frame.content_margin_right = 3
	_map_frame.content_margin_top = 3
	_map_frame.content_margin_bottom = 3
	frame.add_theme_stylebox_override("panel", _map_frame)
	_card.add_child(frame)
	_map_art = TextureRect.new()
	_map_art.custom_minimum_size = Vector2(CARD_WIDTH - 6.0, (CARD_WIDTH - 6.0) * 9.0 / 16.0)
	_map_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_map_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_map_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_map_art)
	_mode_line = UiKit.label("", 18, UiKit.TEXT, 0)
	_mode_line.add_theme_font_override("font", UiKit.display_font())
	_card.add_child(_mode_line)
	_hint = UiKit.label("", 15, UiKit.TEXT_DIM, 0)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size.x = CARD_WIDTH
	_card.add_child(_hint)
	# Status and progress sit at the bottom right whether or not the card shows.
	var bottom := VBoxContainer.new()
	bottom.add_theme_constant_override("separation", 6)
	bottom.anchor_left = 1.0
	bottom.anchor_right = 1.0
	bottom.anchor_top = 1.0
	bottom.anchor_bottom = 1.0
	bottom.offset_left = -CARD_WIDTH - 56.0
	bottom.offset_right = -56.0
	bottom.offset_top = -86.0
	bottom.offset_bottom = -40.0
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bottom)
	_status = UiKit.label("LOADING", 16, UiKit.TEXT, 0)
	_status.add_theme_font_override("font", UiKit.display_font())
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bottom.add_child(_status)
	_bar = Control.new()
	_bar.custom_minimum_size = Vector2(CARD_WIDTH, 14.0)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.draw.connect(_draw_bar)
	bottom.add_child(_bar)

func _process(delta: float) -> void:
	if not _root.visible:
		return
	_spin += delta
	_bar.queue_redraw()

## Progress bar in the HUD tile language: a dark track, the accent fill, a spinning diamond
## at the head while loading.
func _draw_bar() -> void:
	var accent := _splash.accent
	var track := Rect2(Vector2(0.0, 5.0), Vector2(_bar.size.x, 4.0))
	_bar.draw_rect(track, Color(1, 1, 1, 0.1))
	var shown := lerpf(0.04, 1.0, _progress)
	_bar.draw_rect(Rect2(track.position, Vector2(track.size.x * shown, track.size.y)), accent.lightened(0.2))
	var head := Vector2(track.size.x * shown, track.get_center().y)
	var pulse := 0.5 + 0.5 * sin(_spin * 6.0)
	_bar.draw_colored_polygon(MatchHud.diamond(head, Vector2(4.0 + 1.5 * pulse, 6.0 + 1.5 * pulse)), accent.lightened(0.5))
