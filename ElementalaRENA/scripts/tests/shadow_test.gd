extends Node3D
## Headless checks for the Shadow element: kit, Dread and Night-blind, Fade, melee palms,
## Dusk Blades, Umbra + Shadow Meld, Grasping Dark (and from his shadows), Dread Mark, Shadow Double (mirroring, swap and mist),
## Hungering Dark, the blinded AI and the Masquerade ultimate.

const DUEL_ARENA: PackedScene = preload("res://scenes/arenas/duel_arena.tscn")
const SHADOW: int = 5

var _failures: int = 0

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	_test_kit()
	await _test_dread_and_fade()
	await _test_palms_and_blades()
	await _test_palm_reach_and_feel()
	await _test_pool_and_grasp()
	await _test_wall_meld()
	await _test_dread_mark()
	await _test_double()
	await _test_hungering_dark()
	await _test_maw_double_expires()
	await _test_blind_ai()
	await _test_masquerade()
	await _test_masquerade_wall()
	if _failures == 0:
		print("Shadow tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _arena(rival_element: int = 0) -> Array:
	MatchSettings.player_element = SHADOW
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

func _aim_at_point(player: Node3D, point: Vector3) -> AimContext:
	var origin := player.global_position + Vector3.UP * 1.3
	var aim := AimContext.new(origin, (point - origin).normalized())
	aim.target_position = point
	aim.has_target_position = true
	return aim

func _close(parts: Array) -> void:
	(parts[0] as Node).queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

func _owned_projectiles(owner_node: Node3D) -> int:
	var count := 0
	for node in get_tree().get_nodes_in_group(ElementalProjectile.GROUP):
		if (node as ElementalProjectile).get_owner_node() == owner_node and not node.is_queued_for_deletion():
			count += 1
	return count

func _test_kit() -> void:
	_check(MatchSettings.ELEMENT_IDS[SHADOW] == &"shadow" and UiKit.ELEMENT_IDS[SHADOW] == &"shadow", "Shadow is the sixth element")
	var element := load("res://resources/elements/shadow.tres") as ElementDefinition
	var ids: Array[StringName] = []
	for ability in element.abilities:
		ids.append(ability.ability_id)
		_check(ability.executor_scene != null and ability.executor_scene.instantiate() is AbilityExecutor, "%s has a working executor" % ability.display_name)
	for id in [&"rmb", &"q", &"e", &"r", &"f", &"c", &"x"]:
		_check(id in ids, "Shadow has a %s ability" % id)
	_check(element.dread_per_hit == 1 and is_equal_approx(element.damage_taken, 1.4) and is_equal_approx(element.fade_seconds, 2.0), "Dread passive, 2 s Fade, takes 40% extra damage (D46)")
	var combo := MatchSettings.element_combo(SHADOW)
	_check(combo != null and combo.attacks.size() == 3 and combo.attacks.all(func(a: AbilityDefinition) -> bool: return a is MeleeAttackDefinition), "Shadow's palms are all melee")
	_check(combo.attacks.all(func(a: AbilityDefinition) -> bool: return (a as MeleeAttackDefinition).effect_style == MeleeAttackDefinition.EffectStyle.INK and not (a as MeleeAttackDefinition).trail_bones.is_empty()),
		"every hit draws ink trails (no generic arc)")
	# D64: one continuous Mixamo take (uppercut, rising strike, palm thrust), full body, chained.
	_check(combo.attacks.all(func(a: AbilityDefinition) -> bool: return String(a.cast_animation).begins_with("mixamo/Shadow_Combo") and a.cast_full_body),
		"the palms are one continuous full-body take")
	_check(MatchSettings.element_loadout(SHADOW) != null, "Shadow's loadout loads")

func _test_dread_and_fade() -> void:
	var parts := await _arena(1)   # Water: no Heat, so its cooldown readout only moves with time
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var rival_abilities := rival.get_node("AbilityController") as AbilityController
	rival_abilities.begin_ability(&"q", _aim_at(rival, player))
	var cooldown := rival_abilities.get_cooldown_remaining(&"q")
	for hit in range(3):
		DamageService.apply_hit(rival, 1.0, player, Vector3.FORWARD)
	var status := rival.get_node("StatusEffects") as StatusEffects
	_check(status.dread_stacks == 3 and not StatusEffects.is_blind(rival), "each hit adds Dread (%d), no blind yet" % status.dread_stacks)
	DamageService.apply_hit(rival, 1.0, player, Vector3.FORWARD)
	_check(StatusEffects.is_blind(rival) and StatusEffects.cooldowns_paused(rival), "the fourth stack Night-blinds: blind and cooldowns paused")
	_check(status.dread_stacks == 4, "the stacks stay for Dread Mark and the Eclipse")
	await get_tree().create_timer(0.5).timeout
	_check(is_equal_approx(rival_abilities.get_cooldown_remaining(&"q"), cooldown) or rival_abilities.get_cooldown_remaining(&"q") >= cooldown - 0.05,
		"their cooldowns don't tick while Night-blind")
	var indicator := rival.get_node_or_null("StatusIndicator") as FighterStatusIndicator
	var lit := 0
	if indicator != null:
		for orb in indicator.get("_static_orbs"):
			lit += 1 if (orb as Node3D).visible else 0
	_check(lit == 4, "four Dread orbs float over their head (%d)" % lit)
	await get_tree().create_timer(1.3).timeout
	_check(not StatusEffects.is_blind(rival), "Night-blind wears off")
	var abilities := player.get_node("AbilityController") as AbilityController
	var meshes := player.get_node("VisualRig").find_children("*", "GeometryInstance3D", true, false)
	var originals: Array = meshes.map(func(m: Node) -> Variant: return (m as GeometryInstance3D).material_override)
	player.dodge()
	_check(ShadowFx.is_faded(player), "a dodge makes Shadow Fade")
	_check(not meshes.is_empty() and meshes.all(func(m: Node) -> bool: return (m as GeometryInstance3D).material_override == ShadowFx.fade_material()),
		"faded, every mesh wears the one shadow material (nothing shows through his clothes)")
	_check(player.get_node_or_null(NodePath(ShadowFx.FADE_WISPS)) != null, "and trails shadow smoke")
	_check(player.get_dodge_cooldown_total() < 2.0, "Shadow's dodge is on the normal cooldown (%.2f s)" % player.get_dodge_cooldown_total())
	_check(not abilities.is_fade_ready() and abilities.get_fade_cooldown_remaining() > 7.5, "the next Fade is 8 s away")
	await get_tree().create_timer(1.6).timeout
	_check(ShadowFx.is_faded(player), "still faded after 1.6 s")
	await get_tree().create_timer(0.7).timeout
	_check(not ShadowFx.is_faded(player), "the Fade ends after 2 s")
	var restored := true
	for index in range(meshes.size()):
		restored = restored and (meshes[index] as GeometryInstance3D).material_override == originals[index]
	var dodges := [0]
	player.dodged.connect(func(_style: StringName) -> void: dodges[0] += 1)
	player.dodge()
	_check(dodges[0] == 1 and not ShadowFx.is_faded(player), "a dodge inside the 8 s is a plain dodge (no Fade)")
	_check(restored, "and his own materials come back")
	await _close(parts)

func _test_palms_and_blades() -> void:
	var parts := await _arena()
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var combo := player.get_node("BasicAttackComboController") as BasicAttackComboController
	var abilities := player.get_node("AbilityController") as AbilityController
	var health := HealthComponent.find_on(rival)
	_check(combo.combo_definition.element_id == &"shadow", "Shadow palms are equipped")
	_check(abilities.begin_ability(&"shadow_basic_1", _aim_at(player, rival)), "a palm strike starts")
	await get_tree().create_timer(0.3).timeout
	_check(is_equal_approx(health.current_health, health.maximum_health), "palms are melee: no hit from 8 m")
	rival.global_position = Vector3(0.0, 0.05, 2.2)
	await get_tree().physics_frame
	abilities.begin_ability(&"shadow_basic_2", _aim_at(player, rival))
	await get_tree().create_timer(0.3).timeout
	_check(health.current_health < health.maximum_health, "a palm strike lands up close")
	health.reset_to_full()
	rival.global_position = Vector3(0.0, 0.05, -4.0)
	await get_tree().create_timer(0.2).timeout
	_check(abilities.begin_ability(&"q", _aim_at(player, rival)), "Dusk Blades cast")
	_check(_owned_projectiles(player) == 3, "three crescents fly (%d)" % _owned_projectiles(player))
	await get_tree().create_timer(0.6).timeout
	var status := rival.get_node("StatusEffects") as StatusEffects
	_check(health.current_health < health.maximum_health and status.dread_stacks >= 1, "the middle blade hits and adds Dread")
	await _close(parts)

func _test_pool_and_grasp() -> void:
	var parts := await _arena()
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := player.get_node("AbilityController") as AbilityController
	var health := HealthComponent.find_on(rival)
	# Umbra fills by landing hits.
	_check(abilities.uses_gauge() and abilities.get_gauge_name() == "Umbra" and is_zero_approx(abilities.gauge), "Shadow has an empty Umbra gauge")
	DamageService.apply_damage(rival, 20.0, player)
	_check(abilities.gauge >= 49.0, "landing hits fills Umbra (%.0f)" % abilities.gauge)
	abilities.gauge = AbilityController.GAUGE_MAX
	health.reset_to_full()
	# Shadow Meld: full Umbra = the longest meld; immune, can't act.
	rival.global_position = Vector3(1.0, 0.05, 4.0)
	await get_tree().physics_frame
	_check(abilities.begin_ability(&"e", _aim_at(player, rival)), "Shadow Meld sinks him into the ground")
	_check(is_zero_approx(abilities.gauge), "it spends all his Umbra")
	_check(DamageService.is_untargetable(player) and not (player.get_node("VisualRig") as Node3D).visible, "melded: hidden and untargetable")
	var my_health := HealthComponent.find_on(player)
	DamageService.apply_damage(player, 30.0, rival)
	_check(is_equal_approx(my_health.current_health, my_health.maximum_health), "nothing can hurt him while melded")
	_check(not abilities.begin_ability(&"q", _aim_at(player, rival)), "and he can't attack or cast")
	var combo := player.get_node("BasicAttackComboController") as BasicAttackComboController
	_check(not combo.request_attack(), "not even basic attacks")
	await get_tree().create_timer(2.4).timeout
	_check(abilities.is_melded(), "full Umbra keeps him under for close to 3 s")
	# Surface by pressing E again: the uppercut launches the rival.
	_check(abilities.begin_ability(&"e", _aim_at(player, rival)), "pressing E again surfaces him")
	await get_tree().create_timer(0.25).timeout
	_check(not abilities.is_melded() and (player.get_node("VisualRig") as Node3D).visible and not DamageService.is_untargetable(player), "he rises, visible and hittable again")
	_check(health.current_health < health.maximum_health, "the rising uppercut hurts the rival")
	_check(rival.is_launched() or not rival.is_on_floor(), "and launches them")
	_check(not ShadowFx.anchors_of(player, get_tree()).is_empty(), "a slowing shadow pool is left where he rose")
	# Empty Umbra = the shortest meld.
	await get_tree().create_timer(1.5).timeout
	abilities.reset_cooldowns()
	abilities.gauge = 0.0
	_check(abilities.begin_ability(&"e", _aim_at(player, rival)), "Meld with no Umbra")
	await get_tree().create_timer(1.1).timeout
	_check(not abilities.is_melded(), "lasts under a second with an empty gauge")
	await _close(parts)
	# Grasping Dark on the rival, and from his shadows.
	parts = await _arena()
	player = parts[1] as CharacterMovement
	rival = parts[2] as CharacterMovement
	abilities = player.get_node("AbilityController") as AbilityController
	health = HealthComponent.find_on(rival)
	rival.global_position = Vector3(0.0, 0.05, 4.0)
	await get_tree().create_timer(0.5).timeout
	health.reset_to_full()
	_check(abilities.begin_ability(&"r", _aim_at_point(player, rival.global_position)), "Grasping Dark marks the ground")
	await get_tree().create_timer(0.3).timeout
	_check(is_equal_approx(health.current_health, health.maximum_health), "nothing happens during the warning")
	await get_tree().create_timer(0.5).timeout
	_check(health.current_health < health.maximum_health, "the tendrils hurt")
	_check(rival.is_slowed(), "and root")
	# A shadow pool far from the aim: tendrils rise there too.
	await get_tree().create_timer(1.2).timeout
	abilities.reset_cooldowns()
	var far_pool := ShadowFx.pool(Vector3(-6.0, 0.05, -4.0), 2.0, 3.0, 0.75, player, Color(0.5, 0.2, 0.9))
	rival.global_position = Vector3(-6.0, 0.05, -4.0)
	await get_tree().create_timer(0.3).timeout
	health.reset_to_full()
	_check(abilities.begin_ability(&"r", _aim_at_point(player, Vector3(6.0, 0.05, 2.0))), "Grasping Dark aimed away from the rival")
	await get_tree().create_timer(0.8).timeout
	_check(health.current_health < health.maximum_health, "still catches them: the tendrils also rise from his shadow pool")
	if is_instance_valid(far_pool):
		far_pool.queue_free()
	await _close(parts)

## Shadow Meld on a wall: walk into it, climb it as a shadow, pop onto the top; surfacing on a
## wall springs him off it.
func _test_wall_meld() -> void:
	var parts := await _arena()
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	rival.global_position = Vector3(20.0, 0.05, -20.0)
	var abilities := player.get_node("AbilityController") as AbilityController
	# A 3 m tall test wall 1.5 m in front of him (fighters face -Z).
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 3.0, 0.6)
	shape.shape = box
	wall.add_child(shape)
	(parts[0] as Node).add_child(wall)
	wall.global_position = player.global_position + Vector3(0.0, 1.5, -1.8)
	await get_tree().physics_frame
	abilities.gauge = AbilityController.GAUGE_MAX
	_check(abilities.begin_ability(&"e", _aim_at(player, rival)), "Meld before the wall")
	player.set_move_direction(Vector3.FORWARD)
	await get_tree().create_timer(0.5).timeout
	_check(player.is_clinging() and player.get_cling_normal().dot(Vector3.BACK) > 0.8, "walking into a wall while melded clings to it")
	var start_y := player.global_position.y
	await get_tree().create_timer(0.3).timeout
	_check(player.global_position.y > start_y + 0.8, "pushing toward the wall climbs it (%.2f m)" % (player.global_position.y - start_y))
	for frame in range(90):
		await get_tree().physics_frame
		if player.global_position.y > 2.9 and player.is_on_floor():
			break
	_check(not player.is_clinging() and player.global_position.y > 2.9, "where the wall ends he pops onto the top (y %.2f)" % player.global_position.y)
	player.set_move_direction(Vector3.ZERO)
	await get_tree().create_timer(0.3).timeout
	await _close(parts)
	# Surfacing while on the wall springs him off it.
	parts = await _arena()
	player = parts[1] as CharacterMovement
	abilities = player.get_node("AbilityController") as AbilityController
	wall = StaticBody3D.new()
	shape = CollisionShape3D.new()
	shape.shape = box
	wall.add_child(shape)
	(parts[0] as Node).add_child(wall)
	wall.global_position = player.global_position + Vector3(0.0, 2.5, -1.8)   # 5 m tall: no top within reach
	box.size = Vector3(4.0, 5.0, 0.6)
	await get_tree().physics_frame
	abilities.gauge = AbilityController.GAUGE_MAX
	abilities.begin_ability(&"e", AimContext.new(player.global_position, Vector3.FORWARD))
	player.set_move_direction(Vector3.FORWARD)
	await get_tree().create_timer(0.6).timeout
	_check(player.is_clinging(), "clinging to the tall wall")
	player.set_move_direction(Vector3.ZERO)
	_check(abilities.begin_ability(&"e", AimContext.new(player.global_position, Vector3.FORWARD)), "surfacing on the wall")
	# The head-first pitch tweens back upright at once, so sample it as he surfaces.
	var surfacing_pitch := (player.get_node("VisualRig") as Node3D).rotation.x
	await get_tree().physics_frame
	_check(not player.is_clinging() and player.velocity.z > 3.0 and player.velocity.y > 2.0, "springs off it, out and up")
	var rig := player.get_node("VisualRig") as Node3D
	_check(surfacing_pitch < -1.2 and rig.rotation.x < -0.5 and (-player.global_basis.z).dot(Vector3.BACK) > 0.9, "comes out of the wall sideways, head first, facing away from it")
	await get_tree().create_timer(0.5).timeout
	_check(absf(rig.rotation.x) < 0.1, "then swings upright")
	_check(ShadowFx.anchors_of(player, get_tree()).is_empty(), "no shadow pool is left on a wall")
	await _close(parts)

func _test_dread_mark() -> void:
	var parts := await _arena()
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := player.get_node("AbilityController") as AbilityController
	var health := HealthComponent.find_on(rival)
	var element := abilities.get_element()
	var status := StatusEffects.for_target(rival)
	status.add_dread(3, element)
	_check(not abilities.begin_ability(&"f", _aim_at_point(player, player.global_position + Vector3(0, 1, 20))), "Dread Mark needs an enemy in front")
	_check(abilities.get_cooldown_remaining(&"f") == 0.0, "a whiffed mark costs no cooldown")
	_check(abilities.begin_ability(&"f", _aim_at(player, rival)), "Dread Mark brands the enemy")
	var before := health.current_health
	await get_tree().create_timer(2.0).timeout
	_check(is_equal_approx(health.current_health, before), "the mark waits")
	await get_tree().create_timer(1.3).timeout
	var dealt := before - health.current_health
	_check(dealt >= 20.0, "it bursts for base + 6 per stack (%.0f)" % dealt)
	_check(status.dread_stacks <= 1, "spending the Dread (%d left)" % status.dread_stacks)
	await _close(parts)

func _test_double() -> void:
	var parts := await _arena()
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := player.get_node("AbilityController") as AbilityController
	var health := HealthComponent.find_on(rival)
	var spot := Vector3(3.0, 0.05, -3.0)
	_check(abilities.begin_ability(&"c", _aim_at_point(player, spot)), "Shadow Double summoned")
	await get_tree().create_timer(0.2).timeout
	_check(abilities.can_recast(&"c"), "while the double is out, C can be recast (its HUD slot glows)")
	var double := get_tree().current_scene.find_child("ShadowDouble", true, false) as Node3D
	if double == null:
		for child in get_tree().root.find_children("ShadowDouble", "", true, false):
			double = child as Node3D
	_check(double != null and Vector2(double.global_position.x - spot.x, double.global_position.z - spot.z).length() < 0.5, "it stands at the aimed spot")
	_check(double != null and not double.find_children("*", "MeshInstance3D", true, false).is_empty(), "it is a copy of his model")
	# It mirrors Dusk Blades from where it stands.
	var before := _owned_projectiles(player)
	abilities.begin_ability(&"q", _aim_at(player, rival))
	_check(_owned_projectiles(player) - before == 6, "Dusk Blades come from him and the double (%d)" % (_owned_projectiles(player) - before))
	await get_tree().create_timer(0.6).timeout
	health.reset_to_full()
	# Recast: he rises at the double and it bursts into mist that blinds the rival nearby.
	rival.global_position = Vector3(4.5, 0.05, -3.0)
	await get_tree().physics_frame
	_check(abilities.begin_ability(&"c", _aim_at(player, rival)), "pressing C again swaps into the double")
	await get_tree().physics_frame
	_check(Vector2(player.global_position.x - spot.x, player.global_position.z - spot.z).length() < 0.6, "Shadow rises where the double stood")
	_check(not is_instance_valid(double) or double.is_queued_for_deletion(), "the double is gone")
	_check(StatusEffects.is_blind(rival), "its mist blinds the enemy beside it")
	_check(not StatusEffects.is_blind(player), "but not Shadow himself")
	_test_mist_view(player, rival)
	await _close(parts)
	# Stepping up to an armed double sets it off.
	parts = await _arena()
	player = parts[1] as CharacterMovement
	rival = parts[2] as CharacterMovement
	abilities = player.get_node("AbilityController") as AbilityController
	abilities.begin_ability(&"c", _aim_at_point(player, Vector3(0.0, 0.05, -1.0)))
	await get_tree().create_timer(0.7).timeout
	rival.global_position = Vector3(0.0, 0.05, -1.5)
	await get_tree().create_timer(0.2).timeout
	_check(StatusEffects.is_blind(rival), "an enemy walking into the double sets it off and is blinded")
	await _close(parts)
	# An enemy swinging at the double from range sets it off too.
	parts = await _arena(1)
	player = parts[1] as CharacterMovement
	rival = parts[2] as CharacterMovement
	abilities = player.get_node("AbilityController") as AbilityController
	abilities.begin_ability(&"c", _aim_at_point(player, Vector3(0.0, 0.05, -1.5)))
	await get_tree().create_timer(0.7).timeout
	rival.global_position = Vector3(0.0, 0.05, -4.0)
	var rival_abilities := rival.get_node("AbilityController") as AbilityController
	rival_abilities.begin_ability(&"water_basic_1", _aim_at_point(rival, Vector3(0.0, 1.0, -1.5)))
	await get_tree().physics_frame
	var doubles := get_tree().root.find_children("ShadowDouble", "", true, false)
	_check(doubles.is_empty() or (doubles[0] as Node).is_queued_for_deletion(), "an enemy whip reaching the double bursts it")
	await _close(parts)

func _test_hungering_dark() -> void:
	var parts := await _arena()
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := player.get_node("AbilityController") as AbilityController
	var health := HealthComponent.find_on(rival)
	_check(abilities.begin_ability(&"rmb", _aim_at(player, rival)), "Hungering Dark opens")
	await get_tree().physics_frame
	# Two enemy shots heading into the maw.
	var maw := HungeringDarkExecutor.maw_center_of(player)
	var shots: Array[ElementalProjectile] = []
	for index in range(2):
		var shot := (load("res://scenes/abilities/projectiles/spark_bolt.tscn") as PackedScene).instantiate() as ElementalProjectile
		shot.configure(rival, 10.0, 2.0, Vector3.ZERO, Vector3.ZERO, Color.WHITE)
		get_tree().current_scene.add_child(shot)
		shot.global_position = maw + Vector3(0.2 * index, 0.0, 0.0)
		shot.velocity = Vector3.ZERO
		shots.append(shot)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(shots.all(func(s: ElementalProjectile) -> bool: return is_instance_valid(s) and not s.visible), "the maw swallows enemy projectiles and keeps them")
	health.reset_to_full()
	abilities.release_ability(&"rmb", _aim_at(player, rival))
	await get_tree().physics_frame
	var orbs := get_tree().current_scene.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n is HungeringDarkExecutor.ShadowOrb)
	_check(orbs.size() == 1, "letting go fires one shadow orb")
	await get_tree().create_timer(1.6).timeout
	_check(health.current_health < health.maximum_health, "the orb reaches the rival and bursts")
	var released := 0
	for shot in shots:
		if not is_instance_valid(shot) or (shot.visible and shot.get_owner_node() == player):
			released += 1
	_check(released == shots.size(), "the swallowed shots fly out again as Shadow's")
	await _close(parts)
	# With a Double out, it opens a maw too and fires its own orb.
	parts = await _arena()
	player = parts[1] as CharacterMovement
	rival = parts[2] as CharacterMovement
	abilities = player.get_node("AbilityController") as AbilityController
	_check(abilities.begin_ability(&"c", _aim_at_point(player, player.global_position + Vector3(3.0, 0.0, 0.0))), "Double out")
	await get_tree().create_timer(0.2).timeout
	_check(abilities.begin_ability(&"rmb", _aim_at(player, rival)), "Hungering Dark with the Double")
	await get_tree().physics_frame
	abilities.release_ability(&"rmb", _aim_at(player, rival))
	await get_tree().physics_frame
	orbs = get_tree().current_scene.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n is HungeringDarkExecutor.ShadowOrb)
	_check(orbs.size() == 2, "the Double fires its own orb (%d)" % orbs.size())
	# Meld with the Double out: it sinks too, and rises with its own uppercut.
	var double_node: Node3D = null
	for node in get_tree().get_nodes_in_group(ShadowDoubleExecutor.GROUP):
		double_node = (node as ShadowDoubleExecutor).get_double()
	var rival_health := HealthComponent.find_on(rival)
	if double_node != null:
		rival.global_position = double_node.global_position + Vector3(1.8, 0.0, 0.0)   # outside its 1.3 m trigger
	await get_tree().create_timer(0.3).timeout
	rival_health.reset_to_full()
	abilities.gauge = 0.0
	_check(abilities.begin_ability(&"e", _aim_at(player, rival)), "Meld with the Double out")
	_check(double_node != null and not double_node.visible, "the Double melds with him")
	while abilities.is_melded():
		await get_tree().physics_frame
	# Checked on the frame he surfaces: the uppercut can land the rival on the Double, which then
	# bursts into mist (a designed combo), so a later check would find it gone.
	_check(double_node != null and is_instance_valid(double_node) and double_node.visible, "and rises when he does")
	_check(rival_health.current_health < rival_health.maximum_health, "its mirrored uppercut hits the rival beside it")
	await _close(parts)

func _test_blind_ai() -> void:
	var parts := await _arena()
	var rival := parts[2] as CharacterMovement
	var brain := rival.get_node("AIFighterBrain") as AIFighterBrain
	brain.active = true
	StatusEffects.for_target(rival).apply_blind(1.0)
	brain.call("_think")
	_check((rival.get_node("AimProvider") as AIAimProvider).target == null, "a blinded AI loses its target")
	_check(rival.get_move_direction().length() > 0.1, "and wanders")
	brain.active = false
	# The player's HUD darkens while blind.
	var hud: Array[Node] = get_tree().current_scene.find_children("*", "MatchHud", true, false)
	if hud.is_empty():
		hud = (parts[0] as Node).find_children("*", "MatchHud", true, false)
	var player := parts[1] as CharacterMovement
	StatusEffects.for_target(player).apply_blind(1.0)
	await get_tree().create_timer(0.4).timeout
	var veil := (hud[0] as Node).get("_blind_veil") as TextureRect if not hud.is_empty() else null
	_check(veil != null and veil.modulate.a > 0.9, "the player's screen goes dark")
	await get_tree().create_timer(1.2).timeout
	_check(veil != null and veil.modulate.a < 0.6, "and fades back in")
	await _close(parts)

## Masquerade (D44): identical copies move with Shadow (only he casts a shadow), a hit pops a copy,
## a hit on him ends it, and otherwise an Eclipse spends the rival's Dread.
func _test_masquerade() -> void:
	var parts := await _arena()
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := player.get_node("AbilityController") as AbilityController
	var health := HealthComponent.find_on(rival)
	var ult := abilities.get_ability(&"x") as UltimateDefinition
	_check(ult != null and ult.style == UltimateDefinition.Style.MASQUERADE, "Shadow's ultimate is Masquerade")
	abilities.set_ultimate_charge(AbilityController.ULTIMATE_MAX)
	_check(abilities.begin_ability(&"x", _aim_at(player, rival)), "Masquerade cast")
	await get_tree().create_timer(ult.cast_seconds + 0.4).timeout
	var masquerade := _masquerade(parts[0])
	var copies: Array[Node3D] = []
	if masquerade != null:
		copies = masquerade.get_copies().duplicate()
	_check(copies.size() == ult.copy_count, "Shadow splits into %d copies (%d)" % [ult.copy_count, copies.size()])
	_check(player.has_meta(UltimateExecutor.MasqueradeEffect.META), "the copies are listed on Shadow for the AI to guess between")
	var copy_shadows := false
	for copy in copies:
		for node in copy.find_children("*", "GeometryInstance3D", true, false):
			if (node as GeometryInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				copy_shadows = true
	_check(not copy_shadows, "the copies cast no shadow (the tell)")
	var real_shadow := false
	for node in player.get_node("VisualRig").find_children("*", "GeometryInstance3D", true, false):
		if (node as GeometryInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			real_shadow = true
	_check(real_shadow, "the real Shadow still does")
	if not copies.is_empty():
		# The shades act on their own: they run at the rival and hit for a fifth of his damage.
		var start_distance := copies[0].global_position.distance_to(rival.global_position)
		var lost_before := health.maximum_health - health.current_health
		await get_tree().create_timer(2.0).timeout
		_check(copies[0].global_position.distance_to(rival.global_position) < minf(start_distance, 3.0), "the shades run at the rival on their own (%.1f m → %.1f m)" % [start_distance, copies[0].global_position.distance_to(rival.global_position)])
		var shade_damage := health.maximum_health - health.current_health - lost_before
		_check(shade_damage > 0.0 and shade_damage < 15.0, "and hit for little damage (%.1f in 2 s)" % shade_damage)
		_check(StatusEffects.for_target(rival).dread_stacks > 0, "their hits still build Dread")
		_check((copies[0] as MasqueradeShade).get_child_count() > 0 and copies[0].find_children("*", "AnimationPlayer", true, false).size() == 1, "each shade is animated by its own player")
		health.reset_to_full()
		# A swing that reaches a copy pops it.
		var copy := copies[0]
		rival.global_position = copy.global_position + Vector3(0.0, 0.0, 1.2)
		rival.global_basis = Basis.looking_at(Vector3(0.0, 0.0, -1.0), Vector3.UP)
		var swing := MeleeAttackDefinition.new()
		swing.attack_range = 2.0
		swing.cone_half_angle_degrees = 60.0
		swing.melee_damage = ult.copy_health * 0.6
		masquerade._on_enemy_ability(swing, rival)
		await get_tree().physics_frame
		_check(masquerade.get_copies().size() == ult.copy_count and (copy as MasqueradeShade).health < ult.copy_health,
			"a swing wears a shade down without popping it (%.0f / %.0f)" % [(copy as MasqueradeShade).health, ult.copy_health])
		_check((copy as MasqueradeShade).get_bar_fraction() < 1.0, "and its health bar drops")
		masquerade._on_enemy_ability(swing, rival)
		await get_tree().physics_frame
		_check(masquerade.get_copies().size() == ult.copy_count - 1, "a second swing pops it")
	DamageService.apply_damage(player, 3.0, rival)
	await get_tree().create_timer(0.2).timeout
	_check(_masquerade(parts[0]) == null and not player.has_meta(UltimateExecutor.MasqueradeEffect.META), "a hit on the real Shadow ends it")
	_check(health.maximum_health - health.current_health < 5.0, "with no Eclipse")
	# Again, left alone: the copies rush in and the Eclipse spends 4+ Dread.
	rival.global_position = Vector3(0.0, 0.05, -4.0)
	player.global_position = Vector3(0.0, 0.05, 4.0)
	health.reset_to_full()
	abilities.set_ultimate_charge(AbilityController.ULTIMATE_MAX)
	abilities.begin_ability(&"x", _aim_at(player, rival))
	await get_tree().create_timer(ult.cast_seconds + ult.ult_duration - 1.0).timeout
	# Dread fades after 5 s without a hit, so it's stacked shortly before the Eclipse.
	StatusEffects.for_target(rival).add_dread(4, abilities.get_element())
	health.reset_to_full()
	await get_tree().create_timer(1.6).timeout
	_check(health.maximum_health - health.current_health >= 40.0, "the Eclipse hits hard with 4+ Dread (%.0f)" % (health.maximum_health - health.current_health))
	_check(_masquerade(parts[0]) == null, "and the copies are gone")
	await _close(parts)

func _masquerade(arena: Node) -> UltimateExecutor.MasqueradeEffect:
	for node in arena.get_tree().current_scene.find_children("Masquerade*", "", true, false):
		var effect := node as UltimateExecutor.MasqueradeEffect
		if effect != null and not effect.is_queued_for_deletion():
			return effect
	return null

func _check(condition: bool, label: String) -> void:
	if condition:
		print("ok: ", label)
	else:
		_failures += 1
		push_error("FAIL: " + label)
		print("FAIL: ", label)

## D45: Shadow's autos reach further, hit with more shake/flash, and step in toward the target.
func _test_palm_reach_and_feel() -> void:
	var palm := load("res://resources/abilities/shadow_basic_attack_1.tres") as MeleeAttackDefinition
	var kick := load("res://resources/abilities/shadow_basic_attack_3.tres") as MeleeAttackDefinition
	var kit := load("res://resources/elements/shadow.tres") as ElementDefinition
	_check(palm.attack_range >= 3.2 and palm.hit_radius >= 0.8 and palm.cone_half_angle_degrees >= 50.0, "Shadow's palms reach further and wider (%.1f m, %.0f°)" % [palm.attack_range, palm.cone_half_angle_degrees])
	_check(palm.hit_feel >= 1.8 and kick.melee_damage * kick.hit_feel >= 24.0, "palms hit harder (feel x%.1f) and the kick lands with the heavy hit" % palm.hit_feel)
	_check(kit.hit_shake_scale > 1.0 and kit.hit_flash > 0.0, "Shadow's hits shake harder and flash")
	var parts := await _arena()
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var health := HealthComponent.find_on(rival)
	rival.global_position = player.global_position + Vector3(0.0, 0.0, -4.2)
	await get_tree().physics_frame
	var start := player.global_position
	var origin := player.global_position + Vector3.UP * 1.2
	var aim := AutoAim.assist(player, AimContext.new(origin, (rival.global_position + Vector3.UP - origin).normalized()), palm)
	var abilities := player.get_node("AbilityController") as AbilityController
	_check(abilities.begin_ability(palm.ability_id, aim), "a palm at a rival just out of reach")
	await get_tree().create_timer(0.5).timeout
	_check(player.global_position.distance_to(start) > 0.4, "steps in toward them (%.2f m)" % player.global_position.distance_to(start))
	_check(health.current_health < health.maximum_health, "and connects")
	_check(not (player.get_node("VisualRig") as PlayerAnimationController).is_sword_stance(), "his autos don't put him in Steel's greatsword stance")
	# D46: his string has light hitstun (just past the gap to his next blow) and the kick shoves a little.
	var elbow := load("res://resources/abilities/shadow_basic_attack_2.tres") as MeleeAttackDefinition
	var combo := load("res://resources/abilities/shadow_basic_combo.tres") as BasicAttackComboDefinition
	var gap := combo.duration_for(0) - palm.impact_delay() + elbow.impact_delay()
	_check(palm.auto_hitstun_seconds >= gap and palm.auto_hitstun_seconds <= gap + 0.15, "a palm stuns just past the gap to the next blow (%.2f s vs %.2f s)" % [palm.auto_hitstun_seconds, gap])
	await get_tree().create_timer(1.0).timeout
	DamageService.apply_ability_hit(rival, palm.melee_damage, player, Vector3.FORWARD, palm, palm.effect_color)
	await get_tree().physics_frame
	_check(rival.is_staggered(), "a palm puts the rival in hitstun")
	await get_tree().create_timer(palm.auto_hitstun_seconds + 0.2).timeout
	_check(not rival.is_staggered(), "which wears off quickly")
	var start_spot := rival.global_position
	DamageService.apply_ability_hit(rival, kick.melee_damage, player, Vector3.FORWARD, kick, kick.effect_color)
	await get_tree().create_timer(0.4).timeout
	var pushed := Vector2(rival.global_position.x - start_spot.x, rival.global_position.z - start_spot.z).length()
	_check(pushed > 0.4 and pushed < 3.0 and not rival.is_knocked_down(), "the kick shoves them back a little (%.1f m), no knockdown" % pushed)
	_check(is_equal_approx(kit.damage_taken, 1.4), "Shadow takes 40% extra damage")
	await _close(parts)

## Bug (2026-12-12): Shadow Double expiring while Hungering Dark is held made every physics frame
## fire another orb (a freed Double broke _fire before it could end). One release = one orb per maw.
func _test_maw_double_expires() -> void:
	var parts := await _arena()
	var player := parts[1] as CharacterMovement
	var rival := parts[2] as CharacterMovement
	var abilities := player.get_node("AbilityController") as AbilityController
	_check(abilities.begin_ability(&"c", _aim_at_point(player, player.global_position + Vector3(2.0, 0.0, 0.0))), "Double out before the maw")
	await get_tree().create_timer(0.3).timeout
	_check(abilities.begin_ability(&"rmb", _aim_at(player, rival)), "Hungering Dark opens with the Double out")
	await get_tree().physics_frame
	for node in get_tree().get_nodes_in_group(ShadowDoubleExecutor.GROUP):
		(node as ShadowDoubleExecutor).cancel()   # the Double ends mid-hold (freed a frame later)
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	abilities.release_ability(&"rmb", _aim_at(player, rival))
	await get_tree().create_timer(0.3).timeout
	var orbs := get_tree().current_scene.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n is HungeringDarkExecutor.ShadowOrb)
	_check(orbs.size() <= 2, "a Double vanishing mid-hold doesn't spray orbs (%d)" % orbs.size())
	_check(not (abilities.get("_active_executors") as Dictionary).has(&"rmb"), "and the maw closes (the ability ends)")
	await get_tree().create_timer(2.5).timeout
	var later := get_tree().current_scene.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n is HungeringDarkExecutor.ShadowOrb)
	_check(later.size() == 0, "and no more orbs keep coming (%d)" % later.size())
	await _close(parts)


## Shadow and his team see through his mist; opponents, and a cloud with no owner, get the solid one.
func _test_mist_view(shadow: Node3D, rival: Node3D) -> void:
	var before := ClearView.viewer
	var rival_health := HealthComponent.find_on(rival)
	var shadow_health := HealthComponent.find_on(shadow)
	var teams := [shadow_health.team_id, rival_health.team_id]
	for case: Array in [[shadow, 1, 2, &"shadow/mist_own", "Shadow"], [rival, 1, 1, &"shadow/mist_own", "a teammate"], [rival, 1, 2, &"shadow/mist", "an opponent"], [rival, 0, 0, &"shadow/mist", "a rival with no teams"]]:
		ClearView.viewer = case[0]
		shadow_health.team_id = case[1]
		rival_health.team_id = case[2]
		var cloud := ShadowFx.MistCloud.new()
		cloud.setup(2.0, 1.0, 0.0, shadow)
		add_child(cloud)
		_check(cloud._cloud.recipe_id == case[3], "%s sees %s" % [case[4], case[3]])
		cloud.free()
	shadow_health.team_id = teams[0]
	rival_health.team_id = teams[1]
	ClearView.viewer = before


## Stepping into his place among the copies never carries Shadow through a wall.
func _test_masquerade_wall() -> void:
	var parts := await _arena()
	var player := parts[1] as CharacterMovement
	player.global_rotation = Vector3.ZERO
	var start := player.global_position
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(0.4, 6.0, 12.0)
	wall.add_child(shape)
	(parts[0] as Node).add_child(wall)
	wall.global_position = start + Vector3(1.2, 1.0, 0.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var ult := load("res://resources/abilities/shadow_masquerade.tres") as UltimateDefinition
	for case: Array in [[2, "the slot behind a wall"], [1, "the open slot"]]:
		player.global_position = start
		await get_tree().physics_frame
		var effect := UltimateExecutor.MasqueradeEffect.new()
		effect.setup(player, ult, case[0])
		(parts[0] as Node).add_child(effect)
		var moved := player.global_position.x - start.x
		_check(moved < 1.0 if case[0] == 2 else moved < -2.0, "Masquerade, %s: he moves %.1f m and stays inside" % [case[1], moved])
		effect.queue_free()
		await get_tree().process_frame
	await _close(parts)
