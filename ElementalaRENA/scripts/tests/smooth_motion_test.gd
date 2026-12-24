extends Node3D
## Headless check that motion glides on a fast screen: run with --fixed-fps 144 (physics stays at 60 Hz). At a steady
## run the model, the camera and a projectile must each move the same distance every rendered frame, and an instant
## move must never be drawn part-way.

const PLAYER_SCENE: PackedScene = preload("res://scenes/actors/player/player.tscn")

var _failures: int = 0
var _player: CharacterMovement
var _rig: PlayerAnimationController
signal frame_done

func _ready() -> void:
	process_priority = 1000
	for spec: Array in [[Vector3(0, -0.5, 0), Vector3(300, 1, 300)], [Vector3(20.0, 2.0, 4.0), Vector3(12, 6, 0.6)]]:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = spec[1]
		shape.shape = box
		body.add_child(shape)
		add_child(body)
		body.position = spec[0]
	_player = PLAYER_SCENE.instantiate() as CharacterMovement
	_player.position = Vector3(0.0, 0.05, 0.0)
	add_child(_player)
	_player.get_node("PlayerInput").process_mode = Node.PROCESS_MODE_DISABLED
	_player.aim_forward = Vector3.FORWARD
	_rig = _player.get_node("VisualRig") as PlayerAnimationController
	_run.call_deferred()

## Last in the frame: what the screen is about to show.
func _process(_delta: float) -> void:
	frame_done.emit()

func _run() -> void:
	await _seconds(0.4)
	_player.set_move_direction(Vector3.FORWARD)
	await _seconds(1.2)
	var camera := _player.get_node("CameraRig") as Node3D
	var shot := (load("res://resources/abilities/fire/fire_basic_attack_1.tres") as AbilityDefinition).projectile_scene.instantiate() as ElementalProjectile
	shot.configure(_player, 0.0, 5.0, Vector3.FORWARD * 20.0, Vector3.ZERO, Color.WHITE)
	add_child(shot)
	shot.global_position = Vector3(30.0, 5.0, 0.0)
	var first := shot.get_global_transform_interpolated().origin
	_check(first.distance_to(Vector3(30.0, 5.0, 0.0)) < 0.5, "a new projectile appears where it was fired, not streaking from elsewhere")
	await _seconds(0.1)
	var steps := {"body": [], "model": [], "camera": [], "projectile": []}
	var last := {}
	for frame in 100:
		await frame_done
		var now := {"body": _player.global_position, "model": _model(), "camera": camera.global_position, "projectile": shot.get_global_transform_interpolated().origin}
		for key: String in now:
			if last.has(key):
				(steps[key] as Array).append((now[key] as Vector3).distance_to(last[key]))
		last = now
	for key: String in ["model", "camera", "projectile"]:
		var uneven := _unevenness(steps[key])
		_check(uneven < 0.03, "%s moves evenly at 144 fps (varies %.1f%%; the raw 60 Hz body varies %.0f%%)" % [key, uneven * 100.0, _unevenness(steps["body"]) * 100.0])
	for node: Node3D in [_player.get_node("CameraRig/SpringArm3D/Camera3D"), _rig.get_model_skeleton()]:
		_check(not node.is_physics_interpolated(), "%s isn't smoothed twice" % node.name)
	shot.queue_free()
	_player.set_move_direction(Vector3.ZERO)
	await _seconds(0.4)
	# A teleport: every drawn frame is at the old spot or the new one.
	var from := _player.global_position
	var to := from + Vector3(20.0, 0.0, 0.0)
	await get_tree().physics_frame
	_player.global_position = to
	var between := 0
	for frame in 20:
		await frame_done
		var at := _model()
		if at.distance_to(from) > 1.5 and at.distance_to(to) > 1.5:
			between += 1
	_check(between == 0 and _model().distance_to(to) < 1.5, "an instant move is never drawn part-way (%d frames)" % between)
	# The camera pulls in from a wall behind it at once and never sits inside it.
	await _test_wall(camera)
	if _failures == 0:
		print("Smooth motion tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _test_wall(rig: Node3D) -> void:
	var camera := rig.get_node("SpringArm3D/Camera3D") as Camera3D
	_player.global_position = Vector3(20.0, 0.05, -6.0)
	await _seconds(1.5)
	var open := camera.position.z
	_player.set_move_direction(Vector3.BACK)
	_player.aim_forward = Vector3.FORWARD
	var deepest := -INF
	for frame in 700:
		await frame_done
		if absf(camera.global_position.x - 20.0) < 5.0:
			deepest = maxf(deepest, camera.global_position.z)
	_check(camera.position.z < open - 0.5 and deepest < 3.72, "backing towards a wall pulls the camera in, never through it (%.2f m, was %.2f)" % [camera.position.z, open])
	_player.global_position = Vector3(20.0, 0.05, -6.0)
	_player.set_move_direction(Vector3.ZERO)
	await _seconds(1.5)
	_check(absf(camera.position.z - open) < 0.15, "and it drifts back out in the open (%.2f m)" % camera.position.z)

func _model() -> Vector3:
	var skeleton := _rig.get_model_skeleton()
	return skeleton.global_position

func _unevenness(values: Array) -> float:
	var mean := 0.0
	for value: float in values:
		mean += value / values.size()
	var spread := 0.0
	for value: float in values:
		spread += (value - mean) * (value - mean) / values.size()
	return sqrt(spread) / maxf(mean, 0.0001)

func _seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

func _check(condition: bool, label: String) -> void:
	if condition:
		print("ok   ", label)
	else:
		_failures += 1
		print("FAIL ", label)
