extends Node3D
## Plays a fighter model through idle, run, turn, dash, jump, combo and knockdown on Stone Arena.
## Saves frames (needs a window) and every bone pose, for clip videos and clipping checks:
## $GV --path . --fixed-fps 60 --resolution 960x720 res://tools/fighter_capture/fighter_capture.tscn -- --model=<glb> --out=<folder> [--element=lightning] [--palette=1..3] [--stills-only=1] [--head=1] [--strafe=1] [--body=1]

const STEP: int = 3

var _player: CharacterMovement
var _rig: PlayerAnimationController
var _camera: Camera3D
var _out: String
var _frame: int = 0
var _phase: String = "settle"
var _poses: Array = []
var _head_only := false
var _view := Vector3(2.0, 0.9, 2.6)
## Show the player's own game camera instead of the tool's.
var _game_view := false

func _ready() -> void:
	var args := {}
	for arg in OS.get_cmdline_user_args():
		args[arg.get_slice("=", 0)] = arg.get_slice("=", 1)
	_out = args["--out"]
	_head_only = args.has("--head")
	DirAccess.make_dir_recursive_absolute(_out)
	MatchSettings.map_index = 1
	var element := StringName(args.get("--element", "fire"))
	MatchSettings.player_element = MatchSettings.ELEMENT_IDS.find(element)
	MatchSettings.start_new_match()
	var arena := (load(MatchSettings.get_map_scene()) as PackedScene).instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	_player = arena.get_node("Player") as CharacterMovement
	_rig = _player.get_node("VisualRig") as PlayerAnimationController
	var models := _rig.element_models.duplicate()
	models[element] = _load_model(args["--model"])
	_rig.element_models = models
	add_child(arena)
	var rival := arena.get_node("AIFighter") as CharacterMovement
	(rival.get_node("AIFighterBrain") as AIFighterBrain).active = false
	_camera = Camera3D.new()
	_camera.fov = 42.0
	add_child(_camera)
	for layer in find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	await _ticks(30)
	rival.global_position = _player.global_position + Vector3(0, 0, 30)
	_player.get_node("PlayerInput").process_mode = Node.PROCESS_MODE_DISABLED
	_rig.set_palette(int(args.get("--palette", "0")))   # after the match has set its own
	await _ticks(2)
	_rig.get_model_skeleton().skeleton_updated.connect(_record)
	var combo := _player.find_children("*", "BasicAttackComboController", true, false)[0] as BasicAttackComboController
	var start := _player.global_position
	await _do("idle", 60, Vector3.ZERO)
	await _stills()
	if args.has("--stills-only"):
		get_tree().quit(0)
		return
	if args.has("--strafe"):
		_player.aim_forward = Vector3.FORWARD
		for way: Array in [["forward", Vector3.FORWARD], ["left", Vector3.LEFT], ["forward_left", Vector3(-1, 0, -1)], ["right", Vector3.RIGHT], ["back", Vector3.BACK], ["back_left", Vector3(-1, 0, 1)]]:
			await _do(way[0], 60, way[1])
		get_tree().quit(0)
		return
	if args.has("--body"):
		_view = Vector3(-1.4, 0.5, -2.8)
		_player.aim_forward = Vector3.FORWARD
		rival.global_position = start + Vector3(-2.5, 0, -2.5)
		await _do("look_left", 45, Vector3.ZERO)
		rival.global_position = start + Vector3(2.5, 0, -2.5)
		await _do("look_right", 45, Vector3.ZERO)
		for blow: Array in [["hit_light", 7.0], ["hit_hard", 16.0]]:
			DamageService.apply_hit(_player, blow[1], rival, Vector3(-1, 0, 1))
			await _do(blow[0], 30, Vector3.ZERO)
		var step := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.6, 0.22, 1.0)
		shape.shape = box
		var look := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = box.size
		look.mesh = mesh
		step.add_child(shape)
		step.add_child(look)
		add_child(step)
		step.global_position = start + Vector3(0, 0.11, -0.43)
		_player.global_position = start + Vector3.UP * 0.3
		_view = Vector3(3.0, 0.2, -0.6)
		await _do("uneven", 60, Vector3.ZERO)
		step.queue_free()
		_game_view = true
		_player.global_position = start
		rival.global_position = start + Vector3(0.6, 0, -3.0)
		await _do("game_stand", 40, Vector3.ZERO)
		await _do("game_back", 40, Vector3.BACK)
		_player.set_sprint_active(true)
		await _do("game_sprint", 40, Vector3.LEFT)
		get_tree().quit(0)
		return
	await _do("run", 60, Vector3.LEFT)
	_player.set_sprint_active(true)
	await _do("sprint", 45, Vector3.LEFT)
	await _do("turn", 45, Vector3.RIGHT)
	_player.dodge()
	await _do("dash", 36, Vector3.RIGHT)
	_player.jump()
	await _do("jump", 24, Vector3.RIGHT)
	_player.jump()
	await _do("double_jump", 60, Vector3.RIGHT)
	_player.set_sprint_active(false)
	_player.global_position = start
	await _do("stop", 50, Vector3.ZERO)
	for hit in 3:
		combo.request_attack()
		await _do("combo%d" % (hit + 1), 32, Vector3.ZERO)
	await _do("recover", 30, Vector3.ZERO)
	_player.apply_knockdown(0.8)
	await _do("knockdown", 110, Vector3.ZERO)
	await _do("settled", 60, Vector3.ZERO)
	var file := FileAccess.open(_out + "/poses.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(_poses))
	file.close()
	print("CAPTURED ", _poses.size())
	get_tree().quit(0)

## Turnaround and face close-up, in his fighting stance.
func _stills() -> void:
	if DisplayServer.get_name() == "headless":
		return
	set_process(false)
	var forward := -_player.global_transform.basis.z
	var shots: Array = [["1_front", 0.0, 3.3, 0.95], ["2_three_quarter", 40.0, 3.3, 0.95], ["3_side", 90.0, 3.3, 0.95], ["4_back", 160.0, 3.3, 0.95], ["5_face", 25.0, 0.95, 1.6]]
	if _head_only:
		shots = [["1_front", 10.0, 1.35, 1.6], ["2_three_quarter", 50.0, 1.35, 1.6], ["3_side", 100.0, 1.35, 1.6], ["4_back", 165.0, 1.35, 1.6], ["5_full", 25.0, 3.3, 0.95]]
	for still: Array in shots:
		var target := _player.global_position + Vector3.UP * (still[3] as float)
		if still[3] > 1.0:
			var skeleton := _rig.get_model_skeleton()
			target = skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("Head")).origin + Vector3.UP * 0.07
		_camera.global_position = target + forward.rotated(Vector3.UP, deg_to_rad(still[1])) * (still[2] as float) + Vector3.UP * 0.12
		_camera.look_at(target)
		_camera.make_current()
		await _ticks(3)
		await _shot(_out + "/still_%s.png" % still[0])
	set_process(true)

func _do(phase: String, ticks: int, direction: Vector3) -> void:
	_phase = phase
	for tick in ticks:
		_player.set_move_direction(direction)
		await get_tree().physics_frame

func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame

## A project model, or any .glb on disk (unapproved variants needn't be imported into the project).
func _load_model(path: String) -> PackedScene:
	if path.begins_with("res://"):
		return load(path) as PackedScene
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(path, state) != OK:
		push_error("Can't read model %s" % path)
		return null
	var packed := PackedScene.new()
	packed.pack(document.generate_scene(state))
	return packed

func _process(_delta: float) -> void:
	if _camera == null:
		return
	if _game_view:
		(_player.get_node("CameraRig/SpringArm3D/Camera3D") as Camera3D).make_current()
		return
	var target := _player.global_position + Vector3.UP * 0.95
	_camera.global_position = target + _view.normalized() * 3.6
	_camera.look_at(target)
	_camera.make_current()

## Runs after the cloth simulation, while the simulated pose is still on the bones.
func _record() -> void:
	_frame += 1
	if _frame % STEP != 0:
		return
	var skeleton := _rig.get_model_skeleton()
	var bones := {}
	for bone in skeleton.get_bone_count():
		var pose := skeleton.get_bone_global_pose(bone)
		var values: Array = []
		for part: Vector3 in [pose.basis.x, pose.basis.y, pose.basis.z, pose.origin]:
			values.append_array([part.x, part.y, part.z])
		bones[skeleton.get_bone_name(bone)] = values
	_poses.append({"phase": _phase, "bones": bones})
	if DisplayServer.get_name() != "headless":
		_shot(_out + "/%03d_%s.jpg" % [_poses.size(), _phase])

func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(path, 0.9) if path.ends_with("jpg") else get_viewport().get_texture().get_image().save_png(path)
