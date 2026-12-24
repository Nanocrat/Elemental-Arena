extends Node3D
## Two fighters who only mash their basic attack at each other, every pairing (D95): how trades come out now that
## lights stun. No dodging, guarding or Flow. Prints the share of its health each side loses.
## $GV --headless --fixed-fps 60 --path . res://tools/balance/mash_duels.tscn -- --only=fire [--seconds=10] [--gap=2] [--nostun]

const DUEL_ARENA: PackedScene = preload("res://scenes/arenas/duel_arena.tscn")

func _ready() -> void:
	_run.call_deferred()

func _option(name_of: String, fallback: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--%s=" % name_of):
			return argument.get_slice("=", 1)
	return fallback

func _run() -> void:
	for id in _option("only", ",".join(MatchSettings.ELEMENT_IDS)).split(","):
		for rival in range(MatchSettings.ELEMENT_IDS.size()):
			await _fight(MatchSettings.ELEMENT_IDS.find(StringName(id)), rival)
	get_tree().quit()

func _fight(one: int, two: int) -> void:
	MatchSettings.player_element = one
	MatchSettings.rival_element = two
	MatchSettings.start_new_match()
	var arena := DUEL_ARENA.instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	await get_tree().physics_frame
	var bodies: Array[CharacterMovement] = [arena.get_node("Player"), arena.get_node("AIFighter")]
	bodies[1].get_node("AIFighterBrain").set("active", false)
	bodies[1].get_node("AIFighterBrain").set_physics_process(false)
	bodies[0].get_node("PlayerInput").set_process(false)
	# The player aims like the bot does: there is no mouse here.
	var aim := AIAimProvider.new()
	bodies[0].add_child(aim)
	(bodies[0].get_node("BasicAttackComboController") as BasicAttackComboController).aim_provider = aim
	for provider: AIAimProvider in [aim, bodies[1].get_node("BasicAttackComboController").aim_provider]:
		provider.inaccuracy_degrees = 0.0
	aim.target = bodies[1]
	(bodies[1].get_node("BasicAttackComboController").aim_provider as AIAimProvider).target = bodies[0]
	var gap := float(_option("gap", "2"))
	for index in 2:
		bodies[index].global_position = Vector3(0.0, 0.05, gap * (0.5 - index))
	for frame in 40:
		await get_tree().physics_frame
	if OS.get_cmdline_user_args().has("--nostun"):
		for body in bodies:
			for light in (body.get_node("BasicAttackComboController") as BasicAttackComboController).combo_definition.all_attacks():
				if light != null:
					light.auto_hitstun_seconds = 0.0
					light.auto_knockback = 0.0
	var lost: Array[float] = [0.0, 0.0]
	var held: Array[int] = [0, 0]
	var health: Array[HealthComponent] = [HealthComponent.find_on(bodies[0]), HealthComponent.find_on(bodies[1])]
	var frames := int(float(_option("seconds", "10")) * 60.0)
	for frame in frames:
		for index in 2:
			var body := bodies[index]
			var other := bodies[1 - index]
			body.aim_forward = other.global_position - body.global_position
			body.set_move_direction(body.aim_forward.normalized() if body.aim_forward.length() > 2.4 else Vector3.ZERO)
			if not body.is_staggered():
				(body.get_node("BasicAttackComboController") as BasicAttackComboController).request_attack()
			else:
				held[index] += 1
		await get_tree().physics_frame
		for index in 2:
			lost[index] += (health[index].maximum_health - health[index].current_health) / health[index].maximum_health
			health[index].reset_to_full()
			Duelist.of(bodies[index])._immune_left = 1.0   # Balance is another matter
	print("MASH %-9s v %-9s loses %3.0f%% / %3.0f%%  stunned %3.0f%% / %3.0f%%" % [MatchSettings.ELEMENT_IDS[one], MatchSettings.ELEMENT_IDS[two],
		lost[0] * 100.0, lost[1] * 100.0, 100.0 * held[0] / frames, 100.0 * held[1] / frames])
	arena.queue_free()
	await get_tree().physics_frame
