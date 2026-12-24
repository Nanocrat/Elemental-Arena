extends Node3D
## Headless checks for the reworked Cinder Caldera's hazards and element reactions (finished look).
## The parts don't depend on each other; `-- --part=eruption|bombs|vents|columns|bridges|elements|ai` runs one alone.

const DUEL: PackedScene = preload("res://scenes/arenas/duel_cinder_art.tscn")
const PARTS: Array[String] = ["eruption", "bombs", "vents", "columns", "bridges", "elements", "ai"]
const FIRE := 0

var _failures: int = 0
var _caldera: CinderCalderaBuilder
var _eruption: CinderEruption
var _player: CharacterMovement
var _ai: CharacterMovement
var _brain: AIFighterBrain
var _mine: HealthComponent
var _theirs: HealthComponent

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	MatchSettings.training_mode = false
	MatchSettings.game_mode = MatchSettings.GameMode.DUEL
	MatchSettings.player_element = FIRE
	MatchSettings.start_new_match()
	var arena := DUEL.instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	_caldera = arena.find_child("Cinder", true, false) as CinderCalderaBuilder
	_eruption = _caldera.eruption
	_eruption.set("_calm_for", INF)                             # only when a part asks for one
	_player = arena.get_node("Player") as CharacterMovement
	_ai = arena.get_node("AIFighter") as CharacterMovement
	_brain = _ai.get_node("AIFighterBrain") as AIFighterBrain
	_brain.active = false
	# The rival's element is random, and some take more damage or none from a hazard: fix it.
	(_ai.get_node("AbilityController") as AbilityController).loadout = MatchSettings.element_loadout(2)
	_player.get_node("PlayerInput").set_process(false)
	await _wait(1.0)
	_mine = HealthComponent.find_on(_player)
	_theirs = HealthComponent.find_on(_ai)
	_check(_caldera.vents.size() == 4 and _caldera.columns.size() == 4 and _caldera.lava.size() == 2, "4 vents, 4 columns, 2 lava channels")
	var only := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--part="):
			only = argument.trim_prefix("--part=")
	_check(only.is_empty() or only in PARTS, "part '%s' exists" % only)
	for part in PARTS:
		if only.is_empty() or only == part:
			print("[%s]" % part)
			# Burns left over from the part before mustn't count in this one.
			for fighter: CharacterMovement in [_player, _ai]:
				await _drop(fighter, fighter.global_position)
				HealthComponent.find_on(fighter).reset_to_full()
			await call("_test_" + part)
	if _failures == 0:
		print("Cinder Caldera hazard tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _test_eruption() -> void:
	var channel := _caldera.lava[0]
	var middle := channel.course[27]
	var over := Vector3(middle.x, 0.0, middle.y)
	var bank := _beside(channel, 27, channel.half_width + 2.0)
	var safe := _beside(channel, 27, channel.half_width + LavaChannel.SPILL + 1.6)
	_eruption.set("_targets", PackedVector3Array())
	await _drop(_player, safe + Vector3.UP * 0.5)
	await _drop(_ai, bank + Vector3.UP * 0.5)
	_check(not channel.contains(_ai.global_position), "the bank is safe while the lava is calm")
	var full := _theirs.current_health
	_eruption.begin()
	_eruption.set("_targets", PackedVector3Array())             # no bombs in this part
	_check(_eruption.stage == CinderEruption.Stage.WARNING, "an eruption warns first")
	await _wait(CinderEruption.WARNING_SECONDS - 0.3)
	_check(is_equal_approx(_theirs.current_health, full), "nobody is hurt during the warning")
	await _until(func() -> bool: return _eruption.stage == CinderEruption.Stage.SPILL, 1.0)
	await _wait(0.8)
	_check(_theirs.current_health < full, "the risen lava burns on the bank (%.1f)" % (full - _theirs.current_health))
	_check(is_equal_approx(_mine.current_health, _mine.maximum_health), "and not past its reach")
	await _wait(2.4)
	_check(not channel.contains(_ai.global_position), "it throws a fighter clear of the spill (at %s)" % _ai.global_position.snapped(Vector3.ONE * 0.1))
	var out := _theirs.current_health
	await _wait(1.2)
	_check(is_equal_approx(_theirs.current_health, out) or _theirs.current_health > out - 5.0, "and they stay clear")
	await _until(func() -> bool: return _eruption.stage == CinderEruption.Stage.CRUST, 5.0)
	await _wait(0.3)
	_check(absf(_floor_at(over) - LavaChannel.RISEN_Y) < 0.05, "it cools into solid ground (%.2f)" % _floor_at(over))
	_check(not channel.contains(over + Vector3.DOWN * 0.2) and not channel.crosses(bank, _beside(channel, 27, -4.0)), "the crust neither burns nor counts as a hazard")
	# Walk right across it, from the bank to the terrace wall.
	_mine.set_health(_mine.maximum_health)
	await _drop(_player, bank + Vector3.UP * 0.4)
	var way := (over - bank).normalized()
	for frame in 45:
		_player.set_move_direction(Vector3(way.x, 0.0, way.z))
		await get_tree().physics_frame
	_player.set_move_direction(Vector3.ZERO)
	await _wait(0.3)
	_check(channel.is_over(_player.global_position, -0.5) and is_equal_approx(_mine.current_health, _mine.maximum_health), "a fighter walks onto it unburnt (at %s)" % _player.global_position.snapped(Vector3.ONE * 0.1))
	await _until(_eruption.is_melting, 9.0)
	_check(_eruption.is_melting() and is_equal_approx(_mine.current_health, _mine.maximum_health), "it cracks and glows before it melts")
	await _until(func() -> bool: return _eruption.stage == CinderEruption.Stage.CALM, 3.0)
	await _wait(0.8)
	_check(_mine.current_health < _mine.maximum_health, "whoever stays on it falls in")
	_check(not channel.contains(bank), "and the bank is safe again")
	await _wait(3.0)
	_check(not channel.contains(_player.global_position), "they get out (at %s)" % _player.global_position.snapped(Vector3.ONE * 0.1))

func _test_bombs() -> void:
	var targets: PackedVector3Array
	var closest := INF
	var wet := false
	for round_number in 10:
		targets = _eruption.call("_pick_targets")
		if targets.size() < CinderEruption.BOMBS:
			closest = -1.0
		for i in targets.size():
			wet = wet or _caldera.lava.any(func(channel: LavaChannel) -> bool: return channel.is_over(targets[i], 0.5))
			for j in range(i + 1, targets.size()):
				closest = minf(closest, targets[i].distance_to(targets[j]))
	_check(closest >= CinderEruption.BOMB_SPACING, "six landing spots, spread out (closest %.1f m)" % closest)
	_check(not wet, "none of them in the lava")
	var spot := Vector3(0.0, 0.1, 6.0)
	await _drop(_ai, spot + Vector3(1.2, 0.4, 0.0))
	await _drop(_player, spot + Vector3(-CinderBomb.RADIUS - 0.8, 0.4, 0.0))
	var full := _theirs.current_health
	var bomb := CinderBomb.throw(_eruption, spot, _caldera.art)
	await _wait(CinderBomb.WARNING_SECONDS - 0.3)
	_check(is_equal_approx(_theirs.current_health, full), "the ring warns before it lands")
	var downed := false
	for frame in 60:
		await get_tree().physics_frame
		downed = downed or _ai.is_knocked_down()
	_check(bomb.landed and _theirs.current_health < full and downed, "it hurts and knocks down (%.1f)" % (full - _theirs.current_health))
	_check(is_equal_approx(_mine.current_health, _mine.maximum_health), "outside the ring is safe")
	_check(_floor_at(spot) > 1.0, "the rock stays as cover (%.1f m high)" % _floor_at(spot))
	await _wait(1.5)
	_check(Vector2(_ai.global_position.x - spot.x, _ai.global_position.z - spot.z).length() > CinderBomb.ROCK_RADIUS, "nobody is stuck inside it")
	await _drop(_ai, spot + Vector3(1.0, 0.4, 0.0))
	_theirs.set_health(5.0)
	var second := CinderBomb.throw(_eruption, spot + Vector3(2.0, 0.0, 4.0), _caldera.art)
	await _drop(_ai, spot + Vector3(2.5, 0.4, 4.0))
	await _until(func() -> bool: return second.landed, 2.0)
	_check(_theirs.is_alive() and _theirs.current_health < 5.0, "a nearly beaten fighter survives one (%.1f left)" % _theirs.current_health)
	await _wait(CinderBomb.COVER_SECONDS + 0.6)
	_check(not is_instance_valid(bomb) and _floor_at(spot) < 0.5, "then it crumbles")

func _test_vents() -> void:
	for vent in _caldera.vents:
		await _drop(_player, vent.global_position + Vector3.UP * 0.3)
		_mine.set_health(_mine.maximum_health)
		await _until(func() -> bool: return vent.stage == CinderVent.Stage.CALM, 3.0)
		_player.global_position = vent.global_position + Vector3.UP * 0.1
		_player.velocity = Vector3.ZERO
		vent.set_off()
		_check(vent.stage == CinderVent.Stage.HISS, "%s hisses first" % vent.name)
		await _wait(0.6)
		_check(_player.global_position.y < vent.global_position.y + 0.6, "and nobody is thrown yet")
		var top := 0.0
		for frame in 100:
			await get_tree().physics_frame
			top = maxf(top, _player.global_position.y - vent.global_position.y)
		_check(top > 4.2 and top < 7.0, "it throws a fighter above the terraces (%.1f m)" % top)
		_check(is_equal_approx(_mine.current_health, _mine.maximum_health), "without hurting them")
	# From the vent by the terrace onto it.
	var vent := _caldera.vents[0]
	await _until(func() -> bool: return vent.stage == CinderVent.Stage.CALM, 3.0)
	_player.global_position = vent.global_position + Vector3.UP * 0.1
	vent.set_off()
	await _until(func() -> bool: return _player.global_position.y > 2.0, 2.0)
	var landed := false
	for frame in 160:
		_player.set_move_direction(Vector3.LEFT)
		_player.set_sprint_active(true)
		if frame == 45:
			_player.jump()
		await get_tree().physics_frame
		if _player.is_on_floor():
			landed = true
			break
	_player.set_move_direction(Vector3.ZERO)
	_check(landed and _player.global_position.y > 3.0, "with a second jump it is a way onto the terrace (at %s)" % _player.global_position.snapped(Vector3.ONE * 0.1))

func _test_columns() -> void:
	var column := _caldera.columns[0]
	var at := column.global_position
	# Away from the lava: crushes a fighter in its way, spares the striker.
	await _drop(_player, at + Vector3(-1.9, 0.4, 0.0))
	await _drop(_ai, at + Vector3(6.0, 0.4, 0.0))
	var full := _theirs.current_health
	_check(_floor_at(at + Vector3.UP * 9.0) > 8.0, "it stands %.1f m tall" % _floor_at(at + Vector3.UP * 9.0))
	DamageService.apply_hit(column, 8.0, _player, Vector3.RIGHT)
	_check(column.stage == CinderColumn.Stage.ROCKING, "a struck column rocks first")
	await _wait(CinderColumn.ROCK_SECONDS + CinderColumn.FALL_SECONDS - 0.2)
	_check(is_equal_approx(_theirs.current_health, full), "nobody is hurt during the warning")
	var downed := false
	for frame in 50:
		await get_tree().physics_frame
		downed = downed or _ai.is_knocked_down()
	_check(_theirs.current_health < full and downed, "it crushes who stands in its way (%.1f)" % (full - _theirs.current_health))
	_check(is_equal_approx(_mine.current_health, _mine.maximum_health), "the striker is spared")
	var lying := _floor_at(at + Vector3(6.0, 1.0, 0.0))
	_check(lying > 1.1 and lying < 1.9, "it lies there as cover (%.1f m high)" % lying)
	await _wait(1.0)
	_check(absf(_ai.global_position.z - at.z) > CinderColumn.RADIUS, "nobody is stuck under it (%.1f m off its middle)" % absf(_ai.global_position.z - at.z))
	await _until(func() -> bool: return column.stage == CinderColumn.Stage.GONE, 14.0)
	await _wait(0.2)
	_check(_floor_at(at + Vector3(6.0, 1.0, 0.0)) < 0.5, "then it crumbles")
	await _drop(_player, at + Vector3(0.0, 0.4, 0.0))
	await _until(func() -> bool: return column.stage != CinderColumn.Stage.GONE, CinderColumn.GONE_SECONDS + 1.0)
	_check(column.stage == CinderColumn.Stage.GONE, "a new one waits while someone stands there")
	await _drop(_player, at + Vector3(4.0, 0.4, 3.0))
	await _until(func() -> bool: return column.stage == CinderColumn.Stage.STANDING, 5.0)
	_check(column.stage == CinderColumn.Stage.STANDING and _floor_at(at + Vector3.UP * 9.0) > 8.0, "then it rises")
## Toppled across the lava, on both sides: a bridge onto the terrace that can be walked.
func _test_bridges() -> void:
	for index in [0, 1, 2, 3]:
		var bridge := _caldera.columns[index]
		var foot := bridge.global_position
		var out := Vector3(signf(foot.x), 0.0, 0.0)
		await _drop(_ai, Vector3(0.0, 0.5, 0.0))
		await _drop(_player, foot - out * 2.2 + Vector3.UP * 0.4)
		bridge.topple(_player)
		await _until(func() -> bool: return bridge.stage == CinderColumn.Stage.DOWN, 3.0)
		_mine.set_health(_mine.maximum_health)
		_player.global_position = foot + out * 1.8 + Vector3.UP * 2.6
		_player.velocity = Vector3.ZERO
		var highest := 0.0
		var there := false
		for frame in 170:
			_player.set_move_direction(out)
			await get_tree().physics_frame
			highest = maxf(highest, _player.global_position.y)
			if absf(_player.global_position.x) > 20.5 and _player.is_on_floor():
				there = true
				break
		_player.set_move_direction(Vector3.ZERO)
		_check(there and _player.global_position.y > 3.2 and is_equal_approx(_mine.current_health, _mine.maximum_health),
			"%s bridges the lava up to the terrace (at %s, highest %.1f)" % [bridge.name, _player.global_position.snapped(Vector3.ONE * 0.1), highest])

func _test_elements() -> void:
	var elements := _caldera.elements
	var vent := _caldera.vents[0]
	var channel := _caldera.lava[0]
	await _drop(_player, vent.global_position + Vector3(7.0, 0.4, 0.0))
	await _drop(_ai, vent.global_position + Vector3(1.9, 0.4, 0.0))
	await _until(func() -> bool: return vent.stage == CinderVent.Stage.CALM, 3.0)
	# Fire, through a real cast: the host hears of it by itself.
	var abilities := _player.get_node("AbilityController") as AbilityController
	var lit := false
	for ability_id: StringName in [&"q", &"e", &"r", &"f", &"c", &"rmb"]:
		var ability := abilities.get_ability(ability_id)
		if ability != null and ArenaElements.move_name(ability) in CinderElements.FLAME and not lit:
			var aim := _aim(vent.global_position)
			if abilities.begin_ability(ability_id, aim):
				await _wait(0.1)
				abilities.release_ability(ability_id, aim)
				await _until(vent.is_lit, 1.0)
				lit = vent.is_lit()
	_check(lit, "a Fire cast at a vent lights it")
	vent.light(_player.get_path())
	await _drop(_ai, vent.global_position + Vector3(1.5, 0.4, 0.0))
	var before := _theirs.current_health
	vent.light(_player.get_path())
	await _wait(1.2)
	_check(_theirs.current_health < before, "the flame burns who stands in it (%.1f)" % (before - _theirs.current_health))
	await _wait(2.4)
	_check(not vent.is_lit(), "it goes out")
	# Air bends it: reaches a fighter it could not reach before.
	var far := vent.global_position + Vector3(0.0, 0.0, 5.0)
	await _drop(_ai, far + Vector3.UP * 0.4)
	vent.light(_player.get_path())
	before = _theirs.current_health
	await _wait(0.8)
	_check(is_equal_approx(_theirs.current_health, before), "an upright flame does not reach 5 m")
	_player.global_position = vent.global_position + Vector3(0.0, 0.3, -4.0)
	elements.react(_player, _ability("air_wind_plate"), _aim(far))
	await _wait(1.0)
	_check(_theirs.current_health < before, "a gust bends it that far (%.1f)" % (before - _theirs.current_health))
	await _until(func() -> bool: return not vent.is_lit(), 3.0)
	# Water: a crossing, and vents on demand.
	var middle := Vector3(channel.course[20].x, 0.0, channel.course[20].y)
	await _drop(_player, _beside(channel, 20, 7.0) + Vector3.UP * 0.5)
	elements.react(_player, _ability("water_glacier_lance"), _aim(middle))
	await _wait(0.5)
	_check(elements.plate_count() == 1 and _floor_at(middle) > channel.surface_y, "Water cools the lava into a crossing (%.2f)" % _floor_at(middle))
	_mine.set_health(_mine.maximum_health)
	await _drop(_player, middle + Vector3.UP * 0.6)
	_check(is_equal_approx(_mine.current_health, _mine.maximum_health), "which can be stood on unburnt")
	await _drop(_player, _beside(channel, 20, 7.0) + Vector3.UP * 0.5)
	await _until(func() -> bool: return elements.plate_count() == 0, CinderElements.PLATE_SECONDS)
	await _wait(0.1)
	_check(_floor_at(middle) < channel.surface_y, "and melts again")
	await _drop(_player, vent.global_position + Vector3(5.0, 0.4, 0.0))
	await _until(func() -> bool: return vent.stage == CinderVent.Stage.CALM, 3.0)
	elements.react(_player, _ability("water_needle_rain"), _aim(vent.global_position))
	_check(vent.stage == CinderVent.Stage.HISS, "Water sets a vent off at once")
	# Lightning: sparks round a column. Earth: a quake topples it.
	var column := _caldera.columns[1]
	await _drop(_player, column.global_position + Vector3(9.0, 0.4, 0.0))
	await _drop(_ai, column.global_position + Vector3(0.0, 0.4, 2.8))
	before = _theirs.current_health
	elements.react(_player, _ability("lightning_magnet_pair"), _aim(column.global_position))
	await _wait(1.0)
	_check(column.is_charged() and _theirs.current_health < before, "Lightning makes the ore spark at a fighter beside it (%.1f)" % (before - _theirs.current_health))
	elements.react(_player, _ability("earth_quake_drum"), _aim(column.global_position))
	_check(column.stage == CinderColumn.Stage.ROCKING, "Earth's quake topples it")
	_check(_caldera.columns[2].stage == CinderColumn.Stage.STANDING, "but not one across the map")

func _test_ai() -> void:
	# A knocked-down target across the lava: go round, not through.
	var channel := _caldera.lava[0]
	_brain.punish_chance = 1.0
	_brain.threat_reaction_chance = 1.0
	var burnt := 0
	for attempt in 3:
		await _drop(_ai, _beside(channel, 14 + attempt * 6, 6.0) + Vector3.UP * 0.5)
		await _drop(_player, Vector3(-24.0, 3.9, -8.0 + attempt * 5.0))
		_player.apply_knockdown(2.5)
		_brain.active = true
		for frame in 150:
			await get_tree().physics_frame
			burnt += 1 if channel.contains(_ai.global_position) else 0
		_brain.active = false
		_ai.set_move_direction(Vector3.ZERO)
	_check(burnt == 0, "the AI does not run through lava at a fallen fighter (%d frames in it)" % burnt)
	# The banks light up: leave them in time.
	for index in [12, 20, 28]:
		_theirs.set_health(_theirs.maximum_health)
		await _drop(_ai, _beside(channel, index, 4.0) + Vector3.UP * 0.5)
		await _drop(_player, _beside(channel, index, 12.0) + Vector3.UP * 0.5)
		_eruption.begin()
		_eruption.set("_targets", PackedVector3Array())
		_brain.active = true
		var worst := 0
		while _eruption.stage != CinderEruption.Stage.CRUST:
			await get_tree().physics_frame
			worst += 1 if channel.contains(_ai.global_position) else 0
		_brain.active = false
		_ai.set_move_direction(Vector3.ZERO)
		_check(worst <= 20, "the AI leaves the bank at point %d in time (%d frames burnt)" % [index, worst])
		await _until(func() -> bool: return _eruption.stage == CinderEruption.Stage.CALM, 12.0)

## A point beside a channel, `metres` from its middle on the bank side (negative: the terrace side).
func _beside(channel: LavaChannel, index: int, metres: float) -> Vector3:
	var on := channel.course[index]
	var way := (channel.bank[index] - on).normalized() * metres
	return Vector3(on.x + way.x, 0.0, on.y + way.y)

func _ability(file: String) -> AbilityDefinition:
	return load("res://resources/abilities/%s/%s.tres" % [file.get_slice("_", 0), file]) as AbilityDefinition

func _aim(at: Vector3) -> AimContext:
	var origin := _player.global_position + Vector3.UP * 1.3
	var aim := AimContext.new(origin, at - origin)
	aim.target_position = at
	aim.has_target_position = true
	return aim

## Height of the first solid surface under a point (from 2 m above it).
func _floor_at(at: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.0, at + Vector3.DOWN * 12.0, 1)
	query.exclude = [_player.get_rid(), _ai.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return (hit.position as Vector3).y if not hit.is_empty() else -INF

func _until(condition: Callable, limit: float) -> void:
	var waited := 0.0
	while not condition.call() and waited < limit:
		await get_tree().physics_frame
		waited += get_physics_process_delta_time()

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

func _drop(fighter: CharacterMovement, at: Vector3) -> void:
	fighter.set_move_direction(Vector3.ZERO)
	fighter.global_position = at
	fighter.velocity = Vector3.ZERO
	await _wait(0.6)

func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok: " + label)
	else:
		_failures += 1
		push_error("Caldera hazard check failed: " + label)
