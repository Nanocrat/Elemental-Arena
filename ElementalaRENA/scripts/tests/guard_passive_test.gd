extends Node3D
## Headless checks for D91: the guard (damage, Balance, breaking, sides, heavies, letting go), the HUD's word on abilities
## Flow would cast, uses left, HitFeel, and every element's passive. `-- --part=guard` / `passives` runs half.

const DUEL_ARENA: PackedScene = preload("res://scenes/arenas/duel_arena.tscn")
const LIGHT: String = "res://resources/abilities/{0}/{0}_light_1.tres"

var _failures: int = 0
var arena: Node
var player: CharacterMovement
var rival: CharacterMovement
var duel: Duelist

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var part := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--part="):
			part = argument.get_slice("=", 1)
	if part != "passives":
		await _guard()
		await _slots()
		await _feel()
	if part != "guard":
		await _rekindle()
		await _tides()
		await _plates()
		await _never_land()
		await _never_twice()
		await _unseen()
		await _white_hot()
	if _failures == 0:
		print("Guard and passive tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		push_error("FAILED: %s" % what)

func _frames(count: int) -> void:
	for index in range(count):
		await get_tree().physics_frame

func _open(element: StringName, rival_element: StringName = &"fire") -> void:
	if arena != null:
		arena.queue_free()
		await _frames(3)
	MatchSettings.player_element = MatchSettings.ELEMENT_IDS.find(element)
	MatchSettings.rival_element = MatchSettings.ELEMENT_IDS.find(rival_element)
	MatchSettings.start_new_match()
	arena = DUEL_ARENA.instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	await _frames(3)
	player = arena.get_node("Player")
	rival = arena.get_node("AIFighter")
	(rival.get_node("AIFighterBrain") as AIFighterBrain).active = false
	rival.get_node("AIFighterBrain").set_physics_process(false)
	rival.set_move_direction(Vector3.ZERO)
	player.get_node("PlayerInput").set_process(false)
	duel = Duelist.of(player)
	await _place(2.4)

func _place(gap: float) -> void:
	for body: CharacterMovement in [player, rival]:
		body.shake_off()
		body.velocity = Vector3.ZERO
	player.global_position = Vector3(0.0, 0.05, gap * 0.5)
	rival.global_position = Vector3(0.0, 0.05, -gap * 0.5)
	player.aim_forward = Vector3.FORWARD
	rival.aim_forward = Vector3.BACK
	player.face_direction(Vector3.FORWARD, 0.2)
	rival.face_direction(Vector3.BACK, 0.2)
	await _frames(14)

func _hp(body: Node3D) -> HealthComponent:
	return HealthComponent.find_on(body)

func _hit(from: CharacterMovement, at: CharacterMovement, amount: float, move: String = "", definition: AbilityDefinition = null) -> float:
	var health := _hp(at)
	var before := health.current_health
	if definition == null:
		definition = load(move if move != "" else LIGHT.format(["shadow"]))
	DamageService.apply_ability_hit(at, amount, from, at.global_position - from.global_position, definition, Color.WHITE)
	return before - health.current_health

func _guard() -> void:
	await _open(&"air", &"fire")
	Duelist.of(rival)._still_left = 0.0
	duel.press_guard()
	_check(duel.is_catching() and not duel.is_guarding(), "the key opens the parry first")
	await _frames(24)
	_check(duel.is_guarding(), "held on, it becomes a guard")
	var open := 10.0 * (_abilities(player).get_element().damage_taken)
	var lost := _hit(rival, player, 10.0)
	_check(lost > 0.0 and absf(lost - open * Duelist.GUARD_KEEP) < 0.6, "a guarded blow does a fifth (%.2f)" % lost)
	_check(duel.balance < 96.0, "and costs Balance (%.0f)" % duel.balance)
	_check(not player.is_staggered(), "without moving the guard")
	var spent := duel.balance
	await _frames(60)
	_check(duel.balance <= spent + 0.1, "Balance waits while the guard is up")
	var heavy := _hit(rival, player, 10.0, "", _abilities(rival).get_ability(DuelMoveset.HEAVY))
	_check(heavy > lost * 1.8, "a heavy gets much further through (%.2f)" % heavy)
	rival.global_position = player.global_position + Vector3(0.0, 0.0, 2.0)
	await _frames(2)
	var behind := _hit(rival, player, 10.0)
	_check(behind > lost * 3.0, "from behind the guard is no use (%.2f)" % behind)
	rival.global_position = player.global_position + Vector3(0.0, 0.0, -2.0)
	player.shake_off()
	await _frames(20)
	for blow in range(14):
		_hit(rival, player, 10.0)
		if duel.is_broken():
			break
	_check(duel.is_broken() and not duel.is_guarding(), "enough blows break it")
	await _open(&"air", &"fire")
	duel.press_guard()
	await _frames(24)
	duel.release_guard()
	_check(not duel.is_guarding() and not player.has_meta(&"guard"), "letting go lowers it")
	_check(not duel.press_guard() and not duel.is_catching(), "and it can't be tapped for another parry (D95)")
	await _frames(24)
	_check(not duel.is_guarding() and duel.guard_wait() > 0.0, "nor held up yet")
	duel.release_guard()
	_check(duel._guard_wait < Duelist.GUARD_COOLDOWN - 0.3, "a press in vain doesn't start the wait over")
	await _frames(roundi(Duelist.GUARD_COOLDOWN * 60.0))
	duel.press_guard()
	_check(duel.is_catching(), "two seconds later it can")
	await _frames(24)
	_check((player.get_node("BasicAttackComboController") as BasicAttackComboController).request_attack(), "an attack comes straight out of a guard")
	await _frames(2)
	_check(not duel.is_guarding(), "and drops it")
	duel.release_guard()

func _abilities(body: Node) -> AbilityController:
	return body.get_node("AbilityController") as AbilityController

func _slots() -> void:
	await _open(&"fire", &"water")
	var kit := _abilities(player)
	kit.overdraws = true
	var slot := InkSlot.new("Q", 60.0)
	add_child(slot)
	kit.set_cooldown(&"q", 6.0)
	duel.flow = 0.0
	slot.refresh(kit, &"q", Color.RED)
	_check(not slot.state().flow and slot.state().text != "", "a recovering ability shows its seconds")
	duel.flow = 1.0
	slot.refresh(kit, &"q", Color.RED)
	_check(slot.state().flow and "Flow" in String(slot.state().caption), "with a stroke of Flow it says a press would cast it")
	kit.set_cooldown(&"q", 0.4)
	slot.refresh(kit, &"q", Color.RED)
	_check(not slot.state().flow, "but not when it is nearly back")
	var step := kit.get_ability(&"e")
	_check(step.max_charges == 2, "Coal Step has two uses")
	kit._charges[&"e"] = 1
	kit._cooldown_left[&"e"] = 5.0
	slot.refresh(kit, &"e", Color.RED)
	_check(slot.state().uses == 1 and slot.state().filled >= 1.0 and slot.state().next_use > 1.0, "one use left: ready, with the time to the next")
	slot.queue_free()

func _feel() -> void:
	await _open(&"fire", &"water")
	var punched: Array = [0]
	GameFeel.punch.connect(func(_way: Vector3, _shove: float, _zoom: float) -> void: punched[0] += 1)
	var stood := rival.global_position
	_hit(player, rival, 7.0, LIGHT.format(["fire"]))
	_check(punched[0] == 1, "the player's own blow punches the camera")
	_check(HitFeel.string_of(player) == 1, "and starts a string")
	_check(rival.global_position.is_equal_approx(stood) and is_equal_approx(Engine.time_scale, 1.0), "only the picture moves: no time stops, nobody shifts")
	await _frames(8)
	_hit(player, rival, 7.0, LIGHT.format(["fire"]))
	_check(HitFeel.string_of(player) == 2, "a second blow makes it two")
	_hit(rival, player, 7.0, LIGHT.format(["water"]))
	_check(punched[0] == 2, "being hit is not a punch of your own")

func _passive() -> ElementPassive:
	return ElementPassive.of(player)

func _rekindle() -> void:
	await _open(&"fire", &"water")
	var ember := _passive() as RekindlePassive
	_check(ember != null, "Fire has Rekindle")
	_hit(rival, player, 30.0)
	_check(ember.smoulder > 10.0, "a wound smoulders (%.0f)" % ember.smoulder)
	_check(_abilities(player).get_cooldown_rate() > 1.05, "and hurries his cooldowns")
	var hurt := _hp(player).current_health
	var left := ember.smoulder
	_hit(player, rival, 12.0)
	_check(_hp(player).current_health > hurt + 3.0 and ember.smoulder < left, "hitting back wins it back")
	_check(ember.spend(null) > 0.0 and is_zero_approx(ember.smoulder), "Backdraft burns the rest")

func _tides() -> void:
	await _open(&"water", &"air")
	var tide := _passive() as TidesPassive
	var kit := _abilities(player)
	_check(tide.high, "Water starts at high tide")
	var hard := _hit(player, rival, 10.0, LIGHT.format(["water"]))
	kit.ability_started.emit(kit.get_ability(&"q"))
	_check(not tide.high, "an ability turns it")
	_hp(player).set_health(100.0)
	var soft := _hit(player, rival, 10.0, LIGHT.format(["water"]))
	_check(hard > soft * 1.08, "high tide hits harder (%.1f, %.1f)" % [hard, soft])
	_check(_hp(player).current_health > 101.0, "low tide heals")

func _plates() -> void:
	await _open(&"earth", &"fire")
	var stone := _passive() as PlatesPassive
	stone.plates = 2
	var theirs := _hp(rival).current_health
	var kept := _hit(rival, player, 20.0)
	_check(stone.plates == 1 and not player.is_staggered(), "a plate takes the blow")
	await _frames(2)
	_check(_hp(rival).current_health < theirs, "and bursts at whoever threw it")
	stone.plates = 0
	var open := _hit(rival, player, 20.0)
	_check(open > kept * 1.7, "without one it lands whole (%.1f, %.1f)" % [open, kept])
	stone._grow = PlatesPassive.GROW_SECONDS - 0.05
	await _frames(20)
	_check(stone.plates == 1, "stone grows back on the ground")

func _never_land() -> void:
	await _open(&"air", &"fire")
	var breath := _passive() as NeverLandPassive
	_hit(player, rival, 5.0, LIGHT.format(["air"]))
	_check(breath.breaths == 0, "a hit from the ground gives nothing")
	await _frames(20)
	player.launch(Vector3.UP * 8.0)
	await _frames(6)
	player._air_jumps_left = 0
	player._dodge_charges = 0
	_hit(player, rival, 5.0, LIGHT.format(["air"]))
	_check(breath.breaths == 1 and player._air_jumps_left > 0 and player.get_dodge_charges() > 0, "one from the air: a Breath, the jump and the dodge")
	await _frames(260)
	_check(breath.breaths == 0, "they leave on the ground")

func _never_twice() -> void:
	await _open(&"lightning", &"earth")
	var spots := _passive() as NeverTwicePassive
	_hit(player, rival, 5.0, LIGHT.format(["lightning"]))
	_check(is_equal_approx(spots.charge, NeverTwicePassive.CHARGE), "the first strike charges")
	await _frames(30)
	var before := _hp(rival).current_health
	_hit(player, rival, 5.0, LIGHT.format(["lightning"]))
	await _frames(3)
	var same := before - _hp(rival).current_health
	_check(is_equal_approx(spots.charge, NeverTwicePassive.CHARGE), "not twice from one place")
	player.global_position += Vector3(5.0, 0.0, 0.0)
	await _frames(30)
	before = _hp(rival).current_health
	_hit(player, rival, 5.0, LIGHT.format(["lightning"]))
	await _frames(3)
	_check(before - _hp(rival).current_health > same + 3.0, "from a new one a second bolt follows")

func _unseen() -> void:
	await _open(&"shadow", &"fire")
	var status := StatusEffects.for_target(rival)
	var front := _hit(player, rival, 10.0)
	_check(status.dread_stacks == 0, "from the front, no Dread")
	rival.aim_forward = Vector3.FORWARD
	rival.face_direction(Vector3.FORWARD, 0.6)
	rival.rotation.y = 0.0
	var back := _hit(player, rival, 10.0)
	_check(back > front * 1.25 and status.dread_stacks == 1, "from behind: harder, and Dread (%.1f, %.1f)" % [front, back])

func _white_hot() -> void:
	await _open(&"steel", &"air")
	var blade := _passive() as WhiteHotPassive
	for blow in range(8):
		_hit(player, rival, 3.0, LIGHT.format(["steel"]))
		await _frames(9)
	_check(blade.is_hot() and _abilities(player).is_blade_hot(), "blows bring the blade to white heat")
	_check(blade.reach() > 1.1 and blade.guard_cost() < 0.7, "longer, and a better guard")
	var guard := Duelist.of(rival)
	guard.raise_guard()
	await _frames(20)
	_check(guard.is_guarding(), "the rival guards")
	var hot := _hit(player, rival, 10.0)
	blade.reset()
	var cold := _hit(player, rival, 10.0)
	_check(hot > cold * 2.5, "white-hot it cuts through a guard (%.1f, %.1f)" % [hot, cold])
