extends Node3D
## Headless checks for the Lightning element: kit, Static discharge, chaining autos, Rail Shot,
## Chain Lightning, Blink, Thunderclap, Storm Step, Overcharge and the Thunderstorm ultimate.

const DUEL_ARENA: PackedScene = preload("res://scenes/arenas/duel_arena.tscn")
const LIGHTNING: int = 4

var _failures: int = 0

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	_test_kit()
	await _test_static()
	await _test_fire_indicators()
	await _test_autos_and_rail()
	await _test_chain_and_blink()
	await _test_clap_step_overcharge()
	await _test_thunderstorm()
	if _failures == 0:
		print("Lightning tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _arena(rival_element: int = 0) -> Array:
	MatchSettings.player_element = LIGHTNING
	MatchSettings.rival_element = rival_element
	MatchSettings.quick_cast = true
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
	player.get_node("PlayerInput").set_process(false)
	player.global_position = Vector3(0.0, 0.05, 4.0)
	rival.global_position = Vector3(0.0, 0.05, -4.0)
	await get_tree().create_timer(0.3).timeout
	return [arena, player, rival]

func _aim_at(player: Node3D, target: Node3D) -> AimContext:
	var origin := player.global_position + Vector3.UP * 1.3
	var aim := AimContext.new(origin, (target.global_position + Vector3.UP - origin).normalized())
	aim.target_position = target.global_position + Vector3.UP
	aim.has_target_position = true
	return aim

func _close(parts: Array) -> void:
	(parts[0] as Node).queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

func _test_kit() -> void:
	_check(MatchSettings.ELEMENT_IDS[LIGHTNING] == &"lightning", "Lightning is the fifth element")
	var element := load("res://resources/elements/lightning.tres") as ElementDefinition
	var ids: Array[StringName] = []
	for ability in element.abilities:
		ids.append(ability.ability_id)
	for id in [&"rmb", &"q", &"e", &"r", &"f", &"c", &"x"]:
		_check(id in ids, "Lightning has a %s ability" % id)
	_check(element.static_per_hit == 1 and element.damage_taken > 1.0, "Static passive, and Lightning is fragile")
	_check(MatchSettings.element_combo(LIGHTNING) != null and MatchSettings.element_loadout(LIGHTNING) != null, "Lightning's combo and loadout load")

func _test_static() -> void:
	var parts := await _arena()
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var health := HealthComponent.find_on(rival)
	for hit in range(4):
		DamageService.apply_hit(rival, 1.0, player, Vector3.FORWARD)
	var status := rival.get_node("StatusEffects") as StatusEffects
	_check(status.static_stacks == 4, "each hit adds a Static stack (%d)" % status.static_stacks)
	var indicator := rival.get_node_or_null("StatusIndicator") as FighterStatusIndicator
	var lit := 0
	if indicator != null:
		for orb in indicator.get("_static_orbs"):
			lit += 1 if (orb as Node3D).visible else 0
	_check(lit == 4, "four Static orbs float beside their head (%d)" % lit)
	var before := health.current_health
	DamageService.apply_hit(rival, 1.0, player, Vector3.FORWARD)
	_check(status.static_stacks == 0, "the fifth stack discharges")
	lit = 0
	for orb in indicator.get("_static_orbs"):
		lit += 1 if (orb as Node3D).visible else 0
	_check(lit == 0, "and the orbs pop")
	_check(before - health.current_health > 10.0, "the discharge deals bonus damage (%.0f)" % (before - health.current_health))
	_check(rival.is_staggered(), "and stuns")
	await _close(parts)

func _test_fire_indicators() -> void:
	MatchSettings.player_element = 0
	var parts := await _arena()
	(parts[1].get_node("PlayerInput") as PlayerInput).select_element(0)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	await get_tree().physics_frame
	DamageService.apply_hit(rival, 5.0, player, Vector3.FORWARD)
	var indicator := rival.get_node_or_null("StatusIndicator") as FighterStatusIndicator
	_check(indicator != null and (indicator.get("_fire") as Node3D).visible, "a burning fighter shows a fire orb over their head")
	await get_tree().create_timer(1.6).timeout
	_check(not (indicator.get("_fire") as Node3D).visible, "it goes out with the burn")
	# Heat aura: stages switch on as heat climbs, smoke when overheated.
	var abilities := player.get_node("AbilityController") as AbilityController
	var aura := player.get_node_or_null("HeatAura") as HeatAura
	_check(aura != null, "Fire fighters carry a heat aura")
	abilities.add_heat(30.0)
	await get_tree().create_timer(0.6).timeout
	var hands: Array = aura.get("_hands")
	_check(hands.size() == 2 and (hands[0] as CPUParticles3D).emitting and not (aura.get("_embers") as CPUParticles3D).emitting, "warm: flames on the hands only")
	abilities.add_heat(60.0)
	await get_tree().create_timer(1.0).timeout
	_check((aura.get("_embers") as CPUParticles3D).emitting and (aura.get("_light") as OmniLight3D).light_energy > 0.5, "hot: embers and a glow too")
	abilities.add_heat(50.0)
	await get_tree().create_timer(0.3).timeout
	_check(abilities.is_overheated() and (aura.get("_smoke") as CPUParticles3D).emitting and not (hands[0] as CPUParticles3D).emitting, "overheated: the flames gutter into smoke")
	MatchSettings.player_element = LIGHTNING
	await _close(parts)

func _test_autos_and_rail() -> void:
	var parts := await _arena()
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var combo := player.get_node("BasicAttackComboController") as BasicAttackComboController
	_check(combo.combo_definition.element_id == &"lightning", "Lightning autos are equipped")
	var abilities := player.get_node("AbilityController") as AbilityController
	var health := HealthComponent.find_on(rival)
	_check(abilities.begin_ability(&"lightning_basic_1", _aim_at(player, rival)), "a spark auto fires")
	await get_tree().create_timer(0.4).timeout
	_check(health.current_health < health.maximum_health, "the spark hits")
	health.reset_to_full()
	(rival.get_node("StatusEffects") as StatusEffects).static_stacks = 0
	# Rail Shot: a tap vs a full charge.
	_check(abilities.begin_ability(&"rmb", _aim_at(player, rival)), "Rail Shot starts charging")
	await get_tree().create_timer(0.05).timeout
	abilities.release_ability(&"rmb", _aim_at(player, rival))
	await get_tree().physics_frame
	var tap := health.maximum_health - health.current_health
	health.reset_to_full()
	(rival.get_node("StatusEffects") as StatusEffects).static_stacks = 0
	abilities.reset_cooldowns()
	await get_tree().create_timer(0.6).timeout
	abilities.begin_ability(&"rmb", _aim_at(player, rival))
	await get_tree().create_timer(1.0).timeout
	abilities.release_ability(&"rmb", _aim_at(player, rival))
	await get_tree().physics_frame
	var full := health.maximum_health - health.current_health
	_check(tap > 0.0 and full > tap * 1.8, "a charged Rail Shot hits much harder (%.0f vs %.0f)" % [full, tap])
	await _close(parts)

func _test_chain_and_blink() -> void:
	var parts := await _arena()
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := player.get_node("AbilityController") as AbilityController
	var health := HealthComponent.find_on(rival)
	# Ball Lightning: drifts out zapping, and pressing Q again detonates it.
	_check(abilities.begin_ability(&"q", _aim_at(player, rival)), "Ball Lightning launches")
	await get_tree().create_timer(1.0).timeout
	var zapped := health.maximum_health - health.current_health
	_check(zapped > 0.0, "the orb zaps an enemy near it (%.0f)" % zapped)
	_check(abilities.begin_ability(&"q", _aim_at(player, rival)), "pressing Q again detonates it")
	await get_tree().physics_frame
	_check(health.maximum_health - health.current_health > zapped + 12.0, "the detonation bursts for real damage")
	_check(abilities.get_cooldown_remaining(&"q") > 0.0, "and then it's on cooldown")
	# Blink has two charges.
	rival.global_position = Vector3(-3.0, 0.05, -4.0)
	await get_tree().physics_frame
	var start := player.global_position
	player.set_move_direction(Vector3.FORWARD)
	_check(abilities.get_charges(&"e") == 2, "Blink starts with two charges")
	_check(abilities.begin_ability(&"e", AimContext.new(start, Vector3.FORWARD)), "Blink")
	await get_tree().create_timer(0.3).timeout  # Blink now travels as an orb for ~0.16 s
	var moved := Vector2(player.global_position.x - start.x, player.global_position.z - start.z)
	_check(moved.length() > 6.0, "Blink teleports about 8 m where you're moving (%.1f)" % moved.length())
	player.set_move_direction(Vector3.BACK)
	_check(abilities.begin_ability(&"e", AimContext.new(player.global_position, Vector3.BACK)), "a second Blink right away")
	_check(not abilities.begin_ability(&"e", AimContext.new(player.global_position, Vector3.BACK)), "but not a third")
	player.set_move_direction(Vector3.ZERO)
	await get_tree().create_timer(0.1).timeout
	# D22: Lightning has a single dodge charge (the 2-charge Blink stays).
	player.dodge()
	await get_tree().create_timer(0.45).timeout
	var styles: Array[StringName] = []
	player.dodged.connect(func(style: StringName) -> void: styles.append(style))
	player.dodge()
	_check(styles.is_empty(), "Lightning can't dodge twice in a row any more")
	await _close(parts)

func _test_clap_step_overcharge() -> void:
	var parts := await _arena()
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := player.get_node("AbilityController") as AbilityController
	var health := HealthComponent.find_on(rival)
	var my_health := HealthComponent.find_on(player)
	rival.global_position = player.global_position + Vector3(0, 0, -2.5)
	await get_tree().physics_frame
	_check(abilities.begin_ability(&"r", _aim_at(player, rival)), "Thunderclap")
	await get_tree().create_timer(0.35).timeout
	_check(health.current_health < health.maximum_health and rival.is_staggered(), "Thunderclap hits and stuns")
	await get_tree().create_timer(1.0).timeout
	# Counter Surge: a hit during the window is cancelled and punished from behind.
	health.reset_to_full()
	my_health.reset_to_full()
	_check(abilities.begin_ability(&"f", _aim_at(player, rival)), "Counter Surge")
	await get_tree().physics_frame
	var landed := DamageService.apply_hit(player, 20.0, rival, Vector3.FORWARD, 8.0, 0.0, 0.3)
	await get_tree().physics_frame
	_check(not landed and my_health.current_health == my_health.maximum_health, "the hit during the counter is cancelled")
	_check(health.current_health < health.maximum_health and rival.is_staggered(), "the attacker gets zapped and stunned")
	var to_player := player.global_position - rival.global_position
	_check(to_player.dot(-rival.global_transform.basis.z) < 0.0, "you reappear behind them")
	await get_tree().create_timer(1.0).timeout
	# Outside the window hits land normally.
	DamageService.apply_hit(player, 10.0, rival, Vector3.FORWARD)
	_check(my_health.current_health < my_health.maximum_health, "after the window, hits land again")
	# Overcharge buffs and then wears off.
	_check(abilities.begin_ability(&"c", AimContext.new(player.global_position, Vector3.FORWARD)), "Overcharge")
	await get_tree().physics_frame
	_check(player.buff_speed_multiplier > 1.0 and abilities.cooldown_rate_bonus > 1.0 and player.has_meta(&"damage_taken_bonus"), "Overcharge speeds you up (and you take more damage)")
	await get_tree().create_timer(4.3).timeout
	_check(is_equal_approx(player.buff_speed_multiplier, 1.0) and is_equal_approx(abilities.cooldown_rate_bonus, 1.0) and not player.has_meta(&"damage_taken_bonus"), "and wears off")
	await _close(parts)

func _test_thunderstorm() -> void:
	var parts := await _arena()
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := player.get_node("AbilityController") as AbilityController
	var health := HealthComponent.find_on(rival)
	abilities.set_ultimate_charge(AbilityController.ULTIMATE_MAX)
	_check(abilities.begin_ability(&"x", _aim_at(player, rival)), "Thunderstorm")
	await get_tree().create_timer(2.5).timeout
	var standing_still := health.maximum_health - health.current_health
	_check(standing_still > 20.0, "strikes hammer a target that stands still (%.0f)" % standing_still)
	await _close(parts)

func _check(condition: bool, label: String) -> void:
	if condition:
		print("ok   ", label)
	else:
		_failures += 1
		print("FAIL ", label)
