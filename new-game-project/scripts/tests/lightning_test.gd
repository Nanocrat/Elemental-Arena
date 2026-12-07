extends Node3D
## Headless checks for the Lightning element: kit, Static discharge, chaining autos, Rail Shot,
## Chain Lightning, Blink, Thunderclap, Storm Step, Overcharge and the Thunderstorm ultimate.

const DUEL_ARENA: PackedScene = preload("res://scenes/arenas/duel_arena.tscn")
const LIGHTNING: int = 4

var _failures: int = 0

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	_test_kit()
	await _test_static()
	await _test_autos_and_rail()
	await _test_chain_and_blink()
	await _test_clap_step_overcharge()
	await _test_thunderstorm()
	if _failures == 0:
		print("Lightning tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _arena(rival_element: int = 0) -> Array:
	MatchSettings.player_element = LIGHTNING
	MatchSettings.rival_element = rival_element
	MatchSettings.quick_cast = true
	MatchSettings.start_new_match()
	var arena := DUEL_ARENA.instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var player := arena.get_node("Player") as CharacterMovement
	var rival := arena.get_node("AIFighter") as CharacterMovement
	(rival.get_node("AIFighterBrain") as AIFighterBrain).active = false
	rival.get_node("AIFighterBrain").set_physics_process(false)
	rival.set_move_direction(Vector3.ZERO)
	player.get_node("PlayerInput").set_process(false)
	player.global_position = Vector3(0.0, 0.05, 4.0)
	rival.global_position = Vector3(0.0, 0.05, -4.0)
	await get_tree().create_timer(0.3).timeout
	return [arena, player, rival]

func _aim_at(player: Node3D, target: Node3D) -> AimContext:
	var origin := player.global_position + Vector3.UP * 1.3
	var aim := AimContext.new(origin, (target.global_position + Vector3.UP - origin).normalized())
	aim.target_position = target.global_position + Vector3.UP
	aim.has_target_position = true
	return aim

func _close(parts: Array) -> void:
	(parts[0] as Node).queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

func _test_kit() -> void:
	_check(MatchSettings.ELEMENT_IDS[LIGHTNING] == &"lightning", "Lightning is the fifth element")
	var element := load("res://resources/elements/lightning.tres") as ElementDefinition
	var ids: Array[StringName] = []
	for ability in element.abilities:
		ids.append(ability.ability_id)
	for id in [&"rmb", &"q", &"e", &"r", &"f", &"c", &"x"]:
		_check(id in ids, "Lightning has a %s ability" % id)
	_check(element.static_per_hit == 1 and element.damage_taken > 1.0, "Static passive, and Lightning is fragile")
	_check(MatchSettings.element_combo(LIGHTNING) != null and MatchSettings.element_loadout(LIGHTNING) != null, "Lightning's combo and loadout load")

func _test_static() -> void:
	var parts := await _arena()
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var health := HealthComponent.find_on(rival)
	for hit in range(4):
		DamageService.apply_hit(rival, 1.0, player, Vector3.FORWARD)
	var status := rival.get_node("StatusEffects") as StatusEffects
	_check(status.static_stacks == 4, "each hit adds a Static stack (%d)" % status.static_stacks)
	var before := health.current_health
	DamageService.apply_hit(rival, 1.0, player, Vector3.FORWARD)
	_check(status.static_stacks == 0, "the fifth stack discharges")
	_check(before - health.current_health > 10.0, "the discharge deals bonus damage (%.0f)" % (before - health.current_health))
	_check(rival.is_staggered(), "and stuns")
	await _close(parts)

func _test_autos_and_rail() -> void:
	var parts := await _arena()
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var combo := player.get_node("BasicAttackComboController") as BasicAttackComboController
	_check(combo.combo_definition.element_id == &"lightning", "Lightning autos are equipped")
	var abilities := player.get_node("AbilityController") as AbilityController
	var health := HealthComponent.find_on(rival)
	_check(abilities.begin_ability(&"lightning_basic_1", _aim_at(player, rival)), "a spark auto fires")
	await get_tree().create_timer(0.4).timeout
	_check(health.current_health < health.maximum_health, "the spark hits")
	health.reset_to_full()
	(rival.get_node("StatusEffects") as StatusEffects).static_stacks = 0
	# Rail Shot: a tap vs a full charge.
	_check(abilities.begin_ability(&"rmb", _aim_at(player, rival)), "Rail Shot starts charging")
	await get_tree().create_timer(0.05).timeout
	abilities.release_ability(&"rmb", _aim_at(player, rival))
	await get_tree().physics_frame
	var tap := health.maximum_health - health.current_health
	health.reset_to_full()
	(rival.get_node("StatusEffects") as StatusEffects).static_stacks = 0
	abilities.reset_cooldowns()
	await get_tree().create_timer(0.6).timeout
	abilities.begin_ability(&"rmb", _aim_at(player, rival))
	await get_tree().create_timer(1.0).timeout
	abilities.release_ability(&"rmb", _aim_at(player, rival))
	await get_tree().physics_frame
	var full := health.maximum_health - health.current_health
	_check(tap > 0.0 and full > tap * 1.8, "a charged Rail Shot hits much harder (%.0f vs %.0f)" % [full, tap])
	await _close(parts)

func _test_chain_and_blink() -> void:
	var parts := await _arena()
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := player.get_node("AbilityController") as AbilityController
	var health := HealthComponent.find_on(rival)
	# Chain Lightning lands instantly even when aimed a little off.
	var aim := _aim_at(player, rival)
	aim.direction = (aim.direction + Vector3(0.12, 0, 0)).normalized()
	aim.has_target_position = false
	_check(abilities.begin_ability(&"q", aim), "Chain Lightning fires")
	await get_tree().physics_frame
	_check(health.current_health < health.maximum_health - 12.0, "it strikes the enemy near the aim instantly")
	# Blink: a few metres in the move direction, and the afterimage zaps.
	rival.global_position = Vector3(-3.0, 0.05, -4.0)
	await get_tree().physics_frame
	var start := player.global_position
	player.set_move_direction(Vector3.FORWARD)
	_check(abilities.begin_ability(&"e", AimContext.new(start, Vector3.FORWARD)), "Blink")
	await get_tree().physics_frame
	player.set_move_direction(Vector3.ZERO)
	var moved := Vector2(player.global_position.x - start.x, player.global_position.z - start.z)
	_check(moved.length() > 6.0 and moved.y < -5.0, "Blink teleports about 8 m where you're moving (%.1f)" % moved.length())
	rival.global_position = start
	health.reset_to_full()
	await get_tree().create_timer(0.5).timeout
	_check(health.current_health < health.maximum_health, "the afterimage zaps someone standing in it")
	await _close(parts)

func _test_clap_step_overcharge() -> void:
	var parts := await _arena()
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := player.get_node("AbilityController") as AbilityController
	var health := HealthComponent.find_on(rival)
	rival.global_position = player.global_position + Vector3(0, 0, -2.5)
	await get_tree().physics_frame
	_check(abilities.begin_ability(&"r", _aim_at(player, rival)), "Thunderclap")
	await get_tree().create_timer(0.35).timeout
	_check(health.current_health < health.maximum_health and rival.is_staggered(), "Thunderclap hits and stuns")
	await get_tree().create_timer(1.0).timeout
	# Storm Step: rise, hang, dive onto the aimed spot.
	rival.global_position = Vector3(0.0, 0.05, -6.0)
	health.reset_to_full()
	await get_tree().physics_frame
	var aim := _aim_at(player, rival)
	aim.target_position = rival.global_position
	_check(abilities.begin_ability(&"f", aim), "Storm Step")
	var peak := 0.0
	for frame in range(150):
		await get_tree().physics_frame
		peak = maxf(peak, player.global_position.y)
	_check(peak > 3.0, "it rises high (%.1f m)" % peak)
	_check(player.global_position.distance_to(rival.global_position) < 3.5, "and dives onto the aimed spot")
	_check(health.current_health < health.maximum_health, "the dive kick lands")
	# Overcharge buffs and then wears off.
	_check(abilities.begin_ability(&"c", AimContext.new(player.global_position, Vector3.FORWARD)), "Overcharge")
	await get_tree().physics_frame
	_check(player.buff_speed_multiplier > 1.0 and abilities.cooldown_rate_bonus > 1.0 and player.has_meta(&"damage_taken_bonus"), "Overcharge speeds you up (and you take more damage)")
	await get_tree().create_timer(4.3).timeout
	_check(is_equal_approx(player.buff_speed_multiplier, 1.0) and is_equal_approx(abilities.cooldown_rate_bonus, 1.0) and not player.has_meta(&"damage_taken_bonus"), "and wears off")
	await _close(parts)

func _test_thunderstorm() -> void:
	var parts := await _arena()
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := player.get_node("AbilityController") as AbilityController
	var health := HealthComponent.find_on(rival)
	abilities.set_ultimate_charge(AbilityController.ULTIMATE_MAX)
	_check(abilities.begin_ability(&"x", _aim_at(player, rival)), "Thunderstorm")
	await get_tree().create_timer(2.5).timeout
	var standing_still := health.maximum_health - health.current_health
	_check(standing_still > 20.0, "strikes hammer a target that stands still (%.0f)" % standing_still)
	await _close(parts)

func _check(condition: bool, label: String) -> void:
	if condition:
		print("ok   ", label)
	else:
		_failures += 1
		print("FAIL ", label)
