extends Node3D
## Headless checks for ultimates: the meter fills from damage, a partly filled meter can't
## cast, and each element's ultimate lands on a rival standing in its path.

const DUEL_ARENA: PackedScene = preload("res://scenes/arenas/duel_arena.tscn")
const NAMES: Array[String] = ["Fire", "Water", "Earth", "Air"]

var _failures: int = 0

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	for element in range(4):
		await _trial(element)
	_check(int(FlipbookFx.play_counts.get(&"sun_orb", 0)) > 0 and int(FlipbookFx.play_counts.get(&"fire_explosion", 0)) > 0,
		"Sunfall drops the drawn sun and bursts into the drawn explosion")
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
	# Line the rival up 9 m in front and fire.
	player.global_position = Vector3(0.0, 0.05, 4.0)
	rival.global_position = Vector3(0.0, 0.05, -5.0)
	await get_tree().physics_frame
	var rival_health := HealthComponent.find_on(rival)
	rival_health.reset_to_full()
	abilities.set_ultimate_charge(AbilityController.ULTIMATE_MAX)
	_check(abilities.is_ultimate_ready(), "%s meter full" % NAMES[element])
	_check(abilities.begin_ability(AbilityController.ULTIMATE_ID, _aim(player, rival)), "%s casts %s" % [NAMES[element], ult.display_name if ult != null else "?"])
	_check(abilities.ultimate_charge == 0.0, "%s meter empties on cast" % NAMES[element])
	var landed := false
	for frame in range(60 * 6):
		await get_tree().physics_frame
		if rival_health.current_health < rival_health.maximum_health * 0.85:
			landed = true
			break
	_check(landed, "%s's %s hits a rival 9 m away (health %.0f)" % [NAMES[element], ult.display_name if ult != null else "?", rival_health.current_health])
	arena.queue_free()
	await get_tree().process_frame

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
