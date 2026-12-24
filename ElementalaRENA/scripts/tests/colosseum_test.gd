extends Node3D
## Headless checks for the Hollow Colosseum (second Stone Arena rework): spawns, roof and boundary, the
## moving floor (every layout, lifting fighters, stones that break and regrow while it moves), walkable
## paths in every layout and the AI closing in.
## `-- --art` runs the same checks on the finished look. The parts don't depend on each other:
## `-- --part=ground|floor|paths|braziers|elements|life` runs one alone (life needs `--art`).

const L = ColosseumFloor.Layout

var _failures: int = 0
var _hall: ColosseumBuilder
var _player: CharacterMovement
var _ai: CharacterMovement

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	MatchSettings.training_mode = false
	MatchSettings.game_mode = MatchSettings.GameMode.DUEL
	MatchSettings.start_new_match()
	var args := OS.get_cmdline_user_args()
	var art := "--art" in args
	var arena := (load("res://scenes/arenas/duel_colosseum%s.tscn" % ("_art" if art else "")) as PackedScene).instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	_hall = arena.find_child("Colosseum", true, false) as ColosseumBuilder
	_player = arena.get_node("Player") as CharacterMovement
	_ai = arena.get_node("AIFighter") as CharacterMovement
	(_ai.get_node("AIFighterBrain") as AIFighterBrain).active = false
	_player.get_node("PlayerInput").set_process(false)
	_hall.moving_floor._calm_for = INF                       # the checks call the changes themselves
	await _wait(1.0)
	var part := ""
	for arg in args:
		part = arg.trim_prefix("--part=") if arg.begins_with("--part=") else part
	if part in ["", "ground"]:
		await _ground_checks()
		if art:
			await _art_checks()
	if part in ["", "floor"]:
		await _floor_checks()
	if part in ["", "paths"]:
		await _path_checks()
	if part in ["", "braziers"]:
		await _brazier_checks()
	if part in ["", "elements"]:
		await _element_checks()
	if part in ["", "life"] and art:
		await _life_checks()
	if _failures == 0:
		print("Hollow Colosseum tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _ground_checks() -> void:
	_check(_hall.markers("SPAWN_FFA_").size() == 8 and _hall.markers("SPAWN_TEAM_").size() == 6, "8 free-for-all and 6 team spawns")
	for index in 2:
		var spawn := _hall.spawn_position(index)
		_check(spawn.distance_to(OnlineDuel.SPAWNS[1][index][0]) < 0.1, "duel spawn %d matches the online spawn" % (index + 1))
	for fighter: CharacterMovement in [_player, _ai]:
		_check(fighter.is_on_floor() and absf(fighter.global_position.y) < 0.2, "%s stands on the floor" % fighter.name)
	_check(_hall.markers("HAZARD_Brazier_").size() == 4 and _hall.markers("GIANT_").size() == 4, "4 brazier hooks and 4 giants")
	var space := get_world_3d().direct_space_state
	for where: L in L.values():
		_hall.moving_floor.set_layout(where)
		await _wait(0.1)
		for prefix in ["SPAWN_", "VIEW_"]:
			for marker_name in _hall.markers(prefix):
				var at := _hall.marker(marker_name)
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.0, at + Vector3.DOWN, 1, [_player.get_rid(), _ai.get_rid()]))
				if hit.is_empty() or absf((hit.position as Vector3).y - at.y) > 0.15:
					_check(false, "%s is on open solid ground in layout %s" % [marker_name, L.keys()[where]])
	_check(true, "every spawn was looked at in every layout")
	_hall.moving_floor.set_layout(L.HALL)

	# The roof is solid everywhere over the play area, above the flight cap even from the terrace.
	var lowest := INF
	for x in range(-28, 29, 4):
		for z in range(-28, 29, 4):
			if absf(x) + absf(z) > 40:
				continue
			var up := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 12.0, z), Vector3(x, 60.0, z), 1))
			lowest = minf(lowest, (up.position as Vector3).y if not up.is_empty() else -1.0)
	_check(lowest > 17.0, "a solid roof covers the arena, above anyone's reach (lowest %.1f m)" % lowest)
	for run: Array in [["the east wall", Vector3(26.5, 2.7, 0.0), Vector3.RIGHT], ["the giant's corner", Vector3(18.7, 2.7, 18.7), Vector3(1, 0, 1)]]:
		await _drop(run[1])
		_player.set_sprint_active(true)
		_player.set_move_direction((run[2] as Vector3).normalized())
		_player.jump()
		await _wait(1.5)
		_player.release_jump()
		_player.set_move_direction(Vector3.ZERO)
		_player.set_sprint_active(false)
		var at := _player.global_position
		_check(Vector2(at.x, at.z).length() < 31.0, "%s keeps fighters in (at %s)" % [run[0], at.snapped(Vector3.ONE * 0.1)])

func _floor_checks() -> void:
	var moving := _hall.moving_floor
	_check(moving.blocks.size() == 14, "14 moving blocks (4 stones, 4 low walls, 4 platforms, 2 long walls)")
	# A platform lifts whoever stands on it, and the warning comes first.
	await _drop(Vector3(13.0, 0.1, 6.25))
	moving.begin(L.STEPS)
	await _wait(1.0)
	_check(moving.stage == ColosseumFloor.Stage.WARNING and _player.global_position.y < 0.2, "the floor warns before it moves")
	await _settle()
	await _wait(0.3)
	_check(moving.layout == L.STEPS and absf(_player.global_position.y - 2.5) < 0.15 and _player.is_on_floor(), "a platform lifts a fighter (y %.2f)" % _player.global_position.y)
	# From the platform a sprinting jump reaches the terrace.
	_player.set_sprint_active(true)
	_player.set_move_direction(Vector3.RIGHT)
	await _wait(0.2)
	_player.jump()
	await _wait(1.1)
	_player.release_jump()
	_player.set_move_direction(Vector3.ZERO)
	_player.set_sprint_active(false)
	await _wait(0.5)
	_check(_player.global_position.x > 22.0 and absf(_player.global_position.y - 2.5) < 0.2, "a jump bridges platform and terrace (at %s)" % _player.global_position.snapped(Vector3.ONE * 0.1))
	# Standing on the edge of a rising wall, or under a platform's rim, never traps anyone.
	for at: Vector3 in [Vector3(5.5, 0.1, 2.0), Vector3(5.0, 0.1, 4.5), Vector3(4.3, 0.1, 0.0)]:
		await _change(L.PIT)
		await _drop(at)
		await _change(L.LANES)
		await _wait(0.6)
		_check(await _can_leave(), "nobody gets stuck where a wall rises (%s -> %s)" % [at, _player.global_position.snapped(Vector3.ONE * 0.1)])
	# On top of a wall as it sinks: carried down, still standing.
	await _drop(Vector3(5.0, 3.6, 0.0))
	await _change(L.PIT)
	await _wait(0.4)
	_check(absf(_player.global_position.y) < 0.15 and _player.is_on_floor(), "a sinking wall sets a fighter down (y %.2f)" % _player.global_position.y)
	var up := moving.blocks.filter(func(b: ColosseumFloor.Block) -> bool: return b.down < 0.99)
	_check(up.is_empty(), "the open pit has no cover left")
	var ray := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(-20.0, 0.6, 1.7), Vector3(20.0, 0.6, 1.7), 1))
	_check(ray.is_empty(), "nothing blocks the way across the open pit")

	# A stone broken before the pit and regrown while sunk still stands right afterwards.
	await _change(L.LANES)
	await _drop(Vector3(0.0, 0.1, 10.0))
	var stone := _hall.find_child("GB_Break_Monolith_01", true, false) as MeshInstance3D
	var breakable := stone.get_node("Breakable") as DojoBreakable
	DamageService.apply_hit(stone, 200.0, _player, Vector3.RIGHT, 5.0, 0.0, 0.0)
	await get_tree().process_frame
	_check(breakable.broken, "a standing stone breaks")
	await _change(L.PIT)
	await _wait(ColosseumBuilder.MONOLITH_REGROW_SECONDS - 3.0)
	_check(not breakable.broken, "it regrows, out of sight, while the pit is open")
	await _change(L.STEPS)
	var top := (stone.global_transform * stone.get_aabb()).end.y
	_check(absf(top - 3.5) < 0.05, "and comes back up with the rest (top %.2f m)" % top)
	await _drop(Vector3(0.0, 0.1, 9.0))

func _path_checks() -> void:
	var waited := 0.0
	while not _hall.is_in_group(&"navigation_ready") and waited < 30.0:
		await _wait(0.25)
		waited += 0.25
	_check(waited < 30.0, "navigation bakes for every layout (%.1f s)" % waited)
	var map := get_world_3d().navigation_map
	for where: L in L.values():
		_hall.moving_floor.set_layout(where)
		_hall.moving_floor.settled.emit(where)
		await _wait(0.5)
		var missed: Array[String] = []
		for prefix in ["VIEW_", "SPAWN_"]:
			for marker_name in _hall.markers(prefix):
				var target := _hall.marker(marker_name)
				var path := NavigationServer3D.map_get_path(map, Vector3.ZERO, target, true)
				if path.size() < 2 or path[path.size() - 1].distance_to(target) > 1.2:
					missed.append(marker_name)
		_check(missed.is_empty(), "walkable paths reach every spawn and terrace in layout %s %s" % [L.keys()[where], missed])
	_ai.global_position = Vector3(0.0, 0.1, -12.0)
	for step: Array in [[L.STEPS, "VIEW_Terrace_SE"], [L.STEPS, "VIEW_Terrace_W"], [L.LANES, "VIEW_Floor_Centre"], [L.LANES, "VIEW_Terrace_E"],
			[L.PIT, "VIEW_Terrace_W"], [L.HALL, "VIEW_Terrace_N"], [L.HALL, "SPAWN_FFA_01"]]:
		_hall.moving_floor.set_layout(step[0])
		_hall.moving_floor.settled.emit(step[0])
		await _wait(0.3)
		var target := _hall.marker(step[1])
		var seconds := await _walk_to(target, 20.0)
		var error := _player.global_position.distance_to(target)
		_check(error < 1.5, "a fighter walks to %s in layout %s in %.1f s (%.1f m off, at %s)" % [step[1], L.keys()[step[0]], seconds, error, _player.global_position.snapped(Vector3.ONE * 0.1)])
	# The AI finds its way round the long walls.
	_hall.moving_floor.set_layout(L.LANES)
	_hall.moving_floor.settled.emit(L.LANES)
	_player.velocity = Vector3.ZERO
	_player.global_position = Vector3(8.0, 0.1, 0.0)
	_ai.global_position = Vector3(-8.0, 0.1, 0.0)
	await _wait(0.5)
	var brain := _ai.get_node("AIFighterBrain") as AIFighterBrain
	brain.active = true
	var closest := INF
	for i in 60:
		await _wait(0.1)
		closest = minf(closest, _ai.global_position.distance_to(_player.global_position))
	brain.active = false
	_check(closest < 8.0, "the AI comes round the long walls (16 -> %.1f m)" % closest)

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

func _settle() -> void:
	while _hall.moving_floor.stage != ColosseumFloor.Stage.CALM:
		await get_tree().physics_frame

func _change(where: L) -> void:
	_hall.moving_floor.begin(where)
	await _settle()

func _drop(at: Vector3) -> void:
	_player.set_move_direction(Vector3.ZERO)
	_player.global_position = at
	_player.velocity = Vector3.ZERO
	await _wait(0.5)

## Walks away in the first of four directions that works.
func _can_leave() -> bool:
	for way: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var from := _player.global_position
		_player.set_move_direction(way)
		await _wait(0.5)
		_player.set_move_direction(Vector3.ZERO)
		if Vector2(_player.global_position.x - from.x, _player.global_position.z - from.z).length() > 1.5:
			return true
	return false

func _walk_to(target: Vector3, limit: float) -> float:
	var map := get_world_3d().navigation_map
	var elapsed := 0.0
	_player.set_sprint_active(true)
	while elapsed < limit and _player.global_position.distance_to(target) >= 0.8:
		var path := NavigationServer3D.map_get_path(map, _player.global_position, target, true)
		var next := 1
		while next < path.size() - 1 and Vector2(path[next].x - _player.global_position.x, path[next].z - _player.global_position.z).length() < 0.6:
			next += 1
		var aim := path[mini(next, path.size() - 1)] if path.size() > 1 else target
		var flat := Vector3(aim.x - _player.global_position.x, 0.0, aim.z - _player.global_position.z)
		_player.set_move_direction(flat.normalized() if flat.length() > 0.05 else Vector3.ZERO)
		await _wait(0.1)
		elapsed += 0.1
	_player.set_move_direction(Vector3.ZERO)
	_player.set_sprint_active(false)
	await _wait(0.2)
	return elapsed

func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok: " + label)
	else:
		_failures += 1
		push_error("Hollow Colosseum check failed: " + label)

## Every moving block carries its own art, and a warning lights the seams of exactly the blocks that will move.
func _art_checks() -> void:
	var moving := _hall.moving_floor
	for block in moving.blocks:
		_check(not block.body.find_children("ART_%s_*" % block.kind, "MeshInstance3D", true, false).is_empty(), "%s carries its art" % block.body.name)
	moving.begin(ColosseumFloor.Layout.STEPS)
	await _wait(1.0)
	var movers := moving.movers(ColosseumFloor.Layout.STEPS)
	for block in moving.blocks:
		var lit: float = _hall.art._seam(block).get_instance_shader_parameter("power") if _hall.art._seam(block).get_instance_shader_parameter("power") != null else 0.0
		_check((lit > 0.2) == (block in movers), "%s seam glow %.2f matches its move" % [block.body.name, lit])
	await _wait(ColosseumFloor.WARNING_SECONDS + ColosseumFloor.MOVE_SECONDS)
	moving.set_layout(ColosseumFloor.Layout.HALL)

## Birds, bats, lizards and the sun: scenery, but it must stay out of the walls and stop when asked to.
func _life_checks() -> void:
	var life := _hall.life
	_check(life != null and life.swallows.size() == ColosseumLife.SWALLOWS and life.lizards.size() == ColosseumLife.LIZARDS, "swallows and lizards are there")
	var strays := 0
	for bird in life.swallows:
		for i in range(720):
			var at := bird._course(i * 0.05)
			var out := Vector2(at.x, at.z).length()
			if at.y < 9.0 or (at.y < 27.0 and out > 13.0) or (at.y > 24.0 and at.y < 38.0 and out > 11.2):
				strays += 1
	_check(strays == 0, "swallows keep inside the chains and go out through the opening (%d strays)" % strays)
	var space := get_world_3d().direct_space_state
	var off := 0
	for lizard in life.lizards:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(lizard.global_position + Vector3.UP * 0.4, lizard.global_position + Vector3.DOWN * 0.4, 1))
		if hit.is_empty() or absf((hit.position as Vector3).y - lizard.global_position.y) > 0.06:
			off += 1
	_check(off == 0, "every lizard lies on a parapet (%d off)" % off)
	var shy := life.lizards[0]
	var sunny := shy.global_position
	await _drop(Vector3(sunny.x, 2.6, sunny.z) + Vector3(sunny.x, 0.0, sunny.z).normalized() * 1.5)
	await _wait(1.5)
	_check(shy.mode == ColosseumLizard.Mode.HIDDEN and not shy.visible, "a lizard hides from a fighter")
	await _drop(Vector3(0.0, 0.1, 9.0))
	shy._hide_for = 0.0
	await _wait(3.0)
	_check(shy.mode == ColosseumLizard.Mode.BASKING and shy.global_position.distance_to(sunny) < 0.1, "and comes back to its spot")
	_check(life.bats_since > ColosseumLife.BAT_FLIGHT, "the bats are asleep until the floor moves")
	_hall.moving_floor.begin(L.STEPS)
	await _wait(0.5)
	_check(life.bats_since < 1.0, "the gong puts the bats up")
	await _settle()
	var sun := _hall.get_node("../Sun") as DirectionalLight3D
	var before := sun.global_basis.z
	await _wait(2.0)
	_check(sun.global_basis.z.distance_to(before) > 0.0001, "the sunbeam walks over the floor")
	_hall.stand_still()
	before = sun.global_basis.z
	await _wait(1.0)
	_check(sun.global_basis.z.is_equal_approx(before) and _hall.art.visible, "and stands still for training and the select stage")
	_check(not _hall.moving_floor.is_physics_processing(), "with the floor still too")

# --- Hazards -----------------------------------------------------------------------------

const FIRE := 0
const WATER := 1
const EARTH := 2
const AIR := 3
const LIGHTNING := 4
const SHADOW := 5
const STEEL := 6

func _element(fighter: CharacterMovement, element: int) -> void:
	(fighter.get_node("AbilityController") as AbilityController).loadout = MatchSettings.element_loadout(element)

## Puts the rival under or beside a brazier at full health.
func _place(at: Vector3) -> HealthComponent:
	var health := HealthComponent.find_on(_ai)
	_ai.set_move_direction(Vector3.ZERO)                     # the AI part leaves its last step held
	_ai.global_position = at
	_ai.velocity = Vector3.ZERO
	health.reset_to_full()
	return health

func _until_stage(brazier: ColosseumBrazier, wanted: ColosseumBrazier.Stage, limit: float) -> bool:
	var end := Time.get_ticks_msec() + int(limit * 1000.0)
	while brazier.stage != wanted and Time.get_ticks_msec() < end:
		await get_tree().physics_frame
	return brazier.stage == wanted

func _brazier_checks() -> void:
	const S := ColosseumBrazier.Stage
	_element(_player, EARTH)
	_element(_ai, EARTH)
	_check(_hall.braziers.size() == 4 and _hall.braziers.all(func(b: ColosseumBrazier) -> bool: return b.stage == S.HANGING), "4 braziers hang")
	var brazier := _hall.braziers[0]
	var under := Vector3(brazier.global_position.x, 0.05, brazier.global_position.z)
	await _drop(under + Vector3(-7.0, 0.0, 0.0))
	var health := _place(under)
	await _wait(0.4)
	var full := health.current_health
	# A real projectile path: the bowl is a body the attack queries can find.
	var ray := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(under + Vector3(-6.0, 1.0, 0.0), brazier.global_position, 1))
	_check(not ray.is_empty() and HealthComponent.find_on(ray.collider) == brazier.get_node("HealthComponent"), "a shot from below meets the bowl")
	DamageService.apply_hit(brazier, 8.0, _player, Vector3.RIGHT)
	await _wait(0.3)
	_check(brazier.stage == S.SWINGING and is_equal_approx(health.current_health, full), "a hit makes it swing first, harmless")
	_check(await _until_stage(brazier, S.DOWN, 3.0), "then it falls")
	await _wait(0.1)
	var lost := full - health.current_health
	_check(lost > 5.0 and lost < full * 0.5, "it hurts whoever is under it (%.0f)" % lost)
	_check(brazier.is_burning(), "its coals burn on the floor")
	health = _place(under + Vector3(0.6, 0.0, 0.6))
	await _wait(1.6)
	_check(health.current_health < full and health.current_health > full - 16.0, "standing in the coals burns (%.0f in 1.6 s)" % (full - health.current_health))
	_check(brazier.crosses(under + Vector3.LEFT * 6.0, under + Vector3.RIGHT * 6.0) and not brazier.crosses(under + Vector3(-6, 0, 6), under + Vector3(6, 0, 6)), "the AI is told to go round the coals")
	health.apply_damage(health.current_health - 2.0)
	_ai.global_position = under
	await _wait(1.2)
	_check(health.is_alive(), "the coals never finish a fighter off (%.1f left)" % health.current_health)
	_place(Vector3(0.0, 0.1, 0.0))
	_check(await _until_stage(brazier, S.GONE, 6.0), "the coals burn out and the wreck goes")
	_check(not brazier.crosses(under + Vector3.LEFT * 6.0, under + Vector3.RIGHT * 6.0), "and the way is free again")
	brazier._clock = ColosseumBrazier.RESTOCK_SECONDS - 0.2
	_check(await _until_stage(brazier, S.HANGING, 4.0) and brazier._visual.global_position.distance_to(brazier.global_position) < 0.3, "a new one comes down the chain")
	DamageService.apply_hit(brazier, 8.0, _player, Vector3.RIGHT)
	await _wait(0.1)
	_check(brazier.stage == S.SWINGING, "which falls like the first")
	await _until_stage(brazier, S.GONE, 9.0)
	# The real thing: every element has a move that brings a bowl down from the floor.
	for shot: Array in [[FIRE, &"rmb"], [WATER, &"rmb"], [EARTH, &"q"], [AIR, &"q"], [LIGHTNING, &"rmb"], [SHADOW, &"q"], [STEEL, &"rmb"]]:
		var target := _hall.braziers[2 if shot[0] % 2 == 0 else 3]
		_element(_player, shot[0])
		target._lower()
		target._clock = ColosseumBrazier.LOWER_SECONDS
		await _until_stage(target, S.HANGING, 2.0)
		_place(Vector3(-target.global_position.x, 0.1, -6.0))   # out of the way: moves go for an enemy in front first
		await _drop(Vector3(target.global_position.x - signf(target.global_position.x) * 6.0, 0.05, 0.0))
		var origin := _player.global_position + Vector3.UP * 1.3
		var aim := AimContext.new(origin, (target.global_position - origin).normalized())
		aim.target_position = target.global_position
		aim.has_target_position = true
		var abilities := _player.get_node("AbilityController") as AbilityController
		(abilities.get("_cooldown_left") as Dictionary).clear()      # one test fighter plays every element
		abilities.begin_ability(shot[1], aim)
		get_tree().create_timer(0.8).timeout.connect(func() -> void:
			abilities.release_ability(shot[1], aim)
			abilities.begin_ability(shot[1], aim))   # Earth kicks the pillar it raised
		_check(await _until_stage(target, S.SWINGING, 2.5), "%s brings one down from the floor with %s" % [MatchSettings.ELEMENT_IDS[shot[0]], shot[1]])
	# A sword thrown at an opponent near a brazier leaves it hanging.
	var spared := _hall.braziers[3]
	spared._lower()
	spared._clock = ColosseumBrazier.LOWER_SECONDS
	await _until_stage(spared, S.HANGING, 2.0)
	var beneath := Vector3(spared.global_position.x, 1.0, spared.global_position.z)
	_cast(_player, "steel_splinter", (beneath - _player.global_position).normalized(), beneath)
	await _wait(1.0)
	_check(spared.stage == S.HANGING, "shards thrown at someone under it leaves it hanging")
	# Nothing falls while the arena stands still (training, the select stage).
	_hall.stand_still()
	_hall.braziers[1].loosen(_player)
	await _wait(0.2)
	_check(_hall.braziers[1].stage == S.HANGING, "in a still arena they stay up")
	for each in _hall.braziers:
		each.set_physics_process(true)
	_hall.moving_floor.set_physics_process(true)

func _cast(fighter: CharacterMovement, move: String, aim_way: Vector3, target: Vector3 = Vector3.INF) -> void:
	var aim := AimContext.new()
	aim.direction = aim_way
	if target != Vector3.INF:
		aim.has_target_position = true
		aim.target_position = target
	_hall.elements.react(fighter, load("res://resources/abilities/%s/%s.tres" % [move.get_slice("_", 0), move]) as AbilityDefinition, aim)

func _element_checks() -> void:
	const S := ColosseumBrazier.Stage
	_element(_ai, EARTH)
	var south := _hall.braziers[0]
	var under := Vector3(south.global_position.x, 0.05, south.global_position.z)
	# Water: falls without fire. Fire beside the wreck lights it, Water puts it out again.
	_element(_player, WATER)
	await _drop(under + Vector3(-4.0, 0.0, 0.0))
	_place(Vector3(0.0, 0.1, 0.0))
	DamageService.apply_hit(south, 8.0, _player, Vector3.RIGHT)
	await _until_stage(south, S.DOWN, 3.0)
	_check(south.stage == S.DOWN and not south.is_burning(), "Water: it falls with the coals out")
	_element(_player, FIRE)
	_cast(_player, "fire_backdraft", Vector3.RIGHT)
	_check(south.is_burning(), "Fire beside the wreck lights it")
	_element(_player, WATER)
	_cast(_player, "water_needle_rain", Vector3.RIGHT)
	_check(not south.is_burning() and south.stage == S.DOWN, "Water beside it puts it out")
	# Fire: burns longer.
	var north := _hall.braziers[1]
	_element(_player, FIRE)
	DamageService.apply_hit(north, 8.0, _player, Vector3.RIGHT)
	await _until_stage(north, S.DOWN, 3.0)
	_check(north.burn_left > ColosseumBrazier.BURN_SECONDS, "Fire: the coals burn longer (%.1f s)" % north.burn_left)
	# Air: thrown along the gust.
	var east := _hall.braziers[2]
	_element(_player, AIR)
	await _drop(Vector3(east.global_position.x - signf(east.global_position.x) * 6.0, 0.05, 0.0))
	var way := Vector3(signf(east.global_position.x), 0.0, 0.0)
	_cast(_player, "air_wind_plate", way)
	await _until_stage(east, S.DOWN, 3.0)
	var flown := (east.landing - east.global_position).dot(way)
	_check(east.stage == S.DOWN and absf(flown - ColosseumBrazier.GUST_THROW) < 0.1, "Air: a gust throws it on %.1f m" % flown)
	# Lightning: jolts whoever is under it before it falls.
	var west := _hall.braziers[3]
	_element(_player, LIGHTNING)
	await _drop(Vector3(west.global_position.x * 0.5, 0.05, 0.0))
	var health := _place(Vector3(west.global_position.x, 0.05, west.global_position.z))
	await _wait(0.4)
	var full := health.current_health
	DamageService.apply_hit(west, 8.0, _player, Vector3.RIGHT)
	await _wait(0.1)
	_check(west.stage == S.SWINGING and health.current_health < full, "Lightning: jolts whoever stands under it at once (%.0f)" % (full - health.current_health))
	await _until_stage(west, S.DOWN, 3.0)
	# Earth: a quake brings up the nearest sunken block, lifts whoever is on it, and it sinks again.
	_element(_player, EARTH)
	_place(Vector3(0.0, 0.1, -9.0))
	var platform := _hall.moving_floor.blocks.filter(func(b: ColosseumFloor.Block) -> bool: return b.kind == "Platform")[0] as ColosseumFloor.Block
	await _drop(Vector3(platform.body.global_position.x, 0.1, platform.body.global_position.z))
	_cast(_player, "earth_quake_drum", Vector3.RIGHT)
	await _wait(1.2)
	_check(platform.down < 0.01 and absf(_player.global_position.y - 2.5) < 0.15, "Earth: a quake lifts the block underfoot (y %.2f)" % _player.global_position.y)
	await _wait(ColosseumFloor.HOLD_SECONDS + 0.8)
	_check(platform.down > 0.99 and absf(_player.global_position.y) < 0.15, "which sinks again after a while (y %.2f)" % _player.global_position.y)
	# A floor change takes a held block along without a jump.
	_cast(_player, "earth_quake_drum", Vector3.RIGHT)
	await _wait(1.0)
	await _change(L.STEPS)
	_check(platform.down < 0.01 and platform.held == 0.0, "a floor change takes over a held block")
	await _change(L.PIT)
	_check(platform.down > 0.99, "and puts it away with the rest")
