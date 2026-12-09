extends Node3D
## Headless checks for Sinkhole (slow, then launch), hold-to-place casting, Inferno Vortex
## (spins the model, slings fireballs, restores on release) and the tuning changes.

const DUEL_ARENA: PackedScene = preload("res://scenes/arenas/duel_arena.tscn")

var _failures: int = 0

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	await _test_sinkhole_and_placement()
	await _test_vortex()
	await _test_tuning()
	await _test_right_click()
	if _failures == 0:
		print("New moves tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _arena(player_element: int) -> Array:
	MatchSettings.player_element = player_element
	MatchSettings.rival_element = 0
	MatchSettings.quick_cast = false
	MatchSettings.start_new_match()
	var arena := DUEL_ARENA.instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var player := arena.get_node("Player") as CharacterMovement
	var rival := arena.get_node("AIFighter") as CharacterMovement
	(rival.get_node("AIFighterBrain") as AIFighterBrain).active = false
	rival.get_node("AIFighterBrain").set_physics_process(false)
	rival.set_move_direction(Vector3.ZERO)
	rival.set_sprint_active(false)
	player.global_position = Vector3(0.0, 0.05, 4.0)
	rival.global_position = Vector3(0.0, 0.05, -4.0)
	await get_tree().create_timer(0.3).timeout
	return [arena, player, rival]

func _test_sinkhole_and_placement() -> void:
	var parts := await _arena(2)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var input := player.get_node("PlayerInput") as PlayerInput
	input.set_process(false)
	var abilities := player.get_node("AbilityController") as AbilityController
	_check(abilities.get_ability(&"e") is SinkholeDefinition, "Earth E is now Sinkhole")
	# Hold E: a marker appears instead of casting.
	input.call("_press_ability", &"e")
	_check(get_tree().current_scene.find_children("*", "PlacementIndicator", true, false).size() + find_children("*", "PlacementIndicator", true, false).size() > 0, "holding a placed ability shows the ground marker")
	_check(abilities.get_cooldown_remaining(&"e") == 0.0, "nothing is cast while aiming")
	# Aim at the rival and let go.
	input.set("_placement_target", rival.global_position)
	input.call("_finish_placement")
	_check(abilities.get_cooldown_remaining(&"e") > 0.0, "releasing casts it")
	_check(input.get("_indicator") == null and (input.get("_placing") as StringName).is_empty(), "the marker goes away on release")
	var rival_health := HealthComponent.find_on(rival)
	await get_tree().create_timer(0.8).timeout
	_check(rival.is_slowed(), "quicksand slows a fighter standing in it")
	var lifted := false
	for frame in range(150):
		await get_tree().physics_frame
		if rival.velocity.y > 6.0 or rival.global_position.y > 1.5:
			lifted = true
			break
	_check(lifted, "the sinkhole erupts and throws them into the air")
	_check(rival_health.current_health < rival_health.maximum_health - 20.0, "and it hurts (%.0f)" % rival_health.current_health)
	(parts[0] as Node).queue_free()
	await get_tree().process_frame

func _test_vortex() -> void:
	var parts := await _arena(0)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	player.get_node("PlayerInput").set_process(false)
	var abilities := player.get_node("AbilityController") as AbilityController
	var rig := player.get_node("VisualRig") as Node3D
	var yaw := rig.rotation.y
	var aim := AimContext.new(player.global_position + Vector3.UP, Vector3.FORWARD)
	_check(abilities.begin_ability(&"r", aim), "Inferno Vortex starts")
	var spun := 0.0
	var last := rig.rotation.y
	for frame in range(40):
		await get_tree().physics_frame
		spun += absf(rig.rotation.y - last)
		last = rig.rotation.y
	_check(spun > TAU, "the model whirls while spinning (%.1f rad)" % spun)
	_check(get_tree().get_nodes_in_group(ElementalProjectile.GROUP).size() >= 3, "it slings fireballs")
	abilities.release_ability(&"r", aim)
	await get_tree().create_timer(0.3).timeout
	_check(is_equal_approx(rig.rotation.y, yaw), "the model faces forward again after letting go")
	_check(is_equal_approx(player.speed_multiplier, 1.0), "movement speed is restored")
	(parts[0] as Node).queue_free()
	await get_tree().process_frame

func _test_tuning() -> void:
	var parts := await _arena(0)
	var player := parts[1] as CharacterMovement
	player.get_node("PlayerInput").set_process(false)
	var abilities := player.get_node("AbilityController") as AbilityController
	_check(abilities.get_ability(&"fire_basic_1").heat_cost == 0.0, "Fire autos don't build heat")
	abilities.add_heat(40.0)
	var rival := parts[2] as CharacterMovement
	var before := abilities.heat
	var aim := AimContext.new(player.global_position + Vector3.UP * 1.25, (rival.global_position + Vector3.UP - player.global_position - Vector3.UP * 1.25).normalized())
	abilities.begin_ability(&"fire_basic_1", aim)
	await get_tree().create_timer(0.5).timeout
	_check(abilities.heat < before, "a landed Fire auto vents a little heat (%.1f -> %.1f)" % [before, abilities.heat])
	player.dodge()
	await get_tree().create_timer(0.5).timeout
	var position := player.global_position
	player.dodge()
	await get_tree().physics_frame
	_check(player.movement_mode != CharacterMovement.MovementMode.DASH, "dodge has a cooldown (%.2fs)" % player.dash_cooldown)
	_check(position.distance_to(player.global_position) < 1.0, "the second dodge didn't fire")
	(parts[0] as Node).queue_free()
	await get_tree().process_frame

func _test_right_click() -> void:
	# Every element has a right-click ability.
	for element in range(4):
		var definition := load("res://resources/elements/%s.tres" % ["fire", "water", "earth", "air"][element]) as ElementDefinition
		var found := false
		for ability in definition.abilities:
			found = found or ability.ability_id == &"rmb"
		_check(found, "%s has a right-click ability" % definition.display_name)
	# Fire: a tap is a small shot, a full charge hits much harder.
	var parts := await _arena(0)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	player.get_node("PlayerInput").set_process(false)
	var abilities := player.get_node("AbilityController") as AbilityController
	var rival_health := HealthComponent.find_on(rival)
	var aim := _aim_at(player, rival)
	_check(abilities.begin_ability(&"rmb", aim), "Blazing Orb starts charging")
	await get_tree().create_timer(0.05).timeout
	abilities.release_ability(&"rmb", aim)
	await get_tree().create_timer(0.6).timeout
	var tap_damage := rival_health.maximum_health - rival_health.current_health
	rival_health.reset_to_full()
	abilities.reset_cooldowns()
	await get_tree().create_timer(0.8).timeout
	abilities.begin_ability(&"rmb", _aim_at(player, rival))
	await get_tree().create_timer(1.3).timeout
	abilities.release_ability(&"rmb", _aim_at(player, rival))
	await get_tree().create_timer(0.7).timeout
	var full_damage := rival_health.maximum_health - rival_health.current_health
	_check(tap_damage > 0.0 and full_damage > tap_damage * 2.0, "a full charge hits far harder than a tap (%.0f vs %.0f)" % [full_damage, tap_damage])
	(parts[0] as Node).queue_free()
	await get_tree().process_frame
	# Water: Tide Guard blunts a hit from the front and eats projectiles.
	parts = await _arena(1)
	player = parts[1]
	rival = parts[2]
	player.get_node("PlayerInput").set_process(false)
	abilities = player.get_node("AbilityController") as AbilityController
	var my_health := HealthComponent.find_on(player)
	player.rotation.y = 0.0
	_check(abilities.begin_ability(&"rmb", AimContext.new(player.global_position, Vector3.FORWARD)), "Tide Guard goes up")
	await get_tree().physics_frame
	DamageService.apply_hit(player, 20.0, rival, Vector3.BACK, 8.0, 0.0, 0.2)
	_check(my_health.maximum_health - my_health.current_health < 8.0, "a hit from the front is blunted (%.0f taken)" % (my_health.maximum_health - my_health.current_health))
	abilities.release_ability(&"rmb", AimContext.new(player.global_position, Vector3.FORWARD))
	await get_tree().physics_frame
	var before := my_health.current_health
	DamageService.apply_hit(player, 20.0, rival, Vector3.BACK, 0.0, 0.0, 0.0)
	_check(is_equal_approx(before - my_health.current_health, 20.0), "with the guard down hits land in full")
	(parts[0] as Node).queue_free()
	await get_tree().process_frame
	# Earth: Boulder Shield is thrown on release and shoves.
	parts = await _arena(2)
	player = parts[1]
	rival = parts[2]
	player.get_node("PlayerInput").set_process(false)
	abilities = player.get_node("AbilityController") as AbilityController
	rival_health = HealthComponent.find_on(rival)
	abilities.begin_ability(&"rmb", _aim_at(player, rival))
	await get_tree().create_timer(0.5).timeout
	abilities.release_ability(&"rmb", _aim_at(player, rival))
	var shoved := false
	for frame in range(60):
		await get_tree().physics_frame
		shoved = shoved or rival.is_shoved()
	_check(rival_health.current_health < rival_health.maximum_health - 15.0, "the thrown boulder hits hard")
	_check(shoved, "and shoves them back")
	(parts[0] as Node).queue_free()
	await get_tree().process_frame
	# Air: Vacuum drags them in and the pop launches them.
	parts = await _arena(3)
	player = parts[1]
	rival = parts[2]
	player.get_node("PlayerInput").set_process(false)
	abilities = player.get_node("AbilityController") as AbilityController
	var spot := rival.global_position + Vector3(2.5, 0.0, 0.0)
	var vacuum_aim := AimContext.new(player.global_position + Vector3.UP, (spot - player.global_position).normalized())
	vacuum_aim.target_position = spot
	vacuum_aim.has_target_position = true
	var start := rival.global_position
	_check(abilities.begin_ability(&"rmb", vacuum_aim), "Vacuum is placed")
	await get_tree().create_timer(0.9).timeout
	_check(rival.global_position.distance_to(spot) < start.distance_to(spot) - 0.8, "it drags them in")
	var launched := false
	for frame in range(90):
		await get_tree().physics_frame
		launched = launched or rival.is_launched()
	_check(launched, "the pop launches them")
	(parts[0] as Node).queue_free()
	await get_tree().process_frame

func _aim_at(player: Node3D, target: Node3D) -> AimContext:
	var origin := player.global_position + Vector3.UP * 1.2
	var aim := AimContext.new(origin, (target.global_position + Vector3.UP - origin).normalized())
	aim.target_position = target.global_position + Vector3.UP
	aim.has_target_position = true
	return aim

func _check(condition: bool, label: String) -> void:
	if condition:
		print("ok   ", label)
	else:
		_failures += 1
		print("FAIL ", label)
