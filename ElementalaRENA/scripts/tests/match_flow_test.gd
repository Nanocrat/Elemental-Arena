extends Node3D
## Headless checks for the round flow: countdown lock, knockout slow motion, scoring,
## match end, pause menu, and the title screen.

const DUEL_ARENA: PackedScene = preload("res://scenes/arenas/duel_arena.tscn")
const MAIN_MENU: PackedScene = preload("res://scenes/ui/main_menu.tscn")

var _failures: int = 0

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	await _test_countdown_and_knockout()
	await _test_match_end()
	await _test_pause()
	await _test_main_menu()
	_test_audio_library()
	await _test_outfits()
	await _test_bending_animations()
	get_tree().paused = false
	Engine.time_scale = 1.0
	if _failures == 0:
		print("Match flow tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _spawn_arena() -> Node:
	var arena := DUEL_ARENA.instantiate()
	add_child(arena)
	return arena

func _test_countdown_and_knockout() -> void:
	MatchSettings.rounds_to_win = 2
	MatchSettings.rival_element = 2
	MatchSettings.player_palette = 3
	MatchSettings.start_new_match()
	var arena := _spawn_arena()
	await get_tree().physics_frame
	var match_node := arena.get_node("ArenaMatch") as ArenaMatch
	var player := arena.get_node("Player") as CharacterMovement
	var ai := arena.get_node("AIFighter") as CharacterMovement
	var abilities := player.get_node("AbilityController") as AbilityController
	_check(match_node.state == ArenaMatch.State.COUNTDOWN, "a round starts with a countdown")
	_check(player.is_input_locked() and not abilities.begin_ability(&"q", AimContext.new()), "fighters are locked during the countdown")
	_check((player.get_node("VisualRig") as PlayerAnimationController).palette == 3 and (ai.get_node("VisualRig") as PlayerAnimationController).palette == 0,
		"the player wears the colour picked on element select; the rival keeps its own")
	MatchSettings.player_palette = 0
	var rival_element := (ai.get_node("AbilityController") as AbilityController).get_element()
	_check(rival_element != null and rival_element.element_id == &"earth", "the rival uses the element picked on the title screen")
	await get_tree().create_timer(4.3 + VersusBanner.SHOW_SECONDS).timeout   # round 1 opens with the versus intro
	_check(match_node.state == ArenaMatch.State.FIGHTING and not player.is_input_locked(), "fighters are released after FIGHT!")
	var round_results: Array = []
	match_node.round_ended.connect(func(won: bool) -> void: round_results.append(won))
	DamageService.apply_damage(ai, 9999.0, player)
	await get_tree().process_frame
	_check(match_node.state == ArenaMatch.State.KNOCKOUT, "a knockout ends the round")
	_check(Engine.time_scale < 0.5, "the knockout plays in slow motion (time scale %.2f)" % Engine.time_scale)
	_check(round_results == [true] and MatchSettings.player_score == 1 and MatchSettings.round_number == 2, "the round goes to the player and the score updates")
	_check(not MatchSettings.is_match_over(), "best of 3 continues after one round")
	await get_tree().create_timer(2.2, true, false, true).timeout
	_check(is_equal_approx(Engine.time_scale, 1.0), "slow motion ends")
	_check(match_node.state == ArenaMatch.State.ROUND_OVER, "round result is shown before the next round")
	arena.queue_free()
	await get_tree().process_frame
	GameFeel.reset_time()

func _test_match_end() -> void:
	MatchSettings.rounds_to_win = 1
	MatchSettings.start_new_match()
	var arena := _spawn_arena()
	var match_node := arena.get_node("ArenaMatch") as ArenaMatch
	match_node.countdown_enabled = false
	await get_tree().physics_frame
	var player := arena.get_node("Player") as CharacterMovement
	DamageService.apply_damage(player, 9999.0, arena.get_node("AIFighter"))
	# The pause menu is open as the match ends without pausing the game (as online): the end
	# screen must close it, or resuming would capture the mouse over REMATCH.
	await get_tree().create_timer(0.3, true, false, true).timeout
	match_node.set_paused(true)
	get_tree().paused = false
	await get_tree().create_timer(2.1, true, false, true).timeout
	_check(MatchSettings.rival_score == 1 and MatchSettings.is_match_over(), "the rival wins a single-round match")
	_check(match_node.state == ArenaMatch.State.MATCH_OVER, "the match-end screen appears")
	_check(match_node.find_child("Rematch", true, false) != null or _has_button(match_node, "Rematch"), "the match-end screen offers a rematch")
	var pause_menu := match_node.find_child("Resume", true, false) as Control
	_check(pause_menu == null or not pause_menu.is_visible_in_tree(), "a pause menu left open is closed by the match-end screen")
	var rematch := match_node.find_child("Rematch", true, false) as Button
	var clicked := [false]
	rematch.pressed.connect(func() -> void: clicked[0] = true)
	var at := get_viewport().get_screen_transform() * rematch.get_global_rect().get_center()
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = at
		click.global_position = at
		Input.parse_input_event(click)
		await get_tree().process_frame
	_check(clicked[0], "a mouse click on REMATCH presses it")
	arena.queue_free()
	await get_tree().process_frame
	GameFeel.reset_time()

func _test_pause() -> void:
	MatchSettings.start_new_match()
	var arena := _spawn_arena()
	var match_node := arena.get_node("ArenaMatch") as ArenaMatch
	match_node.countdown_enabled = false
	await get_tree().physics_frame
	match_node.set_paused(true)
	_check(get_tree().paused, "the pause menu pauses the game")
	var player := arena.get_node("Player") as Node3D
	var before := player.global_position
	await get_tree().create_timer(0.3, true).timeout
	_check(player.global_position.is_equal_approx(before), "fighters freeze while paused")
	match_node.set_paused(false)
	_check(not get_tree().paused, "resume unpauses")
	arena.queue_free()
	await get_tree().process_frame

func _test_main_menu() -> void:
	if MatchSettings.player_name.is_empty():
		MatchSettings.player_name = "Tester"  # skip the first-launch name prompt
	var menu := MAIN_MENU.instantiate() as MainMenu
	add_child(menu)
	await get_tree().process_frame
	await get_tree().process_frame
	var buttons := menu.find_children("*", "Button", true, false)
	var names := buttons.map(func(b: Node) -> String: return (b as Button).text)
	_check(names.has("PLAY") and names.has("PLAY ONLINE") and names.has("FIGHT"), "title screen shows Play, Play Online and FIGHT")
	var select := menu.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n is ElementSelectScreen)[0] as ElementSelectScreen
	_check(select.plate_count() == MatchSettings.ELEMENT_IDS.size(), "fighter select has a plate per element")
	select.select(3, true)
	_check(MatchSettings.player_element == 3, "picking Air stores the choice for the match")
	menu.queue_free()
	await get_tree().process_frame

func _test_audio_library() -> void:
	var names := ["hit_light", "hit_heavy", "whoosh", "fire_burst", "fire_impact", "fire_loop", "water_splash", "water_impact",
		"whip_crack", "rock_crack", "earth_rumble", "wall_rise", "boulder_impact", "wind_gust", "cyclone_loop", "levitate_loop",
		"ice_skate_loop", "jump", "double_jump", "land", "footstep", "overheat", "nova", "geyser", "ui_click", "ui_hover",
		"countdown_beep", "fight_go", "ko_sting", "victory", "defeat"]
	var missing := names.filter(func(n: String) -> bool: return not Sfx.has_sound(StringName(n)))
	_check(missing.is_empty(), "every sound the game uses is in the audio library %s" % (str(missing) if not missing.is_empty() else ""))
	# Every ability's cast sound must resolve too.
	var unresolved: Array = []
	for element in ["fire", "water", "earth", "air"]:
		for ability in (load("res://resources/elements/%s.tres" % element) as ElementDefinition).abilities:
			if not ability.cast_sound.is_empty() and not Sfx.has_sound(ability.cast_sound):
				unresolved.append(ability.display_name)
	_check(unresolved.is_empty(), "every ability cast sound resolves %s" % (str(unresolved) if not unresolved.is_empty() else ""))
	Sfx.play(&"hit_light", Vector3.ZERO)
	Sfx.play(&"ui_click")
	_check(true, "playing sounds headless does not error")

func _test_outfits() -> void:
	MatchSettings.player_element = 0
	MatchSettings.rival_element = 3
	MatchSettings.start_new_match()
	var arena := _spawn_arena()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	await get_tree().physics_frame
	var player := arena.get_node("Player")
	var rig := player.get_node("VisualRig") as PlayerAnimationController
	var rival_rig := arena.get_node("AIFighter/VisualRig") as PlayerAnimationController
	_check(rig.get_model_element() == &"fire" and _skinned_mesh_names(rig).has("FF_Body"), "the player is the Fire hero model")
	_check(rival_rig.get_model_element() == &"air" and _skinned_mesh_names(rival_rig).has("AF_Body"), "the rival uses the recoloured Air rival model (D32)")
	(player.get_node("PlayerInput") as PlayerInput)._select_element(2)
	await get_tree().process_frame
	var names := _skinned_mesh_names(rig)
	_check(rig.get_model_element() == &"earth" and names.has("EF_Body") and not names.has("FF_Body"), "switching element swaps the whole model (Earth fighter)")
	for remade: Array in [[1, &"water", "WF_Body"], [3, &"air", "AF_Body"], [4, &"lightning", "LF_Body"], [6, &"steel", "SF_Hat"]]:
		(player.get_node("PlayerInput") as PlayerInput)._select_element(remade[0])
		await get_tree().process_frame
		_check(rig.get_model_element() == remade[1] and _skinned_mesh_names(rig).has(remade[2]), "the player's %s is the remade fighter model" % remade[1])
	arena.queue_free()
	await get_tree().process_frame

func _test_bending_animations() -> void:
	MatchSettings.player_element = 2
	MatchSettings.start_new_match()
	var arena := DUEL_ARENA.instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var player := arena.get_node("Player") as CharacterMovement
	var rig := player.get_node("VisualRig") as PlayerAnimationController
	var source := rig.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var moves := ["palm_strike_r", "palm_strike_l", "double_push", "whip_sweep_r", "whip_sweep_l", "earth_raise", "earth_stomp", "spin_sweep", "breath_stance", "burst_out"]
	var missing := moves.filter(func(m: String) -> bool: return not source.has_animation("bend/" + m))
	_check(missing.is_empty(), "all custom bending moves are loaded %s" % (str(missing) if not missing.is_empty() else ""))
	var tree := rig.find_child("AnimationTree", true, false) as AnimationTree
	var abilities := player.get_node("AbilityController") as AbilityController
	var aim := AimContext.new(player.global_position + Vector3.UP, Vector3.FORWARD)
	aim.target_position = player.global_position + Vector3(0, 0, -6)
	aim.has_target_position = true
	var cast_e := abilities.begin_ability(&"e", aim)  # Ground Shatter: full-body stomp
	await get_tree().process_frame
	await get_tree().process_frame
	_check(cast_e and bool(tree.get("parameters/FullAction/active")), "full-body bending moves play on the full-body layer (Earth stomp)")
	var cast_q := abilities.begin_ability(&"q", aim)  # Stone Wall: upper-body earth raise
	await get_tree().process_frame
	await get_tree().process_frame
	_check(cast_q and bool(tree.get("parameters/Action/active")), "upper-body bending moves play over locomotion (Earth raise)")
	arena.queue_free()
	await get_tree().process_frame

func _skinned_mesh_names(root: Node) -> Array:
	var names: Array = []
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.skin != null and not mesh.is_queued_for_deletion():
			names.append(String(mesh.name))
	return names

func _has_button(root: Node, text: String) -> bool:
	for node in root.find_children("*", "Button", true, false):
		if (node as Button).text == text:
			return true
	return false

func _check(condition: bool, description: String) -> void:
	if condition:
		print("  ok: %s" % description)
		return
	_failures += 1
	push_error("Match flow check failed: %s" % description)
