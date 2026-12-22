extends Node3D
## Headless checks for Fire's revamped visuals (VFX revamp part 1): every auto launches its
## fireball from the striking hand or foot, the fireball's body matches its hitbox, it's built from
## the 3D recipe (no 2D sprites), and its impact plays the fire impact recipe.

const AUTOS: Array[StringName] = [&"fire_basic_1", &"fire_basic_2", &"fire_basic_3"]
const SOCKETS: Dictionary = {&"fire_basic_1": &"hand_l", &"fire_basic_2": &"hand_r", &"fire_basic_3": &"foot_r"}

var _failures: int = 0
var _arena: Node3D
var _player: CharacterMovement
var _rival: CharacterMovement
var _spawned: ElementalProjectile
var _socket_at_spawn: Vector3

func _ready() -> void:
	await _run()
	if _failures == 0:
		print("VFX fire tests passed.")
	get_tree().quit(1 if _failures > 0 else 0)

func _check(condition: bool, label: String) -> void:
	if condition:
		print("ok   ", label)
	else:
		_failures += 1
		print("FAIL ", label)

func _run() -> void:
	MatchSettings.training_mode = false
	MatchSettings.game_mode = MatchSettings.GameMode.DUEL
	MatchSettings.map_index = 1
	MatchSettings.player_element = MatchSettings.ELEMENT_IDS.find(&"fire")
	MatchSettings.start_new_match()
	_arena = (load(MatchSettings.get_map_scene()) as PackedScene).instantiate()
	(_arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(_arena)
	_player = _arena.get_node("Player") as CharacterMovement
	_rival = _arena.get_node("AIFighter") as CharacterMovement
	# The round's start switches `active` back on, so the rival's thinking and its
	# dodge when hit go too, before it can open with an attack.
	var brain := _rival.get_node("AIFighterBrain") as AIFighterBrain
	brain.active = false
	brain.set_physics_process(false)
	brain.dodge_on_hit_chance = 0.0
	await get_tree().create_timer(0.8).timeout
	get_tree().node_added.connect(_on_node_added)
	for ability_id in AUTOS:
		await _test_auto(ability_id)
	get_tree().node_added.disconnect(_on_node_added)
	await _test_breath()
	await _test_breath_contact()
	_test_clear_view()
	await _test_flame_dash(false)
	await _test_flame_dash(true)
	await _test_vortex()
	await _test_heat_vent(0.0)
	await _test_heat_vent(1.0)
	await _test_kindle()
	await _test_orb(false)
	await _test_orb(true)
	await _test_crucible()
	await _test_passives()

func _on_node_added(node: Node) -> void:
	if node is ElementalProjectile and _spawned == null:
		_spawned = node as ElementalProjectile
		var socket: StringName = SOCKETS.get(_current, &"")
		_socket_at_spawn = VfxSockets.position_of(_player, socket) if socket != &"" else Vector3.INF

var _current: StringName = &""

func _test_auto(ability_id: StringName) -> void:
	_current = ability_id
	_spawned = null
	_rival.global_position = _player.global_position - _player.global_basis.z * 6.0
	await get_tree().physics_frame
	var abilities := _player.get_node("AbilityController") as AbilityController
	abilities.reset_cooldowns()
	var definition := abilities.get_ability(ability_id)
	var origin := _player.global_position + Vector3.UP * 1.2
	var point := _rival.global_position + Vector3.UP
	var aim := AimContext.new(origin, (point - origin).normalized())
	aim.target_position = point
	aim.has_target_position = true
	var impacts_before := int(VfxSpawner.play_counts.get(&"fire/fireball_impact", 0))
	var refusal := abilities.get_refusal(ability_id)
	_check(abilities.begin_ability(ability_id, aim), "%s starts %s" % [ability_id, refusal])
	var waited := 0.0
	while _spawned == null and waited < 3.0:
		await get_tree().physics_frame
		waited += get_physics_process_delta_time()
	_check(_spawned != null, "%s releases a fireball" % ability_id)
	if _spawned == null:
		return
	var shot := _spawned
	await get_tree().physics_frame
	var off := shot.start_position.distance_to(_socket_at_spawn)
	_check(off < 0.15, "%s launches from the %s (%.2f m off)" % [ability_id, SOCKETS[ability_id], off])
	if is_instance_valid(shot):
		var body := shot.find_children("*", "VfxPlayer", true, false)
		_check(body.size() == 1, "%s fireball is drawn by one VfxPlayer" % ability_id)
		if body.size() == 1:
			var radius := ((shot.get_node("CollisionShape3D") as CollisionShape3D).shape as SphereShape3D).radius
			var want := 2.0 * radius * definition.projectile_scale
			var got := (body[0] as VfxPlayer).body_extent().x
			_check(absf(got - want) <= want * 0.1, "%s fireball body matches its hitbox (%.2f vs %.2f m)" % [ability_id, got, want])
		_check(shot.find_children("*", "Sprite3D", true, false).is_empty(), "%s fireball has no 2D sprites" % ability_id)
	waited = 0.0
	while int(VfxSpawner.play_counts.get(&"fire/fireball_impact", 0)) == impacts_before and waited < 2.0:
		await get_tree().physics_frame
		waited += get_physics_process_delta_time()
	_check(int(VfxSpawner.play_counts.get(&"fire/fireball_impact", 0)) > impacts_before, "%s fireball bursts with the fire impact" % ability_id)
	await get_tree().create_timer(0.8).timeout

## The player's own hand flames (the rival's element is random, and may be Fire too).
func _own_flames() -> Array[VfxPlayer]:
	return _players_of(&"fire/hand_flame").filter(func(flame: VfxPlayer) -> bool: return _player.is_ancestor_of(flame))

## Live VfxPlayers playing `recipe_id`.
func _players_of(recipe_id: StringName) -> Array[VfxPlayer]:
	var out: Array[VfxPlayer] = []
	for node in get_tree().root.find_children("*", "VfxPlayer", true, false):
		var player := node as VfxPlayer
		if player.recipe_id == recipe_id and not player.is_queued_for_deletion():
			out.append(player)
	return out

## Dragon's Breath: the drawn cone is the hitbox cone (7.5 m, 16 degrees: 2.15 m end radius), it
## lives only while the stream ticks, and nobody at the caster's back is burnt.
func _test_breath() -> void:
	var abilities := _player.get_node("AbilityController") as AbilityController
	abilities.reset_cooldowns()
	# Right at the caster's back (body to body): the old near-mouth rule burnt this spot.
	_rival.global_position = _player.global_position + _player.global_basis.z * 0.7 + _player.global_basis.x * 0.3
	await get_tree().create_timer(1.2).timeout  # out of the kick's ground fire, its burn (1 s) runs out
	var health := HealthComponent.find_on(_rival)
	health.current_health = health.maximum_health
	await get_tree().physics_frame
	var forward := -_player.global_basis.z
	var origin := _player.global_position + Vector3.UP * 1.3
	var aim := AimContext.new(origin, forward)
	aim.target_position = origin + forward * 7.0
	aim.has_target_position = true
	_check(abilities.begin_ability(&"q", aim), "Dragon's Breath starts")
	var lived := 0.0  # game time, so a loading hitch doesn't count
	for _step in range(9):
		await get_tree().physics_frame
		lived += get_physics_process_delta_time()
	var cones := _players_of(&"fire/breath_stream")
	_check(cones.size() == 1, "the breath draws one stream cone")
	if cones.size() == 1:
		var extent := cones[0].body_extent()
		_check(absf(extent.z - 7.5) <= 0.75, "the cone is as long as the stream (%.2f m)" % extent.z)
		_check(absf(extent.x * 0.5 - 2.15) <= 0.2, "the cone's end is as wide as the hit cone (%.2f m radius)" % (extent.x * 0.5))
	abilities.release_ability(&"q", aim)
	while not _players_of(&"fire/breath_stream").is_empty() and lived < 3.0:
		await get_tree().physics_frame
		lived += get_physics_process_delta_time()
	_check(lived <= 0.25 + 0.15, "the stream visual ends with the stream (%.2f s for a 0.25 s tap)" % lived)
	await get_tree().create_timer(0.3).timeout
	_check(is_equal_approx(health.current_health, health.maximum_health),
			"a fighter at the caster's back isn't burnt (lost %.0f)" % (health.maximum_health - health.current_health))

## The breath tells the caster whether it touches: impacts and the crosshair's hit marker on a hit,
## neither on a miss.
func _test_breath_contact() -> void:
	var abilities := _player.get_node("AbilityController") as AbilityController
	var health := HealthComponent.find_on(_rival)
	var crosshair := MatchHud.Crosshair.new()
	crosshair.fighter = _player
	add_child(crosshair)
	var feel_was_on := GameFeel.enabled
	GameFeel.enabled = true
	for reached: bool in [false, true]:
		abilities.reset_cooldowns()
		health.current_health = health.maximum_health
		var forward := -_player.global_basis.z
		_rival.global_position = _player.global_position + forward * (4.0 if reached else 10.5)
		await get_tree().physics_frame
		var origin := _player.global_position + Vector3.UP * 1.3
		var aim := AimContext.new(origin, forward)
		aim.target_position = origin + forward * 7.0
		aim.has_target_position = true
		crosshair.hit_left = 0.0
		var before := int(VfxSpawner.play_counts.get(&"shared/hit_light", 0))
		_check(abilities.begin_ability(&"q", aim), "the breath starts with the rival %s" % ("in reach" if reached else "too far"))
		# Headless, the cursor sits in the screen's corner and would turn the stream to the sky.
		for zone in get_tree().get_nodes_in_group(&"danger_zone"):
			if zone is FlameStreamExecutor:
				zone.set("_aim_provider", null)
		for _step in range(12):
			await get_tree().physics_frame
		_check(_players_of(&"fire/breath_stream").size() == 1, "and is still streaming")
		var impacts := int(VfxSpawner.play_counts.get(&"shared/hit_light", 0)) - before
		var lost := health.maximum_health - health.current_health
		if reached:
			_check(lost > 0.0 and impacts > 0, "a breath that touches shows its impact (%d for %.0f damage)" % [impacts, lost])
			_check(crosshair.hit_left > 0.0, "and lights the hit marker")
		else:
			_check(lost <= 0.0 and impacts == 0 and crosshair.hit_left <= 0.0, "a breath that falls short shows neither")
		abilities.release_ability(&"q", aim)
		await get_tree().create_timer(0.6).timeout
	GameFeel.enabled = feel_was_on
	crosshair.queue_free()

## Flames open round the enemy, but never give away one nobody could see.
func _test_clear_view() -> void:
	ClearView.follow(_player)
	_check(_rival in ClearView.open_for, "flames open round the enemy")
	_rival.set_meta(&"untargetable", true)
	ClearView.follow(_player)
	_check(not _rival in ClearView.open_for, "but not round a melded Shadow")
	_rival.remove_meta(&"untargetable")
	_rival.set_meta(UltimateExecutor.MasqueradeEffect.META, [])
	ClearView.follow(_player)
	_check(not _rival in ClearView.open_for, "nor round the real one among Masquerade copies")
	_rival.remove_meta(UltimateExecutor.MasqueradeEffect.META)
	var breath := load("res://resources/vfx/materials/paint_fire_cone.tres") as ShaderMaterial
	_check(float(breath.get_shader_parameter(&"clear_view")) == 1.0, "the breath is drawn with the opening")
	# Every other effect thick enough to hide a fighter, by its generated material.
	for thick: String in ["el_fire_burst", "el_fire_wall", "el_water_geyser", "el_water_wall", "el_water_burst", "el_water_release", "el_flood_wave", "el_ice_burst", "el_toon_ice_clear",
			"el_dust", "el_lightning_burst", "el_lightning_release", "paint_ink_splat", "paint_ink_splat_b", "paint_ink_tendril", "paint_ink_orb",
			"paint_ink_edge_card", "paint_ink_wisps"]:
		var drawn := load("res://resources/vfx/materials/%s.tres" % thick) as ShaderMaterial
		_check(float(drawn.get_shader_parameter(&"clear_view")) == 1.0, "%s opens round fighters" % thick)
	for screen: String in ["paint_ink_veil", "paint_ink_mist"]:
		var mist := load("res://resources/vfx/materials/%s.tres" % screen) as ShaderMaterial
		var opening: Variant = mist.get_shader_parameter(&"clear_view")
		_check(opening == null or float(opening) == 0.0, "%s stays closed: Shadow's mist is a smoke screen" % screen)
		var own := load("res://resources/vfx/materials/%s_own.tres" % screen) as ShaderMaterial
		_check(own != null and float(own.get_shader_parameter(&"clear_view")) == 1.0, "%s_own opens: he sees through his own" % screen)

## Flame Dash: the flame wrap is the strike sphere (1.3 m), trail patches are the hazard size
## (1.0 m; hot 1.3 m) and hot patches burn with the hot recipe.
func _test_flame_dash(hot: bool) -> void:
	var abilities := _player.get_node("AbilityController") as AbilityController
	await get_tree().create_timer(0.6).timeout
	for node in get_tree().get_nodes_in_group(&"hazards"):
		node.queue_free()
	abilities.reset_cooldowns()
	abilities.heat = abilities.get_element().heat_max * (0.7 if hot else 0.0)
	_rival.global_position = _player.global_position + _player.global_basis.x * 8.0
	await get_tree().physics_frame
	var label := "hot Flame Dash" if hot else "Flame Dash"
	var forward := -_player.global_basis.z
	var origin := _player.global_position + Vector3.UP * 1.2
	var aim := AimContext.new(origin, forward)
	aim.target_position = origin + forward * 8.0
	aim.has_target_position = true
	_check(abilities.begin_ability(&"e", aim), "%s starts" % label)
	for _step in range(6):
		await get_tree().physics_frame
	var wraps := _players_of(&"fire/dash_wrap")
	_check(wraps.size() == 1, "%s wraps the dasher in flame" % label)
	if wraps.size() == 1:
		var radius := wraps[0].body_extent().x * 0.5
		_check(absf(radius - 1.3) <= 0.13, "%s wrap is the strike sphere (%.2f m radius)" % [label, radius])
	await get_tree().create_timer(0.4).timeout
	var recipe := &"fire/dash_trail_patch_hot" if hot else &"fire/dash_trail_patch"
	var patches := _players_of(recipe)
	_check(not patches.is_empty(), "%s leaves %s patches" % [label, recipe])
	if not patches.is_empty():
		var decals := patches[0].find_children("*", "Decal", true, false)
		var want := 1.3 if hot else 1.0
		var got := (decals[0] as Decal).size.x * 0.5 if not decals.is_empty() else 0.0
		_check(absf(got - want) <= want * 0.1, "%s patch scorch is the hazard size (%.2f m radius)" % [label, got])
	abilities.heat = 0.0

var _vortex_shots: Array[ElementalProjectile] = []

func _collect_shot(node: Node) -> void:
	if node is ElementalProjectile:
		_vortex_shots.append(node as ElementalProjectile)

## Inferno Vortex: the tornado is the contact sphere (2.2 m), it ends with the spin, and every
## fireball it slings is drawn by the fireball recipe at its own hitbox size.
func _test_vortex() -> void:
	var abilities := _player.get_node("AbilityController") as AbilityController
	await get_tree().create_timer(0.8).timeout
	abilities.reset_cooldowns()
	abilities.heat = 0.0
	_rival.global_position = _player.global_position + _player.global_basis.x * 12.0
	await get_tree().physics_frame
	_vortex_shots.clear()
	get_tree().node_added.connect(_collect_shot)
	var aim := AimContext.new(_player.global_position + Vector3.UP, -_player.global_basis.z)
	_check(abilities.begin_ability(&"r", aim), "Inferno Vortex starts")
	var lived := 0.0
	for _step in range(18):
		await get_tree().physics_frame
		lived += get_physics_process_delta_time()
	var vortex := _players_of(&"fire/vortex")
	_check(vortex.size() == 1, "the vortex draws one tornado")
	if vortex.size() == 1:
		var radius := vortex[0].body_extent().x * 0.5
		_check(absf(radius - 2.2) <= 0.22, "the tornado is the contact sphere (%.2f m radius)" % radius)
	var definition := abilities.get_ability(&"r") as FlameSpinDefinition
	var shots_ok := not _vortex_shots.is_empty()
	for shot in _vortex_shots:
		if not is_instance_valid(shot):
			continue
		var bodies := shot.find_children("*", "VfxPlayer", true, false)
		var want := 2.0 * 0.24 * definition.projectile_scale
		if bodies.size() != 1 or absf((bodies[0] as VfxPlayer).body_extent().x - want) > want * 0.1:
			shots_ok = false
	_check(shots_ok, "every slung fireball is the recipe at its hitbox size (%d shots)" % _vortex_shots.size())
	get_tree().node_added.disconnect(_collect_shot)
	abilities.release_ability(&"r", aim)
	while not _players_of(&"fire/vortex").is_empty() and lived < 4.0:
		await get_tree().physics_frame
		lived += get_physics_process_delta_time()
	_check(lived <= definition.min_duration + 0.12, "the tornado ends with the spin (%.2f s, min spin %.2f s)" % [lived, definition.min_duration])

## Heat Vent: the flame ring is exactly the 3.6 m blast at any Heat (only its brightness grows), and
## the blast lands with the pose's release, not before.
func _test_heat_vent(heat: float) -> void:
	var abilities := _player.get_node("AbilityController") as AbilityController
	await get_tree().create_timer(2.0).timeout  # earlier burns and knockdowns are over
	abilities.reset_cooldowns()
	abilities.heat = abilities.get_element().heat_max * heat * 0.99
	var rival_health := HealthComponent.find_on(_rival)
	rival_health.current_health = rival_health.maximum_health
	_rival.global_position = _player.global_position + _player.global_basis.x * 2.0
	await get_tree().physics_frame
	var label := "Heat Vent at %d%% heat" % int(heat * 100.0)
	var before := rival_health.current_health
	var definition := abilities.get_ability(&"f")
	_check(definition.impact_delay() > 0.1, "Heat Vent waits for the release pose (%.2f s)" % definition.impact_delay())
	_check(abilities.begin_ability(&"f", AimContext.new(_player.global_position + Vector3.UP, -_player.global_basis.z)), "%s casts" % label)
	var lived := 0.0
	var hit_at := -1.0
	var ring: Array[VfxPlayer] = []
	var widest := 0.0
	while lived < 1.0:
		await get_tree().physics_frame
		lived += get_physics_process_delta_time()
		if hit_at < 0.0 and rival_health.current_health < before:
			hit_at = lived
		if ring.is_empty():
			ring = _players_of(&"fire/heat_vent")
		if not ring.is_empty() and is_instance_valid(ring[0]):
			widest = maxf(widest, ring[0].body_extent().x * 0.5)
	_check(hit_at > 0.0 and hit_at >= definition.impact_delay() - 0.02, "%s lands with the release (hit at %.2f s, release %.2f s)" % [label, hit_at, definition.impact_delay()])
	_check(ring.size() == 1, "%s draws the flame ring" % label)
	_check(absf(widest - 3.6) <= 0.36, "%s ring runs out to the 3.6 m blast (%.2f m radius)" % [label, widest])

## Kindle: after the warm-up the forearm flames burn for the whole buff and go with it.
func _test_kindle() -> void:
	var abilities := _player.get_node("AbilityController") as AbilityController
	await get_tree().create_timer(0.5).timeout
	abilities.reset_cooldowns()
	abilities.heat = 0.0
	var definition := abilities.get_ability(&"c") as KindleDefinition
	_check(abilities.begin_ability(&"c", AimContext.new(_player.global_position + Vector3.UP, -_player.global_basis.z)), "Kindle casts")
	await get_tree().create_timer(definition.warmup_seconds + 0.3).timeout
	var buff := _players_of(&"fire/kindle_buff")
	_check(buff.size() == 2, "Kindle burns on both forearms during the buff (%d)" % buff.size())
	var on_hands := true
	for player in buff:
		var socket := player.get_parent()
		on_hands = on_hands and (socket == VfxSockets.resolve(_player, &"hand_l") or socket == VfxSockets.resolve(_player, &"hand_r"))
	_check(on_hands, "Kindle's flames ride the hands")
	var left := definition.buff_seconds - 0.3
	while left > 0.0 and abilities.heat_free:
		await get_tree().physics_frame
		left -= get_physics_process_delta_time()
	var after := 0.0
	while not _players_of(&"fire/kindle_buff").is_empty() and after < 2.0:
		await get_tree().physics_frame
		after += get_physics_process_delta_time()
	_check(not abilities.heat_free and after <= 0.3, "Kindle's flames go with the buff (%.2f s after)" % after)

func _held_orb() -> VfxPlayer:
	for id: StringName in [&"fire/orb_charge", &"fire/orb_charge_full"]:
		var found := _players_of(id)
		if not found.is_empty():
			return found[0]
	return null

## Blazing Orb: the orb grows between the hands, is thrown at the size it was held, and a full
## charge explodes exactly as wide as its 3 m blast (a partial charge doesn't explode at all).
func _test_orb(full: bool) -> void:
	var abilities := _player.get_node("AbilityController") as AbilityController
	await get_tree().create_timer(1.0).timeout
	abilities.reset_cooldowns()
	abilities.heat = 0.0
	var definition := abilities.get_ability(&"rmb") as ChargeShotDefinition
	var forward := -_player.global_basis.z
	_rival.global_position = _player.global_position + forward * 7.0
	(HealthComponent.find_on(_rival)).reset_to_full()
	await get_tree().physics_frame
	var label := "full Blazing Orb" if full else "quick Blazing Orb"
	var origin := _player.global_position + Vector3.UP * 1.2
	var aim := AimContext.new(origin, forward)
	aim.target_position = _rival.global_position + Vector3.UP
	aim.has_target_position = true
	_vortex_shots.clear()
	_check(abilities.begin_ability(&"rmb", aim), "%s starts" % label)
	var hold := definition.charge_seconds + 0.15 if full else 0.1
	var lived := 0.0
	var worst_gap := 0.0
	var held_size := 0.0
	while lived < hold:
		await get_tree().physics_frame
		lived += get_physics_process_delta_time()
		var orb := _held_orb()
		if orb == null:
			worst_gap = INF
			continue
		var hands := (VfxSockets.position_of(_player, &"hand_l") + VfxSockets.position_of(_player, &"hand_r")) * 0.5
		worst_gap = maxf(worst_gap, orb.global_position.distance_to(hands))
		held_size = orb.body_extent().x
	_check(worst_gap <= 0.15, "%s is held between the hands (worst %.2f m off)" % [label, worst_gap])
	get_tree().node_added.connect(_collect_shot)
	abilities.release_ability(&"rmb", aim)
	await get_tree().physics_frame
	get_tree().node_added.disconnect(_collect_shot)
	var thrown := 0.0
	for shot in _vortex_shots:
		if is_instance_valid(shot):
			for node in shot.find_children("*", "VfxPlayer", true, false):
				thrown = (node as VfxPlayer).body_extent().x
	_check(thrown > 0.0 and absf(held_size - thrown) <= thrown * 0.1, "%s flies at the size it was held (held %.2f m, thrown %.2f m)" % [label, held_size, thrown])
	var widest := 0.0
	var waited := 0.0
	while waited < 1.2:
		await get_tree().physics_frame
		waited += get_physics_process_delta_time()
		for blast in _players_of(&"fire/orb_explosion"):
			widest = maxf(widest, blast.body_extent().x * 0.5)
	var want := definition.full_explosion_radius if full else 0.0
	_check(absf(widest - want) <= maxf(want * 0.1, 0.01), "%s explosion is the %.1f m blast (%.2f m radius)" % [label, want, widest])

## Crucible: one continuous wall of fire whose radius is the gameplay ring's as it closes from 9 m
## to 2.5 m, no drawn sprite cards, and the eruption at the end.
func _test_crucible() -> void:
	var abilities := _player.get_node("AbilityController") as AbilityController
	await get_tree().create_timer(1.0).timeout
	_rival.global_position = _player.global_position + _player.global_basis.x * 20.0
	await get_tree().physics_frame
	var ult := abilities.get_ability(AbilityController.ULTIMATE_ID) as UltimateDefinition
	abilities.set_ultimate_charge(AbilityController.ULTIMATE_MAX)
	_check(abilities.begin_ability(AbilityController.ULTIMATE_ID, AimContext.new(_player.global_position + Vector3.UP, -_player.global_basis.z)), "Crucible casts")
	var ring: Node3D = null
	var lived := 0.0
	while ring == null and lived < 3.0:
		await get_tree().physics_frame
		lived += get_physics_process_delta_time()
		for node in get_tree().get_nodes_in_group(&"danger_zone"):
			if node.get_script() != null and node.has_method("_raise_flames"):
				ring = node as Node3D
	_check(ring != null, "Crucible raises its ring")
	if ring == null:
		return
	var since := 0.0
	var waited := 0.0
	while waited < ult.ult_windup + 0.05:
		await get_tree().physics_frame
		waited += get_physics_process_delta_time()
	var erupted := false
	for mark: float in [1.0, 3.0, 5.5]:
		while since < mark:
			await get_tree().physics_frame
			since += get_physics_process_delta_time()
		var walls := _players_of(&"fire/crucible_wall")
		var gameplay := float(ring.get("danger_radius"))
		var drawn := walls[0].body_extent().x * 0.5 if walls.size() == 1 else 0.0
		_check(walls.size() == 1 and absf(drawn - gameplay) <= gameplay * 0.1,
				"Crucible wall is the ring at %.1f s (drawn %.2f m, ring %.2f m)" % [mark, drawn, gameplay])
		_check(ring.find_children("*", "Sprite3D", true, false).is_empty(), "Crucible draws no sprite cards at %.1f s" % mark)
	while since < ult.ult_duration + 0.5:
		await get_tree().physics_frame
		since += get_physics_process_delta_time()
		erupted = erupted or not _players_of(&"fire/crucible_erupt").is_empty()
	_check(erupted, "Crucible erupts with fire/crucible_erupt")

## Fire's passives: hand flames follow Heat (faint when cold, full when hot), the overheat blast
## ring is its 4 m hit radius, and a burning fighter carries flames that go out with the burn.
func _test_passives() -> void:
	var abilities := _player.get_node("AbilityController") as AbilityController
	await get_tree().create_timer(1.0).timeout
	var aura := _player.get_node_or_null("HeatAura") as HeatAura
	_check(aura != null, "Fire carries a heat aura")
	if aura == null:
		return
	abilities.heat = 0.0
	await get_tree().create_timer(1.0).timeout
	var flames := _own_flames()
	_check(flames.size() == 2 and _max_intensity(flames) <= 0.2, "cold: the hand flames are faint (%d, %.2f)" % [flames.size(), _max_intensity(flames)])
	abilities.add_heat(abilities.get_element().heat_max * 0.99)  # resets the decay delay, as casting does
	await get_tree().create_timer(1.0).timeout
	flames = _own_flames()
	var hottest := 1.0
	for flame in flames:
		hottest = minf(hottest, flame.get_intensity())
	_check(flames.size() == 2 and hottest >= 0.9, "hot: the hand flames burn full (%.2f)" % hottest)
	abilities.add_heat(abilities.get_element().heat_max)
	_check(abilities.is_overheated(), "overheats")
	var widest := 0.0
	var lived := 0.0
	while lived < 0.6:
		await get_tree().physics_frame
		lived += get_physics_process_delta_time()
		for blast in _players_of(&"fire/overheat"):
			widest = maxf(widest, blast.body_extent().x * 0.5)
	var radius := abilities.get_element().overheat_blast_radius
	_check(absf(widest - radius) <= radius * 0.1, "the overheat blast ring is its %.1f m hit (%.2f m)" % [radius, widest])
	await get_tree().create_timer(abilities.get_element().overheat_seconds + 0.5).timeout
	var status := StatusEffects.for_target(_rival)
	status.apply_burn(null, 1.0, 0.0, 0.25)
	await get_tree().create_timer(0.3).timeout
	_check(not _players_of(&"fire/burn_status").is_empty(), "a burning fighter is alight")
	await get_tree().create_timer(1.3).timeout
	_check(_players_of(&"fire/burn_status").is_empty(), "the flames go out with the burn")

func _max_intensity(players: Array[VfxPlayer]) -> float:
	var most := 0.0
	for player in players:
		most = maxf(most, player.get_intensity())
	return most
