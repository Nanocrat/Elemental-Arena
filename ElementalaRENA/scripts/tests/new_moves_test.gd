extends Node3D
## Headless checks for Sinkhole (slow, then launch), hold-to-place casting, Inferno Vortex
## (spins the model, slings fireballs, restores on release) and the tuning changes.

const DUEL_ARENA: PackedScene = preload("res://scenes/arenas/duel_arena.tscn")

var _failures: int = 0

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	await _test_sinkhole_and_placement()
	await _test_tick_feedback()
	await _test_vortex()
	await _test_tuning()
	await _test_right_click()
	await _test_ice_snipe_and_stone()
	await _test_batch_two()
	await _test_auto_homing()
	_test_pacing_rules()
	_check(int(FlipbookFx.play_counts.get(&"icicle_frost", 0)) > 0, "Ice Snipe's icicle gathers drawn frost while drawn")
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
	_check(abilities.get_ability(&"f") is SinkholeDefinition, "Earth F is Sinkhole (D22: Pillar Leap moved to E)")
	# Hold F: a marker appears instead of casting.
	input.call("_press_ability", &"f")
	_check(get_tree().current_scene.find_children("*", "PlacementIndicator", true, false).size() + find_children("*", "PlacementIndicator", true, false).size() > 0, "holding a placed ability shows the ground marker")
	_check(abilities.get_cooldown_remaining(&"f") == 0.0, "nothing is cast while aiming")
	# Aim at the rival and let go.
	input.set("_placement_target", rival.global_position)
	input.call("_finish_placement")
	_check(abilities.get_cooldown_remaining(&"f") > 0.0, "releasing casts it")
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

## Damage that ticks (Sinkhole's churn, Cyclone, the Typhoon's hold) tells the caster whether it
## touches: an impact and the hit marker (GameFeel.hit_dealt) on a hit, neither on a miss.
func _test_tick_feedback() -> void:
	var cyclone := (load("res://resources/abilities/air_cyclone.tres") as CycloneDefinition).duplicate() as CycloneDefinition
	cyclone.travel_speed = 0.0
	cyclone.tick_interval = 0.1
	var typhoon := cyclone.duplicate() as CycloneDefinition
	typhoon.hold_aloft = true
	var sinkhole := load("res://resources/abilities/earth_ground_shatter.tres") as SinkholeDefinition
	for definition: AbilityDefinition in [sinkhole, cyclone, typhoon]:
		var parts := await _arena(2 if definition is SinkholeDefinition else 3)
		var player := parts[1] as CharacterMovement
		var rival := parts[2] as CharacterMovement
		var health := HealthComponent.find_on(rival)
		var label := "Sinkhole" if definition is SinkholeDefinition else ("Typhoon" if definition == typhoon else "Cyclone")
		var marks: Array[float] = []
		var on_dealt := func(_fighter: Node3D, _at: Vector3, amount: float) -> void: marks.append(amount)
		GameFeel.hit_dealt.connect(on_dealt)
		for reached: bool in [false, true]:
			marks.clear()
			health.current_health = health.maximum_health
			var impacts_before := int(VfxSpawner.play_counts.get(&"shared/hit_light", 0))
			var effect: Node3D
			if definition is SinkholeDefinition:
				var pit := SinkholeExecutor.SinkholeEffect.new()
				pit.setup(player, sinkhole)
				effect = pit
			else:
				var storm := Cyclone.new()
				storm.configure(player, definition as CycloneDefinition, Vector3.FORWARD)
				effect = storm
			effect.position = rival.global_position + (Vector3.ZERO if reached else Vector3(9.0, 0.0, 0.0))
			add_child(effect)
			for _step in range(60):
				await get_tree().physics_frame
			var lost := health.maximum_health - health.current_health
			var impacts := int(VfxSpawner.play_counts.get(&"shared/hit_light", 0)) - impacts_before
			if reached:
				_check(lost > 0.0 and impacts > 0 and not marks.is_empty(), "%s's ticks show an impact and the hit marker (%d and %d for %.1f damage)" % [label, impacts, marks.size(), lost])
			else:
				_check(lost <= 0.0 and impacts == 0 and marks.is_empty(), "%s that catches nobody shows neither" % label)
			effect.queue_free()
			await get_tree().process_frame
		GameFeel.hit_dealt.disconnect(on_dealt)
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
	_check(abilities.get_ability(&"fire_basic_1").heat_cost > 0.0, "Fire autos build heat")
	var before := abilities.heat
	var rival := parts[2] as CharacterMovement
	var aim := AimContext.new(player.global_position + Vector3.UP * 1.25, (rival.global_position + Vector3.UP - player.global_position - Vector3.UP * 1.25).normalized())
	abilities.begin_ability(&"fire_basic_1", aim)
	_check(abilities.heat > before, "a Fire auto adds heat (%.1f -> %.1f)" % [before, abilities.heat])
	var my_health := HealthComponent.find_on(player)
	var health_before := my_health.current_health
	abilities.add_heat(200.0)
	_check(abilities.is_overheated() and player.is_staggered(), "overheating stuns you")
	_check(is_equal_approx(health_before - my_health.current_health, 25.0), "and burns you for 25 (%.1f)" % (health_before - my_health.current_health))
	await get_tree().create_timer(1.5).timeout
	_check(player.is_staggered(), "for about 2 seconds")
	await get_tree().create_timer(1.0).timeout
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
	# Water (D22 rework): E is Tidal Surf (movement), F is Frostbind; Frost Field left the kit.
	parts = await _arena(1)
	player = parts[1]
	abilities = player.get_node("AbilityController") as AbilityController
	_check(abilities.get_ability(&"e").display_name == "Tidal Surf" and abilities.get_ability(&"f").display_name == "Frostbind", "Water E is Tidal Surf, F is Frostbind")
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

## Water's E/RMB swap, Ice Snipe's full-draw freeze, Frostbind's full lock, breakable stone,
## and Static discharge slowing basic attacks.
func _test_ice_snipe_and_stone() -> void:
	var parts := await _arena(1)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	player.get_node("PlayerInput").set_process(false)
	var abilities := player.get_node("AbilityController") as AbilityController
	var snipe := abilities.get_ability(&"rmb") as ChargeShotDefinition
	_check(snipe != null and snipe.icicle, "Water RMB is Ice Snipe")
	var rival_health := HealthComponent.find_on(rival)
	var before := rival_health.current_health
	StatusEffects.for_target(rival).apply_wet(6.0)   # Water's ice freezes Wet targets
	_check(abilities.begin_ability(&"rmb", _aim_at(player, rival)), "Ice Snipe starts drawing")
	await get_tree().create_timer(snipe.charge_seconds + 0.15).timeout
	_check(float(player.get_meta(&"aim_zoom", 0.0)) > 0.0, "drawing zooms the camera in")
	abilities.release_ability(&"rmb", _aim_at(player, rival))
	_check(not player.has_meta(&"aim_zoom"), "releasing ends the zoom")
	await get_tree().create_timer(0.4).timeout
	_check(before - rival_health.current_health >= snipe.max_damage - 0.01, "a full draw hits for %d (%.1f)" % [snipe.max_damage, before - rival_health.current_health])
	_check(rival.is_frozen(), "and freezes a Wet target")
	var spot := rival.global_position
	rival.dodge()
	rival.jump()
	await get_tree().create_timer(0.2).timeout
	_check(rival.movement_mode != CharacterMovement.MovementMode.DASH and rival.global_position.distance_to(spot) < 0.5, "a frozen fighter can't dodge or jump")
	var rival_abilities := rival.get_node("AbilityController") as AbilityController
	_check(not rival_abilities.begin_ability(&"q", _aim_at(rival, player)), "or cast")
	# Stone: a fighter slammed into a wall smashes it and takes damage.
	var stone := StaticBody3D.new()
	stone.add_to_group(StoneWall.BREAKABLE_GROUP)
	add_child(stone)
	before = rival_health.current_health
	StoneWall.smash(stone, rival)
	await get_tree().process_frame
	_check(not is_instance_valid(stone) and rival_health.current_health < before, "slamming into stone breaks it and hurts")
	# Static discharge slows the victim's basic attacks.
	StatusEffects.for_target(rival).add_static(player, 5, load("res://resources/elements/lightning.tres") as ElementDefinition)
	_check(rival.has_meta(&"attack_slow_until"), "a Static discharge slows basic attacks")
	(parts[0] as Node).queue_free()
	await get_tree().process_frame

## Knockdown hit cap + wake-up roll, left-click energy, heal interrupted by damage.
func _test_batch_two() -> void:
	var parts := await _arena(2)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	player.get_node("PlayerInput").set_process(false)
	var rival_health := HealthComponent.find_on(rival)
	rival.apply_knockdown(3.0)
	for frame in range(40):
		await get_tree().physics_frame
	_check(rival.is_lying_down(), "the rival is down")
	for hit in range(rival.knockdown_hit_limit):
		DamageService.apply_hit(rival, 5.0, player, Vector3.ZERO)
	var before := rival_health.current_health
	_check(not DamageService.apply_hit(rival, 5.0, player, Vector3.ZERO) and is_equal_approx(rival_health.current_health, before), "after %d hits a downed fighter can't be hit" % rival.knockdown_hit_limit)
	rival.dodge()
	_check(not rival.is_knocked_down() and rival.get_wakeup_cooldown() > 19.0, "dodging while down rolls you up (20 s cooldown)")
	await get_tree().create_timer(rival.knockdown_immunity_seconds + 0.3).timeout  # past the post-getup immunity
	rival.apply_knockdown(3.0)
	for frame in range(40):
		await get_tree().physics_frame
	_check(rival.is_lying_down(), "knocked down again")
	rival.dodge()
	_check(rival.is_knocked_down(), "but can't roll up again while it's cooling down")
	# D22: basic attacks are free for everyone (no more Grit lock-out); Earth's gauge is Fortitude.
	var abilities := player.get_node("AbilityController") as AbilityController
	_check(abilities.uses_gauge() and abilities.get_gauge_name() == "Fortitude", "Earth's signature gauge is Fortitude")
	(parts[0] as Node).queue_free()
	await get_tree().process_frame
	# Water: Tidal Mend stops the moment you're hit.
	parts = await _arena(1)
	player = parts[1]
	rival = parts[2]
	player.get_node("PlayerInput").set_process(false)
	abilities = player.get_node("AbilityController") as AbilityController
	var my_health := HealthComponent.find_on(player)
	my_health.apply_damage(80.0)
	_check(abilities.begin_ability(&"c", AimContext.new(player.global_position, Vector3.FORWARD)), "Tidal Mend starts")
	await get_tree().create_timer(0.6).timeout
	DamageService.apply_damage(player, 1.0, rival)
	var after_hit := my_health.current_health
	await get_tree().create_timer(1.0).timeout
	_check(is_equal_approx(my_health.current_health, after_hit), "and stops when you take damage")
	(parts[0] as Node).queue_free()
	await get_tree().process_frame

## D45: autos nudge onto an enemy near the aim and projectile autos curve after them, but a
## dodge shakes both off.
func _test_auto_homing() -> void:
	var parts := await _arena(0)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	player.get_node("PlayerInput").set_process(false)
	var health := HealthComponent.find_on(rival)
	var auto := load("res://resources/abilities/fire_basic_attack_1.tres") as AbilityDefinition
	_check(auto.homing_turn_degrees > 0.0, "Fire's autos home (%.0f°/s)" % auto.homing_turn_degrees)
	for path in ["air_basic_attack_1", "lightning_basic_attack_1", "fire_basic_attack_1"]:
		_check((load("res://resources/abilities/%s.tres" % path) as AbilityDefinition).projectile_scale >= 1.05, "%s is drawn bigger" % path)
	var origin := player.global_position + Vector3.UP * 1.2
	var to_rival := (rival.global_position + Vector3.UP - origin).normalized()
	# D46: ranged assist is light (Halo/Destiny-style magnetism): narrow cone, partial bend, fades with range.
	_check(auto.homing_turn_degrees <= 45.0, "ranged autos only curve a little (%.0f°/s)" % auto.homing_turn_degrees)
	_check(is_equal_approx(AutoAim.ranged_strength(8.0), 1.0) and AutoAim.ranged_strength(AutoAim.PROJECTILE_REACH + 1.0) == 0.0, "the assist fades out with distance")
	var near_miss := AimContext.new(origin, to_rival.rotated(Vector3.UP, deg_to_rad(5.0)))
	var assisted := AutoAim.assist(player, near_miss, auto)
	var chest := rival.global_position + Vector3.UP
	var before_miss := (origin + near_miss.direction * origin.distance_to(chest)).distance_to(chest)
	var after_miss := assisted.target_position.distance_to(chest)
	_check(after_miss < before_miss * 0.75 and after_miss > 0.1, "an auto aimed 5° off is bent part of the way (%.2f m → %.2f m off), not snapped on" % [before_miss, after_miss])
	var wide := AimContext.new(origin, to_rival.rotated(Vector3.UP, deg_to_rad(15.0)))
	_check(AutoAim.assist(player, wide, auto) == wide, "one aimed 15° away gets no help")
	# A shot fired 5° off curves in and hits a rival who stands still; one 20° off misses.
	var shot := _fire_auto(player, to_rival.rotated(Vector3.UP, deg_to_rad(-5.0)), rival, auto.homing_turn_degrees)
	await get_tree().create_timer(1.0).timeout
	_check(health.current_health < health.maximum_health, "a homing auto fired 5° off still lands (%.0f)" % (health.maximum_health - health.current_health))
	# That hit set the rival burning (Fire's Heat passive); let the burn run out first so its
	# ticks aren't counted against the next shot.
	var status := rival.get_node_or_null("StatusEffects") as StatusEffects
	while status != null and status.burning:
		await get_tree().physics_frame
	health.reset_to_full()
	shot = _fire_auto(player, to_rival.rotated(Vector3.UP, deg_to_rad(-20.0)), rival, auto.homing_turn_degrees)
	await get_tree().create_timer(1.0).timeout
	_check(is_equal_approx(health.current_health, health.maximum_health), "one fired 20° off misses even with homing")
	# A near shot against a rival who dodges away from it: the lock breaks and it misses.
	health.reset_to_full()
	rival.global_position = Vector3(0.0, 0.05, -4.0)
	await get_tree().create_timer(0.3).timeout
	shot = _fire_auto(player, to_rival.rotated(Vector3.UP, deg_to_rad(-5.0)), rival, auto.homing_turn_degrees)
	await get_tree().physics_frame
	rival.aim_forward = Vector3.FORWARD
	rival.set_move_direction(Vector3.LEFT)
	rival.dodge()
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(AutoAim.is_dodging(rival), "the rival is dodging")
	_check(not is_instance_valid(shot) or shot.get_home_target() == null, "a dodge breaks the shot's lock")
	_check(AutoAim.assist(player, near_miss, auto) == near_miss, "and a dodging fighter isn't picked by aim assist")
	rival.set_move_direction(Vector3.ZERO)
	await get_tree().create_timer(1.0).timeout
	_check(is_equal_approx(health.current_health, health.maximum_health), "so the shot misses (lost %.0f)" % (health.maximum_health - health.current_health))
	(parts[0] as Node).queue_free()
	await get_tree().process_frame

func _fire_auto(player: CharacterMovement, direction: Vector3, target: CharacterMovement, turn_degrees: float) -> ElementalProjectile:
	var shot := (load("res://scenes/abilities/projectiles/fire_punch.tscn") as PackedScene).instantiate() as ElementalProjectile
	shot.configure(player, 10.0, 3.0, direction * 34.0, Vector3.ZERO, Color(1.0, 0.5, 0.2))
	get_tree().current_scene.add_child(shot)
	shot.global_position = player.global_position + Vector3.UP * 1.2 + direction * 0.8
	shot.home_on(target, turn_degrees)
	return shot

func _aim_at(player: Node3D, target: Node3D) -> AimContext:
	var origin := player.global_position + Vector3.UP * 1.2
	var aim := AimContext.new(origin, (target.global_position + Vector3.UP - origin).normalized())
	aim.target_position = target.global_position + Vector3.UP
	aim.has_target_position = true
	return aim

## Phase 3 pacing rules from the Roster Design Philosophy (D22).
func _test_pacing_rules() -> void:
	for index in range(MatchSettings.ELEMENT_IDS.size()):
		var element := load("res://resources/elements/%s.tres" % MatchSettings.ELEMENT_IDS[index]) as ElementDefinition
		var combo := MatchSettings.element_combo(index)
		var total := 0.0
		for attack in combo.attacks:
			total += _attack_damage(attack)
		# D61/D65: Steel's slow greatsword is the one exception, slightly above the rest.
		var cap := 35.0 if element.element_id == &"steel" else 28.0
		_check(total > 0.0 and total <= cap + 0.01, "%s: a full 3-hit combo deals at most %d%% of 280 HP (%.1f)" % [element.display_name, roundi(cap / 2.8), total])
		_check(combo.duration_for(2) >= 0.7, "%s: the finisher has a real recovery (%.2f s)" % [element.display_name, combo.duration_for(2)])
	var lightning := load("res://resources/elements/lightning.tres") as ElementDefinition
	_check(lightning.dodge_charges == 1, "Lightning has one dodge charge")
	var fighter := (load("res://scenes/actors/player/player.tscn") as PackedScene).instantiate()
	_check(is_equal_approx((fighter.get_node("HealthComponent") as HealthComponent).maximum_health, 280.0), "fighters have 280 HP")
	fighter.free()
	_check(is_equal_approx(AbilityController.ULTIMATE_PER_SECOND, 0.5) and is_equal_approx(AbilityController.ULTIMATE_PER_DAMAGE_DEALT, 0.2), "ultimate charge is slowed to about one per round")
	# Crucible's payoff is the crossing burn + eruption; High Tide's is the freeze + Water's Shatter.
	var crucible := load("res://resources/abilities/fire_crucible.tres") as UltimateDefinition
	_check(crucible.ult_damage + crucible.ult_minor_damage >= 60.0 and crucible.ult_damage + crucible.ult_minor_damage <= 98.0, "Crucible's burn + eruption land in the band (%.0f)" % (crucible.ult_damage + crucible.ult_minor_damage))
	var tide := load("res://resources/abilities/water_high_tide.tres") as UltimateDefinition
	_check(tide.ult_damage + DamageService.SHATTER_BONUS_DAMAGE >= 55.0, "High Tide's freeze + Shatter is a real payoff (%.0f)" % (tide.ult_damage + DamageService.SHATTER_BONUS_DAMAGE))
	for path in ["earth_fault_line", "shadow_masquerade", "lightning_rod"]:
		var ult := load("res://resources/abilities/%s.tres" % path) as UltimateDefinition
		_check(ult.ult_damage >= 70.0 and ult.ult_damage <= 98.0, "%s hits in the 25-35%% band (%.0f)" % [ult.display_name, ult.ult_damage])

## A basic attack's damage, whichever kind of attack it is.
func _attack_damage(attack: AbilityDefinition) -> float:
	for property in ["melee_damage", "projectile_damage", "eruption_damage"]:
		if property in attack and float(attack.get(property)) > 0.0:
			return float(attack.get(property))
	return 0.0

func _check(condition: bool, label: String) -> void:
	if condition:
		print("ok   ", label)
	else:
		_failures += 1
		print("FAIL ", label)
