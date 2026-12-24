extends Node
## Captures the in-match HUD (Lightning player unless --element says otherwise) to build/hud/. Needs a window (no --headless):
## $GV --path . res://tools/hud_capture/hud_capture.tscn [-- --element=steel --map=0..4|all
##   --mode=duel|ffa|2v2|3v3|koth --balance --combo --blind --messages --film --moments]
## Shots: abilities recovering with fighters hidden behind you, then an ultimate being cast.
## --strokes shows brush strokes alone on paper, stone and black.

const OUT: String = "res://build/hud/"
const MODES: Dictionary = {"duel": MatchSettings.GameMode.DUEL, "ffa": MatchSettings.GameMode.FFA, "2v2": MatchSettings.GameMode.TEAMS_2V2,
	"3v3": MatchSettings.GameMode.TEAMS_3V3, "koth": MatchSettings.GameMode.KING_OF_THE_HILL}
const STONE_ARENA: int = 1

var _args: Dictionary = {}

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		_args[parts[0]] = parts[1] if parts.size() > 1 else ""
	if _args.has("strokes"):
		await _capture_strokes()
		get_tree().quit(0)
		return
	var map := String(_args.get("map", str(STONE_ARENA)))
	for index in range(MatchSettings.MAP_SCENES.size()) if map == "all" else [int(map)]:
		await _capture(index)
	get_tree().quit(0)

func _capture(map: int) -> void:
	MatchSettings.player_element = MatchSettings.ELEMENT_IDS.find(StringName(_args.get("element", "lightning")))
	MatchSettings.rival_element = 0
	MatchSettings.map_index = map
	MatchSettings.game_mode = MODES[_args.get("mode", "duel")]
	MatchSettings.start_new_match()
	var arena := (load(MatchSettings.MAP_SCENES[map]) as PackedScene).instantiate()
	var arena_match := arena.get_node("ArenaMatch") as ArenaMatch
	arena_match.countdown_enabled = false
	add_child(arena)
	await get_tree().create_timer(0.5).timeout
	var player := arena.get_node("Player") as CharacterMovement
	var rival := arena.get_node("AIFighter") as CharacterMovement
	for brain in arena.find_children("*", "AIFighterBrain", true, false):
		(brain as AIFighterBrain).active = false
		brain.set_physics_process(false)
	player.get_node("PlayerInput").set_process(false)
	rival.global_position = player.global_position + Vector3(0, 0, -7)
	HealthComponent.find_on(player).current_health = 196.0
	(arena_match.get_node("HUD") as MatchHud).set_score(2, 2, 1, 0)
	HealthComponent.find_on(rival).current_health = 58.0
	if _args.has("blind"):
		player.set_meta(&"blind_until", GameClock.now_msec() + 60000)
	if _args.has("film"):
		await _film(arena_match)
		arena.queue_free()
		await get_tree().process_frame
		return
	if _args.has("combo"):   # a string running, health smouldering, the dodge coming back (D93)
		await get_tree().create_timer(1.0).timeout
		rival.global_position = player.global_position + Vector3(0, 0, -2.4)
		var plain := load("res://resources/abilities/shadow/shadow_basic_attack_1.tres") as AbilityDefinition
		DamageService.apply_ability_hit(player, 60.0, rival, Vector3.BACK, plain, Color.WHITE)
		player.shake_off()
		for hit in range(7):
			HealthComponent.find_on(rival).reset_to_full()
			DamageService.apply_ability_hit(rival, 7.0, player, Vector3.ZERO, plain, Color.WHITE)
			await get_tree().create_timer(0.12).timeout
		player.dodge()
		await get_tree().create_timer(0.35).timeout
		await _shot("hud_combo")
		player.apply_knockdown(1.5)
		await get_tree().create_timer(0.5).timeout
		await _shot("hud_down")
		arena.queue_free()
		await get_tree().process_frame
		return
	if _args.has("messages"):
		await _capture_messages(arena_match)
		arena.queue_free()
		await get_tree().process_frame
		return
	if _args.has("balance"):   # the duel's marks (D88)
		await get_tree().create_timer(1.0).timeout
		rival.global_position = player.global_position + Vector3(0, 0, -3.2)
		var duel := Duelist.of(player)
		duel.balance = 46.0
		duel.add_flow(2.4)
		var theirs := Duelist.of(rival)
		theirs.balance = 30.0
		await get_tree().create_timer(0.3).timeout
		await _shot("hud_balance")
		await get_tree().create_timer(0.3).timeout
		theirs.strain(500.0)
		await get_tree().create_timer(0.4).timeout
		await _shot("hud_broken")
		arena.queue_free()
		await get_tree().process_frame
		return
	if _args.has("moments"):   # Flow spent and parries, as the other side sees them (D95)
		await get_tree().create_timer(1.0).timeout
		var enemy := Duelist.of(rival)
		for kind: StringName in [&"free", &"overdraw", &"turned", &"mine"]:
			enemy.flow = 3.0
			await get_tree().create_timer(1.8).timeout
			var ahead := -get_viewport().get_camera_3d().global_basis.z
			ahead.y = 0.0
			rival.global_position = player.global_position + ahead.normalized() * 5.0 + Vector3.UP * 0.05
			rival.velocity = Vector3.ZERO
			await get_tree().create_timer(0.2).timeout
			print(kind, " gap %.1f" % rival.global_position.distance_to(player.global_position))
			if kind == &"free":
				enemy.spend_flow(2)
			elif kind == &"overdraw":
				enemy.spend_flow(1)
			if kind == &"mine":
				DuelFx.play(&"turned", player)
			else:
				DuelFx.play(kind, rival)
			await get_tree().create_timer(0.28).timeout
			await _shot("hud_moment_%s" % kind)
		arena.queue_free()
		await get_tree().process_frame
		return
	var abilities := player.get_node("AbilityController") as AbilityController
	abilities.set_ultimate_charge(AbilityController.ULTIMATE_MAX * 0.62)
	await get_tree().create_timer(1.2).timeout
	abilities.set_cooldown(&"q", 3.4)
	abilities.set_cooldown(&"f", 1.2)
	abilities.add_heat(0.64 * abilities.get_element().heat_max if abilities.uses_heat() else 0.0)
	_hide_behind(arena_match)
	await get_tree().create_timer(0.35).timeout
	await _shot("hud_charging")
	abilities.set_ultimate_charge(AbilityController.ULTIMATE_MAX)
	await get_tree().create_timer(0.3).timeout   # saving the last shot froze the clock
	abilities.ultimate_cast.emit(abilities.get_ability(AbilityController.ULTIMATE_ID))
	await get_tree().create_timer(0.6).timeout
	await _shot("hud_ultimate")
	arena.queue_free()
	await get_tree().process_frame

## Intro, "Fight", an ultimate and a K.O. one after another, to record with --write-movie.
func _film(arena_match: ArenaMatch) -> void:
	arena_match._show_versus()
	await get_tree().create_timer(VersusBanner.SHOW_SECONDS + 0.3).timeout
	arena_match._flash_message("Round 1", 1.0, InkKit.INK, 60)
	await get_tree().create_timer(1.5).timeout
	arena_match._flash_message("Fight", 0.7, InkKit.INK, 96)
	await get_tree().create_timer(1.3).timeout
	var abilities := arena_match.player.get_node("AbilityController") as AbilityController
	abilities.ultimate_cast.emit(abilities.get_ability(AbilityController.ULTIMATE_ID))
	await get_tree().create_timer(MatchHud.BANNER_SECONDS + 0.4).timeout
	arena_match._flash_message("KO", arena_match.knockout_real_seconds, InkKit.SEAL, 120, true)
	await get_tree().create_timer(2.3).timeout

## The versus intro, then the centre messages.
func _capture_messages(arena_match: ArenaMatch) -> void:
	arena_match._show_versus()
	await get_tree().create_timer(0.8).timeout
	await _shot("hud_versus")
	await get_tree().create_timer(3.0).timeout
	arena_match._flash_message("Fight", 1.5, InkKit.INK, 96)
	await get_tree().create_timer(0.35).timeout
	await _shot("hud_fight")
	await get_tree().create_timer(2.0).timeout
	arena_match._flash_message("KO", 1.5, InkKit.SEAL, 120, true)
	await get_tree().create_timer(0.35).timeout
	await _shot("hud_ko")

func _capture_strokes() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var grounds: Array[Color] = [InkKit.PAPER, Color("8c8478"), Color("120c0c")]
	for i in range(3):
		var ground := ColorRect.new()
		ground.color = grounds[i]
		ground.position = Vector2(i * 427, 0)
		ground.size = Vector2(427, 720)
		layer.add_child(ground)
		var ids := InkKit.PIGMENTS.keys()
		for k in range(12):
			var bar := InkBar.new()
			bar.stroke_seed = k
			bar.mirrored = k % 2 == 1
			bar.size = Vector2(380, 34) if k < 7 else Vector2(291, 20)
			bar.position = Vector2(20, 18 + k * 60) if k < 7 else Vector2(20, 440 + (k - 7) * 54)
			ground.add_child(bar)
			bar.show_values([1.0, 0.72, 0.5, 0.85, 0.3, 0.6, 0.12, 0.9, 0.55, 0.2, 0.06, 0.75][k], [0.0, 0.88, 0.0, 0.0, 0.45, 0.0, 0.0, 0.0, 0.7, 0.0, 0.0, 0.0][k],
				0.0, InkKit.pigment(ids[k % 7]))
	await get_tree().create_timer(0.3).timeout
	await _shot("strokes")

## An enemy charging Blazing Orb behind you, and in teams an ally out of sight too.
func _hide_behind(arena_match: ArenaMatch) -> void:
	var camera := get_viewport().get_camera_3d()
	var back := camera.global_basis.z
	back.y = 0.0
	var spot := arena_match.player.global_position + back.normalized() * 14.0
	for fighter in arena_match.fighters:
		if fighter == arena_match.player:
			continue
		var body := fighter as CharacterMovement
		body.set_physics_process(false)
		if arena_match.is_ally(fighter):
			body.global_position = spot + camera.global_basis.x * -6.0
			HealthComponent.find_on(fighter).current_health = 60.0
		elif fighter == arena_match.opponent:
			body.global_position = spot + camera.global_basis.x * 6.0
			var abilities := fighter.get_node("AbilityController") as AbilityController
			abilities.loadout = MatchSettings.element_loadout(0)
			abilities.set_ultimate_charge(AbilityController.ULTIMATE_MAX)
			abilities.begin_ability(&"rmb", AimContext.new(fighter.global_position + Vector3.UP, Vector3.UP))

func _shot(file_name: String) -> void:
	for key in ["element", "mode"]:
		if _args.has(key):
			file_name += "_" + String(_args[key])
	if _args.has("blind"):
		file_name += "_blind"
	if _args.get("map", "") != "" and not file_name.contains("map"):
		file_name += "_map%d" % MatchSettings.map_index
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + file_name + ".png"))
	print("saved ", OUT + file_name + ".png")
