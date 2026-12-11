extends Node3D
## Headless checks for the reworked Stone Arena greybox (stage 4): markers, grounded spawns, the
## octagonal boundary, breakable standing stones that regrow, a single jump onto the +2.5 m terrace, walkable paths and a fighter walking to every
## terrace face by the ramps and gate stairs, the AI closing in, and 2 vs 2 starting at the team gates.

const STONE_DUEL: PackedScene = preload("res://scenes/arenas/duel_arena.tscn")

var _failures: int = 0

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	MatchSettings.training_mode = false
	MatchSettings.game_mode = MatchSettings.GameMode.DUEL
	MatchSettings.start_new_match()
	await _duel_checks()
	await _team_checks()
	MatchSettings.game_mode = MatchSettings.GameMode.DUEL
	if _failures == 0:
		print("Stone Arena tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _spawn_arena() -> Node3D:
	var arena := STONE_DUEL.instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	return arena

func _wait_for_navigation() -> bool:
	var waited := 0.0
	while get_tree().get_first_node_in_group(&"navigation_ready") == null and waited < 30.0:
		await get_tree().create_timer(0.25).timeout
		waited += 0.25
	var map := get_world_3d().navigation_map
	var iteration := NavigationServer3D.map_get_iteration_id(map)
	var frames := 0
	while NavigationServer3D.map_get_iteration_id(map) == iteration and frames < 30:
		await get_tree().physics_frame
		frames += 1
	return get_tree().get_first_node_in_group(&"navigation_ready") != null

func _duel_checks() -> void:
	var started := Time.get_ticks_msec()
	var arena := _spawn_arena()
	var build_ms := Time.get_ticks_msec() - started
	print("  Stone Arena built in %d ms" % build_ms)
	_check(build_ms < 3000, "the arena builds in a reasonable time")
	arena.get_node("AIFighter/AIFighterBrain").set("active", false)
	arena.get_node("Player/PlayerInput").set_process(false)
	var stone := arena.get_node("ArenaEnvironment/Stone") as StoneArenaBuilder
	var player := arena.get_node("Player") as CharacterMovement
	var ai := arena.get_node("AIFighter") as CharacterMovement

	_check(stone.markers("SPAWN_FFA_").size() == 8, "8 free-for-all spawns")
	_check(stone.markers("SPAWN_TEAM_A_").size() == 3 and stone.markers("SPAWN_TEAM_B_").size() == 3, "3 spawns per team gate")
	_check(stone.spawn_position(0).distance_to(Vector3(0.0, 0.1, 9.0)) < 0.05 and stone.spawn_position(1).distance_to(Vector3(0.0, 0.1, -9.0)) < 0.05,
		"duel spawns match the online spawns (z +-9 on the floor)")
	_check(stone.find_child("Greybox", true, false) != null, "the greybox is loaded")
	var art := stone.find_child("Art", true, false)
	_check(art != null and art.find_child("ART_Gateway_1", true, false) != null and art.find_child("ART_Monolith_01", true, false) != null,
		"the stone art (gateways, standing stones) is loaded")
	var greybox_visible := 0
	for node in stone.find_child("Greybox", true, false).find_children("*", "MeshInstance3D", true, false):
		greybox_visible += 1 if (node as MeshInstance3D).visible else 0
	_check(greybox_visible == 0, "the greybox blocks are hidden (collision only)")
	_check(art != null and art.find_child("DecoCollision", true, false) != null, "reachable decoration (piers, braziers, obelisks) has collision")
	_check(stone.find_children("LIGHT_Brazier_*", "OmniLight3D", true, false).size() == 4, "the four gate braziers are lit")

	await get_tree().create_timer(1.2).timeout
	for fighter: CharacterMovement in [player, ai]:
		_check(absf(fighter.global_position.y) < 0.3 and fighter.is_on_floor(), "%s stands on the floor (y %.2f)" % [fighter.name, fighter.global_position.y])

	var space := get_world_3d().direct_space_state
	for prefix in ["SPAWN_", "VIEW_"]:
		for marker_name in stone.markers(prefix):
			var at := stone.marker(marker_name)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.5, at + Vector3.DOWN * 1.0))
			_check(not hit.is_empty() and absf((hit.position as Vector3).y - at.y) < 0.15, "%s is on solid ground" % marker_name)

	var ffa := stone.markers("SPAWN_FFA_")
	var closest := INF
	for i in range(ffa.size()):
		for j in range(i + 1, ffa.size()):
			closest = minf(closest, stone.marker(ffa[i]).distance_to(stone.marker(ffa[j])))
	_check(closest >= 15.0, "free-for-all spawns are at least 15 m apart (closest %.1f m)" % closest)

	# Boundary: sprinting off the east terrace stops at the octagon's edge.
	player.global_position = Vector3(26.5, 3.2, 0.0)
	player.velocity = Vector3.ZERO
	player.set_sprint_active(true)
	player.set_move_direction(Vector3.RIGHT)
	await get_tree().create_timer(2.0).timeout
	player.set_move_direction(Vector3.ZERO)
	player.set_sprint_active(false)
	print("  Ran at the east edge: x %.1f" % player.global_position.x)
	_check(player.global_position.x < StoneArenaBuilder.BOUNDARY_APOTHEM + 0.1, "the boundary keeps fighters off the seating")

	# One jump climbs the 2.5 m retaining wall onto the west terrace through a parapet gap (z -2.5).
	player.global_position = Vector3(-20.5, 0.1, -2.5)
	player.velocity = Vector3.ZERO
	await get_tree().create_timer(0.4).timeout
	player.set_move_direction(Vector3.LEFT)
	player.jump()
	var peak := 0.0
	for step in range(12):
		await get_tree().create_timer(0.1).timeout
		peak = maxf(peak, player.global_position.y)
	player.release_jump()
	print("  jump peak y %.2f at x %.1f" % [peak, player.global_position.x])
	player.set_move_direction(Vector3.ZERO)
	await get_tree().create_timer(0.3).timeout
	print("  Jumped at the west wall: x %.1f, y %.2f" % [player.global_position.x, player.global_position.y])
	_check(absf(player.global_position.y - StoneArenaBuilder.TERRACE_Y) < 0.3 and player.global_position.x < -22.0,
		"a single jump reaches the terrace")

	await _monolith_checks(stone, player)

	# Navigation reaches every probe and spawn, and a fighter walks the loop by ramps and stairs.
	_check(await _wait_for_navigation(), "navigation mesh bakes")
	var map := player.get_world_3d().navigation_map
	var centre := stone.marker("VIEW_Floor_Centre")
	for prefix in ["VIEW_", "SPAWN_"]:
		for marker_name in stone.markers(prefix):
			var target := stone.marker(marker_name)
			var path := NavigationServer3D.map_get_path(map, centre, target, true)
			_check(path.size() >= 2 and path[path.size() - 1].distance_to(target) < 1.2, "a walkable path reaches %s" % marker_name)
	ai.global_position = Vector3(0.0, 0.1, -5.0)
	player.global_position = centre + Vector3(0.0, 0.1, 0.0)
	player.velocity = Vector3.ZERO
	for goal in ["VIEW_Terrace_S", "VIEW_Floor_Centre", "VIEW_Terrace_NE", "VIEW_Terrace_N", "VIEW_Terrace_W",
			"VIEW_Terrace_SW", "VIEW_Floor_Centre", "VIEW_Terrace_E", "VIEW_Terrace_SE"]:
		var target := stone.marker(goal)
		var seconds := await _walk_to(player, target, 20.0)
		var error := player.global_position.distance_to(target)
		print("  Walked to %s in %.1f s (%.1f m off, at %s)" % [goal, seconds, error, player.global_position.snapped(Vector3.ONE * 0.1)])
		if error >= 1.5:
			print("    stuck: mode %s floor %s down %s locked %s vel %s" % [player.movement_mode, player.is_on_floor(), player.is_knocked_down(), player.is_input_locked(), player.velocity.snapped(Vector3.ONE * 0.1)])
		_check(error < 1.5 and absf(player.global_position.y - target.y) < 0.4, "a fighter walks to %s" % goal)

	# The AI comes for the player across the floor.
	player.global_position = stone.spawn_position(0)
	ai.global_position = stone.spawn_position(1)
	player.velocity = Vector3.ZERO
	ai.velocity = Vector3.ZERO
	await get_tree().create_timer(0.5).timeout
	var brain := ai.get_node("AIFighterBrain") as AIFighterBrain
	var start_distance := ai.global_position.distance_to(player.global_position)
	brain.active = true
	await get_tree().create_timer(4.0).timeout
	brain.active = false
	ai.set_move_direction(Vector3.ZERO)
	var end_distance := ai.global_position.distance_to(player.global_position)
	print("  AI closed distance %.1fm -> %.1fm" % [start_distance, end_distance])
	_check(end_distance < start_distance - 6.0, "the AI closes in")
	arena.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

## Standing stones break under hits (no ultimate charge), don't regrow onto a fighter, then rise again.
func _monolith_checks(stone: StoneArenaBuilder, player: CharacterMovement) -> void:
	var stones := stone.find_children("GB_Break_Monolith_*", "MeshInstance3D", true, false)
	_check(stones.size() == 4, "4 breakable standing stones")
	var monolith := stones[0] as MeshInstance3D
	var breakable := monolith.get_node("Breakable") as DojoBreakable
	var body := monolith.find_children("*", "StaticBody3D", true, false)[0] as StaticBody3D
	var abilities := player.get_node("AbilityController") as AbilityController
	var charge := abilities.ultimate_charge
	DamageService.apply_hit(monolith, 50.0, player, Vector3.RIGHT, 5.0, 0.0, 0.0)
	_check(not breakable.broken and is_equal_approx(abilities.ultimate_charge, charge), "a standing stone takes a hit without charging the ultimate")
	DamageService.apply_hit(monolith, 50.0, player, Vector3.RIGHT, 5.0, 0.0, 0.0)
	await get_tree().process_frame
	_check(breakable.broken and body.collision_layer == 0 and breakable.art != null and not breakable.art.visible,
		"the stone shatters (its art too) and stops blocking")
	var art_rest_y := breakable.art.position.y if breakable.art != null else 0.0
	var spot := (monolith.global_transform * monolith.get_aabb()).get_center()
	player.global_position = Vector3(spot.x, 0.1, spot.z)
	player.velocity = Vector3.ZERO
	await get_tree().create_timer(StoneArenaBuilder.MONOLITH_REGROW_SECONDS + 0.5).timeout
	_check(breakable.broken, "it doesn't regrow while a fighter stands in its place")
	player.global_position = Vector3(0.0, 0.1, 5.0)
	await get_tree().create_timer(1.5).timeout
	var health := monolith.get_node("HealthComponent") as HealthComponent
	_check(not breakable.broken and body.collision_layer != 0 and breakable.art.visible and is_equal_approx(health.current_health, health.maximum_health),
		"once clear it rises again at full health")
	_check(absf(monolith.position.y) < 0.01 and absf(breakable.art.position.y - art_rest_y) < 0.01, "and its block and art end back on the floor")

## 2 vs 2 starts each team at its gate on the terrace: yours south (A), theirs north (B).
func _team_checks() -> void:
	MatchSettings.game_mode = MatchSettings.GameMode.TEAMS_2V2
	MatchSettings.start_new_match()
	var arena := _spawn_arena()
	var arena_match := arena.get_node("ArenaMatch") as ArenaMatch
	await get_tree().physics_frame
	await get_tree().physics_frame
	var fighters := arena_match.fighters
	_check(fighters.size() == 4, "2 vs 2 puts four fighters in the arena")
	var allies := fighters.filter(func(f: Node3D) -> bool: return arena_match.is_ally(f))
	var enemies := fighters.filter(func(f: Node3D) -> bool: return not arena_match.is_ally(f))
	_check(allies.all(func(f: Node3D) -> bool: return f.global_position.z > 24.0 and absf(f.global_position.y - StoneArenaBuilder.TERRACE_Y) < 0.4),
		"your team starts at the south gate")
	_check(enemies.all(func(f: Node3D) -> bool: return f.global_position.z < -24.0 and absf(f.global_position.y - StoneArenaBuilder.TERRACE_Y) < 0.4),
		"the enemy team starts at the north gate")
	get_tree().paused = false
	arena.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

## Follows the navigation path at a sprint until within 0.8 m of `target`; returns the time taken.
func _walk_to(fighter: CharacterMovement, target: Vector3, limit: float) -> float:
	var map := fighter.get_world_3d().navigation_map
	var elapsed := 0.0
	var path := PackedVector3Array()
	var next := 0
	var replan := 0.0
	fighter.set_sprint_active(true)
	while elapsed < limit:
		if fighter.global_position.distance_to(target) < 0.8:
			break
		if replan <= 0.0:
			path = NavigationServer3D.map_get_path(map, fighter.global_position, target, true)
			next = 1
			replan = 0.5
		while next < path.size() - 1 and Vector2(path[next].x - fighter.global_position.x, path[next].z - fighter.global_position.z).length() < 0.6:
			next += 1
		var aim := path[mini(next, path.size() - 1)] if path.size() > 1 else target
		var flat := Vector3(aim.x - fighter.global_position.x, 0.0, aim.z - fighter.global_position.z)
		fighter.set_move_direction(flat.normalized() if flat.length() > 0.05 else Vector3.ZERO)
		await get_tree().create_timer(0.1).timeout
		elapsed += 0.1
		replan -= 0.1
	fighter.set_move_direction(Vector3.ZERO)
	fighter.set_sprint_active(false)
	await get_tree().create_timer(0.4).timeout
	return elapsed

func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok: " + label)
	else:
		_failures += 1
		push_error("Stone Arena check failed: " + label)
