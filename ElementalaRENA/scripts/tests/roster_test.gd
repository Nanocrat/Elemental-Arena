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
	await _test_kindle()
	_test_budgets()
	await _test_fresh_dodge()
	_test_double_jumps()
	await _test_stone_command()
	await _test_updraft_blast()
	await _test_ai_special_moves()
	await _test_basic_attacks_dont_stun()
	await _test_directional_flips()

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
	_check(before - my_health.current_health < 20.0 * 0.95 * 0.95, "and hurts a little less (%.1f)" % (before - my_health.current_health))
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
	await get_tree().create_timer(2.0).timeout   # 0.8 s cast + 0.8 s forming (D44)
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
	player.aim_forward = Vector3.BACK
	player.set_move_direction(Vector3.BACK)   # open ground behind him
	await get_tree().create_timer(1.5).timeout
	player.set_move_direction(Vector3.ZERO)
	player.set_sprint_active(false)
	_check(abilities.gauge > 8.0, "running fills Charge (8/s since D44) (%.0f)" % abilities.gauge)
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
	var blast_wait := abilities.get_ability(&"f").impact_delay() + 0.1  # the blast lands with the release pose
	await get_tree().create_timer(blast_wait).timeout
	var cold := rival_health.maximum_health - rival_health.current_health
	await get_tree().create_timer(1.0).timeout
	foe.global_position = player.global_position + Vector3(1.5, 0.0, 0.0)
	await get_tree().physics_frame
	rival_health.reset_to_full()
	abilities.reset_cooldowns()
	abilities.add_heat(abilities.get_element().heat_max * 0.9)
	abilities.begin_ability(&"f", AimContext.new(player.global_position, Vector3.FORWARD))
	await get_tree().create_timer(blast_wait).timeout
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
## Fire's Kindle (C, playtest 2026-12-19): warm up, then no heat and +25% damage for 6 s.
func _test_kindle() -> void:
	var parts := await _arena(FIRE, EARTH)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := player.get_node("AbilityController") as AbilityController
	var kindle := abilities.get_ability(&"c") as KindleDefinition
	_check(kindle != null and kindle.display_name == "Kindle", "Fire C is Kindle (Meteor is gone)")
	if kindle == null:
		await _close(parts)
		return
	var health := HealthComponent.find_on(rival)
	var before := health.current_health
	DamageService.apply_hit(rival, 10.0, player, Vector3.FORWARD)
	var plain := before - health.current_health
	_check(abilities.begin_ability(&"c", AimContext.new(player.global_position, Vector3.FORWARD)), "Kindle casts")
	await get_tree().create_timer(kindle.warmup_seconds * 0.5).timeout
	_check(not abilities.heat_free, "nothing yet while he heats up")
	await get_tree().create_timer(kindle.warmup_seconds * 0.5 + 0.2).timeout
	abilities.heat = 0.0
	abilities.add_heat(40.0)
	_check(abilities.heat_free and is_zero_approx(abilities.heat), "after the warm-up nothing adds heat")
	before = health.current_health
	DamageService.apply_hit(rival, 10.0, player, Vector3.FORWARD)
	var boosted := before - health.current_health
	_check(is_equal_approx(boosted, plain * kindle.damage_bonus), "and he hits 25%% harder (%.1f vs %.1f)" % [boosted, plain])
	await get_tree().create_timer(kindle.buff_seconds).timeout
	_check(not abilities.heat_free and not player.has_meta(&"damage_dealt_bonus"), "the buff ends after 6 s")
	await _close(parts)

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

## Movement refinement (2026-12-10): every fighter double jumps with its own clip, jumps are higher.
func _test_double_jumps() -> void:
	var clips := {}
	for index in range(6):
		var element := load("res://resources/elements/%s.tres" % ["fire", "water", "earth", "air", "lightning", "shadow"][index]) as ElementDefinition
		_check(element.air_jumps >= 1, "%s has a double jump" % element.display_name)
		if element.element_id != &"fire":
			clips[PlayerAnimationController.DOUBLE_JUMP_CLIPS.get(element.element_id, &"")] = true
	_check(clips.size() == 5 and not clips.has(&""), "each non-Fire fighter has its own double-jump clip (%d)" % clips.size())
	var mixamo_scene := (load(PlayerAnimationController.MIXAMO_SOURCE) as PackedScene).instantiate()
	var mixamo_player := mixamo_scene.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var found := 0
	for entry in PlayerAnimationController.MIXAMO_DOUBLE_JUMPS.values():
		if mixamo_player.has_animation(String(entry[0]).trim_prefix("mixamo/")):
			found += 1
	_check(found == 5, "all five Mixamo double jumps are in combat_moves.glb (%d)" % found)
	mixamo_scene.free()
	var movement := CharacterMovement.new()
	var height := movement.jump_velocity * movement.jump_velocity / (2.0 * movement.gravity_strength)
	_check(height > 2.8, "a full jump rises about %.1f m (was 2.2)" % height)
	movement.free()

## A fresh Stone Wall owned by `player`, standing at `ground` and facing `facing`.
func _wall(arena: Node, player: Node3D, ground: Vector3, facing: Vector3) -> StoneWall:
	var wall := StoneWall.new()
	wall.configure(player, load("res://resources/abilities/earth_stone_wall.tres") as StoneWallDefinition, ground, facing)
	arena.add_child(wall)
	return wall

func _test_stone_command() -> void:
	var parts := await _arena(EARTH)
	var arena := parts[0] as Node
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := player.get_node("AbilityController") as AbilityController
	var health := HealthComponent.find_on(rival)
	_check(abilities.get_ability(&"c") != null and abilities.get_ability(&"c").display_name == "Stone Command", "Earth: C Stone Command")
	var aim := _aim_at(player, rival)
	_check(not abilities.begin_ability(&"c", aim), "with no wall up there is nothing to command")
	# Tap: shove the wall into the rival.
	var wall := _wall(arena, player, Vector3(0.0, 0.0, 1.5), Vector3.FORWARD)
	await get_tree().create_timer(0.4).timeout
	var before := health.current_health
	_check(abilities.begin_ability(&"c", aim), "Stone Command takes hold of his wall")
	abilities.release_ability(&"c", aim)
	await get_tree().create_timer(0.6).timeout
	_check(before - health.current_health > 15.0, "a tap shoves the wall into the rival (%.0f damage)" % (before - health.current_health))
	_check(not is_instance_valid(wall) or wall.is_queued_for_deletion(), "and the wall crashes")
	# Hold: drag a far wall back, crashing through the rival on the way.
	abilities.reset_cooldowns()
	await get_tree().create_timer(0.8).timeout
	rival.global_position = Vector3(0.0, 0.05, -2.0)
	health.reset_to_full()
	var far := _wall(arena, player, Vector3(0.0, 0.0, -7.0), Vector3.FORWARD)
	await get_tree().create_timer(0.4).timeout
	_check(abilities.begin_ability(&"c", aim), "Stone Command grips the far wall")
	await get_tree().create_timer(1.2).timeout
	_check(health.current_health < health.maximum_health, "holding pulls the wall back through the rival")
	_check(not is_instance_valid(far) or far.is_queued_for_deletion(), "which shatters it")
	abilities.release_ability(&"c", aim)
	# Hold with a clear path: the wall comes to rest in front of him and stays.
	abilities.reset_cooldowns()
	rival.global_position = Vector3(12.0, 0.05, -2.0)
	var cover := _wall(arena, player, Vector3(0.0, 0.0, -6.0), Vector3.FORWARD)
	await get_tree().create_timer(0.4).timeout
	abilities.begin_ability(&"c", aim)
	await get_tree().create_timer(1.6).timeout
	abilities.release_ability(&"c", aim)
	var gap := Vector2(cover.global_position.x - player.global_position.x, cover.global_position.z - player.global_position.z).length() if is_instance_valid(cover) else -1.0
	_check(is_instance_valid(cover) and gap < 3.5, "a pulled wall stops in front of him as cover (%.1f m)" % gap)
	# Wall into wall: both shatter.
	abilities.reset_cooldowns()
	await get_tree().create_timer(0.3).timeout
	var target_wall := _wall(arena, player, Vector3(0.0, 0.0, -8.0), Vector3.FORWARD)
	await get_tree().create_timer(0.4).timeout
	abilities.begin_ability(&"c", aim)
	abilities.release_ability(&"c", aim)
	await get_tree().create_timer(0.8).timeout
	var cover_gone := not is_instance_valid(cover) or cover.is_queued_for_deletion()
	var target_gone := not is_instance_valid(target_wall) or target_wall.is_queued_for_deletion()
	_check(cover_gone and target_gone, "a shoved wall crashes into another wall and both shatter")
	# Pillar Leap's pillar can be commanded too.
	abilities.reset_cooldowns()
	rival.global_position = Vector3(0.0, 0.05, -2.0)
	health.reset_to_full()
	player.global_position = Vector3(0.0, 0.05, 4.0)
	await get_tree().create_timer(0.3).timeout
	_check(abilities.begin_ability(&"e", aim), "Pillar Leap raises a pillar")
	await get_tree().create_timer(1.6).timeout
	var pillar: StonePillar = null
	for node in get_tree().get_nodes_in_group(StoneWall.BREAKABLE_GROUP):
		if node is StonePillar:
			pillar = node
	_check(pillar != null and pillar.is_movable(), "the pillar has risen and can be commanded")
	player.global_position = Vector3(0.0, 0.05, 7.0)
	await get_tree().create_timer(0.3).timeout
	abilities.reset_cooldowns()
	_check(abilities.begin_ability(&"c", _aim_at(player, rival)), "Stone Command grips the pillar")
	abilities.release_ability(&"c", _aim_at(player, rival))
	await get_tree().create_timer(0.8).timeout
	_check(health.current_health < health.maximum_health and (not is_instance_valid(pillar) or pillar.is_queued_for_deletion()), "a shoved pillar crashes into the rival")
	# Cast mid-air, the pillar still stands on the ground (it used to hang at his feet).
	abilities.reset_cooldowns()
	rival.global_position = Vector3(20.0, 0.05, 20.0)
	player.global_position = Vector3(6.0, 4.0, 4.0)
	await get_tree().physics_frame
	abilities.begin_ability(&"e", aim)
	await get_tree().create_timer(0.5).timeout
	var air_pillar: StonePillar = null
	for node in get_tree().get_nodes_in_group(StoneWall.BREAKABLE_GROUP):
		if node is StonePillar and not node.is_queued_for_deletion() and absf((node as Node3D).global_position.x - 6.0) < 1.5:
			air_pillar = node
	_check(air_pillar != null and air_pillar.global_position.y < 0.2, "a pillar cast mid-air stands on the ground (base at %.1f m)" % (air_pillar.global_position.y if air_pillar != null else -1.0))
	await _close(parts)

func _test_updraft_blast() -> void:
	var parts := await _arena(AIR)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := player.get_node("AbilityController") as AbilityController
	rival.global_position = player.global_position + Vector3(0.0, 0.0, -2.0)
	await get_tree().create_timer(0.15).timeout
	var start := rival.global_position
	_check(abilities.get_ability(&"f").display_name == "Updraft" and abilities.begin_ability(&"f", _aim_at(player, rival)), "Updraft cast next to the rival")
	await get_tree().create_timer(0.5).timeout
	var flat := Vector2(rival.global_position.x - start.x, rival.global_position.z - start.z)
	_check(flat.length() > 2.5 and rival.global_position.z < start.z, "Updraft blasts a fighter beside it away (%.1f m)" % flat.length())
	await _close(parts)

## The AI uses the timing moves the range bands skip: Stone Command, Blink, Tide Guard; and in
## crowds it sticks to a target and finishes weak ones.
func _test_ai_special_moves() -> void:
	# Earth bot shoves its wall into the player standing behind it.
	var parts := await _arena(FIRE, EARTH)
	var arena := parts[0] as Node
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var brain := rival.get_node("AIFighterBrain") as AIFighterBrain
	brain.tactic_chance = 1.0
	brain.target = player
	brain.aim_provider.target = player
	var wall := _wall(arena, rival, Vector3(0.0, 0.0, 1.5), Vector3.BACK)
	await get_tree().create_timer(0.4).timeout
	var health := HealthComponent.find_on(player)
	var toward := (player.global_position - rival.global_position)
	toward.y = 0.0
	_check(brain.call("_special_moves", toward.length(), toward.normalized()), "Earth AI uses Stone Command on a wall between it and its target")
	await get_tree().create_timer(0.6).timeout
	_check(health.current_health < health.maximum_health and (not is_instance_valid(wall) or wall.is_queued_for_deletion()), "and the wall crashes into the target")
	await _close(parts)
	# Lightning bot blinks in from far away.
	parts = await _arena(FIRE, LIGHTNING)
	player = parts[1] as CharacterMovement
	rival = parts[2] as CharacterMovement
	brain = rival.get_node("AIFighterBrain") as AIFighterBrain
	brain.tactic_chance = 1.0
	brain.target = player
	rival.global_position = player.global_position + Vector3(0.0, 0.0, -20.0)
	await get_tree().create_timer(0.2).timeout
	var before := rival.global_position.distance_to(player.global_position)
	toward = player.global_position - rival.global_position
	toward.y = 0.0
	brain.call("_special_moves", toward.length(), toward.normalized())
	await get_tree().create_timer(0.5).timeout
	_check(rival.global_position.distance_to(player.global_position) < before - 3.0, "Lightning AI blinks to close a long gap")
	await _close(parts)
	# Every bot can double-jump now.
	parts = await _arena(FIRE, WATER)
	rival = parts[2] as CharacterMovement
	brain = rival.get_node("AIFighterBrain") as AIFighterBrain
	var air_jumps := [0]
	rival.air_jump_started.connect(func() -> void: air_jumps[0] += 1)
	brain.call("_double_jump")
	rival.get_node("AIFighterBrain").set_physics_process(true)
	brain.active = true
	brain.set("_think_left", 99.0)
	await get_tree().create_timer(0.8).timeout
	_check(air_jumps[0] == 1, "a Water bot double-jumps (%d)" % air_jumps[0])
	await _close(parts)

	# Earth bot raises Boulder Shield against a shot.
	parts = await _arena(FIRE, EARTH)
	rival = parts[2] as CharacterMovement
	brain = rival.get_node("AIFighterBrain") as AIFighterBrain
	_check(brain.call("_try_guard"), "Earth AI raises Boulder Shield against an incoming shot")
	await _close(parts)

## Owner (2026-12-11): Air and Fire front-flip when double-jumping forward and back-flip when
## double-jumping backward (facing forward while they travel back); other fighters keep their clip.
func _test_directional_flips() -> void:
	for element in [AIR, FIRE, WATER]:
		var parts := await _arena(element)
		var player := parts[1] as CharacterMovement
		var rig := player.get_node("VisualRig") as PlayerAnimationController
		var name := MatchSettings.ELEMENT_NAMES[element]
		player.aim_forward = -player.global_transform.basis.z
		var forward := player.aim_forward
		for back in [false, true]:
			await _land(player)
			player.set_move_direction(Vector3.ZERO)
			player.jump()
			await get_tree().physics_frame
			player.release_jump()
			await get_tree().create_timer(0.2).timeout
			player.set_move_direction(-forward if back else forward)
			var jumped := [false]
			var on_jump := func() -> void: jumped[0] = true
			player.air_jump_started.connect(on_jump)
			player.jump()
			for step in range(20):
				if jumped[0]:
					break
				await get_tree().physics_frame
			await get_tree().process_frame
			player.air_jump_started.disconnect(on_jump)
			player.release_jump()
			_check(jumped[0], "%s double-jumps (%s)" % [name, "back" if back else "forward"])
			var clip: StringName = (rig.get("_full_clip") as AnimationNodeAnimation).animation
			var facing := -player.global_transform.basis.z
			if element == WATER:
				_check(clip == &"mixamo/DJ_water", "%s keeps its own double jump either way (%s)" % [name, clip])
			elif back:
				_check(player.last_air_jump_backward and clip == PlayerAnimationController.BACK_FLIP,
					"%s back-flips when double-jumping backward (%s)" % [name, clip])
				await get_tree().create_timer(0.3).timeout
				_check(facing.dot(forward) > 0.7 and (-player.global_transform.basis.z).dot(forward) > 0.7,
					"and keeps facing forward while travelling back")
			else:
				_check(not player.last_air_jump_backward and clip == PlayerAnimationController.FRONT_FLIP,
					"%s front-flips when double-jumping forward (%s)" % [name, clip])
		await _close(parts)

func _land(player: CharacterMovement) -> void:
	player.set_move_direction(Vector3.ZERO)
	for step in range(240):
		if player.is_on_floor():
			break
		await get_tree().physics_frame
	await get_tree().create_timer(0.2).timeout

func _check(condition: bool, label: String) -> void:
	if condition:
		print("ok: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
		print("FAIL: ", label)

## Owner rule (2026-12-11): basic-attack combo hits never stun, launch, knock down or shove; only abilities do.
func _test_basic_attacks_dont_stun() -> void:
	for element_name in ["fire", "water", "earth", "air", "lightning", "shadow"]:
		var combo := load("res://resources/abilities/%s_basic_combo.tres" % element_name) as BasicAttackComboDefinition
		var all_basic := combo != null and not combo.attacks.is_empty()
		if combo != null:
			for attack in combo.attacks:
				all_basic = all_basic and attack != null and attack.basic_attack
		_check(all_basic, "%s: every combo hit is flagged basic_attack" % element_name)
	var parts := await _arena(EARTH)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var health := HealthComponent.find_on(rival)
	var finisher := load("res://resources/abilities/earth_rock_3.tres") as AbilityDefinition
	var before := health.current_health
	DamageService.apply_ability_hit(rival, 10.0, player, Vector3(0, 0, -1), finisher)
	await get_tree().physics_frame
	_check(before - health.current_health > 0.0, "a basic finisher still deals damage")
	_check(not rival.is_staggered() and not rival.is_launched() and not rival.is_knocked_down() and not rival.is_shoved(),
		"but never staggers, launches, knocks down or shoves")
	var ability := AbilityDefinition.new()
	ability.hitstun_seconds = 0.4
	ability.knockback_force = 3.0
	DamageService.apply_ability_hit(rival, 1.0, player, Vector3(0, 0, -1), ability)
	_check(rival.is_staggered(), "an ability hit with hitstun still staggers")
	await _close(parts)
