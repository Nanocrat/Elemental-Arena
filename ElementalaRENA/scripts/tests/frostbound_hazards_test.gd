extends Node3D
## Headless checks for Frostbound Harbour's hazards and how it answers the elements: the whale, the open water, the
## squall, the hanging anchors, the clock that strings them together and what the AI does about them.
## Each part starts from a calm harbour and leaves one: `-- --part=whale|water|squall|anchor|elements|clock|ai|life` runs
## one alone. `-- --art` runs them on the finished look; life needs it.

const PARTS: Array[String] = ["whale", "water", "squall", "anchor", "elements", "clock", "ai", "life"]
const FIRE := 0
const WATER := 1
const EARTH := 2
const AIR := 3
const LIGHTNING := 4
const STEEL := 6
const S := FrostboundSheet.Stage

var _failures: int = 0
var _checks: int = 0
var _harbour: FrostboundHarbourBuilder
var _player: CharacterMovement
var _ai: CharacterMovement
var _brain: AIFighterBrain

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	MatchSettings.training_mode = false
	MatchSettings.game_mode = MatchSettings.GameMode.DUEL
	MatchSettings.start_new_match()
	var art := "_art" if "--art" in OS.get_cmdline_user_args() else ""
	var arena := (load("res://scenes/arenas/duel_frostbound%s.tscn" % art) as PackedScene).instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	_harbour = arena.find_child("Frostbound", true, false) as FrostboundHarbourBuilder
	_player = arena.get_node("Player") as CharacterMovement
	_ai = arena.get_node("AIFighter") as CharacterMovement
	_brain = _ai.get_node("AIFighterBrain") as AIFighterBrain
	_brain.active = false
	_player.get_node("PlayerInput").set_process(false)
	await _wait(1.2)
	var wanted := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--part="):
			wanted = argument.trim_prefix("--part=")
	_check(wanted == "" or wanted in PARTS, "the part asked for exists")
	for part in PARTS:
		if wanted in ["", part]:
			print("[%s]" % part)
			await _calm()
			await call("_test_" + part)
	await _calm()
	print("  %d checks, %d failed" % [_checks, _failures])
	if _failures == 0:
		print("Frostbound Harbour hazard tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _test_whale() -> void:
	var sheet := _harbour.sheets["A_1"]
	var twin := _harbour.sheets["A_2"]
	await _drop(_ai, sheet.global_position + Vector3(2.0, 0.2, 0.5))
	await _drop(_player, twin.global_position + Vector3(1.0, 0.2, 0.0))
	var health := HealthComponent.find_on(_ai)
	var other := HealthComponent.find_on(_player)
	_check(_ai.global_position.y > -0.1 and sheet.stage == S.SOLID, "the sheet holds until the whale comes")
	_harbour.whale.begin("A_1")
	await _wait(0.2)
	_check(sheet.stage == S.CRACKING and twin.stage == S.CRACKING and _harbour.sheets["B_1"].stage == S.SOLID, "it warns at one pair of sheets")
	var zones := get_tree().get_nodes_in_group(&"danger_zone").filter(func(zone: Node) -> bool: return zone.get_parent() is FrostboundSheet)
	_check(zones.size() == 2, "the AI is told to leave both sheets")
	_check(is_equal_approx(health.current_health, health.maximum_health), "the warning itself hurts nobody")
	var top := -INF
	var waited := 0.2
	while waited < 5.0:
		await get_tree().physics_frame
		waited += get_physics_process_delta_time()
		if health.current_health < health.maximum_health:
			break
	_check(absf(waited - FrostboundWhale.WARNING_SECONDS) < 0.35, "it breaches %.1f s after the warning began" % waited)
	# In raw damage: each element takes its own share of a blow (damage_taken).
	var taken := (health.maximum_health - health.current_health) / _share(_ai)
	_check(taken >= 13.9 and taken <= 14.1, "it takes 14 health (%.1f)" % taken)
	for _i in 60:
		await get_tree().physics_frame
		top = maxf(top, _ai.global_position.y)
	_check(top > 1.2, "it throws a fighter up (%.1f m)" % top)
	_check(twin.stage == S.OPEN and is_equal_approx(other.current_health, other.maximum_health), "the opposite sheet breaks without a hit")
	_check(_floor_at(sheet.global_position) < -0.9, "the ice is gone")
	await _calm()
	# A nearly beaten fighter survives, and nobody off the ice is touched.
	await _drop(_ai, sheet.global_position + Vector3(0.0, 0.2, 0.5))
	await _drop(_player, Vector3(0.0, 0.2, 8.0))
	health.set_health(5.0)
	other.reset_to_full()
	_harbour.whale.begin("A_1")
	await _wait(FrostboundWhale.WARNING_SECONDS + 0.3)
	_check(health.is_alive() and health.current_health < 5.0, "a nearly beaten fighter survives it (%.1f left)" % health.current_health)
	_check(is_equal_approx(other.current_health, other.maximum_health), "a fighter beside the sheet is not touched")

func _test_water() -> void:
	var sheet := _harbour.sheets["B_1"]
	var at := sheet.global_position
	_element(_ai, FIRE)
	_element(_player, WATER)
	await _open(sheet)
	_check(sheet.crosses(at + Vector3.LEFT * 9.0, at + Vector3.RIGHT * 9.0) and not sheet.crosses(at + Vector3(-9.0, 0.0, 9.0), at + Vector3(9.0, 0.0, 9.0)), "the AI is told not to cross an open sheet")
	var beside := at + Vector3(-3.6, 0.4, 0.0)
	_ai.global_position = beside
	_ai.velocity = Vector3.ZERO
	var health := HealthComponent.find_on(_ai)
	health.reset_to_full()
	await _wait(0.8)
	_check(_ai.is_wading(), "a fighter in the water wades (y %.2f)" % _ai.global_position.y)
	_check(is_equal_approx(health.current_health, health.maximum_health), "the cold waits a moment")
	await _wait(2.4)
	var taken := (health.maximum_health - health.current_health) / _share(_ai)
	_check(taken >= 4.4 and taken <= 8.0, "then it bites: %.1f health in about 2 s" % taken)
	# A floe is dry.
	var floe := _harbour.markers("FLOE_").map(func(marker: String) -> Vector3: return _harbour.marker(marker)).filter(func(spot: Vector3) -> bool: return sheet.contains(spot))[0] as Vector3
	await _drop(_ai, floe + Vector3.UP * 0.4)
	health.reset_to_full()
	await _wait(1.8)
	_check(absf(_ai.global_position.y - FrostboundSheet.FLOE_Y) < 0.1 and is_equal_approx(health.current_health, health.maximum_health), "a floe is a dry place to stand (y %.2f)" % _ai.global_position.y)
	# Water skates on it.
	var dry := HealthComponent.find_on(_player)
	dry.reset_to_full()
	_player.global_position = at + Vector3(-3.6, 0.3, 0.0)
	_player.velocity = Vector3.ZERO
	await _wait(2.2)
	_check(_player.global_position.y > -0.35 and is_equal_approx(dry.current_health, dry.maximum_health), "a Water fighter stands on it unhurt (y %.2f)" % _player.global_position.y)
	# It freezes by itself, under whoever is still in it.
	await _drop(_player, Vector3(0.0, 0.2, 8.0))
	_ai.global_position = beside
	_ai.velocity = Vector3.ZERO
	sheet.left = 1.2
	await _wait(0.5)
	_check(sheet.stage == S.OPEN and _ai.global_position.y < -0.3, "frost creeps in while the hole is still open")
	await _wait(1.2)
	_check(sheet.stage == S.SOLID and _ai.global_position.y > -0.1 and _ai.is_on_floor(), "whoever is in it ends up on top (y %.2f)" % _ai.global_position.y)
	_check(not sheet.crosses(at + Vector3.LEFT * 9.0, at + Vector3.RIGHT * 9.0), "a frozen sheet is no hazard")
	_check(is_equal_approx(FrostboundSheet.OPEN_SECONDS, 18.0), "it stays open for 18 s")

func _test_squall() -> void:
	var squall := _harbour.squall
	await _drop(_player, Vector3(-3.0, 0.2, 12.0))
	var ridge := _harbour.markers("VIEW_").size()
	_check(ridge > 0, "the map has its markers")
	var side := squall.way
	squall.begin()
	await _wait(0.1)
	_check(squall.way.dot(side) < -0.9, "it comes from the other side than last time")
	# Right behind the low ridge, seen from where the wind comes.
	var lee := _lee_of(Vector3(7.0, 0.0, -6.0), squall.way)
	await _drop(_ai, lee + Vector3.UP * 0.2)
	var from := _player.global_position
	var hidden := _ai.global_position
	await _wait(FrostboundSquall.WARNING_SECONDS - 0.9)
	_check(_player.global_position.distance_to(from) < 0.2, "the warning moves nobody")
	_check(squall.is_sheltered(_ai) and not squall.is_sheltered(_player), "a ridge gives shelter")
	var health := HealthComponent.find_on(_player).current_health
	await _wait(FrostboundSquall.GUSTS * (FrostboundSquall.GUST_SECONDS + FrostboundSquall.LULL_SECONDS) + 1.0)
	var drift := (_player.global_position - from).dot(squall.way)
	_check(drift > 9.0 and drift < 18.0, "standing still in three gusts costs %.1f m" % drift)
	_check(_ai.global_position.distance_to(hidden) < 0.5, "behind the ridge nobody moves (%.1f m)" % _ai.global_position.distance_to(hidden))
	_check(is_equal_approx(HealthComponent.find_on(_player).current_health, health), "it hurts nobody")
	_check(squall.stage == FrostboundSquall.Stage.CALM, "then it is over")
	# Walking beats it.
	await _drop(_player, Vector3(0.0, 0.2, 12.0))
	squall.begin()
	await _wait(FrostboundSquall.WARNING_SECONDS + 0.1)
	from = _player.global_position
	_player.set_move_direction(-squall.way)
	await _wait(1.0)
	_player.set_move_direction(Vector3.ZERO)
	_check((_player.global_position - from).dot(-squall.way) > 0.8, "walking into it still gains ground (%.1f m in 1 s)" % (_player.global_position - from).dot(-squall.way))

func _test_anchor() -> void:
	var anchor := _harbour.anchors[0]
	var foot := anchor.global_position + Vector3.DOWN * (FrostboundAnchor.LENGTH + 1.8)
	foot.y = 0.0
	_check(_harbour.anchors.size() == 2 and anchor.global_position.y > 7.0, "two anchors hang from the booms")
	# Struck from the ship's middle side: it swings out over the open ice.
	var out := (Vector3.ZERO - foot).normalized()
	await _drop(_player, foot - out * 2.4 + Vector3.UP * 0.2)
	await _drop(_ai, foot + out * 3.2 + Vector3.UP * 0.2)
	var health := HealthComponent.find_on(_ai)
	var mine := HealthComponent.find_on(_player)
	health.reset_to_full()
	mine.reset_to_full()
	DamageService.apply_hit(anchor, 8.0, _player, out)
	await _wait(0.1)
	_check(anchor.stage == FrostboundAnchor.Stage.GROANING, "a hit makes it groan first")
	var reach := 0.0
	var other := 0.0
	var steps := 0
	var before := health.current_health
	var hits := 0
	while anchor.stage != FrostboundAnchor.Stage.SETTLING and steps < 600:
		await get_tree().physics_frame
		steps += 1
		var off := (anchor.swinging_at() - anchor.global_position).dot(out)
		reach = maxf(reach, off)
		other = minf(other, off)
		if health.current_health < before - 0.01:
			hits += 1
			_check(before - health.current_health < 14.1 * _share(_ai), "it takes %.1f health" % (before - health.current_health))
			_check(_ai.is_knocked_down() or not _ai.is_on_floor(), "and knocks them down")
			before = health.current_health
	_check(hits >= 1 and hits <= FrostboundAnchor.PASSES, "it meets them at most once a pass (%d)" % hits)
	_check(reach > 4.0 and other < -4.0, "it swings %.1f m out and %.1f m back" % [reach, -other])
	_check(is_equal_approx(mine.current_health, mine.maximum_health), "it spares whoever struck it")
	await _drop(_player, Vector3(0.0, 0.2, 8.0))
	await _drop(_ai, Vector3(0.0, 0.2, -8.0))
	await _wait(FrostboundAnchor.SETTLE_SECONDS)
	_check(anchor.stage == FrostboundAnchor.Stage.HANGING and _solid_at(foot + Vector3.UP * 1.8), "it comes to rest, solid again")
	DamageService.apply_hit(anchor, 8.0, _player, out)
	await _wait(0.2)
	_check(anchor.stage == FrostboundAnchor.Stage.HANGING, "and rests a while before it swings again")

func _test_elements() -> void:
	var sheet := _harbour.sheets["A_1"]
	var near := sheet.global_position + Vector3(-sheet.radii.x - 2.0, 0.2, 0.0)
	await _drop(_ai, Vector3(0.0, 0.2, -12.0))
	_element(_player, FIRE)
	await _drop(_player, near)
	_cast("fire_ember_rush", Vector3.RIGHT)
	await _wait(0.3)
	_check(sheet.stage == S.CRACKING, "Fire starts to melt the sheet it burns")
	await _wait(FrostboundSheet.MELT_SECONDS)
	_check(sheet.stage == S.OPEN and _harbour.sheets["A_2"].stage == S.SOLID, "only that sheet opens")
	_element(_player, WATER)
	_cast("water_glacier_lance", Vector3.RIGHT)
	await _wait(0.8)
	_check(sheet.stage == S.SOLID, "Water's frost closes it at once")
	_cast("water_glacier_lance", Vector3.RIGHT)
	await _wait(0.3)
	_check(sheet.stage == S.SOLID, "frost on whole ice does nothing")
	# Earth calls the whale to the nearest sheet, not twice in a row.
	_element(_player, EARTH)
	await _drop(_player, _harbour.sheets["B_2"].global_position + Vector3(8.0, 0.2, -4.0))
	_harbour.whale._since_called = FrostboundWhale.CALL_EVERY
	_cast("earth_quake_drum", Vector3.RIGHT)
	await _wait(0.2)
	_check(_harbour.whale.stage == FrostboundWhale.Stage.WARNING and _harbour.whale.target == "B_2", "a quake calls the whale to the nearest sheet (%s)" % _harbour.whale.target)
	await _calm()
	_cast("earth_quake_drum", Vector3.RIGHT)
	await _wait(0.2)
	_check(_harbour.whale.stage == FrostboundWhale.Stage.CALM, "it does not come again right away")
	# Air turns the squall.
	_element(_player, AIR)
	await _drop(_player, Vector3(0.0, 0.2, 8.0))
	var way := _harbour.squall.way
	_cast("air_wind_plate", Vector3.FORWARD)
	await _wait(0.1)
	_check(_harbour.squall.way.is_equal_approx(way), "in still air a gust turns nothing")
	_harbour.squall.begin()
	await _wait(0.1)
	_cast("air_wind_plate", Vector3.FORWARD)
	await _wait(0.1)
	_check(_harbour.squall.way.dot(Vector3.FORWARD) > 0.95, "Air turns the squall the way they aim")
	await _calm()
	# Lightning charges an anchor.
	_element(_player, LIGHTNING)
	var anchor := _harbour.anchors[0]
	var foot := Vector3(anchor.global_position.x, 0.0, anchor.global_position.z)
	var out := -foot.normalized()
	await _drop(_player, foot + out * 7.0 + Vector3.UP * 0.2)
	await _drop(_ai, foot + out.rotated(Vector3.UP, 1.2) * 2.6 + Vector3.UP * 0.2)
	var health := HealthComponent.find_on(_ai)
	var mine := HealthComponent.find_on(_player)
	health.reset_to_full()
	mine.reset_to_full()
	_cast("lightning_thunder_needle", -out)
	await _wait(0.1)
	_check(anchor.charge_left > 3.0, "Lightning charges the anchor")
	await _wait(FrostboundAnchor.CHARGE_SECONDS + 0.2)
	var taken := (health.maximum_health - health.current_health) / _share(_ai)
	_check(taken >= 15.9 and taken <= 28.1, "it arcs at a rival beside it (%.0f health in all)" % taken)
	_check(is_equal_approx(mine.current_health, mine.maximum_health) and anchor.charge_left <= 0.0, "it spares the caster, then the charge is gone")
	# Steel's thrown sword sets it swinging.
	_element(_player, STEEL)
	_cast("steel_long_blade", -out)
	await _wait(0.1)
	_check(anchor.stage == FrostboundAnchor.Stage.GROANING, "Steel's thrown sword sets the anchor off")

func _test_clock() -> void:
	var whale := _harbour.whale
	await _drop(_player, Vector3(0.0, 0.2, 4.0))
	await _drop(_ai, Vector3(0.0, 0.2, -4.0))
	whale._clock = 0.0
	whale._calm_for = 0.3
	whale._last_pair = "A"
	await _wait(0.6)
	_check(whale.stage == FrostboundWhale.Stage.WARNING and whale.target.begins_with("B"), "the clock sends the whale, to the other pair than last time")
	await _wait(FrostboundWhale.WARNING_SECONDS + FrostboundWhale.SQUALL_AFTER + 0.3)
	_check(_harbour.squall.stage == FrostboundSquall.Stage.WARNING, "the squall follows")
	_check(_harbour.sheets[whale.target].stage == S.OPEN, "while the water is open")
	_check(whale._calm_for >= 47.0 and whale.stage == FrostboundWhale.Stage.CALM, "then the whale leaves them alone for %.0f s" % whale._calm_for)
	await _calm()
	_harbour.stand_still()
	whale._clock = 1000.0
	_harbour.anchors[0].loosen(_player)
	await _wait(0.5)
	_check(whale.stage == FrostboundWhale.Stage.CALM and _harbour.anchors[0].stage == FrostboundAnchor.Stage.HANGING, "stand_still() keeps the harbour quiet")
	whale._clock = 0.0
	if _harbour.sun != null:
		_check(_harbour.sun.held, "and the sun waits")
		_harbour.sun.held = false
	for node: Node in [whale, _harbour.squall] + _harbour.anchors:
		node.set_physics_process(true)

func _test_ai() -> void:
	var waited := 0.0
	while get_tree().get_first_node_in_group(&"navigation_ready") == null and waited < 30.0:
		await _wait(0.25)
		waited += 0.25
	_element(_ai, FIRE)
	_brain.threat_reaction_chance = 1.0
	var sheet := _harbour.sheets["A_1"]
	await _drop(_ai, sheet.global_position + Vector3(-3.0, 0.2, 0.0))
	await _drop(_player, Vector3(0.0, 0.2, 13.0))
	_harbour.whale.begin("A_1")
	_brain.active = true
	await _wait(FrostboundWhale.WARNING_SECONDS - 0.1)
	_check(not sheet.contains(_ai.global_position), "the AI leaves the sheet before the whale comes (at %s)" % _ai.global_position.snapped(Vector3.ONE * 0.1))
	_brain.active = false
	await _calm()
	# The open water lies between them: it comes round.
	await _open(sheet)
	sheet.left = 60.0
	await _drop(_player, sheet.global_position + Vector3(0.0, 0.2, sheet.radii.y + 4.0))
	await _drop(_ai, sheet.global_position + Vector3(0.0, 0.2, -sheet.radii.y - 3.0))
	var wet := 0.0
	var seconds := 0.0
	_brain.active = true
	while seconds < 14.0:
		await get_tree().physics_frame
		seconds += get_physics_process_delta_time()
		HealthComponent.find_on(_player).reset_to_full()
		if sheet.in_water(_ai.global_position):
			wet += get_physics_process_delta_time()
	_brain.active = false
	_ai.set_move_direction(Vector3.ZERO)
	_check(wet < 3.0, "the AI keeps out of the open water (%.1f of 14 s in it)" % wet)

func _test_life() -> void:
	if _harbour.life == null:
		print("  (life needs --art)")
		return
	var life := _harbour.life
	await _wait(0.1)
	_check(life.seals.size() == 4 and life.birds.size() == 8 and life.fox != null, "seals, guillemots and a fox live here")
	_check(life.birds.all(func(bird: FrostboundGuillemot) -> bool: return bird.visible and bird.global_position.y > 0.8 and bird.global_position.y < 14.0), "every bird found a place to stand or is flying")
	for hole in FrostboundLife.HOLES:
		var at := Vector3(hole.x, 0.0, hole.y)
		_check(Geometry2D.is_point_in_polygon(Vector2(at.x + hole.z * 3.0, at.z + hole.w * 3.0), _harbour._course("CLIFF_")) and not _harbour.over_thin_ice(at, 0.6) and absf(_floor_at(at)) < 0.1, "the breathing hole at %s lies on solid floor inside the cliffs" % at)
	var seal := life.seals[0]
	_check(seal.mode == FrostboundSeal.Mode.BASKING, "a seal basks while nobody is near")
	await _drop(_player, seal.global_position + Vector3(-5.0, 0.2, 2.0))
	_check(seal.mode != FrostboundSeal.Mode.BASKING, "it leaves when a fighter comes up")
	await _wait(1.4)
	_check(seal.mode == FrostboundSeal.Mode.UNDER, "and slips under the ice")
	await _drop(_player, Vector3(0.0, 0.2, 10.0))
	seal._under_for = 0.0
	await _wait(FrostboundSeal.RISE_SECONDS + 0.5)
	_check(seal.mode == FrostboundSeal.Mode.BASKING, "it comes back once it is quiet")
	var bird := life.birds[0]
	bird.startle(0.0)
	await _wait(0.5)
	_check(bird.mode == FrostboundGuillemot.Mode.FLYING, "a frightened bird takes off")
	bird._wait = 0.0
	await _wait(9.0)
	_check(bird.mode != FrostboundGuillemot.Mode.FLYING or bird._clock < 9.0, "and settles again")
	_harbour.whale.begin("B_1")
	await _wait(1.5)
	_check(life.fright > 0.9, "the fish scatter before the whale comes")
	var before := _harbour.sun.hour
	await _wait(2.0)
	_check(_harbour.sun.hour > before, "the sun sinks")
	_harbour.sun.set_hour(1.0)
	var energy := (_harbour.get_parent().get_node("Sun") as DirectionalLight3D).light_energy
	_check(energy > 0.9 and energy < 1.3, "dusk stays bright enough to fight in (%.2f)" % energy)
	_harbour.sun.set_hour(before)
	for sound: String in ["ping", "crack", "burst", "breach", "whale_song", "groan", "blow", "freeze", "steam", "foghorn", "chain_groan", "anchor_swing", "bell", "seal", "guillemot", "gale_loop", "harbour_loop", "lapping_loop"]:
		_check(get_tree().root.get_node("Sfx").call("has_sound", StringName("frostbound_" + sound)), "the sound %s exists" % sound)

# --- Helpers -----------------------------------------------------------------------------

## Everything back as at the start: ice whole, no whale, no wind, anchors at rest, fighters whole and free.
func _calm() -> void:
	_brain.active = false
	_harbour.whale._squall_in = INF
	if _harbour.whale.stage == FrostboundWhale.Stage.WARNING:
		await _wait(FrostboundWhale.WARNING_SECONDS + 0.1)
	if _harbour.whale.stage == FrostboundWhale.Stage.BREACH:
		_harbour.whale._clock = FrostboundWhale.BREACH_SECONDS
	_harbour.squall.stage = FrostboundSquall.Stage.CALM
	for anchor in _harbour.anchors:
		anchor.charge_left = 0.0
		if anchor.stage in [FrostboundAnchor.Stage.GROANING, FrostboundAnchor.Stage.SWINGING]:
			anchor.stage = FrostboundAnchor.Stage.SWINGING
			anchor._clock = FrostboundAnchor.PASS_SECONDS * FrostboundAnchor.PASSES
	await _wait(0.1)
	_harbour.whale._squall_in = INF
	for sheet: FrostboundSheet in _harbour.sheets.values():
		if sheet.stage == S.CRACKING:
			await _wait(FrostboundSheet.MELT_SECONDS + 0.1)
		sheet.left = 0.0
	var waited := 0.0
	await _drop(_player, _harbour.spawn_position(0) + Vector3.UP * 0.2)
	await _drop(_ai, _harbour.spawn_position(1) + Vector3.UP * 0.2)
	while _harbour.anchors.any(func(anchor: FrostboundAnchor) -> bool: return anchor.stage != FrostboundAnchor.Stage.HANGING) and waited < 6.0:
		await _wait(0.1)
		waited += 0.1
	for anchor in _harbour.anchors:
		anchor.rest_left = 0.0
	_harbour.whale._clock = 0.0
	_harbour.whale._calm_for = 1000.0
	if _harbour.life != null:                                   # earlier fights may have sent them off
		_harbour.sun.set_hour(0.0)
		_harbour.life._fright_goal = 0.0
		for seal in _harbour.life.seals:
			if seal.mode != FrostboundSeal.Mode.BASKING:
				seal._body.visible = true
				seal._clock = FrostboundSeal.RISE_SECONDS
				seal.mode = FrostboundSeal.Mode.RISING
	for fighter: CharacterMovement in [_player, _ai]:
		_element(fighter, FIRE)                                 # others take more or less from the same hit
		HealthComponent.find_on(fighter).reset_to_full()

func _open(sheet: FrostboundSheet) -> void:
	sheet.melt()
	await _wait(FrostboundSheet.MELT_SECONDS + 0.2)
	_check(sheet.stage == S.OPEN, "%s is open" % sheet.name)

## Just downwind of whatever stands at `at`.
func _lee_of(at: Vector3, way: Vector3) -> Vector3:
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(at.x, 0.6, at.z) + way * 6.0, Vector3(at.x, 0.6, at.z), 1, [_player.get_rid(), _ai.get_rid()]))
	_check(not hit.is_empty(), "there is a ridge at %s" % at)
	var face := hit.get("position", at) as Vector3
	return Vector3(face.x, 0.0, face.z) + way * 0.9

func _cast(move: String, way: Vector3) -> void:
	var aim := AimContext.new()
	aim.direction = way
	_harbour.elements.react(_player, load("res://resources/abilities/%s/%s.tres" % [move.get_slice("_", 0), move]) as AbilityDefinition, aim)

func _element(fighter: CharacterMovement, index: int) -> void:
	(fighter.get_node("AbilityController") as AbilityController).loadout = MatchSettings.element_loadout(index)

func _floor_at(at: Vector3) -> float:
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.0, at + Vector3.DOWN * 3.0, 1, [_player.get_rid(), _ai.get_rid()]))
	return (hit.position as Vector3).y if not hit.is_empty() else -INF

func _solid_at(at: Vector3) -> bool:
	return not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.LEFT * 3.0, at, 1, [_player.get_rid(), _ai.get_rid()])).is_empty()

func _drop(fighter: CharacterMovement, at: Vector3) -> void:
	for attempt in 6:
		fighter.set_move_direction(Vector3.ZERO)
		fighter.global_position = at
		fighter.velocity = Vector3.ZERO
		await _wait(0.45)
		if Vector2(fighter.global_position.x - at.x, fighter.global_position.z - at.z).length() < 0.3 and fighter.is_on_floor() and not fighter.is_knocked_down():
			return

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, true).timeout

func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("  ok: " + label)
	else:
		_failures += 1
		push_error("Frostbound hazard check failed: " + label)

## How much of a blow a fighter's element lets through (damage_taken).
func _share(fighter: CharacterMovement) -> float:
	return (fighter.get_node("AbilityController") as AbilityController).get_element().damage_taken
