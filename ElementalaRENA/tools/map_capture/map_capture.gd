extends Node
## Takes screenshots of a map from fixed cameras and prints the GPU time of each view. HUD hidden, AI off.
## $GV --path . --resolution 1600x900 res://tools/map_capture/map_capture.tscn -- \
##   --scene=res://scenes/arenas/duel_colosseum.tscn --out=<folder> --shots=<file.json> [--only=name,name]
## The JSON maps a shot name to {"from": [x,y,z], "to": [x,y,z], "fov": 70, "layout": 1, "player": [x,y,z]}
## ("layout" only for maps with a ColosseumFloor; "player": where to put the player first; "warn": show the warning; "fire": light the grass there;
## "drop": knock this Colosseum brazier loose, "wait": seconds before the picture, default 0.9; "lift": raise the block nearest here).

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var args: Dictionary = {}
	for arg in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=", true, 1)
		args[parts[0]] = parts[1] if parts.size() > 1 else "true"
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	MatchSettings.training_mode = false
	MatchSettings.game_mode = MatchSettings.GameMode.DUEL
	MatchSettings.start_new_match()
	var arena := (load(args["scene"]) as PackedScene).instantiate()
	var arena_match := arena.get_node("ArenaMatch") as ArenaMatch
	arena_match.countdown_enabled = false
	add_child(arena)
	(arena.get_node("AIFighter/AIFighterBrain") as AIFighterBrain).active = false
	var player := arena.get_node("Player") as CharacterMovement
	player.get_node("PlayerInput").set_process(false)
	for layer in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	var camera := Camera3D.new()
	camera.far = 400.0
	add_child(camera)
	var floors := arena.find_children("*", "ColosseumFloor", true, false)
	var shots: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args["shots"]))
	var wanted: PackedStringArray = (args.get("only", "") as String).split(",", false)
	var viewport := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	DirAccess.make_dir_recursive_absolute(args["out"])
	await get_tree().create_timer(1.5).timeout
	for shot_name: String in shots:
		if not wanted.is_empty() and not shot_name in wanted:
			continue
		var shot: Dictionary = shots[shot_name]
		if shot.has("player"):
			player.global_position = _vector(shot["player"])
			player.velocity = Vector3.ZERO
		if not floors.is_empty():
			var moving := floors[0] as ColosseumFloor
			moving.set_layout(int(shot.get("layout", 0)) as ColosseumFloor.Layout)
			if shot.has("warn"):
				moving.begin(int(shot["warn"]) as ColosseumFloor.Layout)
		if shot.has("fire"):
			GrassFire.ignite_at(get_tree(), _vector(shot["fire"]), player)
			await get_tree().create_timer(1.5).timeout
		if shot.has("drop"):
			(arena.find_children("Brazier_*", "ColosseumBrazier", true, false)[int(shot["drop"])] as ColosseumBrazier).loosen(player)
		if shot.has("lift"):
			(floors[0] as ColosseumFloor).raise_near(_vector(shot["lift"]), 6.0)
		camera.fov = shot.get("fov", 70.0)
		camera.look_at_from_position(_vector(shot["from"]), _vector(shot["to"]))
		camera.make_current()
		await get_tree().create_timer(shot.get("wait", 0.9)).timeout
		var times: Array[float] = []
		for i in 30:
			await get_tree().process_frame
			times.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
		times.sort()
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [args["out"], shot_name])
		print("SHOT %s gpu %.1f ms at %s" % [shot_name, times[15], get_viewport().get_visible_rect().size])
	get_tree().quit()

func _vector(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])
