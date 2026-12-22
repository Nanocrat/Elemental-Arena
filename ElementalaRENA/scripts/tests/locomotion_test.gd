extends Node3D
## Headless checks for facing and footwork: backing away is slower and keeps facing the aim, strafes face the
## aim at full pace, sprinting faces the way it runs (backwards too), the back flip comes out of a backwards
## jump, planted feet stay put in every direction for every fighter, a run stops with a planted step, and
## standing with the aim off to one side steps round to it. Run with --fixed-fps 60.

const PLAYER_SCENE: PackedScene = preload("res://scenes/actors/player/player.tscn")

var _failures: int = 0
var _player: CharacterMovement
var _rig: PlayerAnimationController

func _ready() -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 1.0, 200.0)
	shape.shape = box
	ground.add_child(shape)
	add_child(ground)
	ground.position.y = -0.5
	_player = PLAYER_SCENE.instantiate() as CharacterMovement
	_player.position = Vector3(0.0, 0.05, 0.0)
	add_child(_player)
	_player.get_node("PlayerInput").process_mode = Node.PROCESS_MODE_DISABLED
	_rig = _player.get_node("VisualRig") as PlayerAnimationController
	_player.aim_forward = Vector3.FORWARD
	_run.call_deferred()

func _run() -> void:
	await _ticks(20)
	await _test_facing()
	await _test_feet()
	await _test_standing()
	await _test_back_flip()
	if _failures == 0:
		print("Locomotion tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _test_facing() -> void:
	await _move(Vector3.FORWARD, 30)
	_check(absf(_speed() - _player.base_speed) < 0.3, "running forward is full pace (%.1f)" % _speed())
	await _move(Vector3.BACK, 40)
	_check(absf(_speed() - _player.backpedal_speed) < 0.2 and _player.velocity.z > 0.0, "holding back backs away, slower than running (%.1f m/s)" % _speed())
	_check(_faces(Vector3.FORWARD), "and still faces the aim")
	_player.set_sprint_active(true)
	await _move(Vector3.BACK, 30)
	_check(_speed() > _player.sprint_speed - 0.5 and _faces(Vector3.BACK), "sprinting back turns round and runs (%.1f)" % _speed())
	await _move(Vector3.RIGHT, 50)
	_check(_speed() > _player.sprint_speed - 0.5 and _faces(Vector3.RIGHT), "sprinting sideways turns and runs that way (%.1f)" % _speed())
	_player.set_sprint_active(false)
	for side: Vector3 in [Vector3.LEFT, Vector3.RIGHT]:
		await _move(side, 40)
		_check(absf(_speed() - _player.base_speed) < 0.3 and _faces(Vector3.FORWARD), "strafing %s keeps full pace and the aim" % side)
	# The aim turning under him while he walks back: he keeps walking away from it.
	_player.aim_forward = Vector3.RIGHT
	await _move(Vector3.LEFT, 40)
	_check(_faces(Vector3.RIGHT) and _speed() < _player.backpedal_speed + 0.2, "the aim can turn mid-walk")
	_player.aim_forward = Vector3.FORWARD
	await _move(Vector3.ZERO, 30)

## How fast a planted foot slides over the ground, as a share of the speed the fighter moves at. Planted: the
## ball of the foot near the lowest it gets, now and a frame ago. The middle of all those moments counts, so a
## foot that only matches the ground now and then doesn't pass.
func _test_feet() -> void:
	_player.set_sprint_active(false)
	for way: Array in [["forward", Vector3.FORWARD], ["left", Vector3.LEFT], ["right", Vector3.RIGHT], ["back", Vector3.BACK],
			["forward left", Vector3(-1, 0, -1).normalized()], ["back right", Vector3(1, 0, 1).normalized()]]:
		await _move(way[1], 40)
		var slide := await _slide()
		_check(slide < 0.25, "planted feet hold the ground moving %s (slide %.2f of its speed)" % [way[0], slide])
	var input := _player.get_node("PlayerInput") as PlayerInput
	for index in MatchSettings.ELEMENT_NAMES.size():
		input.select_element(index)
		for sprint: bool in [false, true]:
			_player.set_sprint_active(sprint)
			_player.global_position = Vector3(0, 0.05, 60)   # room to run
			await _move(Vector3.FORWARD, 40)
			if _player.is_skating():
				continue
			var slide := await _slide()
			_check(slide < 0.25, "%s %s without skidding (slide %.2f)" % [MatchSettings.ELEMENT_NAMES[index], "sprints" if sprint else "jogs", slide])
	_player.set_sprint_active(false)
	input.select_element(0)
	_player.global_position = Vector3(0, 0.05, 60)
	await _move(Vector3.ZERO, 40)

func _slide() -> float:
	var skeleton := _rig.get_model_skeleton()
	var paths := {"ball_l": [], "ball_r": []}
	for tick in 60:
		await get_tree().process_frame
		for foot: String in paths:
			paths[foot].append(skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(foot)).origin)
	var slides: Array[float] = []
	for foot: String in paths:
		var path: Array = paths[foot]
		var floor_height: float = path.map(func(spot: Vector3) -> float: return spot.y).min()
		for index in range(1, path.size()):
			if maxf(path[index].y, path[index - 1].y) < floor_height + 0.025:
				slides.append((path[index] - path[index - 1]).slide(Vector3.UP).length() * 60.0 / _speed())
	slides.sort()
	return slides[slides.size() / 2] if not slides.is_empty() else INF

func _test_standing() -> void:
	await _move(Vector3.FORWARD, 40)
	_player.set_move_direction(Vector3.ZERO)
	await _ticks(8)
	_check(_state() == PlayerAnimationController.STATE_STOP, "letting go of a run plants the feet (%s)" % _state())
	await _move(Vector3.FORWARD, 4)
	_check(_state() == PlayerAnimationController.STATE_GROUND, "and running on cuts that short at once (%s)" % _state())
	await _move(Vector3.ZERO, 45)
	_check(_state() == PlayerAnimationController.STATE_GROUND, "a finished stop is back to standing (%s)" % _state())
	_player.aim_forward = Vector3(0.7, 0, -1).normalized()
	await _ticks(30)
	_check(_faces(Vector3.FORWARD), "standing, a small turn of the aim leaves the feet where they are")
	_player.aim_forward = Vector3.RIGHT
	await _ticks(8)
	_check(_state() == PlayerAnimationController.STATE_TURN, "a big one makes him step round (%s)" % _state())
	await _ticks(40)
	_check(_faces(Vector3.RIGHT) and _state() == PlayerAnimationController.STATE_GROUND, "until he faces it and stands again (%s)" % _state())
	_player.aim_forward = Vector3.FORWARD
	await _ticks(60)
	# The same with Steel's greatsword in hand: he keeps hold of it through both.
	(_player.get_node("PlayerInput") as PlayerInput).select_element(MatchSettings.ELEMENT_IDS.find(&"steel"))
	await _ticks(4)
	_rig.set_sword_stance(true)
	await _move(Vector3.FORWARD, 40)
	_player.set_move_direction(Vector3.ZERO)
	await _ticks(8)
	_check(_state() == PlayerAnimationController.STATE_STOP and _rig._stop_node.animation == &"run/Sword_run_stop" and _rig.has_both_hands_on_sword(), "Steel plants his feet with the greatsword in both hands (%s)" % _state())
	await _ticks(45)
	_player.aim_forward = Vector3.RIGHT
	await _ticks(8)
	_check(_state() == PlayerAnimationController.STATE_TURN and _rig._turn_node.animation == &"run/Sword_turn_step_r", "and steps round with it (%s)" % _rig._turn_node.animation)
	_player.aim_forward = Vector3.FORWARD
	await _ticks(60)
	(_player.get_node("PlayerInput") as PlayerInput).select_element(0)
	await _ticks(4)

func _state() -> StringName:
	return _rig._playback.get_current_node()

func _test_back_flip() -> void:
	await _move(Vector3.BACK, 20)
	_player.jump()
	await _move(Vector3.BACK, 14)
	_check(_faces(Vector3.FORWARD), "a backwards jump leaves the ground facing the aim")
	_player.jump()
	await _move(Vector3.BACK, 6)
	_check(_player.last_air_jump_backward and _rig._full_clip.animation == PlayerAnimationController.BACK_FLIP, "Fire's double jump is then a back flip")
	_check(_faces(Vector3.FORWARD) and _player.velocity.z > 4.0, "still facing the aim, travelling backwards (%.1f m/s)" % _player.velocity.z)
	await _move(Vector3.ZERO, 60)

func _move(direction: Vector3, ticks: int) -> void:
	_player.set_move_direction(direction)
	await _ticks(ticks)

func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame

func _speed() -> float:
	return Vector2(_player.velocity.x, _player.velocity.z).length()

func _faces(direction: Vector3) -> bool:
	return (-_player.global_basis.z).dot(direction) > 0.95

func _check(condition: bool, label: String) -> void:
	if condition:
		print("ok   ", label)
	else:
		_failures += 1
		print("FAIL ", label)
