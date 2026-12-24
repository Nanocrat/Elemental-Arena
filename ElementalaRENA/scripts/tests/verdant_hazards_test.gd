extends Node3D
## Headless checks for the reworked Verdant Valley's hazards and element reactions (finished look).
## The parts don't depend on each other; `-- --part=flood|rocks|fire|elements` runs one alone.

const DUEL: PackedScene = preload("res://scenes/arenas/duel_verdant_art.tscn")
const PARTS: Array[String] = ["flood", "rocks", "fire", "elements"]
const FIRE := 0
const WATER := 1
const EARTH := 2
const AIR := 3
const LIGHTNING := 4

var _failures: int = 0
var _valley: VerdantValleyBuilder
var _player: CharacterMovement
var _ai: CharacterMovement
var _brain: AIFighterBrain

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	MatchSettings.training_mode = false
	MatchSettings.game_mode = MatchSettings.GameMode.DUEL
	MatchSettings.start_new_match()
	var arena := DUEL.instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	_valley = arena.get_node("VerdantArtEnvironment/Verdant") as VerdantValleyBuilder
	_player = arena.get_node("Player") as CharacterMovement
	_ai = arena.get_node("AIFighter") as CharacterMovement
	_brain = _ai.get_node("AIFighterBrain") as AIFighterBrain
	_brain.active = false
	# The rival's element is random, and some take more damage or none from a hazard: fix it.
	(_ai.get_node("AbilityController") as AbilityController).loadout = MatchSettings.element_loadout(FIRE)
	_player.get_node("PlayerInput").set_process(false)
	await _wait(1.2)
	for part in PARTS:
		var wanted := true
		for argument in OS.get_cmdline_user_args():
			if argument.begins_with("--part="):
				wanted = argument == "--part=" + part
		if wanted:
			print("[%s]" % part)
			await call("_test_" + part)
	if _failures == 0:
		print("Verdant Valley hazard tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _test_flood() -> void:
	var flood := _valley.flood
	var river := _valley.river
	var spot := river.point_at(30.0)
	_element(FIRE)
	_check(not flood.contains(spot) and not flood.crosses(spot + Vector3.LEFT * 9.0, spot + Vector3.RIGHT * 9.0), "a calm river is no hazard")
	# On the log you are above the wave; in the river you are carried off.
	await _drop(_ai, spot + Vector3.UP)
	await _drop(_player, _valley.marker("VIEW_Log") + Vector3.UP)
	var health := HealthComponent.find_on(_ai)
	var dry := HealthComponent.find_on(_player).current_health
	var before := health.current_health
	var from := river.locate(_ai.global_position).x
	flood.begin()
	var waited := 0.0
	_check(flood.stage == ValleyFlood.Stage.WARNING, "the flood warns first")
	_check(flood.contains(spot) and flood.crosses(spot + Vector3.LEFT * 9.0, spot + Vector3.RIGHT * 9.0), "the AI is told not to cross a rising river")
	while health.current_health >= before and waited < 8.0:
		await get_tree().physics_frame
		waited += get_physics_process_delta_time()
	_check(waited > ValleyFlood.WARNING_SECONDS and waited < 7.0, "the wave arrives %.1f s after the warning began" % waited)
	await _wait(2.0)
	var carried := river.locate(_ai.global_position).x - from
	_check(carried > 5.0, "it carries a fighter downstream (%.1f m)" % carried)
	_check(before - health.current_health <= 14.0, "it takes a little health (%.1f)" % (before - health.current_health))
	_check(is_equal_approx(HealthComponent.find_on(_player).current_health, dry), "a fighter on the log stays dry")
	await _calm(flood)

	# It never finishes a fighter, and Water rides it.
	await _drop(_ai, spot + Vector3.UP)
	health.set_health(3.0)
	_element(WATER)
	await _drop(_player, river.point_at(24.0) + Vector3.UP * 1.5)
	dry = HealthComponent.find_on(_player).current_health
	var rider := river.locate(_player.global_position).x
	flood.begin()
	await _wait(6.0)
	_check(health.is_alive() and health.current_health < 3.0, "a nearly beaten fighter survives it (%.1f left)" % health.current_health)
	_check(is_equal_approx(HealthComponent.find_on(_player).current_health, dry), "Water benders take nothing from it")
	_check(river.locate(_player.global_position).x - rider > 5.0, "Water benders ride it (%.1f m)" % (river.locate(_player.global_position).x - rider))
	health.set_health(health.maximum_health)
	await _calm(flood)

	# The log: breaks, leaves a gap, comes back with the next flood once the spot is clear.
	_element(FIRE)
	var fallen := _valley.fallen_log
	var deck := _valley.marker("VIEW_Log")
	_check(_floor_at(deck) > 0.5, "the log is a solid crossing")
	DamageService.apply_hit(fallen, 50.0, _player, Vector3.FORWARD)
	_check(not fallen.broken, "one hit does not break it")
	DamageService.apply_hit(fallen, 50.0, _player, Vector3.FORWARD)
	await _wait(0.2)
	_check(fallen.broken and _floor_at(deck) < -0.8, "a second one does, and the crossing is gone")
	await _drop(_ai, Vector3(4.0, 0.5, 4.0))
	flood.begin()
	await _wait(ValleyFlood.WARNING_SECONDS + 1.0)
	_player.global_position = Vector3(deck.x, -1.2, deck.z)
	_player.velocity = Vector3.ZERO
	for _i in range(100):
		_player.global_position = Vector3(deck.x, -1.2, deck.z)
		await get_tree().physics_frame
	await _wait(0.0)
	_check(fallen.broken or absf(_player.global_position.y + 1.2) > 0.5, "the new log waits while someone stands in its place")
	await _drop(_player, Vector3(0.0, 0.5, 6.0))
	await _calm(flood)
	await _wait(0.6)
	_check(not fallen.broken and _floor_at(deck) > 0.5, "the flood brings a new log")

	# The AI gets out of the way.
	_brain.threat_reaction_chance = 1.0
	await _drop(_ai, spot + Vector3.UP)
	await _drop(_player, spot + Vector3(14.0, 1.0, 0.0))
	flood.begin()
	_brain.active = true
	await _wait(ValleyFlood.WARNING_SECONDS)
	var out := river.locate(_ai.global_position).y
	_brain.active = false
	_check(out > river.half_width, "the AI leaves the river in time (%.1f m from its middle)" % out)

func _test_rocks() -> void:
	_element(FIRE)
	var boulder := _valley.boulders[1]
	_check(_valley.boulders.size() == 3, "three loose boulders")
	await _drop(_player, boulder.global_position + Vector3(-2.6, 0.6, 0.0))
	await _drop(_ai, Vector3(-25.8, 1.0, boulder.global_position.z + 1.0))
	var mine := HealthComponent.find_on(_player).current_health
	var health := HealthComponent.find_on(_ai)
	var before := health.current_health
	DamageService.apply_hit(boulder, 8.0, _player, Vector3.RIGHT)
	_check(boulder.stage == ValleyBoulder.Stage.ROCKING, "a struck boulder rocks first")
	await _wait(0.5)
	_check(is_equal_approx(health.current_health, before), "nobody is hurt during the warning")
	var downed := false
	var furthest := -99.0
	for _i in range(260):
		await get_tree().physics_frame
		downed = downed or _ai.is_knocked_down()
		if boulder.stage == ValleyBoulder.Stage.ROLLING:
			furthest = maxf(furthest, (boulder.get("_visual") as Node3D).global_position.x)
	_check(health.current_health < before, "it hits the fighter below (%.1f)" % (before - health.current_health))
	_check(downed, "it knocks them down")
	_check(is_equal_approx(HealthComponent.find_on(_player).current_health, mine), "it spares whoever set it off")
	_check(furthest > -20.0, "it rolls through the river (to x %.1f)" % furthest)
	_check(boulder.stage == ValleyBoulder.Stage.GONE and _floor_at(boulder.global_position) < 4.3, "it breaks up and its place is empty")
	boulder.set("_clock", ValleyBoulder.RESTOCK_SECONDS)
	await _wait(1.0)
	_check(boulder.stage == ValleyBoulder.Stage.GONE, "no boulder drops on a fighter's head")
	await _drop(_player, Vector3(0.0, 0.5, 6.0))
	await _wait(1.8)
	_check(boulder.stage == ValleyBoulder.Stage.REST and _floor_at(boulder.global_position) > 5.0, "a new one drops in once the spot is clear")
	# Earth shakes one loose from a distance.
	_element(EARTH)
	await _drop(_player, Vector3(-26.0, 0.8, -8.0))
	_cast(&"r", Vector3(-22.0, 0.5, -8.0))
	await _wait(0.3)
	var loose := 0
	for stone in _valley.boulders:
		loose += int(stone.stage != ValleyBoulder.Stage.REST)
	_check(loose == 1, "Earth's slam shakes one boulder loose (%d)" % loose)

func _test_fire() -> void:
	var terrain := get_tree().get_first_node_in_group(&"flammable_terrain") as VerdantArt
	var patch := _valley.marker("GRASS_01")
	_check(terrain != null and terrain.is_flammable(patch), "the tall grass burns")
	_check(not terrain.is_flammable(_valley.river.point_at(30.0)), "the river does not")
	_check(not terrain.is_flammable(_valley.marker("VIEW_Tree")), "the tree platform does not")
	_check(absf(terrain.ground_height(patch.x, patch.z) - patch.y) < 0.4, "flames stand on the ground")
	_element(AIR)
	await _drop(_player, patch + Vector3(0.0, 1.0, 5.0))
	await _drop(_ai, patch + Vector3.UP)
	var before := HealthComponent.find_on(_ai).current_health
	_check(GrassFire.ignite_at(get_tree(), patch, _player), "it lights")
	var fire := GrassFire.get_for(get_tree())
	await _wait(1.0)
	_check(HealthComponent.find_on(_ai).current_health < before, "standing in it hurts")
	var count := fire.burning_count()
	_cast(&"q", patch)
	await _wait(0.2)
	_check(fire.burning_count() >= count + 2, "Air's gale drives the fire on (%d -> %d patches)" % [count, fire.burning_count()])
	await _drop(_ai, Vector3(0.0, 0.5, 0.0))
	await _wait(6.0)
	_check(terrain.burnt_at(patch.x, patch.z) > 0.95, "the grass there is burnt away")
	_check(not GrassFire.ignite_at(get_tree(), patch, _player), "burnt grass can't light again")
	var waited := 0.0
	while fire.burning_count() > 0 and waited < 30.0:
		await _wait(0.5)
		waited += 0.5
	_check(fire.burning_count() == 0, "the fire dies out by itself (%d patches burnt)" % fire.burnt_count())

func _test_elements() -> void:
	var elements := _valley.elements
	var river := _valley.river
	var spot := river.point_at(34.0)
	_element(WATER)
	await _drop(_player, spot + Vector3(7.0, 1.5, 0.0))
	await _drop(_ai, spot + Vector3.UP)
	_cast(&"f", spot)
	await _wait(0.6)
	_check(elements.ice_count() == 1, "Water's frost freezes a crossing")
	_check(_ai.global_position.y > river.surface_height, "a fighter in the way is lifted onto the ice (y %.2f)" % _ai.global_position.y)
	_element(FIRE)
	await _drop(_player, spot + Vector3.UP * 1.0)
	_check(_player.is_on_floor() and not _player.is_wading(), "anyone can walk on the ice (y %.2f)" % _player.global_position.y)
	_valley.flood.begin()
	await _wait(ValleyFlood.WARNING_SECONDS + 34.0 / ValleyFlood.SPEED + 0.3)
	_check(elements.ice_count() == 0, "the flood smashes the ice")
	await _calm(_valley.flood)

	_element(LIGHTNING)
	await _drop(_player, spot + Vector3(7.5, 1.5, 0.0))
	await _drop(_ai, spot + Vector3.UP)
	var health := HealthComponent.find_on(_ai)
	health.set_health(100.0)
	elements.react(_player, load("res://resources/abilities/lightning/lightning_thunder_needle.tres") as AbilityDefinition, _aim(spot))
	_check(elements.is_charged(), "Lightning charges the river")
	await _wait(3.4)
	_check(health.current_health < 95.0 and health.current_health > 70.0, "it shocks whoever stands in the water (%.0f left)" % health.current_health)
	_check(not elements.is_charged(), "the charge fades")
	health.set_health(100.0)
	await _drop(_ai, spot + Vector3(9.0, 1.5, 2.0))
	elements.react(_player, load("res://resources/abilities/lightning/lightning_thunder_needle.tres") as AbilityDefinition, _aim(spot))
	await _wait(1.5)
	_check(is_equal_approx(health.current_health, 100.0), "the bank is safe")

# --- Helpers -----------------------------------------------------------------------------

func _element(index: int) -> void:
	(_player.get_node("PlayerInput") as PlayerInput)._select_element(index)

func _aim(at: Vector3) -> AimContext:
	var origin := _player.global_position + Vector3.UP * 1.3
	var aim := AimContext.new(origin, at - origin)
	aim.target_position = at
	aim.has_target_position = true
	return aim

func _cast(ability_id: StringName, at: Vector3) -> void:
	var abilities := _player.get_node("AbilityController") as AbilityController
	_check(abilities.begin_ability(ability_id, _aim(at)), "%s casts %s" % [abilities.get_element().element_id, abilities.get_ability(ability_id).display_name])

## Height of the first solid surface under a point (from 2 m above it).
func _floor_at(at: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.0, at + Vector3.DOWN * 6.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return (hit.position as Vector3).y if not hit.is_empty() else -INF

func _calm(flood: ValleyFlood) -> void:
	while flood.stage != ValleyFlood.Stage.CALM:
		await _wait(0.2)

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

func _drop(fighter: CharacterMovement, at: Vector3) -> void:
	fighter.set_move_direction(Vector3.ZERO)
	fighter.global_position = at
	fighter.velocity = Vector3.ZERO
	await _wait(0.9)

func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok: " + label)
	else:
		_failures += 1
		push_error("Valley hazard check failed: " + label)
