extends Node3D
## Headless checks for the AI: difficulty profiles, dodging projectiles, escaping telegraphs,
## avoiding burning ground and punishing a downed opponent.

const DUEL_ARENA: PackedScene = preload("res://scenes/arenas/duel_arena.tscn")

var _failures: int = 0

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	await _test_difficulty_profiles()
	var dodged_alert := await _projectile_trial(1.0)
	var dodged_blind := await _projectile_trial(0.0)
	_check(dodged_alert and not dodged_blind, "an alert AI dodges an incoming bolt that a non-reacting AI eats")
	var escaped_alert := await _telegraph_trial(1.0)
	var escaped_blind := await _telegraph_trial(0.0)
	_check(escaped_alert and not escaped_blind, "an alert AI leaves Needle Rain's warning circle in time")
	await _test_hazard_avoidance()
	await _test_punish()
	await _test_wall_under_fighter()
	await _test_held_moves()
	await _test_melee_reaction()
	await _test_openings()
	if _failures == 0:
		print("AI behaviour tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _arena(player_element: int, rival_element: int) -> Dictionary:
	MatchSettings.player_element = player_element
	MatchSettings.rival_element = rival_element
	MatchSettings.start_new_match()
	var arena := DUEL_ARENA.instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var player := arena.get_node("Player") as CharacterMovement
	var ai := arena.get_node("AIFighter") as CharacterMovement
	player.get_node("PlayerInput").set_process(false)
	var brain := ai.get_node("AIFighterBrain") as AIFighterBrain
	brain.apply_difficulty(AIFighterBrain.Difficulty.HARD)
	return {"arena": arena, "player": player, "ai": ai, "brain": brain}

func _cleanup(arena: Node) -> void:
	arena.queue_free()
	for child in get_children():
		if child != arena:
			child.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame

func _aim(from: Node3D, point: Vector3) -> AimContext:
	var origin := from.global_position + Vector3.UP * 1.2
	var aim := AimContext.new(origin, point - origin)
	aim.target_position = point
	aim.has_target_position = true
	return aim

func _test_difficulty_profiles() -> void:
	var setup := await _arena(0, 1)
	var brain: AIFighterBrain = setup.brain
	var aim := (setup.ai as Node).get_node("AimProvider") as AIAimProvider
	brain.apply_difficulty(AIFighterBrain.Difficulty.EASY)
	var easy := [brain.think_interval, aim.inaccuracy_degrees, brain.threat_reaction_chance]
	brain.apply_difficulty(AIFighterBrain.Difficulty.HARD)
	var hard := [brain.think_interval, aim.inaccuracy_degrees, brain.threat_reaction_chance]
	_check(easy[0] > hard[0] and easy[1] > hard[1] and easy[2] < hard[2], "Hard reacts faster, aims better and reads threats more than Easy")
	MatchSettings.ai_difficulty = 2
	_check(MatchSettings.DIFFICULTY_NAMES[MatchSettings.ai_difficulty] == "Hard", "difficulty is a match setting")
	MatchSettings.ai_difficulty = 1
	await _cleanup(setup.arena)

## A millstone bowled at a standing AI. Returns true if it was dodged.
func _projectile_trial(reaction: float) -> bool:
	var setup := await _arena(2, 0)
	var player: CharacterMovement = setup.player
	var ai: CharacterMovement = setup.ai
	var brain: AIFighterBrain = setup.brain
	player.global_position = Vector3(0, 0.05, 6)
	ai.global_position = Vector3(0, 0.05, -5)
	await get_tree().create_timer(0.3).timeout
	brain.threat_reaction_chance = reaction
	brain.catch_chance = 0.0
	brain.dodge_on_hit_chance = 0.0
	brain.min_attack_delay = 10.0
	brain.max_attack_delay = 10.0
	brain.set("_attack_delay_left", 10.0)
	brain.ability_aggression = 0.0
	if reaction <= 0.0:   # the control AI stands still (its approach strafe alone can drift it out of the bolt's line)
		brain.active = false
	ai.set_move_direction(Vector3.ZERO)
	var health := ai.get_node("HealthComponent") as HealthComponent
	(player.get_node("AbilityController") as AbilityController).begin_ability(&"c", _aim(player, ai.global_position + Vector3.UP))
	await get_tree().create_timer(1.2).timeout
	var dodged := is_equal_approx(health.current_health, health.maximum_health)
	print("  Bolt trial (reaction %.0f%%): %s" % [reaction * 100.0, "dodged" if dodged else "hit"])
	await _cleanup(setup.arena)
	return dodged

## Needle Rain on the AI's feet. Returns true if it got out.
func _telegraph_trial(reaction: float) -> bool:
	var setup := await _arena(1, 0)
	var player: CharacterMovement = setup.player
	var ai: CharacterMovement = setup.ai
	var brain: AIFighterBrain = setup.brain
	player.global_position = Vector3(0, 0.05, 8)
	ai.global_position = Vector3(0, 0.05, -4)
	await get_tree().create_timer(0.3).timeout
	brain.threat_reaction_chance = reaction
	brain.dodge_on_hit_chance = 0.0
	brain.ability_aggression = 0.0
	brain.set("_attack_delay_left", 10.0)
	brain.min_attack_delay = 10.0
	var health := ai.get_node("HealthComponent") as HealthComponent
	if reaction <= 0.0:
		brain.active = false
		ai.set_move_direction(Vector3.ZERO)
	(player.get_node("AbilityController") as AbilityController).begin_ability(&"r", _aim(player, ai.global_position))
	await get_tree().create_timer(1.3).timeout
	var escaped := is_equal_approx(health.current_health, health.maximum_health)
	print("  Needle Rain trial (reaction %.0f%%): %s" % [reaction * 100.0, "escaped" if escaped else "caught"])
	await _cleanup(setup.arena)
	return escaped

func _test_hazard_avoidance() -> void:
	var setup := await _arena(0, 2)
	var player: CharacterMovement = setup.player
	var ai: CharacterMovement = setup.ai
	var brain: AIFighterBrain = setup.brain
	player.global_position = Vector3(0, 0.05, 10)
	ai.global_position = Vector3(3, 0.05, 0)
	await get_tree().create_timer(0.3).timeout
	brain.ability_aggression = 0.0
	brain.set("_attack_delay_left", 10.0)
	brain.min_attack_delay = 10.0
	var spot := ai.global_position
	var hazard := ElementalHazard.new()
	hazard.configure(player, 1.0, 3.0, 0.3, 4.0, Color(1.0, 0.4, 0.1))
	add_child(hazard)
	hazard.global_position = spot
	await get_tree().create_timer(1.2).timeout
	var moved := Vector2(ai.global_position.x - spot.x, ai.global_position.z - spot.z).length()
	print("  AI moved %.1fm away from burning ground" % moved)
	_check(moved > 1.6, "the AI steps out of burning ground")
	await _cleanup(setup.arena)

func _test_punish() -> void:
	var setup := await _arena(0, 2)
	var player: CharacterMovement = setup.player
	var ai: CharacterMovement = setup.ai
	var brain: AIFighterBrain = setup.brain
	player.global_position = Vector3(0, 0.05, 2)
	ai.global_position = Vector3(0, 0.05, -6)
	await get_tree().create_timer(0.3).timeout
	brain.ability_aggression = 0.0
	brain.set("_attack_delay_left", 0.0)
	var health := player.get_node("HealthComponent") as HealthComponent
	health.reset_to_full()
	player.apply_knockdown(2.5)
	var start := ai.global_position.distance_to(player.global_position)
	var highest := 0.0
	for _i in range(26):
		await get_tree().create_timer(0.1).timeout
		highest = maxf(highest, player.global_position.y)
	var end := ai.global_position.distance_to(player.global_position)
	print("  Punish: distance %.1f -> %.1f, player HP %.0f" % [start, end, health.current_health])
	_check(health.current_health < health.maximum_health, "the AI punishes a knocked-down player")
	_check(highest < 12.0, "nothing launches a fighter into the sky (peak height %.1fm)" % highest)
	await _cleanup(setup.arena)

## A Stone Wall raised under a fighter pops them up a bit, not into orbit.
func _test_wall_under_fighter() -> void:
	var setup := await _arena(2, 0)
	var player: CharacterMovement = setup.player
	var ai: CharacterMovement = setup.ai
	(setup.brain as AIFighterBrain).active = false
	ai.set_move_direction(Vector3.ZERO)
	player.global_position = Vector3(0, 0.05, 6)
	ai.global_position = Vector3(0, 0.05, 0)
	await get_tree().create_timer(0.3).timeout
	(player.get_node("AbilityController") as AbilityController).begin_ability(&"q", _aim(player, ai.global_position))
	var highest := 0.0
	for _i in range(20):
		await get_tree().create_timer(0.1).timeout
		highest = maxf(highest, ai.global_position.y)
	print("  Fighter under a rising wall peaked at %.1fm" % highest)
	_check(highest > 0.5 and highest < 8.0, "a rising wall pops a fighter up without flinging them away")
	await _cleanup(setup.arena)

## Charged shots leave the hand when they are full, not when the longest hold runs out.
func _test_held_moves() -> void:
	var setup := await _arena(2, 4)
	var ai: CharacterMovement = setup.ai
	var brain: AIFighterBrain = setup.brain
	var abilities := ai.get_node("AbilityController") as AbilityController
	brain.ability_aggression = 0.0
	brain.threat_reaction_chance = 0.0
	brain.tactic_chance = 0.0
	brain.set("_attack_delay_left", 10.0)
	(setup.player as CharacterMovement).global_position = ai.global_position + Vector3(0.0, 0.0, 10.0)
	await get_tree().create_timer(0.3).timeout
	var released := [false]
	abilities.ability_released.connect(func(id: StringName, _aim_used: AimContext) -> void: released[0] = released[0] or id == &"rmb")
	_check(brain.call("_use", &"rmb"), "the AI starts Thunder Needle")
	await get_tree().create_timer(0.6).timeout
	_check(not released[0], "it charges it")
	await get_tree().create_timer(0.7).timeout
	_check(released[0], "and lets go once it is charged")
	# It flickers in from far away.
	brain.tactic_chance = 1.0
	brain.target = setup.player
	brain.set("_think_left", 99.0)
	var toward: Vector3 = (setup.player as CharacterMovement).global_position - ai.global_position
	var before := toward.length()
	await get_tree().create_timer(0.8).timeout
	_check(brain.call("_special_moves", 20.0, toward.normalized()), "a Lightning AI uses Flicker to close a long gap")
	await get_tree().create_timer(0.3).timeout
	_check(ai.global_position.distance_to((setup.player as CharacterMovement).global_position) < before - 3.0, "and is closer for it")
	await _cleanup(setup.arena)

## It answers a melee swing it can see coming, not only projectiles.
func _test_melee_reaction() -> void:
	for chance: float in [1.0, 0.0]:
		var setup := await _arena(6, 0)
		var ai: CharacterMovement = setup.ai
		var player: CharacterMovement = setup.player
		var brain: AIFighterBrain = setup.brain
		brain.set("melee_reaction_chance", chance)
		brain.catch_chance = 0.0
		brain.guard_chance = 0.0
		brain.dodge_on_hit_chance = 0.0
		brain.ability_aggression = 0.0
		brain.min_attack_delay = 10.0
		brain.set("_attack_delay_left", 10.0)
		await get_tree().create_timer(0.3).timeout   # past the arena's own spawn placement
		player.global_position = Vector3(0, 0.05, 2)
		ai.global_position = Vector3(0, 0.05, 0)
		player.look_at(ai.global_position + Vector3.UP * 0.05, Vector3.UP)
		var dodges := [0]
		ai.dodged.connect(func(_style: StringName) -> void: dodges[0] += 1)
		await get_tree().physics_frame
		(player.get_node("BasicAttackComboController") as BasicAttackComboController).request_attack()
		await get_tree().create_timer(0.35).timeout
		_check((dodges[0] > 0) == (chance > 0.0), "a greatsword swing: %s" % ("an alert AI dodges it" if chance > 0.0 else "an AI that doesn't react stays put"))
		await _cleanup(setup.arena)

## Frozen, rooted and stunned targets are openings; a flinch isn't. A ready ultimate waits for one, but not forever.
func _test_openings() -> void:
	var setup := await _arena(2, 1)
	var player: CharacterMovement = setup.player
	var ai: CharacterMovement = setup.ai
	var brain: AIFighterBrain = setup.brain
	await get_tree().create_timer(0.3).timeout
	brain.active = false
	brain.target = player
	_check(not brain.call("_target_opening"), "a target on his feet is no opening")
	player.apply_knockback(Vector3.ZERO, 0.15)
	_check(not brain.call("_target_opening"), "nor is a flinch")
	player.apply_knockback(Vector3.ZERO, 1.0)
	_check(brain.call("_target_opening"), "a stunned target is an opening")
	await get_tree().create_timer(1.2).timeout
	StatusEffects.for_target(player).apply_root(0.5)
	_check(brain.call("_target_opening"), "a rooted target is an opening")
	await get_tree().create_timer(0.8).timeout
	StatusEffects.for_target(player).apply_wet(3.0)
	StatusEffects.for_target(player).apply_freeze(1.5)
	_check(player.is_frozen() and brain.call("_target_opening"), "a frozen target is an opening")
	await get_tree().create_timer(2.0).timeout
	var health := player.get_node("HealthComponent") as HealthComponent
	var abilities := ai.get_node("AbilityController") as AbilityController
	var cast_at := [-1.0]
	var clock := [0.0]
	abilities.ultimate_cast.connect(func(_ability: AbilityDefinition) -> void: cast_at[0] = clock[0])
	brain.set("ultimate_patience", 1.5)
	brain.punish_chance = 0.0
	ai.global_position = Vector3(0, 0.05, -2.5)   # open ground in the middle
	player.global_position = Vector3(0, 0.05, 2.5)
	abilities.set_ultimate_charge(1000.0)
	brain.active = true
	while clock[0] < 9.0 and cast_at[0] < 0.0:
		await get_tree().process_frame
		clock[0] += get_process_delta_time()   # the bot's own clock, also on a busy computer
		health.reset_to_full()
		(ai.get_node("HealthComponent") as HealthComponent).reset_to_full()
	_check(cast_at[0] >= 1.4, "a ready ultimate waits for an opening, then goes anyway (after %.1f s)" % cast_at[0])
	await _cleanup(setup.arena)

func _check(condition: bool, description: String) -> void:
	if condition:
		print("  ok: %s" % description)
		return
	_failures += 1
	push_error("AI behaviour check failed: %s" % description)
