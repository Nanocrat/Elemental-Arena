extends Node3D
## Headless checks for the duel mechanics (D88): every element's heavy, launcher, slam and Final Stroke, the
## hold-to-heavy input, Catch and returned shots, Balance, Stillness, Flow (overdraw, break free) and Chase.
## `-- --part=moves` / `-- --part=rules` runs half of it.

const DUEL_ARENA: PackedScene = preload("res://scenes/arenas/duel_arena.tscn")

var _failures: int = 0

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var part := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--part="):
			part = argument.get_slice("=", 1)
	if part != "rules":
		for element in range(MatchSettings.ELEMENT_IDS.size()):
			await _test_moves(element)
	if part != "moves":
		await _test_hold_input()
		await _test_wear_out()
		await _test_light_stun()
		await _test_catch()
		await _test_catch_limits()
		await _test_balance()
		await _test_stillness()
		await _test_flow()
		await _test_chase()
	if _failures == 0:
		print("Duel tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _arena(element: int, rival_element: int = 0) -> Array:
	MatchSettings.player_element = element
	MatchSettings.rival_element = rival_element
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
	await _place(player, rival, 2.4)
	return [arena, player, rival]

## Both on the ground, `gap` metres apart, the player facing the rival.
func _place(player: CharacterMovement, rival: CharacterMovement, gap: float) -> void:
	for body: CharacterMovement in [player, rival]:
		body.velocity = Vector3.ZERO
	player.global_position = Vector3(0.0, 0.05, gap * 0.5)
	rival.global_position = Vector3(0.0, 0.05, -gap * 0.5)
	player.aim_forward = Vector3.FORWARD
	rival.aim_forward = Vector3.BACK
	player.face_direction(Vector3.FORWARD, 0.2)
	rival.face_direction(Vector3.BACK, 0.2)
	await _frames(12)

func _frames(count: int) -> void:
	for index in range(count):
		await get_tree().physics_frame

func _aim(from: Node3D, target: Node3D) -> AimContext:
	var origin := from.global_position + Vector3.UP * 1.3
	var aim := AimContext.new(origin, (target.global_position + Vector3.UP - origin).normalized())
	aim.target_position = target.global_position + Vector3.UP
	aim.has_target_position = true
	return aim

func _close(parts: Array) -> void:
	(parts[0] as Node).queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

func _abilities(body: Node) -> AbilityController:
	return body.get_node("AbilityController") as AbilityController

func _health(body: Node) -> HealthComponent:
	return HealthComponent.find_on(body)

## Waits until `done` is true, `seconds` at most.
func _until(done: Callable, seconds: float) -> bool:
	for index in range(int(seconds * Engine.physics_ticks_per_second)):
		if done.call():
			return true
		await get_tree().physics_frame
	return bool(done.call())

func _test_moves(element: int) -> void:
	var id := String(MatchSettings.ELEMENT_IDS[element])
	var parts := await _arena(element)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := _abilities(player)
	var rig := player.get_node("VisualRig")
	var source := rig.get("_source_player") as AnimationPlayer
	for move_id in DuelMoveset.IDS:
		var move := abilities.get_ability(move_id)
		if move == null:
			_check(id == "steel" and move_id == DuelMoveset.FALL, "%s has a %s" % [id, move_id])
			continue
		_check(source.has_animation(move.cast_animation), "%s %s has its clip %s" % [id, move_id, move.cast_animation])
		var strike := move as DuelStrikeDefinition
		if strike != null:
			_check(strike.hit_times.size() == strike.hit_damage.size(), "%s %s: a damage for every blow" % [id, move_id])
			for effect in strike.effects:
				var known: bool = effect.id in ["spikes", "shake"] or VfxSpawner.load_recipe(String(effect.id)) != null
				_check(known, "%s %s draws %s" % [id, move_id, effect.id])
	var victim := _health(rival)
	for move_id: StringName in [DuelMoveset.HEAVY, DuelMoveset.RISE, DuelMoveset.FALL, DuelMoveset.FINISHER]:
		var strike := abilities.get_ability(move_id) as DuelStrikeDefinition
		if strike == null:
			continue
		victim.reset_to_full()
		await _until(func() -> bool: return not rival.is_staggered() and not rival.is_knocked_down() and rival.is_on_floor() and not player.is_staggered(), 5.0)
		await _place(player, rival, 2.4)
		var duel := Duelist.of(rival)
		duel.balance = Duelist.BALANCE_MAX
		duel._immune_left = 0.0
		if move_id == DuelMoveset.FALL:
			player.global_position.y = 3.0
			player.velocity = Vector3.ZERO
			await _frames(2)
		var before := victim.current_health
		var aim := _aim(player, rival)
		aim.hit_node = rival
		_check(abilities.begin_ability(move_id, aim), "%s starts its %s" % [id, move_id])
		var highest := [0.0]
		var done := await _until(func() -> bool:
			highest[0] = maxf(highest[0], rival.velocity.y)
			return not abilities.is_active(move_id), 4.0)
		await _frames(3)
		highest[0] = maxf(highest[0], rival.velocity.y)
		var dealt := before - victim.current_health
		_check(done and dealt > strike.hit_damage[strike.hit_damage.size() - 1] * 0.5, "%s %s lands (%.1f damage)" % [id, move_id, dealt])
		if move_id == DuelMoveset.RISE:
			_check(highest[0] > 5.0, "%s launcher throws them up (%.1f m/s)" % [id, highest[0]])
		if move_id == DuelMoveset.HEAVY:
			_check(duel.balance < Duelist.BALANCE_MAX - 20.0, "%s heavy breaks into Balance (%.0f left)" % [id, duel.balance])
	await _close(parts)

## D90: the longer a combo holds somebody, the less each blow does, until it can't hold them any more.
func _test_wear_out() -> void:
	var parts := await _arena(2)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var victim := HealthComponent.find_on(rival)
	victim.reset_to_full()
	await _frames(80)
	var bites: Array[float] = []
	var free_at := -1
	for blow in range(14):
		var before := victim.current_health
		DamageService.resolve_hit(rival, 20.0, player, Vector3.FORWARD, 1.0, 0.0, 0.5, Color.WHITE, 1.0, 0.0, 0.0)
		bites.append(before - victim.current_health)
		if free_at < 0 and rival.get_stagger_left() < 0.05:
			free_at = blow
		await _frames(12)
	_check(bites[13] < bites[0] * 0.5, "the last blow of a long combo does far less (%.1f, then %.1f)" % [bites[0], bites[13]])
	_check(free_at > 1, "and after a while it holds nobody (blow %d)" % free_at)
	await _frames(100)
	var rested := victim.current_health
	DamageService.resolve_hit(rival, 20.0, player, Vector3.FORWARD, 1.0, 0.0, 0.5, Color.WHITE, 1.0, 0.0, 0.0)
	_check(is_equal_approx(rested - victim.current_health, bites[0]), "back on their feet, blows count in full again")
	await _close(parts)

## D95: lights stun, only Flow gets out of it, and one string is about all they can hold.
func _test_light_stun() -> void:
	var parts := await _arena(0)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var light := load("res://resources/abilities/fire/fire_light_1.tres") as AbilityDefinition
	var theirs := _abilities(rival)
	HealthComponent.find_on(rival).reset_to_full()
	await _frames(80)
	DamageService.apply_ability_hit(rival, 1.0, player, Vector3.FORWARD, light)
	_check(rival.is_staggered() and theirs.get_refusal(&"q") == &"staggered", "a light stuns: no casting")
	rival.dodge()
	rival.jump()
	await _frames(2)
	_check(rival.movement_mode == CharacterMovement.MovementMode.NORMAL and rival.is_on_floor(), "no dodging or jumping either")
	var duel := Duelist.of(rival)
	duel.flow = 2.0
	duel.wear_out(60.0, 0.4)
	_check(duel.wear_out(1.0, 0.4).x < 0.8, "(deep in a combo, blows do less)")
	rival.apply_knockback(Vector3.ZERO, 0.4)
	_check(duel.press_catch() and not rival.is_staggered(), "Break Free gets out")
	_check(is_equal_approx(duel.wear_out(1.0, 0.1).x, 1.0), "and the next combo counts in full")
	_check(DuelMarks.news_for(&"free", player, rival) != "" and DuelMarks.news_for(&"overdraw", player, rival) != "" and DuelMarks.news_for(&"turned", player, rival) != "", "the enemy reads about Flow spent and parries")
	# Whoever lands first stops the other's blow.
	await _frames(100)
	player.shake_off()
	var mine := player.get_node("BasicAttackComboController") as BasicAttackComboController
	var untouched := HealthComponent.find_on(rival).current_health
	mine.request_attack()
	DamageService.apply_ability_hit(player, 1.0, rival, Vector3.BACK, light)
	await _frames(40)
	_check(HealthComponent.find_on(rival).current_health >= untouched - 0.01, "a light that lands first stops the other")
	await _frames(100)
	# The same light without end, as fast as the string goes.
	duel._immune_left = 60.0   # their Balance is another matter
	var held := 0
	var held_late := 0
	for blow in range(24):
		DamageService.apply_ability_hit(rival, 0.5, player, Vector3.FORWARD, light)
		for frame in range(24):
			await get_tree().physics_frame
			if rival.is_staggered():
				held += 1
				if blow >= 12:
					held_late += 1
	_check(held > 60 and held < 130, "lights hold for about a string (%.1f s)" % (held / 60.0))
	_check(held_late == 0, "then not at all, however long they go on (%d frames)" % held_late)
	var wear := duel.wear_out(1.0, 0.5)
	_check(wear.y > 0.6, "and an ability after them still holds (%.2f)" % wear.y)
	await _frames(100)
	DamageService.apply_ability_hit(rival, 0.5, player, Vector3.FORWARD, light)
	_check(rival.is_staggered(), "a moment's peace, and they stun again")
	await _frames(60)
	duel._immune_left = 0.0
	duel.strain(500.0)
	await _frames(2)
	rival.dodge()
	_check(duel.is_broken() and rival.movement_mode == CharacterMovement.MovementMode.NORMAL, "no dodging out of a broken Balance")
	await _close(parts)

func _test_hold_input() -> void:
	var parts := await _arena(5)
	var player := parts[1] as CharacterMovement
	var combo := player.get_node("BasicAttackComboController") as BasicAttackComboController
	var abilities := _abilities(player)
	_press(&"basic_attack", true)
	var heavy := await _until(func() -> bool: return abilities.is_active(DuelMoveset.HEAVY), 0.6)
	_press(&"basic_attack", false)
	_check(heavy, "holding attack throws the heavy")
	await _until(func() -> bool: return not combo.is_attack_active() and not abilities.is_active(DuelMoveset.HEAVY), 2.0)
	await _frames(90)
	await _tap(&"basic_attack")
	_check(not await _until(func() -> bool: return abilities.is_active(DuelMoveset.HEAVY), 0.4), "a tap stays a light attack")
	await _frames(90)
	await _tap(&"basic_attack")
	await _until(func() -> bool: return not combo.is_attack_active(), 1.5)
	_press(&"basic_attack", true)
	var rise := await _until(func() -> bool: return abilities.is_active(DuelMoveset.RISE), 0.8)
	_press(&"basic_attack", false)
	_check(rise, "tap, then hold throws the launcher")
	await _until(func() -> bool: return not abilities.is_active(DuelMoveset.RISE), 2.0)
	await _frames(60)
	player.global_position.y = 4.0
	await _frames(3)
	_press(&"basic_attack", true)
	var fall := await _until(func() -> bool: return abilities.is_active(DuelMoveset.FALL), 0.6)
	_press(&"basic_attack", false)
	_check(fall, "holding attack in the air throws the slam")
	await _close(parts)

func _press(action: StringName, down: bool) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = down
	Input.parse_input_event(event)

func _tap(action: StringName) -> void:
	_press(action, true)
	await _frames(3)
	_press(action, false)

func _test_catch() -> void:
	var parts := await _arena(0, 0)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var duel := Duelist.of(player)
	# A melee blow: turned aside, the attacker reels and pays Balance.
	var blow := (load("res://resources/abilities/shadow/shadow_basic_attack_1.tres") as AbilityDefinition)
	var before := _health(player).current_health
	_check(duel.press_catch(), "catch opens")
	var landed := DamageService.apply_ability_hit(player, 10.0, rival, Vector3.BACK, blow, Color.WHITE)
	_check(not landed and is_equal_approx(_health(player).current_health, before), "a caught blow does nothing")
	await _frames(2)
	_check(_health(rival).current_health < _health(rival).maximum_health, "and part of it lands on its attacker instead")
	_check(rival.is_staggered() and Duelist.of(rival).balance < 80.0, "its attacker is thrown off balance")
	_check(duel.flow_strokes() == 1 and duel.is_still(), "the catcher gains a stroke and a stronger answer")
	# A shot: held, then thrown back at whoever sent it.
	await _frames(60)
	await _place(player, rival, 9.0)
	duel._still_left = 0.0
	var bolt := (load("res://resources/abilities/fire/fire_basic_attack_1.tres") as AbilityDefinition)
	_shoot(rival, player, bolt, 12.0)
	await _until(func() -> bool:
		for node in get_tree().get_nodes_in_group(ElementalProjectile.GROUP):
			if (node as Node3D).global_position.distance_to(player.global_position + Vector3.UP) < 4.0:
				return true
		return false, 1.0)
	before = _health(player).current_health
	var theirs := _health(rival)
	theirs.reset_to_full()
	duel.press_catch()
	_check(await _until(func() -> bool: return _abilities(player).is_active(DuelMoveset.RETURN), 0.5), "a parried shot flies back by itself")
	_check(is_equal_approx(_health(player).current_health, before), "and deals no damage")
	before = theirs.current_health
	_check(await _until(func() -> bool: return theirs.current_health < before - 12.0, 1.5), "it hits harder than it came (%.1f)" % (before - theirs.current_health))
	await _close(parts)

func _shoot(from: Node3D, at: Node3D, definition: AbilityDefinition, damage: float) -> void:
	var shot := definition.projectile_scene.instantiate() as ElementalProjectile
	var origin := from.global_position + Vector3(0.0, 1.1, 0.0)
	var direction := (at.global_position + Vector3.UP - origin).normalized()
	shot.configure(from, damage, 2.0, direction * 24.0, Vector3.ZERO, Color.WHITE)
	shot.configure_reaction(definition)
	get_tree().current_scene.add_child(shot)
	shot.global_position = origin + direction

func _test_catch_limits() -> void:
	var parts := await _arena(0, 5)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var duel := Duelist.of(player)
	var heavy := _abilities(rival).get_ability(DuelMoveset.HEAVY)
	duel.press_catch()
	_check(DamageService.apply_ability_hit(player, 10.0, rival, Vector3.BACK, heavy, Color.WHITE), "a heavy goes through a catch")
	await _frames(90)
	duel.press_catch()
	await _frames(int(Duelist.CATCH_WINDOW * 60.0) + 3)
	var light := load("res://resources/abilities/shadow/shadow_basic_attack_1.tres") as AbilityDefinition
	_check(DamageService.apply_ability_hit(player, 6.0, rival, Vector3.BACK, light, Color.WHITE), "a late blow beats a missed catch")
	_check(not duel.press_catch(), "and it can't be pressed again at once")
	await _close(parts)

func _test_balance() -> void:
	var parts := await _arena(5, 0)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var duel := Duelist.of(rival)
	duel.strain(500.0)
	_check(duel.is_broken() and rival.is_staggered(), "Balance gone: the fighter reels")
	_check(Duelist.of(player).find_finishable() == rival, "and can be finished")
	var before := _health(rival).current_health
	var combo := player.get_node("BasicAttackComboController") as BasicAttackComboController
	_check(combo.request_attack() and _abilities(player).is_active(DuelMoveset.FINISHER), "attack starts the Final Stroke")
	await _until(func() -> bool: return not _abilities(player).is_active(DuelMoveset.FINISHER), 3.0)
	var dealt := before - _health(rival).current_health
	_check(dealt > 45.0 and dealt < 100.0, "the Final Stroke hits hard, but doesn't end a round alone (%.0f)" % dealt)
	_check(is_equal_approx(duel.balance, Duelist.BALANCE_MAX) and not duel.is_broken(), "their Balance is whole again")
	duel.strain(500.0)
	_check(not duel.is_broken(), "and can't be broken again right away")
	await _until(func() -> bool: return not rival.is_staggered() and not rival.is_knocked_down(), 4.0)
	_check(not rival.is_staggered(), "they get up")
	# It comes back by itself.
	duel._immune_left = 0.0
	duel.strain(40.0)
	var low := duel.balance
	await _until(func() -> bool: return duel.balance > low + 5.0, 3.0)
	_check(duel.balance > low + 5.0, "Balance recovers when left alone")
	await _close(parts)

func _test_stillness() -> void:
	var parts := await _arena(0, 5)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var duel := Duelist.of(player)
	_check(_abilities(rival).begin_ability(DuelMoveset.HEAVY, _aim(rival, player)), "the rival throws a heavy")
	await _until(func() -> bool: return _abilities(rival).blow_lands_within(0.2, 1.5), 1.0)
	var before := _health(player).current_health
	player.set_move_direction(Vector3.RIGHT)
	player.dodge()
	player.set_move_direction(Vector3.ZERO)
	await _frames(2)
	_check(duel.is_still(), "a last-moment dodge enters Stillness")
	await _until(func() -> bool: return not _abilities(rival).is_active(DuelMoveset.HEAVY), 1.0)
	_check(is_equal_approx(_health(player).current_health, before), "and the blow misses")
	_check(duel.flow_strokes() == 1, "for a stroke of Flow")
	var plain := load("res://resources/abilities/shadow/shadow_basic_attack_1.tres") as AbilityDefinition
	var theirs := _health(rival)
	var full := theirs.current_health
	DamageService.apply_ability_hit(rival, 10.0, player, Vector3.FORWARD, plain, Color.WHITE)
	var strong := full - theirs.current_health
	full = theirs.current_health
	DamageService.apply_ability_hit(rival, 10.0, player, Vector3.FORWARD, plain, Color.WHITE)
	_check(strong > (full - theirs.current_health) * 1.3 and not duel.is_still(), "the next blow is stronger, once")
	await _frames(120)
	player.dodge()
	await _frames(2)
	_check(not duel.is_still(), "an ordinary dodge is just a dodge")
	await _close(parts)

func _test_flow() -> void:
	var parts := await _arena(0, 5)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var duel := Duelist.of(player)
	var abilities := _abilities(player)
	abilities.begin_ability(&"r", _aim(player, rival))
	await _frames(90)
	var id: StringName = &""
	for ability_id: StringName in [&"f", &"q", &"e", &"r", &"c"]:
		if abilities.get_cooldown_remaining(ability_id) > Duelist.OVERDRAW_MIN_COOLDOWN:
			id = ability_id
	_check(not id.is_empty(), "an ability is on cooldown")
	abilities.overdraws = true
	duel.flow = 0.0
	_check(not abilities.begin_ability(id, _aim(player, rival)), "no Flow, no cast")
	duel.add_flow(1.0)
	_check(abilities.begin_ability(id, _aim(player, rival)) and duel.flow_strokes() == 0, "a stroke casts it anyway")
	await _until(func() -> bool: return not player.is_input_locked() and player.is_on_floor(), 2.0)
	await _frames(60)
	await _place(player, rival, 2.0)
	player.apply_knockback(Vector3.ZERO, 1.0)
	await _frames(2)
	_check(player.is_staggered() and not duel.press_catch(), "being hit without Flow: no way out")
	duel.add_flow(2.0)
	_check(duel.press_catch() and not player.is_staggered(), "two strokes break free")
	await _frames(2)
	_check(rival.is_staggered() and duel.flow_strokes() == 0, "and throw the attacker back")
	await _close(parts)

func _test_chase() -> void:
	var parts := await _arena(5, 0)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var duel := Duelist.of(player)
	_check(not duel.try_chase(), "nobody launched, nothing to chase")
	_abilities(player).begin_ability(DuelMoveset.RISE, _aim(player, rival))
	_check(await _until(func() -> bool: return duel.can_chase(), 1.0), "a launcher opens a chase")
	await _frames(6)
	_check(duel.try_chase(), "jump follows them up")
	await _until(func() -> bool: return player.global_position.y > 0.9 and player.global_position.distance_to(rival.global_position) < 2.6, 0.6)
	_check(player.global_position.y > 0.7 and player.global_position.distance_to(rival.global_position) < 2.6, "to arm's length in the air (%.1f m, %.1f up)" % [player.global_position.distance_to(rival.global_position), player.global_position.y])
	# An air blow keeps them both up there.
	var blow := load("res://resources/abilities/shadow/shadow_basic_attack_1.tres") as AbilityDefinition
	await _frames(8)
	DamageService.apply_ability_hit(rival, 5.0, player, Vector3.FORWARD, blow, Color.WHITE)
	_check(rival.velocity.y > 2.0, "a light blow in the air keeps them up")
	await _close(parts)

func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("FAILED: " + message)
