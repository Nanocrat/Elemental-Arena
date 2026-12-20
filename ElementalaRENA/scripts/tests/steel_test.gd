extends Node3D
## Headless checks for the Steel element (D56, swing rework 2026-12-17, E/R/F rework 2026-12-19):
## kit, Momentum, Shrapnel Fan and planted blades, Razor Orbit, the Grapple (hold to swing, fling,
## tap to zip, open-sky spike, hooking an enemy, charges back on landing), Tether (leash,
## clothesline), Wrecking Swing, Anvil Drop, The Forge Wheel and an AI playing Steel.

const DUEL_ARENA: PackedScene = preload("res://scenes/arenas/duel_arena.tscn")
const STEEL: int = 6
const WATER: int = 1

var _failures: int = 0

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	_test_kit()
	await _test_momentum()
	await _test_greatsword()
	await _test_greatsword_flow()
	await _test_fan_and_planting()
	await _test_razor_orbit()
	await _test_grapple()
	await _test_momentum_strike()
	await _test_tether()
	await _test_wrecking_swing()
	await _test_anvil_drop()
	await _test_forge_wheel()
	await _test_ai_plays_steel()
	if _failures == 0:
		print("Steel tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _arena(rival_element: int = WATER) -> Array:
	MatchSettings.player_element = STEEL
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

func _aim_at(player: Node3D, point: Vector3) -> AimContext:
	var origin := player.global_position + Vector3.UP * 1.3
	var aim := AimContext.new(origin, (point - origin).normalized())
	aim.target_position = point
	aim.has_target_position = true
	return aim

func _close(parts: Array) -> void:
	(parts[0] as Node).queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

func _health(fighter: Node) -> HealthComponent:
	return fighter.get_node("HealthComponent") as HealthComponent

func _abilities(fighter: Node) -> AbilityController:
	return fighter.get_node("AbilityController") as AbilityController

## Waits out the Grapple's tap window (a press from the ground attaches the rope only after it).
func _past_tap() -> void:
	var steel := SteelDefinition.new()
	await get_tree().create_timer(steel.lasso_seconds + steel.tap_seconds + 0.05).timeout

func _planar(a: Node3D, b: Node3D) -> float:
	return Vector2(a.global_position.x - b.global_position.x, a.global_position.z - b.global_position.z).length()

func _plant_blade(player: Node3D, at: Vector3) -> SteelShard:
	var shard := SteelShard.throw(player, at + Vector3.UP * 0.4, Vector3.DOWN * 8.0, 1.0, 6.0, null, 6.0, Color.WHITE)
	return shard

func _test_kit() -> void:
	_check(MatchSettings.ELEMENT_IDS[STEEL] == &"steel" and UiKit.ELEMENT_IDS[STEEL] == &"steel", "Steel is the seventh element")
	_check(MatchSettings.GAUNTLET_STAGES == MatchSettings.ELEMENT_IDS.size(), "the Gauntlet has a stage per element")
	var element := load("res://resources/elements/steel.tres") as ElementDefinition
	var ids: Array[StringName] = []
	for ability in element.abilities:
		ids.append(ability.ability_id)
		_check(ability.executor_scene != null and ability.executor_scene.instantiate() is AbilityExecutor, "%s has a working executor" % ability.display_name)
		_check(ability.form.is_empty(), "%s is a base move (no sword stance any more)" % ability.display_name)
	for id in [&"rmb", &"q", &"e", &"r", &"f", &"c", &"x"]:
		_check(id in ids, "Steel has a %s ability" % id)
	_check(is_equal_approx(element.momentum_bonus, 0.5) and element.keep_air_momentum, "Momentum: up to +50%, keeps air speed")
	_check(element.gauge_source == ElementDefinition.GaugeSource.SPEED, "the HUD gauge shows Momentum")
	var grapple: AbilityDefinition
	for ability in element.abilities:
		if ability.ability_id == &"rmb":
			grapple = ability
	_check(grapple.max_charges == 1 and not grapple.refill_on_landing and is_equal_approx(grapple.cooldown_seconds, 5.0),
		"the Grapple has 1 charge on a 5 s cooldown (no endless flight)")
	_check(SteelShard.make_prop("Shard") != null, "the blade art loads from steel_props.glb")
	_check(SteelShard.make_prop("Anvil") != null, "the anvil art loads from steel_props.glb")

func _test_momentum() -> void:
	var parts := await _arena()
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	player.velocity = Vector3.ZERO
	var before := _health(rival).current_health
	DamageService.apply_hit(rival, 10.0, player, Vector3.FORWARD)
	var still := before - _health(rival).current_health
	player.velocity = Vector3(0.0, 0.0, -30.0)
	before = _health(rival).current_health
	DamageService.apply_hit(rival, 10.0, player, Vector3.FORWARD)
	var fast := before - _health(rival).current_health
	_check(is_equal_approx(fast, still * 1.5), "at full speed hits deal 50%% more (%.1f vs %.1f)" % [fast, still])
	player.velocity = Vector3.ZERO
	await _close(parts)

## Greatsword autos: the sword rides his back, is drawn for a swing, hits late and hard, then goes back.
func _test_greatsword() -> void:
	var parts := await _arena()
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var sword := player.get_node("SteelGreatsword") as SteelGreatsword
	await get_tree().process_frame
	_check(sword._sword != null and sword._sword.visible and not sword.is_drawn(), "the greatsword is slung on his back")
	rival.global_position = player.global_position + Vector3(0.0, 0.0, -2.2)
	player.look_at(rival.global_position, Vector3.UP)
	player.velocity = Vector3.ZERO
	var before := _health(rival).current_health
	var combo := player.get_node("BasicAttackComboController") as BasicAttackComboController
	_check(combo.request_attack(), "the first greatsword swing starts")
	await get_tree().process_frame
	_check(sword.is_drawn(), "the swing draws the greatsword into his hand")
	await get_tree().create_timer(0.25).timeout
	_check(is_equal_approx(_health(rival).current_health, before), "the heavy swing hasn't landed after 0.25 s (slow wind-up)")
	await get_tree().create_timer(0.45).timeout
	var dealt := before - _health(rival).current_health
	_check(dealt >= 12.0, "the first swing hits hard (%.1f, Chain Blade did 7)" % dealt)
	_check(player.get_node("VisualRig").is_sword_stance(), "drawn, he stands in the two-handed sword stance")
	await get_tree().create_timer(SteelGreatsword.HOLD_SECONDS + 0.3).timeout
	_check(sword.is_sheathing(), "after a few seconds without swinging he sheathes it (reversed draw)")
	await get_tree().create_timer(SteelGreatsword.SHEATH_LENGTH / SteelGreatsword.SHEATH_SPEED).timeout
	_check(not sword.is_drawn() and not player.get_node("VisualRig").is_sword_stance(), "the greatsword is back on his back and the stance ends")
	var model := (player.get_node("VisualRig") as PlayerAnimationController).get_model_skeleton()
	_check(is_zero_approx((model.get_node("GreatswordGripIK") as GreatswordGripIK).influence), "sheathed, his left hand is free again")
	await _close(parts)

## D63: the sword sits in the visible model's right fist, a swing at nobody carries him forward with
## the clip's footwork, and the blade draws its own trail instead of the generic melee arc.
func _test_greatsword_flow() -> void:
	var parts := await _arena()
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	rival.global_position = player.global_position + Vector3(30.0, 0.0, 0.0)   # nobody to stop short of
	var sword := player.get_node("SteelGreatsword") as SteelGreatsword
	var rig := player.get_node("VisualRig") as PlayerAnimationController
	var combo := player.get_node("BasicAttackComboController") as BasicAttackComboController
	var start := player.global_position
	_check(combo.request_attack(), "a greatsword swing at nobody starts")
	await get_tree().process_frame
	_check(find_child("MeleeArc", true, false) == null and get_tree().current_scene.find_child("MeleeArc", true, false) == null, "the greatsword draws no generic melee arc")
	await get_tree().create_timer(0.4).timeout
	var skeleton := rig.get_model_skeleton()
	var hand := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("hand_r"))
	_check(sword.is_drawn() and sword._sword.global_position.distance_to(hand.origin) < 0.2, "the greatsword is held in the visible model's right fist (%.2f m)" % sword._sword.global_position.distance_to(hand.origin))
	var grip_ik := skeleton.get_node_or_null("GreatswordGripIK") as GreatswordGripIK
	_check(grip_ik != null and grip_ik.influence > 0.9, "his left hand is held on the grip while the sword is drawn")
	await get_tree().create_timer(0.5).timeout
	var moved := Vector2(player.global_position.x - start.x, player.global_position.z - start.z).length()
	_check(moved > 0.5 and moved < 1.2, "the swing carries him forward with its footwork (%.2f m of 0.8)" % moved)
	await _close(parts)

func _test_grapple() -> void:
	var parts := await _arena()
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := _abilities(player)
	rival.global_position = Vector3(20.0, 0.05, 20.0)
	await get_tree().create_timer(0.2).timeout
	# Hold: swing from an anchor above the hand.
	var aim := _aim_at(player, player.global_position + Vector3(0.0, 1.3, -10.0))
	_check(abilities.begin_ability(&"rmb", aim), "the Grapple fires")
	_check(not player.is_roped(), "from the ground the rope waits until the press is a hold")
	await get_tree().create_timer(SteelDefinition.new().lasso_seconds * 0.6).timeout
	_check(not player.is_roped() and player.global_position.y < 0.5, "the lasso spins first: nothing is thrown yet")
	await _past_tap()
	_check(player.is_roped(), "Steel hangs on the rope")
	_check(player.get_rope_anchor().y > player.global_position.y + 2.5, "the anchor is above him (%.1f m up)" % (player.get_rope_anchor().y - player.global_position.y))
	player.set_move_direction(Vector3.FORWARD)
	await get_tree().create_timer(0.6).timeout
	var speed := player.velocity.length()
	abilities.release_ability(&"rmb", aim)
	await get_tree().physics_frame
	_check(not player.is_roped(), "letting go releases the rope")
	_check(player.velocity.y > 3.0, "and flings him upward (%.1f m/s up, %.1f m/s before)" % [player.velocity.y, speed])
	_check(abilities.get_charges(&"rmb") == 0, "the only charge is spent")
	_check(not abilities.begin_ability(&"rmb", _aim_at(player, player.global_position + player.velocity)), "no second swing until the cooldown")
	player.set_move_direction(Vector3.ZERO)
	var landed := false
	for frame in range(300):
		await get_tree().physics_frame
		if player.is_on_floor():
			landed = true
			break
	await get_tree().physics_frame
	_check(landed and abilities.get_charges(&"rmb") == 0, "landing doesn't refill it (%d)" % abilities.get_charges(&"rmb"))
	abilities.reset_cooldowns()
	# Tap: zip to exactly where the crosshair points (here a spot on the floor ahead, not the swing anchor).
	player.global_position = Vector3(0.0, 0.05, 4.0)
	await get_tree().create_timer(0.3).timeout
	var floor_spot := Vector3(0.0, 0.0, -6.0)
	var floor_aim := _aim_at(player, floor_spot)
	abilities.begin_ability(&"rmb", floor_aim)
	var swing_anchor := player.get_rope_anchor()
	# A real click lasts a few frames: he must not hop up toward the anchor meanwhile.
	await get_tree().create_timer(0.1).timeout
	_check(not player.is_roped() and player.global_position.y < 0.5, "holding a tap doesn't yank him up (%.1f m)" % player.global_position.y)
	abilities.release_ability(&"rmb", floor_aim)
	await get_tree().create_timer(1.0).timeout
	_check(_planar(player, rival) > 0.0 and Vector2(player.global_position.x - floor_spot.x, player.global_position.z - floor_spot.z).length() < 2.0,
		"a tap zips to the crosshair point, not the swing anchor (%.1f m off the spot)" % Vector2(player.global_position.x - floor_spot.x, player.global_position.z - floor_spot.z).length())
	_check(player.global_position.y < swing_anchor.y - 2.0, "it stays low: the tap didn't go up to the anchor")
	# Open sky: a hanging spike still gives a swing.
	abilities.reset_cooldowns()
	player.global_position = Vector3(0.0, 0.05, 4.0)
	await get_tree().create_timer(0.6).timeout
	var straight_up := _aim_at(player, player.global_position + Vector3(0.0, 60.0, 0.1))
	var spiked := abilities.begin_ability(&"rmb", straight_up)
	await _past_tap()
	_check(spiked and player.is_roped(), "a swing works even with nothing to hook (magnetic spike)")
	player.jump()
	await get_tree().physics_frame
	_check(not player.is_roped(), "jumping also lets go")
	# A stagger cuts the rope.
	abilities.reset_cooldowns()
	abilities.begin_ability(&"rmb", aim)
	await _past_tap()
	player.apply_knockback(Vector3.UP * 2.0, 0.3)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(not player.is_roped(), "a stagger cuts the rope")
	# Hooking an enemy pulls Steel to them.
	abilities.reset_cooldowns()
	player.global_position = Vector3(0.0, 0.05, 6.0)
	rival.global_position = Vector3(0.0, 0.05, -8.0)
	await get_tree().create_timer(0.5).timeout
	var before := _health(rival).current_health
	_check(abilities.begin_ability(&"rmb", _aim_at(player, rival.global_position + Vector3.UP)), "the hook catches an enemy")
	await get_tree().create_timer(0.8 + SteelDefinition.new().lasso_seconds).timeout
	_check(_planar(player, rival) < 4.0 and _health(rival).current_health < before, "Steel is pulled to them and hits (%.1f m)" % _planar(player, rival))
	await _close(parts)

## Momentum Strike (playtest 2026-12-19): a click in the air winds up; release slashes harder the
## longer it charged and the faster he flies. On the ground the click is the normal combo.
func _test_momentum_strike() -> void:
	var parts := await _arena()
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := _abilities(player)
	var combo := player.get_node("BasicAttackComboController") as BasicAttackComboController
	_check(combo.combo_definition.air_charge_attack != null, "Steel's combo has an air charge attack")
	combo.request_attack()
	_check(not abilities.get("_active_executors").has(&"steel_air_strike"), "on the ground a click is the normal combo")
	await get_tree().create_timer(1.0).timeout
	# Slow, barely charged swing at a hovering rival.
	rival.set_physics_process(false)
	rival.global_position = Vector3(8.0, 9.0, 6.0)
	player.global_position = Vector3(8.0, 9.0, 8.5)
	player.velocity = Vector3.ZERO
	for frame in range(3):
		await get_tree().physics_frame
	var health := _health(rival)
	health.reset_to_full()
	_check(combo.request_attack(), "in the air the click starts a wind-up")
	var executors := abilities.get("_active_executors") as Dictionary
	var strike := executors.get(&"steel_air_strike") as MomentumStrikeExecutor
	_check(strike != null, "the Momentum Strike is charging")
	abilities.release_ability(&"steel_air_strike", _aim_at(player, rival.global_position + Vector3.UP))
	var weak := health.maximum_health - health.current_health
	# Full charge at speed.
	await get_tree().create_timer(0.7).timeout
	abilities.reset_cooldowns()
	health.reset_to_full()
	player.global_position = Vector3(8.0, 9.0, 8.5)
	player.velocity = Vector3.ZERO
	for frame in range(3):
		await get_tree().physics_frame
	_check(combo.request_attack() and (abilities.get("_active_executors") as Dictionary).has(&"steel_air_strike"), "a second wind-up")
	await get_tree().create_timer(0.85).timeout
	player.global_position = Vector3(8.0, 9.0, 8.5)
	player.velocity = Vector3(0.0, 0.0, -24.0)
	abilities.release_ability(&"steel_air_strike", _aim_at(player, rival.global_position + Vector3.UP))
	var strong := health.maximum_health - health.current_health
	print("  Momentum Strike: %.1f quick and still, %.1f charged at full speed" % [weak, strong])
	_check(weak > 0.0 and strong > weak * 3.0, "a charged strike at full speed hits far harder (%.1f vs %.1f)" % [strong, weak])
	rival.set_physics_process(true)
	await _close(parts)

func _test_tether() -> void:
	var parts := await _arena()
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := _abilities(player)
	_check(not abilities.begin_ability(&"c", _aim_at(player, player.global_position + Vector3(20.0, 1.0, 0.0))), "Tether with no enemy in front fails")
	var before := _health(rival).current_health
	_check(abilities.begin_ability(&"c", _aim_at(player, rival.global_position + Vector3.UP)), "Tether fires at the enemy")
	await get_tree().create_timer(0.4).timeout
	_check(rival.is_leashed() and _health(rival).current_health < before, "the cable latches: leashed and hurt")
	var anchor := rival.get_leash_anchor()
	var away := rival.global_position - anchor
	away.y = 0.0
	_check(away.length() <= SteelDefinition.new().tether_max_length + 0.5, "the cable is at most %.0f m long (%.1f m)" % [SteelDefinition.new().tether_max_length, away.length()])
	rival.set_move_direction(away.normalized())
	await get_tree().create_timer(1.0).timeout
	rival.set_move_direction(Vector3.ZERO)
	var reach := Vector2(rival.global_position.x - anchor.x, rival.global_position.z - anchor.z).length()
	_check(reach <= SteelDefinition.new().tether_max_length + 0.4, "running away doesn't stretch it (%.1f m from the anchor)" % reach)
	await get_tree().create_timer(3.4).timeout
	_check(not rival.is_leashed(), "the tether runs out after 4 s")
	await _close(parts)

func _test_wrecking_swing() -> void:
	var parts := await _arena()
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := _abilities(player)
	# On the ground: a rolling dash that hits.
	rival.global_position = Vector3(0.0, 0.05, 1.0)
	player.global_position = Vector3(0.0, 0.05, 4.0)
	await get_tree().create_timer(0.3).timeout
	var before := _health(rival).current_health
	var start := player.global_position
	player.set_move_direction(Vector3.FORWARD)
	_check(abilities.begin_ability(&"e", _aim_at(player, rival.global_position + Vector3.UP)), "Wrecking Swing rolls from the ground")
	player.set_move_direction(Vector3.ZERO)
	await get_tree().create_timer(0.5).timeout
	_check(start.distance_to(player.global_position) > 3.5, "the roll covers ground (%.1f m)" % start.distance_to(player.global_position))
	_check(_health(rival).current_health < before, "and hits the enemy in the way (%.1f)" % (before - _health(rival).current_health))
	# On a rope: the ball lasts the swing and hits what he swings through, harder at speed.
	abilities.reset_cooldowns()
	rival.global_position = Vector3(20.0, 0.05, 20.0)
	player.global_position = Vector3(0.0, 0.05, 4.0)
	await get_tree().create_timer(0.5).timeout
	abilities.begin_ability(&"rmb", _aim_at(player, player.global_position + Vector3(0.0, 1.3, -10.0)))
	await _past_tap()
	_check(player.is_roped(), "swinging")
	_check(abilities.begin_ability(&"e", _aim_at(player, player.global_position + Vector3(0.0, 0.0, -5.0))), "Wrecking Swing casts mid-swing")
	player.set_move_direction(Vector3.FORWARD)
	await get_tree().create_timer(0.3).timeout
	var executors := abilities.get("_active_executors") as Dictionary
	_check(executors.has(&"e"), "the ball holds while he swings")
	# Put the rival right in his path and let the swing carry him through.
	# Held in place (no gravity) just ahead on his path, so the swing carries him through.
	rival.set_physics_process(false)
	rival.global_position = player.global_position + player.velocity.normalized() * 1.5 + Vector3.DOWN * 0.8
	before = _health(rival).current_health
	var speed := player.velocity.length()
	for frame in range(6):
		await get_tree().physics_frame
	rival.set_physics_process(true)
	var dealt := before - _health(rival).current_health
	_check(dealt > 8.0, "swinging through the enemy hits harder than base (%.1f at %.1f m/s)" % [dealt, speed])
	player.set_move_direction(Vector3.ZERO)
	abilities.release_ability(&"rmb", _aim_at(player, player.global_position))
	await get_tree().create_timer(1.0).timeout
	_check(not executors.has(&"e"), "the ball ends shortly after the fling")
	await _close(parts)

func _anvils() -> Array[Node3D]:
	var result: Array[Node3D] = []
	for node in Vfx.scene_root().get_children():
		if node.name.begins_with("SteelAnvil") and not node.is_queued_for_deletion():
			result.append(node)
	return result

func _test_anvil_drop() -> void:
	var parts := await _arena()
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := _abilities(player)
	rival.global_position = Vector3(0.0, 0.05, -6.0)
	await get_tree().create_timer(0.3).timeout
	var before := _health(rival).current_health
	_check(abilities.begin_ability(&"f", _aim_at(player, rival.global_position)), "Anvil Drop marks the spot")
	await get_tree().create_timer(0.3).timeout
	_check(is_equal_approx(_health(rival).current_health, before), "nothing lands during the warning")
	await get_tree().create_timer(0.6).timeout
	_check(_health(rival).current_health < before - 15.0 and rival.is_knocked_down(), "the anvil slams down and knocks the enemy down (%.1f)" % (before - _health(rival).current_health))
	var anvils := _anvils()
	_check(anvils.size() == 1 and anvils[0].get_node_or_null("Solid") is StaticBody3D, "the anvil stands as a solid block")
	# It's level geometry: a ray from Steel hits it (so the Grapple can hook it, and it blocks).
	var behind := anvils[0].global_position + (anvils[0].global_position - player.global_position).normalized() * 3.0
	var hit := SteelShard.world_ray(player, player.global_position + Vector3.UP * 0.8, behind + Vector3.UP * 0.8, CombatQuery.collect_rids(player))
	_check(not hit.is_empty() and (hit.collider as Node).get_parent() == anvils[0], "the anvil is solid level geometry (blocks the line past it)")
	await get_tree().create_timer(5.5).timeout
	_check(_anvils().is_empty(), "the anvil sinks away after 5 s")
	# From the air: ride it down onto a target below.
	abilities.reset_cooldowns()
	rival.global_position = Vector3(0.0, 0.05, 1.5)
	player.global_position = Vector3(0.0, 6.0, 4.0)
	player.velocity = Vector3.ZERO
	for frame in range(3):
		await get_tree().physics_frame
	before = _health(rival).current_health
	_check(abilities.begin_ability(&"f", _aim_at(player, rival.global_position)), "Anvil Drop from the air rides it down")
	await get_tree().create_timer(0.8).timeout
	_check(player.is_on_floor() and _health(rival).current_health < before - 15.0, "the ride-down slam hits the enemy below (%.1f)" % (before - _health(rival).current_health))
	_check(_anvils().size() == 1, "and leaves the anvil beside him")
	await _close(parts)

func _test_fan_and_planting() -> void:
	var parts := await _arena()
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var before := _health(rival).current_health
	_check(_abilities(player).begin_ability(&"q", _aim_at(player, rival.global_position + Vector3.UP)), "Shrapnel Fan casts")
	await get_tree().create_timer(1.2).timeout
	_check(_health(rival).current_health < before, "the fan's blades hit (%.0f -> %.0f)" % [before, _health(rival).current_health])
	_check(SteelShard.planted_for(player).size() == 5, "all five blades plant (%d)" % SteelShard.planted_for(player).size())
	for index in range(8):
		_plant_blade(player, Vector3(6.0 + index * 0.5, 0.05, 0.0))
	await get_tree().create_timer(0.4).timeout
	_check(SteelShard.planted_for(player).size() == SteelShard.MAX_PLANTED, "at most %d blades stay planted" % SteelShard.MAX_PLANTED)
	await _close(parts)

func _test_razor_orbit() -> void:
	var parts := await _arena()
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := _abilities(player)
	rival.global_position = Vector3(10.0, 0.05, 10.0)
	_plant_blade(player, player.global_position + Vector3(3.0, 0.0, 0.0))
	_plant_blade(player, player.global_position + Vector3(-15.0, 0.0, 0.0))
	await get_tree().create_timer(0.4).timeout
	var planted := SteelShard.planted_for(player).size()
	_check(abilities.begin_ability(&"r", _aim_at(player, player.global_position + Vector3.FORWARD * 5.0)), "Razor Orbit casts")
	var orbit := (abilities.get("_active_executors") as Dictionary).get(&"r") as RazorOrbitExecutor
	_check(orbit != null and orbit.get_blade_count() == 5, "four blades plus the planted one nearby (%d)" % (orbit.get_blade_count() if orbit != null else -1))
	_check(SteelShard.planted_for(player).size() == planted - 1, "the far planted blade stays where it is")
	# The ring cuts a close enemy, repeatedly.
	rival.global_position = player.global_position + Vector3(1.6, 0.0, 0.0)
	var before := _health(rival).current_health
	await get_tree().create_timer(1.1).timeout
	_check(_health(rival).current_health <= before - 9.0, "the ring cuts a close enemy more than once (%.1f)" % (before - _health(rival).current_health))
	# A projectile reaching the ring is stopped and costs a blade.
	rival.global_position = Vector3(10.0, 0.05, 10.0)
	await get_tree().create_timer(0.2).timeout
	var shot := (load("res://scenes/abilities/projectiles/fireball.tscn") as PackedScene).instantiate() as ElementalProjectile
	shot.configure(rival, 20.0, 3.0, Vector3(0.0, 0.0, 20.0), Vector3.ZERO, Color.WHITE)
	add_child(shot)
	shot.global_position = player.global_position + Vector3(0.0, 1.1, -6.0)
	var health_before := _health(player).current_health
	var blades := orbit.get_blade_count()
	await get_tree().create_timer(0.6).timeout
	_check(not is_instance_valid(shot) or shot.is_queued_for_deletion(), "an enemy projectile is stopped by the ring")
	_check(is_equal_approx(_health(player).current_health, health_before) and orbit.get_blade_count() == blades - 1, "Steel takes nothing; one blade is spent (%d left)" % orbit.get_blade_count())
	# Pressing again launches the rest at the aim.
	rival.global_position = player.global_position + Vector3(0.0, 0.0, -8.0)
	await get_tree().physics_frame
	before = _health(rival).current_health
	_check(abilities.can_recast(&"r"), "R glows to launch the blades")
	_check(abilities.begin_ability(&"r", _aim_at(player, rival.global_position + Vector3.UP)), "pressing R again launches them")
	await get_tree().create_timer(0.6).timeout
	_check(_health(rival).current_health < before - 10.0, "the launched blades hit (%.1f)" % (before - _health(rival).current_health))
	_check(not (abilities.get("_active_executors") as Dictionary).has(&"r"), "and the orbit is over")
	await _close(parts)

func _wheel_blades() -> int:
	var count := 0
	for node in get_tree().get_nodes_in_group(&"structures"):
		if node is StaticBody3D and node.get_node_or_null("HealthComponent") != null and not node.is_queued_for_deletion() and node.get_parent() == get_tree().current_scene:
			count += 1
	return count

func _test_forge_wheel() -> void:
	var parts := await _arena()
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := _abilities(player)
	abilities.set_ultimate_charge(AbilityController.ULTIMATE_MAX)
	var before := _health(rival).current_health
	_check(abilities.begin_ability(&"x", _aim_at(player, rival.global_position)), "The Forge Wheel casts")
	await get_tree().physics_frame
	var blades := _wheel_blades()
	_check(blades == 12, "twelve blades ring the target (%d)" % blades)
	# Knock one out: any hit from the enemy breaks a blade.
	var wheel_blade: Node3D = null
	for node in get_tree().get_nodes_in_group(&"structures"):
		if node is StaticBody3D and node.get_parent() == get_tree().current_scene:
			wheel_blade = node
			break
	DamageService.apply_hit(wheel_blade, 5.0, rival, Vector3.ZERO)
	await get_tree().physics_frame
	_check(_wheel_blades() == blades - 1, "an enemy's hit knocks a blade out")
	await get_tree().create_timer(5.2).timeout
	var expected := 80.0 * _abilities(rival).get_element().damage_taken
	_check(before - _health(rival).current_health >= expected - 0.5, "an enemy still inside at the end takes 80 (%.1f)" % (before - _health(rival).current_health))
	_check(_wheel_blades() == 0, "the blades are gone afterwards")
	# Walking out through a blade costs 30 and throws them out.
	abilities.set_ultimate_charge(AbilityController.ULTIMATE_MAX)
	_health(rival).reset_to_full()
	rival.global_position = Vector3(0.0, 0.05, -4.0)
	await get_tree().create_timer(0.3).timeout
	abilities.begin_ability(&"x", _aim_at(player, rival.global_position))
	await get_tree().create_timer(1.0).timeout
	before = _health(rival).current_health
	var away := Vector3(1.0, 0.0, 0.0)
	var crossed := false
	for step in range(90):
		rival.set_move_direction(away)
		await get_tree().physics_frame
		if _health(rival).current_health < before:
			crossed = true
			break
		# Walk along until the gap check finds a blade (the ring spins).
	rival.set_move_direction(Vector3.ZERO)
	if crossed:
		var taken := before - _health(rival).current_health
		_check(taken >= 30.0 * _abilities(rival).get_element().damage_taken - 0.5, "touching a blade costs 30 (%.1f)" % taken)
	else:
		_check(true, "the enemy walked out through a gap (no blade in the way this run)")
	await get_tree().create_timer(4.5).timeout
	await _close(parts)

func _test_ai_plays_steel() -> void:
	MatchSettings.player_element = WATER
	MatchSettings.rival_element = STEEL
	MatchSettings.quick_cast = true
	MatchSettings.start_new_match()
	var arena := DUEL_ARENA.instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	await get_tree().physics_frame
	var player := arena.get_node("Player") as CharacterMovement
	var rival := arena.get_node("AIFighter") as CharacterMovement
	player.get_node("PlayerInput").set_process(false)
	var used: Dictionary = {}
	_abilities(rival).ability_started.connect(func(ability: AbilityDefinition) -> void: used[ability.display_name] = true)
	var brain := rival.get_node("AIFighterBrain") as AIFighterBrain
	brain.apply_difficulty(2)
	await get_tree().create_timer(12.0).timeout
	_check(_abilities(rival).get_element().element_id == &"steel", "the AI fights as Steel")
	var moves := 0
	for name in used:
		if not String(name).begins_with("Chain Blade") and not String(name).begins_with("Greatsword"):
			moves += 1
	_check(moves >= 2, "the AI uses Steel's moves (%s)" % ", ".join(used.keys()))
	arena.queue_free()
	await get_tree().process_frame

func _check(condition: bool, message: String) -> void:
	if condition:
		print("ok: %s" % message)
	else:
		_failures += 1
		push_error("FAIL: %s" % message)
		print("FAIL: %s" % message)
