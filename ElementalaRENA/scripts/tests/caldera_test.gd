extends Node3D
## Headless checks for Cinder Caldera: build, grounding, navigation around the lava, the lava
## hazard (damage, burn, hop out, Fire resistance), the AI crossing by bridge, and the boundary.

const CALDERA_DUEL: PackedScene = preload("res://scenes/arenas/duel_caldera.tscn")

var _failures: int = 0

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	MatchSettings.start_new_match()
	var started := Time.get_ticks_msec()
	var arena := CALDERA_DUEL.instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	var build_ms := Time.get_ticks_msec() - started
	print("  Caldera built in %d ms" % build_ms)
	var caldera := arena.get_node("CalderaEnvironment/Caldera") as CalderaBuilder
	var player := arena.get_node("Player") as CharacterMovement
	var ai := arena.get_node("AIFighter") as CharacterMovement
	var brain := ai.get_node("AIFighterBrain") as AIFighterBrain
	brain.active = false
	player.get_node("PlayerInput").set_process(false)
	_check(build_ms < 4000, "the caldera builds in a reasonable time")
	await get_tree().create_timer(1.5).timeout
	for fighter in [player, ai]:
		var ground := caldera.ground_height(fighter.global_position.x, fighter.global_position.z)
		_check(absf(fighter.global_position.y - ground) < 0.6, "%s stands on the crater floor (y %.2f, ground %.2f)" % [fighter.name, fighter.global_position.y, ground])
	for node_name in ["LavaRiver", "LavaZone", "LavaCracks", "Ash"]:
		_check(caldera.find_child(node_name, true, false) != null, "the caldera has its %s" % node_name)
	_check(caldera.find_children("Bridge*", "", true, false).size() == CalderaBuilder.BRIDGES.size(), "both bridges are built")
	_check(caldera.find_children("FireShrine*", "", true, false).size() == CalderaBuilder.SHRINES.size(), "both fire shrines are built")
	var zone := caldera.find_child("LavaZone", true, false) as LavaZone

	# Navigation: the path between the spawns goes over a bridge, not through the lava.
	var waited := 0.0
	while get_tree().get_first_node_in_group(&"navigation_ready") == null and waited < 20.0:
		await get_tree().create_timer(0.25).timeout
		waited += 0.25
	_check(get_tree().get_first_node_in_group(&"navigation_ready") != null, "navigation mesh bakes")
	var map := ai.get_world_3d().navigation_map
	var path := NavigationServer3D.map_get_path(map, ai.global_position, player.global_position, true)
	var through_lava := false
	for i in range(path.size() - 1):
		if zone.crosses(path[i], path[i + 1]):
			through_lava = true
	_check(path.size() >= 2 and path[path.size() - 1].distance_to(player.global_position) < 2.0, "a walkable path joins the spawns (%d points)" % path.size())
	_check(not through_lava, "the path crosses the river by a bridge")
	_check(zone.crosses(ai.global_position, player.global_position), "a straight run between the spawns would cross lava")

	# Lava: damage, burn and a hop out. Fire benders take half.
	var input := player.get_node("PlayerInput") as PlayerInput
	var health := player.get_node("HealthComponent") as HealthComponent
	var lava_spot := Vector3(-24.0, 0.0, CalderaBuilder.river_z(-24.0))
	var results: Array[float] = []
	for element in [1, 0]:
		input._select_element(element)
		health.reset_to_full()
		var status := player.get_node_or_null("StatusEffects") as StatusEffects
		if status != null:
			status.queue_free()
			await get_tree().process_frame
		player.global_position = Vector3(lava_spot.x, CalderaBuilder.LAVA_Y + 1.0, lava_spot.z)
		player.velocity = Vector3.ZERO
		await get_tree().create_timer(0.9).timeout
		var lost := health.maximum_health - health.current_health
		var burning := (player.get_node_or_null("StatusEffects") as StatusEffects) != null and (player.get_node("StatusEffects") as StatusEffects).burning
		await get_tree().create_timer(1.2).timeout
		var out := not zone.contains(player.global_position)
		print("  %s in the lava: lost %.1f HP, burning %s, out after 2s %s" % ["Water" if element == 1 else "Fire", lost, burning, out])
		_check(lost > 0.0 and burning, "lava scorches and sets you alight")
		_check(out, "the lava hops you back out onto a bank")
		results.append(lost)
	_check(results[1] < results[0], "Fire benders take less lava damage (%.1f vs %.1f)" % [results[1], results[0]])
	health.reset_to_full()

	# The AI comes across the river to the player without wading through it.
	player.global_position = caldera.spawn_position(0)
	player.velocity = Vector3.ZERO
	ai.global_position = caldera.spawn_position(1)
	ai.velocity = Vector3.ZERO
	(ai.get_node("HealthComponent") as HealthComponent).reset_to_full()
	await get_tree().create_timer(0.5).timeout
	var ai_health := ai.get_node("HealthComponent") as HealthComponent
	var start_hp := ai_health.current_health
	brain.active = true
	var start_distance := ai.global_position.distance_to(player.global_position)
	var crossed_lava := false
	for _i in range(40):
		await get_tree().create_timer(0.25).timeout
		if zone.contains(ai.global_position):
			crossed_lava = true
	var end_distance := ai.global_position.distance_to(player.global_position)
	brain.active = false
	ai.set_move_direction(Vector3.ZERO)
	print("  AI closed distance %.1fm -> %.1fm (walked in lava: %s, HP %.0f -> %.0f)" % [start_distance, end_distance, crossed_lava, start_hp, ai_health.current_health])
	_check(end_distance < start_distance - 10.0, "the AI makes its way across the river toward the player")
	_check(not crossed_lava, "the AI crosses without stepping in the lava")

	# Boundary: running at the crater wall never leaves the arena.
	input._select_element(3)
	player.global_position = Vector3(0.0, caldera.ground_height(0.0, 26.0) + 1.0, 26.0)
	player.set_move_direction(Vector3.BACK)
	player.set_sprint_active(true)
	for _i in range(6):
		player.jump()
		await get_tree().create_timer(0.5).timeout
	var radius := Vector2(player.global_position.x, player.global_position.z).length()
	print("  After running at the crater wall: radius %.1fm" % radius)
	_check(radius < CalderaBuilder.BOUNDARY_RADIUS + 1.0, "the crater boundary keeps fighters in")

	if _failures == 0:
		print("Caldera tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok: " + label)
	else:
		_failures += 1
		push_error("Caldera check failed: " + label)
