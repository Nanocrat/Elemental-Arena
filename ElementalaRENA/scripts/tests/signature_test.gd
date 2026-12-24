extends "res://scripts/tests/duel_test.gd"
## Headless checks for the signature moves (D89): what each does when cast, and what its follow-up adds.
## `-- --only=fire,water` runs some of them.

func _run() -> void:
	var only := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--only="):
			only = argument.get_slice("=", 1)
	for id in ["fire", "water", "earth", "air", "lightning", "shadow", "steel"]:
		if only.is_empty() or only.split(",").has(id):
			await call("_test_" + id)
	if _failures == 0:
		print("Signature tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

## [arena, player, rival, player's abilities, the signature move]
func _setup(element: int, gap: float, rival_element: int = 2) -> Array:
	var parts := await _arena(element, rival_element)
	var coat := ElementPassive.of(parts[2])
	if coat != null:   # Earth's stone plates would take the very hits measured here
		coat.reset()
		coat.set_process(false)
	await _place(parts[1], parts[2], gap)
	var abilities := _abilities(parts[1])
	for ability in abilities.get_abilities():
		if ability is SignatureDefinition and not ability is TechniqueDefinition:
			parts.append(abilities)
			parts.append(ability)
	_check(parts.size() == 5, "%s has a signature move" % MatchSettings.ELEMENT_IDS[element])
	var rig := (parts[1] as Node).get_node("VisualRig")
	var source := rig.get("_source_player") as AnimationPlayer
	var move := parts[4] as SignatureDefinition
	_check(source.has_animation(move.cast_animation), "%s has its clip" % move.display_name)
	_check(move.follow_animation == &"" or source.has_animation(move.follow_animation), "and its second one")
	_check(ResourceLoader.exists("res://assets/ui/icons/%s/%s.png" % [move.resource_path.get_file().get_slice("_", 0), move.resource_path.get_file().get_basename()]), "and an icon")
	return parts

func _out(abilities: AbilityController, id: StringName) -> SignatureExecutor:
	return (abilities.get("_active_executors") as Dictionary).get(id) as SignatureExecutor

func _test_fire() -> void:
	var parts := await _setup(0, 6.0)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := parts[3] as AbilityController
	var combo := player.get_node("BasicAttackComboController") as BasicAttackComboController
	_check(abilities.begin_ability(&"c", _aim(player, rival)), "Paper Sun is tossed up")
	var sun := _out(abilities, &"c") as PaperSunExecutor
	_check(not sun.can_strike(), "not to be struck before the ring has closed")
	_check(await _until(func() -> bool: return is_instance_valid(sun) and sun.can_strike(), 1.5) and is_instance_valid(sun), "and hangs within reach as it does")
	var seen: Array[int] = []
	for volley in range(3):
		var before := _health(rival).current_health
		_check(await _until(func() -> bool: return not is_instance_valid(sun) or sun.can_strike(), 2.0) and is_instance_valid(sun), "volley %d: it is there to be struck" % (volley + 1))
		if not is_instance_valid(sun):
			break
		await _until(func() -> bool: return not abilities.is_active(DuelMoveset.HEAVY) and not rival.is_knocked_down(), 2.0)
		abilities.heat = 0.0
		await _place(player, rival, 7.0)
		_check(is_instance_valid(sun) and abilities.begin_ability(DuelMoveset.HEAVY, _aim(player, rival)), "volley %d: he strikes" % (volley + 1))
		_check(await _until(func() -> bool: return not is_instance_valid(sun) or sun.volleys == volley + 1, 1.2), "volley %d: the blow sends it" % (volley + 1))
		await _until(func() -> bool: return not is_instance_valid(sun) or sun.state != PaperSunExecutor.State.FLYING, 1.5)
		seen.append(roundi(before - _health(rival).current_health))
	_check(seen.size() == 3 and seen[0] > 0 and seen[1] > seen[0] and seen[2] > seen[1], "every volley hits harder (%s)" % [seen])
	await _frames(3)
	_check(not abilities.is_active(&"c"), "the third is the last")
	await _frames(60)
	abilities.reset_cooldowns()
	abilities.heat = 0.0
	abilities.begin_ability(&"c", _aim(player, rival))
	_check(await _until(func() -> bool: return not abilities.is_active(&"c"), 5.0), "left alone it burns out")
	await _frames(30)
	abilities.reset_cooldowns()
	abilities.heat = 0.0
	await _place(player, rival, 10.0)
	abilities.begin_ability(&"c", _aim(player, rival))
	sun = _out(abilities, &"c") as PaperSunExecutor
	await _until(func() -> bool: return sun.closes_in() < 0.45, 1.5)
	var unhurt := _health(rival).current_health
	combo.hold_off(0.0)
	_check(player.get_node_or_null("PlayerInput") != null and abilities.begin_ability(DuelMoveset.HEAVY, _aim(player, rival)), "struck well before the ring closes")
	_check(await _until(func() -> bool: return not abilities.is_active(&"c"), 3.0) and is_equal_approx(_health(rival).current_health, unhurt), "it flies wide and hurts nobody")
	combo.hold_off(0.0)
	await _close(parts)

func _test_water() -> void:
	var parts := await _setup(1, 2.4)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := parts[3] as AbilityController
	_health(player).current_health = 120.0
	_check(abilities.begin_ability(&"c", _aim(player, rival)), "Moon Pool spreads")
	await _frames(120)
	var mended := _health(player).current_health - 120.0
	_check(mended > 5.0, "it mends him while he stands in it (%.1f in 2 s)" % mended)
	_check(StatusEffects.for_target(rival).is_wet() and rival.is_slowed(), "an enemy in it is Wet and slow")
	_check(_out(abilities, &"c").follow_up() == &"recast", "worth freezing")
	var before := _health(rival).current_health
	_check(abilities.begin_ability(&"c", _aim(player, rival)), "pressed again it freezes")
	_check(await _until(func() -> bool: return rival.is_frozen() or StatusEffects.for_target(rival).frozen_left > 0.0, 0.6), "the Wet enemy is frozen solid")
	_check(before - _health(rival).current_health > 10.0 and not abilities.is_active(&"c"), "and hurt, and the pool is gone (%.0f)" % (before - _health(rival).current_health))
	abilities.reset_cooldowns()
	await _until(func() -> bool: return player.is_on_floor(), 1.0)
	await _frames(40)
	abilities.begin_ability(&"c", _aim(player, rival))
	player.global_position += Vector3(8.0, 0.0, 0.0)
	await _frames(5)
	var away := _health(player).current_health
	await _frames(70)
	_check(is_equal_approx(_health(player).current_health, away), "outside it there is no mending")
	await _close(parts)

func _test_earth() -> void:
	var parts := await _setup(2, 8.0, 0)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := parts[3] as AbilityController
	var from := player.global_position
	var before := _health(rival).current_health
	_check(abilities.begin_ability(&"rmb", _aim(player, rival)), "Stone Rider tears up a slab")
	await _frames(24)
	_check(player.global_position.distance_to(from) > 3.0, "and rides it (%.1f m)" % player.global_position.distance_to(from))
	_check(await _until(func() -> bool: return _health(rival).current_health < before, 1.0), "ramming the enemy in the way")
	await _until(func() -> bool: return not abilities.is_active(&"rmb"), 2.5)
	_check(not abilities.is_active(&"rmb") and player.movement_mode == CharacterMovement.MovementMode.NORMAL, "the ride ends")
	await _until(func() -> bool: return not rival.is_staggered() and not rival.is_knocked_down() and rival.is_on_floor(), 4.0)
	await _place(player, rival, 12.0)
	abilities.reset_cooldowns()
	before = _health(rival).current_health
	abilities.begin_ability(&"rmb", _aim(player, rival))
	await _frames(16)
	_check(abilities.begin_ability(&"rmb", _aim(player, rival)), "pressed again he kicks off")
	await _frames(6)
	_check(player.velocity.y > 4.0 and not abilities.is_active(&"rmb"), "up he goes")
	_check(await _until(func() -> bool: return _health(rival).current_health < before - 8.0, 2.0), "and the slab hits without him (%.0f)" % (before - _health(rival).current_health))
	await _close(parts)

func _test_air() -> void:
	var parts := await _setup(3, 5.0)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := parts[3] as AbilityController
	var before := _health(rival).current_health
	var mine := _health(player).current_health
	_check(abilities.begin_ability(&"c", _aim(player, rival)), "Walk the Circle starts")
	await _frames(8)
	DamageService.apply_hit(player, 20.0, rival, Vector3.BACK, 5.0, 0.0, 0.4)
	_check(is_equal_approx(_health(player).current_health, mine), "nothing touches him on the way round")
	var widest := 0.0
	for frame in range(18):
		await _frames(1)
		widest = maxf(widest, absf(player.global_position.x))
	_check(widest > 1.2, "he goes round, not through (%.1f m to the side)" % widest)
	_check(await _until(func() -> bool: return _health(rival).current_health < before, 0.6), "the palm lands")
	_check(player.global_position.z < rival.global_position.z + 0.5 or rival.velocity.z > 2.0, "from behind: it throws them back the way he came")
	await _until(func() -> bool: return not abilities.is_active(&"c"), 1.0)
	abilities.reset_cooldowns()
	rival.global_position = Vector3(0.0, 0.05, -25.0)
	await _frames(3)
	_check(not abilities.begin_ability(&"c", _aim(player, rival)) and abilities.get_cooldown_remaining(&"c") <= 0.0, "too far away it doesn't start, or cost anything")
	await _close(parts)

## Walks `player` through `points` at a run.
func _walk(player: CharacterMovement, points: Array[Vector3]) -> void:
	for point in points:
		while player.global_position.distance_to(point) > 0.4:
			player.global_position = player.global_position.move_toward(point, 0.25)
			await get_tree().physics_frame

func _test_lightning() -> void:
	var parts := await _setup(4, 6.0)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := parts[3] as AbilityController
	var start := player.global_position
	var before := _health(rival).current_health
	_check(abilities.begin_ability(&"f", _aim(player, rival)), "Closed Circuit starts at his feet")
	var circuit := _out(abilities, &"f") as ClosedCircuitExecutor
	await _walk(player, [Vector3(3.0, 0.05, -3.0), Vector3(0.0, 0.05, -6.0), Vector3(-3.0, 0.05, -3.0)] as Array[Vector3])
	_check(circuit.enclosed().has(rival), "the enemy is inside the loop")
	_check(abilities.begin_ability(&"f", _aim(player, rival)), "and it closes")
	_check(rival.is_staggered(), "stunned on the spot")
	await _frames(24)
	var whole := before - _health(rival).current_health
	_check(whole > 20.0, "the whole charge lands (%.0f)" % whole)
	_check(player.global_position.distance_to(start) < 1.0 and not abilities.is_active(&"f"), "he is back where it began")
	_check((player.get_node("VisualRig") as Node3D).visible, "and visible again")
	await _until(func() -> bool: return not rival.is_staggered() and rival.is_on_floor() and not rival.is_knocked_down(), 4.0)
	await _place(player, rival, 6.0)
	abilities.reset_cooldowns()
	before = _health(rival).current_health
	abilities.begin_ability(&"f", _aim(player, rival))
	await _walk(player, [Vector3(0.6, 0.05, -3.0), Vector3(0.6, 0.05, -6.0)] as Array[Vector3])
	abilities.begin_ability(&"f", _aim(player, rival))
	await _frames(24)
	var burnt := before - _health(rival).current_health
	_check(burnt > 5.0 and burnt < whole - 5.0, "on the wire it only burns (%.0f)" % burnt)
	await _close(parts)

func _test_shadow() -> void:
	var parts := await _setup(5, 7.0)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := parts[3] as AbilityController
	var move := parts[4] as SignatureDefinition
	_check(abilities.begin_ability(&"f", _aim(player, rival)), "Shadow Stitch is thrown")
	var stitch := _out(abilities, &"f") as ShadowStitchExecutor
	_check(await _until(func() -> bool: return is_instance_valid(stitch) and stitch.is_stitched(), 1.0) and rival.is_leashed(), "it sews their shadow down")
	var pin := rival.get_leash_anchor()
	await _until(func() -> bool: return not rival.is_staggered(), 1.5)
	rival.set_move_direction(Vector3.FORWARD)
	await _frames(60)
	rival.set_move_direction(Vector3.ZERO)
	var strayed := Vector2(rival.global_position.x - pin.x, rival.global_position.z - pin.z).length()
	_check(strayed > 1.5 and strayed < move.radius + 0.6, "they can't get away from it (%.1f m)" % strayed)
	player.global_position = pin + Vector3(0.0, 0.0, 1.4)
	await _frames(2)
	var before := _health(rival).current_health
	abilities.begin_ability(&"shadow_basic_1", _aim(player, rival)) if abilities.get_ability(&"shadow_basic_1") != null else (player.get_node("BasicAttackComboController") as BasicAttackComboController).request_attack()
	_check(await _until(func() -> bool: return _health(rival).current_health < before, 0.8), "a blow on the shadow hurts its owner")
	StatusEffects.for_target(rival).add_dread(2, abilities.get_element())
	before = _health(rival).current_health
	var far := rival.global_position.distance_to(pin)
	_check(abilities.can_recast(&"f") and abilities.begin_ability(&"f", _aim(player, rival)), "pulling the thread")
	var dealt := before - _health(rival).current_health
	_check(dealt > move.follow_damage + move.damage_step * 0.8, "spends their Dread as damage (%.0f)" % dealt)
	await _frames(25)
	_check(rival.global_position.distance_to(pin) < far and not rival.is_leashed(), "drags them back (%.1f m to %.1f m) and lets go" % [far, rival.global_position.distance_to(pin)])
	await _close(parts)

func _test_steel() -> void:
	var parts := await _setup(6, 5.0)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := parts[3] as AbilityController
	var before := _health(rival).current_health
	_check(abilities.begin_ability(&"c", _aim(player, rival)), "Called Home drops its blades")
	await _until(func() -> bool: return SteelShard.planted_for(player).size() >= 5, 2.0)
	_check(SteelShard.planted_for(player).size() == 5, "five stand in the ground (%d)" % SteelShard.planted_for(player).size())
	_check(_health(rival).current_health < before, "one of them fell on the enemy")
	await _until(func() -> bool: return not rival.is_staggered(), 2.0)
	rival.global_position = Vector3(0.0, 0.05, -1.5)
	rival.velocity = Vector3.ZERO
	await _frames(3)
	before = _health(rival).current_health
	_check(_out(abilities, &"c").follow_up() == &"recast" and abilities.begin_ability(&"c", _aim(player, rival)), "the enemy stands in their way: called back")
	await _frames(60)
	_check(before - _health(rival).current_health > 8.0, "they cut through (%.0f)" % (before - _health(rival).current_health))
	_check(SteelShard.planted_for(player).is_empty() and not abilities.is_active(&"c"), "and none is left")
	await _close(parts)
