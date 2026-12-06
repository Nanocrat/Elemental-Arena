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
	_check(valley.find_child("Trunks", true, false) != null, "trees are built")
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
	brain.active = true
	var start_distance := ai.global_position.distance_to(player.global_position)
	await get_tree().create_timer(6.0).timeout
	var end_distance := ai.global_position.distance_to(player.global_position)
	print("  AI closed distance %.1fm -> %.1fm" % [start_distance, end_distance])
	_check(end_distance < start_distance - 8.0, "the AI makes its way toward the player")
	brain.active = false
	ai.set_move_direction(Vector3.ZERO)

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
	player.global_position = Vector3(0.0, valley.ground_height(0.0, 44.0) + 1.0, 44.0)
	player.set_move_direction(Vector3.BACK)
	player.set_sprint_active(true)
	for _i in range(6):
		player.jump()
		await get_tree().create_timer(0.5).timeout
	var radius := Vector2(player.global_position.x, player.global_position.z).length()
	print("  After running at the rim: radius %.1fm" % radius)
	_check(radius < valley.bowl_radius + 6.0, "the valley boundary keeps fighters in")

	if _failures == 0:
		print("Valley tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _check(condition: bool, description: String) -> void:
	if condition:
		print("  ok: %s" % description)
		return
	_failures += 1
	push_error("Valley check failed: %s" % description)
