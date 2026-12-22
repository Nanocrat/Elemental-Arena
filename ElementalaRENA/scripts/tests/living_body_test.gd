extends Node3D
## Headless checks for the procedural layer on top of the clips (run with --fixed-fps 60): fighters watch their
## opponent, bend with a blow, tip into starts and stops, and stand with both feet on uneven ground.

const PLAYER_SCENE: PackedScene = preload("res://scenes/actors/player/player.tscn")
const RIVAL_SCENE: PackedScene = preload("res://scenes/actors/enemies/ai_fighter.tscn")

var _failures: int = 0
var _player: CharacterMovement
var _rival: CharacterMovement
var _rig: PlayerAnimationController
## Ankles, then hips, as drawn (after every modifier; the skeleton forgets them right after).
var _drawn: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]

func _ready() -> void:
	_box(Vector3(0, -0.5, 0), Vector3(200, 1, 200))
	_box(Vector3(30, 0.1, -1.93), Vector3(4, 0.2, 4))    # a step under the front foot only (z up to 0.07)
	_box(Vector3(60, 0.15, -6.0), Vector3(6, 0.3, 6))       # a step to walk up (front edge at z -3)
	_box(Vector3(90, 2.95, -5), Vector3(6, 0.4, 12)).rotation.x = 0.55   # a ramp up towards -z
	_player = PLAYER_SCENE.instantiate() as CharacterMovement
	_player.position = Vector3(0, 0.05, 0)
	add_child(_player)
	_player.get_node("PlayerInput").process_mode = Node.PROCESS_MODE_DISABLED
	_rival = RIVAL_SCENE.instantiate() as CharacterMovement
	_rival.position = Vector3(0, 0.05, -4)
	add_child(_rival)
	(_rival.get_node("AIFighterBrain") as AIFighterBrain).active = false
	_rig = _player.get_node("VisualRig") as PlayerAnimationController
	var skeleton := _rig.get_model_skeleton()
	skeleton.skeleton_updated.connect(func() -> void:
		for index in 3:
			_drawn[index] = skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone([&"foot_l", &"foot_r", &"pelvis"][index])).origin)
	_run.call_deferred()

func _run() -> void:
	await _test_look()
	await _test_flinch()
	await _test_faces()
	await _test_weight()
	await _test_clips_repeat()
	await _test_feet()
	if _failures == 0:
		print("Living body tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _test_look() -> void:
	# The player faces -Z; positive angles are to their left.
	for spec: Array in [[Vector3(-4, 0.05, -4), 0.785, "ahead to the left"], [Vector3(4, 0.05, -4), -0.785, "ahead to the right"]]:
		_rival.global_position = spec[0]
		await _seconds(1.0)
		var gaze := _gaze_yaw()
		_check(absf(gaze - float(spec[1])) < 0.35, "the head turns to an opponent %s (%.0f of %.0f degrees)" % [spec[2], rad_to_deg(gaze), rad_to_deg(spec[1])])
	_rival.global_position = Vector3(0.3, 0.05, 5)
	await _seconds(1.0)
	_check(absf(_gaze_yaw()) < 0.4, "but not to one right behind (%.0f degrees)" % rad_to_deg(_gaze_yaw()))
	_rival.global_position = Vector3(-4, 0.05, -4)
	_player.set_meta(UltimateExecutor.MasqueradeEffect.META, [])
	await _seconds(1.0)
	_check(_rig._spine.look_weight == 0.0, "a Shadow among his copies doesn't look round")
	_player.remove_meta(UltimateExecutor.MasqueradeEffect.META)
	_rival.set_meta(UltimateExecutor.MasqueradeEffect.META, [])
	await _seconds(0.3)
	_check(_rig._spine.look_weight == 0.0, "and nobody's eyes give him away")
	_rival.remove_meta(UltimateExecutor.MasqueradeEffect.META)

func _test_flinch() -> void:
	var health := HealthComponent.find_on(_player)
	var bends: Array[float] = []
	for amount: float in [6.0, 25.0]:
		for side: float in [-1.0, 1.0]:
			_rival.global_position = Vector3(3.0 * side, 0.05, 0)
			health.reset_to_full()
			await _seconds(0.8)
			var scale_before := Engine.time_scale
			DamageService.apply_hit(_player, amount, _rival, Vector3(-side, 0, 0))
			var most := Vector3.ZERO
			for frame in 20:
				await get_tree().process_frame
				if _rig._spine.get_bend().length() > most.length():
					most = _rig._spine.get_bend()
			var pushed := most.cross(Vector3.UP)
			_check(pushed.x * -side > 0.05 and absf(pushed.x) > absf(pushed.z), "a %.0f damage blow from the %s bends the body away (%.0f degrees)" % [amount, "right" if side > 0.0 else "left", rad_to_deg(most.length())])
			_check(Engine.time_scale == scale_before and not _player.is_staggered(), "and neither stops time nor stuns")
			bends.append(most.length())
	_check(bends[2] > bends[0] * 1.3, "harder blows bend more")
	health.reset_to_full()
	await _seconds(1.0)
	_check(_rig._spine.get_bend().length() < 0.01, "and he straightens up again")

func _test_faces() -> void:
	var models := OnlineDuel.rival_models()
	for wearer: PlayerAnimationController in [_rig, _rival.get_node("VisualRig")]:
		for element: StringName in wearer.element_models:
			wearer.apply_element_model(element)
			_check(wearer._face._faces.size() == 1, "%s has a face that moves" % element)
	_check(models == (_rival.get_node("VisualRig") as PlayerAnimationController).element_models, "online enemies wear the same models as the AI rivals")
	_rig.apply_element_model(&"fire")
	var face := _rig._face
	var blinked := false
	for tick in 360:
		await get_tree().process_frame
		blinked = blinked or face._shut > 0.6
	_check(blinked, "he blinks now and then")
	face._next_blink = 10.0
	await _seconds(0.3)
	_check(is_zero_approx(face._shut), "and opens his eyes again")
	HealthComponent.find_on(_player).apply_damage(6.0, _rival)
	await _seconds(0.12)
	_check(face._shut > 0.9, "a blow makes him wince (%.2f)" % face._shut)
	await _seconds(0.5)
	face.asleep = true
	await _seconds(0.2)
	_check(face._shut > 0.9 and is_zero_approx(face._effort), "knocked out, his eyes stay shut")
	face.asleep = false

func _test_weight() -> void:
	_rival.global_position = Vector3(0, 0.05, -90)
	_player.aim_forward = Vector3.FORWARD
	_player.set_move_direction(Vector3.FORWARD)
	var lean_in := 0.0
	for frame in 20:
		await get_tree().physics_frame
		lean_in = maxf(lean_in, _rig._sway.x)
	await _seconds(1.0)
	var steady := absf(_rig._sway.x)
	_player.set_move_direction(Vector3.ZERO)
	var lean_back := 0.0
	for frame in 20:
		await get_tree().physics_frame
		lean_back = minf(lean_back, _rig._sway.x)
	_check(lean_in > 0.03 and lean_back < -0.03 and steady < 0.01, "he tips into a start and back into a stop (%.1f, %.1f degrees; steady %.1f)" % [rad_to_deg(lean_in), rad_to_deg(lean_back), rad_to_deg(steady)])

## A clip after the first must play on, not be cut by what the last one left behind.
func _test_clips_repeat() -> void:
	var tree: AnimationTree = _rig._animation_tree
	for full_body: bool in [false, true]:
		var layer := "FullAction" if full_body else "Action"
		for round_number in 3:
			_rig.play_action(PlayerAnimationController.FRONT_FLIP, 1.9, full_body)
			await _seconds(0.4)
			_check(bool(tree.get("parameters/%s/active" % layer)), "%s clip %d still plays after 0.4 s" % [layer, round_number + 1])
			await _seconds(1.0)
			_check(not bool(tree.get("parameters/%s/active" % layer)), "%s clip %d has ended" % [layer, round_number + 1])

func _test_feet() -> void:
	_player.velocity = Vector3.ZERO
	_player.global_position = Vector3(10, 0.05, 10)
	await _seconds(1.2)
	# The idle bounces on its toes, so each foot counts at its lowest over a second.
	var flat := await _lowest_soles()
	_check(absf(flat[0]) < 0.06 and absf(flat[1]) < 0.06, "on flat ground both feet are at floor height (%.3f, %.3f)" % [flat[0], flat[1]])
	_player.global_position = Vector3(30, 0.25, 0)
	await _seconds(1.5)
	var gaps := await _lowest_soles()
	_check(absf(gaps[0] - flat[0]) < 0.05 and absf(gaps[1] - flat[1]) < 0.05, "with one foot on a step, both feet still rest on something (off by %.3f, %.3f)" % [gaps[0], gaps[1]])
	var heights := _rig._feet.get_heights()
	_check(absf(heights[0] - heights[1]) > 0.12, "(and that step really was uneven: %.2f, %.2f)" % [heights[0], heights[1]])
	# Up a step: the body jumps in one tick, the model climbs.
	_player.global_position = Vector3(60, 0.05, 0)
	await _seconds(0.5)
	_player.set_move_direction(Vector3.FORWARD)
	var biggest := 0.0
	var body_biggest := 0.0
	var hips_before := _hips()
	var body_before := _player.global_position.y
	for frame in 60:
		await get_tree().process_frame
		body_biggest = maxf(body_biggest, _player.global_position.y - body_before)
		biggest = maxf(biggest, _hips() - hips_before)
		body_before = _player.global_position.y
		hips_before = _hips()
	_check(_player.global_position.y > 0.25 and body_biggest > 0.2 and biggest < body_biggest * 0.5, "the model climbs a step smoothly (at most %.2f m a frame; the body jumped %.2f)" % [biggest, body_biggest])

	# A ramp is not a flight of steps: running up it, the model stays on the surface.
	_player.set_move_direction(Vector3.ZERO)
	_player.velocity = Vector3.ZERO
	_player.global_position = Vector3(90, 0.05, 2)
	await _seconds(0.4)
	_player.set_move_direction(Vector3.FORWARD)
	var lag := 0.0
	for frame in 70:
		await get_tree().physics_frame
		lag = minf(lag, _rig._step_lag)
	_check(_player.global_position.y > 1.0 and lag > -0.02, "running up a ramp he doesn't sink into it (%.2f m, climbed %.1f)" % [lag, _player.global_position.y])

## Height of each ankle above the ground under it, less its height in the rest pose.
func _lowest_soles() -> Array[float]:
	var lowest := _soles()
	for frame in 60:
		await get_tree().physics_frame
		var now := _soles()
		lowest = [minf(lowest[0], now[0]), minf(lowest[1], now[1])]
	return lowest

func _soles() -> Array[float]:
	var skeleton := _rig.get_model_skeleton()
	var gaps: Array[float] = []
	for side in 2:
		var ankle := _drawn[side]
		var ground := CombatQuery.ground_below(_player, ankle, _player, 0.4, 2.0)
		var rest := skeleton.get_bone_global_rest(skeleton.find_bone([&"foot_l", &"foot_r"][side])).origin.y * skeleton.global_basis.get_scale().y
		gaps.append(ankle.y - (ground.position as Vector3).y - rest)
	return gaps

func _hips() -> float:
	return _drawn[2].y

## Where the visible head points, left positive, from the way the body faces.
func _gaze_yaw() -> float:
	var skeleton := _rig.get_model_skeleton()
	var head := skeleton.find_bone(&"Head")
	var turned := skeleton.get_bone_global_pose(head).basis * skeleton.get_bone_global_rest(head).basis.inverse()
	var ahead := _player.global_basis.inverse() * (skeleton.global_basis.orthonormalized() * (turned.orthonormalized() * Vector3.BACK))
	return atan2(-ahead.x, -ahead.z)

func _box(at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	body.position = at
	return body

func _seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

func _check(condition: bool, label: String) -> void:
	if condition:
		print("ok   ", label)
	else:
		_failures += 1
		print("FAIL ", label)
