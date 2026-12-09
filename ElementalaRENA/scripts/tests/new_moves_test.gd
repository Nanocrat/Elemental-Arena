extends Node3D
## Headless checks for Sinkhole (slow, then launch), hold-to-place casting, Inferno Vortex
## (spins the model, slings fireballs, restores on release) and the tuning changes.

const DUEL_ARENA: PackedScene = preload("res://scenes/arenas/duel_arena.tscn")

var _failures: int = 0

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	await _test_sinkhole_and_placement()
	await _test_vortex()
	await _test_tuning()
	await _test_right_click()
	await _test_ice_snipe_and_stone()
	await _test_batch_two()
	_test_pacing_rules()
	if _failures == 0:
		print("New moves tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _arena(player_element: int) -> Array:
	MatchSettings.player_element = player_element
	MatchSettings.rival_element = 0
	MatchSettings.quick_cast = false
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
	rival.set_sprint_active(false)
	player.global_position = Vector3(0.0, 0.05, 4.0)
	rival.global_position = Vector3(0.0, 0.05, -4.0)
	await get_tree().create_timer(0.3).timeout
	return [arena, player, rival]

func _test_sinkhole_and_placement() -> void:
	var parts := await _arena(2)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var input := player.get_node("PlayerInput") as PlayerInput
	input.set_process(false)
	var abilities := player.get_node("AbilityController") as AbilityController
	_check(abilities.get_ability(&"e") is SinkholeDefinition, "Earth E is now Sinkhole")
	# Hold E: a marker appears instead of casting.
	input.call("_press_ability", &"e")
	_check(get_tree().current_scene.find_children("*", "PlacementIndicator", true, false).size() + find_children("*", "PlacementIndicator", true, false).size() > 0, "holding a placed ability shows the ground marker")
	_check(abilities.get_cooldown_remaining(&"e") == 0.0, "nothing is cast while aiming")
	# Aim at the rival and let go.
	input.set("_placement_target", rival.global_position)
	input.call("_finish_placement")
	_check(abilities.get_cooldown_remaining(&"e") > 0.0, "releasing casts it")
	_check(input.get("_indicator") == null and (input.get("_placing") as StringName).is_empty(), "the marker goes away on release")
	var rival_health := HealthComponent.find_on(rival)
	await get_tree().create_timer(0.8).timeout
	_check(rival.is_slowed(), "quicksand slows a fighter standing in it")
	var lifted := false
	for frame in range(150):
		await get_tree().physics_frame
		if rival.velocity.y > 6.0 or rival.global_position.y > 1.5:
			lifted = true
			break
	_check(lifted, "the sinkhole erupts and throws them into the air")
	_check(rival_health.current_health < rival_health.maximum_health - 20.0, "and it hurts (%.0f)" % rival_health.current_health)
	(parts[0] as Node).queue_free()
	await get_tree().process_frame

func _test_vortex() -> void:
	var parts := await _arena(0)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	player.get_node("PlayerInput").set_process(false)
	var abilities := player.get_node("AbilityController") as AbilityController
	var rig := player.get_node("VisualRig") as Node3D
	var yaw := rig.rotation.y
	var aim := AimContext.new(player.global_position + Vector3.UP, Vector3.FORWARD)
	_check(abilities.begin_ability(&"r", aim), "Inferno Vortex starts")
	var spun := 0.0
	var last := rig.rotation.y
	for frame in range(40):
		await get_tree().physics_frame
		spun += absf(rig.rotation.y - last)
		last = rig.rotation.y
	_check(spun > TAU, "the model whirls while spinning (%.1f rad)" % spun)
	_check(get_tree().get_nodes_in_group(ElementalProjectile.GROUP).size() >= 3, "it slings fireballs")
	abilities.release_ability(&"r", aim)
	await get_tree().create_timer(0.3).timeout
	_check(is_equal_approx(rig.rotation.y, yaw), "the model faces forward again after letting go")
	_check(is_equal_approx(player.speed_multiplier, 1.0), "movement speed is restored")
	(parts[0] as Node).queue_free()
	await get_tree().process_frame

func _test_tuning() -> void:
	var parts := await _arena(0)
	var player := parts[1] as CharacterMovement
	player.get_node("PlayerInput").set_process(false)
	var abilities := player.get_node("AbilityController") as AbilityController
	_check(abilities.get_ability(&"fire_basic_1").heat_cost > 0.0, "Fire autos build heat")
	var before := abilities.heat
	var rival := parts[2] as CharacterMovement
	var aim := AimContext.new(player.global_position + Vector3.UP * 1.25, (rival.global_position + Vector3.UP - player.global_position - Vector3.UP * 1.25).normalized())
	abilities.begin_ability(&"fire_basic_1", aim)
	_check(abilities.heat > before, "a Fire auto adds heat (%.1f -> %.1f)" % [before, abilities.heat])
	var my_health := HealthComponent.find_on(player)
	var health_before := my_health.current_health
	abilities.add_heat(200.0)
	_check(abilities.is_overheated() and player.is_staggered(), "overheating stuns you")
	_check(is_equal_approx(health_before - my_health.current_health, 25.0), "and burns you for 25 (%.1f)" % (health_before - my_health.current_health))
	await get_tree().create_timer(1.5).timeout
	_check(player.is_staggered(), "for about 2 seconds")
	await get_tree().create_timer(1.0).timeout
	player.dodge()
	await get_tree().create_timer(0.5).timeout
	var position := player.global_position
	player.dodge()
	await get_tree().physics_frame
	_check(player.movement_mode != CharacterMovement.MovementMode.DASH, "dodge has a cooldown (%.2fs)" % player.dash_cooldown)
	_check(position.distance_to(player.global_position) < 1.0, "the second dodge didn't fire")
	(parts[0] as Node).queue_free()
	await get_tree().process_frame

func _test_right_click() -> void:
	# Every element has a right-click ability.
	for element in range(4):
		var definition := load("res://resources/elements/%s.tres" % ["fire", "water", "earth", "air"][element]) as ElementDefinition
		var found := false
		for ability in definition.abilities:
			found = found or ability.ability_id == &"rmb"
		_check(found, "%s has a right-click ability" % definition.display_name)
	# Fire: a tap is a small shot, a full charge hits much harder.
	var parts := await _arena(0)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	player.get_node("PlayerInput").set_process(false)
	var abilities := player.get_node("AbilityController") as AbilityController
	var rival_health := HealthComponent.find_on(rival)
	var aim := _aim_at(player, rival)
	_check(abilities.begin_ability(&"rmb", aim), "Blazing Orb starts charging")
	await get_tree().create_timer(0.05).timeout
	abilities.release_ability(&"rmb", aim)
	await get_tree().create_timer(0.6).timeout
	var tap_damage := rival_health.maximum_health - rival_health.current_health
	rival_health.reset_to_full()
	abilities.reset_cooldowns()
	await get_tree().create_timer(0.8).timeout
	abilities.begin_ability(&"rmb", _aim_at(player, rival))
	await get_tree().create_timer(1.3).timeout
	abilities.release_ability(&"rmb", _aim_at(player, rival))
	await get_tree().create_timer(0.7).timeout
	var full_damage := rival_health.maximum_health - rival_health.current_health
	_check(tap_damage > 0.0 and full_damage > tap_damage * 2.0, "a full charge hits far harder than a tap (%.0f vs %.0f)" % [full_damage, tap_damage])
	(parts[0] as Node).queue_free()
	await get_tree().process_frame
	# Water: Frost Field slows, then freezes anyone who stays in it.
	parts = await _arena(1)
	player = parts[1]
	rival = parts[2]
	player.get_node("PlayerInput").set_process(false)
	abilities = player.get_node("AbilityController") as AbilityController
	_check(abilities.get_ability(&"e") is SinkholeDefinition and (abilities.get_ability(&"e") as SinkholeDefinition).freeze_after_seconds > 0.0, "Water E is Frost Field")
	_check(abilities.begin_ability(&"e", _aim_at(player, rival)), "Frost Field is placed")
	await get_tree().create_timer(0.6).timeout
	_check(rival.is_slowed() and not rival.is_frozen(), "it slows first")
	await get_tree().create_timer(1.6).timeout
	_check(rival.is_frozen(), "then freezes whoever stays in it")
	(parts[0] as Node).queue_free()
	await get_tree().process_frame
	# Earth: Boulder Shield is thrown on release and shoves.
	parts = await _arena(2)
	player = parts[1]
	rival = parts[2]
	player.get_node("PlayerInput").set_process(false)
	abilities = player.get_node("AbilityController") as AbilityController
	rival_health = HealthComponent.find_on(rival)
	abilities.begin_ability(&"rmb", _aim_at(player, rival))
	await get_tree().create_timer(0.5).timeout
	abilities.release_ability(&"rmb", _aim_at(player, rival))
	var shoved := false
	for frame in range(60):
		await get_tree().physics_frame
		shoved = shoved or rival.is_shoved()
	_check(rival_health.current_health < rival_health.maximum_health - 15.0, "the thrown boulder hits hard")
	_check(shoved, "and shoves them back")
	(parts[0] as Node).queue_free()
	await get_tree().process_frame
	# Air: Vacuum drags them in and the pop launches them.
	parts = await _arena(3)
	player = parts[1]
	rival = parts[2]
	player.get_node("PlayerInput").set_process(false)
	abilities = player.get_node("AbilityController") as AbilityController
	var spot := rival.global_position + Vector3(2.5, 0.0, 0.0)
	var vacuum_aim := AimContext.new(player.global_position + Vector3.UP, (spot - player.global_position).normalized())
	vacuum_aim.target_position = spot
	vacuum_aim.has_target_position = true
	var start := rival.global_position
	_check(abilities.begin_ability(&"rmb", vacuum_aim), "Vacuum is placed")
	await get_tree().create_timer(0.9).timeout
	_check(rival.global_position.distance_to(spot) < start.distance_to(spot) - 0.8, "it drags them in")
	var launched := false
	for frame in range(90):
		await get_tree().physics_frame
		launched = launched or rival.is_launched()
	_check(launched, "the pop launches them")
	(parts[0] as Node).queue_free()
	await get_tree().process_frame

## Water's E/RMB swap, Ice Snipe's full-draw freeze, Frostbind's full lock, breakable stone,
## and Static discharge slowing basic attacks.
func _test_ice_snipe_and_stone() -> void:
	var parts := await _arena(1)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	player.get_node("PlayerInput").set_process(false)
	var abilities := player.get_node("AbilityController") as AbilityController
	var snipe := abilities.get_ability(&"rmb") as ChargeShotDefinition
	_check(snipe != null and snipe.icicle, "Water RMB is Ice Snipe")
	var rival_health := HealthComponent.find_on(rival)
	var before := rival_health.current_health
	_check(abilities.begin_ability(&"rmb", _aim_at(player, rival)), "Ice Snipe starts drawing")
	await get_tree().create_timer(snipe.charge_seconds + 0.15).timeout
	_check(float(player.get_meta(&"aim_zoom", 0.0)) > 0.0, "drawing zooms the camera in")
	abilities.release_ability(&"rmb", _aim_at(player, rival))
	_check(not player.has_meta(&"aim_zoom"), "releasing ends the zoom")
	await get_tree().create_timer(0.4).timeout
	_check(before - rival_health.current_health >= snipe.max_damage - 0.01, "a full draw hits for %d (%.1f)" % [snipe.max_damage, before - rival_health.current_health])
	_check(rival.is_frozen(), "and freezes")
	var spot := rival.global_position
	rival.dodge()
	rival.jump()
	await get_tree().create_timer(0.2).timeout
	_check(rival.movement_mode != CharacterMovement.MovementMode.DASH and rival.global_position.distance_to(spot) < 0.5, "a frozen fighter can't dodge or jump")
	var rival_abilities := rival.get_node("AbilityController") as AbilityController
	_check(not rival_abilities.begin_ability(&"q", _aim_at(rival, player)), "or cast")
	# Stone: a fighter slammed into a wall smashes it and takes damage.
	var stone := StaticBody3D.new()
	stone.add_to_group(StoneWall.BREAKABLE_GROUP)
	add_child(stone)
	before = rival_health.current_health
	StoneWall.smash(stone, rival)
	await get_tree().process_frame
	_check(not is_instance_valid(stone) and rival_health.current_health < before, "slamming into stone breaks it and hurts")
	# Static discharge slows the victim's basic attacks.
	StatusEffects.for_target(rival).add_static(player, 5, load("res://resources/elements/lightning.tres") as ElementDefinition)
	_check(rival.has_meta(&"attack_slow_until"), "a Static discharge slows basic attacks")
	(parts[0] as Node).queue_free()
	await get_tree().process_frame

## Knockdown hit cap + wake-up roll, left-click energy, heal interrupted by damage.
func _test_batch_two() -> void:
	var parts := await _arena(2)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	player.get_node("PlayerInput").set_process(false)
	var rival_health := HealthComponent.find_on(rival)
	rival.apply_knockdown(3.0)
	for frame in range(40):
		await get_tree().physics_frame
	_check(rival.is_lying_down(), "the rival is down")
	for hit in range(rival.knockdown_hit_limit):
		DamageService.apply_hit(rival, 5.0, player, Vector3.ZERO)
	var before := rival_health.current_health
	_check(not DamageService.apply_hit(rival, 5.0, player, Vector3.ZERO) and is_equal_approx(rival_health.current_health, before), "after %d hits a downed fighter can't be hit" % rival.knockdown_hit_limit)
	rival.dodge()
	_check(not rival.is_knocked_down() and rival.get_wakeup_cooldown() > 19.0, "dodging while down rolls you up (20 s cooldown)")
	await get_tree().create_timer(rival.knockdown_immunity_seconds + 0.3).timeout  # past the post-getup immunity
	rival.apply_knockdown(3.0)
	for frame in range(40):
		await get_tree().physics_frame
	_check(rival.is_lying_down(), "knocked down again")
	rival.dodge()
	_check(rival.is_knocked_down(), "but can't roll up again while it's cooling down")
	# D22: basic attacks are free for everyone, so Earth is never winded.
	var abilities := player.get_node("AbilityController") as AbilityController
	for spend in range(6):
		abilities.try_spend_auto_energy()
	_check(not abilities.uses_auto_energy() and not abilities.is_winded(), "Earth's autos cost nothing (no more Grit lock-out)")
	(parts[0] as Node).queue_free()
	await get_tree().process_frame
	# Water: Tidal Mend stops the moment you're hit.
	parts = await _arena(1)
	player = parts[1]
	rival = parts[2]
	player.get_node("PlayerInput").set_process(false)
	abilities = player.get_node("AbilityController") as AbilityController
	var my_health := HealthComponent.find_on(player)
	my_health.apply_damage(80.0)
	_check(abilities.begin_ability(&"c", AimContext.new(player.global_position, Vector3.FORWARD)), "Tidal Mend starts")
	await get_tree().create_timer(0.6).timeout
	DamageService.apply_damage(player, 1.0, rival)
	var after_hit := my_health.current_health
	await get_tree().create_timer(1.0).timeout
	_check(is_equal_approx(my_health.current_health, after_hit), "and stops when you take damage")
	(parts[0] as Node).queue_free()
	await get_tree().process_frame

func _aim_at(player: Node3D, target: Node3D) -> AimContext:
	var origin := player.global_position + Vector3.UP * 1.2
	var aim := AimContext.new(origin, (target.global_position + Vector3.UP - origin).normalized())
	aim.target_position = target.global_position + Vector3.UP
	aim.has_target_position = true
	return aim

## Phase 3 pacing rules from the Roster Design Philosophy (D22).
func _test_pacing_rules() -> void:
	for index in range(MatchSettings.ELEMENT_IDS.size()):
		var element := load("res://resources/elements/%s.tres" % MatchSettings.ELEMENT_IDS[index]) as ElementDefinition
		_check(element.auto_energy_cost <= 0.0, "%s: basic attacks cost no energy" % element.display_name)
		var combo := MatchSettings.element_combo(index)
		var total := 0.0
		for attack in combo.attacks:
			total += _attack_damage(attack)
		_check(total > 0.0 and total <= 28.0 + 0.01, "%s: a full 3-hit combo deals at most 10%% of 280 HP (%.1f)" % [element.display_name, total])
		_check(combo.duration_for(2) >= 0.7, "%s: the finisher has a real recovery (%.2f s)" % [element.display_name, combo.duration_for(2)])
	var lightning := load("res://resources/elements/lightning.tres") as ElementDefinition
	_check(lightning.dodge_charges == 1, "Lightning has one dodge charge")
	var fighter := (load("res://scenes/actors/player/player.tscn") as PackedScene).instantiate()
	_check(is_equal_approx((fighter.get_node("HealthComponent") as HealthComponent).maximum_health, 280.0), "fighters have 280 HP")
	fighter.free()
	_check(is_equal_approx(AbilityController.ULTIMATE_PER_SECOND, 0.5) and is_equal_approx(AbilityController.ULTIMATE_PER_DAMAGE_DEALT, 0.2), "ultimate charge is slowed to about one per round")
	for path in ["fire_sunfall", "water_tidal_wave", "earth_fault_line", "shadow_nightfall"]:
		var ult := load("res://resources/abilities/%s.tres" % path) as UltimateDefinition
		_check(ult.ult_damage >= 70.0 and ult.ult_damage <= 98.0, "%s hits in the 25-35%% band (%.0f)" % [ult.display_name, ult.ult_damage])

## A basic attack's damage, whichever kind of attack it is.
func _attack_damage(attack: AbilityDefinition) -> float:
	for property in ["melee_damage", "projectile_damage", "eruption_damage"]:
		if property in attack and float(attack.get(property)) > 0.0:
			return float(attack.get(property))
	return 0.0

func _check(condition: bool, label: String) -> void:
	if condition:
		print("ok   ", label)
	else:
		_failures += 1
		print("FAIL ", label)
