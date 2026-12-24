extends Node
## Multi-process online check for the up-to-four-player modes (D47). Run with
## tools/run_online_multi_test.sh: one `--role=host` and N-1 `--role=client` processes, all with
## the same `--mode=teams|ffa --players=N`. Covers: the host picking the mode, everyone joining,
## every machine spawning all fighters with the same teams on separate spawns, a round the host
## decides (one side knocked out) reaching every machine with matching scores, and the next round
## starting everywhere.

const PORT: int = 7793
const TIMEOUT: float = 30.0

var _role: String = "host"
var _mode_name: String = "teams"
var _players: int = 4
var _failures: int = 0
var _result: Array = []

func _ready() -> void:
	if get_parent() != get_tree().root or name != "OnlineMultiDriver":
		var driver := Node.new()
		driver.name = "OnlineMultiDriver"
		driver.set_script(get_script())
		get_tree().root.add_child.call_deferred(driver)
		return
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--role="):
			_role = argument.trim_prefix("--role=")
		elif argument.begins_with("--mode="):
			_mode_name = argument.trim_prefix("--mode=")
		elif argument.begins_with("--players="):
			_players = int(argument.trim_prefix("--players="))
	_run.call_deferred()

func _run() -> void:
	MatchSettings.player_element = randi() % 6
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--element=") and _role == "host":
			MatchSettings.player_element = int(argument.trim_prefix("--element="))
	if _mode_name == "ult" and _role != "host":
		MatchSettings.player_element = 0
	MatchSettings.map_index = 1
	MatchSettings.rounds_to_win = 2
	Network.skip_countdown = true
	Network.round_result.connect(func(winner: int, scores: Dictionary, over: bool, _headline: String) -> void:
		_result = [winner, scores.duplicate(), over])
	var mode: int = {"teams": MatchSettings.GameMode.TEAMS_2V2, "ffa": MatchSettings.GameMode.FFA, "draft": MatchSettings.GameMode.ELEMENT_DRAFT, "koth": MatchSettings.GameMode.KING_OF_THE_HILL, "ult": MatchSettings.GameMode.DUEL, "leave": MatchSettings.GameMode.FFA, "forfeit": MatchSettings.GameMode.DUEL}.get(_mode_name, MatchSettings.GameMode.FFA)
	if _role == "host":
		_check(Network.host(PORT) == OK, "host opens port %d" % PORT)
		Network.set_mode(mode)
		_check(await _wait_until(func() -> bool: return Network.players.size() == _players), "%d players join the lobby" % _players)
		_check(Network.mode == mode and Network.can_start(), "host can start %s with %d players" % [MatchSettings.MODE_NAMES[mode], _players])
		await _seconds(0.5)
		Network.start_match()
	else:
		var connected := false
		for attempt in range(30):
			if Network.join("127.0.0.1", PORT) == OK and await _wait_until(func() -> bool: return Network.players.has(multiplayer.get_unique_id()), 2.0):
				connected = true
				break
			await _seconds(0.5)
		_check(connected, "client connects")
		_check(await _wait_until(func() -> bool: return Network.mode == mode), "client sees the host's mode in the lobby")
	var duel := await _wait_for_duel(null)
	if duel != null and _mode_name == "ult":
		await _check_ultimate(duel)
	elif duel != null and (_mode_name == "leave" or _mode_name == "forfeit"):
		await _check_leaving(duel)
	elif duel != null:
		await _check_round_one(duel, mode)
	print("[%s] online multi test %s." % [_role, "passed" if _failures == 0 else "FAILED (%d)" % _failures])
	# Leaving ends the match for whoever is still loading on a busy machine: clients linger, the host goes last.
	await _seconds(6.0)
	if _role == "host":
		await _wait_until(func() -> bool: return Network.players.size() <= 1, 10.0)
	Network.leave()
	get_tree().quit(0 if _failures == 0 else 1)

func _check_round_one(duel: OnlineDuel, mode: int) -> void:
	var fighters := duel.all_fighters
	_check(fighters.size() == _players, "every machine spawns all %d fighters (%d)" % [_players, fighters.size()])
	_check(duel.match_node != null and duel.match_node.fighters.size() == _players, "the match runs with every fighter")
	_check(not duel.local_fighter.net_puppet and fighters.filter(func(f: Node3D) -> bool: return (f as CharacterMovement).net_puppet).size() == _players - 1, "you drive your fighter, the rest are puppets")
	await _seconds(1.0)
	var spaced := true
	for a in range(fighters.size()):
		for b in range(a + 1, fighters.size()):
			if fighters[a].global_position.distance_to(fighters[b].global_position) < 1.5:
				spaced = false
	_check(spaced, "everyone starts on their own spawn")
	if mode == MatchSettings.GameMode.TEAMS_2V2:
		var team_of := func(f: Node3D) -> int: return HealthComponent.find_on(f).team_id
		_check(team_of.call(fighters[0]) == 1 and team_of.call(fighters[1]) == 2 and team_of.call(fighters[2]) == 1 and team_of.call(fighters[3]) == 2, "teams by join order: host + third vs second + fourth")
		var allies := fighters.filter(func(f: Node3D) -> bool: return duel.match_node.is_ally(f))
		_check(allies.size() == 2 and allies.has(duel.local_fighter), "your teammate counts as an ally")
	if mode == MatchSettings.GameMode.ELEMENT_DRAFT:
		_check(_elements_match_deck(fighters, 1), "Element Draft: every fighter has its deck's round-1 element on this machine")
		_check(not MatchSettings.element_switching_allowed(), "Element Draft: element keys are locked")
	if mode == MatchSettings.GameMode.KING_OF_THE_HILL:
		_check(await _wait_until(func() -> bool: return duel.match_node.get_hill() != null), "King of the Hill: the shrine is up on this machine")
	_check(await _wait_until(func() -> bool: return duel.match_node.state == ArenaMatch.State.FIGHTING), "the round starts for everyone")
	# The host knocks out every fighter but one side.
	var winner_side := int(Network.side_of(OnlineDuel.peer_of(fighters[0])))
	if _role == "host":
		await _seconds(1.0)
		for fighter in fighters:
			if int(Network.side_of(OnlineDuel.peer_of(fighter))) != winner_side:
				DamageService.apply_damage(fighter, 5000.0, null)
	_check(await _wait_until(func() -> bool: return not _result.is_empty()), "the host's round result reaches this machine")
	if _result.is_empty():
		return
	_check(int(_result[0]) == winner_side, "every machine agrees who won the round")
	var mine := int(Network.side_of(multiplayer.get_unique_id()))
	var expected_mine := 1 if mine == winner_side else 0
	_check(MatchSettings.player_score == expected_mine and MatchSettings.rival_score == 1 - expected_mine, "scores match the result on this machine (%d - %d)" % [MatchSettings.player_score, MatchSettings.rival_score])
	_check(not bool(_result[2]), "one round isn't the match")
	var next := await _wait_for_duel(duel)
	_check(next != null and next != duel, "the next round loads on every machine")
	if next != null:
		_check(await _wait_until(func() -> bool: return next.match_node != null and next.match_node.state == ArenaMatch.State.FIGHTING), "round 2 starts for everyone")
		_check(MatchSettings.round_number == 2, "everyone is on round 2")
		if mode == MatchSettings.GameMode.ELEMENT_DRAFT:
			_check(_elements_match_deck(next.all_fighters, 2), "Element Draft: round 2 deals everyone their next element")

## D49: the last client quits mid-round. "leave" (3+ players): everyone else keeps fighting and the
## round still resolves. "forfeit" (2 players): the host wins by forfeit, with no rematch offered.
func _check_leaving(duel: OnlineDuel) -> void:
	_check(await _wait_until(func() -> bool: return duel.match_node.state == ArenaMatch.State.FIGHTING), "the round starts")
	var leaver := "client%d" % _players
	if _role == leaver:
		await _seconds(1.5)
		Network.leave()
		_check(true, "this player quits mid-round")
		return
	var start_count := duel.match_node.fighters.size()
	var enemies := duel.match_node.get_node("HUD").find_child("Enemies", true, false) as SquadPlates
	var leaver_plate := enemies.plate_of(duel.all_fighters[_players - 1]) if enemies != null else null
	if leaver_plate != null:
		await _wait_until(func() -> bool: return leaver_plate.shown_name() != "", 1.0)
	var leaver_name := leaver_plate.shown_name() if leaver_plate != null else ""
	_check(await _wait_until(func() -> bool: return duel.match_node.fighters.size() == start_count - 1), "the leaver's fighter drops out of the round on this machine")
	if leaver_plate != null:
		await _seconds(0.2)
		_check(leaver_name != "" and leaver_plate.shown_name() == leaver_name, "their plate keeps their name (%s, was %s)" % [leaver_plate.shown_name(), leaver_name])
	if _mode_name == "forfeit":
		_check(await _wait_until(func() -> bool: return duel.match_node.state == ArenaMatch.State.MATCH_OVER), "the one left wins by forfeit")
		var note := duel.match_node.find_child("Note", true, false) as Label
		_check(note != null and note.text.contains("forfeit"), "the end screen says why")
		var rematch := duel.match_node.find_child("Rematch", true, false) as Control
		_check(rematch != null and not rematch.visible, "and offers no rematch with nobody to play")
		_check(get_tree().current_scene == duel, "nobody is thrown back to the menu")
		return
	await _seconds(1.0)
	_check(duel.match_node.state == ArenaMatch.State.FIGHTING and get_tree().current_scene == duel, "everyone else keeps fighting")
	# The host knocks out client2: only the host's side is left, so the round resolves for both.
	if _role == "host":
		await _seconds(1.5)   # client2 makes the check above a little later
		for fighter in duel.match_node.fighters:
			if OnlineDuel.peer_of(fighter) != 1:
				DamageService.apply_damage(fighter, 5000.0, null)
	_check(await _wait_until(func() -> bool: return not _result.is_empty()), "the next K.O. still decides the round for everyone left")

## Smoke check for an element's ultimate online: the host (playing --element) casts it at the
## client from close range; the client's fighter ends up hurt on both machines.
func _check_ultimate(duel: OnlineDuel) -> void:
	_check(await _wait_until(func() -> bool: return duel.match_node.state == ArenaMatch.State.FIGHTING), "the duel starts")
	var host_fighter := duel.all_fighters[0] as CharacterMovement
	var client_fighter := duel.all_fighters[1] as CharacterMovement
	if _role == "host":
		host_fighter.global_position = Vector3(0.0, 0.1, 3.0)
	else:
		client_fighter.global_position = Vector3(0.0, 0.1, -2.0)
	await _seconds(1.5)
	var health := HealthComponent.find_on(client_fighter)
	if _role == "host":
		var abilities := host_fighter.get_node("AbilityController") as AbilityController
		abilities.set_ultimate_charge(AbilityController.ULTIMATE_MAX)
		var origin := host_fighter.global_position + Vector3.UP * 1.5
		var aim := AimContext.new(origin, (client_fighter.global_position + Vector3.UP - origin).normalized())
		aim.target_position = client_fighter.global_position + Vector3.UP
		aim.has_target_position = true
		if OS.get_cmdline_user_args().has("--air"):
			host_fighter.apply_knockback(Vector3.UP * 6.0, 0.0)
			await _wait_until(func() -> bool: return not host_fighter.is_grounded())
			await _seconds(0.25)
		var version := abilities.version_for_now(&"x")
		_check(OS.get_cmdline_user_args().has("--air") == (version == AbilityController.AIR_ULTIMATE_ID), "in the air it is the other ultimate")
		_check(abilities.begin_ability(&"x", aim), "host casts %s online" % abilities.get_ability(version).display_name)
	_check(await _wait_until(func() -> bool: return health.current_health < health.maximum_health, 12.0), "the ultimate hurts the client's fighter on this machine (%.0f)" % health.current_health)
	await _seconds(2.0)

func _elements_match_deck(fighters: Array[Node3D], round_number: int) -> bool:
	for fighter in fighters:
		var abilities := fighter.get_node("AbilityController") as AbilityController
		var expected := int(Network.round_element(OnlineDuel.peer_of(fighter), round_number))
		if abilities.get_element() == null or abilities.get_element().element_id != MatchSettings.ELEMENT_IDS[expected]:
			return false
	return true

func _wait_for_duel(previous: OnlineDuel) -> OnlineDuel:
	var holder: Array = [null]   # lambdas capture locals by value; an array is shared
	await _wait_until(func() -> bool:
		var scene := get_tree().current_scene as OnlineDuel
		holder[0] = scene
		return scene != null and scene != previous and is_instance_valid(scene) and scene.match_node != null)
	var found := holder[0] as OnlineDuel
	_check(found != null and found != previous, "online match scene loaded")
	return found if found != previous else null

func _wait_until(condition: Callable, timeout: float = TIMEOUT) -> bool:
	var waited := 0.0
	while waited < timeout:
		if condition.call():
			return true
		await get_tree().process_frame
		waited += get_process_delta_time()
	return condition.call()

func _seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

func _check(condition: bool, label: String) -> void:
	if not condition:
		_failures += 1
		print("[%s] FAIL %5.1fs (left: %s) %s" % [_role, Time.get_ticks_msec() / 1000.0, Network.last_end_reason, label])
	else:
		print("[%s] ok   %5.1fs %s" % [_role, Time.get_ticks_msec() / 1000.0, label])
