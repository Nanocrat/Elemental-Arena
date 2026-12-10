extends Node3D
## Headless checks for the per-fighter reworks from the Roster Design Philosophy (D22): Water's
## Wet / Freeze / Shatter, Earth's Fortitude armour and slots, Air's juggle and Typhoon,
## Lightning's Charge, Fire's hot trail and the shared signature gauge.

const DUEL_ARENA: PackedScene = preload("res://scenes/arenas/duel_arena.tscn")
const FIRE: int = 0
const WATER: int = 1
const EARTH: int = 2
const AIR: int = 3
const LIGHTNING: int = 4

var _failures: int = 0

func _ready() -> void:
	await _run()
	if _failures == 0:
		print("Roster tests passed.")
	get_tree().quit(1 if _failures > 0 else 0)

func _run() -> void:
	await _test_water()
	await _test_earth()
	await _test_air()
	await _test_lightning_and_fire()
	_test_budgets()
	await _test_fresh_dodge()

## Arena with the player as `element` and a still rival of `rival_element`.
func _arena(element: int, rival_element: int = FIRE) -> Array:
	MatchSettings.player_element = element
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
	rival.global_position = Vector3(0.0, 0.05, -1.0)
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

func _test_water() -> void:
	var parts := await _arena(WATER)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := player.get_node("AbilityController") as AbilityController
	var status := StatusEffects.for_target(rival)
	var health := HealthComponent.find_on(rival)
	var kit := abilities.get_element()
	_check(abilities.get_ability(&"e").display_name == "Tidal Surf" and abilities.get_ability(&"f").display_name == "Frostbind", "Water: E Tidal Surf (movement), F Frostbind")
	# Every Water hit soaks.
	DamageService.apply_hit(rival, 5.0, player, Vector3.FORWARD, 0.0, 0.0, 0.0)
	_check(status.is_wet(), "a Water hit leaves the enemy Wet")
	await get_tree().create_timer(kit.wet_seconds + 0.2).timeout
	_check(not status.is_wet(), "Wet dries off after %.0f s" % kit.wet_seconds)
	# Ice on a dry enemy only chills.
	DamageService.resolve_hit(rival, 5.0, player, Vector3.FORWARD, 0.0, 0.0, 0.0, Color.WHITE, 1.0, 0.0, 1.4)
	_check(not rival.is_frozen() and rival.is_slowed(), "ice on a dry enemy chills (slows) instead of freezing")
	_check(status.is_wet(), "(and that hit soaks them)")
	# Ice on a Wet enemy freezes and dries them.
	DamageService.resolve_hit(rival, 5.0, player, Vector3.FORWARD, 0.0, 0.0, 0.0, Color.WHITE, 1.0, 0.0, 1.4)
	_check(rival.is_frozen(), "ice on a Wet enemy freezes them")
	# Shatter: bonus, launch, Ice refilled.
	player.set("_rail_energy", 0.0)
	var before := health.current_health
	DamageService.apply_hit(rival, 8.0, player, Vector3.FORWARD, 2.0, 0.0, 0.2)
	_check(before - health.current_health >= 8.0 + kit.shatter_bonus - 0.5, "her next hit Shatters for +%.0f" % kit.shatter_bonus)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(rival.is_launched() or not rival.is_on_floor(), "and launches them")
	_check(player.get_rail_fraction() > 0.99, "Shattering refills her Ice")
	# The real moves: Frostbind on a soaked enemy freezes.
	await get_tree().create_timer(1.6).timeout
	health.reset_to_full()
	status.apply_wet(4.0)
	_check(abilities.begin_ability(&"f", _aim_at(player, rival)), "Frostbind fires")
	var waited := 0.0
	while waited < 1.5 and not rival.is_frozen():
		await get_tree().physics_frame
		waited += get_physics_process_delta_time()
	_check(rival.is_frozen(), "Frostbind freezes the soaked enemy")
	await _close(parts)

func _test_earth() -> void:
	var parts := await _arena(EARTH)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := player.get_node("AbilityController") as AbilityController
	_check(abilities.get_ability(&"e").display_name == "Pillar Leap" and abilities.get_ability(&"f").display_name == "Sinkhole", "Earth: E Pillar Leap (movement), F Sinkhole")
	_check(abilities.get_gauge_name() == "Fortitude" and is_zero_approx(abilities.gauge), "Earth's gauge is Fortitude, empty at the start")
	var my_health := HealthComponent.find_on(player)
	DamageService.apply_damage(player, 30.0, rival)
	_check(abilities.gauge > 30.0, "taking hits fills Fortitude (%.0f)" % abilities.gauge)
	abilities.gauge = 60.0
	my_health.reset_to_full()
	_check(abilities.begin_ability(&"r", _aim_at(player, rival)), "Seismic Slam with 60 Fortitude")
	_check(abilities.is_armored() and is_equal_approx(abilities.gauge, 60.0 - AbilityController.ARMOR_COST), "a heavy move spends 50 Fortitude for super-armour")
	var spot := player.global_position
	var before := my_health.current_health
	DamageService.apply_hit(player, 20.0, rival, Vector3.BACK, 14.0, 6.0, 0.5)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(not player.is_staggered() and player.global_position.distance_to(spot) < 0.6, "armoured, a heavy hit can't stagger or move him")
	_check(before - my_health.current_health < 20.0 * 0.85 * 0.9, "and hurts a little less (%.1f)" % (before - my_health.current_health))
	await get_tree().create_timer(1.4).timeout
	_check(not abilities.is_armored(), "the armour lasts about a second")
	abilities.reset_cooldowns()
	abilities.gauge = 10.0
	abilities.begin_ability(&"r", _aim_at(player, rival))
	_check(not abilities.is_armored(), "without enough Fortitude there is no armour")
	var finisher := MatchSettings.element_combo(EARTH).attacks[2]
	_check(finisher.gauge_armor and finisher.knockback_force > player.wall_splat_speed, "Boulder Hurl is armoured and hits hard enough to wall-splat")
	await _close(parts)

func _test_air() -> void:
	var parts := await _arena(AIR)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := player.get_node("AbilityController") as AbilityController
	var health := HealthComponent.find_on(rival)
	var kit := abilities.get_element()
	# Grounded hit: no bonus.
	var before := health.current_health
	DamageService.apply_hit(rival, 10.0, player, Vector3.FORWARD, 0.0, 0.0, 0.0)
	var grounded_damage := before - health.current_health
	# Launch the rival, wait a second in the air, hit again.
	rival.apply_knockback(Vector3.UP * 14.0, 0.4)
	await get_tree().create_timer(1.0).timeout
	_check(rival.is_launched(), "the rival is airborne (launched)")
	before = health.current_health
	DamageService.apply_hit(rival, 10.0, player, Vector3.FORWARD, 0.0, 0.0, 0.0)
	var air_damage := before - health.current_health
	_check(air_damage > grounded_damage * 1.15, "Air hits harder the longer they're up (%.1f vs %.1f)" % [air_damage, grounded_damage])
	await get_tree().physics_frame
	_check(rival.velocity.y > 1.0, "and lifts them to keep the juggle going")
	await _close(parts)
	# Typhoon: every hit Air lands on the caught enemy grows the final slam.
	parts = await _arena(AIR)
	player = parts[1] as CharacterMovement
	rival = parts[2] as CharacterMovement
	abilities = player.get_node("AbilityController") as AbilityController
	health = HealthComponent.find_on(rival)
	rival.global_position = player.global_position + Vector3(0.0, 0.0, -6.0)
	await get_tree().physics_frame
	_check(abilities.get_ability(&"x").display_name == "Typhoon", "Air's ultimate is Typhoon")
	abilities.set_ultimate_charge(AbilityController.ULTIMATE_MAX)
	_check(abilities.begin_ability(&"x", _aim_at(player, rival)), "Typhoon cast")
	await get_tree().create_timer(1.0).timeout
	var storm: Node = null
	for node in get_tree().current_scene.find_children("*", "", true, false):
		if node is Cyclone:
			storm = node
	_check(storm != null, "the typhoon is up")
	for punch in range(4):
		DamageService.apply_hit(rival, 2.0, player, Vector3.FORWARD, 0.0, 0.0, 0.0)
	_check(storm != null and (storm as Cyclone).hits_on(rival) == 4, "it counts Air's hits on the trapped enemy (%d)" % ((storm as Cyclone).hits_on(rival) if storm else -1))
	await _close(parts)

func _test_lightning_and_fire() -> void:
	var parts := await _arena(LIGHTNING)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := player.get_node("AbilityController") as AbilityController
	_check(abilities.get_gauge_name() == "Charge", "Lightning's gauge is Charge")
	player.set_sprint_active(true)
	player.set_move_direction(Vector3.BACK)   # open ground behind him
	await get_tree().create_timer(1.5).timeout
	player.set_move_direction(Vector3.ZERO)
	player.set_sprint_active(false)
	_check(abilities.gauge > 20.0, "running fills Charge (%.0f)" % abilities.gauge)
	await get_tree().create_timer(0.4).timeout
	player.global_position = Vector3(0.0, 0.05, 4.0)
	rival.global_position = Vector3(0.0, 0.05, -2.0)
	await get_tree().physics_frame
	var health := HealthComponent.find_on(rival)
	# Same quick tap twice: empty Charge, then full Charge.
	abilities.gauge = 0.0
	abilities.begin_ability(&"rmb", _aim_at(player, rival))
	abilities.release_ability(&"rmb", _aim_at(player, rival))
	await get_tree().create_timer(0.2).timeout
	var plain := health.maximum_health - health.current_health
	health.reset_to_full()
	abilities.reset_cooldowns()
	abilities.gauge = AbilityController.GAUGE_MAX
	abilities.begin_ability(&"rmb", _aim_at(player, rival))
	abilities.release_ability(&"rmb", _aim_at(player, rival))
	await get_tree().create_timer(0.2).timeout
	var charged := health.maximum_health - health.current_health
	_check(plain > 0.0 and charged > plain * 1.8, "Rail Shot spends full Charge for about double damage (%.1f vs %.1f)" % [charged, plain])
	_check(is_zero_approx(abilities.gauge), "and empties the gauge")
	_check(player.dodge_charges_max == 1, "Lightning has a single dodge")
	await _close(parts)
	# Fire: Flame Dash cast hot leaves a harder-burning trail.
	parts = await _arena(FIRE)
	player = parts[1] as CharacterMovement
	abilities = player.get_node("AbilityController") as AbilityController
	var dash := abilities.get_ability(&"e") as DashStrikeDefinition
	_check(dash != null and dash.hot_hazard_tick_damage > dash.hazard_tick_damage, "Fire's Flame Dash has a hot route")
	abilities.add_heat(abilities.get_element().heat_max * 0.65)   # hot, but the dash's Heat won't overheat him
	var before := get_tree().get_nodes_in_group(&"hazards").size()
	_check(abilities.begin_ability(&"e", AimContext.new(player.global_position, Vector3.FORWARD)), "Flame Dash cast hot")
	await get_tree().create_timer(0.5).timeout
	var hot_ticks: Array = []
	for node in get_tree().current_scene.find_children("*", "", true, false):
		if node is ElementalHazard:
			hot_ticks.append(node.get("_tick_damage"))
	_check(not hot_ticks.is_empty() and hot_ticks.all(func(t: Variant) -> bool: return t == null or float(t) >= dash.hot_hazard_tick_damage - 0.01), "the hot trail burns at %.0f a tick" % dash.hot_hazard_tick_damage)
	# Heat Vent (F): dumps all Heat as a ring of flame, stronger the hotter he was, and cools him.
	_check(abilities.get_ability(&"f") != null and abilities.get_ability(&"f").display_name == "Heat Vent", "Fire F is Heat Vent")
	await _close(parts)
	parts = await _arena(FIRE)
	player = parts[1] as CharacterMovement
	abilities = player.get_node("AbilityController") as AbilityController
	var foe := parts[2] as CharacterMovement
	foe.global_position = player.global_position + Vector3(1.5, 0.0, 0.0)
	var rival_health := HealthComponent.find_on(foe)
	for frame in range(3):
		await get_tree().physics_frame   # let physics register the teleport before the area query
	rival_health.reset_to_full()
	abilities.heat = 0.0
	var rejected: Array = []
	abilities.ability_rejected.connect(func(_d: AbilityDefinition, why: StringName) -> void: rejected.append(why))
	var cast := abilities.begin_ability(&"f", AimContext.new(player.global_position, Vector3.FORWARD))
	_check(cast and rejected.is_empty(), "Heat Vent casts cold")
	var cold := rival_health.maximum_health - rival_health.current_health
	await get_tree().create_timer(1.0).timeout
	foe.global_position = player.global_position + Vector3(1.5, 0.0, 0.0)
	await get_tree().physics_frame
	rival_health.reset_to_full()
	abilities.reset_cooldowns()
	abilities.add_heat(abilities.get_element().heat_max * 0.9)
	abilities.begin_ability(&"f", AimContext.new(player.global_position, Vector3.FORWARD))
	var hot := rival_health.maximum_health - rival_health.current_health
	_check(cold > 0.0 and hot > cold * 2.0, "venting hot hits far harder than venting cold (%.1f vs %.1f)" % [hot, cold])
	_check(is_zero_approx(abilities.heat), "and leaves him cool")
	abilities.reset_cooldowns()
	abilities.add_heat(abilities.get_element().heat_max)
	_check(abilities.is_overheated(), "overheated")
	await get_tree().create_timer(abilities.get_element().overheat_stun_seconds + 0.2).timeout
	_check(abilities.begin_ability(&"f", AimContext.new(player.global_position, Vector3.FORWARD)) and not abilities.is_overheated(), "Heat Vent works while overheated and ends it")
	await _close(parts)

## The approved budgets: five stats summing to 30 for every fighter.
func _test_budgets() -> void:
	for index in range(MatchSettings.ELEMENT_IDS.size()):
		var element := load("res://resources/elements/%s.tres" % MatchSettings.ELEMENT_IDS[index]) as ElementDefinition
		var total := element.stat_offense + element.stat_defense + element.stat_range + element.stat_mobility + element.stat_control
		_check(total == 30, "%s's five stats sum to 30 (%d)" % [element.display_name, total])

## Regression: a fighter with a long dodge cooldown (Shadow, 5 s) can dodge at the start.
func _test_fresh_dodge() -> void:
	var parts := await _arena(5)
	var player := parts[1] as CharacterMovement
	_check(is_zero_approx(player.get_dodge_cooldown_remaining()), "a fresh Shadow's dodge is ready (%.1f s left)" % player.get_dodge_cooldown_remaining())
	var dodged := [false]
	player.dodged.connect(func(_style: StringName) -> void: dodged[0] = true)
	player.dodge()
	_check(dodged[0], "and he can dodge straight away")
	await _close(parts)

func _check(condition: bool, label: String) -> void:
	if condition:
		print("ok: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
		print("FAIL: ", label)
