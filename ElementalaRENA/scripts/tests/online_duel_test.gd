extends Node
## Two-process online check. Run one instance with `-- --role=host` and one with
## `-- --role=client` (see tools/run_online_test.sh). Covers: connecting, the lobby,
## both peers loading the duel with matching fighters, movement streaming, cast mirroring,
## host-side damage reaching the client, and knockback forwarded to the fighter's owner; then, in
## the rematch, the client switches to Shadow: Grasping Dark's Dread and root land on the host and
## show on the client, and the Shadow Double swap's mist blinds the host's fighter.
## The driver lives under the scene root so it survives the switch into the duel scene.

const PORT: int = 7791
const TIMEOUT: float = 25.0

var _role: String = "host"
var _failures: int = 0

func _ready() -> void:
	if get_parent() != get_tree().root or name != "OnlineDuelDriver":
		# Launcher: hand off to a driver that outlives the scene change.
		var driver := Node.new()
		driver.name = "OnlineDuelDriver"
		driver.set_script(get_script())
		get_tree().root.add_child.call_deferred(driver)
		return
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--role="):
			_role = argument.trim_prefix("--role=")
	_run.call_deferred()

func _run() -> void:
	MatchSettings.player_element = 0
	MatchSettings.map_index = 1
	MatchSettings.rounds_to_win = 2
	Network.skip_countdown = true
	if _role == "host":
		await _run_host()
	else:
		await _run_client()
	print("[%s] online duel test %s." % [_role, "passed" if _failures == 0 else "FAILED (%d)" % _failures])
	Network.leave()
	get_tree().quit(0 if _failures == 0 else 1)

func _run_host() -> void:
	MatchSettings.player_name = "HostTester"
	_check(Network.host(PORT) == OK, "host opens port %d" % PORT)
	_check(await _wait_until(func() -> bool: return Network.players.size() == 2), "client joins the lobby")
	var client_id := Network.get_peer_ids()[1]
	_check(await _wait_until(func() -> bool: return Network.get_player_name(client_id) == "ClientTester"), "the client's name reaches the host's lobby")
	_check(Network.can_start(), "host can start with two players")
	await _seconds(0.3)
	Network.start_match()
	var duel := await _wait_for_duel()
	if duel == null:
		return
	var me := duel.local_fighter
	var them := duel.remote_fighter
	_check(me.name == "Fighter_1" and not me.net_puppet, "host drives Fighter_1")
	_check(them.net_puppet, "client's fighter is a puppet on the host")
	_check(await _wait_until(func() -> bool: return them.get_node("NetSync").states_received > 10), "host receives the client's movement stream")
	# Both walk to the middle so they're in range of each other.
	me.global_position = Vector3(0.0, 0.1, 3.0)
	_check(await _wait_until(func() -> bool: return them.global_position.distance_to(Vector3(0.0, 0.1, -3.0)) < 1.0), "client's teleport shows up on the host")
	var my_health := HealthComponent.find_on(me)
	_check(await _wait_until(func() -> bool: return them.get_node("NetSync").casts_received > 0), "client's cast is mirrored on the host")
	_check(await _wait_until(func() -> bool: return my_health.current_health < my_health.maximum_health), "client's fireball damages the host (resolved on the host)")
	_check(them.get_node("NetSync").hits_reported > 0, "the client's own machine decided that hit and reported it")
	await _seconds(0.5)
	var their_health := HealthComponent.find_on(them)
	var cast := _cast_at(me, them)
	_check(cast, "host casts a fireball at the client")
	_check(await _wait_until(func() -> bool: return their_health.current_health < their_health.maximum_health), "host's fireball damages the client's fighter")
	await _seconds(0.4)
	# Statuses and poses the host applies must show on the client.
	StatusEffects.for_target(them).apply_freeze(1.2)
	me.apply_knockdown(1.5)
	# Rematch needs both votes.
	await _seconds(2.0)
	Network.request_rematch()
	_check(await _wait_for_rematch(duel), "both rematch votes restart the duel")
	await _host_shadow_phase()
	await _host_stone_phase()
	await _host_steel_phase()
	# Wait for the client to finish its own checks and disconnect.
	await _wait_until(func() -> bool: return Network.players.size() < 2 or not Network.is_online())

func _run_client() -> void:
	MatchSettings.player_element = 0
	MatchSettings.player_name = "ClientTester"
	var connected := false
	for attempt in range(20):
		if Network.join("127.0.0.1", PORT) == OK and await _wait_until(func() -> bool: return Network.players.size() == 2, 2.0):
			connected = true
			break
		await _seconds(0.5)
	_check(connected, "client connects and sees both players")
	var duel := await _wait_for_duel()
	if duel == null:
		return
	var me := duel.local_fighter
	var them := duel.remote_fighter
	_check(me.name != "Fighter_1" and them.name == "Fighter_1", "client drives its own fighter, host's is Fighter_1")
	_check(them.net_puppet and not me.net_puppet, "host's fighter is a puppet on the client")
	_check(Network.get_player_name(1) == "HostTester", "the host's name reaches the client")
	var tags := duel.find_children("*", "NameTags", true, false)
	_check(not tags.is_empty() and ((tags[0] as NameTags).entries.size() == 1) and String((tags[0] as NameTags).entries[0][1]) == "HostTester",
		"the host's name floats over their fighter")
	var model_scene := (them.get_node("VisualRig") as PlayerAnimationController).element_models.get(&"fire") as PackedScene
	_check(model_scene != null and model_scene.resource_path.contains("_rival_"), "the enemy wears the recoloured rival model")
	me.global_position = Vector3(0.0, 0.1, -3.0)
	_check(await _wait_until(func() -> bool: return them.global_position.distance_to(Vector3(0.0, 0.1, 3.0)) < 1.0), "host's teleport shows up on the client")
	var their_health := HealthComponent.find_on(them)
	var my_health := HealthComponent.find_on(me)
	_check(_cast_at(me, them), "client casts a fireball at the host")
	_check(await _wait_until(func() -> bool: return their_health.current_health < their_health.maximum_health), "host's health drop reaches the client")
	_check(await _wait_until(func() -> bool: return my_health.current_health < my_health.maximum_health), "client takes damage from the host's fireball")
	_check(await _wait_until(func() -> bool: return me.get_node("NetSync").hits_received > 0), "host forwards the knockback to the client")
	_check(await _wait_until(func() -> bool:
		var status := me.get_node_or_null("StatusEffects") as StatusEffects
		return status != null and status.burning), "the host's Fire burn shows on the client's fighter")
	_check(await _wait_until(func() -> bool:
		var status := me.get_node_or_null("StatusEffects") as StatusEffects
		return status != null and status.frozen_left > 0.0 and me.is_staggered()), "a freeze the host applies locks the client's own fighter")
	_check(await _wait_until(func() -> bool: return them.is_knocked_down()), "the host's knockdown shows on its puppet")
	await _seconds(0.5)
	Network.request_rematch()
	_check(await _wait_for_rematch(duel), "rematch restarts on the client too")
	await _client_shadow_phase()
	await _client_stone_phase()
	await _client_steel_phase()
	await _seconds(0.3)

## Rematch duel: the client plays Shadow against the host's fighter.
func _host_shadow_phase() -> void:
	var duel := get_tree().current_scene as OnlineDuel
	duel.local_fighter.get_node("PlayerInput").set_process(false)
	var me := duel.local_fighter
	var them := duel.remote_fighter
	me.global_position = Vector3(0.0, 0.1, 3.0)
	var their_abilities := them.get_node("AbilityController") as AbilityController
	_check(await _wait_until(func() -> bool: return their_abilities.get_element() != null and their_abilities.get_element().element_id == &"shadow"),
		"the client's switch to Shadow reaches the host")
	var status := StatusEffects.for_target(me)
	_check(await _wait_until(func() -> bool: return status.dread_stacks >= 1 and me.is_slowed()), "the client's Grasping Dark adds Dread and roots the host's fighter")
	_check(await _wait_until(func() -> bool: return StatusEffects.is_blind(me)), "the client's Shadow Double mist blinds the host's fighter")
	await _seconds(1.0)

func _client_shadow_phase() -> void:
	var duel := get_tree().current_scene as OnlineDuel
	duel.local_fighter.get_node("PlayerInput").set_process(false)
	var me := duel.local_fighter
	var them := duel.remote_fighter
	(me.get_node("PlayerInput") as PlayerInput).select_element(5)
	me.global_position = Vector3(0.0, 0.1, -3.0)
	_check(await _wait_until(func() -> bool: return them.global_position.distance_to(Vector3(0.0, 0.1, 3.0)) < 1.0), "the host's fighter is in place")
	await _seconds(0.5)
	var abilities := me.get_node("AbilityController") as AbilityController
	_check(abilities.begin_ability(&"r", _ground_aim(me, them.global_position)), "client casts Grasping Dark on the host")
	_check(await _wait_until(func() -> bool:
		var status := them.get_node_or_null("StatusEffects") as StatusEffects
		return status != null and status.dread_stacks >= 1), "the host's Dread count shows on the client")
	_check(await _wait_until(func() -> bool: return abilities.gauge > 0.0), "the client's Umbra fills from damage the host resolved")
	await _seconds(1.2)
	var spot := them.global_position + Vector3(0.0, 0.0, -1.6)
	_check(abilities.begin_ability(&"c", _ground_aim(me, spot)), "client summons its Shadow Double by the host")
	await _seconds(0.3)
	_check(abilities.begin_ability(&"c", _ground_aim(me, spot)), "client swaps into the double")
	await get_tree().physics_frame
	_check(Vector2(me.global_position.x - spot.x, me.global_position.z - spot.z).length() < 1.0, "the client rises where its double stood")
	await _seconds(2.0)

## The host (as Earth) raises a Stone Wall and smashes it: the wall must appear and break on the
## client too (deterministic stone names + Network.broadcast_smash).
func _host_stone_phase() -> void:
	var duel := get_tree().current_scene as OnlineDuel
	var me := duel.local_fighter
	(me.get_node("PlayerInput") as PlayerInput).select_element(2)
	await _seconds(0.5)
	var abilities := me.get_node("AbilityController") as AbilityController
	abilities.reset_cooldowns()
	_check(abilities.begin_ability(&"q", _ground_aim(me, me.global_position + Vector3(6.0, 0.0, 0.0))), "host raises a Stone Wall")
	var wall := duel.get_node_or_null(^"StoneWall_Fighter_1_1") as Node3D
	_check(wall != null, "the wall has its network name")
	await _seconds(1.5)
	StoneWall.smash(wall, null)
	await _seconds(1.0)

func _client_stone_phase() -> void:
	var duel := get_tree().current_scene as OnlineDuel
	_check(await _wait_until(func() -> bool: return duel.get_node_or_null(^"StoneWall_Fighter_1_1") != null), "the host's Stone Wall appears on the client under the same name")
	_check(await _wait_until(func() -> bool:
		var wall := duel.get_node_or_null(^"StoneWall_Fighter_1_1")
		return wall == null or wall.is_queued_for_deletion()), "the host smashing it breaks it on the client too")

## The host (as Steel) swings its greatsword: the client's puppet must draw it too, then sheathe it.
func _host_steel_phase() -> void:
	var duel := get_tree().current_scene as OnlineDuel
	var me := duel.local_fighter
	(me.get_node("PlayerInput") as PlayerInput).select_element(6)
	await _seconds(1.0)
	var combo := me.get_node("BasicAttackComboController") as BasicAttackComboController
	_check(combo.request_attack(), "host swings Steel's greatsword")
	await _seconds(3.0)

func _client_steel_phase() -> void:
	var duel := get_tree().current_scene as OnlineDuel
	var them := duel.remote_fighter
	var rig := them.get_node("VisualRig") as PlayerAnimationController
	var sword := them.get_node("SteelGreatsword") as SteelGreatsword
	_check(await _wait_until(func() -> bool: return rig.get_model_element() == &"steel"), "the host's switch to Steel shows on the client")
	_check(await _wait_until(func() -> bool: return sword.is_drawn()), "the host's greatsword swing draws the sword on the client's puppet")
	_check(await _wait_until(func() -> bool: return not sword.is_drawn()), "and it goes back on the puppet's back after")

func _ground_aim(caster: Node3D, point: Vector3) -> AimContext:
	var origin := caster.global_position + Vector3.UP * 1.3
	var aim := AimContext.new(origin, (point - origin).normalized())
	aim.target_position = point
	aim.has_target_position = true
	return aim

func _wait_for_rematch(old_duel: OnlineDuel) -> bool:
	var old_id := old_duel.get_instance_id()
	return await _wait_until(func() -> bool:
		var scene := get_tree().current_scene as OnlineDuel
		if scene == null or scene.get_instance_id() == old_id or scene.match_node == null:
			return false
		return scene.match_node.state == ArenaMatch.State.FIGHTING)

func _cast_at(caster: CharacterMovement, target: CharacterMovement) -> bool:
	var origin := caster.global_position + Vector3.UP * 1.3
	var aim := AimContext.new(origin, (target.global_position + Vector3.UP * 1.0 - origin).normalized())
	var abilities := caster.get_node("AbilityController") as AbilityController
	return abilities.begin_ability(&"fire_basic_1", aim)

func _wait_for_duel() -> OnlineDuel:
	var found := await _wait_until(func() -> bool:
		var scene := get_tree().current_scene as OnlineDuel
		return scene != null and scene.match_node != null and scene.match_node.state == ArenaMatch.State.FIGHTING)
	_check(found, "duel scene loads with both fighters")
	if not found:
		return null
	var duel := get_tree().current_scene as OnlineDuel
	# The test drives the fighters directly; keep keyboard input out of it.
	duel.local_fighter.get_node("PlayerInput").set_process(false)
	return duel

func _wait_until(condition: Callable, timeout: float = TIMEOUT) -> bool:
	var left := timeout
	while left > 0.0:
		if condition.call():
			return true
		await get_tree().process_frame
		left -= get_process_delta_time()
	return bool(condition.call())

func _seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

func _check(condition: bool, label: String) -> void:
	if condition:
		print("[%s] ok   %s" % [_role, label])
	else:
		_failures += 1
		print("[%s] FAIL %s" % [_role, label])
