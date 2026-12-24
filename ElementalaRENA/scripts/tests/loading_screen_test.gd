extends Node
## Headless checks for the LoadingScreen autoload with real scene changes: menu → arena (the
## screen covers the switch and shows the match card), a round reload of the arena, and back to
## the menu (no match card). The test node moves itself under the root so it survives the
## scene changes it drives.

const ARENA: String = "res://scenes/arenas/duel_colosseum_art.tscn"
const MENU: String = "res://scenes/ui/main_menu.tscn"

var _failures: int = 0

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var root := get_tree().root
	get_parent().remove_child(self)
	root.add_child(self)
	MatchSettings.player_element = 2
	if MatchSettings.player_name.is_empty():
		MatchSettings.player_name = "Tester"  # skip the first-launch name prompt
	MatchSettings.map_index = 1
	MatchSettings.training_mode = false
	MatchSettings.game_mode = MatchSettings.GameMode.DUEL
	MatchSettings.start_new_match()
	await _test_change(ARENA, false, "menu → arena")
	_check(get_tree().current_scene.scene_file_path == ARENA, "the arena is now the running scene")
	var before := get_tree().current_scene
	await _test_change("", false, "round reload")
	_check(get_tree().current_scene != before and get_tree().current_scene.scene_file_path == ARENA, "reload_current gives a fresh arena")
	await _test_change(MENU, true, "arena → menu")
	_check(get_tree().current_scene.scene_file_path == MENU, "back on the main menu")
	if _failures == 0:
		print("Loading screen tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

## Starts a change (empty path = reload_current) and checks the screen while it runs and after.
func _test_change(path: String, to_menu: bool, label: String) -> void:
	var screen := LoadingScreen as CanvasLayer
	var root := screen.get_child(0) as Control
	if path.is_empty():
		LoadingScreen.reload_current()
	else:
		LoadingScreen.change_scene(path)
	await get_tree().process_frame
	_check(LoadingScreen.is_busy() and root.visible, "%s: the loading screen is up" % label)
	_check(screen.layer > 100, "%s: it draws above the game and its HUD" % label)
	var card := screen.get("_card") as Control
	_check(card.visible == (not to_menu and not path.is_empty()), "%s: the match card shows only for a new match" % label)
	if not to_menu:
		_check((screen.get("_left") as Array) == [MatchSettings.ELEMENT_IDS[MatchSettings.player_element]], "%s: it shows the player's element" % label)
	LoadingScreen.change_scene(MENU)   # a second request while busy is ignored
	var seconds := 0.0
	while LoadingScreen.is_busy() and seconds < 20.0:
		await get_tree().process_frame
		seconds += get_process_delta_time()
	_check(not LoadingScreen.is_busy() and not root.visible, "%s: finished and hidden (%.1f s)" % [label, seconds])
	_check(is_equal_approx(LoadingScreen.progress(), 1.0), "%s: load progress reached 100%%" % label)

func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		push_error("FAIL: " + message)
		print("FAIL: " + message)
