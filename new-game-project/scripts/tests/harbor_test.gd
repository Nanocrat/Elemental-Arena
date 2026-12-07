extends Node3D
## Headless checks for Frostbound Harbour: build, grounding, open-water pools (Water benders
## skate, others wade), the quay stairs and ship ramps, navigation, the AI, and the boundary.

const HARBOR_DUEL: PackedScene = preload("res://scenes/arenas/duel_harbor.tscn")

var _failures: int = 0

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	MatchSettings.start_new_match()
	var started := Time.get_ticks_msec()
	var arena := HARBOR_DUEL.instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	var build_ms := Time.get_ticks_msec() - started
	print("  Harbour built in %d ms" % build_ms)
	var harbor := arena.get_node("HarborEnvironment/Harbor") as HarborBuilder
	var player := arena.get_node("Player") as CharacterMovement
	var ai := arena.get_node("AIFighter") as CharacterMovement
	var brain := ai.get_node("AIFighterBrain") as AIFighterBrain
	brain.active = false
	player.get_node("PlayerInput").set_process(false)
	var input := player.get_node("PlayerInput") as PlayerInput
	_check(build_ms < 4000, "the harbour builds in a reasonable time")
	await get_tree().create_timer(1.5).timeout
	for fighter in [player, ai]:
		var ground := harbor.ground_height(fighter.global_position.x, fighter.global_position.z)
		_check(absf(fighter.global_position.y - ground) < 0.6, "%s stands on the ice (y %.2f, ground %.2f)" % [fighter.name, fighter.global_position.y, ground])
	for node_name in ["Quay", "Town", "Lighthouse", "Ship0", "Ship1", "Snowfall", "Aurora0", "FrozenSea"]:
		_check(harbor.find_child(node_name, true, false) != null, "the harbour has its %s" % node_name)
	_check(harbor.find_children("PoolZone*", "", true, false).size() == HarborBuilder.POOLS.size(), "every pool has a water zone")

	# Pools: Water benders stand on the surface, everyone else wades (slowly).
	var pool := HarborBuilder.POOLS[0]
	var pool_point := Vector3(pool.x, HarborBuilder.WATER_Y + 1.5, pool.y)
	input._select_element(1)
	player.global_position = pool_point
	player.velocity = Vector3.ZERO
	await get_tree().create_timer(1.2).timeout
	print("  Water bender on a pool: y %.2f (surface %.2f)" % [player.global_position.y, HarborBuilder.WATER_Y])
	_check(player.is_on_floor() and player.global_position.y > HarborBuilder.WATER_Y - 0.2 and not player.is_wading(), "Water benders skate on the open water")
	input._select_element(0)
	player.global_position = pool_point
	player.velocity = Vector3.ZERO
	await get_tree().create_timer(1.5).timeout
	print("  Fire bender in a pool: y %.2f" % player.global_position.y)
	_check(player.global_position.y < HarborBuilder.WATER_Y - 0.3 and player.is_wading(), "other elements wade through the pools")

	# The quay stairs lead up onto the quay.
	var stairs_x: float = HarborBuilder.STAIRS_X[1]
	player.global_position = Vector3(stairs_x, 1.0, HarborBuilder.QUAY_FRONT + 6.0)
	player.velocity = Vector3.ZERO
	await get_tree().create_timer(0.4).timeout
	player.set_move_direction(Vector3.FORWARD)
	await get_tree().create_timer(3.0).timeout
	player.set_move_direction(Vector3.ZERO)
	print("  Up the quay stairs: y %.2f z %.1f" % [player.global_position.y, player.global_position.z])
	_check(player.global_position.y > HarborBuilder.QUAY_HEIGHT - 0.2 and player.global_position.z < HarborBuilder.QUAY_FRONT, "the stairs climb onto the quay")

	# The plank ramp leads up onto a frozen ship's deck.
	var ship := harbor.find_child("Ship0", true, false) as Node3D
	var ramp_foot := ship.global_transform * Vector3(2.3 + 5.6, 0.9, -1.5)
	var ramp_top := ship.global_transform * Vector3(0.0, 3.5, -1.5)
	player.global_position = ramp_foot + Vector3.UP * 0.5
	player.velocity = Vector3.ZERO
	await get_tree().create_timer(0.4).timeout
	var climb := ramp_top - ramp_foot
	player.set_move_direction(Vector3(climb.x, 0.0, climb.z).normalized())
	await get_tree().create_timer(1.6).timeout
	player.set_move_direction(Vector3.ZERO)
	print("  Up the ship ramp: y %.2f" % player.global_position.y)
	_check(player.global_position.y > 2.0, "the plank ramp climbs onto the ship's deck")

	# Navigation and the AI.
	player.global_position = harbor.spawn_position(0)
	player.velocity = Vector3.ZERO
	var waited := 0.0
	while get_tree().get_first_node_in_group(&"navigation_ready") == null and waited < 20.0:
		await get_tree().create_timer(0.25).timeout
		waited += 0.25
	_check(get_tree().get_first_node_in_group(&"navigation_ready") != null, "navigation mesh bakes")
	var map := ai.get_world_3d().navigation_map
	var path := NavigationServer3D.map_get_path(map, ai.global_position, player.global_position, true)
	_check(path.size() >= 2 and path[path.size() - 1].distance_to(player.global_position) < 2.0, "a walkable path joins the spawns (%d points)" % path.size())
	await get_tree().create_timer(0.3).timeout
	brain.active = true
	var start_distance := ai.global_position.distance_to(player.global_position)
	await get_tree().create_timer(7.0).timeout
	var end_distance := ai.global_position.distance_to(player.global_position)
	brain.active = false
	ai.set_move_direction(Vector3.ZERO)
	print("  AI closed distance %.1fm -> %.1fm" % [start_distance, end_distance])
	_check(end_distance < start_distance - 10.0, "the AI makes its way across the harbour toward the player")

	# Boundary: running out over the southern ice never leaves the arena.
	input._select_element(3)
	player.global_position = Vector3(0.0, harbor.ground_height(0.0, 26.0) + 1.0, 26.0)
	player.set_move_direction(Vector3.BACK)
	player.set_sprint_active(true)
	for _i in range(6):
		player.jump()
		await get_tree().create_timer(0.5).timeout
	print("  After running south: z %.1f" % player.global_position.z)
	_check(player.global_position.z < HarborBuilder.BOUNDS.end.y + 1.0, "the harbour boundary keeps fighters in")

	if _failures == 0:
		print("Harbour tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok: " + label)
	else:
		_failures += 1
		push_error("Harbour check failed: " + label)
