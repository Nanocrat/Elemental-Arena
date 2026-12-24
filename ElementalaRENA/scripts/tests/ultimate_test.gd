extends Node3D
## Headless checks for ultimates: the meter fills from damage, a partly filled meter can't
## cast, and each of Fire/Water/Earth/Air's ultimates does its job and has its answer (D44).
## Lightning Rod and Masquerade are covered in lightning_test and shadow_test.

const DUEL_ARENA: PackedScene = preload("res://scenes/arenas/duel_arena.tscn")
const NAMES: Array[String] = ["Fire", "Water", "Earth", "Air"]

var _failures: int = 0

func _ready() -> void:
	RetiredKits.use()
	_run.call_deferred()

func _run() -> void:
	for element in range(4):
		await _trial(element)
	if _failures == 0:
		print("Ultimate tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _trial(element: int) -> void:
	MatchSettings.player_element = element
	MatchSettings.rival_element = (element + 1) % 4
	MatchSettings.start_new_match()
	var arena := DUEL_ARENA.instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var player := arena.get_node("Player") as CharacterMovement
	var rival := arena.get_node("AIFighter") as CharacterMovement
	player.get_node("PlayerInput").set_process(false)
	(rival.get_node("AIFighterBrain") as AIFighterBrain).active = false
	rival.get_node("AIFighterBrain").set_physics_process(false)
	rival.set_move_direction(Vector3.ZERO)
	var abilities := player.get_node("AbilityController") as AbilityController
	var ult := abilities.get_ability(AbilityController.ULTIMATE_ID)
	_check(ult != null, "%s has an ultimate" % NAMES[element])
	abilities.set_ultimate_charge(40.0)
	_check(not abilities.begin_ability(AbilityController.ULTIMATE_ID, _aim(player, rival)), "%s can't ultimate on a partial meter" % NAMES[element])
	var before := abilities.ultimate_charge
	DamageService.apply_damage(rival, 20.0, player)
	_check(abilities.ultimate_charge > before + 2.0, "%s gains meter from dealing damage" % NAMES[element])
	# A hair under full (float rounding) must still top up to ready, not stick at 99%.
	abilities.set_ultimate_charge(AbilityController.ULTIMATE_MAX - 0.0004)
	abilities.add_ultimate_charge(0.008)
	_check(abilities.is_ultimate_ready(), "%s meter fills from a hair under full (%.4f)" % [NAMES[element], abilities.ultimate_charge])
	# Fire's ring and Water's flood are centred on the caster, so the rival stands close for those.
	var gap: float = [1.5, 6.0, 9.0, 9.0][element]
	player.global_position = Vector3(0.0, 0.05, 4.0)
	rival.global_position = Vector3(0.0, 0.05, 4.0 - gap)
	await get_tree().physics_frame
	var rival_health := HealthComponent.find_on(rival)
	rival_health.reset_to_full()
	abilities.set_ultimate_charge(AbilityController.ULTIMATE_MAX)
	_check(abilities.is_ultimate_ready(), "%s meter full" % NAMES[element])
	_check(abilities.begin_ability(AbilityController.ULTIMATE_ID, _aim(player, rival)), "%s casts %s" % [NAMES[element], ult.display_name if ult != null else "?"])
	_check(abilities.ultimate_charge == 0.0, "%s meter empties on cast" % NAMES[element])
	match element:
		0:
			await _crucible(player, rival, abilities, ult as UltimateDefinition)
		1:
			await _high_tide(player, rival, ult as UltimateDefinition)
		2:
			await _fault_line(arena, rival)
		3:
			await _typhoon(player, rival)
	arena.queue_free()
	await get_tree().process_frame

## Fire: Fire's cooldowns speed up inside the ring; the closed ring erupts on a rival left inside.
func _crucible(player: CharacterMovement, rival: CharacterMovement, abilities: AbilityController, ult: UltimateDefinition) -> void:
	var health := HealthComponent.find_on(rival)
	await get_tree().create_timer(ult.cast_seconds + ult.ult_windup + 0.5).timeout
	_check(abilities.cooldown_rate_bonus > 1.4, "Crucible: Fire's cooldowns run faster inside the ring (x%.2f)" % abilities.cooldown_rate_bonus)
	var combo := player.get_node("BasicAttackComboController") as BasicAttackComboController
	_check(combo.speed_scale > 1.2, "Crucible: and his basic attacks are faster (x%.2f)" % combo.speed_scale)
	await get_tree().create_timer(ult.ult_duration).timeout
	var taken := health.maximum_health - health.current_health
	_check(taken >= ult.ult_damage * 0.8, "Crucible: the closed ring erupts on a rival left inside (%.0f)" % taken)
	_check(is_equal_approx(abilities.cooldown_rate_bonus, 1.0) and is_equal_approx(combo.speed_scale, 1.0), "Crucible: the cooldown and attack-speed boosts end with the ring")
	# A second ring: a rival standing where the flames pass is burned and thrown out.
	health.reset_to_full()
	player.global_position = Vector3(0.0, 0.05, 4.0)
	rival.global_position = Vector3(0.0, 0.05, 4.0 - 5.0)
	abilities.set_ultimate_charge(AbilityController.ULTIMATE_MAX)
	abilities.begin_ability(AbilityController.ULTIMATE_ID, _aim(player, rival))
	await get_tree().create_timer(ult.cast_seconds + ult.ult_windup + ult.ult_duration * 0.75).timeout
	var burned := health.maximum_health - health.current_health
	_check(burned >= ult.ult_minor_damage * 0.8, "Crucible: crossing the closing flames burns (%.0f)" % burned)
	_check(Vector2(rival.global_position.x, rival.global_position.z - 4.0).length() > 5.0, "and throws the rival out of the ring")
	await get_tree().create_timer(ult.ult_duration * 0.3 + 0.5).timeout

## Water: the rival wades (slowed, Wet, model sunk), Water surfs; the freeze catches a grounded rival.
func _high_tide(player: CharacterMovement, rival: CharacterMovement, ult: UltimateDefinition) -> void:
	var health := HealthComponent.find_on(rival)
	await get_tree().create_timer(ult.cast_seconds + 1.0).timeout
	var rig := rival.get_node("VisualRig") as Node3D
	_check(rival.is_wading(), "High Tide: the rival wades through the flood")
	_check(rig.position.y < -0.15, "High Tide: the rival's model sinks into the water (%.2f)" % rig.position.y)
	_check(StatusEffects.for_target(rival).is_wet(), "High Tide: and stays Wet")
	_check(player.buff_speed_multiplier > 1.2 and (player.get_node("VisualRig") as Node3D).position.y > 0.2, "High Tide: Water surfs on top, faster")
	await get_tree().create_timer(ult.ult_duration - 1.0 + 0.2).timeout
	var status := StatusEffects.for_target(rival)
	var taken := health.maximum_health - health.current_health
	_check(status.frozen_left > 0.0 or rival.is_frozen(), "High Tide: the flood freezes a rival standing in it")
	_check(taken >= ult.ult_damage * 0.8, "High Tide: the freeze hits (%.0f)" % taken)
	await get_tree().create_timer(1.6).timeout
	_check(is_equal_approx(player.buff_speed_multiplier, 1.0), "High Tide: Water's surf boost ends")
	_check(absf(rig.position.y) < 0.05, "High Tide: the rival's model comes back up")

## Earth: the spires hit down the line and then stand as solid stone.
func _fault_line(arena: Node, rival: CharacterMovement) -> void:
	var health := HealthComponent.find_on(rival)
	var landed := false
	for frame in range(60 * 3):
		await get_tree().physics_frame
		if health.current_health < health.maximum_health * 0.85:
			landed = true
			break
	_check(landed, "Fault Line hits a rival 9 m away (health %.0f)" % health.current_health)
	await get_tree().create_timer(2.0).timeout
	var spires := arena.get_tree().current_scene.find_children("Spire*", "StaticBody3D", true, false)
	_check(spires.size() >= 6, "Fault Line: the spires still stand a few seconds later as solid stone (%d)" % spires.size())

## Air: the typhoon forms first, then holds the rival aloft without stunning them; a hit on Air frees them.
func _typhoon(player: CharacterMovement, rival: CharacterMovement) -> void:
	var health := HealthComponent.find_on(rival)
	await get_tree().create_timer(0.8 + 0.3).timeout
	_check(not rival.is_held_aloft(), "Typhoon: while it forms it doesn't grab yet")
	await get_tree().create_timer(1.2).timeout
	_check(rival.is_held_aloft(), "Typhoon: then it holds the rival aloft")
	_check(not rival.is_staggered(), "Typhoon: but the rival isn't stunned, so they can fight back")
	_check(rival.global_position.y > 1.0, "Typhoon: the rival is up in the air (%.1f m)" % rival.global_position.y)
	_check(health.current_health < health.maximum_health, "Typhoon: the wind chips at them")
	DamageService.apply_damage(player, 4.0, rival)
	await get_tree().create_timer(0.5).timeout
	_check(not rival.is_held_aloft(), "Typhoon: a hit on Air breaks the rival free")
	var before := health.current_health
	await get_tree().create_timer(2.5).timeout
	_check(health.current_health > before - 10.0, "Typhoon: a freed rival misses the slam (lost %.0f)" % (before - health.current_health))

func _aim(player: Node3D, rival: Node3D) -> AimContext:
	var origin := player.global_position + Vector3.UP * 1.5
	var aim := AimContext.new(origin, (rival.global_position - origin).normalized())
	aim.target_position = rival.global_position
	aim.has_target_position = true
	return aim

func _check(condition: bool, label: String) -> void:
	if not condition:
		_failures += 1
		print("FAIL ", label)
	else:
		print("ok   ", label)
