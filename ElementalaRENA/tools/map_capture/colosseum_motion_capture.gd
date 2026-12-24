extends "res://tools/map_capture/map_capture.gd"
## Films a slow camera move as numbered pictures, to look for shimmer and flicker (tools/map_capture/colosseum_motion_check.py).
## Same arguments as map_capture, plus --frames=48; a shot also needs "from2" and "to2", where the move ends.
## Run with --fixed-fps 60 so every picture is one sixtieth of a second apart, however long saving takes.

func _run() -> void:
	var args: Dictionary = {}
	for arg in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=", true, 1)
		args[parts[0]] = parts[1] if parts.size() > 1 else "true"
	MatchSettings.training_mode = false
	MatchSettings.game_mode = MatchSettings.GameMode.DUEL
	MatchSettings.start_new_match()
	var arena := (load(args["scene"]) as PackedScene).instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	(arena.get_node("AIFighter/AIFighterBrain") as AIFighterBrain).active = false
	arena.get_node("Player/PlayerInput").set_process(false)
	for layer in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	var camera := Camera3D.new()
	camera.far = 400.0
	add_child(camera)
	camera.make_current()
	var shots: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args["shots"]))
	var frames := int(args.get("frames", "48"))
	for shot_name: String in shots:
		var shot: Dictionary = shots[shot_name]
		var folder := "%s/%s" % [args["out"], shot_name]
		DirAccess.make_dir_recursive_absolute(folder)
		camera.fov = shot.get("fov", 70.0)
		for i in range(-90, frames):
			var t := maxf(i, 0.0) / (frames - 1)
			camera.look_at_from_position(_vector(shot["from"]).lerp(_vector(shot["from2"]), t), _vector(shot["to"]).lerp(_vector(shot["to2"]), t))
			await RenderingServer.frame_post_draw
			if i >= 0:
				get_viewport().get_texture().get_image().save_png("%s/%03d.png" % [folder, i])
		print("FILM %s %d frames" % [shot_name, frames])
	get_tree().quit()
