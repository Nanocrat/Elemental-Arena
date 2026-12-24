extends Node3D
## The sounds that say when to press (D94): which one, how long before the blow, once per blow, and that pressing on them works.

const ARENA: PackedScene = preload("res://scenes/arenas/duel_arena.tscn")

var _failures: int = 0
var _player: CharacterMovement
var _rival: CharacterMovement
var _cues: TimingCues

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	MatchSettings.player_element = 0   # Fire, for Paper Sun
	MatchSettings.rival_element = MatchSettings.ELEMENT_IDS.find(&"earth")
	MatchSettings.start_new_match()
	var arena := ARENA.instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	for frame in 5:
		await get_tree().physics_frame
	_player = arena.get_node("Player") as CharacterMovement
	_rival = arena.get_node("AIFighter") as CharacterMovement
	(_rival.get_node("AIFighterBrain") as AIFighterBrain).active = false
	_rival.get_node("AIFighterBrain").set_physics_process(false)
	_player.get_node("PlayerInput").set_process(false)
	_cues = TimingCues.of(_player)
	_check(_cues != null and TimingCues.of(_rival) == null, "only the player's own fighter listens")
	if _cues != null:
		await _blow(DuelMoveset.HEAVY, &"cue_dodge")
		await _blow(&"", &"cue_parry")
		await _dodge_on_cue()
		await _paper_sun()
	MatchSettings.timing_sounds = true
	print("timing cues test %s" % ("passed." if _failures == 0 else "FAILED (%d)" % _failures))
	get_tree().quit(mini(_failures, 1))

func _places() -> void:
	_player.shake_off()
	_rival.shake_off()
	_player.velocity = Vector3.ZERO
	_rival.velocity = Vector3.ZERO
	_rival.set_move_direction(Vector3.ZERO)
	_player.set_move_direction(Vector3.ZERO)
	_player.global_position = Vector3(0.0, 0.05, 1.0)
	_rival.global_position = Vector3(0.0, 0.05, -1.0)
	_player.look_at(_rival.global_position)
	_rival.look_at(_player.global_position)
	_rival.aim_forward = Vector3.BACK
	_player.aim_forward = Vector3.FORWARD
	HealthComponent.find_on(_player).set_health(280.0)
	for frame in 160:
		await get_tree().physics_frame

func _strike(move: StringName) -> void:
	var kit := _rival.get_node("AbilityController") as AbilityController
	kit.reset_cooldowns()
	var aim := AimContext.new(_rival.global_position + Vector3.UP * 1.3, Vector3.BACK)
	aim.target_position = _player.global_position + Vector3.UP
	aim.has_target_position = true
	var blow := move if move != &"" else (_rival.get_node("BasicAttackComboController") as BasicAttackComboController).combo_definition.attacks[0].ability_id
	_check(kit.begin_ability(blow, aim), "%s begins %s" % [blow, kit.get_refusal(blow)])

func _blow(move: StringName, wanted: StringName) -> void:
	await _places()
	_cues.last_cue = &""
	var before := _cues.given
	_strike(move)
	var health := HealthComponent.find_on(_player)
	var was := health.current_health
	var heard := -1.0
	var struck := -1.0
	for frame in 90:
		await get_tree().physics_frame
		if heard < 0.0 and _cues.given > before:
			heard = frame / 60.0
		if struck < 0.0 and health.current_health < was:
			struck = frame / 60.0
	_check(_cues.last_cue == wanted and _cues.given == before + 1, "%s before %s, once (%s, %d)" % [wanted, move if move != &"" else &"a light blow", _cues.last_cue, _cues.given - before])
	_check(struck > 0.0 and heard >= 0.0 and struck - heard >= 0.08 and struck - heard <= TimingCues.LEAD + 0.06, "%.2f s ahead of the blow" % (struck - heard))

## Someone who takes a fifth of a second to answer the sound dodges perfectly.
func _dodge_on_cue() -> void:
	await _places()
	var still := [false]
	Duelist.of(_player).stillness_entered.connect(func() -> void: still[0] = true, CONNECT_ONE_SHOT)
	var before := _cues.given
	_strike(DuelMoveset.HEAVY)
	for frame in 90:
		await get_tree().physics_frame
		if _cues.given > before:
			break
	for frame in 13:
		await get_tree().physics_frame
	_player.set_move_direction(Vector3.RIGHT)
	_player.dodge()
	for frame in 20:
		await get_tree().physics_frame
	_player.set_move_direction(Vector3.ZERO)
	_check(still[0], "a dodge 0.22 s after the sound is a perfect one")
	_check(_cues.last_cue == &"cue_open", "and the opening it makes is heard")

func _paper_sun() -> void:
	await _places()
	for on: bool in [true, false]:
		MatchSettings.timing_sounds = on
		for cue: String in ["cue_tick", "cue_now"]:
			Sfx._last_played.erase(cue)
		_rival.global_position = Vector3(0.0, 0.05, -20.0)
		var kit := _player.get_node("AbilityController") as AbilityController
		kit.reset_cooldowns()
		kit.begin_ability(&"c", AimContext.new(_player.global_position + Vector3.UP, Vector3.FORWARD))
		var sun := _player.find_children("*", "PaperSunExecutor", true, false).front() as PaperSunExecutor
		_check(sun != null, "Paper Sun is up")
		var at_note := INF
		for frame in 80:
			await get_tree().physics_frame
			if at_note == INF and is_instance_valid(sun) and Sfx._last_played.has("cue_now"):
				at_note = sun.closes_in()
		_check(Sfx._last_played.has("cue_tick") == on and Sfx._last_played.has("cue_now") == on, "the ring is %s" % ("heard" if on else "silent with Timing sounds off"))
		if on:
			_check(absf(at_note) <= PaperSunExecutor.PERFECT_WINDOW, "its note falls on the touch (%.2f s off)" % at_note)
		for frame in 30:
			await get_tree().physics_frame

func _check(condition: bool, message: String) -> void:
	if condition:
		print("ok: ", message)
	else:
		_failures += 1
		push_error("FAILED: " + message)
