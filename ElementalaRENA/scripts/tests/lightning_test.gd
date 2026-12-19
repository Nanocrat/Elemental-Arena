extends Node3D
## Headless checks for the Lightning element: kit, Static discharge, chaining autos, Rail Shot,
## Chain Lightning, Blink, Thunderclap, Storm Step, Overcharge and the Lightning Rod ultimate.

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
	await _test_lightning_rod()
	await _test_hit_effect()
	await _test_ability_effects()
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
	# Steered into the floor with nobody near, the orb hovers instead of sinking out of sight.
	abilities.reset_cooldowns()
	rival.global_position = player.global_position + Vector3(40.0, 0.0, 40.0)
	await get_tree().physics_frame
	_check(abilities.begin_ability(&"q", _aim_at(player, rival)), "Ball Lightning again")
	await get_tree().create_timer(0.1).timeout
	var orb_executor: BallLightningExecutor = null
	for child in player.get_children():
		if child is BallLightningExecutor:
			orb_executor = child
	if orb_executor != null and is_instance_valid(orb_executor._orb):
		var orb := orb_executor._orb
		var ground := CombatQuery.ground_below(orb, orb.global_position, player, 4.0, 10.0)
		var floor_y := (ground.position as Vector3).y if not ground.is_empty() else orb.global_position.y - 1.3
		orb.global_position.y = floor_y + 0.3
		orb_executor._direction = Vector3(0.0, -0.5, -1.0).normalized()
		orb_executor._prey = null
		await get_tree().create_timer(0.4).timeout
		ground = CombatQuery.ground_below(orb, orb.global_position, player, 4.0, 10.0)
		floor_y = (ground.position as Vector3).y if not ground.is_empty() else -100.0
		_check(orb.global_position.y >= floor_y + BallLightningExecutor.MIN_HOVER - 0.05,
			"an orb steered into the floor stays above it (%.2f m over it)" % (orb.global_position.y - floor_y))
		abilities.begin_ability(&"q", _aim_at(player, rival))
	else:
		_check(false, "the orb is still flying after 0.1 s")
	await get_tree().physics_frame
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

## Lightning Rod (D44): the bolt marks the rival, the charge strikes after 3 s; hitting Lightning
## sends it back at half strength.
func _test_lightning_rod() -> void:
	var parts := await _arena()
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := player.get_node("AbilityController") as AbilityController
	var health := HealthComponent.find_on(rival)
	var ult := abilities.get_ability(&"x") as UltimateDefinition
	_check(ult != null and ult.style == UltimateDefinition.Style.LIGHTNING_ROD, "Lightning's ultimate is Lightning Rod")
	abilities.set_ultimate_charge(AbilityController.ULTIMATE_MAX)
	_check(ult.ult_hold_max > 0.0, "Lightning Rod is held to aim and charge")
	_check(abilities.begin_ability(&"x", _aim_at(player, rival)), "Lightning Rod cast")
	await get_tree().create_timer(0.3).timeout
	_check(_rod_mark(parts[0]) == null and not parts[0].get_tree().current_scene.find_children("*", "PlacementIndicator", true, false).is_empty(),
		"while held nothing fires and its aim line is shown")
	await get_tree().create_timer(ult.ult_hold_max - 0.4).timeout
	abilities.release_ability(&"x", _aim_at(player, rival))
	await get_tree().create_timer(0.5).timeout
	var mark := _rod_mark(parts[0])
	_check(mark != null and mark.get_target() == rival, "the bolt marks the rival as a lightning rod")
	var marked := health.maximum_health - health.current_health
	_check(marked < 20.0, "the mark itself barely hurts (%.0f)" % marked)
	await get_tree().create_timer(ult.ult_duration + 0.3).timeout
	var struck := health.maximum_health - health.current_health
	_check(struck >= ult.ult_damage * 0.8, "the charge strikes when it runs out (%.0f)" % struck)
	# Second cast: the rival hits Lightning and the charge jumps back to him.
	health.reset_to_full()
	var own := HealthComponent.find_on(player)
	own.reset_to_full()
	await get_tree().create_timer(0.5).timeout
	abilities.set_ultimate_charge(AbilityController.ULTIMATE_MAX)
	abilities.begin_ability(&"x", _aim_at(player, rival))
	await get_tree().create_timer(0.1).timeout
	abilities.release_ability(&"x", _aim_at(player, rival))
	await get_tree().create_timer(0.5).timeout
	DamageService.apply_damage(player, 3.0, rival)
	await get_tree().physics_frame
	mark = _rod_mark(parts[0])
	_check(mark != null and mark.get_target() == player, "a hit on Lightning sends the charge back to him")
	await get_tree().create_timer(ult.ult_duration + 0.3).timeout
	var back := own.maximum_health - own.current_health - 3.0 * (abilities.get_element().damage_taken if abilities.get_element() != null else 1.0)
	# A quick release (barely charged) and sent back: half of ult_min_charge_scale-ish.
	var expected := ult.ult_damage * 0.5 * ult.ult_min_charge_scale * abilities.get_element().damage_taken
	_check(back >= expected * 0.8 and back <= expected * 1.5, "and it strikes him at half strength, scaled by the short charge (%.0f, ~%.0f)" % [back, expected])
	_check(health.maximum_health - health.current_health < 20.0, "while the rival is spared")
	var kit := load("res://resources/elements/lightning.tres") as ElementDefinition
	_check(kit.gauge_rate <= 10.0, "Charge refills slower (%.0f/s, full in %.0f s of running)" % [kit.gauge_rate, AbilityController.GAUGE_MAX / kit.gauge_rate])
	await _close(parts)

func _rod_mark(arena: Node) -> UltimateExecutor.LightningRodMark:
	for node in arena.get_tree().current_scene.find_children("LightningRodMark*", "", true, false):
		var mark := node as UltimateExecutor.LightningRodMark
		if mark != null and mark.is_physics_processing():
			return mark
	return null

## The PhotoCraft hit: four tinted one-shot flipbook emitters, a white flash, stronger shake; no hitstop (D40).
func _test_hit_effect() -> void:
	var kit := load("res://resources/elements/lightning.tres") as ElementDefinition
	_check(kit.hit_flash > 0.0 and kit.hit_shake_scale > 1.0,
		"Lightning hits flash white and shake harder (shake x%.2f)" % kit.hit_shake_scale)
	var time_before := Engine.time_scale
	GameFeel.on_hit(Vector3.ZERO, 30.0, Color.WHITE, 1.0, kit.hit_shake_scale)
	_check(is_equal_approx(Engine.time_scale, time_before), "a landed hit never changes time (no hitstop)")
	for layer in Vfx.FLIPBOOK_LAYERS:
		var texture := load("res://assets/vfx/lightning/lightning_%s.png" % layer) as Texture2D
		_check(texture != null and texture.get_width() == 1024 and texture.get_height() == 1024, "lightning %s sheet is 1024 px" % layer)
	Vfx.element_burst(&"lightning", Vector3(0.0, 0.0, 0.0), 1.6, 0.55)
	var holder: Node = null
	for child in get_tree().root.get_children():
		if child.name.begins_with("ElementBurst"):
			holder = child
	if holder == null and get_tree().current_scene != null:
		for child in get_tree().current_scene.get_children():
			if child.name.begins_with("ElementBurst"):
				holder = child
	_check(holder != null, "a lightning hit spawns its flipbook burst")
	if holder != null:
		var emitters: Array[CPUParticles3D] = []
		for child in holder.get_children():
			if child is CPUParticles3D:
				emitters.append(child)
		_check(emitters.size() == 4, "stacked as 4 particle emitters (got %d)" % emitters.size())
		var ok := emitters.size() == 4
		for index in range(emitters.size()):
			var emitter := emitters[index]
			var material := (emitter.mesh as QuadMesh).material as StandardMaterial3D
			ok = ok and emitter.emitting and emitter.one_shot and emitter.amount == 1 \
				and material.particles_anim_h_frames == 4 and material.particles_anim_v_frames == 4 \
				and not material.particles_anim_loop and material.render_priority == index \
				and emitter.color == Vfx.ELEMENT_TINTS[&"lightning"][index] \
				and emitter.angle_min == emitters[0].angle_min
		_check(ok, "each emitter plays one 4x4 layer once, tinted, glow behind and core in front, all at one angle")
	var feel := get_tree().root.get_node(^"GameFeel")
	var was_enabled: bool = feel.enabled
	feel.enabled = true
	feel.screen_flash(0.3)
	var rect := feel.get_node_or_null(^"ScreenFlash/ColorRect") as ColorRect
	if rect == null:
		for node in feel.get_node(^"ScreenFlash").get_children():
			rect = node as ColorRect
	_check(rect != null and is_equal_approx(rect.color.a, 0.3) and rect.color.r == 1.0, "the white flash pops to its peak")
	await get_tree().create_timer(0.25, true, false, true).timeout
	_check(rect != null and rect.color.a < 0.01, "and fades out in real time")
	feel.enabled = was_enabled

## The PhotoCraft ability flipbooks: every one played during the kit tests above, plus how the
## player behaves (one-shots free themselves, loops stop, beams lie along the shot, ground decals lie flat).
func _test_ability_effects() -> void:
	# The kit tests don't land a third auto, so land a Bolt Finisher hit directly.
	var parts := await _arena()
	var finisher := load("res://resources/abilities/lightning_basic_attack_3.tres") as AbilityDefinition
	DamageService.apply_ability_hit(parts[2], 8.5, parts[1], Vector3.FORWARD, finisher, Color.WHITE)
	_check(finisher.hit_flipbook == &"finisher_slash", "Bolt Finisher hits show the slash, Sparks the snap")
	# Drawn effects layered on fighters: Burn flames and Static sparks attach to the body.
	var rival := parts[2] as Node3D
	var status := StatusEffects.for_target(rival)
	status.apply_burn(parts[1], 2.0, 0.0, 1.0)
	status.add_static(parts[1], 2, load("res://resources/elements/lightning.tres") as ElementDefinition)
	await get_tree().process_frame
	_check(rival.find_child("Flipbook_flame_patch", false, false) != null and rival.find_child("Flipbook_overcharge_sparks", false, false) != null,
		"a burning, charged fighter wears the drawn flames and sparks")
	await _close(parts)
	var missing: Array[String] = []
	for name: StringName in FlipbookFx.EFFECTS:
		# Lightning's effects only; the double-jump zap is played by the animation rig, not a kit move.
		if FlipbookFx.element_of(name) != &"lightning" or name == &"jump_zap":
			continue
		if int(FlipbookFx.play_counts.get(name, 0)) == 0:
			missing.append(String(name))
	# The finisher only shows if the third auto lands; play the Static stun on demand if no test discharged.
	_check(missing.is_empty(), "every lightning ability played its drawn effect (missing: %s)" % ", ".join(missing))
	var one_shot := FlipbookFx.play(&"spark_snap", Vector3(0, 1, 0), 1.0)
	var loop := FlipbookFx.play(&"counter_guard", Vector3(0, 1, 0), 2.0)
	_check(one_shot != null and loop != null and one_shot.get_child_count() == 4, "a flipbook stacks 4 tinted layers")
	await get_tree().create_timer(0.5).timeout
	_check(not is_instance_valid(one_shot), "a one-shot frees itself after its 16 frames")
	_check(is_instance_valid(loop), "a loop keeps playing")
	loop.stop()
	await get_tree().create_timer(0.3).timeout
	_check(not is_instance_valid(loop), "and stop() ends it")
	var beam := FlipbookFx.play(&"rail_beam", Vector3(0, 1, 0), 0.6, null, Vector3(0, 0, -10))
	_check(beam != null and beam.get_child_count() == 8 and beam.global_basis.x.normalized().is_equal_approx(Vector3(0, 0, -1)),
		"a beam is two crossed planes laid along the shot")
	var ground := FlipbookFx.play(&"thunderclap_ground", Vector3.ZERO, 4.0)
	_check(ground != null and (ground.get_child(0) as Sprite3D).axis == Vector3.AXIS_Y, "ground effects lie flat")
	for node in [beam, ground]:
		if is_instance_valid(node):
			node.queue_free()

func _check(condition: bool, label: String) -> void:
	if condition:
		print("ok   ", label)
	else:
		_failures += 1
		print("FAIL ", label)
