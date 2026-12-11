extends Node3D
## Forward+ capture of the drawn effects layered on fighters: a Fire fighter running hot (fist
## flames, feet flames, shoulder flares) next to a rival who is burning and carries Static.
## Frames land in user://fighter_fx_test/. Not headless.

const DUEL_ARENA: PackedScene = preload("res://scenes/arenas/duel_arena.tscn")

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	MatchSettings.player_element = 0
	MatchSettings.rival_element = 4
	MatchSettings.start_new_match()
	var arena := DUEL_ARENA.instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	await get_tree().create_timer(0.8).timeout
	var player := arena.get_node("Player") as CharacterMovement
	var rival := arena.get_node("AIFighter") as CharacterMovement
	player.get_node("PlayerInput").set_process(false)
	(rival.get_node("AIFighterBrain") as AIFighterBrain).active = false
	rival.get_node("AIFighterBrain").set_physics_process(false)
	player.global_position = Vector3(-1.2, player.global_position.y, 0)
	rival.global_position = Vector3(1.4, rival.global_position.y, 0)
	for rig in arena.find_children("CameraRig", "", true, false):
		rig.process_mode = Node.PROCESS_MODE_DISABLED
	for cam in arena.find_children("*", "Camera3D", true, false):
		(cam as Camera3D).current = false
	var camera := Camera3D.new()
	add_child(camera)
	camera.global_position = Vector3(0, player.global_position.y + 1.5, 5.2)
	camera.look_at(Vector3(0, player.global_position.y + 1.0, 0), Vector3.UP)
	camera.make_current()
	var abilities := player.get_node("AbilityController") as AbilityController
	abilities.add_heat(95.0)
	var status := StatusEffects.for_target(rival)
	status.apply_burn(player, 6.0, 0.0, 1.0)
	var lightning := load("res://resources/elements/lightning.tres") as ElementDefinition
	status.add_static(player, 3, lightning)
	for index in range(3):
		await get_tree().create_timer(0.7 + index * 0.25).timeout
		camera.make_current()
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var directory := "user://fighter_fx_test"
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
		get_viewport().get_texture().get_image().save_png(directory.path_join("fighters_%d.png" % index))
	print("Fighter effect captures saved under ", ProjectSettings.globalize_path("user://fighter_fx_test"))
	get_tree().quit(0)
