extends Node3D
## Headless checks for the reworked Verdant Valley (greybox stage): grounded spawns, spacing, wading and
## Water walking on the river, dry crossings, both high grounds reachable on foot, the boundary (river
## gorge included) and the AI closing in.
## `-- --art` runs the same checks on the finished look (hidden greybox plus the oak's own collision).
## The two halves don't depend on each other: `-- --part=ground` or `-- --part=paths` runs one alone.

const DUEL: PackedScene = preload("res://scenes/arenas/duel_verdant.tscn")
const DUEL_ART: PackedScene = preload("res://scenes/arenas/duel_verdant_art.tscn")

var _failures: int = 0

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	MatchSettings.training_mode = false
	MatchSettings.game_mode = MatchSettings.GameMode.DUEL
	MatchSettings.start_new_match()
	var art := "--art" in OS.get_cmdline_user_args()
	var arena := (DUEL_ART if art else DUEL).instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	var valley := arena.get_node("VerdantArtEnvironment/Verdant" if art else "VerdantEnvironment/Verdant") as VerdantValleyBuilder
	var player := arena.get_node("Player") as CharacterMovement
	var ai := arena.get_node("AIFighter") as CharacterMovement
	var brain := ai.get_node("AIFighterBrain") as AIFighterBrain
	brain.active = false
	player.get_node("PlayerInput").set_process(false)
	await _wait(1.2)

	var args := OS.get_cmdline_user_args()
	if not "--part=paths" in args:
		await _ground_checks(valley, player, ai)
	if not "--part=ground" in args:
		await _path_checks(valley, player, ai, brain)
	if _failures == 0:
		print("Verdant Valley tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _ground_checks(valley: VerdantValleyBuilder, player: CharacterMovement, ai: CharacterMovement) -> void:
	_check(valley.markers("SPAWN_FFA_").size() == 8 and valley.markers("SPAWN_TEAM_").size() == 6, "8 free-for-all and 6 team spawns")
	for index in 2:
		var spawn := valley.spawn_position(index)
		var online: Vector3 = OnlineDuel.SPAWNS[0][index][0]
		_check(Vector2(spawn.x, spawn.z).distance_to(Vector2(online.x, online.z)) < 0.05, "duel spawn %d matches the online spawn" % (index + 1))
	for fighter: CharacterMovement in [player, ai]:
		_check(fighter.is_on_floor() and absf(fighter.global_position.y) < 0.6, "%s stands on the meadow (y %.2f)" % [fighter.name, fighter.global_position.y])
	var space := get_world_3d().direct_space_state
	for prefix in ["SPAWN_", "VIEW_"]:
		for marker_name in valley.markers(prefix):
			var at := valley.marker(marker_name)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.5, at + Vector3.DOWN, 1))
			_check(not hit.is_empty() and absf((hit.position as Vector3).y - at.y) < 0.25, "%s is on open solid ground" % marker_name)
	var ffa := valley.markers("SPAWN_FFA_")
	var closest := INF
	for i in range(ffa.size()):
		for j in range(i + 1, ffa.size()):
			closest = minf(closest, valley.marker(ffa[i]).distance_to(valley.marker(ffa[j])))
	_check(closest >= 15.0, "free-for-all spawns are at least 15 m apart (closest %.1f m)" % closest)

	# River: Water benders stand on it, others wade; the banks are dry; the stones and the log cross it.
	var input := player.get_node("PlayerInput") as PlayerInput
	var mid := valley.marker("RIVER_13")
	input._select_element(1)
	await _drop(player, mid + Vector3.UP * 2.0)
	_check(player.is_on_floor() and player.global_position.y > mid.y - 0.2 and not player.is_wading(), "Water stands on the river (y %.2f)" % player.global_position.y)
	input._select_element(0)
	for river_point in ["RIVER_01", "RIVER_13", "RIVER_20"]:
		await _drop(player, valley.marker(river_point) + Vector3.UP * 2.0)
		_check(player.is_wading() and player.is_on_floor(), "others wade at %s (y %.2f)" % [river_point, player.global_position.y])
	await _drop(player, valley.marker("VIEW_WestBank") + Vector3.UP)
	_check(not player.is_wading(), "the river bank is dry")
	await _drop(player, valley.marker("VIEW_Log") + Vector3.UP)
	_check(not player.is_wading() and player.global_position.y > 0.5, "the log carries a fighter over the river")

	# Boundary: the gorge, the pool's cliff and the east cliff all hold.
	for run: Array in [["the river gorge", Vector3(-20.0, 0.5, 31.0), Vector3(-0.1, 0, 1)], ["the north cliff", Vector3(6.0, 1.0, -36.0), Vector3.FORWARD],
			["the east cliff", Vector3(30.0, 1.0, 3.0), Vector3.RIGHT]]:
		await _drop(player, run[1])
		player.set_sprint_active(true)
		player.set_move_direction((run[2] as Vector3).normalized())
		for hop in 4:
			player.jump()
			await _wait(0.4)
		player.release_jump()
		player.set_move_direction(Vector3.ZERO)
		player.set_sprint_active(false)
		var at := player.global_position
		_check(Vector2(at.x, at.z).length() < 43.0 and at.y > -3.0, "%s keeps fighters in (at %s)" % [run[0], at.snapped(Vector3.ONE * 0.1)])

## Paths to everything, then a walk over both high grounds and the log, then the AI's approach.
func _path_checks(valley: VerdantValleyBuilder, player: CharacterMovement, ai: CharacterMovement, brain: AIFighterBrain) -> void:
	var waited := 0.0
	while get_tree().get_first_node_in_group(&"navigation_ready") == null and waited < 30.0:
		await _wait(0.25)
		waited += 0.25
	await _wait(0.5)
	_check(waited < 30.0, "navigation bakes (%.1f s)" % waited)
	var map := player.get_world_3d().navigation_map
	var centre := valley.marker("VIEW_Meadow")
	for prefix in ["VIEW_", "SPAWN_"]:
		for marker_name in valley.markers(prefix):
			var target := valley.marker(marker_name)
			var path := NavigationServer3D.map_get_path(map, centre, target, true)
			_check(path.size() >= 2 and path[path.size() - 1].distance_to(target) < 1.2, "a walkable path reaches %s" % marker_name)
	ai.global_position = Vector3(3.0, 0.5, -30.0)
	await _drop(player, centre + Vector3.UP * 0.5)
	for goal in ["VIEW_Tree", "VIEW_Root_N", "VIEW_Tree", "VIEW_Root_S", "VIEW_Log", "VIEW_Shelf", "VIEW_WestBank", "VIEW_Pool",
			"VIEW_Shelf", "VIEW_Meadow", "VIEW_Tree", "SPAWN_FFA_03", "VIEW_Tree"]:
		var target := valley.marker(goal)
		var seconds := await _walk_to(player, target, 20.0)
		var error := player.global_position.distance_to(target)
		_check(error < 1.5, "a fighter walks to %s in %.1f s (%.1f m off, at %s)" % [goal, seconds, error, player.global_position.snapped(Vector3.ONE * 0.1)])

	player.global_position = valley.spawn_position(0)
	ai.global_position = valley.spawn_position(1)
	player.velocity = Vector3.ZERO
	ai.velocity = Vector3.ZERO
	await _wait(0.4)
	brain.active = true
	await _wait(5.0)
	brain.active = false
	var gap := ai.global_position.distance_to(player.global_position)
	_check(gap < 30.0, "the AI closes in (44 -> %.1f m)" % gap)

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

func _drop(fighter: CharacterMovement, at: Vector3) -> void:
	fighter.set_move_direction(Vector3.ZERO)
	fighter.global_position = at
	fighter.velocity = Vector3.ZERO
	await _wait(1.0)

func _walk_to(fighter: CharacterMovement, target: Vector3, limit: float) -> float:
	var map := fighter.get_world_3d().navigation_map
	var elapsed := 0.0
	fighter.set_sprint_active(true)
	while elapsed < limit and fighter.global_position.distance_to(target) >= 0.8:
		var path := NavigationServer3D.map_get_path(map, fighter.global_position, target, true)
		var next := 1
		while next < path.size() - 1 and Vector2(path[next].x - fighter.global_position.x, path[next].z - fighter.global_position.z).length() < 0.6:
			next += 1
		var aim := path[mini(next, path.size() - 1)] if path.size() > 1 else target
		var flat := Vector3(aim.x - fighter.global_position.x, 0.0, aim.z - fighter.global_position.z)
		fighter.set_move_direction(flat.normalized() if flat.length() > 0.05 else Vector3.ZERO)
		await _wait(0.1)
		elapsed += 0.1
	fighter.set_move_direction(Vector3.ZERO)
	fighter.set_sprint_active(false)
	await _wait(0.2)
	return elapsed

func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok: " + label)
	else:
		_failures += 1
		push_error("Verdant Valley check failed: " + label)
