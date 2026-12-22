extends Node3D
## Headless checks for the Grand Dojo greybox: build time, markers (spawns, hazards, gong, racks),
## grounding, the 1v1 boundary around the central hall, the AI closing in, and, with the whole map
## open (FULL), a fighter walking on its own feet to every level: the gallery, both training
## halls, the kamiza and the courtyard.

const DOJO_DUEL: PackedScene = preload("res://scenes/arenas/duel_dojo_v2.tscn")

var _failures: int = 0

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	MatchSettings.start_new_match()
	await _central_checks()
	await _full_checks()
	if _failures == 0:
		print("Dojo tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _spawn_arena(area: DojoBuilder.PlayArea) -> Node3D:
	var arena := DOJO_DUEL.instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	(arena.get_node("DojoEnvironment/Dojo") as DojoBuilder).play_area = area
	add_child(arena)
	var brain := arena.get_node("AIFighter/AIFighterBrain") as AIFighterBrain
	brain.active = false
	arena.get_node("Player/PlayerInput").set_process(false)
	return arena

func _wait_for_navigation() -> bool:
	var waited := 0.0
	while get_tree().get_first_node_in_group(&"navigation_ready") == null and waited < 30.0:
		await get_tree().create_timer(0.25).timeout
		waited += 0.25
	# A finished bake reaches the navigation map on a later physics frame; wait for the map to update.
	var map := get_world_3d().navigation_map
	var iteration := NavigationServer3D.map_get_iteration_id(map)
	var frames := 0
	while NavigationServer3D.map_get_iteration_id(map) == iteration and frames < 30:
		await get_tree().physics_frame
		frames += 1
	return get_tree().get_first_node_in_group(&"navigation_ready") != null

# --- 1v1 (central hall) -----------------------------------------------------------------

func _central_checks() -> void:
	var started := Time.get_ticks_msec()
	var arena := _spawn_arena(DojoBuilder.PlayArea.CENTRAL)
	var build_ms := Time.get_ticks_msec() - started
	print("  Dojo built in %d ms" % build_ms)
	_check(build_ms < 4000, "the dojo builds in a reasonable time")
	var dojo := arena.get_node("DojoEnvironment/Dojo") as DojoBuilder
	var player := arena.get_node("Player") as CharacterMovement
	var ai := arena.get_node("AIFighter") as CharacterMovement

	_check(dojo.markers("SPAWN_FFA_").size() == 8, "8 free-for-all spawns")
	_check(dojo.markers("SPAWN_TEAM_A_").size() == 3 and dojo.markers("SPAWN_TEAM_B_").size() == 3, "3 spawns per team")
	_check(dojo.markers("HAZARD_Brazier_").size() == 6, "6 brazier hazard markers")
	_check(dojo.marker("INTERACT_Gong_01") != Vector3.INF, "the gong marker is on the altar")
	_check(dojo.find_children("GB_Break_Rack_*", "", true, false).size() == 4, "4 breakable racks in the training halls")
	# The art draws the map; the greybox only collides.
	var art := dojo.find_child("Art", true, false)
	_check(art != null and art.find_child("ART_Walls", true, false) != null and art.find_child("ART_Roof", true, false) != null,
		"the dojo art (walls, roof) is loaded")
	var greybox_visible := 0
	for node in dojo.find_child("Greybox", true, false).find_children("*", "MeshInstance3D", true, false):
		greybox_visible += 1 if (node as MeshInstance3D).visible else 0
	_check(greybox_visible == 0, "the greybox blocks are hidden (collision only)")
	_check(art != null and art.find_child("DecoCollision", true, false) != null, "reachable decoration has collision")

	await get_tree().create_timer(1.5).timeout
	for fighter: CharacterMovement in [player, ai]:
		_check(absf(fighter.global_position.y) < 0.3 and fighter.is_on_floor(),
			"%s stands on the fighting floor (y %.2f)" % [fighter.name, fighter.global_position.y])

	# Every spawn and probe sits on solid ground: a ray down from 1.5 m above lands on it.
	var space := get_world_3d().direct_space_state
	for prefix in ["SPAWN_", "VIEW_"]:
		for marker_name in dojo.markers(prefix):
			var at := dojo.marker(marker_name)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.5, at + Vector3.DOWN * 1.0))
			_check(not hit.is_empty() and absf((hit.position as Vector3).y - at.y) < 0.15, "%s is on solid ground" % marker_name)

	# FFA spawns are spread out.
	var ffa := dojo.markers("SPAWN_FFA_")
	var closest := INF
	for i in range(ffa.size()):
		for j in range(i + 1, ffa.size()):
			closest = minf(closest, dojo.marker(ffa[i]).distance_to(dojo.marker(ffa[j])))
	_check(closest >= 15.0, "free-for-all spawns are at least 15 m apart (closest %.1f m)" % closest)

	# 1v1 boundary: sprinting out through an east hall door stops at the hall wall line.
	player.global_position = Vector3(29.0, 0.1, 0.0)
	player.velocity = Vector3.ZERO
	player.set_sprint_active(true)
	player.set_move_direction(Vector3.RIGHT)
	await get_tree().create_timer(2.5).timeout
	player.set_move_direction(Vector3.ZERO)
	print("  Ran at the east door: x %.1f" % player.global_position.x)
	_check(player.global_position.x < DojoV2Builder.HALL_BOUNDS.end.x + 0.5, "1v1 boundary keeps fighters out of the training halls")
	player.global_position = Vector3(0.0, 0.1, 27.0)
	player.velocity = Vector3.ZERO
	player.set_move_direction(Vector3.BACK)
	await get_tree().create_timer(2.5).timeout
	player.set_move_direction(Vector3.ZERO)
	print("  Ran at the main door: z %.1f" % player.global_position.z)
	_check(player.global_position.z < DojoV2Builder.HALL_BOUNDS.end.y + 0.5, "1v1 boundary keeps fighters out of the courtyard")

	await _interactive_checks(dojo, player, ai)

	# The AI comes for the player across the floor.
	_check(await _wait_for_navigation(), "navigation mesh bakes")
	player.global_position = dojo.spawn_position(0)
	ai.global_position = dojo.spawn_position(1)
	player.velocity = Vector3.ZERO
	ai.velocity = Vector3.ZERO
	await get_tree().create_timer(0.5).timeout
	var brain := ai.get_node("AIFighterBrain") as AIFighterBrain
	var start_distance := ai.global_position.distance_to(player.global_position)
	brain.active = true
	await get_tree().create_timer(6.0).timeout
	brain.active = false
	ai.set_move_direction(Vector3.ZERO)
	var end_distance := ai.global_position.distance_to(player.global_position)
	print("  AI closed distance %.1fm -> %.1fm" % [start_distance, end_distance])
	_check(end_distance < start_distance - 10.0, "the AI closes in across the dojo floor")
	arena.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

## Braziers burn and push, racks break (and charge no ultimate), the gong rings a shockwave.
func _interactive_checks(dojo: DojoBuilder, player: CharacterMovement, ai: CharacterMovement) -> void:
	var player_health := HealthComponent.find_on(player)
	var ai_health := HealthComponent.find_on(ai)
	_check(dojo.find_children("HAZARD_Brazier_*", "DojoBrazier", true, false).size() == 6, "a fire zone at every brazier")

	# Brazier: step against its side.
	var brazier := dojo.marker("HAZARD_Brazier_01")
	player.global_position = brazier + Vector3(1.0, 0.1, 0.0)
	player.velocity = Vector3.ZERO
	player.set_move_direction(Vector3.LEFT)
	var before := player_health.current_health
	await get_tree().create_timer(0.6).timeout
	player.set_move_direction(Vector3.ZERO)
	var burned := before - player_health.current_health
	var moved_off := Vector2(player.global_position.x - brazier.x, player.global_position.z - brazier.z).length()
	print("  Brazier: -%.1f health, pushed to %.1f m" % [burned, moved_off])
	_check(burned > 0.0, "touching a brazier burns")
	_check(moved_off > DojoBrazier.RADIUS, "the brazier throws the fighter off its flames")
	await get_tree().create_timer(1.6).timeout  # let the burn run out
	player_health.reset_to_full()

	# Rack: hits break it; its collision goes; hitting it charges no ultimate.
	var rack := dojo.find_children("GB_Break_Rack_01", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var abilities := player.get_node("AbilityController") as AbilityController
	var charge := abilities.ultimate_charge
	DamageService.apply_hit(rack, 25.0, player, Vector3.RIGHT, 5.0, 0.0, 0.0)
	_check(not (rack.get_node("Breakable") as DojoBreakable).broken and is_equal_approx(abilities.ultimate_charge, charge),
		"a rack takes a hit without charging the ultimate")
	DamageService.apply_hit(rack, 25.0, player, Vector3.RIGHT, 5.0, 0.0, 0.0)
	await get_tree().process_frame
	var body := rack.find_children("*", "StaticBody3D", true, false)[0] as StaticBody3D
	_check(body.collision_layer == 0, "a rack breaks after enough hits and stops blocking")
	var breakable := rack.get_node("Breakable") as DojoBreakable
	_check(breakable.art != null and not breakable.art.visible and breakable.broken_art != null and breakable.broken_art.visible,
		"the rack's art swaps to the broken rack")

	# Gong: strike it with the rival nearby; the rival is thrown back, the striker isn't, then it rests.
	var gong := dojo.get_node("Interactives/Gong") as DojoGong
	player.global_position = gong.global_position + Vector3(-1.0, 0.1, 2.0)
	ai.global_position = gong.global_position + Vector3(3.0, 0.1, 4.0)
	for fighter: CharacterMovement in [player, ai]:
		fighter.velocity = Vector3.ZERO
	await get_tree().create_timer(0.3).timeout
	var ai_before := ai_health.current_health
	var player_before := player_health.current_health
	var ai_start := ai.global_position
	DamageService.apply_hit(gong, 8.0, player, Vector3.FORWARD, 0.0, 0.0, 0.0)
	await get_tree().create_timer(0.5).timeout
	var thrown := Vector2(ai.global_position.x - ai_start.x, ai.global_position.z - ai_start.z).length()
	print("  Gong: rival -%.1f health, thrown %.1f m" % [ai_before - ai_health.current_health, thrown])
	_check(ai_health.current_health < ai_before and thrown > 1.5, "the gong's shockwave hits and throws back the rival")
	_check(is_equal_approx(player_health.current_health, player_before), "the striker is spared by the shockwave")
	_check(not gong.is_ready_to_ring(), "the gong rests after ringing")
	ai_before = ai_health.current_health
	DamageService.apply_hit(gong, 8.0, player, Vector3.FORWARD, 0.0, 0.0, 0.0)
	await get_tree().process_frame
	_check(is_equal_approx(ai_health.current_health, ai_before), "a second strike during the rest does nothing")
	player_health.reset_to_full()
	ai_health.reset_to_full()

# --- Whole map (FFA / teams) -----------------------------------------------------------

func _full_checks() -> void:
	var arena := _spawn_arena(DojoBuilder.PlayArea.FULL)
	var dojo := arena.get_node("DojoEnvironment/Dojo") as DojoBuilder
	var player := arena.get_node("Player") as CharacterMovement
	var ai := arena.get_node("AIFighter") as CharacterMovement
	ai.global_position = Vector3(-60.0, -1.0, 80.0)  # out of the way, on the outer ground
	_check(await _wait_for_navigation(), "navigation mesh bakes with the whole map open")
	var map := player.get_world_3d().navigation_map
	var centre := dojo.marker("VIEW_Floor_Centre")

	# Navigation reaches every probe and spawn from the centre.
	for prefix in ["VIEW_", "SPAWN_"]:
		for marker_name in dojo.markers(prefix):
			var target := dojo.marker(marker_name)
			var path := NavigationServer3D.map_get_path(map, centre, target, true)
			var reached := path.size() >= 2 and path[path.size() - 1].distance_to(target) < 1.2
			_check(reached, "a walkable path reaches %s" % marker_name)

	# A fighter walks there for real (stairs, landings, doors), one goal after another.
	player.global_position = centre + Vector3(0.0, 0.1, 0.0)
	player.velocity = Vector3.ZERO
	for goal in ["VIEW_Gallery_East", "VIEW_Gallery_South", "VIEW_Gallery_West", "VIEW_Hall_West", "VIEW_Courtyard",
			"VIEW_Pond", "VIEW_Gate_Path", "VIEW_Overlook", "VIEW_Courtyard", "VIEW_Hall_East", "VIEW_Dais"]:
		var target := dojo.marker(goal)
		var seconds := await _walk_to(player, target, 30.0)
		var error := player.global_position.distance_to(target)
		print("  Walked to %s in %.1f s (%.1f m off, y %.2f)" % [goal, seconds, error, player.global_position.y])
		_check(error < 1.5 and absf(player.global_position.y - target.y) < 0.4, "a fighter walks to %s" % goal)
	arena.queue_free()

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
		push_error("Dojo check failed: " + label)
