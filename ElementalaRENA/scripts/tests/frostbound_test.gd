extends Node3D
## Headless checks for the reworked Frostbound Harbour (layout and look): grounded, mirrored and spaced spawns, the
## boundary, the thin ice (flush, solid, and a basin under it that can be walked out of), every way up walked on
## both sides, paths that never need the thin ice, and the AI closing in on the floor, a deck, the quay and a sheet.
## The parts don't depend on each other: `-- --part=ground`, `--part=ice`, `--part=paths` or `--part=ai` runs one alone.
## `--rival=0..6` picks the AI's element (Fire if left out). `-- --art` runs the checks on the finished look (hidden
## greybox plus the collision of the ribs, crates and bollards).

const DUEL: PackedScene = preload("res://scenes/arenas/duel_frostbound.tscn")
const DUEL_ART: PackedScene = preload("res://scenes/arenas/duel_frostbound_art.tscn")
## Markers each group must have, so a check over an empty group can't pass.
const EXPECTED: Dictionary[String, int] = {"SPAWN_DUEL_": 2, "SPAWN_FFA_": 8, "SPAWN_TEAM_": 6, "VIEW_": 23, "CLIFF_": 10, "ANCHOR_": 2, "FLOE_": 6}

## The AI has arrived when it stands this near, on the same level: ranged fighters keep up to 10.5 m away.
const REACHED: float = 10.5

var _failures: int = 0
var _checks: int = 0
var _harbour: FrostboundHarbourBuilder

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	MatchSettings.training_mode = false
	MatchSettings.game_mode = MatchSettings.GameMode.DUEL
	MatchSettings.rival_element = 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rival="):
			MatchSettings.rival_element = int(arg.trim_prefix("--rival="))
	MatchSettings.start_new_match()
	var arena := (DUEL_ART if "--art" in OS.get_cmdline_user_args() else DUEL).instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	_harbour = arena.find_child("Frostbound", true, false) as FrostboundHarbourBuilder
	var player := arena.get_node("Player") as CharacterMovement
	var ai := arena.get_node("AIFighter") as CharacterMovement
	var brain := ai.get_node("AIFighterBrain") as AIFighterBrain
	brain.active = false
	player.get_node("PlayerInput").set_process(false)
	_harbour.stand_still()                                      # the hazards have a test of their own
	await _wait(1.2)

	for prefix in EXPECTED:
		_check(_harbour.markers(prefix).size() == EXPECTED[prefix], "%d %s markers" % [EXPECTED[prefix], prefix])
	_check(_harbour.thin_ice.size() == 4, "there are four thin sheets")
	var parts: Dictionary[String, Callable] = {"ground": _ground_checks.bind(player, ai), "ice": _ice_checks.bind(player),
		"paths": _path_checks.bind(player), "ai": _ai_checks.bind(player, ai, brain)}
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			only = arg.trim_prefix("--part=")
	_check(only == "" or parts.has(only), "the part asked for exists")
	for part in parts:
		if only in ["", part]:
			await parts[part].call()
	print("  %d checks, %d failed" % [_checks, _failures])
	if _failures == 0:
		print("Frostbound Harbour tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _ground_checks(player: CharacterMovement, ai: CharacterMovement) -> void:
	if _harbour.art != null:
		_art_checks()
	for index in 2:
		var spawn := _harbour.spawn_position(index)
		var online: Vector3 = OnlineDuel.SPAWNS[3][index][0]
		_check(Vector2(spawn.x, spawn.z).distance_to(Vector2(online.x, online.z)) < 0.05, "duel spawn %d matches the online spawn" % (index + 1))
	for fighter: CharacterMovement in [player, ai]:
		_check(fighter.is_on_floor() and absf(fighter.global_position.y) < 0.2, "%s stands on the ice (y %.2f)" % [fighter.name, fighter.global_position.y])
	var space := get_world_3d().direct_space_state
	var head := Vector3.UP * 1.2
	var sight := space.intersect_ray(PhysicsRayQueryParameters3D.create(_harbour.spawn_position(0) + head, _harbour.spawn_position(1) + head, 1, [player.get_rid(), ai.get_rid()]))
	_check(sight.is_empty(), "the duel spawns see each other")
	for prefix in ["SPAWN_", "VIEW_"]:
		for marker_name in _harbour.markers(prefix):
			var at := _harbour.marker(marker_name)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.8, at + Vector3.DOWN, 1, [player.get_rid(), ai.get_rid()]))
			_check(not hit.is_empty() and absf((hit.position as Vector3).y - at.y) < 0.1 and not _harbour.over_thin_ice(at, 0.5), "%s is on open solid ground" % marker_name)
			var partner := Vector3(-at.x, at.y, -at.z)
			_check(_harbour.markers(prefix).any(func(other: String) -> bool: return _harbour.marker(other).distance_to(partner) < 0.05), "%s has its opposite" % marker_name)
	var ffa := _harbour.markers("SPAWN_FFA_")
	var closest := INF
	for i in range(ffa.size()):
		for j in range(i + 1, ffa.size()):
			closest = minf(closest, _harbour.marker(ffa[i]).distance_to(_harbour.marker(ffa[j])))
	_check(closest >= 15.0 and closest < 100.0, "free-for-all spawns are at least 15 m apart (closest %.1f m)" % closest)
	for run: Array in [["the north cliff", Vector3(19.0, 0.5, -29.0), Vector3(0.36, 0.0, -0.93)], ["the south cliff", Vector3(-19.0, 0.5, 29.0), Vector3(-0.36, 0.0, 0.93)],
			["the west cliff", Vector3(-34.5, 0.5, -5.0), Vector3.LEFT], ["the east cliff", Vector3(34.5, 0.5, 5.0), Vector3.RIGHT],
			["the wall behind the quay", Vector3(-6.0, 3.0, -32.0), Vector3.FORWARD], ["the wall behind the breakwater", Vector3(6.0, 3.0, 32.0), Vector3.BACK]]:
		await _drop(player, run[1])
		player.set_sprint_active(true)
		player.set_move_direction(run[2])
		for hop in 4:
			player.jump()
			await _wait(0.4)
		player.release_jump()
		player.set_move_direction(Vector3.ZERO)
		player.set_sprint_active(false)
		await _wait(0.8)
		var at := player.global_position
		var inside := Geometry2D.is_point_in_polygon(Vector2(at.x, at.z), _harbour._course("CLIFF_"))
		_check(inside and at.y > -0.3 and at.y < 3.0, "%s keeps fighters in (at %s)" % [run[0], at.snapped(Vector3.ONE * 0.1)])

## What the hazards will move is a piece of its own, with its origin where it turns or sinks.
func _art_checks() -> void:
	for sheet in _harbour.thin_ice:
		var drawn := _harbour.art.piece("ART_ThinIce_" + sheet)
		_check(drawn != null and drawn.global_position.distance_to(_harbour.sheet_centre(sheet)) < 0.05, "thin sheet %s is drawn where it is solid" % sheet)
	for half in ["1", "2"]:
		var hangs := _harbour.marker("ANCHOR_0" + half)
		var anchor := _harbour.art.piece("ART_Anchor_" + half)
		var boom := _harbour.art.piece("ART_Boom_" + half)
		_check(anchor != null and Vector2(anchor.global_position.x - hangs.x, anchor.global_position.z - hangs.z).length() < 0.05 and anchor.global_position.y > hangs.y + 6.0, "anchor %s turns about the top of its chain" % half)
		_check(boom != null and boom.global_position.distance_to(anchor.global_position) < 9.0, "boom %s turns about its mast" % half)
	_check(_harbour.art.piece("ART_Beam") != null, "the lighthouse beam is a piece of its own")

func _ice_checks(player: CharacterMovement) -> void:
	for sheet in _harbour.thin_ice:
		var centre := _harbour.sheet_centre(sheet)
		var radii := _harbour.sheet_radii(sheet)
		# Solid and flush: a sprint right across never dips, hops or stops.
		await _drop(player, centre + Vector3(0.0, 0.3, -radii.y - 2.0))
		var low := INF
		var high := -INF
		player.set_sprint_active(true)
		player.set_move_direction(Vector3.BACK)
		var elapsed := 0.0
		while elapsed < 3.0 and player.global_position.z < centre.z + radii.y + 1.0:
			await get_tree().physics_frame
			elapsed += get_physics_process_delta_time()
			low = minf(low, player.global_position.y)
			high = maxf(high, player.global_position.y)
		player.set_move_direction(Vector3.ZERO)
		_check(elapsed < 3.0 and low > -0.1 and high < 0.1, "thin ice %s is flush and solid (crossed in %.1f s, y %.2f to %.2f)" % [sheet, elapsed, low, high])
		# Sheet gone: a basin to stand in, with a way out on every side without a jump.
		var body := _harbour.thin_ice[sheet].find_children("*", "StaticBody3D", true, false)[0] as StaticBody3D
		body.collision_layer = 0
		for way: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
			await _drop(player, centre + Vector3.UP * 0.3)
			var bottom := player.global_position.y
			player.set_sprint_active(false)
			player.set_move_direction(way)
			elapsed = 0.0
			while elapsed < 4.0 and _harbour.over_thin_ice(player.global_position, 0.3):
				await get_tree().physics_frame
				elapsed += get_physics_process_delta_time()
			player.set_move_direction(Vector3.ZERO)
			_check(absf(bottom + 1.2) < 0.15 and elapsed < 4.0 and player.global_position.y > -0.1,
					"without the ice, %s is %.2f m deep and walked out of toward %s in %.1f s" % [sheet, -bottom, way, elapsed])
		body.collision_layer = 1

func _path_checks(player: CharacterMovement) -> void:
	await _navigation()
	var map := player.get_world_3d().navigation_map
	var centre := _harbour.marker("VIEW_Middle")
	for sheet in _harbour.thin_ice:
		var at := _harbour.sheet_centre(sheet)
		var nearest := NavigationServer3D.map_get_closest_point(map, at)
		var short := minf(_harbour.sheet_radii(sheet).x, _harbour.sheet_radii(sheet).y)
		_check(Vector2(nearest.x - at.x, nearest.z - at.z).length() > short - 0.3, "the path map leaves out thin ice %s (nearest %.1f m from its middle)" % [sheet, nearest.distance_to(at)])
	for prefix in ["VIEW_", "SPAWN_"]:
		for marker_name in _harbour.markers(prefix):
			if marker_name == "VIEW_Middle":
				continue
			var target := _harbour.marker(marker_name)
			var path := NavigationServer3D.map_get_path(map, centre, target, true)
			var dry := path.size() >= 2
			for i in range(path.size() - 1):
				for step in 21:
					dry = dry and not _harbour.over_thin_ice(path[i].lerp(path[i + 1], step / 20.0), -0.2)
			_check(dry and path[path.size() - 1].distance_to(target) < 1.2, "a path off the thin ice reaches %s" % marker_name)
	# Every way up, there and back, on both sides: straight lines, no jumps.
	for tag: String in ["E", "W"]:
		for route: Array in [["the snapped deck", ["DeckFoot", "DeckKnee", "Deck"]], ["the gangplank", ["PlankFoot", "PlankTop", "Deck"]],
				["the quay stairs", ["StairsFoot", "StairsTop", "Quay"]], ["the quay ramp", ["RampFoot", "RampTop", "Quay"]]]:
			var stops: Array = route[1]
			var back := stops.duplicate()
			back.reverse()
			await _drop(player, _harbour.marker("VIEW_%s_%s" % [stops[0], tag]) + Vector3.UP * 0.3)
			for leg: Array in [["up", stops], ["down", back]]:
				var seconds := 0.0
				for stop: String in leg[1]:
					seconds += await _walk_straight(player, _harbour.marker("VIEW_%s_%s" % [stop, tag]))
				var goal := _harbour.marker("VIEW_%s_%s" % [leg[1][-1], tag])
				var error := player.global_position.distance_to(goal)
				_check(error < 1.0, "a fighter walks %s %s (%s) in %.1f s (%.1f m off, at %s)" % [leg[0], route[0], tag, seconds, error, player.global_position.snapped(Vector3.ONE * 0.1)])

func _ai_checks(player: CharacterMovement, ai: CharacterMovement, brain: AIFighterBrain) -> void:
	await _navigation()
	var middle := _harbour.marker("VIEW_Middle")
	for chase: Array in [["to the far spawn", _harbour.spawn_position(0), _harbour.spawn_position(1)],
			["up onto the east deck", _harbour.marker("VIEW_Deck_E"), middle], ["down off the west deck to the middle", middle, _harbour.marker("VIEW_Deck_W")],
			["up onto the quay", _harbour.marker("VIEW_Quay_E"), Vector3(0.0, 0.0, -14.0)], ["onto thin ice", _harbour.sheet_centre("A_1"), middle]]:
		# A move the AI began in the last chase (Steel's lasso, a leap) may still be pulling at either of them.
		var placed := false
		for attempt in 4:
			if not placed:
				await _drop(player, chase[1] + Vector3.UP * 0.2)
				await _drop(ai, chase[2] + Vector3.UP * 0.2)
				placed = player.global_position.distance_to(chase[1]) < 0.5 and ai.global_position.distance_to(chase[2]) < 0.5
		_check(placed, "both stand where the chase starts (AI is %s)" % ValleyHazard.element_of(ai))
		var stand := player.global_position
		var before := ai.global_position.distance_to(stand)
		var seconds := 0.0
		var there := false
		brain.active = true
		while seconds < 12.0 and not there:
			await get_tree().physics_frame
			seconds += get_physics_process_delta_time()
			# A ranged hit may knock the player off the ledge: once they have landed, put them back.
			HealthComponent.find_on(player).reset_to_full()
			if player.is_on_floor() and player.global_position.distance_to(stand) > 1.0:
				player.global_position = stand
			there = ai.is_on_floor() and absf(ai.global_position.y - stand.y) < 0.6 and ai.global_position.distance_to(stand) < REACHED
		brain.active = false
		ai.set_move_direction(Vector3.ZERO)
		_check(before > REACHED * 1.5 and there, "the AI gets %s (%.1f m away, there in %.1f s, at %s)" % [chase[0], before, seconds, ai.global_position.snapped(Vector3.ONE * 0.1)])

func _navigation() -> void:
	var waited := 0.0
	while get_tree().get_first_node_in_group(&"navigation_ready") == null and waited < 30.0:
		await _wait(0.25)
		waited += 0.25
	await _wait(0.5)
	_check(waited < 30.0, "navigation bakes (%.1f s)" % waited)

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

## Puts a fighter down and lets them settle; again if a dash or knockback was still carrying them.
func _drop(fighter: CharacterMovement, at: Vector3) -> void:
	for attempt in 5:
		fighter.set_move_direction(Vector3.ZERO)
		fighter.global_position = at
		fighter.velocity = Vector3.ZERO
		await _wait(0.6)
		if Vector2(fighter.global_position.x - at.x, fighter.global_position.z - at.z).length() < 0.3 and fighter.is_on_floor():
			return

## Walks straight at a point, no path and no jumps; returns the seconds it took (5 at most).
func _walk_straight(fighter: CharacterMovement, target: Vector3) -> float:
	var elapsed := 0.0
	fighter.set_sprint_active(false)
	while elapsed < 5.0:
		var flat := Vector3(target.x - fighter.global_position.x, 0.0, target.z - fighter.global_position.z)
		if flat.length() < 0.4:
			break
		fighter.set_move_direction(flat.normalized())
		await get_tree().physics_frame
		elapsed += get_physics_process_delta_time()
	fighter.set_move_direction(Vector3.ZERO)
	await _wait(0.15)
	return elapsed

func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("  ok: " + label)
	else:
		_failures += 1
		push_error("Frostbound Harbour check failed: " + label)
