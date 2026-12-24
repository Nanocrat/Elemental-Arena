extends SceneTree
## Hair (or a hood) on a low-poly fighter, simulated by the game's own ClothPhysics while the head turns and the body runs and stops.
## Checks: roots stay on the head, no segment stretches, tips lag while moving, and it settles back to the modelled shape.
## $GV --headless --path . --fixed-fps 60 --script res://tools/blender/fire_meshy/hair_check.gd [-- --out=<folder> saves frames, needs a window; --model=<glb> --part=hood checks another fighter]

var _model := "res://assets/characters/heroes/prototypes/fire_meshy/Fire_Fighter.glb"
var _skeleton: Skeleton3D
var _chains: Dictionary = {}      # chain -> bone indices, root first
var _max_root := 0.0
var _max_stretch := 0.0
var _bend: Dictionary = {}        # phase -> largest bend in degrees
var _phase := "still"
var _failed := false

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var out := ""
	var part := "hair"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--model="):
			_model = arg.trim_prefix("--model=")
		elif arg.begins_with("--part="):
			part = arg.trim_prefix("--part=")
	var holder := Node3D.new()
	root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(holder)
	var model := (load(_model) as PackedScene).instantiate() as Node3D
	holder.add_child(model)
	_skeleton = model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var cloth := ClothPhysics.attach(_skeleton)
	_expect(cloth != null, "ClothPhysics found chains")
	for bone in _skeleton.get_bone_count():
		var bone_name := _skeleton.get_bone_name(bone)
		if bone_name.begins_with("cloth_%s_" % part):
			var chain := bone_name.substr(0, bone_name.rfind("_"))
			if not _chains.has(chain):
				_chains[chain] = []
			(_chains[chain] as Array).append(bone)
	var wanted := 18 if part == "hair" else 4
	_expect(_chains.size() == wanted, "%d %s chains, found %d" % [wanted, part, _chains.size()])
	for chain: String in _chains:
		(_chains[chain] as Array).sort_custom(func(a: int, b: int) -> bool: return _depth(a) < _depth(b))
		_expect(_skeleton.get_bone_name(_skeleton.get_bone_parent(_chains[chain][0])) == "Head", chain + " hangs on Head")
	var camera: Camera3D = null
	if out != "":
		DirAccess.make_dir_recursive_absolute(out)
		camera = Camera3D.new()
		camera.fov = 30.0
		root.add_child(camera)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-40, 30, 0)
		root.add_child(sun)
	_skeleton.skeleton_updated.connect(_measure)
	var head := _skeleton.find_bone("Head")
	var rest := _skeleton.get_bone_rest(head).basis.get_rotation_quaternion()
	var parent := _skeleton.get_bone_global_rest(_skeleton.get_bone_parent(head)).basis.get_rotation_quaternion()
	var state := {"tick": 0, "speed": 0.0}
	var drive := func() -> void:              # once per physics tick, however long a saved frame takes
		var time: float = state["tick"] / 60.0
		state["tick"] += 1
		var turn := 0.0
		_phase = "still"
		if time >= 1.0 and time < 3.0:            # look left and right, one full swing a second
			_phase = "head_turn"
			turn = sin((time - 1.0) * TAU) * deg_to_rad(50.0)
		elif time >= 3.0 and time < 4.5:          # run forward, bobbing
			_phase = "run"
		elif time >= 4.5 and time < 6.0:
			_phase = "stop"
		elif time >= 6.0:
			_phase = "settled"
		state["speed"] = move_toward(state["speed"], 6.0 if _phase == "run" else 0.0, 0.5)
		holder.position += Vector3(0, 0, state["speed"] / 60.0)
		holder.position.y = absf(sin(time * 9.0)) * 0.05 * state["speed"] / 6.0
		_skeleton.set_bone_pose_rotation(head, parent.inverse() * Quaternion(Vector3.UP, turn) * parent * rest)
	physics_frame.connect(drive)
	while state["tick"] < 420:
		await process_frame
		if camera:
			camera.look_at_from_position(holder.position + Vector3(0.9, 1.75, 1.1), holder.position + Vector3(0, 1.72, 0))
			var name := "%s/%03d_%s.jpg" % [out, state["tick"], _phase]
			await RenderingServer.frame_post_draw
			if int(state["tick"]) % 5 == 0:
				root.get_texture().get_image().save_jpg(name, 0.9)
	physics_frame.disconnect(drive)
	print("root drift %.5f m, stretch %.5f m, bend %s" % [_max_root, _max_stretch, _bend])
	_expect(_max_root < 0.0005, "roots stay on the head")
	_expect(_max_stretch < 0.0005, "no segment stretches")
	_expect(_bend["head_turn"] > (4.0 if part == "hair" else 1.0) and _bend["head_turn"] < 75.0, "hair swings with a head turn")
	_expect(_bend["run"] > (4.0 if part == "hair" else 1.0) and _bend["run"] < (75.0 if part == "hair" else 15.0), "hair trails in a run")
	_expect(_bend["settled"] < 1.5, "hair settles back to its shape")
	print("HAIR CHECK ", "FAILED" if _failed else "PASSED")
	quit(1 if _failed else 0)

func _expect(ok: bool, what: String) -> void:
	if not ok:
		_failed = true
		printerr("FAIL: ", what)

func _depth(bone: int) -> int:
	return 0 if bone < 0 else 1 + _depth(_skeleton.get_bone_parent(bone))

## Runs after the simulation, while its pose is still on the bones.
func _measure() -> void:
	var head := _skeleton.find_bone("Head")
	var from_rest := _skeleton.get_bone_global_pose(head) * _skeleton.get_bone_global_rest(head).affine_inverse()
	for chain: String in _chains:
		var bones: Array = _chains[chain]
		_max_root = maxf(_max_root, _skeleton.get_bone_global_pose(bones[0]).origin.distance_to(from_rest * _skeleton.get_bone_global_rest(bones[0]).origin))
		for index in range(1, bones.size()):
			var a := _skeleton.get_bone_global_pose(bones[index - 1]).origin
			var b := _skeleton.get_bone_global_pose(bones[index]).origin
			var ra := from_rest * _skeleton.get_bone_global_rest(bones[index - 1]).origin
			var rb := from_rest * _skeleton.get_bone_global_rest(bones[index]).origin
			_max_stretch = maxf(_max_stretch, absf(a.distance_to(b) - ra.distance_to(rb)))
			_bend[_phase] = maxf(_bend.get(_phase, 0.0), rad_to_deg((b - a).angle_to(rb - ra)))
