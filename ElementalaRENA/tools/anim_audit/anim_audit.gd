extends Node3D
## Animation audit: plays every fighter's autos, abilities, movement and hit reactions on the real
## rig and scores each frame of the visible skeleton. Reports, worst first:
##   POP   a joint jumps in one frame and is slow both before and after (a cut, not a fast strike)
##   SNAP  a joint goes from slow to fast in a single frame (a missing blend)
##   SINK  a foot goes below the floor while standing on it
##   ARM   a hand or forearm passes through the torso or head
## Run: $GV --headless --fixed-fps 60 --path . res://tools/anim_audit/anim_audit.tscn
## Options after "--": --only=fire,water  --case=combo  (substring)  --shots=<folder> (windowed:
## saves a contact sheet per case)  --every=3 (frames between pictures)  --top=3  --until=60
## --trace=ball_r (prints that joint, the facing and the clip for every frame)

const PLAYER_SCENE: PackedScene = preload("res://scenes/actors/player/player.tscn")
const RIVAL_SCENE: PackedScene = preload("res://scenes/actors/enemies/ai_fighter.tscn")
const ELEMENTS: Array[StringName] = [&"fire", &"water", &"earth", &"air", &"lightning", &"shadow", &"steel"]
const JOINTS: Array[StringName] = [&"pelvis", &"spine_03", &"Head", &"lowerarm_l", &"lowerarm_r", &"hand_l", &"hand_r", &"calf_l", &"calf_r", &"foot_l", &"foot_r", &"ball_l", &"ball_r"]
const POP_METRES: float = 0.07
const SNAP_METRES: float = 0.12
const CELL := Vector2i(220, 260)

## Emitted each frame once the skeletons have their final pose.
signal _posed

var _world: Node3D
var _fighter: CharacterMovement
var _rival: CharacterMovement
var _rig: PlayerAnimationController
var _frames: Array[Dictionary] = []
var _recording: bool = false
var _shots: Array[Image] = []
var _shots_dir: String = ""
var _every: int = 3
var _top: int = 3
var _case_filter: String = ""
## Pictures only until this frame (0 = all).
var _until: int = 0
var _camera: Camera3D
var _totals: Dictionary = {}

func _ready() -> void:
	process_priority = 1000
	_run.call_deferred()

func _process(_delta: float) -> void:
	# Twice deferred: first the source skeleton updates, then the retargeted model.
	(func() -> void: _posed.emit.call_deferred()).call_deferred()

func _option(key: String, fallback: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--%s=" % key):
			return argument.get_slice("=", 1)
	return fallback

func _run() -> void:
	_shots_dir = _option("shots", "")
	_every = int(_option("every", "3"))
	_top = int(_option("top", "3"))
	_case_filter = _option("case", "")
	_until = int(_option("until", "0"))
	var only := _option("only", "")
	for index in range(ELEMENTS.size()):
		if only.is_empty() or String(ELEMENTS[index]) in only.split(","):
			await _audit(index)
	print("TOTAL ", _totals)
	get_tree().quit(0)

func _audit(index: int) -> void:
	var element := ELEMENTS[index]
	await _case(index, "locomotion", _play_locomotion)
	await _case(index, "jumps", _play_jumps)
	await _case(index, "dodges", _play_dodges)
	await _case(index, "hits", _play_hits)
	await _case(index, "combo_stand", _play_combo.bind(false))
	await _case(index, "combo_run", _play_combo.bind(true))
	await _case(index, "combo_dodge", _play_combo_dodge)
	if element == &"steel":
		await _case(index, "sword_drawn", _play_sword_drawn)
	var definition := load("res://resources/elements/%s.tres" % element) as ElementDefinition
	for ability in definition.abilities:
		if ability != null and not ability.basic_attack:
			await _case(index, "cast_" + String(ability.resource_path.get_file().get_basename()), _play_ability.bind(ability.ability_id))

# --- Cases --------------------------------------------------------------------------------

func _play_locomotion() -> void:
	await _step(40)
	_fighter.set_move_direction(Vector3.RIGHT)
	await _step(50)
	_fighter.set_sprint_active(true)
	await _step(50)
	_fighter.set_move_direction(Vector3.LEFT)
	await _step(50)
	_fighter.set_move_direction(Vector3.ZERO)
	_fighter.set_sprint_active(false)
	await _step(40)

## The greatsword in hand: a run that stops, a turn on the spot, then his bare-handed casts.
func _play_sword_drawn() -> void:
	(_fighter.get_node("BasicAttackComboController") as BasicAttackComboController).request_attack()
	await _step(50)
	_fighter.set_move_direction(Vector3.FORWARD)
	await _step(24)
	_fighter.set_move_direction(Vector3.ZERO)
	await _step(36)
	_fighter.aim_forward = Vector3.RIGHT
	await _step(36)
	for id: StringName in [&"q", &"e"]:
		(_fighter.get_node("AbilityController") as AbilityController).begin_ability(id, _aim())
		await _step(30)

func _play_jumps() -> void:
	_fighter.jump()
	await _step(70)
	_fighter.set_move_direction(Vector3.RIGHT)
	await _step(20)
	_fighter.jump()
	await _step(22)
	_fighter.release_jump()
	_fighter.jump()
	await _step(100)
	_fighter.set_move_direction(Vector3.ZERO)
	await _step(30)

func _play_dodges() -> void:
	_fighter.dodge()
	await _step(100)
	_fighter.set_move_direction(Vector3.RIGHT)
	await _step(20)
	_fighter.dodge()
	await _step(100)
	_fighter.jump()
	await _step(14)
	_fighter.dodge()
	await _step(90)
	_fighter.set_move_direction(Vector3.ZERO)
	await _step(20)

func _play_hits() -> void:
	var health := HealthComponent.find_on(_fighter)
	for amount in [6.0, 24.0]:
		health.apply_damage(amount, _rival)
		await _step(50)
	_fighter.apply_knockback(Vector3(0.0, 1.0, 14.0), 0.5)
	await _step(80)
	_fighter.apply_knockback(Vector3(1.0, 11.0, 2.0), 0.3)
	await _step(140)
	_fighter.apply_knockdown(0.6)
	await _step(150)

func _play_combo(running: bool) -> void:
	var combo := _fighter.get_node("BasicAttackComboController") as BasicAttackComboController
	if running:
		_fighter.set_move_direction(Vector3.RIGHT)
		await _step(20)
	for frame in range(240):
		combo.request_attack()
		await _step(1)
	_fighter.set_move_direction(Vector3.ZERO)
	await _step(70)

## Autos cut by a roll, a jump and a hit.
func _play_combo_dodge() -> void:
	var combo := _fighter.get_node("BasicAttackComboController") as BasicAttackComboController
	combo.request_attack()
	await _step(10)
	_fighter.set_move_direction(Vector3.RIGHT)
	_fighter.dodge()
	await _step(60)
	combo.request_attack()
	await _step(8)
	_fighter.jump()
	await _step(70)
	_fighter.set_move_direction(Vector3.ZERO)
	await _step(20)
	combo.request_attack()
	await _step(10)
	HealthComponent.find_on(_fighter).apply_damage(24.0, _rival)
	await _step(60)

func _play_ability(ability_id: StringName) -> void:
	var abilities := _fighter.get_node("AbilityController") as AbilityController
	abilities.set_ultimate_charge(1000.0)
	abilities.begin_ability(ability_id, _aim())
	await _step(45)
	abilities.release_ability(ability_id, _aim())
	await _step(110)
	_fighter.set_move_direction(Vector3.RIGHT)
	abilities.reset_cooldowns()
	abilities.set_ultimate_charge(1000.0)
	await _step(20)
	abilities.begin_ability(ability_id, _aim())
	await _step(20)
	abilities.release_ability(ability_id, _aim())
	await _step(60)
	_fighter.set_move_direction(Vector3.ZERO)
	await _step(20)

func _aim() -> AimContext:
	var origin := _fighter.global_position + Vector3.UP * 1.4
	var aim := AimContext.new(origin, (_rival.global_position + Vector3.UP - origin).normalized())
	aim.target_position = _rival.global_position + Vector3.UP
	aim.has_target_position = true
	return aim

# --- World --------------------------------------------------------------------------------

func _case(index: int, case_name: String, play: Callable) -> void:
	if not _case_filter.is_empty() and not case_name.contains(_case_filter):
		return
	seed(7)
	_world = Node3D.new()
	add_child(_world)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(160.0, 1.0, 160.0)
	shape.shape = box
	ground.add_child(shape)
	ground.position.y = -0.5
	_world.add_child(ground)
	_fighter = PLAYER_SCENE.instantiate() as CharacterMovement
	_fighter.position = Vector3(0.0, 0.02, 0.0)
	_world.add_child(_fighter)
	var input := _fighter.get_node("PlayerInput") as PlayerInput
	input.set_process(false)
	input.set_process_unhandled_input(false)
	input.select_element(index)
	(_fighter.get_node("BasicAttackComboController") as BasicAttackComboController).listen_for_player_input = false
	_rival = RIVAL_SCENE.instantiate() as CharacterMovement
	_rival.position = Vector3(0.0, 0.02, -7.0)
	_world.add_child(_rival)
	var brain := _rival.get_node("AIFighterBrain") as AIFighterBrain
	brain.active = false
	brain.set_physics_process(false)
	_rig = _fighter.get_node("VisualRig") as PlayerAnimationController
	_rig.get_model_skeleton().skeleton_updated.connect(_read_joints)
	if not _shots_dir.is_empty():
		_set_up_camera()
	await _step(40)
	_frames.clear()
	_shots.clear()
	_recording = true
	await play.call()
	_recording = false
	_report(ELEMENTS[index], case_name)
	if not _shots_dir.is_empty():
		_save_sheet("%s_%s" % [ELEMENTS[index], case_name])
	_world.queue_free()
	for node in get_children():
		if node != _world:
			node.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

func _set_up_camera() -> void:
	get_window().size = Vector2i(900, 700)
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_COLOR
	sky.environment.background_color = Color(0.62, 0.66, 0.7)
	sky.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.environment.ambient_light_color = Color.WHITE
	sky.environment.ambient_light_energy = 0.6
	_world.add_child(sky)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 40.0, 0.0)
	_world.add_child(sun)
	var plane := MeshInstance3D.new()
	plane.mesh = PlaneMesh.new()
	(plane.mesh as PlaneMesh).size = Vector2(160.0, 160.0)
	_world.add_child(plane)
	for ui in _fighter.find_children("*", "CanvasLayer", true, false):
		(ui as CanvasLayer).visible = false
	_camera = Camera3D.new()
	_camera.fov = 31.0
	_world.add_child(_camera)
	_camera.make_current()

## Advances `count` rendered frames, recording the visible skeleton after each.
func _step(count: int) -> void:
	for index in range(count):
		# The pose as drawn: after this frame's animation, before the next physics step moves the fighter.
		await _posed
		if _camera != null and is_instance_valid(_camera):
			_camera.make_current()
			_camera.global_position = _fighter.global_position + Vector3(2.6, 1.7, -3.2)
			_camera.look_at(_fighter.global_position + Vector3.UP * 0.95)
		if _recording:
			_record()
			if not _shots_dir.is_empty() and _frames.size() % _every == 0 and (_until == 0 or _frames.size() <= _until):
				await RenderingServer.frame_post_draw
				var image := get_viewport().get_texture().get_image()
				# The middle of the window, in the cell's shape.
				var width := mini(image.get_width(), image.get_height() * CELL.x / CELL.y)
				image = image.get_region(Rect2i((image.get_width() - width) / 2, 0, width, image.get_height()))
				image.resize(CELL.x, CELL.y, Image.INTERPOLATE_BILINEAR)
				_shots.append(image)

# --- Measuring ----------------------------------------------------------------------------

## The joints as drawn: only during this signal does the skeleton hold what its own modifiers (FootPlacement) did.
var _drawn: Dictionary = {}

func _read_joints() -> void:
	var skeleton := _rig.get_model_skeleton()
	for joint in JOINTS:
		_drawn[joint] = skeleton.get_bone_global_pose(skeleton.find_bone(joint)).origin

func _record() -> void:
	# Relative to where the fighter stands, so travel doesn't count as limb movement (turning does).
	var to_fighter := Transform3D(Basis(), -_rig.get_smooth_position()) * _rig.get_model_skeleton().global_transform
	var joints := {}
	for joint in JOINTS:
		joints[joint] = to_fighter * (_drawn[joint] as Vector3)
	var tree := _rig.get_node("AnimationTree") as AnimationTree
	var playback := tree.get("parameters/Locomotion/playback") as AnimationNodeStateMachinePlayback
	var clip := String(playback.get_current_node())
	if bool(tree.get("parameters/Action/active")):
		clip += " + " + String((_rig.get("_action_clip") as AnimationNodeAnimation).animation)
	if bool(tree.get("parameters/FullAction/active")):
		clip += " / " + String((_rig.get("_full_clip") as AnimationNodeAnimation).animation)
	_frames.append({"joints": joints, "clip": clip, "grounded": _fighter.is_grounded(), "yaw": rad_to_deg(_rig.global_rotation.y)})

func _report(element: StringName, case_name: String) -> void:
	var found: Array[Array] = []
	var trace := StringName(_option("trace", ""))
	if trace in JOINTS:
		for index in range(1, _frames.size()):
			var at: Vector3 = _frames[index].joints[trace]
			print("  trace %3d  moved %.3f  at %s  yaw %4.0f  %s" % [index, at.distance_to(_frames[index - 1].joints[trace]), at.snappedf(0.01), _frames[index].yaw, _frames[index].clip])
	for joint in JOINTS:
		var moved: Array[float] = [0.0]
		for index in range(1, _frames.size()):
			moved.append((_frames[index].joints[joint] as Vector3).distance_to(_frames[index - 1].joints[joint]))
		for index in range(2, _frames.size() - 1):
			var pop := moved[index] - maxf(moved[index - 1], moved[index + 1])
			var snap := moved[index] - moved[index - 1]
			if pop > POP_METRES:
				found.append([pop, "POP", index, joint])
			elif snap > SNAP_METRES:
				found.append([snap, "SNAP", index, joint])
	for index in range(_frames.size()):
		var joints: Dictionary = _frames[index].joints
		for joint in [&"ball_l", &"ball_r"]:
			if _frames[index].grounded and (joints[joint] as Vector3).y < -0.03:
				found.append([-(joints[joint] as Vector3).y, "SINK", index, joint])
		for joint in [&"hand_l", &"hand_r", &"lowerarm_l", &"lowerarm_r"]:
			var point: Vector3 = joints[joint]
			var near := Geometry3D.get_closest_point_to_segment(point, joints[&"pelvis"], joints[&"spine_03"])
			var depth := 0.115 - point.distance_to(near)
			if depth > 0.0:
				found.append([depth, "ARM", index, joint])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var shown := {}
	var count := {"POP": 0, "SNAP": 0, "SINK": 0, "ARM": 0}
	var lines := PackedStringArray()
	for entry in found:
		count[entry[1]] += 1
		# One line per kind and moment (all joints of one cut land on the same frame).
		var key := "%s%d" % [entry[1], int(entry[2]) / 6]
		if shown.has(key) or shown.size() >= _top * 2:
			continue
		shown[key] = true
		lines.append("    %-4s %.3f m  frame %3d  %-10s %s  <-  %s" % [entry[1], entry[0], entry[2], entry[3], _frames[entry[2]].clip, _frames[entry[2] - 1].clip if entry[2] > 0 else ""])
	for kind in count:
		_totals[kind] = int(_totals.get(kind, 0)) + int(count[kind])
	print("%-10s %-34s POP %3d  SNAP %3d  SINK %3d  ARM %3d" % [element, case_name, count.POP, count.SNAP, count.SINK, count.ARM])
	for line in lines:
		print(line)

func _save_sheet(sheet_name: String) -> void:
	if _shots.is_empty():
		return
	var columns := 10
	var rows := ceili(_shots.size() / float(columns))
	var sheet := Image.create(CELL.x * columns, CELL.y * rows, false, _shots[0].get_format())
	for index in range(_shots.size()):
		sheet.blit_rect(_shots[index], Rect2i(Vector2i.ZERO, CELL), Vector2i(index % columns, index / columns) * CELL)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_shots_dir))
	sheet.save_png(_shots_dir.path_join(sheet_name + ".png"))
