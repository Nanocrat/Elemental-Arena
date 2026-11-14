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
	var player_input := player.get_node("PlayerInput") as PlayerInput
	player_input._select_element(3)
	var combo := player.get_node("BasicAttackComboController") as BasicAttackComboController
	var aim_provider := player.get_node("AimProvider") as AimProvider
	var camera := player.get_node("CameraRig/SpringArm3D/Camera3D") as Camera3D
	camera.global_position += Vector3.RIGHT * 0.8
	camera.look_at(dummy.global_position + Vector3.UP * 1.35, Vector3.UP)
	var aim := aim_provider.get_aim_context()
	print("Air Forward+ visual test aim hit: ", aim.hit_node)
	_capture_frame("air_combo_before.png")
	for attack_index in range(3):
		if not combo.request_attack():
			push_error("Visual check could not start Air combo attack %d." % (attack_index + 1))
			get_tree().quit(1)
			return
		await get_tree().create_timer(0.035).timeout
		_capture_frame("air_combo_attack_%d.png" % (attack_index + 1))
		await get_tree().create_timer(combo.combo_definition.duration_for(attack_index)).timeout
	await get_tree().create_timer(0.6).timeout
	print("Air Forward+ visual test dummy health: %.1f / %.1f" % [dummy.health.current_health, dummy.health.maximum_health])
	_capture_frame("air_combo_after.png")
	if dummy.health.current_health >= dummy.health.maximum_health:
		push_error("Forward+ visual check fired the Air combo but the training dummy took no damage.")
		get_tree().quit(1)
		return
	print("Air Forward+ visual render captures saved under user://air_combo_test/.")
	get_tree().quit(0)

func _capture_frame(file_name: String) -> void:
	var directory := "user://air_combo_test"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var image := get_viewport().get_texture().get_image()
	if image != null:
		var error := image.save_png(directory.path_join(file_name))
		if error != OK:
			push_error("Could not save visual test frame '%s': %s" % [file_name, error_string(error)])
