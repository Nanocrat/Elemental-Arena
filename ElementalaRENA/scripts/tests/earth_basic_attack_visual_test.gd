extends Node3D

const ARENA_SCENE: PackedScene = preload("res://scenes/arenas/test_arena.tscn")
const EARTH_ATTACKS: Array[EarthAttackDefinition] = [
	preload("res://resources/abilities/earth/earth_basic_attack_1.tres"),
	preload("res://resources/abilities/earth/earth_basic_attack_2.tres"),
	preload("res://resources/abilities/earth/earth_basic_attack_3.tres")
]

func _ready() -> void:
	_run_visual_check.call_deferred()

func _run_visual_check() -> void:
	var arena := ARENA_SCENE.instantiate() as Node3D
	add_child(arena)
	await get_tree().create_timer(1.0).timeout
	var player := arena.get_node("Player") as Node3D
	var dummy := arena.get_node("TrainingDummy") as TrainingDummy
	player.global_position = Vector3(-3.0, 0.05, 3.0)
	dummy.health.maximum_health = 200.0
	dummy.health.reset_to_full()
	var camera := player.get_node("CameraRig/SpringArm3D/Camera3D") as Camera3D
	(player.get_node("CameraRig") as Node3D).set_process(false)
	camera.global_position += Vector3.RIGHT * 2.0
	camera.look_at(dummy.global_position + Vector3.UP * 1.3, Vector3.UP)
	_capture_frame("earth_combo_before.png")
	for attack_index in range(EARTH_ATTACKS.size()):
		var attack := EARTH_ATTACKS[attack_index]
		var executor := attack.executor_scene.instantiate() as EarthEruptionExecutor
		player.add_child(executor)
		executor.setup(player, attack)
		var aim_origin := camera.global_position
		var target_point := dummy.global_position + Vector3.UP * 1.0
		var aim := AimContext.new(aim_origin, target_point - aim_origin)
		aim.target_position = target_point
		aim.has_target_position = true
		if not executor.activate(aim):
			push_error("Visual check could not resolve valid ground for Earth attack %d." % (attack_index + 1))
			get_tree().quit(1)
			return
		await get_tree().create_timer(attack.startup_seconds * 0.55).timeout
		_capture_frame("earth_combo_attack_%d_rising.png" % (attack_index + 1))
		await get_tree().create_timer(attack.startup_seconds * 0.6 + attack.damage_window_seconds).timeout
		_capture_frame("earth_combo_attack_%d_after.png" % (attack_index + 1))
		await get_tree().create_timer(1.2).timeout
	print("Earth Forward+ visual test dummy health: %.1f / %.1f" % [dummy.health.current_health, dummy.health.maximum_health])
	_capture_frame("earth_combo_final.png")
	if dummy.health.current_health >= dummy.health.maximum_health:
		push_error("Rendered Earth combo failed to damage the training dummy.")
		get_tree().quit(1)
		return
	print("Earth Forward+ visual captures saved under user://earth_combo_test/.")
	get_tree().quit(0)

func _capture_frame(file_name: String) -> void:
	var directory := "user://earth_combo_test"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var image := get_viewport().get_texture().get_image()
	var error := image.save_png(directory.path_join(file_name))
	if error != OK:
		push_error("Could not save visual test frame '%s': %s" % [file_name, error_string(error)])
