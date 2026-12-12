extends Node3D
## Forward+ capture of every Lightning and Fire ability flipbook in the test arena, played the way the
## abilities play them (size, facing, ground anchoring). One frame per effect lands in
## user://lightning_effects_test/. Not headless.

const ARENA_SCENE: PackedScene = preload("res://scenes/arenas/test_arena.tscn")
## name, position offset from the dummy, size, beam direction (zero = none), seconds into the effect.
const SHOTS: Array = [
	[&"spark_snap", Vector3(0, 1.0, 0), 1.3, Vector3.ZERO, 0.08],
	[&"finisher_slash", Vector3(0, 1.0, 0), 1.6, Vector3.ZERO, 0.1],
	[&"ball_orb", Vector3(0, 1.2, 0), 1.7, Vector3.ZERO, 0.2],
	[&"ball_detonate", Vector3(0, 1.2, 0), 4.0, Vector3.ZERO, 0.12],
	[&"blink_strike", Vector3(0, 0, 0), 2.6, Vector3.ZERO, 0.08],
	[&"blink_arrive", Vector3(0, 1.0, 0), 2.2, Vector3.ZERO, 0.1],
	[&"afterimage_crackle", Vector3(0, 0.9, 0), 2.1, Vector3.ZERO, 0.2],
	[&"thunderclap_ground", Vector3(0, 0, 0), 9.0, Vector3.ZERO, 0.12],
	[&"counter_guard", Vector3(0, 1.0, 0), 2.4, Vector3.ZERO, 0.2],
	[&"counter_cross", Vector3(0, 1.0, 0), 2.6, Vector3.ZERO, 0.08],
	[&"overcharge_sparks", Vector3(0, 0.95, 0), 2.2, Vector3.ZERO, 0.2],
	[&"rail_charge", Vector3(0, 1.3, 0), 1.2, Vector3.ZERO, 0.2],
	[&"rail_beam", Vector3(0, 1.3, 0), 0.7, Vector3(-8, 0, 0), 0.1],
	[&"rail_muzzle", Vector3(0, 1.3, 0), 1.6, Vector3(-1.6, 0, 0), 0.06],
	[&"storm_cloud", Vector3(0, 4.5, 0), 6.0, Vector3.ZERO, 0.45],
	[&"storm_strike", Vector3(0, 0, 0), 6.0, Vector3.ZERO, 0.08],
	[&"storm_marker", Vector3(0, 0, 0), 5.0, Vector3.ZERO, 0.2],
	[&"static_discharge", Vector3(0, 1.0, 0), 2.4, Vector3.ZERO, 0.15],
	[&"zap_arc", Vector3(0, 1.2, 0), 1.5, Vector3(-4, 0.5, 0), 0.03],
	[&"spark_bolt", Vector3(0, 1.2, 0), 0.9, Vector3.ZERO, 0.1],
	[&"jump_zap", Vector3(0, 1.2, 0), 2.4, Vector3.ZERO, 0.08],
	[&"fire_jab", Vector3(0, 1.0, 0), 1.4, Vector3.ZERO, 0.08],
	[&"fire_finisher", Vector3(0, 1.0, 0), 2.0, Vector3.ZERO, 0.12],
	[&"breath_stream", Vector3(-3, 1.4, 0), 3.0, Vector3(-6, 0, 0), 0.1],
	[&"heat_vent_ring", Vector3(0, 0, 0), 8.0, Vector3.ZERO, 0.15],
	[&"flame_patch", Vector3(0, 0, 0), 2.4, Vector3.ZERO, 0.2],
	[&"inferno_vortex", Vector3(0, 0, 0), 3.6, Vector3.ZERO, 0.2],
	[&"fireball", Vector3(0, 1.2, 0), 1.6, Vector3.ZERO, 0.1],
	[&"fire_explosion", Vector3(0, 1.2, 0), 4.0, Vector3.ZERO, 0.12],
	[&"sun_orb", Vector3(0, 3.5, 0), 5.0, Vector3.ZERO, 0.2],
	[&"flame_jump", Vector3(0, 1.2, 0), 2.6, Vector3.ZERO, 0.1],
	[&"frost_bolt", Vector3(0, 1.3, 0), 1.5, Vector3(-1.7, 0, 0.4), 0.1],
	[&"splash_hit", Vector3(0, 1.0, 0), 1.8, Vector3.ZERO, 0.12],
	[&"tidal_crash", Vector3(0, 1.0, 0), 2.4, Vector3.ZERO, 0.16],
	[&"geyser_column", Vector3(0, 0, 0), 8.0, Vector3.ZERO, 0.3],
	[&"surf_wake", Vector3(0, 0, 0), 3.0, Vector3.ZERO, 0.2],
	[&"heal_swirl", Vector3(0, 1.0, 0), 2.3, Vector3.ZERO, 0.3],
	[&"ice_burst", Vector3(0, 1.0, 0), 3.0, Vector3.ZERO, 0.1],
	[&"wave_crest", Vector3(0, 2.4, 0), 6.0, Vector3.ZERO, 0.2],
]

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var arena := ARENA_SCENE.instantiate() as Node3D
	add_child(arena)
	await get_tree().create_timer(1.0).timeout
	var dummy := arena.get_node("TrainingDummy") as Node3D
	dummy.visible = false
	var spot := dummy.global_position
	var camera := Camera3D.new()
	add_child(camera)
	camera.global_position = spot + Vector3(2.5, 3.2, 6.5)
	camera.look_at(spot + Vector3.UP * 1.3, Vector3.UP)
	camera.make_current()
	GameFeel.enabled = false
	for shot: Array in SHOTS:
		var fx := FlipbookFx.play(shot[0], spot + shot[1], shot[2], null, shot[3])
		var start := Time.get_ticks_msec()
		while (Time.get_ticks_msec() - start) / 1000.0 < float(shot[4]):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		_capture("%s.png" % shot[0])
		if is_instance_valid(fx):
			fx.queue_free()
		await get_tree().process_frame
	print("Lightning effect captures saved under ", ProjectSettings.globalize_path("user://lightning_effects_test"))
	get_tree().quit(0)

func _capture(file_name: String) -> void:
	var directory := "user://lightning_effects_test"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	get_viewport().get_texture().get_image().save_png(directory.path_join(file_name))
