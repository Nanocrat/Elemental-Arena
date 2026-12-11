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
	_check(escaped_alert and not escaped_blind, "an alert AI leaves a Geyser's warning circle in time")
	await _test_hazard_avoidance()
	await _test_punish()
	await _test_wall_under_fighter()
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

## Fire bolt at a standing AI. Returns true if it was dodged.
func _projectile_trial(reaction: float) -> bool:
	var setup := await _arena(0, 3)
	var player: CharacterMovement = setup.player
	var ai: CharacterMovement = setup.ai
	var brain: AIFighterBrain = setup.brain
	player.global_position = Vector3(0, 0.05, 6)
	ai.global_position = Vector3(0, 0.05, -10)
	await get_tree().create_timer(0.3).timeout
	brain.threat_reaction_chance = reaction
	brain.dodge_on_hit_chance = 0.0
	brain.min_attack_delay = 10.0
	brain.max_attack_delay = 10.0
	brain.set("_attack_delay_left", 10.0)
	brain.ability_aggression = 0.0
	if reaction <= 0.0:   # the control AI stands still (its approach strafe alone can drift it out of the bolt's line)
		brain.active = false
	ai.set_move_direction(Vector3.ZERO)
	var health := ai.get_node("HealthComponent") as HealthComponent
	(player.get_node("AbilityController") as AbilityController).begin_ability(&"fire_basic_3", _aim(player, ai.global_position + Vector3.UP))
	await get_tree().create_timer(1.2).timeout
	var dodged := is_equal_approx(health.current_health, health.maximum_health)
	print("  Bolt trial (reaction %.0f%%): %s" % [reaction * 100.0, "dodged" if dodged else "hit"])
	await _cleanup(setup.arena)
	return dodged

## Geyser on the AI's feet. Returns true if it got out.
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
	print("  Geyser trial (reaction %.0f%%): %s" % [reaction * 100.0, "escaped" if escaped else "caught"])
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

func _check(condition: bool, description: String) -> void:
	if condition:
		print("  ok: %s" % description)
		return
	_failures += 1
	push_error("AI behaviour check failed: %s" % description)
