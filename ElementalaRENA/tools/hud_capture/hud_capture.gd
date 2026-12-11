extends Node
## Captures the in-match HUD (Lightning player vs Fire rival, part health, ultimate charging and
## ready) to build/hud/. Needs a window (no --headless):
## $GV --path . res://tools/hud_capture/hud_capture.tscn

const DUEL_ARENA: PackedScene = preload("res://scenes/arenas/duel_arena.tscn")
const OUT: String = "res://build/hud/"

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	MatchSettings.player_element = 4
	MatchSettings.rival_element = 0
	MatchSettings.start_new_match()
	var arena := DUEL_ARENA.instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	await get_tree().create_timer(0.5).timeout
	var player := arena.get_node("Player") as CharacterMovement
	var rival := arena.get_node("AIFighter") as CharacterMovement
	(rival.get_node("AIFighterBrain") as AIFighterBrain).active = false
	rival.get_node("AIFighterBrain").set_physics_process(false)
	player.get_node("PlayerInput").set_process(false)
	rival.global_position = player.global_position + Vector3(0, 0, -7)
	HealthComponent.find_on(player).current_health = 196.0
	HealthComponent.find_on(rival).current_health = 58.0
	var abilities := player.get_node("AbilityController") as AbilityController
	abilities.set_ultimate_charge(AbilityController.ULTIMATE_MAX * 0.62)
	await get_tree().create_timer(1.5).timeout
	await _shot("hud_charging.png")
	abilities.set_ultimate_charge(AbilityController.ULTIMATE_MAX)
	await get_tree().create_timer(0.8).timeout
	await _shot("hud_ready.png")
	get_tree().quit(0)

func _shot(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + file_name))
	print("saved ", OUT + file_name)
