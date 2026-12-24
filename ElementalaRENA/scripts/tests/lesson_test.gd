extends Node3D
## Plays The Path (D91) from the first word to the last with real input events, to show that every lesson can be finished:
## `--part=0..5` picks the lesson, `--element=0..6` who takes it.

const LIMIT: float = 60.0

var _failures: int = 0
var path: ThePath
var _down: Dictionary = {}
var _wait: float = 0.0
var _last: String = ""

func _ready() -> void:
	var part := 0
	var element := 0
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--part="):
			part = int(argument.trim_prefix("--part="))
		elif argument.begins_with("--element="):
			element = int(argument.trim_prefix("--element="))
	MatchSettings.lessons_done = {}
	MatchSettings.training_mode = true
	MatchSettings.lesson = part
	MatchSettings.player_element = element
	MatchSettings.quick_cast = true
	MatchSettings.start_new_match()
	_check(MatchSettings.get_map_scene() == MatchSettings.MAP_SCENES[MatchSettings.DOJO_MAP], "lessons are held in the Grand Dojo")
	var scene := (load(MatchSettings.get_map_scene()) as PackedScene).instantiate()
	add_child(scene)
	var arena := scene.get_node("ArenaMatch") as ArenaMatch
	for child in arena.get_children():
		_check(not child is TrainingPanel and not child is TrialsPanel, "a lesson has no developer panel")
		if child is ThePath:
			path = child
	_check(path != null, "the lesson runs")
	if path != null:
		while not path._in_scene:
			await get_tree().process_frame
		_check(path.master_kit.get_element().element_id == &"earth", "Master Oru is an Earth fighter")
		_check(not arena._hud.visible, "no HUD during a scene")
		path.hurried = true
		get_tree().create_timer(LIMIT + 20.0).timeout.connect(func() -> void:
			_check(false, "finishes in time (stuck on: %s)" % _open_goals())
			get_tree().quit(1))
		if part == 5:
			await _bout()
		var spent := 0.0
		while spent < LIMIT and not path.stage.is_choosing():
			await get_tree().process_frame
			spent += get_process_delta_time()
			_play(get_process_delta_time())
		_check(path.stage.is_choosing(), "lesson %d can be finished with the keys (stuck on: %s)" % [part + 1, _open_goals()])
		_check(MatchSettings.lessons_done.has(str(part)), "and it is remembered")
		print("lesson %d, element %d: %.0f s of play" % [part + 1, element, spent])
	MatchSettings.training_mode = false
	MatchSettings.lesson = -1
	if _failures == 0:
		print("Lesson tests passed.")
	get_tree().quit(1 if _failures > 0 else 0)

## The bout: losing gets another go, winning ends the lesson.
func _bout() -> void:
	while not path._bout:
		await get_tree().process_frame
	_check(path.brain.active, "in the bout the master fights for real")
	HealthComponent.find_on(path.player).apply_damage(9999.0, path.master)
	while path._losses == 0 or not path._bout:
		await get_tree().process_frame
	_check(HealthComponent.find_on(path.player).current_health > 200.0 and not path.stage.is_choosing(), "losing means another go at full health")
	HealthComponent.find_on(path.master).apply_damage(9999.0, path.player)

func _open_goals() -> String:
	return ", ".join(path._goals.filter(func(one: Dictionary) -> bool: return one.got < one.need).map(func(one: Dictionary) -> String:
		return "%s %d/%d" % [one.text, one.got, one.need]))

# --- A player with keys -----------------------------------------------------------------

func _key(action: String, on: bool) -> void:
	if bool(_down.get(action, false)) == on:
		return
	_down[action] = on
	var event := InputEventAction.new()
	event.action = action
	event.pressed = on
	event.strength = 1.0 if on else 0.0
	Input.parse_input_event(event)

func _tap(action: String, held: float = 0.05) -> void:
	_key(action, true)
	await get_tree().create_timer(held).timeout
	_key(action, false)

func _play(delta: float) -> void:
	_wait -= delta
	var goals: Array = path._goals.filter(func(one: Dictionary) -> bool: return one.got < one.need)
	if goals.is_empty() or path._in_scene:
		for action: String in _down:
			_key(action, false)
		return
	var what := String(goals[0].event)
	if what != _last:
		_last = what
		_wait = 0.3
		for action: String in _down:
			_key(action, false)
	var me := path.player
	var rig := me.get_node("CameraRig") as ThirdPersonCamera
	var way := path.master.global_position - me.global_position
	way.y = 0.0
	var gap := way.length()
	var roams := what in ["look", "metre", "sprint", "dodge", "long_jump", "jump", "air_jump"]
	if roams:
		rig._yaw += delta * 1.6
	else:
		rig._yaw = atan2(-way.x, -way.z)
	_key("sprint", what in ["sprint", "long_jump", "light_rush"])
	var near := 1.9
	_key("move_forward", what in ["metre", "sprint", "dodge", "long_jump"] or (not roams and gap > near and not what in ["still", "duel_answer", "parried_shot", "blocked"]))
	if what in ["still", "duel_answer"]:
		if path.master_kit.next_impact() < 0.26 and _wait <= 0.0:
			_wait = 1.5
			_tap("dodge")
			if what == "duel_answer":
				_later("basic_attack", 0.4)
		return
	if what == "blocked":
		_key("catch", true)
		return
	if what in ["parried", "parried_shot"]:
		if path.arrives_in() < 0.2 and _wait <= 0.0:
			_wait = 1.0
			_tap("catch")
		return
	if what == "free":
		if me.is_staggered() and _wait <= 0.0:
			_wait = 1.0
			_tap("catch")
		return
	if _wait > 0.0 or me.is_staggered():
		return
	match what:
		"jump":
			_wait = 1.2
			_tap("jump")
		"air_jump":
			_wait = 1.8
			_tap("jump")
			_later("jump", 0.35)
		"dodge":
			_wait = 1.3
			_tap("dodge")
		"long_jump":
			_wait = 2.5
			_tap("dodge")
			_later("jump", 0.12)
		"light_rush":
			if gap < 3.4 and Vector2(me.velocity.x, me.velocity.z).length() > 7.0:
				_wait = 1.0
				_tap("basic_attack")
			elif gap < 2.6:
				_wait = 0.2
				path.places(9.0)
		"light_dodge":
			_wait = 2.0
			if gap < 2.2:
				path.places(5.0)
			_later("dodge", 0.1)
			_later("basic_attack", 0.32)
		"light_air", "back", "breath":
			if gap < 2.6:
				_wait = 1.6
				if what == "light_air":
					_tap("jump")
				_later("basic_attack", 0.2)
		"duel_heavy", "broken":
			if gap < 2.6:
				_wait = 1.5
				_tap("basic_attack", 0.5)
		"duel_rise", "chase":
			if gap < 2.6:
				_wait = 3.2
				_tap("basic_attack")
				_later("basic_attack", 0.32)
				_later("basic_attack", 0.66, 0.6)
				if what == "chase":
					_chase()
		"duel_fall", "slam":
			if gap < 2.6:
				_wait = 2.4
				_tap("jump")
				_later("jump", 0.25)
				_later("basic_attack", 0.35, 0.6)
		"duel_finisher":
			if path.master_duel.is_broken():
				_wait = 0.5
				_tap("basic_attack")
			else:
				_wait = 1.5
				_tap("basic_attack", 0.5)
		"overdraw":
			_wait = 1.0
			_tap("special_ability")
		"tide":
			_wait = 1.2
			_tap(["special_ability", "ability_e", "ability_r"].pick_random())
		"ultimate":
			_wait = 2.0
			_tap("ultimate")
		_:
			if what.begins_with("use_"):
				_wait = 1.6
				for action: String in PlayerInput.ABILITY_ACTIONS:
					if PlayerInput.ABILITY_ACTIONS[action] == StringName(what.trim_prefix("use_")):
						_tap(action, 0.3)
			elif what == "" and path.duel.flow_strokes() < 2 and (MatchSettings.lesson == 3 or path.kit.get_element().element_id not in [&"air", &"lightning"]) or what in ["hit", "light_4", "smoulder"]:
				if MatchSettings.lesson == 3 and randf() < 0.3:   # Flow wants a mix
					_wait = 1.0
					_tap(["special_ability", "ability_q", "ability_e", "ability_r"].pick_random())
				elif gap < 2.6:
					_wait = 0.36
					_tap("basic_attack")
			elif what == "":   # measured goals of the airy ones: jump in, hit, or strike from a new place
				_wait = 1.4
				if path.kit.get_element().element_id == &"lightning":
					var turn := way.normalized() * 2.2
					me.global_position = path.master.global_position + Vector3(turn.x, me.global_position.y - path.master.global_position.y, turn.z)
					_later("basic_attack", 0.2)
				elif gap < 2.6:
					_tap("jump")
					_later("basic_attack", 0.2)

func _later(action: String, after: float, held: float = 0.05) -> void:
	await get_tree().create_timer(after).timeout
	_tap(action, held)

## Jump as soon as the launch lands.
func _chase() -> void:
	var left := 2.6
	while left > 0.0:
		await get_tree().process_frame
		left -= get_process_delta_time()
		if path.duel.can_chase():
			_key("jump", false)
			_tap("jump")
			return

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error("FAILED: " + message)
