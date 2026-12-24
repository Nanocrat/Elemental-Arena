extends Node
## Screenshots of Frostbound Harbour from fixed cameras, with the hazards set off on cue, and the GPU and script
## time of each view. HUD hidden, AI off.
## $GV --path . --resolution 1600x900 res://tools/frostbound_capture/frostbound_capture.tscn -- --out=<folder>
##   [--only=name,name] [--scene=res://...tscn] [--shots=<file.json>] [--hazards] [--calm]
## A shot: {"from": [x,y,z], "to": [x,y,z], "fov": 70, "player": [x,y,z], "rival": [x,y,z], "wait": 0.9, "hour": 0-1 (0 = evening, 1 = dusk),
## "do": "breach|squall|swing|open|charge", "sheet": "A_1", "anchor": 0}. `do` needs the hazards.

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
	# The map and two fighters, without a match: nothing here depends on the HUD.
	var arena := Node3D.new()
	add_child(arena)
	arena.add_child((load(args.get("scene", "res://scenes/arenas/frostbound_art_environment.tscn")) as PackedScene).instantiate())
	var player := (load("res://scenes/actors/player/player.tscn") as PackedScene).instantiate() as CharacterMovement
	var rival := (load("res://scenes/actors/enemies/ai_fighter.tscn") as PackedScene).instantiate() as CharacterMovement
	player.position = Vector3(0.0, 0.2, 17.0)
	rival.position = Vector3(0.0, 0.2, -17.0)
	rival.rotation.y = PI
	arena.add_child(player)
	arena.add_child(rival)
	(rival.get_node("AIFighterBrain") as AIFighterBrain).active = false
	player.get_node("PlayerInput").set_process(false)
	for layer in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	var camera := Camera3D.new()
	camera.far = 600.0
	add_child(camera)
	var harbour := arena.find_child("Frostbound", true, false) as FrostboundHarbourBuilder
	var shots: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args.get("shots", "res://tools/frostbound_capture/frostbound_shots.json")))
	var wanted: PackedStringArray = (args.get("only", "") as String).split(",", false)
	var viewport := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	DirAccess.make_dir_recursive_absolute(args["out"])
	await get_tree().create_timer(1.5).timeout
	harbour.stand_still()
	for shot_name: String in shots:
		var shot: Dictionary = shots[shot_name]
		if not wanted.is_empty() and not shot_name in wanted:
			continue
		if wanted.is_empty() and shot.has("do") != args.has("hazards"):
			continue
		for pair: Array in [["player", player], ["rival", rival]]:
			if shot.has(pair[0]):
				(pair[1] as CharacterMovement).global_position = _vector(shot[pair[0]])
				(pair[1] as CharacterMovement).velocity = Vector3.ZERO
		camera.fov = shot.get("fov", 70.0)
		camera.look_at_from_position(_vector(shot["from"]), _vector(shot["to"]))
		camera.make_current()
		if harbour.sun != null:
			harbour.sun.set_hour(shot.get("hour", 0.0))
		if shot.has("do"):
			await get_tree().create_timer(0.4).timeout
			_show_hazard(harbour, shot, player)
		await get_tree().create_timer(shot.get("wait", 0.9)).timeout
		var image := get_viewport().get_texture().get_image()
		if not shot.has("do"):
			await RenderingServer.frame_post_draw
			image = get_viewport().get_texture().get_image()
		var times: Array[float] = []
		var script_times: Array[float] = []
		for i in 30:
			await get_tree().process_frame
			times.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
			script_times.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		times.sort()
		script_times.sort()
		image.save_png("%s/%s.png" % [args["out"], shot_name])
		print("SHOT %s gpu %.1f ms, process %.2f ms, %d draws at %s" % [shot_name, times[15], script_times[15], int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), get_viewport().get_visible_rect().size])
		if shot.has("do"):
			await _reset(harbour)
	get_tree().quit()

## Sets off what a shot asks for; `wait` then says how far into it the picture is taken.
func _show_hazard(harbour: FrostboundHarbourBuilder, shot: Dictionary, player: CharacterMovement) -> void:
	for node: Node in [harbour.whale, harbour.squall] + harbour.anchors:
		node.set_physics_process(true)
	match shot["do"]:
		"breach":
			harbour.whale.begin(shot["sheet"])
		"squall":
			harbour.squall.begin()
		"swing":
			harbour.anchors[int(shot["anchor"])].loosen(player)
		"charge":
			harbour.anchors[int(shot["anchor"])].charge(player)
		"open":
			harbour.sheets[shot["sheet"]].melt()

func _reset(harbour: FrostboundHarbourBuilder) -> void:
	harbour.whale._squall_in = INF
	harbour.whale._calm_for = INF
	if harbour.whale.stage == FrostboundWhale.Stage.WARNING:
		await get_tree().create_timer(FrostboundWhale.WARNING_SECONDS).timeout
	if harbour.whale.stage == FrostboundWhale.Stage.BREACH:
		harbour.whale._clock = FrostboundWhale.BREACH_SECONDS
	harbour.squall.stage = FrostboundSquall.Stage.CALM
	await get_tree().create_timer(0.2).timeout
	for sheet: FrostboundSheet in harbour.sheets.values():
		sheet.left = 0.0
	await get_tree().create_timer(2.6).timeout
	harbour.whale._squall_in = INF

func _vector(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])
