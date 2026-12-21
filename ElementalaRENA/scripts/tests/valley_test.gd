extends Node3D
## Headless checks for the Verdant Valley map: build, grounding, navigation, lake, boundary.

const VALLEY_DUEL: PackedScene = preload("res://scenes/arenas/duel_valley.tscn")

var _failures: int = 0

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	MatchSettings.start_new_match()
	var started := Time.get_ticks_msec()
	var arena := VALLEY_DUEL.instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	var build_ms := Time.get_ticks_msec() - started
	print("  Valley built in %d ms" % build_ms)
	var valley := arena.get_node("ValleyEnvironment/Valley") as ValleyBuilder
	var player := arena.get_node("Player") as CharacterMovement
	var ai := arena.get_node("AIFighter") as CharacterMovement
	var brain := ai.get_node("AIFighterBrain") as AIFighterBrain
	brain.active = false
	player.get_node("PlayerInput").set_process(false)
	_check(build_ms < 4000, "valley builds in a reasonable time")
	await get_tree().create_timer(1.5).timeout
	for fighter in [player, ai]:
		var ground := valley.ground_height(fighter.global_position.x, fighter.global_position.z)
		_check(fighter.is_on_floor() and absf(fighter.global_position.y - ground) < 0.6, "%s stands on the terrain (y %.2f, ground %.2f)" % [fighter.name, fighter.global_position.y, ground])
	_check(valley.find_child("Pine_Darks", true, false) != null and valley.find_child("Broadleaf_Reds", true, false) != null and valley.find_child("Tall_Goldens", true, false) != null, "trees are built from the autumn set")
	var scenes := valley.find_child("Scenes", true, false)
	_check(scenes != null and scenes.find_child("Cart", false, false) != null and scenes.find_child("Standing_Stone", false, false) != null, "story scenes are placed")
	_check(valley.find_child("Mountains", true, false) != null, "the mountain range is built")
	_check(valley.find_child("Grass", true, false) == null, "grass blades are disabled")

	# Navigation bakes in the background.
	var waited := 0.0
	while get_tree().get_first_node_in_group(&"navigation_ready") == null and waited < 20.0:
		await get_tree().create_timer(0.25).timeout
		waited += 0.25
	print("  Navigation ready after %.1fs" % waited)
	_check(get_tree().get_first_node_in_group(&"navigation_ready") != null, "navigation mesh bakes")
	var map := ai.get_world_3d().navigation_map
	var path := NavigationServer3D.map_get_path(map, ai.global_position, player.global_position, true)
	_check(path.size() >= 2 and path[path.size() - 1].distance_to(player.global_position) < 2.0, "a walkable path exists between the spawns (%d points)" % path.size())

	# AI chases the player across the valley.
	var ai_spawn := ai.global_position
	brain.active = true
	var start_distance := ai.global_position.distance_to(player.global_position)
	await get_tree().create_timer(6.0).timeout
	var end_distance := ai.global_position.distance_to(player.global_position)
	print("  AI closed distance %.1fm -> %.1fm" % [start_distance, end_distance])
	_check(end_distance < start_distance - 8.0, "the AI makes its way toward the player")
	brain.active = false
	ai.set_move_direction(Vector3.ZERO)
	# Back to its spawn: the chase can end in the lake, and the player dropped there below would land on its head.
	ai.global_position = ai_spawn
	ai.velocity = Vector3.ZERO

	# Lake: Water benders stand on the surface, others wade (slowly).
	var lake_point := Vector3(valley.lake_center.x, valley.water_level + 2.0, valley.lake_center.y)
	var player_input := player.get_node("PlayerInput") as PlayerInput
	player_input._select_element(1)
	player.global_position = lake_point
	player.velocity = Vector3.ZERO
	await get_tree().create_timer(1.2).timeout
	print("  Water bender over the lake: y %.2f (surface %.2f)" % [player.global_position.y, valley.water_level])
	_check(player.is_on_floor() and player.global_position.y > valley.water_level - 0.2 and not player.is_wading(), "Water benders stand on the lake surface")
	player_input._select_element(0)
	player.global_position = lake_point
	player.velocity = Vector3.ZERO
	await get_tree().create_timer(1.5).timeout
	print("  Fire bender in the lake: y %.2f (surface %.2f)" % [player.global_position.y, valley.water_level])
	_check(player.global_position.y < valley.water_level - 0.3 and player.is_wading(), "other elements sink in and wade")
	player.set_move_direction(Vector3.RIGHT)
	await get_tree().create_timer(0.8).timeout
	var wade_speed := Vector2(player.velocity.x, player.velocity.z).length()
	_check(wade_speed < player.base_speed * 0.75, "wading is slower (%.1f m/s)" % wade_speed)
	player.set_move_direction(Vector3.ZERO)

	# Boundary: running at the edge never leaves the valley.
	player_input._select_element(3)
	# Start beside the giant statue (which stands at x 0), not on it.
	player.global_position = Vector3(14.0, valley.ground_height(14.0, 44.0) + 1.0, 44.0)
	player.set_move_direction(Vector3.BACK)
	player.set_sprint_active(true)
	for _i in range(6):
		player.jump()
		await get_tree().create_timer(0.5).timeout
	player.release_jump()  # held jump is Air's hover; let go before the castle checks
	player.set_sprint_active(false)
	var radius := Vector2(player.global_position.x, player.global_position.z).length()
	print("  After running at the rim: radius %.1fm" % radius)
	_check(radius < valley.bowl_radius + 6.0, "the valley boundary keeps fighters in")

	await _test_castle(valley, player, ai)
	await _test_dressing(valley, player)
	await _test_grass_fire(valley, player, ai)

	if _failures == 0:
		print("Valley tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _test_castle(valley: ValleyBuilder, player: CharacterMovement, ai: CharacterMovement) -> void:
	_check(valley.find_child("Castle", true, false) != null, "the castle is built")
	var hall := Vector3.ZERO
	var map := ai.get_world_3d().navigation_map
	var from := NavigationServer3D.map_get_closest_point(map, Vector3(0.0, 0.0, 0.0))
	var to := NavigationServer3D.map_get_closest_point(map, Vector3(0.0, 1.0, -58.0))
	var path := NavigationServer3D.map_get_path(map, from, to, true)
	_check(path.size() >= 2 and path[path.size() - 1].distance_to(to) < 1.0 and to.z < -55.0,
		"a walkable path leads from the meadow into the great hall (%d points)" % path.size())
	# Fighters stand on the hall floor.
	player.set_sprint_active(false)
	player.set_move_direction(Vector3.ZERO)
	player.global_position = Vector3(0.0, 2.0, -58.0)
	player.velocity = Vector3.ZERO
	await get_tree().create_timer(1.0).timeout
	hall = player.global_position
	await get_tree().create_timer(0.3).timeout
	var settled := absf(player.global_position.y - hall.y)
	print("  In the great hall: y %.2f (moved %.3f)" % [hall.y, settled])
	_check(settled < 0.05 and hall.y > 0.4 and hall.y < 1.2, "fighters stand on the great hall floor")
	# The upper floors are reachable on foot and stand-on-able.
	for level: Array in [["throne terrace", Vector3(0.0, hall.y + CastleBuilder.TERRACE_HEIGHT, -70.0)],
			["east gallery", Vector3(10.0, hall.y + CastleBuilder.GALLERY_HEIGHT, -50.0)],
			["west gallery", Vector3(-10.0, hall.y + CastleBuilder.GALLERY_HEIGHT, -52.0)]]:
		var target: Vector3 = level[1]
		var goal := NavigationServer3D.map_get_closest_point(map, target)
		var route := NavigationServer3D.map_get_path(map, hall, goal, true)
		_check(goal.distance_to(target) < 1.0 and route.size() >= 2 and route[route.size() - 1].distance_to(goal) < 1.0,
			"a walkable path leads up to the %s (%d points)" % [level[0], route.size()])
		player.global_position = target + Vector3.UP * 1.5
		player.velocity = Vector3.ZERO
		await get_tree().create_timer(1.0).timeout
		_check(player.is_on_floor() and absf(player.global_position.y - target.y) < 0.3,
			"fighters stand on the %s (y %.2f)" % [level[0], player.global_position.y])
	# A hard knockback into the hall wall splats.
	var splats := [0]
	var on_splat := func(_normal: Vector3) -> void: splats[0] += 1
	player.wall_splatted.connect(on_splat)
	player.global_position = Vector3(CastleBuilder.HALL_HALF - 3.0, hall.y + 0.2, -54.0)
	player.velocity = Vector3.ZERO
	await get_tree().create_timer(0.3).timeout
	player.apply_knockback(Vector3(18.0, 2.0, 0.0), 0.3)
	await get_tree().create_timer(0.8).timeout
	player.wall_splatted.disconnect(on_splat)
	_check(splats[0] >= 1, "knockback into the hall wall causes a wall splat")
	# Running north beside the castle stays inside the valley.
	player.global_position = Vector3(20.0, valley.ground_height(20.0, -44.0) + 1.0, -44.0)
	player.velocity = Vector3.ZERO
	player.set_move_direction(Vector3.FORWARD)
	player.set_sprint_active(true)
	for _i in range(5):
		player.jump()
		await get_tree().create_timer(0.5).timeout
	player.set_move_direction(Vector3.ZERO)
	player.set_sprint_active(false)
	print("  Beside the castle after running north: z %.1f" % player.global_position.z)
	_check(player.global_position.z > -57.0, "the boundary beside the castle keeps fighters in")
	player.global_position = valley.spawn_position(0)
	player.velocity = Vector3.ZERO
	await get_tree().create_timer(0.3).timeout

func _test_dressing(valley: ValleyBuilder, player: CharacterMovement) -> void:
	for node_name in ["LakeBridge", "Giant_Statue", "Waterfall", "Birds", "FallingLeaves", "Pollen"]:
		_check(valley.find_child(node_name, true, false) != null, "the valley has its %s" % node_name)
	_check(valley.find_children("RuinSite_*", "", true, false).size() == ValleyDressing.RUINS.size(), "all ruins are built")
	# A Fire bender walks over the lake on the bridge instead of wading.
	(player.get_node("PlayerInput") as PlayerInput)._select_element(0)
	var middle := (ValleyDressing.BRIDGE_X.x + ValleyDressing.BRIDGE_X.y) * 0.5
	player.global_position = Vector3(ValleyDressing.BRIDGE_X.y + 1.5, valley.ground_height(ValleyDressing.BRIDGE_X.y + 1.5, ValleyDressing.BRIDGE_Z) + 0.5, ValleyDressing.BRIDGE_Z)
	player.velocity = Vector3.ZERO
	player.set_move_direction(Vector3.LEFT)
	var waited := 0.0
	while player.global_position.x > middle and waited < 6.0:
		await get_tree().create_timer(0.1).timeout
		waited += 0.1
	player.set_move_direction(Vector3.ZERO)
	print("  Bridge middle reached after %.1fs at y %.2f" % [waited, player.global_position.y])
	_check(player.global_position.x <= middle + 0.5 and player.global_position.y > valley.water_level + 1.2 and not player.is_wading(),
		"fighters can walk up and over the lake bridge")
	# Ruins are solid: walking into the wall ruin stops you.
	var ruin: Array = ValleyDressing.RUINS[1]
	var ruin_spot := Vector3(float(ruin[0]), 0.0, float(ruin[1]))
	player.global_position = Vector3(ruin_spot.x, valley.ground_height(ruin_spot.x, ruin_spot.z) + 8.0, ruin_spot.z)
	player.velocity = Vector3.ZERO
	await get_tree().create_timer(1.2).timeout
	_check(player.global_position.y > valley.ground_height(ruin_spot.x, ruin_spot.z) + 0.2, "ruins have solid collision (landed at y %.2f)" % player.global_position.y)
	# Low ledges are walked onto without jumping: up the pillar circle's two steps to its platform.
	var circle: Array = ValleyDressing.RUINS[2]
	var centre := Vector2(float(circle[0]), float(circle[1]))
	var approach := Vector2(cos(0.45), sin(0.45))  # between two pillars
	var start := centre + approach * 9.0
	player.global_position = Vector3(start.x, valley.ground_height(start.x, start.y) + 0.3, start.y)
	player.velocity = Vector3.ZERO
	await get_tree().create_timer(0.4).timeout
	player.set_move_direction(Vector3(-approach.x, 0.0, -approach.y))
	await get_tree().create_timer(2.0).timeout
	player.set_move_direction(Vector3.ZERO)
	var reached := Vector2(player.global_position.x, player.global_position.z).distance_to(centre)
	var above := player.global_position.y - valley.ground_height(player.global_position.x, player.global_position.z)
	_check(reached < 4.0 and above > 0.3 and player.is_on_floor(),
		"fighters step up onto low platforms without jumping (%.1f m from the centre, %.2f m above the ground)" % [reached, above])
	player.global_position = valley.spawn_position(0)
	player.velocity = Vector3.ZERO
	await get_tree().create_timer(0.3).timeout

func _test_grass_fire(valley: ValleyBuilder, player: CharacterMovement, ai: CharacterMovement) -> void:
	var meadow := Vector3(6.0, valley.ground_height(6.0, 8.0), 8.0)
	_check(valley.is_flammable(meadow), "the meadow is flammable grass")
	var shore := Vector3(valley.lake_center.x, 0.0, valley.lake_center.y)
	_check(not valley.is_flammable(shore), "the lake and its shore are not flammable")
	var player_input := player.get_node("PlayerInput") as PlayerInput
	player_input._select_element(0)
	player.set_move_direction(Vector3.ZERO)
	player.global_position = meadow + Vector3(0, 0.3, 4.0)
	player.velocity = Vector3.ZERO
	ai.global_position = meadow + Vector3(0, 0.3, -1.0)
	ai.velocity = Vector3.ZERO
	(ai.get_node("AIFighterBrain") as AIFighterBrain).active = false
	ai.set_move_direction(Vector3.ZERO)
	await get_tree().create_timer(0.6).timeout
	var ai_health := ai.get_node("HealthComponent") as HealthComponent
	ai_health.reset_to_full()
	var abilities := player.get_node("AbilityController") as AbilityController
	abilities.reset_cooldowns()
	var aim := AimContext.new(player.global_position + Vector3.UP * 1.3, (meadow - player.global_position - Vector3.UP * 1.0).normalized())
	aim.target_position = meadow
	aim.has_target_position = true
	# Spreading is a dice roll; seed it so the test is repeatable.
	var seeded := GrassFire.get_for(get_tree())
	(seeded.get("_rng") as RandomNumberGenerator).seed = 20261207
	_check(abilities.begin_ability(&"q", aim), "Dragon's Breath fires on the meadow")
	await get_tree().create_timer(1.6).timeout
	var fire := get_tree().get_first_node_in_group(&"grass_fire") as GrassFire
	var first := fire.burning_count() if fire != null else 0
	print("  Grass fire: %d cells burning right after the flamethrower" % first)
	_check(first >= 1, "the flamethrower sets the grass on fire")
	var peak := first
	for _i in range(16):
		await get_tree().create_timer(0.25).timeout
		peak = maxi(peak, fire.burning_count())
	print("  Grass fire peaked at %d burning cells" % peak)
	_check(peak > first or fire.burnt_count() + fire.burning_count() > first + 1, "grass fire spreads to neighbouring grass")
	# Where the fire spreads is a dice roll, so step onto a burning cell rather than hoping it reaches us.
	if fire.burning_count() > 0 and ai_health.current_health >= ai_health.maximum_health:
		ai.global_position = fire.burning_positions()[0] + Vector3.UP * 0.3
		ai.velocity = Vector3.ZERO
		await get_tree().create_timer(1.0).timeout
	_check(ai_health.current_health < ai_health.maximum_health, "standing in the grass fire hurts")
	var waited := 0.0
	while fire.burning_count() > 0 and waited < 30.0:
		await get_tree().create_timer(0.5).timeout
		waited += 0.5
	print("  Grass fire burned out after %.1fs more, leaving %d scorched patches" % [waited, fire.burnt_count()])
	_check(fire.burning_count() == 0 and fire.burnt_count() > first, "the fire burns itself out into scorched ground")
	# Water puts grass fires out.
	var spot := Vector3(-8.0, valley.ground_height(-8.0, 14.0), 14.0)
	GrassFire.ignite_at(get_tree(), spot, player)
	GrassFire.ignite_at(get_tree(), spot + Vector3(1.6, 0, 0), player)
	var lit := fire.burning_count()
	var put_out := GrassFire.extinguish_at(get_tree(), spot, 4.0)
	_check(lit >= 1 and put_out == lit and fire.burning_count() == 0, "water extinguishes burning grass")

func _check(condition: bool, description: String) -> void:
	if condition:
		print("  ok: %s" % description)
		return
	_failures += 1
	push_error("Valley check failed: %s" % description)
