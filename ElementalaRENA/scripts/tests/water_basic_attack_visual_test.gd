extends Node3D

const ARENA_SCENE: PackedScene = preload("res://scenes/arenas/test_arena.tscn")

func _ready() -> void:
	_run_visual_check.call_deferred()

func _run_visual_check() -> void:
	var arena := ARENA_SCENE.instantiate() as Node3D
	add_child(arena)
	await get_tree().create_timer(1.0).timeout
	var player := arena.get_node("Player") as Node3D
	var dummy := arena.get_node("TrainingDummy") as TrainingDummy
	# Stand at whip range so the lash has room to reach out.
	player.global_position = dummy.global_position + Vector3(0.0, 0.05, 5.0)
	var player_input := player.get_node("PlayerInput") as PlayerInput
	player_input._select_element(1)
	var camera := player.get_node("CameraRig/SpringArm3D/Camera3D") as Camera3D
	camera.global_position += Vector3.RIGHT * 0.8
	camera.look_at(dummy.global_position + Vector3.UP * 1.3, Vector3.UP)
	# A side-on camera shows each whip's shape; aim still comes from the player camera.
	var side_camera := Camera3D.new()
	add_child(side_camera)
	side_camera.global_position = player.global_position + Vector3(6.5, 2.6, -2.2)
	side_camera.look_at(player.global_position + Vector3(0.0, 1.4, -2.6), Vector3.UP)
	var aim := (player.get_node("AimProvider") as AimProvider).get_aim_context()
	print("Water Forward+ visual test aim hit: ", aim.hit_node)
	side_camera.current = true
	_capture_frame("water_combo_before.png")
	# Moments that show each whip best: crack at full reach, mid-sweep, slam raised and landing.
	var capture_times: Array = [[0.17], [0.15], [0.14, 0.31]]
	var combo := player.get_node("BasicAttackComboController") as BasicAttackComboController
	for attack_index in range(3):
		if not combo.request_attack():
			push_error("Visual check could not start Water combo attack %d." % (attack_index + 1))
			get_tree().quit(1)
			return
		var elapsed := 0.0
		for capture_index in range((capture_times[attack_index] as Array).size()):
			var at: float = capture_times[attack_index][capture_index]
			await get_tree().create_timer(at - elapsed).timeout
			elapsed = at
			_capture_frame("water_combo_attack_%d%s.png" % [attack_index + 1, "" if capture_index == 0 else "b"])
		await get_tree().create_timer(maxf(combo.combo_definition.duration_for(attack_index) - elapsed, 0.0)).timeout
	await get_tree().create_timer(0.35).timeout
	print("Water Forward+ visual test dummy health: %.1f / %.1f" % [dummy.health.current_health, dummy.health.maximum_health])
	_capture_frame("water_combo_after.png")
	if dummy.health.current_health >= dummy.health.maximum_health:
		push_error("Rendered Water combo failed to damage the training dummy.")
		get_tree().quit(1)
		return
	print("Water Forward+ visual captures saved under user://water_combo_test/.")
	get_tree().quit(0)

func _capture_frame(file_name: String) -> void:
	var directory := "user://water_combo_test"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var image := get_viewport().get_texture().get_image()
	var error := image.save_png(directory.path_join(file_name))
	if error != OK:
		push_error("Could not save visual test frame '%s': %s" % [file_name, error_string(error)])
