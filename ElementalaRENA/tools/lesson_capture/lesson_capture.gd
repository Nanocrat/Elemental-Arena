extends Node3D
## Pictures of a lesson as the player sees it (D91): one after every spoken line and one of every task.
## Run windowed:  $GV --path . res://tools/lesson_capture/lesson_capture.tscn -- --part=0 --element=0 --out=<folder> [--count=12]

func _option(name_of: String, fallback: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--%s=" % name_of):
			return argument.get_slice("=", 1)
	return fallback

func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	var part := int(_option("part", "0"))
	MatchSettings.training_mode = true
	MatchSettings.lesson = part
	MatchSettings.player_element = int(_option("element", "0"))
	MatchSettings.start_new_match()
	var scene := (load(MatchSettings.get_map_scene()) as PackedScene).instantiate()
	add_child(scene)
	var path: ThePath
	for child in scene.get_node("ArenaMatch").get_children():
		if child is ThePath:
			path = child
	var out := _option("out", "user://")
	await get_tree().create_timer(2.0).timeout
	var taken := 0
	await _save(out, part, taken)
	while taken < int(_option("count", "12")) and not path.stage.is_choosing():
		var was := path.stage._words.text + str(path._goals)
		if path._in_scene:
			await get_tree().create_timer(0.5).timeout
			path.stage.write_all()
			await get_tree().create_timer(0.5).timeout
			taken += 1
			await _save(out, part, taken)
			path._advance = true
			path.stage.write_all()
		else:
			await get_tree().create_timer(2.2).timeout
			taken += 1
			await _save(out, part, taken)
			for one: Dictionary in path._goals:
				one.got = one.need
			await get_tree().create_timer(1.2).timeout
		var left := 4.0
		while left > 0.0 and path.stage._words.text + str(path._goals) == was:
			await get_tree().process_frame
			left -= get_process_delta_time()
	print("SAVED")
	get_tree().quit()

func _save(out: String, part: int, index: int) -> void:
	await RenderingServer.frame_post_draw
	var picture := get_viewport().get_texture().get_image()
	picture.resize(960, 540, Image.INTERPOLATE_LANCZOS)
	picture.save_png(out.path_join("l%d_%02d.png" % [part, index]))
