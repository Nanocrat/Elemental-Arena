extends Node3D
## Headless checks for the reworked Cinder Caldera (greybox stage): grounded, mirrored and spaced spawns,
## the lava (it burns, and one hop out lands on the bank), both terraces reachable by ramp and arch, the
## boundary, and the AI reaching a terrace without stepping in the lava.
## The parts don't depend on each other: `-- --part=ground`, `--part=lava`, `--part=paths` or `--part=ai` runs one alone.
## `-- --art` runs the checks on the finished look (hidden greybox plus the obsidian's own collision).

const DUEL: PackedScene = preload("res://scenes/arenas/duel_cinder.tscn")
const DUEL_ART: PackedScene = preload("res://scenes/arenas/duel_cinder_art.tscn")

var _failures: int = 0

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	MatchSettings.training_mode = false
	MatchSettings.game_mode = MatchSettings.GameMode.DUEL
	MatchSettings.start_new_match()
	var arena := (DUEL_ART if "--art" in OS.get_cmdline_user_args() else DUEL).instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	var caldera := arena.find_child("Cinder", true, false) as CinderCalderaBuilder
	caldera.eruption.set("_calm_for", INF)                     # the calm map; cinder_hazards_test covers eruptions
	var player := arena.get_node("Player") as CharacterMovement
	var ai := arena.get_node("AIFighter") as CharacterMovement
	var brain := ai.get_node("AIFighterBrain") as AIFighterBrain
	brain.active = false
	player.get_node("PlayerInput").set_process(false)
	await _wait(1.2)

	_check(caldera.lava.size() == 2, "there are two lava channels")
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			only = arg.trim_prefix("--part=")
	if only in ["", "ground"]:
		await _ground_checks(caldera, player, ai)
	if only in ["", "lava"]:
		await _lava_checks(caldera, player)
	if only in ["", "paths"]:
		await _path_checks(caldera, player)
	if only in ["", "ai"]:
		await _ai_checks(caldera, player, ai, brain)
	if _failures == 0:
		print("Cinder Caldera tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _ground_checks(caldera: CinderCalderaBuilder, player: CharacterMovement, ai: CharacterMovement) -> void:
	_check(caldera.markers("SPAWN_FFA_").size() == 8 and caldera.markers("SPAWN_TEAM_").size() == 6, "8 free-for-all and 6 team spawns")
	for index in 2:
		var spawn := caldera.spawn_position(index)
		var online: Vector3 = OnlineDuel.SPAWNS[2][index][0]
		_check(Vector2(spawn.x, spawn.z).distance_to(Vector2(online.x, online.z)) < 0.05, "duel spawn %d matches the online spawn" % (index + 1))
	for fighter: CharacterMovement in [player, ai]:
		_check(fighter.is_on_floor() and absf(fighter.global_position.y) < 0.6, "%s stands on the middle floor (y %.2f)" % [fighter.name, fighter.global_position.y])
	var space := get_world_3d().direct_space_state
	for prefix in ["SPAWN_", "VIEW_", "VENT_"]:
		for marker_name in caldera.markers(prefix):
			var at := caldera.marker(marker_name)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.5, at + Vector3.DOWN, 1))
			_check(not hit.is_empty() and absf((hit.position as Vector3).y - at.y) < 0.25 and not _in_lava(caldera, at), "%s is on open solid ground" % marker_name)
	var ffa := caldera.markers("SPAWN_FFA_")
	var closest := INF
	for i in range(ffa.size()):
		for j in range(i + 1, ffa.size()):
			closest = minf(closest, caldera.marker(ffa[i]).distance_to(caldera.marker(ffa[j])))
	_check(closest >= 15.0, "free-for-all spawns are at least 15 m apart (closest %.1f m)" % closest)
	for i in range(0, ffa.size(), 2):                          # so 2-4 players don't all start on one side
		var facing := caldera.marker(ffa[i]) + caldera.marker(ffa[i + 1])
		_check(Vector2(facing.x, facing.z).length() < 0.1, "%s and %s are opposite each other" % [ffa[i], ffa[i + 1]])
	for run: Array in [["the north cliff", Vector3(3.0, 1.0, -34.0), Vector3.FORWARD], ["the south cliff", Vector3(-3.0, 1.0, 34.0), Vector3.BACK],
			["the west cliff", Vector3(-34.0, 4.5, 0.0), Vector3.LEFT], ["the east cliff", Vector3(34.0, 4.5, 0.0), Vector3.RIGHT]]:
		await _drop(player, run[1])
		player.set_sprint_active(true)
		player.set_move_direction(run[2])
		for hop in 4:
			player.jump()
			await _wait(0.4)
		player.release_jump()
		player.set_move_direction(Vector3.ZERO)
		player.set_sprint_active(false)
		var at := player.global_position
		_check(Vector2(at.x, at.z).length() < 43.0 and at.y > -0.6, "%s keeps fighters in (at %s)" % [run[0], at.snapped(Vector3.ONE * 0.1)])

## Falls in at the start, the middle, the terrace side and the pool of both channels.
func _lava_checks(caldera: CinderCalderaBuilder, player: CharacterMovement) -> void:
	var health := HealthComponent.find_on(player)
	var worst := 0.0
	for channel in caldera.lava:
		for step: int in [6, 14, 18, 19, 20, 21, 27, 32, channel.course.size() - 1]:
			var on := channel.course[step]
			var to_bank := (channel.bank[step] - on).normalized()
			for side: float in [-0.7, 0.0]:
				var at := on + to_bank * side * channel.half_at(on)
				health.reset_to_full()
				player.global_position = Vector3(at.x, 0.2, at.y)
				player.velocity = Vector3.ZERO
				var inside := 0.0
				var touched := false
				var dry := 0.0
				while inside < 4.0 and dry < 0.4:
					await get_tree().physics_frame
					var wet := channel.contains(player.global_position)
					touched = touched or wet
					inside += get_physics_process_delta_time()
					dry = dry + get_physics_process_delta_time() if touched and not wet and player.is_on_floor() else 0.0
				worst = maxf(worst, inside)
				_check(touched and dry >= 0.4 and health.current_health < health.maximum_health,
						"%s burns at point %d (%.1f) and lets go in %.1f s (at %s)" % [channel.name, step, side, inside, player.global_position.snapped(Vector3.ONE * 0.1)])
	print("  slowest way out of the lava: %.1f s" % worst)

func _path_checks(caldera: CinderCalderaBuilder, player: CharacterMovement) -> void:
	await _navigation()
	var map := player.get_world_3d().navigation_map
	var centre := caldera.marker("VIEW_Middle")
	for prefix in ["VIEW_", "SPAWN_"]:
		for marker_name in caldera.markers(prefix):
			var target := caldera.marker(marker_name)
			var path := NavigationServer3D.map_get_path(map, centre, target, true)
			_check(marker_name == "VIEW_Middle" or (path.size() >= 2 and path[path.size() - 1].distance_to(target) < 1.2), "a walkable path reaches %s" % marker_name)
	await _drop(player, centre + Vector3.UP * 0.5)
	# Up by the arch, down by the ramp and back, on both sides.
	for tag: String in ["W", "E"]:
		var arch := caldera.marker("ARCH_" + tag)
		var inward := -signf(arch.x)
		var foot := Vector3(arch.x + inward * 6.5, 0.0, arch.z)
		var top := Vector3(arch.x - inward * 7.0, 3.5, arch.z + 2.5 * signf(arch.z))
		for goal: Array in [["the arch foot", foot], ["the terrace over the arch", top], ["VIEW_Overlook", caldera.marker("VIEW_Overlook_" + tag)],
				["VIEW_RampFoot", caldera.marker("VIEW_RampFoot_" + tag)], ["VIEW_Terrace", caldera.marker("VIEW_Terrace_" + tag)],
				["the arch foot", foot], ["VIEW_Fall", caldera.marker("VIEW_Fall_" + tag)], ["VIEW_PoolSide", caldera.marker("VIEW_PoolSide_" + tag)]]:
			var health := HealthComponent.find_on(player)
			health.reset_to_full()
			var seconds := await _walk_to(caldera, player, goal[1], 20.0)
			var error := player.global_position.distance_to(goal[1])
			_check(error < 1.5 and health.current_health >= health.maximum_health, "a fighter walks to %s (%s) unburnt in %.1f s (%.1f m off, at %s)" % [goal[0], tag, seconds, error, player.global_position.snapped(Vector3.ONE * 0.1)])

func _ai_checks(caldera: CinderCalderaBuilder, player: CharacterMovement, ai: CharacterMovement, brain: AIFighterBrain) -> void:
	await _navigation()
	for chase: Array in [["from its spawn", caldera.spawn_position(0), caldera.spawn_position(1)],
			["onto the west terrace", caldera.marker("VIEW_Terrace_W"), caldera.marker("VIEW_Middle")],
			["off the east terrace", caldera.marker("VIEW_Middle"), caldera.marker("VIEW_Terrace_E")]]:
		await _drop(player, chase[1] + Vector3.UP * 0.2)
		await _drop(ai, chase[2] + Vector3.UP * 0.2)
		HealthComponent.find_on(player).reset_to_full()
		var before := ai.global_position.distance_to(player.global_position)
		var burnt := 0
		var closest := before
		brain.active = true
		for frame in 480:
			await get_tree().physics_frame
			if _in_lava(caldera, ai.global_position):
				burnt += 1
			closest = minf(closest, ai.global_position.distance_to(player.global_position))
		brain.active = false
		ai.set_move_direction(Vector3.ZERO)
		_check(closest < before * 0.6, "the AI closes in %s (%.1f -> %.1f m)" % [chase[0], before, closest])
		_check(burnt == 0, "the AI stays out of the lava %s (%d frames in it)" % [chase[0], burnt])

func _in_lava(caldera: CinderCalderaBuilder, at: Vector3) -> bool:
	return caldera.lava.any(func(channel: LavaChannel) -> bool: return channel.contains(at))

func _navigation() -> void:
	var waited := 0.0
	while get_tree().get_first_node_in_group(&"navigation_ready") == null and waited < 30.0:
		await _wait(0.25)
		waited += 0.25
	await _wait(0.5)
	_check(waited < 30.0, "navigation bakes (%.1f s)" % waited)

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

func _drop(fighter: CharacterMovement, at: Vector3) -> void:
	fighter.set_move_direction(Vector3.ZERO)
	fighter.global_position = at
	fighter.velocity = Vector3.ZERO
	await _wait(0.8)

func _walk_to(caldera: CinderCalderaBuilder, fighter: CharacterMovement, target: Vector3, limit: float) -> float:
	var map := caldera.get_world_3d().navigation_map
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
		push_error("Cinder Caldera check failed: " + label)
