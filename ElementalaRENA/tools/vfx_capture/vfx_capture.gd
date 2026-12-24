extends Node3D
## Windowed VFX preview capture on Stone Arena (VFX revamp). Plays effects next to the rival and
## saves frame sheets: one row per effect, `--frames` frames at `--fps`.
##
##   "$GV" --path . --fixed-fps 30 --resolution 1280x720 res://tools/vfx_capture/vfx_capture.tscn -- \
##       --mode=hits --out=E:/.../build/vfx_preview/kit/hits.png [--frames=8] [--every=2]
##   --mode=recipes --recipes=fire/fireball,fire/hit_accent
##   --mode=basics --element=water   (the three basic attacks)
##   --mode=ability --element=fire --abilities=all|<id>,<id>   (player casts at the rival)
##   --mode=clash --abilities=...   (both fighters strike each other at once: how busy a real exchange gets)
##   --view=player   (through the player's own camera with the HUD on, as it looks in a match)
## Runs on low graphics; `--full` uses the player's settings (final pictures). At most two at a time.
## `--foe=<element>` picks the rival's element (random otherwise).
## `--rival=N --aside=N` place the rival N metres ahead and to the right.
## `--cell=N` is each frame's width in pixels (400; 640 with --big).
## `--every=N` keeps every Nth rendered frame (with --fixed-fps 30, every=2 is 15 frames a second).

var _args: Dictionary = {}
var _arena: Node3D
var _player: Node3D
var _rival: Node3D
var _camera: Camera3D
var _rival_spot: Vector3
var _player_spot: Vector3

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		_args[arg.get_slice("=", 0).trim_prefix("--")] = arg.get_slice("=", 1)
	if not _args.has("full"):
		_go_easy()
	await _setup_arena()
	var rows: Array = []
	match String(_args.get("mode", "hits")):
		"hits":
			for element in MatchSettings.ELEMENT_IDS:
				for amount in [6.0, 18.0]:
					rows.append([String(element) + " %d" % int(amount), func() -> void:
						HitFx.play(element, _rival.global_position, amount, -_camera.global_basis.x)])
		"recipes":
			# `id:feet` plays at the rival's feet (cast, ultimate) instead of chest height; `id:mark`
			# lays the element's ground mark there.
			for entry: String in String(_args.get("recipes", "")).split(",", false):
				var id := entry.get_slice(":", 0)
				var where := entry.get_slice(":", 1) if entry.contains(":") else ""
				rows.append([entry, func() -> void:
					if where == "mark":
						ElementFx.mark(StringName(id), _rival_spot, 1.6)
					else:
						VfxSpawner.play_at(id, _rival_spot + (Vector3.ZERO if where == "feet" else Vector3.UP), 1.0, -_camera.global_basis.x)])
		"basics":
			# Three rows, one per hit of the basic combo (the rests between rows keep it going).
			for hit in range(3):
				rows.append(["basic %d" % (hit + 1), func() -> void:
					(_player.get_node("BasicAttackComboController") as BasicAttackComboController).request_attack()])
		"ability":
			for id: String in _ability_ids():
				rows.append([id, func() -> void: _cast(StringName(id))])
		"clash":
			for id: String in _ability_ids():
				rows.append([id, func() -> void:
					_cast(StringName(id))
					_cast(&"f", _rival, _player)])
	var sheets: Array[Image] = []
	for row: Array in rows:
		sheets.append(await _capture_row(row[0], row[1]))
	_save_sheet(sheets, String(_args.get("out", "res://build/vfx_preview/capture.png")))
	get_tree().quit()

func _setup_arena() -> void:
	MatchSettings.training_mode = false
	MatchSettings.game_mode = MatchSettings.GameMode.DUEL
	MatchSettings.map_index = 1
	MatchSettings.player_element = maxi(MatchSettings.ELEMENT_IDS.find(StringName(_args.get("element", "fire"))), 0)
	if _args.has("foe"):
		MatchSettings.rival_element = MatchSettings.ELEMENT_IDS.find(StringName(_args["foe"]))
	MatchSettings.start_new_match()
	_arena = (load(MatchSettings.get_map_scene()) as PackedScene).instantiate()
	(_arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(_arena)
	await get_tree().create_timer(0.8).timeout
	_player = _arena.get_node("Player") as Node3D
	_rival = _arena.get_node("AIFighter") as Node3D
	(_rival.get_node("AIFighterBrain") as AIFighterBrain).active = false
	_rival.get_node("AIFighterBrain").set_physics_process(false)
	(_rival as CharacterMovement).set_move_input(Vector2.ZERO) if _rival.has_method("set_move_input") else null
	_rival.global_position = _player.global_position + _player.global_basis.z * -float(_args.get("rival", "5")) + _player.global_basis.x * float(_args.get("aside", "0"))
	_rival_spot = _rival.global_position
	_player_spot = _player.global_position
	if String(_args.get("mode", "hits")) not in ["ability", "clash"]:
		_rival.process_mode = Node.PROCESS_MODE_DISABLED
	if _player_view():
		await get_tree().create_timer(0.3).timeout
		return
	for layer in _arena.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	_camera = Camera3D.new()
	add_child(_camera)
	var distance := float(_args.get("distance", "6.5"))
	var focus := _rival_spot.lerp(_player.global_position, float(_args.get("focus", "0.25")))
	_camera.global_position = focus + _player.global_basis.x * distance + Vector3.UP * 1.8
	_camera.look_at(focus + Vector3.UP * 1.1)
	_camera.fov = 50.0
	_camera.current = true
	await get_tree().create_timer(0.3).timeout

## Half-resolution 3D, no anti-aliasing, small hard shadows and a frame cap, so captures leave the computer usable.
## Set on the engine only: the player's saved graphics options are never touched.
func _go_easy() -> void:
	var view := get_viewport()
	view.scaling_3d_scale = 0.5
	view.msaa_3d = Viewport.MSAA_DISABLED
	view.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	RenderingServer.directional_shadow_atlas_set_size(1024, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
	Engine.max_fps = 40

func _player_view() -> bool:
	return String(_args.get("view", "side")) == "player"

func _ability_ids() -> Array[String]:
	var wanted := String(_args.get("abilities", "all"))
	var out: Array[String] = []
	var controller := _player.get_node("AbilityController") as AbilityController
	for definition in controller.get_abilities():
		if wanted == "all" or String(definition.ability_id) in wanted.split(","):
			out.append(String(definition.ability_id))
	return out

func _cast(ability_id: StringName, by: Node3D = _player, at: Node3D = _rival) -> void:
	var controller := by.get_node("AbilityController") as AbilityController
	controller.reset_cooldowns()
	controller.set_ultimate_charge(1000.0)
	var origin := by.global_position + Vector3.UP * 1.2
	var point := at.global_position + Vector3.UP * 1.0
	var aim := AimContext.new(origin, point - origin)
	aim.target_position = point
	aim.has_target_position = true
	controller.begin_ability(ability_id, aim)

func _capture_row(label: String, start: Callable) -> Image:
	var frames := int(_args.get("frames", "8"))
	var every := int(_args.get("every", "2"))
	_rival.global_position = _rival_spot
	(_rival as CharacterBody3D).velocity = Vector3.ZERO
	_player.global_position = _player_spot
	(_player as CharacterBody3D).velocity = Vector3.ZERO
	var health := HealthComponent.find_on(_rival)
	health.current_health = health.maximum_health
	await get_tree().physics_frame
	start.call()
	var row: Image = null
	var width := int(_args.get("cell", "640" if _args.has("big") else "400"))
	var cell := Vector2i(width, width * 9 / 16)
	for index in range(frames):
		for skip in range(every):
			await get_tree().process_frame
		var full := get_viewport().get_texture().get_image()
		var crop := full.get_size() if _player_view() else Vector2i(full.get_width() * 5 / 8, full.get_height() * 5 / 8)
		var shot := full.get_region(Rect2i((full.get_size() - crop) / 2, crop))
		shot.resize(cell.x, cell.y, Image.INTERPOLATE_LANCZOS)
		if row == null:
			row = Image.create(cell.x * frames, cell.y, false, shot.get_format())
		row.blit_rect(shot, Rect2i(Vector2i.ZERO, cell), Vector2i(index * cell.x, 0))
	print("captured ", label)
	await get_tree().create_timer(float(_args.get("rest", "0.6"))).timeout
	VfxSpawner.clear()
	return row

func _save_sheet(rows: Array[Image], path: String) -> void:
	if rows.is_empty():
		return
	var width := rows[0].get_width()
	var height := rows[0].get_height()
	var sheet := Image.create(width, height * rows.size(), false, rows[0].get_format())
	for index in range(rows.size()):
		sheet.blit_rect(rows[index], Rect2i(Vector2i.ZERO, Vector2i(width, height)), Vector2i(0, index * height))
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	sheet.save_png(path)
	print("saved ", path)
