extends Node3D
## Headless checks for developer training mode: Stone Arena, no countdown or rounds, the F1 dev
## panel's actions (rival element and behaviour, health, god mode, no cooldowns, infinite
## ultimate, spawning AI fighters and dummies, speed, reset) and the damage readout.

var _failures: int = 0

func _ready() -> void:
	await _run()
	MatchSettings.training_mode = false
	Engine.time_scale = 1.0
	if _failures == 0:
		print("Training tests passed.")
	get_tree().quit(1 if _failures > 0 else 0)

func _run() -> void:
	MatchSettings.training_mode = false
	MatchSettings.map_index = 0
	_check(MatchSettings.get_map_scene() == MatchSettings.MAP_SCENES[0], "a normal match uses the chosen map")
	MatchSettings.training_mode = true
	_check(MatchSettings.get_map_scene() == MatchSettings.MAP_SCENES[MatchSettings.TRAINING_MAP], "training always loads Stone Arena")
	MatchSettings.player_element = 0
	MatchSettings.rival_element = 1
	MatchSettings.quick_cast = true
	MatchSettings.start_new_match()
	var arena := (load(MatchSettings.get_map_scene()) as PackedScene).instantiate()
	add_child(arena)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var match_node := arena.get_node("ArenaMatch") as ArenaMatch
	var player := arena.get_node("Player") as CharacterMovement
	var rival := arena.get_node("AIFighter") as CharacterMovement
	player.get_node("PlayerInput").set_process(false)
	_check(match_node.state == ArenaMatch.State.FIGHTING, "no countdown: fighting straight away")
	# Unstuck (playtest 2026-12-19): back to the start point after a countdown.
	var start := player.global_position
	player.global_position = start + Vector3(6.0, 0.0, 6.0)
	match_node.request_unstuck()
	await get_tree().create_timer(ArenaMatch.UNSTUCK_SECONDS * 0.5).timeout
	_check(player.global_position.distance_to(start) > 3.0 and match_node.unstuck_left > 0.0, "Unstuck counts down first")
	await get_tree().create_timer(ArenaMatch.UNSTUCK_SECONDS * 0.5 + 0.3).timeout
	_check(player.global_position.distance_to(start) < 1.5, "then puts the player back at their start (%.1f m off)" % player.global_position.distance_to(start))
	var panel: TrainingPanel = null
	for child in match_node.get_children():
		if child is TrainingPanel:
			panel = child
	_check(panel != null, "the training panel is added")
	if panel == null:
		return
	_check(not panel.is_open(), "the dev panel starts closed")
	panel.set_open(true)
	_check(panel.is_open() and not player.get_node("PlayerInput").is_processing_unhandled_input(), "F1 opens it and pauses the player's input")
	panel.set_open(false)
	_check(player.get_node("PlayerInput").is_processing_unhandled_input(), "closing gives input back")
	player.get_node("PlayerInput").set_process(false)

	# Rival behaviour: training opens with it standing still (playtest 2026-12-19).
	_check(panel.rival_behaviour == 3 and not (rival.get_node("AIFighterBrain") as AIFighterBrain).active, "training starts with the rival standing still")
	panel.set_rival_behaviour(3)
	await get_tree().process_frame
	var brain := rival.get_node("AIFighterBrain") as AIFighterBrain
	_check(not brain.active, "Stand still switches the rival's AI off")
	panel.set_rival_element(5)
	var rival_abilities := rival.get_node("AbilityController") as AbilityController
	_check(rival_abilities.get_element() != null and rival_abilities.get_element().element_id == &"shadow", "the rival's element can be changed")

	# Health and the damage readout.
	var rival_health := HealthComponent.find_on(rival)
	var player_health := HealthComponent.find_on(player)
	panel.set_health_fraction(rival_health, 0.5)
	_check(is_equal_approx(rival_health.current_health, rival_health.maximum_health * 0.5), "rival HP can be set")
	panel.reset_stats()
	DamageService.apply_damage(rival, 10.0, player)
	DamageService.apply_damage(rival, 6.0, player)
	_check(is_equal_approx(panel.get_total_damage(), 16.0 * rival_abilities.get_element().damage_taken), "the readout totals damage dealt (%.1f)" % panel.get_total_damage())
	_check(panel.get_dps() > 0.0, "and shows a DPS")
	await get_tree().create_timer(3.4).timeout
	_check(is_equal_approx(rival_health.current_health, rival_health.maximum_health), "the rival refills after 3 s without damage")

	# God mode.
	panel.god_mode = true
	DamageService.apply_damage(player, 50.0, rival)
	_check(is_equal_approx(player_health.current_health, player_health.maximum_health), "god mode: the player takes no damage")
	panel.god_mode = false

	# No cooldowns / infinite ultimate.
	var abilities := player.get_node("AbilityController") as AbilityController
	panel.no_cooldowns = true
	panel.infinite_ultimate = true
	var aim := AimContext.new(player.global_position + Vector3.UP, -player.global_basis.z)
	abilities.begin_ability(&"q", aim)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(abilities.get_cooldown_remaining(&"q") <= 0.0, "no cooldowns keeps abilities ready")
	_check(abilities.is_ultimate_ready(), "infinite ultimate keeps the meter full")
	panel.no_cooldowns = false
	panel.infinite_ultimate = false
	await get_tree().create_timer(1.0).timeout

	# A knockout scores nothing and both get back up.
	var score_before := MatchSettings.player_score
	DamageService.apply_damage(rival, rival_health.maximum_health * 3.0, player)
	await get_tree().create_timer(1.8).timeout
	_check(MatchSettings.player_score == score_before, "a training knockout scores nothing")
	_check(is_equal_approx(rival_health.current_health, rival_health.maximum_health) and match_node.state == ArenaMatch.State.FIGHTING, "and the rival gets back up at full health")
	var rig := rival.get_node("VisualRig") as PlayerAnimationController
	_check(rig != null and not rig.is_dead(), "standing again, not stuck in the death pose")

	# Spawning.
	var extra := panel.spawn_ai()
	await get_tree().create_timer(0.3).timeout
	_check(is_instance_valid(extra) and extra.is_in_group(&"fighters"), "an extra AI fighter spawns")
	var extra_health := HealthComponent.find_on(extra)
	_check(extra_health != null and extra_health.team_id == rival_health.team_id, "on the rival's team")
	panel.reset_stats()
	DamageService.apply_damage(extra, 7.0, player)
	# The extra fighter's element is random; its damage_taken scales the hit.
	var extra_kit := (extra.get_node("AbilityController") as AbilityController).get_element()
	var expected := 7.0 * (extra_kit.damage_taken if extra_kit != null else 1.0)
	_check(is_equal_approx(panel.get_total_damage(), expected), "hits on it count in the readout (%.2f)" % panel.get_total_damage())
	var dummy := panel.spawn_dummy()
	await get_tree().physics_frame
	_check(is_instance_valid(dummy) and HealthComponent.find_on(dummy) != null, "a training dummy spawns")
	panel.clear_spawned()
	await get_tree().process_frame
	_check(not is_instance_valid(extra) or extra.is_queued_for_deletion(), "Clear removes what was spawned")

	# Speed and reset.
	panel.set_speed(0.5)
	_check(is_equal_approx(Engine.time_scale, 0.5), "speed can be slowed to 0.5x")
	panel.set_speed(1.0)
	player.global_position += Vector3(5, 0, 5)
	panel.reset_positions()
	_check(player.global_position.distance_to(panel._spawn_player.origin) < 0.01, "Reset positions puts the fighters back")
	await _test_trials(match_node, player, rival)
	arena.queue_free()
	await get_tree().process_frame

## Guided trials (D42): listed for the element, ticked off by doing them, reset on element switch.
func _test_trials(match_node: ArenaMatch, player: CharacterMovement, rival: CharacterMovement) -> void:
	var trials: TrialsPanel = null
	for child in match_node.get_children():
		if child is TrialsPanel:
			trials = child
	_check(trials != null, "training lists the element's trials")
	if trials == null:
		return
	MatchSettings.trials_done.erase("fire")
	for index in range(3):
		player.dodged.emit(&"roll")
	_check(trials.progress(&"dodge") == [3, 3], "three dodges tick off the dodge trial")
	var rival_health := HealthComponent.find_on(rival)
	for index in range(TrialsPanel.STRING_HITS):
		DamageService.apply_damage(rival_health, 5.0, player)
	_check(trials.progress(&"string")[0] == 1, "a fast string of hits ticks off the string trial")
	_check(trials.progress(&"damage")[0] >= 30, "damage counts toward the damage trial")
	var abilities := player.get_node("AbilityController") as AbilityController
	abilities.ultimate_cast.emit(abilities.get_ability(&"x"))
	_check(trials.progress(&"ultimate") == [1, 1], "casting the ultimate ticks it off")
	for id in TrialsPanel.ABILITY_IDS:
		if abilities.get_ability(id) != null:
			abilities.ability_started.emit(abilities.get_ability(id))
	(player.find_child("BasicAttackComboController", true, false) as BasicAttackComboController).attack_started.emit(3, null)
	trials._advance(&"damage", int(TrialsPanel.DAMAGE_GOAL))
	for id: StringName in [&"heavy", &"catch", &"chase", &"finish"]:
		_check(trials.progress(id) == [0, 1], "the %s trial waits to be done" % id)
		trials._advance(id)
	_check(trials.is_complete() and MatchSettings.has_done_trials(&"fire"), "finishing every trial marks the element done")
	abilities.loadout_changed.emit(abilities.get_element())
	_check(trials.progress(&"dodge") == [0, 3], "switching element starts the list again")

func _check(condition: bool, label: String) -> void:
	if condition:
		print("ok: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
		print("FAIL: ", label)
