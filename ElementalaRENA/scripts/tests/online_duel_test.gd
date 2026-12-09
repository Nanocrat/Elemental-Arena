extends Node
## Two-process online check. Run one instance with `-- --role=host` and one with
## `-- --role=client` (see tools/run_online_test.sh). Covers: connecting, the lobby,
## both peers loading the duel with matching fighters, movement streaming, cast mirroring,
## host-side damage reaching the client, and knockback forwarded to the fighter's owner.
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
	_check(Network.host(PORT) == OK, "host opens port %d" % PORT)
	_check(await _wait_until(func() -> bool: return Network.players.size() == 2), "client joins the lobby")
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
	# Wait for the client to finish its own checks and disconnect.
	await _wait_until(func() -> bool: return Network.players.size() < 2 or not Network.is_online())

func _run_client() -> void:
	MatchSettings.player_element = 0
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
	await _seconds(0.3)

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
