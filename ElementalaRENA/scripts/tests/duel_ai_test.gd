extends Node3D
## Headless checks for health/teams, the special ability key, the AI opponent and match end.

const DUEL_ARENA: PackedScene = preload("res://scenes/arenas/duel_arena.tscn")

var _failures: int = 0

func _ready() -> void:
	_run_tests.call_deferred()

func _run_tests() -> void:
	_test_health_and_teams()

	var arena := DUEL_ARENA.instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var player := arena.get_node("Player") as CharacterMovement
	var ai := arena.get_node("AIFighter") as CharacterMovement
	var match_node := arena.get_node("ArenaMatch") as ArenaMatch
	var player_health := player.get_node("HealthComponent") as HealthComponent
	var ai_health := ai.get_node("HealthComponent") as HealthComponent
	var brain := ai.get_node("AIFighterBrain") as AIFighterBrain
	_check(is_equal_approx(player_health.current_health, 280.0) and is_equal_approx(player_health.maximum_health, 280.0), "player starts at full 280 HP")
	_check(brain.get_element() != null, "AI picked an element (%s)" % (brain.get_element().display_name if brain.get_element() else "none"))

	# Special ability on Q: fires once, then is on cooldown.
	var player_input := player.get_node("PlayerInput") as PlayerInput
	_check(player_input.use_special_ability(), "player special ability fires")
	_check(not player_input.use_special_ability(), "player special ability respects cooldown")

	# Let the AI fight a stationary player for a while.
	var start_distance := player.global_position.distance_to(ai.global_position)
	Engine.time_scale = 4.0
	var elapsed := 0.0
	while elapsed < 12.0 and player_health.current_health >= player_health.maximum_health:
		await get_tree().physics_frame
		elapsed += get_physics_process_delta_time()
	var mid_distance := player.global_position.distance_to(ai.global_position)
	print("AI element %s: start distance %.1f, now %.1f, player HP %.0f after %.1fs" % [brain.get_element().display_name, start_distance, mid_distance, player_health.current_health, elapsed])
	_check(player_health.current_health < player_health.maximum_health, "AI damages the player")
	_check(ai_health.current_health == ai_health.maximum_health, "AI does not damage itself")

	# Kill the AI and confirm the match ends and the AI stops.
	DamageService.apply_damage(ai, 9999.0, player)
	await get_tree().physics_frame
	_check(match_node.match_over, "match ends when the AI is defeated")
	_check(not brain.active and ai.is_input_locked(), "defeated AI stops acting")
	var anim := ai.get_node("VisualRig") as PlayerAnimationController
	_check(anim.is_dead(), "defeated AI plays its death animation")
	Engine.time_scale = 1.0

	if _failures == 0:
		print("Duel AI tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _test_health_and_teams() -> void:
	var a := _make_fighter(1, 250.0)
	var b := _make_fighter(1, 100.0)
	var c := _make_fighter(2, 100.0)
	var neutral := _make_fighter(0, 100.0)
	var a_health := a.get_node("HealthComponent") as HealthComponent
	_check(is_equal_approx(a_health.current_health, 250.0), "HealthComponent starts at its exported maximum (250)")
	_check(not DamageService.apply_damage(b, 10.0, a), "same team cannot damage each other")
	_check(DamageService.apply_damage(c, 10.0, a), "different teams can damage each other")
	_check(DamageService.apply_damage(neutral, 10.0, a), "team 0 targets are always damageable")
	_check(not DamageService.apply_damage(a, 10.0, a), "fighters cannot damage themselves")
	for node in [a, b, c, neutral]:
		node.queue_free()

func _make_fighter(team: int, max_health: float) -> Node3D:
	var body := Node3D.new()
	var health := HealthComponent.new()
	health.name = "HealthComponent"
	health.team_id = team
	health.maximum_health = max_health
	body.add_child(health)
	add_child(body)
	return body

func _check(condition: bool, description: String) -> void:
	if condition:
		print("  ok: %s" % description)
		return
	_failures += 1
	push_error("Duel AI check failed: %s" % description)
