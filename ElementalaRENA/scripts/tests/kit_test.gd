extends "res://scripts/tests/duel_test.gd"
## Headless checks for the second kit (D90): every technique has its clips, effects, props, sounds and icon, does its job when
## cast, and gives the fighter back afterwards. `-- --only=fire,water` runs some elements.

const SLOTS: Array[StringName] = [&"q", &"e", &"r", &"f", &"c", &"rmb", &"x"]
## Utility moves that need no hit: what they do is checked elsewhere in this file.
const NO_DAMAGE: Array[String] = ["water_mirror_of_ice", "earth_iron_bark", "air_thermal", "lightning_flicker", "lightning_double_time"]

func _run() -> void:
	var only := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--only="):
			only = argument.get_slice("=", 1)
	for index in range(MatchSettings.ELEMENT_IDS.size()):
		var id := String(MatchSettings.ELEMENT_IDS[index])
		if only.is_empty() or only.split(",").has(id):
			await _test_kit(index, id)
	if _failures == 0:
		print("Kit tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _test_kit(index: int, id: String) -> void:
	var parts := await _arena(index, 2 if index != 2 else 1)
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := _abilities(player)
	var element := abilities.get_element()
	_check(element.stat_offense + element.stat_defense + element.stat_range + element.stat_mobility + element.stat_control == 30, "%s's five stats sum to 30" % id)
	var source := player.get_node("VisualRig").get("_source_player") as AnimationPlayer
	for ability in abilities.get_abilities():
		if ability is TechniqueDefinition:
			_check_parts(ability as TechniqueDefinition, source)
	await _test_lights(id, player, rival, abilities)
	for slot in SLOTS:
		var tech := abilities.get_ability(slot) as TechniqueDefinition
		if tech != null:
			await _cast(id, tech, player, rival, abilities)
	if id == "lightning":
		await _test_fence(player, rival, abilities)
	await _close(parts)

## Stormcage's posts bite once per crossing, not once per frame of being thrown back through them.
func _test_fence(player: CharacterMovement, rival: CharacterMovement, abilities: AbilityController) -> void:
	_reset(player, rival, abilities, 6.0)
	var aim := _aim(player, rival)
	abilities.begin_ability(&"r", aim)
	await _frames(60)
	var health := HealthComponent.find_on(rival)
	health.reset_to_full()
	var bites := [0]
	var count := func(_amount: float, _source: Node) -> void: bites[0] += 1
	health.damaged.connect(count)
	for step in range(60):   # pushing out through the posts the whole second
		rival.set_move_direction(rival.global_basis.x)
		rival.velocity.x = 9.0
		await get_tree().physics_frame
	rival.set_move_direction(Vector3.ZERO)
	health.damaged.disconnect(count)
	_check(bites[0] >= 1 and bites[0] <= 5, "Stormcage's fence bites on a crossing, not every frame (%d)" % bites[0])
	_check(health.current_health > health.maximum_health * 0.7, "and leaning on it isn't deadly")

## Every name a technique mentions leads somewhere.
func _check_parts(tech: TechniqueDefinition, source: AnimationPlayer) -> void:
	var name_of := tech.resource_path.get_file().get_basename()
	for clip: StringName in [tech.cast_animation, tech.release_animation, tech.follow_animation, tech.air_animation]:
		_check(clip == &"" or source.has_animation(clip), "%s: clip %s" % [name_of, clip])
	_check(tech.hold_max <= 0.0 or tech.release_animation != &"", "%s: letting go has a clip" % name_of)
	_check(tech.again.is_empty() or tech.follow_animation != &"", "%s: the second press has a clip" % name_of)
	if not tech.basic_attack:
		_check(ResourceLoader.exists("res://assets/ui/icons/%s/%s.png" % [name_of.get_slice("_", 0), name_of]), "%s: icon" % name_of)
		_check(tech.description.length() > 20, "%s: described" % name_of)
	var sounds: Array = [tech.cast_sound]
	for beat: Dictionary in tech.beats + tech.air_beats + tech.release_beats + tech.again:
		for key: String in ["recipe", "impact", "burst_fx", "end_fx", "aura"]:
			_check(not beat.has(key) or VfxSpawner.load_recipe(String(beat[key])) != null, "%s: effect %s" % [name_of, beat.get(key)])
		match String(beat.do):
			"fx": _check(beat.id in ["spikes", "shake"] or VfxSpawner.load_recipe(String(beat.id)) != null, "%s: effect %s" % [name_of, beat.id])
			"clip": _check(source.has_animation(beat.id), "%s: clip %s" % [name_of, beat.id])
			"sound": sounds.append(beat.id)
			"prop", "wear": _check(_makes(StringName(beat.mesh)), "%s: prop %s" % [name_of, beat.mesh])
		_check(not beat.has("prop") or _makes(StringName(beat.prop)), "%s: prop %s" % [name_of, beat.get("prop")])
		for key: String in ["sound", "hit_sound", "burst_sound", "end_sound"]:
			sounds.append(beat.get(key, ""))
	var sfx := get_tree().root.get_node_or_null(^"Sfx")
	for sound: Variant in sounds:
		_check(String(sound).is_empty() or sfx == null or sfx.call("has_sound", sound), "%s: sound %s" % [name_of, sound])

func _makes(kind: StringName) -> bool:
	var prop := TechniqueProps.make(kind, 1.0)
	var made := prop.get_child_count() > 0
	prop.free()
	return made

func _reset(player: CharacterMovement, rival: CharacterMovement, abilities: AbilityController, gap: float) -> void:
	for body: CharacterMovement in [player, rival]:
		body.shake_off()
		body.set_move_direction(Vector3.ZERO)
		_health(body).reset_to_full()
		var status := StatusEffects.for_target(body)
		await _until(func() -> bool: return status.frozen_left <= 0.0, 3.0)
		status.set("_burn_left", 0.0)
		status.static_stacks = 0
		status.dread_stacks = 0
		Duelist.of(body)._immune_left = 0.0
	abilities.reset_cooldowns()
	abilities.heat = 0.0
	await _place(player, rival, gap)
	await _until(func() -> bool: return player.is_grounded() and rival.is_grounded(), 2.0)

func _test_lights(id: String, player: CharacterMovement, rival: CharacterMovement, abilities: AbilityController) -> void:
	var combo := player.get_node("BasicAttackComboController") as BasicAttackComboController
	var definition := combo.combo_definition
	_check(definition.attacks.size() == 4, "%s strings four lights" % id)
	await _reset(player, rival, abilities, 2.2)
	var seen: Array[StringName] = []
	combo.attack_started.connect(func(_step: int, ability: AbilityDefinition) -> void: seen.append(ability.ability_id))
	var began := _health(rival).current_health
	var line: Array[float] = []
	for step in range(4):
		var before := _health(rival).current_health
		_check(await _until(func() -> bool: return combo.request_attack(), 1.6), "%s light %d starts" % [id, step + 1])
		await _until(func() -> bool: return not combo.is_attack_active(), 1.6)
		line.append(snappedf(before - _health(rival).current_health, 0.1))
	await _frames(20)
	print("  %-9s string %s = %.1f" % [id, line, began - _health(rival).current_health])
	_check(seen.size() == 4 and seen.duplicate().all(func(x: StringName) -> bool: return seen.count(x) == 1), "%s: four different blows (%s)" % [id, seen])
	_check(began - _health(rival).current_health > 14.0, "%s: the string lands" % id)
	await _reset(player, rival, abilities, 2.2)
	await _frames(60)
	_check(definition.attacks.all(func(x: AbilityDefinition) -> bool: return x.auto_hitstun_seconds > 0.0 and x.auto_knockback > 0.0), "%s: every light has a stun" % id)
	combo.request_attack()
	_check(await _until(func() -> bool: return rival.is_staggered(), 1.0), "%s: lights stun (D95)" % id)
	await _until(func() -> bool: return not combo.is_attack_active(), 1.6)
	await _frames(60)
	_check(not rival.is_staggered(), "%s: for a moment" % id)
	# The openers.
	for opener: String in ["rush", "dodge", "air"]:
		var wanted: AbilityDefinition = {"rush": definition.rush_attack, "dodge": definition.dodge_attack, "air": definition.air_attack}[opener]
		if wanted == null:
			_check(id == "steel" and opener == "air", "%s has a %s attack" % [id, opener])
			continue
		await _frames(50)
		await _reset(player, rival, abilities, 6.5 if opener == "rush" else (6.8 if opener == "dodge" else 1.6))
		seen.clear()
		var before := _health(rival).current_health
		match opener:
			"rush":
				player.set_move_direction(Vector3.FORWARD)
				player.set_sprint_active(true)
				await _until(func() -> bool: return player.is_sprint_active() and Vector2(player.velocity.x, player.velocity.z).length() > 8.2, 1.0)
			"dodge":
				player.set_move_direction(Vector3.FORWARD)
				player.dodge()
				await _frames(6)
				player.set_move_direction(Vector3.ZERO)
				await _until(func() -> bool: return player.movement_mode == CharacterMovement.MovementMode.NORMAL, 0.8)
				player.face_direction((rival.global_position - player.global_position).normalized(), 0.2)
			"air":
				player.global_position.y = 1.4
				player.velocity.y = 3.0
				await _frames(3)
		await _until(func() -> bool: return combo.request_attack(), 0.5)
		player.set_sprint_active(false)
		player.set_move_direction(Vector3.ZERO)
		await _until(func() -> bool: return not combo.is_attack_active(), 1.6)
		await _frames(12)
		_check(not seen.is_empty() and seen[0] == wanted.ability_id, "%s: %s gives %s (%s)" % [id, opener, wanted.display_name, seen])
		var dealt := before - _health(rival).current_health
		print("  %-9s %s %.1f" % [id, opener, dealt])
		_check(dealt > 2.0, "%s: the %s attack lands" % [id, opener])

func _cast(id: String, tech: TechniqueDefinition, player: CharacterMovement, rival: CharacterMovement, abilities: AbilityController) -> void:
	var name_of := tech.resource_path.get_file().get_basename()
	await _frames(40)
	var gap := clampf(tech.reach * 0.55, 2.4, 6.0)
	if tech.ability_id == &"e":
		gap = 5.0
	await _reset(player, rival, abilities, gap)
	if tech.ability_id == &"x":
		abilities.set_ultimate_charge(100.0)
	var health := _health(rival)
	var before := health.current_health
	player.set_move_direction(Vector3.FORWARD if tech.ability_id == &"e" else Vector3.ZERO)
	_check(abilities.begin_ability(tech.ability_id, _aim(player, rival)), "%s: casts" % name_of)
	var began := Engine.get_physics_frames()
	if tech.hold_max > 0.0:
		await _frames(ceili(tech.hold_max * 0.97 * Engine.physics_ticks_per_second))
		abilities.release_ability(tech.ability_id, _aim(player, rival))
	await _frames(3)
	player.set_move_direction(Vector3.ZERO)
	var pressed := false
	var stunned := false
	for frame in range(60 * 7):
		stunned = stunned or rival.is_staggered()
		if not pressed and not tech.again.is_empty() and not tech.again_needs_shot and abilities.can_recast(tech.ability_id):
			await _frames(12)
			pressed = abilities.begin_ability(tech.ability_id, _aim(player, rival))
		await get_tree().physics_frame
		if not abilities.is_active(tech.ability_id):
			break
	var seconds := (Engine.get_physics_frames() - began) / float(Engine.physics_ticks_per_second)
	await _frames(100)
	var dealt := before - health.current_health
	print("  %-24s %5.1f damage, %.1f s%s%s" % [name_of, dealt, seconds, ", pressed again" if pressed else "", ", stuns" if stunned else ""])
	_check(not abilities.is_active(tech.ability_id), "%s: ends" % name_of)
	_check(dealt > 3.0 or NO_DAMAGE.has(name_of), "%s: hurts (%.1f)" % [name_of, dealt])
	_check(tech.again.is_empty() or tech.again_needs_shot or pressed, "%s: takes its second press" % name_of)
	_check(player.get_node("VisualRig").get("visible") and not player.has_meta(&"untargetable"), "%s: the fighter is back" % name_of)
	_check(is_equal_approx(player.speed_multiplier, 1.0), "%s: walks at full speed again" % name_of)
	_check(player.global_position.y > -1.0 and player.global_position.y < 6.0, "%s: still on the map" % name_of)
