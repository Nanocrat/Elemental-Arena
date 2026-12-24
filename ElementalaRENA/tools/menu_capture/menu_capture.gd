extends Node
## Captures the menus to build/menus/. Name one or more groups to run only those (they can run side
## by side): main, select, setup, online, settings, match, training, lessons. Needs a window (no --headless):
## $GV --path . res://tools/menu_capture/menu_capture.tscn -- main select

const MAIN_MENU: PackedScene = preload("res://scenes/ui/main_menu.tscn")
const OUT: String = "res://build/menus/"

var _menu: MainMenu

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	if MatchSettings.player_name.is_empty():
		MatchSettings.player_name = "Kaz"
	var groups := OS.get_cmdline_user_args()
	if groups.is_empty():
		groups = PackedStringArray(["main", "select", "setup", "online", "settings", "match", "training"])
	for group in groups:
		if group != "match" and group != "training":
			_menu = MAIN_MENU.instantiate() as MainMenu
			add_child(_menu)
		await call("_capture_" + group)
		if _menu != null:
			_menu.queue_free()
			_menu = null
	get_tree().quit(0)

func _capture_main() -> void:
	MatchSettings.last_setup = {"player_element": 0, "game_mode": 1, "map_index": 2}
	await _shot("main_0_early", 0.5)
	await _shot("main_1_writing", 0.5)
	await _shot("main_2", 2.0)
	_menu.call("_on_main_choice", &"credits")
	await _shot("main_3_travel", 0.25)
	await _shot("main_4_credits", 1.4)
	_menu.queue_free()
	MatchSettings.player_name = ""
	_menu = MAIN_MENU.instantiate() as MainMenu
	add_child(_menu)
	await _shot("main_5_name", 2.4)
	MatchSettings.player_name = "Kaz"

func _capture_select() -> void:
	MatchSettings.player_element = 0
	_menu.call("_show", MainMenu.Screen.SELECT)
	await _shot("select_0_arriving", 0.35)
	var select := _find(ElementSelectScreen) as ElementSelectScreen
	for index in range(MatchSettings.ELEMENT_IDS.size()):
		select.select(index, true)
		if index == 1:
			await _shot("select_1_pick", 0.3)
		await _shot("select_%s" % MatchSettings.ELEMENT_IDS[index], 1.3)
	select.set_palette(2)
	await _shot("select_colour", 0.8)

func _capture_setup() -> void:
	MatchSettings.map_index = 0
	_menu.call("_show", MainMenu.Screen.SETUP)
	var setup := _find(MatchSetupScreen) as MatchSetupScreen
	for map in range(MatchSettings.MAP_NAMES.size()):
		setup.select_map(map)
		if map == 1:
			await _shot("setup_painting", 0.25)
		await _shot("setup_map_%d" % map, 1.2)
	setup.set_mode(MatchSettings.GameMode.GAUNTLET)
	await _shot("setup_gauntlet", 0.5)

func _capture_online() -> void:
	Network.upnp_enabled = false
	_menu.call("_on_main_choice", &"online")
	var connect_panel := _find(OnlineConnectPanel) as OnlineConnectPanel
	await _shot("online_choice", 1.4)
	connect_panel.call("_open_step", OnlineConnectPanel.Step.HOST)
	await _shot("online_host", 0.9)
	connect_panel.call("_open_step", OnlineConnectPanel.Step.JOIN)
	await _shot("online_join", 0.9)
	Network.host(7791)
	connect_panel.leave()
	(_find(OnlineLobbyPanel) as OnlineLobbyPanel).open()
	await _shot("online_lobby", 1.6)
	Network.set_mode(MatchSettings.GameMode.TEAMS_2V2)
	await _shot("online_lobby_teams", 0.9)
	Network.leave()

func _capture_settings() -> void:
	_menu.call("_on_main_choice", &"settings")
	var panel := _find(SettingsPanel) as SettingsPanel
	for page in range(6):
		panel.call("_turn_to", page)
		await _shot("settings_%d" % page, 1.2 if page == 0 else 0.6)

func _capture_match() -> void:
	var record := MatchSettings.record.duplicate()   # these are not real matches
	MatchSettings.player_element = 0
	MatchSettings.game_mode = MatchSettings.GameMode.TEAMS_2V2
	MatchSettings.map_index = 1
	MatchSettings.rounds_to_win = 2
	MatchSettings.start_new_match()
	var arena := (load(MatchSettings.get_map_scene()) as PackedScene).instantiate()
	add_child(arena)
	var fight := (arena if arena is ArenaMatch else arena.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n is ArenaMatch)[0]) as ArenaMatch
	await get_tree().create_timer(6.0).timeout
	await _shot("match_hud", 0.1)
	fight.set_paused(true)
	await _shot("match_pause", 1.0)
	fight.set_paused(false)
	MatchSettings.match_stats = {"Player": {"label": "You", "damage": 612.0, "hits": 31, "kos": 3}, "AIFighter": {"label": "Rival", "damage": 388.0, "hits": 22, "kos": 1},
		"Bot1": {"label": "Ally", "damage": 540.0, "hits": 27, "kos": 2}, "Bot2": {"label": "Rival 2", "damage": 301.0, "hits": 15, "kos": 1}}
	MatchSettings.player_score = 2
	MatchSettings.rival_score = 1
	fight.call("_show_match_end", true)
	await _shot("match_victory_arriving", 0.5)
	await _shot("match_victory", 2.2)
	(fight.get("_end_layer") as Node).queue_free()
	fight.call("_show_match_end", false)
	await _shot("match_defeat", 2.4)
	MatchSettings.record = record
	MatchSettings.save_settings()
	arena.queue_free()

func _capture_training() -> void:
	MatchSettings.training_mode = true
	MatchSettings.start_new_match()
	var arena := (load(MatchSettings.get_map_scene()) as PackedScene).instantiate()
	add_child(arena)
	await get_tree().create_timer(2.0).timeout
	var fight := arena.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n is ArenaMatch)[0] as ArenaMatch
	var trials := fight.get_children().filter(func(n: Node) -> bool: return n is TrialsPanel)[0] as TrialsPanel
	trials._advance(&"dodge", 3)
	trials._advance(&"combo")
	await _shot("training_trials", 0.8)
	(fight.get_children().filter(func(n: Node) -> bool: return n is TrainingPanel)[0] as TrainingPanel).set_open(true)
	await _shot("training_tools", 0.6)
	MatchSettings.training_mode = false
	arena.queue_free()

func _find(type: Variant) -> Node:
	return _menu.find_children("*", "", true, false).filter(func(n: Node) -> bool: return is_instance_of(n, type))[0]

func _shot(file_name: String, wait: float) -> void:
	await get_tree().create_timer(wait, true, false, true).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + file_name + ".png"))
	print("saved ", file_name)

func _capture_lessons() -> void:
	MatchSettings.lessons_done = {"0": true, "1": true}
	_menu.call("_on_main_choice", &"training")
	await _shot("lessons_0", 2.2)
	(_menu._lesson_screen as LessonScreen).chosen.emit(2)
	await _shot("lessons_1_select", 2.0)
