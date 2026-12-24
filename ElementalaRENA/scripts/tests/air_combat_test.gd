extends Node3D
## Headless checks for the Combat Update (D93): launch, dash up and the air string of every element, the ultimate cast in
## the air, the answer to a last-moment dodge, one cooldown for both recoveries, and one move at a time (links, fumbles).
## `-- --only=<element>` or `-- --part=rules` runs one part.

const DUEL_ARENA: PackedScene = preload("res://scenes/arenas/duel_arena.tscn")

var _failures: int = 0

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var only := ""
	var part := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--only="):
			only = argument.get_slice("=", 1)
		if argument.begins_with("--part="):
			part = argument.get_slice("=", 1)
	if part != "rules":
		for element in range(MatchSettings.ELEMENT_IDS.size()):
			if only == "" or String(MatchSettings.ELEMENT_IDS[element]) == only:
				await _test_element(element)
	if only == "":
		await _test_recovery()
		await _test_commitment()
	if _failures == 0:
		print("Air combat test passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _arena(element: int) -> Array:
	MatchSettings.player_element = element
	MatchSettings.rival_element = 1 if element != 1 else 0
	MatchSettings.start_new_match()
	var arena := DUEL_ARENA.instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	await _frames(2)
	var player := arena.get_node("Player") as CharacterMovement
	var rival := arena.get_node("AIFighter") as CharacterMovement
	(rival.get_node("AIFighterBrain") as AIFighterBrain).active = false
	rival.get_node("AIFighterBrain").set_physics_process(false)
	rival.set_move_direction(Vector3.ZERO)
	player.get_node("PlayerInput").set_process(false)
	await _place(player, rival, 2.2)
	return [arena, player, rival]

func _place(player: CharacterMovement, rival: CharacterMovement, gap: float) -> void:
	for body: CharacterMovement in [player, rival]:
		body.shake_off()
		body.velocity = Vector3.ZERO
	player.global_position = Vector3(0.0, 0.05, gap * 0.5)
	rival.global_position = Vector3(0.0, 0.05, -gap * 0.5)
	player.aim_forward = Vector3.FORWARD
	rival.aim_forward = Vector3.BACK
	player.face_direction(Vector3.FORWARD, 0.2)
	rival.face_direction(Vector3.BACK, 0.2)
	HealthComponent.find_on(player).reset_to_full()
	HealthComponent.find_on(rival).reset_to_full()
	await _frames(12)

func _frames(count: int) -> void:
	for index in range(count):
		await get_tree().physics_frame

func _until(done: Callable, seconds: float) -> bool:
	for index in range(int(seconds * Engine.physics_ticks_per_second)):
		if done.call():
			return true
		await get_tree().physics_frame
	return bool(done.call())

func _aim(from: Node3D, target: Node3D) -> AimContext:
	var origin := from.global_position + Vector3.UP * 1.3
	var aim := AimContext.new(origin, (target.global_position + Vector3.UP - origin).normalized())
	aim.target_position = target.global_position + Vector3.UP
	aim.has_target_position = true
	aim.hit_node = target
	return aim

func _abilities(body: Node) -> AbilityController:
	return body.get_node("AbilityController") as AbilityController

func _test_element(element: int) -> void:
	var id := String(MatchSettings.ELEMENT_IDS[element])
	var parts := await _arena(element)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := _abilities(player)
	var duel := Duelist.of(player)
	var combo := player.get_node("BasicAttackComboController") as BasicAttackComboController
	var theirs := HealthComponent.find_on(rival)
	var source := player.get_node("VisualRig").get("_source_player") as AnimationPlayer
	for move: AbilityDefinition in combo.combo_definition.air_string + ([abilities.get_ability(&"x_air"), abilities.get_ability(DuelMoveset.ANSWER)] as Array[AbilityDefinition]):
		_check(move != null and source.has_animation(move.cast_animation), "%s: %s has its clip" % [id, move.display_name if move != null else "a move"])
	# Launch, dash up, three blows, and down.
	abilities.begin_ability(DuelMoveset.RISE, _aim(player, rival))
	_check(await _until(func() -> bool: return duel.can_chase(), 1.2), "%s launches" % id)
	var top := [0.0]
	await _until(func() -> bool:
		top[0] = maxf(top[0], rival.global_position.y)
		return top[0] > 2.4, 0.6)
	_check(top[0] > 2.4, "%s launches high (%.1f m)" % [id, top[0]])
	var gap := player.global_position.distance_to(rival.global_position)
	_check(duel.try_chase(), "%s chases" % id)
	_check(await _until(func() -> bool: return player.global_position.distance_to(rival.global_position) < 2.4, 0.5), "%s dashes to them (%.1f m from %.1f)" % [id, player.global_position.distance_to(rival.global_position), gap])
	for blow in range(3):
		var move := combo.combo_definition.air_string[blow]
		var before := theirs.current_health
		_check(await _until(func() -> bool: return combo.request_attack() and abilities.is_active(move.ability_id), 0.8), "%s air blow %d is %s" % [id, blow + 1, move.display_name])
		_check(await _until(func() -> bool: return theirs.current_health < before, 0.6), "%s air blow %d lands (%.1f m apart)" % [id, blow + 1, player.global_position.distance_to(rival.global_position)])
		var apart := player.global_position - rival.global_position
		_check(blow == 2 or apart.length() < 2.6 and absf(apart.y) < 1.4, "%s air blow %d is struck beside them (%.1f m, %.1f below)" % [id, blow + 1, apart.length(), -apart.y])
		if blow < 2:
			_check(not rival.is_grounded() and rival.velocity.y > 0.0, "%s air blow %d keeps them up" % [id, blow + 1])
	await _frames(2)
	_check(rival.velocity.y < -10.0, "%s: the third sends them down (%.1f m/s)" % [id, rival.velocity.y])
	await _until(func() -> bool: return player.is_grounded() and rival.is_grounded() and not rival.is_knocked_down(), 4.0)
	await _frames(40)
	# The ultimate, from the air.
	await _place(player, rival, 4.0)
	player.global_position.y = 2.6
	player.velocity = Vector3.ZERO
	await _frames(2)
	abilities.set_ultimate_charge(AbilityController.ULTIMATE_MAX)
	_check(abilities.begin_ability(&"x", _aim(player, rival)) and abilities.is_active(&"x_air") and not abilities.is_active(&"x"), "%s: in the air the ultimate is another one" % id)
	_check(not abilities.is_ultimate_ready(), "%s: and costs the same charge" % id)
	_check(await _until(func() -> bool: return not abilities.is_active(&"x_air"), 5.0), "%s: it ends" % id)
	var dealt := theirs.maximum_health - theirs.current_health
	_check(dealt > 35.0 and dealt < 110.0, "%s: it lands (%.0f damage)" % [id, dealt])
	_check(await _until(func() -> bool: return player.is_grounded(), 3.0), "%s: and comes down" % id)
	await _until(func() -> bool: return rival.is_grounded() and not rival.is_knocked_down(), 3.0)
	await _frames(70)
	# A heavy slipped at the last moment, and answered.
	await _place(player, rival, 2.4)
	await _until(func() -> bool: return _abilities(rival).get_refusal(DuelMoveset.HEAVY).is_empty(), 3.0)
	_check(_abilities(rival).begin_ability(DuelMoveset.HEAVY, _aim(rival, player)), "%s: the rival swings" % id)
	await _until(func() -> bool: return _abilities(rival).blow_lands_within(0.2, 1.5), 1.2)
	player.set_move_direction(Vector3.RIGHT)
	player.dodge()
	player.set_move_direction(Vector3.ZERO)
	await _frames(3)
	_check(rival.is_stilled() and duel.can_answer(), "%s: a last-moment dodge holds them" % id)
	_check(not _abilities(rival).get_refusal(&"q").is_empty(), "%s: held, they can't cast" % id)
	var stood := rival.global_position
	await _frames(16)
	_check(rival.global_position.distance_to(stood) < 0.35 and is_equal_approx(HealthComponent.find_on(player).current_health, HealthComponent.find_on(player).maximum_health), "%s: held, they barely move and don't land it" % id)
	var whole := theirs.current_health
	_check(combo.request_attack() and abilities.is_active(DuelMoveset.ANSWER), "%s: an attack is the answer" % id)
	_check(await _until(func() -> bool: return not abilities.is_active(DuelMoveset.ANSWER), 2.5), "%s: the answer ends" % id)
	_check(whole - theirs.current_health > 15.0, "%s: the answer lands (%.0f damage)" % [id, whole - theirs.current_health])
	(parts[0] as Node).queue_free()
	await _frames(3)

func _test_recovery() -> void:
	var parts := await _arena(0)
	var player := parts[1] as CharacterMovement
	player.apply_knockback(Vector3.UP * 14.0, 0.8)
	await _until(func() -> bool: return player.is_launched(), 0.5)
	await _frames(32)
	player.dodge()
	player.jump()
	await _frames(1)
	_check(player.is_launched() and player.movement_mode == CharacterMovement.MovementMode.NORMAL, "launched, neither Dodge nor Jump gets out (D95)")
	var duel := Duelist.of(player)
	duel.flow = 2.0
	_check(duel.press_catch() and not player.is_launched() and not player.is_staggered(), "two strokes of Flow do")
	(parts[0] as Node).queue_free()
	await _frames(3)

func _test_commitment() -> void:
	var parts := await _arena(0)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := _abilities(player)
	var links := [0]
	abilities.linked.connect(func(_move: AbilityDefinition) -> void: links[0] += 1)
	_check(abilities.begin_ability(&"q", _aim(player, rival)), "an ability starts")
	await _frames(2)
	_check(abilities.get_refusal(&"r") == &"committed", "another can't until it has landed (%s)" % abilities.get_refusal(&"r"))
	var before := HealthComponent.find_on(rival).current_health
	_check(await _until(func() -> bool: return abilities.get_refusal(&"r").is_empty(), 2.0) and HealthComponent.find_on(rival).current_health < before, "it lands and the next is free")
	_check(abilities.begin_ability(&"r", _aim(player, rival)) and links[0] == 1, "cast then, it links")
	(parts[0] as Node).queue_free()
	await _frames(3)
	# The player mashing: the second press comes far too early.
	parts = await _arena(0)
	player = parts[1] as CharacterMovement
	rival = parts[2] as CharacterMovement
	abilities = _abilities(player)
	await _place(player, rival, 2.2)
	var input := player.get_node("PlayerInput") as PlayerInput
	input.set_process(true)
	var fumbles := [0]
	abilities.fumbled.connect(func() -> void: fumbles[0] += 1)
	abilities.begin_ability(DuelMoveset.HEAVY, _aim(player, rival))
	for press in range(6):
		input._press_ability(&"r")
		await _frames(3)
	_check(fumbles[0] == 1 or abilities.is_active(&"r") == false, "mashing doesn't get it out early")
	_check(fumbles[0] == 1, "and trips the fighter up once (%d)" % fumbles[0])
	(parts[0] as Node).queue_free()
	await _frames(3)

func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAILED: " + message)
