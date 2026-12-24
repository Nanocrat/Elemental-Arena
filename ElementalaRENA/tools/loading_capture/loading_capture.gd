extends Node
## Captures the loading screen to build/loading/: a match load (menu → Cinder Caldera, Fire,
## Duel), a round reload and the return to the menu. Needs a window (no --headless):
## $GV --path . --resolution 1920x1080 res://tools/loading_capture/loading_capture.tscn

const OUT: String = "res://build/loading/"

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var root := get_tree().root
	get_parent().remove_child(self)
	root.add_child(self)
	MatchSettings.player_element = 0
	MatchSettings.map_index = 2
	MatchSettings.game_mode = MatchSettings.GameMode.DUEL
	MatchSettings.start_new_match()
	LoadingScreen.change_scene(MatchSettings.get_map_scene())
	await get_tree().create_timer(0.25).timeout
	await _shot("loading_wipe.png")
	while float(LoadingScreen.get("_shown")) < 0.55 and LoadingScreen.is_busy():
		await get_tree().process_frame
	await _shot("loading_match.png")
	while float(LoadingScreen.get("_shown")) < 0.96 and LoadingScreen.is_busy():
		await get_tree().process_frame
	await _shot("loading_match_done.png")
	await LoadingScreen.finished
	await get_tree().create_timer(0.5).timeout
	await _shot("arena_after.png")
	MatchSettings.round_number = 2
	LoadingScreen.reload_current()
	await get_tree().create_timer(0.3).timeout
	await _shot("loading_round_early.png")
	await get_tree().create_timer(0.35).timeout
	await _shot("loading_round.png")
	await LoadingScreen.finished
	LoadingScreen.change_scene(LoadingScreen.MAIN_MENU)
	await get_tree().create_timer(0.3).timeout
	await _shot("loading_menu.png")
	await LoadingScreen.finished
	get_tree().quit(0)

func _shot(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + file_name))
	print("saved ", OUT + file_name)
