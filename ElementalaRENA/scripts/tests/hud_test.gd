extends Node3D
## Headless checks for the brush-and-ink fight HUD ("Stillness"): pigments, fonts, strokes.
## Headless Godot does not compile shaders: their look is checked by tools/hud_capture.

var _failures: int = 0

func _ready() -> void:
	await _run()
	if _failures == 0:
		print("HUD tests passed.")
	get_tree().quit(1 if _failures > 0 else 0)

func _run() -> void:
	_test_pigments()
	_test_kit()
	_test_bar()
	_test_notes()
	await _test_squad_plates()
	await _test_duel_hud()
	await _test_warnings()
	await _test_charge_moves()
	await _test_name_tags()

func _test_pigments() -> void:
	var spares: Array[Color] = [Color("c23a74"), Color("0f7f86"), Color("4a5bc4"), Color("8b4a2b")]
	_check(InkKit.assign_pigments([&"fire", &"water"]) == [Color("e8391b"), Color("1e6fd0")], "different elements keep their pigments")
	_check(InkKit.assign_pigments([&"fire", &"fire"]) == [Color("e8391b"), spares[0]], "the later of two Fires takes a spare")
	var six := InkKit.assign_pigments([&"fire", &"fire", &"fire", &"fire", &"fire", &"fire"])
	_check(six.slice(1, 5) == spares and six[5] == Color("e8391b"), "six Fires use every spare, then repeat")
	_check(InkKit.pigment(&"nope") == InkKit.INK, "an unknown element is plain ink")

func _test_kit() -> void:
	for id in MatchSettings.ELEMENT_IDS:
		_check(InkKit.PIGMENTS.has(id), "%s has a pigment" % id)
		_check(InkKit.character_font().has_char(String(InkKit.CHARACTERS[id]).unicode_at(0)), "%s has a character" % id)
	for font in [InkKit.title_font(), InkKit.body_font()]:
		_check(_missing_glyphs("Zoë علي Олег", font as Font) == 0, "names in Arabic and Cyrillic can be drawn")
	_check(_missing_glyphs(String.chr(0x10FFFD), InkKit.body_font()) == 1, "(and the check does notice an empty box)")
	var body := InkKit.body_font()
	var short := InkKit.fit("WWWWWWWWWWWWWWWW", body, 16, 100.0)
	_check(short.ends_with("…") and body.get_string_size(short, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x <= 100.0, "a long name is shortened to fit")
	_check(InkKit.fit("Kaz", body, 16, 100.0) == "Kaz", "a short one is left alone")

func _test_bar() -> void:
	var bar := InkBar.new()
	var other := InkBar.new()
	add_child(bar)
	add_child(other)
	bar.show_values(0.4, 0.7, 0.0, Color.RED)
	var ink := bar.material as ShaderMaterial
	_check(is_equal_approx(ink.get_shader_parameter("fill"), 0.4) and is_equal_approx(ink.get_shader_parameter("trail"), 0.7)
		and ink.get_shader_parameter("pigment") == Color.RED, "a bar passes its health, trail and pigment to the brush")
	_check(ink != other.material, "every bar has its own brush")
	bar.show_values(1.4, -1.0, 0.0, Color.RED)
	_check(ink.get_shader_parameter("fill") == 1.0 and ink.get_shader_parameter("trail") == 0.0, "values stay between empty and full")
	bar.queue_free()
	other.queue_free()

func _test_notes() -> void:
	_check(InkPlate.note(true, true, 0.24, false) == "Needs help", "an ally under a quarter health needs help")
	_check(InkPlate.note(true, true, 0.25, true) == "", "a healthy ally has no note")
	_check(InkPlate.note(false, true, 0.1, true) == "Ultimate ready", "an enemy's ready ultimate is announced")
	_check(InkPlate.note(false, true, 0.1, false) == "", "an enemy's low health shows on the bar only")
	_check(InkPlate.note(true, false, 0.0, true) == "Out", "the fallen are out")

func _test_squad_plates() -> void:
	var parts := await _arena(MatchSettings.GameMode.TEAMS_3V3)
	var arena_match := parts[1] as ArenaMatch
	var hud := arena_match.get_node("HUD") as MatchHud
	var elements := [1, 2, 3, 4, 5, 6]
	for index in range(arena_match.fighters.size()):
		_abilities(arena_match.fighters[index]).loadout = MatchSettings.element_loadout(elements[index])
	await _frames(3)
	var seen: Dictionary = {}
	for fighter in arena_match.fighters:
		seen[hud.pigment_of(fighter)] = true
	_check(seen.size() == 6, "six different elements, six different pigments")
	for fighter in arena_match.fighters:
		_abilities(fighter).loadout = MatchSettings.element_loadout(0)
	await _frames(3)
	seen.clear()
	for fighter in arena_match.fighters:
		seen[hud.pigment_of(fighter)] = true
	_check(seen.size() == 5 and hud.pigment_of(arena_match.player) == InkKit.pigment(&"fire"), "six Fires: yours is Fire's own, spares for the rest")
	for fighter in arena_match.fighters:
		if fighter != arena_match.player:
			_abilities(fighter).ultimate_cast.emit(_abilities(fighter).get_ability(AbilityController.ULTIMATE_ID))
			var side := "Ally" if arena_match.is_ally(fighter) else "Enemy"
			_check(hud._banner_caster.text == side + " Fire's ultimate", "the banner says whose side cast it (%s)" % hud._banner_caster.text)
	# Someone leaves mid-fight (online quit): their plate stays, crossed out, without errors.
	var enemies := hud.find_child("Enemies", true, false) as SquadPlates
	var leaver := arena_match.fighters.filter(func(f: Node3D) -> bool: return not arena_match.is_ally(f))[0] as Node3D
	var plate := enemies.plate_of(leaver)
	HealthComponent.find_on(leaver).current_health = 0.0
	await _frames(2)
	_check(plate.shown_note() == "Out", "a fallen enemy's plate says Out")
	arena_match.fighters.erase(leaver)
	leaver.free()
	await _frames(3)
	_check(plate.shown_note() == "Out" and enemies.fighter_count() == 3, "and still does once they have left the match")
	await _close(parts)

func _test_duel_hud() -> void:
	MatchSettings.player_element = 0
	var parts := await _arena(MatchSettings.GameMode.DUEL)
	var arena_match := parts[1] as ArenaMatch
	var hud := arena_match.get_node("HUD") as MatchHud
	var player := arena_match.player as CharacterMovement
	var abilities := _abilities(player)
	(player.get_node("PlayerInput") as PlayerInput).select_element(1)
	await _frames(2)
	_check(hud._player_plate.shown_name() == "Water" and hud.pigment_of(player) == InkKit.pigment(&"water"), "switching to Water repaints your plate at once")
	var slot := hud._slots[1]
	abilities.reset_cooldowns()
	await _frames(2)
	_check(slot.state()["filled"] == 1.0 and slot.state()["text"] == "", "a ready ability is a full blot")
	abilities.set_cooldown(&"q", 3.2)
	await _frames(1)
	_check(slot.state()["text"] == "4" and float(slot.state()["filled"]) < 1.0, "a recovering one counts the seconds")
	abilities.set_cooldown(&"q", 0.6)
	await _frames(1)
	_check(String(slot.state()["text"]).begins_with("0."), "with tenths in the last second (%s)" % slot.state()["text"])
	_check(hud._dodge.state()["caption"] == MatchHud.key_label("dodge"), "the mark under the reticle is the dodge, named by its key")
	player.apply_knockdown(1.0)
	await _frames(2)
	_check(hud._dodge.state()["caption"] == "Recover", "knocked down, it says Recover")
	arena_match._show_versus()
	var versus := hud.get_node("Versus") as VersusBanner
	_check(versus._left_colors[0] == hud.pigment_of(player) and versus._right_colors[0] == hud.pigment_of(arena_match.opponent), "the versus intro uses the plates' colours")
	var rival := _abilities(arena_match.opponent)
	rival.set_ultimate_charge(AbilityController.ULTIMATE_MAX)
	await _frames(2)
	_check(hud._opponent_plate.shown_note() == "Ultimate ready", "a rival's ultimate is named when it fills")
	await get_tree().create_timer(InkPlate.WORDS_SECONDS + 0.3).timeout
	_check(hud._opponent_plate.shown_note() == "" and hud._opponent_plate.shows_ultimate(), "then only a small mark stays")
	rival.set_ultimate_charge(0.0)
	await _frames(2)
	_check(not hud._opponent_plate.shows_ultimate(), "until it is spent")
	arena_match._flash_message("KO", 0.5, InkKit.SEAL, 120, true)
	await _frames(2)
	_check(hud.message.visible and hud.message.text == "KO" and hud._strike.visible, "a K.O. lands on a stroke of ink")
	arena_match._flash_message("Round 2", 0.5, InkKit.INK, 60)
	await _frames(2)
	_check(hud.message.text == "Round 2" and not hud._strike.visible, "which other messages don't have")
	hud.set_score(2, 2, 1, 1)
	_check(hud.round_text() == "Last round", "one win each of two: the last round")
	hud.set_score(2, 2, 1, 0)
	_check(hud.round_text() == "Round 2", "otherwise the round's number")
	hud.set_score(1, 1, 0, 0)
	_check(hud.round_text() == "Round 1", "training is never the last round")
	hud.set_stage(3, 7, 2)
	_check(hud.round_text() == "Stage 3 of 7", "the Gauntlet counts stages")
	abilities.ultimate_cast.emit(abilities.get_ability(AbilityController.ULTIMATE_ID))
	await _frames(2)
	_check(hud._banner.visible and hud._banner_title.text == abilities.get_ability(AbilityController.ULTIMATE_ID).display_name and hud._banner_caster.text == "Your ultimate",
		"an ultimate is named on its stroke")
	_check(hud.banner_bottom() < 0.45 * hud._root.size.y, "which keeps clear of the middle of the screen")
	arena_match._flash_message("KO", 0.3, InkKit.SEAL, 120, true)
	_check(not hud._banner.visible, "a K.O. sweeps the ultimate's banner away")
	await get_tree().create_timer(0.5).timeout
	_check(not hud._banner.visible, "for good")
	abilities.ultimate_cast.emit(abilities.get_ability(AbilityController.ULTIMATE_ID))
	abilities.ultimate_cast.emit(abilities.get_ability(AbilityController.ULTIMATE_ID))
	await _frames(2)
	_check(hud._banner.visible, "the next ultimate shows as usual, cast twice in a row too")
	await get_tree().create_timer(MatchHud.BANNER_SECONDS + 0.3).timeout
	_check(not hud._banner.visible, "and is gone again after a moment")
	await _close(parts)

func _test_warnings() -> void:
	var camera := Camera3D.new()
	add_child(camera)
	camera.make_current()
	var view := get_viewport().get_visible_rect().size
	_check(EdgeMarkers.edge_of(camera, Vector3(0, 0, -10), view) == Vector2.INF, "someone in view needs no marker")
	_check(EdgeMarkers.edge_of(camera, Vector3(20, 0, -1), view).x == view.x and EdgeMarkers.edge_of(camera, Vector3(-20, 0, -1), view).x == 0.0, "off to a side: that edge")
	var behind := EdgeMarkers.edge_of(camera, Vector3(0.5, 0, 10), view)
	_check(behind.x == view.x and behind.y >= view.y * 0.3 and behind.y <= view.y * 0.75, "behind you: still an edge, clear of the corners")
	camera.free()

	var parts := await _arena(MatchSettings.GameMode.TEAMS_2V2)
	var arena_match := parts[1] as ArenaMatch
	var markers := arena_match.get_node("HUD").find_child("EdgeMarkers", true, false) as EdgeMarkers
	var player := arena_match.player
	var ally: Node3D
	var enemy: Node3D
	for fighter in arena_match.fighters:
		if fighter != player:
			if arena_match.is_ally(fighter):
				ally = fighter
			else:
				enemy = fighter
	var eye := get_viewport().get_camera_3d()
	for fighter in arena_match.fighters:
		(fighter as CharacterMovement).set_physics_process(false)
	var ahead := -eye.global_basis.z
	ahead.y = 0.0
	var front := eye.global_position + ahead.normalized() * 12.0
	var back := eye.global_position - ahead.normalized() * 12.0
	for fighter in arena_match.fighters:
		if fighter != player:
			fighter.global_position = front
	_abilities(enemy).loadout = MatchSettings.element_loadout(0)
	_check(_hold(enemy, &"rmb"), "(the enemy holds Blazing Orb)")
	_check(markers.warnings().is_empty(), "a charge you can see needs no warning")
	enemy.global_position = back
	_check(markers.warnings().size() == 1 and markers.warnings()[0]["fighter"] == enemy, "one behind you does")
	player.set_meta(&"blind_until", GameClock.now_msec() + 60000)
	_check(markers.warnings().is_empty(), "but not while you are blinded")
	player.remove_meta(&"blind_until")
	enemy.set_meta(&"masquerade_copies", [])
	_check(markers.warnings().is_empty(), "nor from a Shadow behind Masquerade")
	enemy.remove_meta(&"masquerade_copies")
	_check(markers.lost_allies().is_empty(), "an ally in view needs no arrow")
	ally.global_position = back
	_check(markers.lost_allies() == ([ally] as Array[Node3D]), "one behind you gets one")
	HealthComponent.find_on(ally).current_health = 0.0
	_check(markers.lost_allies().is_empty(), "a fallen one does not")
	HealthComponent.find_on(player).current_health = 0.0
	_check(markers.warnings().is_empty(), "and the fallen player is not warned")
	await _close(parts)

## Online name tags (built here without a connection): not over a Shadow who is hiding.
func _test_name_tags() -> void:
	var parts := await _arena(MatchSettings.GameMode.DUEL)
	var enemy := (parts[1] as ArenaMatch).opponent
	_check(NameTags.shows(enemy) and OverheadBars.shows(enemy), "an enemy has a name tag and a health bar overhead")
	enemy.set_meta(&"shadow_melded", true)
	_check(not NameTags.shows(enemy), "not while melded into the shadows")
	_check(not OverheadBars.shows(enemy), "nor a health bar")
	enemy.remove_meta(&"shadow_melded")
	enemy.set_meta(&"masquerade_copies", [])
	_check(not NameTags.shows(enemy), "nor among Masquerade's copies")
	enemy.remove_meta(&"masquerade_copies")
	HealthComponent.find_on(enemy).current_health = 0.0
	_check(not NameTags.shows(enemy), "nor once down")
	await _close(parts)

## The moves you hold to charge: reported while held, gone once let go or cut off.
func _test_charge_moves() -> void:
	var parts := await _arena(MatchSettings.GameMode.DUEL)
	var player := (parts[1] as ArenaMatch).player as CharacterMovement
	var abilities := _abilities(player)
	_check(abilities.get_charging_ability() == null, "nobody charges at rest")
	for held in [[0, &"rmb", "Comet Kick"], [0, &"f", "Backdraft"], [1, &"rmb", "Glacier Lance"], [3, &"rmb", "Needle of Wind"], [4, &"rmb", "Thunder Needle"], [5, &"rmb", "The Long Arm"], [6, &"rmb", "Long Blade"]]:
		abilities.loadout = MatchSettings.element_loadout(held[0])
		abilities.reset_cooldowns()
		_hold(player, held[1])
		await _frames(2)
		var charging := abilities.get_charging_ability()
		_check(charging != null and charging.display_name == held[2], "holding %s is seen as charging" % held[2])
		abilities.cancel_ability(held[1])
		_check(abilities.get_charging_ability() == null, "and stops when cut off")
	abilities.loadout = MatchSettings.element_loadout(0)
	abilities.reset_cooldowns()
	_hold(player, &"rmb")
	await get_tree().create_timer(0.4).timeout
	abilities.release_ability(&"rmb", _aim(player))
	_check(abilities.get_charging_ability() == null, "or let go")
	(player.get_node("PlayerInput") as PlayerInput).select_element(6)
	abilities.reset_cooldowns()
	await get_tree().create_timer(1.2).timeout   # the shot's recovery
	player.global_position.y += 9.0
	for frame in range(3):
		await get_tree().physics_frame
	(player.get_node("BasicAttackComboController") as BasicAttackComboController).request_attack()
	_check(abilities.get_charging_ability() != null and abilities.get_charging_ability().display_name == "Sky Cleave", "Sky Cleave in the air counts too")
	await _close(parts)

func _aim(fighter: Node3D) -> AimContext:
	return AimContext.new(fighter.global_position + Vector3.UP * 1.5, Vector3.FORWARD)

func _hold(fighter: Node3D, ability_id: StringName) -> bool:
	return _abilities(fighter).begin_ability(ability_id, _aim(fighter))

## Loads a mode's arena on the Grand Dojo (no countdown, AI off) and returns [arena, match].
func _arena(mode: int) -> Array:
	MatchSettings.training_mode = false
	MatchSettings.game_mode = mode
	MatchSettings.map_index = MatchSettings.DOJO_MAP
	MatchSettings.rounds_to_win = 2
	MatchSettings.start_new_match()
	var arena := (load(MatchSettings.get_map_scene()) as PackedScene).instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	for brain in arena.find_children("*", "AIFighterBrain", true, false):
		(brain as AIFighterBrain).active = false
	await get_tree().create_timer(0.5).timeout
	return [arena, arena.get_node("ArenaMatch")]

func _close(parts: Array) -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	(parts[0] as Node).queue_free()
	await _frames(2)

func _abilities(fighter: Node) -> AbilityController:
	return fighter.get_node("AbilityController") as AbilityController

func _frames(count: int) -> void:
	for index in range(count):
		await get_tree().process_frame

## Characters of `value` that would show as empty boxes, system fallback fonts included.
func _missing_glyphs(value: String, font: Font) -> int:
	var line := TextLine.new()
	line.add_string(value, font, 16)
	var missing := 0
	for glyph in TextServerManager.get_primary_interface().shaped_text_get_glyphs(line.get_rid()):
		if not (glyph["font_rid"] as RID).is_valid():
			missing += 1
	return missing

func _check(condition: bool, label: String) -> void:
	if condition:
		print("ok: ", label)
	else:
		_failures += 1
		push_error("FAILED: " + label)
