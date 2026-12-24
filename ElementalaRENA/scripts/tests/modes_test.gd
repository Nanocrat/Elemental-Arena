extends Node3D
## Headless checks for the offline game modes (Free-for-all, 2 vs 2, 3 vs 3 with AI bots on the
## Grand Dojo's full map): seats, teams, spawns, friendly fire and how a round is decided.

var _failures: int = 0

func _ready() -> void:
	await _run()
	MatchSettings.game_mode = MatchSettings.GameMode.DUEL
	if _failures == 0:
		print("Mode tests passed.")
	get_tree().quit(1 if _failures > 0 else 0)

func _run() -> void:
	_test_settings()
	await _test_ffa()
	await _test_teams(MatchSettings.GameMode.TEAMS_2V2, 4)
	await _test_teams(MatchSettings.GameMode.TEAMS_3V3, 6)
	for map in [0, 1, 2, 3]:
		await _test_other_map(map)
	await _test_valley()
	_test_draft_and_gauntlet_rules()
	await _test_king_of_the_hill()
	for map in range(MatchSettings.MAP_SCENES.size()):
		await _test_shrine(map)
	await _test_gauntlet_carry()

## Element Draft and Gauntlet bookkeeping in MatchSettings (D41).
func _test_draft_and_gauntlet_rules() -> void:
	MatchSettings.training_mode = false
	MatchSettings.free_element_switching = true
	MatchSettings.game_mode = MatchSettings.GameMode.ELEMENT_DRAFT
	MatchSettings.start_new_match()
	_check(not MatchSettings.is_multi_fighter() and MatchSettings.fighter_count() == 2, "Element Draft is a 1v1")
	var seen: Dictionary = {}
	for round_index in range(MatchSettings.ELEMENT_IDS.size()):
		MatchSettings.round_number = round_index + 1
		seen[MatchSettings.player_round_element()] = true
	_check(seen.size() == MatchSettings.ELEMENT_IDS.size(), "a draft deals every element once over six rounds")
	_check(not MatchSettings.element_switching_allowed(), "no element switching in a draft")
	MatchSettings.game_mode = MatchSettings.GameMode.GAUNTLET
	MatchSettings.ai_difficulty = 0
	MatchSettings.start_new_match()
	_check(not MatchSettings.record_round(true) and not MatchSettings.record_round(true), "a gauntlet goes on while you win")
	_check(MatchSettings.rival_difficulty() == 1, "rivals get harder every two stages")
	var rivals: Dictionary = {}
	for stage in range(MatchSettings.GAUNTLET_STAGES):
		MatchSettings.round_number = stage + 1
		rivals[MatchSettings.get_rival_element()] = true
	_check(rivals.size() == MatchSettings.GAUNTLET_STAGES, "each gauntlet stage is a different element")
	MatchSettings.round_number = 3
	_check(MatchSettings.record_round(false), "one loss ends the run")
	MatchSettings.start_new_match()
	for stage in range(MatchSettings.GAUNTLET_STAGES - 1):
		MatchSettings.record_round(true)
	_check(MatchSettings.record_round(true) and MatchSettings.player_score == MatchSettings.GAUNTLET_STAGES, "clearing all six stages wins the gauntlet")
	MatchSettings.ai_difficulty = 1
	MatchSettings.game_mode = MatchSettings.GameMode.DUEL

func _test_king_of_the_hill() -> void:
	var parts := await _arena(MatchSettings.GameMode.KING_OF_THE_HILL, 1)
	var arena_match := parts[1] as ArenaMatch
	var hill := arena_match.get_hill()
	_check(hill != null and hill.is_inside_tree(), "King of the Hill puts a shrine in the arena")
	if hill == null:
		await _close(parts)
		return
	_check(arena_match.get_node_or_null("HUD/HillMeter") != null, "and its meter on the HUD")
	var player := arena_match.player
	var rival := arena_match.opponent
	(rival.get_node("AIFighterBrain") as AIFighterBrain).active = false
	rival.global_position = hill.global_position + Vector3(0.0, 0.5, HillZone.RADIUS + 6.0)
	player.global_position = hill.global_position + Vector3.UP * 0.5
	await get_tree().create_timer(0.8).timeout
	_check(hill.holder == player and hill.progress_of(player) > 0.0, "standing on the shrine alone fills your meter (%.2f)" % hill.progress_of(player))
	var rival_body := rival as CharacterMovement
	rival_body.set_move_direction(Vector3.ZERO)
	rival_body.velocity = Vector3.ZERO
	rival.global_position = hill.global_position + Vector3(2.0, 0.5, 0.0)
	await get_tree().create_timer(0.3).timeout
	var held := hill.progress_of(player)
	await get_tree().create_timer(0.5).timeout
	_check(hill.contested and is_equal_approx(hill.progress_of(player), held), "two fighters on it contest it and nothing fills")
	rival.global_position = hill.global_position + Vector3(0.0, 0.5, HillZone.RADIUS + 6.0)
	hill.progress[player] = 0.97
	await get_tree().create_timer(1.0).timeout
	_check(arena_match.state != ArenaMatch.State.FIGHTING and MatchSettings.player_score == 1, "a full meter takes the round")
	await _close(parts)

## The shrine lies on the ground on every map, and a fighter dropped on it can hold it.
func _test_shrine(map: int) -> void:
	var parts := await _arena(MatchSettings.GameMode.KING_OF_THE_HILL, map, true)
	var hill := (parts[1] as ArenaMatch).get_hill()
	var player := (parts[1] as ArenaMatch).player as CharacterMovement
	player.global_position = hill.global_position + Vector3.UP * 0.5
	player.velocity = Vector3.ZERO
	await get_tree().create_timer(1.0).timeout
	_check(player.is_on_floor() and absf(player.global_position.y - hill.global_position.y) < 0.5 and hill.holder == player,
		"%s: the shrine lies on the ground and can be held (%.1v)" % [MatchSettings.MAP_NAMES[map], hill.global_position])
	await _close(parts)

func _test_gauntlet_carry() -> void:
	MatchSettings.game_mode = MatchSettings.GameMode.GAUNTLET
	MatchSettings.map_index = 1
	MatchSettings.start_new_match()
	MatchSettings.record_round(true)
	MatchSettings.player_carry_health = 0.5
	var arena := (load(MatchSettings.get_map_scene()) as PackedScene).instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	await get_tree().create_timer(0.6).timeout
	var health := HealthComponent.find_on(arena.get_node("Player"))
	_check(is_equal_approx(health.current_health, health.maximum_health * 0.5), "a gauntlet stage starts with the health you carried over")
	var brain := arena.get_node("AIFighter/AIFighterBrain") as AIFighterBrain
	_check(brain.difficulty == MatchSettings.rival_difficulty(), "and the rival at the stage's difficulty")
	await _close([arena])

func _test_settings() -> void:
	MatchSettings.training_mode = false
	MatchSettings.map_index = 0
	MatchSettings.game_mode = MatchSettings.GameMode.DUEL
	_check(MatchSettings.fighter_count() == 2 and MatchSettings.get_map_scene() == MatchSettings.MAP_SCENES[0], "Duel: two fighters on the chosen map")
	MatchSettings.game_mode = MatchSettings.GameMode.FFA
	_check(MatchSettings.fighter_count() == MatchSettings.FFA_FIGHTERS and MatchSettings.get_map_scene() == MatchSettings.MAP_SCENES[0],
		"Free-for-all: %d fighters on the chosen map" % MatchSettings.FFA_FIGHTERS)
	MatchSettings.training_mode = true
	_check(not MatchSettings.is_multi_fighter(), "training is always a duel")
	MatchSettings.training_mode = false

## Loads the mode's arena (no countdown, AI off) and returns [arena, match].
func _arena(mode: int, map: int = MatchSettings.DOJO_MAP, still: bool = false) -> Array:
	MatchSettings.game_mode = mode
	MatchSettings.map_index = map
	MatchSettings.rounds_to_win = 2
	MatchSettings.start_new_match()
	var arena := (load(MatchSettings.get_map_scene()) as PackedScene).instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	for brain in arena.find_children("*", "AIFighterBrain", true, false) if still else []:
		(brain as AIFighterBrain).active = false
	await get_tree().create_timer(0.6).timeout
	return [arena, arena.get_node("ArenaMatch")]

## The Verdant Valley has its own spawns: every fighter starts apart, on dry ground, and the shrine is on land.
func _test_valley() -> void:
	for mode in [MatchSettings.GameMode.FFA, MatchSettings.GameMode.TEAMS_3V3, MatchSettings.GameMode.KING_OF_THE_HILL]:
		var parts := await _arena(mode, 0, true)
		var arena_match := parts[1] as ArenaMatch
		var fighters := arena_match.fighters
		var label := MatchSettings.MODE_NAMES[mode]
		_check(fighters.size() == MatchSettings.fighter_count(), "%s in the valley has %d fighters" % [label, fighters.size()])
		var closest := INF
		for a in range(fighters.size()):
			var fighter := fighters[a] as CharacterMovement
			_check(fighter.is_on_floor() and not fighter.is_wading(), "%s stands on dry ground (%.1v)" % [fighter.name, fighter.global_position])
			for b in range(a + 1, fighters.size()):
				closest = minf(closest, fighter.global_position.distance_to(fighters[b].global_position))
		_check(closest > 2.5, "and nobody starts on top of another (closest %.1f m)" % closest)
		if mode == MatchSettings.GameMode.KING_OF_THE_HILL:
			var hill := arena_match.get_hill().global_position
			var player := arena_match.player as CharacterMovement
			player.global_position = hill + Vector3.UP
			player.velocity = Vector3.ZERO
			await get_tree().create_timer(1.0).timeout
			_check(player.is_on_floor() and not player.is_wading() and player.global_position.distance_to(hill) < 1.0, "you can stand dry on the shrine (%.1v)" % hill)
		await _close(parts)

func _close(parts: Array) -> void:
	get_tree().paused = false
	var feel := get_tree().root.get_node_or_null(^"GameFeel")
	if feel != null:
		feel.call("reset_time")
	(parts[0] as Node).queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

func _rival_plate_visible(arena_match: ArenaMatch) -> bool:
	var hud := arena_match.get_node("HUD") as MatchHud
	var plate := hud.get("_opponent_plate") as Control
	return plate != null and plate.visible

func _kill(fighter: Node3D) -> void:
	var health := HealthComponent.find_on(fighter)
	DamageService.apply_damage(health, health.current_health * 3.0 + 50.0)

func _test_ffa() -> void:
	var parts := await _arena(MatchSettings.GameMode.FFA)
	var arena_match := parts[1] as ArenaMatch
	var fighters := arena_match.fighters
	_check(fighters.size() == 4 and get_tree().get_nodes_in_group(&"fighters").size() == 4, "free-for-all puts 4 fighters in the dojo")
	_check(fighters.all(func(f: Node3D) -> bool: return HealthComponent.find_on(f).team_id == 0), "everyone is on their own (team 0)")
	var dojo: DojoBuilder = null
	for node in (parts[0] as Node).find_children("*", "Node3D", true, false):
		if node is DojoBuilder:
			dojo = node
	_check(dojo != null and dojo.play_area == DojoBuilder.PlayArea.FULL, "the whole dojo map is open")
	var spread := true
	for a in range(fighters.size()):
		for b in range(a + 1, fighters.size()):
			spread = spread and fighters[a].global_position.distance_to(fighters[b].global_position) > 10.0
	_check(spread, "fighters start on separate spawns")
	var bot := fighters[2]
	_check(DamageService.can_damage(bot, HealthComponent.find_on(fighters[3])), "bots can hit each other")
	var enemies := arena_match.find_child("Enemies", true, false) as SquadPlates
	_check(enemies != null and enemies.fighter_count() == 3, "every other fighter gets an equal enemy plate (no single rival)")
	_check(arena_match.find_child("Allies", true, false) == null, "and no ally column in a free-for-all")
	_check(not _rival_plate_visible(arena_match), "the duel's RIVAL plate is hidden")
	var bars := arena_match.get_node_or_null("HUD/OverheadBars") as OverheadBars
	_check(bars != null, "and draws health bars over their heads")
	var hunter := fighters[1].get_node("AIFighterBrain") as AIFighterBrain
	hunter.active = true
	hunter.target = arena_match.player
	_check(bars != null and bars.threats() >= 1, "a bot targeting you is flagged")
	DamageService.apply_hit(fighters[1], 30.0, arena_match.player, Vector3.FORWARD, 0.0, 0.0, 0.0)
	DamageService.apply_hit(fighters[1], 500.0, arena_match.player, Vector3.FORWARD, 0.0, 0.0, 0.0)
	await get_tree().physics_frame
	var mine: Dictionary = MatchSettings.match_stats.get("Player", {})
	_check(float(mine.get("damage", 0.0)) >= 30.0 and int(mine.get("kos", 0)) == 1, "match stats credit your damage and knockout (%s)" % mine)
	_kill(fighters[2])
	await get_tree().physics_frame
	_check(arena_match.state == ArenaMatch.State.FIGHTING, "with one bot left the round goes on")
	_kill(fighters[3])
	await get_tree().physics_frame
	_check(arena_match.state == ArenaMatch.State.KNOCKOUT and MatchSettings.player_score == 1, "last one standing wins the round")
	await _close(parts)

func _test_teams(mode: int, count: int) -> void:
	var parts := await _arena(mode)
	var arena_match := parts[1] as ArenaMatch
	var fighters := arena_match.fighters
	var label := MatchSettings.MODE_NAMES[mode]
	_check(fighters.size() == count, "%s: %d fighters" % [label, count])
	var allies := fighters.filter(func(f: Node3D) -> bool: return arena_match.is_ally(f))
	_check(allies.size() == count / 2, "%s: half on your team" % label)
	var ally := allies[1] as Node3D
	var player := arena_match.player
	_check(not DamageService.can_damage(ally, HealthComponent.find_on(player)), "%s: teammates can't hurt you" % label)
	_check(DamageService.can_damage(ally, HealthComponent.find_on(arena_match.opponent)), "%s: but they can hurt the enemy" % label)
	_check(ally.get_node_or_null("TeamMarker") != null and arena_match.opponent.get_node_or_null("TeamMarker") != null, "%s: bots wear team markers" % label)
	var ally_plates := arena_match.find_child("Allies", true, false) as SquadPlates
	var enemy_plates := arena_match.find_child("Enemies", true, false) as SquadPlates
	_check(ally_plates != null and ally_plates.fighter_count() == count / 2 - 1 and enemy_plates != null and enemy_plates.fighter_count() == count / 2,
		"%s: your allies stack under your plate, every enemy gets an equal plate" % label)
	_check(not _rival_plate_visible(arena_match), "%s: no single RIVAL plate" % label)
	var brain := ally.get_node("AIFighterBrain") as AIFighterBrain
	brain.set("target", null)
	var picked: Node3D = brain.call("_find_target")
	_check(picked != null and not arena_match.is_ally(picked), "%s: an ally bot targets an enemy" % label)
	_kill(player)
	await get_tree().physics_frame
	_check(arena_match.state == ArenaMatch.State.FIGHTING, "%s: you going down doesn't end the round while a teammate stands" % label)
	var spectator := arena_match.get_spectator()
	_check(spectator != null and spectator.current and arena_match.is_ally(spectator.get_target()), "%s: the camera follows a living teammate" % label)
	for other in allies:
		if other != player:
			_kill(other)
	await get_tree().physics_frame
	_check(arena_match.state == ArenaMatch.State.KNOCKOUT and MatchSettings.rival_score == 1, "%s: the round is lost when your whole team is out" % label)
	await _close(parts)

## Maps without authored spawns: everyone stands on ground, apart, and the AI can reach a target.
func _test_other_map(map: int) -> void:
	var parts := await _arena(MatchSettings.GameMode.TEAMS_2V2, map)
	var arena_match := parts[1] as ArenaMatch
	var fighters := arena_match.fighters
	var name := MatchSettings.MAP_NAMES[map]
	var apart := true
	for a in range(fighters.size()):
		for b in range(a + 1, fighters.size()):
			apart = apart and fighters[a].global_position.distance_to(fighters[b].global_position) > 2.5
	_check(fighters.size() == 4 and apart, "%s: 2 vs 2 spawns four fighters apart" % name)
	await get_tree().create_timer(0.6).timeout
	var grounded := fighters.all(func(f: Node3D) -> bool: return (f as CharacterMovement).is_on_floor() or f.global_position.y > -5.0)
	_check(grounded, "%s: nobody falls out of the map" % name)
	var dry := true
	for node in (parts[0] as Node).find_children("*", "Node", true, false):
		for fighter in fighters:
			if (node is LavaZone and (node as LavaZone).contains(fighter.global_position)) or (node is WaterZone and (node as WaterZone).contains(fighter.global_position)):
				dry = false
	_check(dry, "%s: nobody starts in lava or water" % name)
	await _close(parts)

func _check(condition: bool, label: String) -> void:
	if condition:
		print("ok: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
		print("FAIL: ", label)
