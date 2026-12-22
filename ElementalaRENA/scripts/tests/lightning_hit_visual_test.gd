extends Node3D
## Forward+ capture of the PhotoCraft lightning hit on the training dummy: the painted
## burst plus the white flash. Frames land in user://lightning_hit_test/. Not headless.

const ARENA_SCENE: PackedScene = preload("res://scenes/arenas/test_arena.tscn")
const CAPTURE_TIMES: Array[float] = [0.0, 0.06, 0.13, 0.22, 0.32, 0.45]

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var arena := ARENA_SCENE.instantiate() as Node3D
	add_child(arena)
	await get_tree().create_timer(1.0).timeout
	var dummy := arena.get_node("TrainingDummy") as Node3D
	var camera := Camera3D.new()
	add_child(camera)
	camera.global_position = dummy.global_position + Vector3(1.0, 1.5, 3.0)
	camera.look_at(dummy.global_position + Vector3.UP * 1.0, Vector3.UP)
	camera.make_current()
	await get_tree().process_frame
	GameFeel.enabled = true
	var start := Time.get_ticks_msec()
	VfxSpawner.play_at("lightning/pop", dummy.global_position + Vector3.UP, 1.2)
	GameFeel.screen_flash(0.3)
	for index in range(CAPTURE_TIMES.size()):
		while (Time.get_ticks_msec() - start) / 1000.0 < CAPTURE_TIMES[index]:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		_capture("lightning_hit_%d.png" % index)
	print("Lightning hit captures saved under ", ProjectSettings.globalize_path("user://lightning_hit_test"))
	get_tree().quit(0)

func _capture(file_name: String) -> void:
	var directory := "user://lightning_hit_test"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	get_viewport().get_texture().get_image().save_png(directory.path_join(file_name))
