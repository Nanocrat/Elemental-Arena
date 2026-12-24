extends Node3D
## Headless checks: every element's Q/E/R lands on a live target, Air double jump + levitation,
## the Earth rock-throw combo, and the Stone Wall blocking projectiles.

const PLAYER_SCENE: PackedScene = preload("res://scenes/actors/player/player.tscn")
const AI_SCENE: PackedScene = preload("res://scenes/actors/enemies/ai_fighter.tscn")
const ELEMENT_NAMES: Array[String] = ["Fire", "Water", "Earth", "Air"]

var _failures: int = 0

func _ready() -> void:
	RetiredKits.use()
	_run.call_deferred()

func _run() -> void:
	await _test_air_movement()
	await _test_no_air_jump_for_fire()
	for element_index in range(4):
		for ability_id in [&"q", &"e", &"r", &"f", &"c"]:
			await _test_ability(element_index, ability_id)
	await _test_earth_combo()
	await _test_wall_blocks_projectiles()
	await _test_lash_pulls_target()
	await _test_gale_reflects_projectiles()
	await _test_heat_gauge()
	await _test_ice_skating()
	await _test_ice_rail()
	await _test_air_featherweight()
	await _test_earth_stone_skin()
	await _test_fire_burn()
	for ability_id in [&"e"]:  # Pillar Leap (E). Boulder Hurl no longer knocks down: basic attacks never stun (2026-12-11, roster_test)
		await _test_knockdown(ability_id)
	_test_fire_effects()
	var water_missing: Array[String] = []
	for name: StringName in [&"splash_hit", &"surf_wake", &"geyser_bubbles", &"geyser_column", &"frost_crust", &"ice_burst", &"wet_drips"]:
		if int(FlipbookFx.play_counts.get(name, 0)) == 0:
			water_missing.append(String(name))
	_check(water_missing.is_empty(), "every water ability played its drawn effect (missing: %s)" % ", ".join(water_missing))
	if _failures == 0:
		print("Elemental ability tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _make_world() -> Node3D:
	var world := Node3D.new()
	add_child(world)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(160.0, 1.0, 160.0)
	shape.shape = box
	shape.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(shape)
	world.add_child(floor_body)
	return world

func _spawn_player(world: Node3D, element_index: int) -> CharacterMovement:
	var player := PLAYER_SCENE.instantiate() as CharacterMovement
	player.position = Vector3(0.0, 0.05, 0.0)
	world.add_child(player)
	(player.get_node("PlayerInput") as PlayerInput)._select_element(element_index)
	return player

func _spawn_target(world: Node3D, distance: float) -> CharacterMovement:
	var target := AI_SCENE.instantiate() as CharacterMovement
	target.position = Vector3(0.0, 0.05, -distance)
	world.add_child(target)
	(target.get_node("AIFighterBrain") as AIFighterBrain).active = false
	return target

func _aim_at(from: Node3D, target: Node3D) -> AimContext:
	var origin := from.global_position + Vector3.UP * 1.2
	var point := target.global_position + Vector3.UP * 1.0
	var aim := AimContext.new(origin, point - origin)
	aim.target_position = point
	aim.has_target_position = true
	return aim

func _settle() -> void:
	for _i in range(6):
		await get_tree().physics_frame

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

func _test_ability(element_index: int, ability_id: StringName) -> void:
	var distances := {&"q": 5.0, &"e": 5.0, &"r": 4.0}
	var distance: float = distances.get(ability_id, 5.0)
	var world := _make_world()
	var player := _spawn_player(world, element_index)
	var abilities := player.get_node("AbilityController") as AbilityController
	var ability := abilities.get_ability(ability_id)
	if ability == null:
		print("  %s has no %s ability (kits carry different numbers)" % [player.get_node("AbilityController").get_element().display_name, ability_id])
		world.queue_free()
		await get_tree().process_frame
		return
	if ability is AreaBurstDefinition and (ability as AreaBurstDefinition).leap_up > 0.0:
		distance = 6.0
	if ability is CycloneDefinition:
		distance = 6.0
	if ability is LaunchDefinition or ability is BarrierDefinition:
		distance = 1.8
	if ability is RollerDefinition or (ability != null and ability.freeze_seconds > 0.0):
		distance = 6.0
	if ability != null and ability.explosion_radius > 0.0:
		distance = 9.0
	if ability != null and ability.executor_scene != null and ability.executor_scene.resource_path.get_file().begins_with("heat_vent"):
		distance = 1.8   # Heat Vent bursts around the caster
	if ability is HealDefinition:
		await _test_heal(world, player, ability)
		return
	if ability is SignatureDefinition:
		world.queue_free()  # what they do depends on what follows the cast: signature_test
		return
	if ability is GuardDefinition or ability is KindleDefinition:
		world.queue_free()  # defensive / self-buff, no damage to check (Kindle: roster_test)
		return
	if ability is StoneCommandDefinition:
		world.queue_free()  # needs a Stone Wall to move: covered by roster_test
		return
	var target := _spawn_target(world, distance)
	var health := target.get_node("HealthComponent") as HealthComponent
	await _settle()
	var label := "%s %s (%s)" % [ELEMENT_NAMES[element_index], String(ability_id).to_upper(), ability.display_name if ability != null else "missing"]
	_check(ability != null, "%s exists" % label)
	if ability == null:
		await _cleanup()
		return
	var start_position := target.global_position
	if abilities.get_element() != null and abilities.get_element().freeze_needs_wet:
		StatusEffects.for_target(target).apply_wet(6.0)   # Water's ice freezes Wet targets
	_check(abilities.begin_ability(ability_id, _aim_at(player, target)), "%s activates" % label)
	_check(not abilities.begin_ability(ability_id, _aim_at(player, target)), "%s respects cooldown" % label)
	var elapsed := 0.0
	while elapsed < 4.0 and health.current_health >= health.maximum_health:
		await get_tree().physics_frame
		elapsed += get_physics_process_delta_time()
	await _wait(0.15)
	var damage := health.maximum_health - health.current_health
	var moved := target.global_position.distance_to(start_position)
	print("  %s: %.0f damage, target moved %.2fm" % [label, damage, moved])
	_check(damage > 0.0, "%s damages the target" % label)
	if ability.freeze_seconds > 0.0:
		_check(target.is_staggered(), "%s freezes the target" % label)
	var caster_health := player.get_node("HealthComponent") as HealthComponent
	_check(is_equal_approx(caster_health.current_health, caster_health.maximum_health), "%s does not hurt its caster" % label)
	await _cleanup()

func _test_heal(world: Node3D, player: CharacterMovement, ability: AbilityDefinition) -> void:
	await _settle()
	var health := player.get_node("HealthComponent") as HealthComponent
	health.apply_damage(80.0)
	var before := health.current_health
	var abilities := player.get_node("AbilityController") as AbilityController
	_check(abilities.begin_ability(ability.ability_id, AimContext.new()), "%s activates" % ability.display_name)
	await _wait(3.3)
	print("  %s healed %.0f -> %.0f" % [ability.display_name, before, health.current_health])
	_check(health.current_health >= before + (ability as HealDefinition).heal_total - 0.5, "%s heals over time" % ability.display_name)
	await _cleanup()

func _test_ice_rail() -> void:
	var world := _make_world()
	var water := _spawn_player(world, 1)
	await _settle()
	water.get_node("PlayerInput").set_process(false)
	_check(water.can_ice_rail, "Water has the Ice Rail passive")
	_check(water.ice_rail_drain_rate > water.ice_rail_regen_rate * 2.0, "ice drains much faster than it refills")
	# The rest checks the rail's controls, so give it the old slower drain to have time to dive.
	water.ice_rail_drain_rate = 1.0
	water.global_position = Vector3(0.0, 0.05, 36.0)  # long run-up on the test floor
	await _settle()
	water.set_move_direction(Vector3.FORWARD)
	water.set_sprint_active(true)
	await _wait(0.8)
	var skate_fraction := water.get_rail_fraction()
	print("  Ice gauge after 0.8 s of skating: %.3f" % skate_fraction)
	_check(skate_fraction < 0.995 and skate_fraction > 0.85, "skating spends a little of the ice gauge (much slower than a rail)")
	var ground_y := water.global_position.y
	water.jump()
	await _wait(1.2)
	var climbed := water.global_position.y - ground_y
	var tracks := get_children().filter(func(n: Node) -> bool: return n is IceTrack)
	var segments := 0
	for track in tracks:
		segments += track.get_child_count()
	print("  Ice rail climbed %.1fm, %d track pieces" % [climbed, segments])
	_check(water.is_rail_skating() and climbed > 3.0, "holding Jump while skating climbs an ice rail")
	_check(segments > 5, "the rail leaves a solid ice track")
	water.release_jump()
	await _wait(0.5)
	var level_y := water.global_position.y
	await _wait(0.4)
	_check(absf(water.global_position.y - level_y) < 0.3, "releasing Jump holds the rail level")
	water.set_descend_held(true)
	var landed := false
	for _i in range(240):
		await get_tree().physics_frame
		if not water.is_rail_skating():
			landed = true
			break
	water.set_descend_held(false)
	_check(landed and water.global_position.y - ground_y < 0.6, "holding Dodge dives back down to the ground")
	# Online puppet: no physics, only the streamed rail flag; it must still draw the track.
	var before_tracks := get_children().filter(func(n: Node) -> bool: return n is IceTrack).size()
	water.set_physics_process(false)
	water.net_puppet = true
	water.net_flags = CharacterMovement.NET_RAILING
	for step in range(6):
		water.global_position += Vector3(0.0, 0.3, -0.6)
		water.update_puppet_track()
	var puppet_tracks := get_children().filter(func(n: Node) -> bool: return n is IceTrack)
	_check(puppet_tracks.size() > before_tracks and (puppet_tracks[-1] as Node).get_child_count() > 2,
		"a remote Water rider's rail flag lays the ice track on other machines")
	await _cleanup()

func _test_air_featherweight() -> void:
	var airtimes := {}
	for element_index in [0, 3]:
		var world := _make_world()
		var player := _spawn_player(world, element_index)
		await _settle()
		player.get_node("PlayerInput").set_process(false)
		player.jump()
		player.release_jump.call_deferred()
		var frames := 0
		await get_tree().physics_frame
		await get_tree().physics_frame
		while not player.is_on_floor() and frames < 600:
			await get_tree().physics_frame
			frames += 1
		airtimes[element_index] = frames
		await _cleanup()
	print("  Short-hop airtime: Fire %d frames, Air %d frames" % [airtimes[0], airtimes[3]])
	_check(airtimes[3] > airtimes[0] * 1.3, "Air's Featherweight passive makes it floatier")

func _test_earth_stone_skin() -> void:
	var world := _make_world()
	var earth := _spawn_player(world, 2)
	var fire := _spawn_player(world, 0)
	fire.global_position = Vector3(5.0, 0.05, 0.0)
	await _settle()
	var source := _spawn_target(world, 10.0)
	await _settle()
	var earth_health := earth.get_node("HealthComponent") as HealthComponent
	var fire_health := fire.get_node("HealthComponent") as HealthComponent
	DamageService.apply_hit(earth, 20.0, source, Vector3.RIGHT, 10.0, 0.0, 0.2)
	DamageService.apply_hit(fire, 20.0, source, Vector3.RIGHT, 10.0, 0.0, 0.2)
	await get_tree().physics_frame
	_check(is_equal_approx(earth_health.maximum_health - earth_health.current_health, 19.0), "Stone Skin takes 5% less damage (D34)")
	var earth_push := Vector2(earth.velocity.x, earth.velocity.z).length()
	var fire_push := Vector2(fire.velocity.x, fire.velocity.z).length()
	_check(earth_push < fire_push * 0.6, "Stone Skin halves knockback (%.1f vs %.1f)" % [earth_push, fire_push])
	await _cleanup()

func _test_fire_burn() -> void:
	var world := _make_world()
	var fire := _spawn_player(world, 0)
	var target := _spawn_target(world, 7.0)
	await _settle()
	(target.get_node("AIFighterBrain") as AIFighterBrain).select_element(AIFighterBrain.ElementChoice.FIRE)
	var health := target.get_node("HealthComponent") as HealthComponent
	var abilities := fire.get_node("AbilityController") as AbilityController
	var bolt := abilities.get_ability(&"fire_basic_1")
	_check(abilities.begin_ability(&"fire_basic_1", _aim_at(fire, target)), "fire bolt fires")
	var burning_seen := false
	for _i in range(60):
		await get_tree().physics_frame
		var status := target.get_node_or_null("StatusEffects") as StatusEffects
		if status != null and status.burning:
			burning_seen = true
			break
	_check(burning_seen, "Fire hits set the target alight")
	var after_hit := health.current_health
	await _wait(1.4)
	var status := target.get_node_or_null("StatusEffects") as StatusEffects
	var burn_damage := after_hit - health.current_health
	print("  Burn dealt %.0f extra damage after a %.0f-damage bolt" % [burn_damage, bolt.projectile_damage])
	_check(burn_damage >= 6.0, "the burn keeps damaging for about a second")
	# The bolt leaves a short-lived ember patch that relights anyone standing in it; once that dies the burn ends.
	await _wait(1.4)
	_check(status != null and not status.burning, "the burn wears off")
	await _cleanup()

func _test_knockdown(ability_id: StringName) -> void:
	var world := _make_world()
	var earth := _spawn_player(world, 2)
	var abilities := earth.get_node("AbilityController") as AbilityController
	var ability := abilities.get_ability(ability_id)
	var distance := 1.8 if ability is LaunchDefinition else 8.0
	var target := _spawn_target(world, distance)
	await _settle()
	(target.get_node("AIFighterBrain") as AIFighterBrain).select_element(AIFighterBrain.ElementChoice.FIRE)
	_check(abilities.begin_ability(ability_id, _aim_at(earth, target)), "%s fires" % ability.display_name)
	var knocked := false
	var lay_seen := false
	var acted_while_down := false
	var rig := target.get_node("VisualRig") as PlayerAnimationController
	var anim_ok := false
	for _i in range(240):
		await get_tree().physics_frame
		if target.is_knocked_down():
			knocked = true
		if target.is_lying_down():
			if not lay_seen:
				lay_seen = true
				var target_abilities := target.get_node("AbilityController") as AbilityController
				acted_while_down = target_abilities.begin_ability(&"fire_basic_1", AimContext.new())
				var playback := rig.find_children("AnimationTree", "AnimationTree", true, false)[0].get("parameters/Locomotion/playback") as AnimationNodeStateMachinePlayback
				anim_ok = playback.get_current_node() == &"Knockdown"
		if lay_seen and not target.is_knocked_down():
			break
	_check(knocked and lay_seen, "%s knocks the target down" % ability.display_name)
	_check(not acted_while_down, "%s: a downed fighter can't attack" % ability.display_name)
	_check(anim_ok, "%s: the target plays the knockdown animation" % ability.display_name)
	_check(not target.is_knocked_down(), "%s: the target gets back up" % ability.display_name)
	await _cleanup()

func _test_air_movement() -> void:
	var world := _make_world()
	var player := _spawn_player(world, 3)
	await _settle()
	_check(player.max_air_jumps == 1 and player.can_levitate, "Air grants one air jump and levitation")
	var air_jumps := [0]
	player.air_jump_started.connect(func() -> void: air_jumps[0] += 1)
	player.jump()
	await _wait(0.25)
	_check(not player.is_on_floor(), "player leaves the ground on jump")
	var height_before := player.global_position.y
	player.jump()
	await _wait(0.2)
	_check(air_jumps[0] == 1 and player.global_position.y > height_before, "second press performs a double jump")
	player.jump()
	await _wait(0.15)
	_check(air_jumps[0] == 1, "only one air jump is available")
	# Jump is still held: once falling, the player should levitate.
	var levitated := false
	var slow_fall := true
	for _i in range(120):
		await get_tree().physics_frame
		if player.is_levitating():
			levitated = true
			if player.velocity.y < -1.0:
				slow_fall = false
	_check(levitated, "holding jump while falling levitates")
	_check(slow_fall, "levitation slows the fall")
	await _wait(2.5)
	_check(not player.is_levitating(), "levitation runs out of energy")
	player.release_jump()
	var landed := false
	for _i in range(240):
		await get_tree().physics_frame
		if player.is_on_floor():
			landed = true
			break
	_check(landed, "player lands after levitating")
	await _settle()
	_check(player.get_levitate_fraction() > 0.0, "levitation energy regenerates on the ground")
	await _cleanup()

func _test_no_air_jump_for_fire() -> void:
	var world := _make_world()
	var player := _spawn_player(world, 0)
	await _settle()
	var air_jumps := [0]
	player.air_jump_started.connect(func() -> void: air_jumps[0] += 1)
	player.jump()
	await _wait(0.25)
	player.jump()
	await get_tree().physics_frame
	var boost := player.velocity.y
	await _wait(0.1)
	player.jump()
	await _wait(0.1)
	_check(air_jumps[0] == 1 and not player.can_levitate, "Fire gets one flame-boost double jump and no levitation")
	_check(boost > 0.0 and boost < player.jump_velocity, "the flame boost is a bit lower than a normal jump (%.1f)" % boost)
	await _cleanup()

func _test_earth_combo() -> void:
	var world := _make_world()
	var player := _spawn_player(world, 2)
	var target := _spawn_target(world, 8.0)
	var health := target.get_node("HealthComponent") as HealthComponent
	await _settle()
	var combo := player.get_node("BasicAttackComboController") as BasicAttackComboController
	_check(combo.combo_definition.attacks[0] is RockThrowDefinition, "Earth basic combo throws rocks")
	# Stand in for the camera: aim the combo straight at the target.
	var aimed := AIAimProvider.new()
	aimed.name = "TestAim"
	aimed.inaccuracy_degrees = 0.0
	aimed.aim_collision_owner_path = NodePath("..")
	player.add_child(aimed)
	aimed.target = target
	combo.aim_provider = aimed
	var hits := 0
	for _i in range(3):
		var before := health.current_health
		_check(combo.request_attack(), "rock throw %d starts" % (_i + 1))
		await _wait(combo.combo_definition.duration_for(_i) + 0.5)
		if health.current_health < before:
			hits += 1
	print("  Earth rock combo: %d/3 rocks hit, %.0f total damage" % [hits, health.maximum_health - health.current_health])
	_check(hits == 3, "all three rocks hit the target")
	await _cleanup()

func _test_wall_blocks_projectiles() -> void:
	var world := _make_world()
	var earth := _spawn_player(world, 2)
	var target := _spawn_target(world, 12.0)
	await _settle()
	var earth_abilities := earth.get_node("AbilityController") as AbilityController
	# Raise a wall halfway between the caster and the target.
	var wall_aim := AimContext.new(earth.global_position + Vector3.UP, Vector3.FORWARD)
	wall_aim.target_position = Vector3(0.0, 0.0, -6.0)
	wall_aim.has_target_position = true
	_check(earth_abilities.begin_ability(&"q", wall_aim), "Stone Wall raises")
	await _wait(0.5)
	var walls := get_children().filter(func(n: Node) -> bool: return n is StoneWall)
	_check(walls.size() == 1 and walls[0] is StaticBody3D, "a solid wall exists (and is wall-runnable)")
	_check((earth.get_node("AbilityController") as AbilityController).get_ability(&"q").wall_lifetime == 15.0, "stone walls last 15 s")
	# The rival fires a fire bolt back at the caster: the wall must absorb it.
	var brain := target.get_node("AIFighterBrain") as AIFighterBrain
	brain.select_element(AIFighterBrain.ElementChoice.FIRE)
	var caster_health := earth.get_node("HealthComponent") as HealthComponent
	var rival_abilities := target.get_node("AbilityController") as AbilityController
	_check(rival_abilities.begin_ability(&"fire_basic_1", _aim_at(target, earth)), "rival fires a fire bolt at the wall")
	await _wait(1.5)
	_check(is_equal_approx(caster_health.current_health, caster_health.maximum_health), "the wall blocks the fireball")
	await _cleanup()

func _test_lash_pulls_target() -> void:
	var world := _make_world()
	var player := _spawn_player(world, 1)
	var target := _spawn_target(world, 8.0)
	await _settle()
	var abilities := player.get_node("AbilityController") as AbilityController
	_check(abilities.begin_ability(&"q", _aim_at(player, target)), "Riptide Lash fires")
	await _wait(1.6)
	var distance := Vector2(target.global_position.x - player.global_position.x, target.global_position.z - player.global_position.z).length()
	print("  Riptide Lash pulled the target from 8.0m to %.1fm" % distance)
	_check(distance < 4.5, "Riptide Lash yanks the target in close")
	await _cleanup()

func _test_gale_reflects_projectiles() -> void:
	var world := _make_world()
	var player := _spawn_player(world, 3)
	var rival := _spawn_target(world, 12.0)
	await _settle()
	(rival.get_node("AIFighterBrain") as AIFighterBrain).select_element(AIFighterBrain.ElementChoice.FIRE)
	var rival_abilities := rival.get_node("AbilityController") as AbilityController
	var rival_health := rival.get_node("HealthComponent") as HealthComponent
	var player_health := player.get_node("HealthComponent") as HealthComponent
	_check(rival_abilities.begin_ability(&"fire_basic_3", _aim_at(rival, player)), "rival throws a fire bolt")
	# Wait for the bolt to get close, then blast it back.
	var bolt: ElementalProjectile = null
	for _i in range(120):
		await get_tree().physics_frame
		for node in get_tree().get_nodes_in_group(ElementalProjectile.GROUP):
			bolt = node as ElementalProjectile
		if bolt != null and bolt.global_position.distance_to(player.global_position) < 5.0:
			break
	var player_abilities := player.get_node("AbilityController") as AbilityController
	_check(player_abilities.begin_ability(&"q", _aim_at(player, rival)), "Gale Burst fires")
	_check(bolt != null and bolt.get_owner_node() == player, "Gale Burst takes ownership of the bolt")
	await _wait(1.5)
	_check(player_health.current_health == player_health.maximum_health, "reflected bolt does not hit the Air bender")
	_check(rival_health.current_health < rival_health.maximum_health, "reflected bolt hits the rival who threw it")
	await _cleanup()

func _test_heat_gauge() -> void:
	var world := _make_world()
	var player := _spawn_player(world, 0)
	var target := _spawn_target(world, 6.0)
	await _settle()
	var abilities := player.get_node("AbilityController") as AbilityController
	var health := player.get_node("HealthComponent") as HealthComponent
	_check(abilities.uses_heat() and abilities.heat == 0.0, "Fire starts cold and uses heat")
	_check(abilities.begin_ability(&"r", _aim_at(player, target)), "Inferno Vortex starts spinning")
	await _wait(0.6)
	abilities.release_ability(&"r", _aim_at(player, target))
	_check(abilities.heat > 10.0, "spinning builds heat fast (%.0f)" % abilities.heat)
	abilities.add_heat(40.0)
	var rate := abilities.get_cooldown_rate()
	print("  Heat %.0f%% -> cooldown rate x%.2f" % [abilities.get_heat_fraction() * 100.0, rate])
	_check(rate > 1.5, "heat speeds up cooldowns")
	abilities.add_heat(100.0)
	_check(abilities.is_overheated(), "maxing heat overheats")
	_check(health.current_health < health.maximum_health, "overheating scorches the bender")
	await _wait(0.8)
	_check(not abilities.begin_ability(&"fire_basic_1", _aim_at(player, target)), "overheated Fire cannot attack")
	await _wait(abilities.get_element().overheat_seconds)
	_check(not abilities.is_overheated() and abilities.heat < 1.0, "overheat ends and heat vents to zero")
	_check(abilities.begin_ability(&"fire_basic_1", _aim_at(player, target)), "Fire can attack again after venting")
	(player.get_node("PlayerInput") as PlayerInput)._select_element(1)
	_check(not abilities.uses_heat() and is_equal_approx(abilities.get_cooldown_rate(), 1.0), "other elements ignore heat")
	await _cleanup()

func _test_ice_skating() -> void:
	var world := _make_world()
	var water := _spawn_player(world, 1)
	await _settle()
	_check(water.can_ice_skate, "Water can ice skate")
	water.get_node("PlayerInput").set_process(false)
	water.set_move_direction(Vector3.FORWARD)
	water.set_sprint_active(true)
	await _wait(2.0)
	var skate_speed := Vector2(water.velocity.x, water.velocity.z).length()
	_check(water.is_skating(), "holding sprint as Water skates")
	water.set_sprint_active(false)
	water.set_move_direction(Vector3.ZERO)
	await _wait(0.4)
	var glide_speed := Vector2(water.velocity.x, water.velocity.z).length()
	print("  Ice skate speed %.1f m/s, still gliding at %.1f m/s 0.4s after letting go" % [skate_speed, glide_speed])
	_check(skate_speed > water.sprint_speed + 2.0, "skating is faster than sprinting")
	_check(glide_speed > water.base_speed, "skaters keep gliding on momentum")
	await _cleanup()
	var world_2 := _make_world()
	var fire := _spawn_player(world_2, 0)
	await _settle()
	fire.get_node("PlayerInput").set_process(false)
	fire.set_move_direction(Vector3.FORWARD)
	fire.set_sprint_active(true)
	await _wait(1.5)
	_check(not fire.can_ice_skate and not fire.is_skating() and Vector2(fire.velocity.x, fire.velocity.z).length() <= fire.sprint_speed + 0.1, "other elements just sprint")
	await _cleanup()

## Abilities spawn effects (walls, hazards, cyclones) at the scene root, so clear everything between cases.
func _cleanup() -> void:
	for child in get_children():
		child.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame

## Fire flipbooks the VFX revamp replaced with 3D recipes (checked as recipes below).
const REPLACED_BY_RECIPES: Array[StringName] = [&"breath_stream", &"inferno_vortex", &"fire_explosion", &"heat_vent_ring", &"fire_finisher", &"flame_patch", &"fire_jab", &"fireball"]

## Fire's PhotoCraft flipbooks: every one played while the kit tests above ran (Sunfall's sun is
## checked in ultimate_test).
func _test_fire_effects() -> void:
	var missing: Array[String] = []
	for name: StringName in FlipbookFx.EFFECTS:
		if FlipbookFx.element_of(name) == &"fire" and name != &"sun_orb" and not name in REPLACED_BY_RECIPES \
				and int(FlipbookFx.play_counts.get(name, 0)) == 0:
			missing.append(String(name))
	_check(missing.is_empty(), "every fire ability played its drawn effect (missing: %s)" % ", ".join(missing))
	# Effects moved to 3D recipes (VFX revamp): the autos' fireball, its burst and the fist flash.
	var recipes_missing: Array[String] = []
	for id: StringName in [&"fire/fireball", &"fire/fireball_impact", &"fire/fist_burst", &"fire/breath_stream", &"fire/scorch_patch", &"fire/vortex", &"fire/heat_vent"]:
		if int(VfxSpawner.play_counts.get(id, 0)) == 0:
			recipes_missing.append(String(id))
	_check(recipes_missing.is_empty(), "every fire recipe effect played (missing: %s)" % ", ".join(recipes_missing))

func _check(condition: bool, description: String) -> void:
	if condition:
		print("  ok: %s" % description)
		return
	_failures += 1
	push_error("Elemental ability check failed: %s" % description)
