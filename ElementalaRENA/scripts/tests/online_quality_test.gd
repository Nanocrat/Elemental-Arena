extends Node
## Multi-process checks for the online quality fixes (Documentation/10 - Plans and Specs/specs/2026-12-22-online-quality-plan.md).
## Run with tools/run_online_quality_test.sh: one `--role=host` and N-1 `--role=client<n>`. Modes:
##  trust     what one peer may do to another: smash, push, hit reports, replayed casts (2 players)
##  damage    a client's hit does the same damage as the host's; damage stats reach the client (2)
##  guard     Boulder Shield, armour and juggle with three or four players (3)
##  status    a client's Water chill and Typhoon work like the host's (2)
##  charge    ultimate charge of every player survives into the next round (3)
##  loadleave a player quits while the next round loads (2); with 4 players (2 vs 2) both enemies do
##  countdown a player quits during the next round's countdown (2)
##  hung      a connected player never finishes loading (2)
##  smooth    not a check: prints how far and how smoothly a puppet follows its owner (2), for the lag test
##  hostleft  the host quits mid-fight (2); hostleft_end: on the end screen (2)

const PORT: int = 7797
const TIMEOUT: float = 30.0

var _role: String = "host"
var _mode: String = "trust"
var _players: int = 2
## Where clients connect (through tools/net_lag_proxy.py in the lag test).
var _join_port: int = PORT
var _failures: int = 0
var _earth: ElementDefinition
## Barriers reached and values shared between the processes (this node has the same path in each).
var _arrived: Dictionary = {}
var _shared: Dictionary = {}

func _ready() -> void:
	if get_parent() != get_tree().root or name != "OnlineQualityDriver":
		var driver := Node.new()
		driver.name = "OnlineQualityDriver"
		driver.set_script(get_script())
		get_tree().root.add_child.call_deferred(driver)
		return
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--role="):
			_role = argument.trim_prefix("--role=")
		elif argument.begins_with("--mode="):
			_mode = argument.trim_prefix("--mode=")
		elif argument.begins_with("--players="):
			_players = int(argument.trim_prefix("--players="))
		elif argument.begins_with("--join-port="):
			_join_port = int(argument.trim_prefix("--join-port="))
	_run.call_deferred()

func _run() -> void:
	RetiredKits.use()   # the rules under test (guards, catches, areas) are measured with the kits they were written against
	# No kit holds a guard since D89; the guard rules still stand, so Earth gets Boulder Shield back here.
	_earth = load("res://resources/elements/earth.tres") as ElementDefinition
	for index in range(_earth.abilities.size()):
		if _earth.abilities[index].ability_id == &"rmb":
			_earth.abilities[index] = load("res://resources/abilities/earth/earth_boulder_shield.tres") as AbilityDefinition
	MatchSettings.player_element = 0
	MatchSettings.map_index = 1
	MatchSettings.rounds_to_win = 2
	Network.skip_countdown = true
	Network.set("round_ready_timeout", 5.0)
	var duel := await _connect_and_start()
	if duel != null:
		match _mode:
			"trust":
				await _check_trust(duel)
			"damage":
				await _check_damage(duel)
			"guard":
				await _check_guard(duel)
			"status":
				await _check_status(duel)
			"charge":
				await _check_charge(duel)
			"loadleave":
				await _check_loadleave(duel)
			"smooth":
				await _measure_smoothness(duel)
			"countdown":
				await _check_countdown(duel)
			"hung":
				await _check_hung(duel)
			"hostleft", "hostleft_end":
				await _check_host_left(duel)
	print("[%s] online quality test (%s) %s." % [_role, _mode, "passed" if _failures == 0 else "FAILED (%d)" % _failures])
	if _is_host() and Network.is_online():
		await _wait_until(func() -> bool: return Network.players.size() <= 1, 8.0)
	else:
		await _seconds(0.5)
	Network.leave()
	get_tree().quit(0 if _failures == 0 else 1)

func _connect_and_start() -> OnlineDuel:
	if _is_host():
		_check(Network.host(PORT) == OK, "host opens port %d" % PORT)
		if _players > 2:
			Network.set_mode(MatchSettings.GameMode.TEAMS_2V2 if _players == 4 else MatchSettings.GameMode.FFA)
		_check(await _wait_until(func() -> bool: return Network.players.size() == _players), "%d players join" % _players)
		await _seconds(0.3)
		Network.start_match()
	else:
		var connected := false
		for attempt in range(30):
			if Network.join("127.0.0.1", _join_port) == OK and await _wait_until(func() -> bool: return Network.players.has(multiplayer.get_unique_id()), 2.0):
				connected = true
				break
			await _seconds(0.5)
		_check(connected, "client connects")
	return await _wait_for_duel(null)

# --- What a peer may do to another ------------------------------------------------------

func _check_trust(duel: OnlineDuel) -> void:
	var me := duel.local_fighter
	var them := duel.remote_fighter
	var sync := me.get_node("NetSync") as NetworkFighterSync
	var their_sync := them.get_node("NetSync") as NetworkFighterSync
	var my_health := HealthComponent.find_on(me)
	_place_facing(duel)
	(me.get_node("PlayerInput") as PlayerInput).select_element(2)   # Earth: no burns to blur the numbers
	await _step("placed")
	await _seconds(0.5)

	# Smash: only breakable stone may be broken, and only the sender's own fighter gets hurt by it.
	if _is_host():
		var prop := Node3D.new()
		prop.name = "NotStone"
		duel.add_child(prop)
		var wall := StaticBody3D.new()
		wall.name = "RealStone"
		wall.add_to_group(StoneWall.BREAKABLE_GROUP)
		duel.add_child(wall)
	await _step("smash_ready")
	if not _is_host():
		Network._smash_rpc.rpc_id(1, NodePath("NotStone"), NodePath(""))
		Network._smash_rpc.rpc_id(1, NodePath("RealStone"), duel.get_path_to(them))
	await _step("smash_sent")
	await _seconds(0.3)
	if _is_host():
		_check(duel.get_node_or_null(^"NotStone") != null, "a peer can't delete a node that isn't breakable stone")
		_check(duel.get_node_or_null(^"RealStone") == null, "a peer can still smash real stone")
		_check(is_equal_approx(my_health.current_health, my_health.maximum_health), "a peer can't slam someone else's fighter through it (%.0f HP)" % my_health.current_health)
	await _step("smash_done")

	# Push: absurd or broken values are cut to what the game's moves can do.
	var watch := _watch_fighter(me)
	await _step("push_ready")
	if not _is_host():
		their_sync._hit.rpc_id(1, Vector3(900.0, 900.0, 0.0), 60.0, 60.0)
	await _step("push_sent")
	await _seconds(0.4)
	if _is_host():
		_check(watch["speed"] > 1.0 and watch["speed"] <= 70.0, "a push from a peer lands, within the game's limits (%.0f m/s)" % watch["speed"])
		_check(watch["stun"] > 0.0 and watch["stun"] <= 4.0, "its stun is limited (%.1f s)" % watch["stun"])
		_check(me._knockdown_duration > 0.0 and me._knockdown_duration <= 4.0, "its knockdown is limited (%.1f s)" % me._knockdown_duration)
	await _step("push_done")
	if not _is_host() and not OS.get_cmdline_user_args().has("--no-nan-push"):   # it wrecks a build without the check
		their_sync._hit.rpc_id(1, Vector3(NAN, 0.0, 0.0), 0.1, 0.0)
	await _step("nan_push_sent")
	await _seconds(0.2)
	if _is_host():
		_check(me.velocity.is_finite() and me.global_position.is_finite(), "a push that isn't a number is ignored")
	# The movement stream and casts: a fighter never goes to a place that isn't a number.
	var casts := their_sync.casts_received
	var state_ok := [true]
	if not _is_host():
		sync._state.rpc_id(1, Vector3(NAN, 0.0, 0.0), 0.0, Vector3.ZERO, 1, 0.0)
		sync._state.rpc_id(1, me.global_position, NAN, Vector3.ZERO, 1, 0.0)
		sync._state.rpc_id(1, me.global_position, 0.0, Vector3(0.0, INF, 0.0), 1, 0.0)
		sync._cast.rpc_id(1, &"q", me.global_position, Vector3(NAN, 0.0, 0.0), Vector3.ZERO, false)
	else:
		for tick in range(40):
			await get_tree().physics_frame
			state_ok[0] = state_ok[0] and them.global_transform.is_finite() and them.velocity.is_finite()
	await _step("nan_state_sent")
	if _is_host():
		_check(state_ok[0], "a position, turn or speed that isn't a number is ignored")
		_check(their_sync.casts_received == casts, "so is a cast aimed at one")
	_calm(me)
	_place_facing(duel)
	await _step("push_over")
	await _seconds(0.4)

	# Hit reports.
	if not _is_host():
		sync._report_hit.rpc_id(1, them.get_path(), NAN, Vector3.FORWARD, 0.0, 0.0, 0.0, Color.WHITE, 1.0, 0.0, 0.0, 0, 0.0)
	await _step("nan_hit_sent")
	await _seconds(0.3)
	if _is_host():
		_check(is_finite(my_health.current_health) and my_health.current_health == my_health.maximum_health, "a hit report that isn't a number is ignored (%s HP)" % my_health.current_health)
		if not is_finite(my_health.current_health):
			my_health.current_health = my_health.maximum_health
	watch = _watch_fighter(me)
	await _step("big_hit_ready")
	if not _is_host():
		sync._report_hit.rpc_id(1, them.get_path(), 5.0, Vector3.FORWARD, 900.0, 900.0, 60.0, Color.WHITE, 1.0, 60.0, 0.0, 0, 0.0)
	await _step("big_hit_sent")
	await _seconds(0.4)
	if _is_host():
		_check(watch["speed"] > 1.0 and watch["speed"] <= 70.0, "a reported hit's knockback is limited (%.0f m/s)" % watch["speed"])
	if _is_host():   # back on their feet first: a long combo can't freeze (Duelist.wear_out)
		await _wait_until(func() -> bool: return not me.is_launched() and me.is_grounded() and not me.is_knocked_down() and not me.is_staggered())
		await _seconds(1.2)
	await _step("freeze_ready")
	if not _is_host():
		sync._report_hit.rpc_id(1, them.get_path(), 5.0, Vector3.FORWARD, 0.0, 0.0, 0.0, Color.WHITE, 1.0, 0.0, 60.0, 0, 0.0)
	await _step("freeze_sent")
	await _seconds(0.3)
	if _is_host():
		_check(watch["stun"] <= 4.0 and StatusEffects.for_target(me).frozen_left > 0.0 and StatusEffects.for_target(me).frozen_left <= 4.0, "its stun and freeze are limited (%.1f s, %.1f s)" % [watch["stun"], StatusEffects.for_target(me).frozen_left])
		StatusEffects.for_target(me).shatter()
	_calm(me)
	_place_facing(duel)
	await _step("big_hit_over")
	await _seconds(0.4)
	if _is_host():
		my_health.reset_to_full()
		duel.match_node.state = ArenaMatch.State.ROUND_OVER
	await _step("round_closed")
	if not _is_host():
		_report_plain(sync, them, 5.0)
	await _step("late_hit_sent")
	await _seconds(0.3)
	if _is_host():
		_check(my_health.current_health == my_health.maximum_health, "hits don't count while no round is running")
		duel.match_node.state = ArenaMatch.State.FIGHTING
		my_health.reset_to_full()
		# Their fighter fell a moment ago: a trade still counts. Long ago: it doesn't.
		HealthComponent.find_on(them).current_health = 0.0
		their_sync.set("_fell_msec", GameClock.now_msec() - 200)
	await _step("trade_ready")
	if not _is_host():
		_report_plain(sync, them, 5.0)
	await _step("trade_sent")
	await _seconds(0.3)
	if _is_host():
		_check(my_health.current_health < my_health.maximum_health, "a fallen attacker's hit already on its way still counts (trade)")
		my_health.reset_to_full()
		their_sync.set("_fell_msec", GameClock.now_msec() - 60000)
	await _step("dead_ready")
	if not _is_host():
		_report_plain(sync, them, 5.0)
	await _step("dead_sent")
	await _seconds(0.3)
	if _is_host():
		_check(my_health.current_health == my_health.maximum_health, "a fighter that fell long ago can't hit")
		my_health.reset_to_full()
		HealthComponent.find_on(them).current_health = 100.0
	await _step("dead_done")

	# Suspicious casts and hit rates are only logged: they still count.
	var flags: Variant = Network.get("suspicions")
	if _is_host():
		_check(flags is Dictionary and (flags as Dictionary).is_empty(), "nothing was logged as suspicious so far (%s)" % [flags])
	await _step("rate_ready")
	if not _is_host():
		for index in range(60):
			_report_plain(sync, them, 0.1)
	await _step("rate_sent")
	await _seconds(0.3)
	if _is_host():
		_check(my_health.maximum_health - my_health.current_health > 4.0, "a burst of 60 hit reports still counts (%.1f damage)" % (my_health.maximum_health - my_health.current_health))
		_check(str(flags).contains("hit rate"), "and is logged (%s)" % [flags])
		(them.get_node("AbilityController") as AbilityController).set_ultimate_charge(20.0)
	await _step("ult_ready")
	if not _is_host():
		sync._cast.rpc(&"x", me.global_position, Vector3.FORWARD, them.global_position, true)
	await _step("ult_sent")
	await _seconds(0.3)
	if _is_host():
		_check(str(flags).contains("ultimate"), "an ultimate cast without its charge is logged (%s)" % [flags])
		_check_limits()
	await _step("done")

## The limits on what a peer sends leave room above every move in the ability data.
func _check_limits() -> void:
	var push := 0.0
	var seconds := 0.0
	var folders: Array[String] = ["res://resources/elements/"]
	for element in DirAccess.get_directories_at("res://resources/abilities/"):
		folders.append("res://resources/abilities/%s/" % element)
	for folder in folders:
		for file in DirAccess.get_files_at(folder):
			if not file.ends_with(".tres"):
				continue
			var data := load(folder + file)
			for property in data.get_property_list():
				var key := String(property["name"])
				if int(property["type"]) != TYPE_FLOAT or not (int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE):
					continue
				if key.contains("knockback_force") or key.contains("knockup") or key.contains("_knockback") or key.ends_with("_force") or key in ["reel_speed", "push_speed", "pull_speed", "pull_strength", "shatter_launch", "contact_push"]:
					push = maxf(push, float(data.get(key)))
				elif key in ["hitstun_seconds", "auto_hitstun_seconds", "knockdown_seconds", "spike_knockdown_seconds", "freeze_seconds", "full_freeze_seconds", "static_stun_seconds", "pull_stun"]:
					seconds = maxf(seconds, float(data.get(key)))
	_check(push > 10.0 and push * 1.5 <= NetworkFighterSync.MAX_PUSH, "the push limit is well above the strongest move (%.0f of %.0f m/s)" % [push, NetworkFighterSync.MAX_PUSH])
	_check(seconds > 1.0 and seconds * 1.5 <= NetworkFighterSync.MAX_LOCK_SECONDS, "so is the stun limit (%.1f of %.1f s)" % [seconds, NetworkFighterSync.MAX_LOCK_SECONDS])

## Client: reports a plain hit straight to the host, past its own checks.
func _report_plain(sync: NetworkFighterSync, victim: Node3D, amount: float) -> void:
	sync._report_hit.rpc_id(1, victim.get_path(), amount, Vector3.FORWARD, 0.0, 0.0, 0.0, Color.WHITE, 0.0, 0.0, 0.0, 0, 0.0)

## Records the highest speed and stun `fighter` reaches over the next seconds.
func _watch_fighter(fighter: CharacterMovement) -> Dictionary:
	var seen := {"speed": 0.0, "stun": 0.0}
	_sample(fighter, seen)
	return seen

func _sample(fighter: CharacterMovement, seen: Dictionary) -> void:
	for tick in range(240):
		if not is_instance_valid(fighter):
			return
		seen["speed"] = maxf(seen["speed"], fighter.velocity.length())
		seen["stun"] = maxf(seen["stun"], fighter._stagger_left)
		await get_tree().physics_frame

# --- Equal damage -----------------------------------------------------------------------

func _check_damage(duel: OnlineDuel) -> void:
	var me := duel.local_fighter
	var them := duel.remote_fighter
	(me.get_node("PlayerInput") as PlayerInput).select_element(2)
	_place_facing(duel)
	me.face_direction(Vector3(0.0, 0.0, -1.0 if _is_host() else 1.0), 5.0)
	await _step("placed")
	await _seconds(0.8)
	# 1. Earth's Boulder Shield, up on each side in turn.
	var softened := 20.0 * 0.5 * (me.get_node("AbilityController") as AbilityController).get_element().damage_taken
	var facing := await _measure_guarded(duel, true, 1.0)
	_check(is_equal_approx(snappedf(facing, 0.01), snappedf(softened, 0.01)), "the host's guard softens a client's hit once (%.2f, expected %.2f)" % [facing, softened])
	var turned := await _measure_guarded(duel, true, -1.0)
	_check(is_equal_approx(snappedf(turned, 0.01), snappedf(softened, 0.01)), "and just the same when the client's camera looks away (%.2f)" % turned)
	var on_client := await _measure_guarded(duel, false, 1.0)
	_check(is_equal_approx(snappedf(on_client, 0.01), snappedf(softened, 0.01)), "a client's guard softens the host's hit as well (%.2f)" % on_client)

	# 2. Earth's armour on the host: the client's hit is reduced once.
	me.set_meta(&"armor_until", GameClock.now_msec() + 5000)   # both sides, so nobody's machine may count it twice
	await _step("armored")
	await _seconds(0.3)
	var armored_drop := await _measure(duel, true, 20.0)
	var taken := (me.get_node("AbilityController") as AbilityController).get_element().damage_taken
	_check(is_equal_approx(snappedf(armored_drop, 0.01), snappedf(20.0 * 0.8 * taken, 0.01)), "armour reduces a client's hit once (%.2f of 20)" % armored_drop)
	armored_drop = await _measure(duel, false, 20.0)
	_check(is_equal_approx(snappedf(armored_drop, 0.01), snappedf(20.0 * 0.8 * taken, 0.01)), "and the host's hit on an armoured client once (%.2f of 20)" % armored_drop)
	me.remove_meta(&"armor_until")
	await _step("unarmored")
	await _seconds(0.5)
	armored_drop = await _measure(duel, false, 20.0)
	_check(is_equal_approx(snappedf(armored_drop, 0.01), snappedf(20.0 * taken, 0.01)), "a client's armour ends when it runs out (%.2f of 20)" % armored_drop)

	# 3. Air's juggle on a launched host: the bonus is added once.
	(me.get_node("PlayerInput") as PlayerInput).select_element(3)
	await _step("air")
	await _seconds(0.5)
	if _is_host():
		me.apply_knockback(Vector3.UP * 16.0, 0.3)
		await _seconds(0.5)
	await _step("launched")
	var airtime: Array[float] = [0.0]
	if _is_host():
		HealthComponent.find_on(me).damaged.connect(func(_amount: float, _source: Node) -> void: airtime[0] = me.get_airtime(), CONNECT_ONE_SHOT)
	var juggle_drop := await _measure(duel, true, 20.0)
	if _is_host():
		taken = (me.get_node("AbilityController") as AbilityController).get_element().damage_taken
		var once := 20.0 * taken * (1.0 + minf(airtime[0], 2.0) * 0.25)
		_check(airtime[0] > 0.0 and absf(juggle_drop - once) < 0.2, "the juggle bonus is added once (%.2f, expected %.2f after %.2f s in the air)" % [juggle_drop, once, airtime[0]])
	await _step("landed")
	await _seconds(2.0)
	# The same the other way round: the host's Air on a launched client.
	if not _is_host():
		me.apply_knockback(Vector3.UP * 16.0, 0.3)
		await _seconds(0.5)
	await _step("client_launched")
	juggle_drop = await _measure(duel, false, 20.0)
	taken = (them.get_node("AbilityController") as AbilityController).get_element().damage_taken
	_check(juggle_drop > 20.0 * taken * 1.08 and juggle_drop < 20.0 * taken * 1.4, "the host's Air gets the juggle bonus on a launched client, once (%.2f, %.2f without it)" % [juggle_drop, 20.0 * taken])
	await _step("client_landed")
	await _seconds(2.0)

	# 4. Lightning: extra Static stacks an ability adds must count for a client too.
	(me.get_node("PlayerInput") as PlayerInput).select_element(4)
	_place_facing(duel)
	await _step("lightning")
	await _seconds(1.0)
	var client_stacks := await _measure_static(duel, true)
	var host_stacks := await _measure_static(duel, false)
	_check(host_stacks > 0 and client_stacks == host_stacks, "an ability's extra Static builds the same from a client (client's %d, host's %d stacks)" % [client_stacks, host_stacks])

	# 5. Damage stats: the client counts the same as the host.
	await _step("stats")
	await _seconds(0.5)
	var mine: Dictionary = {}
	for key in MatchSettings.match_stats:
		mine[key] = MatchSettings.match_stats[key]["damage"]
	_share.rpc("stats_%s" % _role, mine)
	await _step("stats_shared")
	var host_stats: Dictionary = _shared.get("stats_host", {})
	var client_stats: Dictionary = _shared.get("stats_client2", {})
	var same := host_stats.size() == 2 and client_stats.size() == 2
	for key in host_stats:
		same = same and absf(float(host_stats[key]) - float(client_stats.get(key, -99.0))) < 1.0
	_check(same, "both end screens show the same damage (host %s, client %s)" % [host_stats, client_stats])
	await _step("done")

## Damage a 20-damage hit does through a raised Boulder Shield, on the host's or the client's fighter.
## `look` turns the attacker's camera: 1 at the rival, -1 the other way.
func _measure_guarded(duel: OnlineDuel, on_host: bool, look: float) -> float:
	_measures += 1
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED   # aim through the middle of the screen, as in play
	var rig := duel.local_fighter.get_node("CameraRig") as ThirdPersonCamera
	rig._yaw = (0.0 if _is_host() else PI) + (PI if look < 0.0 and on_host != _is_host() else 0.0)
	await _seconds(0.3)
	var abilities := duel.local_fighter.get_node("AbilityController") as AbilityController
	if on_host == _is_host():
		var to_rival := (duel.remote_fighter.global_position - duel.local_fighter.global_position).normalized()
		_check(abilities.begin_ability(&"rmb", AimContext.new(duel.local_fighter.global_position + Vector3.UP, to_rival)), "%s raises %s" % [_role, abilities.get_ability(&"rmb").display_name])
	await _step("guard_%d" % _measures)
	await _seconds(0.3)
	if on_host != _is_host():
		_check(duel.remote_fighter.has_meta(&"guard"), "the rival's guard shows on this machine")
	var camera := get_viewport().get_camera_3d()
	for fighter in duel.all_fighters:
		if fighter.has_meta(&"guard"):
			print("[%s] note: %s guards toward %s here; body faces %s, this camera looks %s" % [_role, fighter.name,
				((fighter.get_meta(&"guard") as Dictionary)["forward"] as Vector3).snappedf(0.01), (-fighter.global_basis.z).snappedf(0.01), (-camera.global_basis.z).snappedf(0.01)])
	var drop := await _measure(duel, on_host, 20.0)
	abilities.cancel_ability(&"rmb")
	abilities.reset_cooldowns()
	await _seconds(3.2)   # the puppet's copy runs out
	return drop

## One plain hit through the normal path; returns what the host's health bookkeeping lost.
func _measure(duel: OnlineDuel, on_host: bool, amount: float) -> float:
	_measures += 1
	var tag := "measure_%d" % _measures
	var victim := duel.local_fighter if on_host == _is_host() else duel.remote_fighter
	var health := HealthComponent.find_on(victim)
	if _is_host():
		health.reset_to_full()
	await _step(tag)
	await _seconds(0.05)
	var before := health.maximum_health   # just refilled; the client may already have hit
	if on_host != _is_host():
		DamageService.resolve_hit(victim, amount, duel.local_fighter, victim.global_position - duel.local_fighter.global_position,
			0.0, 0.0, 0.0, Color.WHITE, 0.0, 0.0, 0.0)
	await _step(tag + "_hit")
	await _seconds(0.25)
	if _is_host():
		_share.rpc(tag, before - health.current_health)
	await _wait_until(func() -> bool: return _shared.has(tag))
	return float(_shared.get(tag, -1.0))

var _measures: int = 0

## Static stacks one Chain Lightning style hit (2 extra stacks) leaves on the host's or client's fighter.
func _measure_static(duel: OnlineDuel, on_host: bool) -> int:
	_measures += 1
	var tag := "static_%d" % _measures
	var victim := duel.local_fighter if on_host == _is_host() else duel.remote_fighter
	await _step(tag)
	if on_host != _is_host():
		var definition := load("res://resources/abilities/lightning/lightning_thunderclap.tres").duplicate() as AbilityDefinition
		definition.knockback_force = 0.0
		definition.knockup_force = 0.0
		DamageService.apply_ability_hit(victim, 1.0, duel.local_fighter, Vector3.FORWARD, definition)
	await _step(tag + "_hit")
	await _seconds(0.25)
	if _is_host():
		_share.rpc(tag, StatusEffects.for_target(victim).static_stacks)
	await _wait_until(func() -> bool: return _shared.has(tag))
	return int(_shared.get(tag, -1))

# --- Three players: every pair ----------------------------------------------------------

## The second player guards, wears armour or is launched; the host and the third player hit them.
func _check_guard(duel: OnlineDuel) -> void:
	var me := duel.local_fighter
	_share.rpc("peer_%s" % _role, multiplayer.get_unique_id())
	(me.get_node("PlayerInput") as PlayerInput).select_element(2)
	me.velocity = Vector3.ZERO
	me.global_position = {"host": Vector3(-2.0, 0.1, 3.0), "client2": Vector3(0.0, 0.1, -3.0), "client3": Vector3(2.0, 0.1, 3.0), "client4": Vector3(0.0, 0.1, 3.0)}[_role]
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _step("placed")
	await _seconds(1.0)
	var victim := duel.get_node("Fighter_%d" % int(_shared["peer_client2"])) as CharacterMovement
	var abilities := me.get_node("AbilityController") as AbilityController
	var plain := 20.0 * abilities.get_element().damage_taken
	var attackers: Array[String] = ["host", "client3"]
	if _players > 3:
		attackers.append("client4")
	# Four players are two teams: a teammate's hits do nothing, so only enemies are measured.
	attackers = attackers.filter(func(role: String) -> bool:
		return Network.side_of(1 if role == "host" else int(_shared["peer_%s" % role])) != Network.side_of(int(_shared["peer_client2"])))
	_check(attackers.size() == 2, "two enemies hit client2 (%s)" % ", ".join(attackers))
	for look in [1.0, -1.0]:
		if _role == "client2":
			(me.get_node("CameraRig") as ThirdPersonCamera)._yaw = PI if look > 0.0 else 0.0
			abilities.reset_cooldowns()
			await _seconds(0.2)
			_check(abilities.begin_ability(&"rmb", AimContext.new(me.global_position + Vector3.UP, Vector3(0.0, 0.0, look))), "client2 raises Boulder Shield")
		await _step("guard%s" % look)
		await _seconds(0.6)
		var forward: Vector3 = (victim.get_meta(&"guard") as Dictionary)["forward"] if victim.has_meta(&"guard") else Vector3.ZERO
		_check(forward.z * look > 0.7, "client2's guard faces where they look on this machine (%s)" % forward.snappedf(0.01))
		for attacker in attackers:
			var drop := await _measure_from(duel, attacker, victim)
			var expected := plain * (0.5 if look > 0.0 else 1.0)
			_check(is_equal_approx(snappedf(drop, 0.01), snappedf(expected, 0.01)), "%s's hit on client2 guarding %s: %.2f, expected %.2f" % [attacker, "toward them" if look > 0.0 else "the other way", drop, expected])
		abilities.cancel_ability(&"rmb")
		await _seconds(3.2)
	if _role == "client2":
		me.set_meta(&"armor_until", GameClock.now_msec() + 6000)
	await _step("armored")
	await _seconds(0.3)
	for attacker in attackers:
		var drop := await _measure_from(duel, attacker, victim)
		_check(is_equal_approx(snappedf(drop, 0.01), snappedf(plain * 0.8, 0.01)), "%s's hit on client2's armour: %.2f, expected %.2f" % [attacker, drop, plain * 0.8])
	if _role == "client2":
		me.remove_meta(&"armor_until")
	else:
		(me.get_node("PlayerInput") as PlayerInput).select_element(3)
	await _step("air")
	await _seconds(0.5)
	for attacker in attackers:
		if _role == "client2":
			me.apply_knockback(Vector3.UP * 16.0, 0.3)
			await _seconds(0.5)
		await _step("launched_%s" % attacker)
		var drop := await _measure_from(duel, attacker, victim)
		_check(drop > plain * 1.08 and drop < plain * 1.4, "%s's Air gets the juggle bonus on a launched client2, once (%.2f, %.2f without it)" % [attacker, drop, plain])
		await _seconds(2.0)
	await _step("done")

## One plain 20-damage hit by `attacker` (a role); returns what the host took off.
func _measure_from(_duel: OnlineDuel, attacker: String, victim: CharacterMovement) -> float:
	_measures += 1
	var tag := "from_%d" % _measures
	var health := HealthComponent.find_on(victim)
	if _is_host():
		health.reset_to_full()
	await _step(tag)
	if _role == attacker:
		DamageService.resolve_hit(victim, 20.0, _duel.local_fighter, victim.global_position - _duel.local_fighter.global_position,
			0.0, 0.0, 0.0, Color.WHITE, 0.0, 0.0, 0.0)
	await _step(tag + "_hit")
	await _seconds(0.25)
	if _is_host():
		_share.rpc(tag, health.maximum_health - health.current_health)
	await _wait_until(func() -> bool: return _shared.has(tag))
	return float(_shared.get(tag, -1.0))

# --- Statuses and Typhoon ---------------------------------------------------------------

func _check_status(duel: OnlineDuel) -> void:
	var me := duel.local_fighter
	(me.get_node("PlayerInput") as PlayerInput).select_element(1)
	_place_facing(duel)
	await _step("placed")
	await _seconds(0.8)
	for attacker_host in [false, true]:
		var who := "the host's" if attacker_host else "a client's"
		for shot in ["dry", "wet"]:
			if attacker_host == _is_host():
				DamageService.apply_ability_hit(duel.remote_fighter, 1.0, me, Vector3.FORWARD, load("res://resources/abilities/water/water_frostbind.tres"), Color.WHITE, 0.0, 1.4)
			await _step("frost_%s_%s" % [attacker_host, shot])
			await _seconds(0.3)
			if attacker_host != _is_host():
				if shot == "dry":
					_check(me.is_slowed() and not me.is_frozen(), "%s ice chills a dry target (slowed %s, frozen %s)" % [who, me.is_slowed(), me.is_frozen()])
				else:
					_check(me.is_frozen(), "%s ice freezes a Wet target" % who)
			await _step("frost_read_%s_%s" % [attacker_host, shot])
		await _seconds(5.0)   # thaw and dry
		_calm(me)
		_place_facing(duel)
		await _step("dry_again_%s" % attacker_host)
		await _seconds(0.5)
	# Typhoon: three hits while the enemy is held make the final slam stronger.
	(me.get_node("PlayerInput") as PlayerInput).select_element(3)
	await _seconds(0.6)
	var slams: Array[float] = []
	for caster_host in [false, true]:
		var i_cast: bool = caster_host == _is_host()
		var biggest: Array[float] = [0.0]
		var victim := duel.local_fighter if caster_host != _is_host() else duel.remote_fighter
		var health := HealthComponent.find_on(victim)
		var watch := func(amount: float, _source: Node) -> void: biggest[0] = maxf(biggest[0], amount)
		if _is_host():
			health.reset_to_full()
			health.damaged.connect(watch)
			(duel.all_fighters[0 if caster_host else 1].get_node("AbilityController") as AbilityController).set_ultimate_charge(100.0)
		await _step("typhoon_%s" % caster_host)
		await _seconds(0.6)
		if i_cast:
			_check((me.get_node("AbilityController") as AbilityController).begin_ability(&"x", _aim_at(me, victim.global_position)), "%s casts Typhoon" % _role)
			await _seconds(1.8)
			for hit in range(3):
				DamageService.resolve_hit(victim, 2.0, me, Vector3.FORWARD, 0.0, 0.0, 0.0, Color.WHITE, 0.0, 0.0, 0.0)
				await _seconds(0.2)
		else:
			await _seconds(2.4)
		await _seconds(4.0)
		if _is_host():
			health.damaged.disconnect(watch)
			_share.rpc("slam_%s" % caster_host, biggest[0])
		await _step("typhoon_over_%s" % caster_host)
		slams.append(float(_shared.get("slam_%s" % caster_host, -1.0)))
		_place_facing(duel)
		await _seconds(1.5)
	_check(slams[1] > 0.0 and absf(slams[0] - slams[1]) < 1.0, "Typhoon's slam grows with a client's hits like with the host's (client's %.1f, host's %.1f)" % slams)
	await _step("done")

func _aim_at(caster: Node3D, point: Vector3) -> AimContext:
	var origin := caster.global_position + Vector3.UP * 1.3
	var aim := AimContext.new(origin, (point - origin).normalized())
	aim.target_position = point
	aim.has_target_position = true
	return aim

# --- Ultimate charge between rounds -----------------------------------------------------

func _check_charge(duel: OnlineDuel) -> void:
	await _step("fight")
	if _is_host():
		for index in range(duel.all_fighters.size()):
			(duel.all_fighters[index].get_node("AbilityController") as AbilityController).set_ultimate_charge(30.0 + 10.0 * index)
		await _seconds(0.6)
		for index in range(1, duel.all_fighters.size()):
			DamageService.apply_damage(duel.all_fighters[index], 5000.0, null)
	var next := await _wait_for_duel(duel)
	if next == null:
		return
	await _seconds(0.8)
	var charges: Array[int] = []
	var kept := true
	for index in range(next.all_fighters.size()):
		var charge := (next.all_fighters[index].get_node("AbilityController") as AbilityController).ultimate_charge
		charges.append(roundi(charge))
		kept = kept and charge >= 29.0 + 10.0 * index
	_check(charges.size() == _players and kept, "round 2 starts with everyone's ultimate charge (%s)" % [charges])
	await _step("done")

# --- Smoothness (measurement) -----------------------------------------------------------

## The host's fighter runs to and fro at 8 m/s; the client compares its puppet with where the
## fighter really was at that moment (both processes share this computer's clock), and times how
## long its own hit takes to come back as damage.
func _measure_smoothness(duel: OnlineDuel) -> void:
	await _step("smooth")
	var track: Array[Vector2] = []   # time, x
	var began := Time.get_unix_time_from_system()
	var steps: Array[float] = []
	var last := INF
	while Time.get_unix_time_from_system() - began < 8.0:
		await get_tree().physics_frame
		var now := Time.get_unix_time_from_system() - 1700000000.0
		if _is_host():
			var phase := fposmod(now, 2.0)
			duel.local_fighter.global_position = Vector3(8.0 * (phase if phase < 1.0 else 2.0 - phase) - 4.0, 0.1, 3.0)
			duel.local_fighter.velocity = Vector3(8.0 if phase < 1.0 else -8.0, 0.0, 0.0)
		else:
			var x := duel.remote_fighter.global_position.x
			if last != INF:
				steps.append(absf(x - last))
			last = x
			track.append(Vector2(fposmod(now, 2.0), x))
	if not _is_host():
		var errors: Array[float] = []
		for sample in track:
			errors.append(absf(sample.y - (8.0 * (sample.x if sample.x < 1.0 else 2.0 - sample.x) - 4.0)))
		errors.sort()
		steps.sort()
		print("[%s] puppet behind its owner: median %.2f m, 95%% %.2f m, worst %.2f m; step per tick: median %.3f m, 99%% %.3f m, worst %.3f m (true 0.133)" % [_role,
			errors[errors.size() / 2], errors[int(errors.size() * 0.95)], errors[-1], steps[steps.size() / 2], steps[int(steps.size() * 0.99)], steps[-1]])
	await _step("smooth_done")
	if not _is_host():
		var health := HealthComponent.find_on(duel.remote_fighter)
		var waits: Array[int] = []
		for index in range(10):
			var before := health.current_health
			var sent := Time.get_ticks_msec()
			_report_plain(duel.local_fighter.get_node("NetSync") as NetworkFighterSync, duel.remote_fighter, 1.0)
			await _wait_until(func() -> bool: return health.current_health < before, 5.0)
			waits.append(Time.get_ticks_msec() - sent)
			await _seconds(0.3)
		waits.sort()
		print("[%s] own hit to health bar: median %d ms, worst %d ms" % [_role, waits[5], waits[-1]])
	await _step("done")

# --- Leaving and loading ----------------------------------------------------------------

func _check_loadleave(duel: OnlineDuel) -> void:
	await _step("fight")
	var enemies := duel.match_node.fighters.filter(func(f: Node3D) -> bool: return not duel.match_node.is_ally(f))
	if not _is_host() and Network.side_of(multiplayer.get_unique_id()) != Network.side_of(1):
		await _wait_until(func() -> bool: return LoadingScreen.is_busy() and duel.match_node.state == ArenaMatch.State.ROUND_OVER)
		Network.leave()
		_check(true, "this player quits while the next round loads")
		return
	if _is_host():
		for enemy: Node3D in enemies:
			DamageService.apply_damage(enemy, 5000.0, null)
	_check(await _wait_until(func() -> bool: return Network.players.size() <= _players / 2), "this machine sees them go")
	# Whatever this player lands on, it must be a finished match or the menu, not an empty arena.
	var told := await _wait_until(_told_the_match_is_over, 12.0)
	_check(told, "it is told the match is over (%s)" % _where())
	_check(_shown_text().contains("forfeit"), "and that they won by forfeit (%s)" % _shown_text())

func _check_countdown(duel: OnlineDuel) -> void:
	await _step("fight")
	Network.skip_countdown = false
	if _is_host():
		DamageService.apply_damage(duel.remote_fighter, 5000.0, null)
	await _wait_until(func() -> bool:
		var scene := get_tree().current_scene as OnlineDuel
		return scene != null and scene != duel and scene.match_node != null)
	await _step("next_round")
	await _seconds(1.5)
	var next := get_tree().current_scene as OnlineDuel
	if not _is_host():
		await _seconds(0.5)
		Network.leave()
		return
	_check(next.match_node.state == ArenaMatch.State.COUNTDOWN, "the countdown is running")
	_check(await _wait_until(func() -> bool: return next.match_node.state == ArenaMatch.State.MATCH_OVER), "the host wins by forfeit")
	await _seconds(6.0)
	_check(next.match_node.state == ArenaMatch.State.MATCH_OVER, "and the countdown doesn't restart the fight (%s)" % _where())

func _check_hung(duel: OnlineDuel) -> void:
	await _step("fight")
	if not _is_host():
		# Never report ready: stay connected, but stop answering for the next round.
		await _wait_until(func() -> bool: return LoadingScreen.is_busy())
		LoadingScreen.set("_busy", true)
		duel.match_node.set_process(false)
		get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")
		_check(await _wait_until(func() -> bool: return not Network.is_online(), 25.0), "the player that never loads is dropped")
		return
	DamageService.apply_damage(duel.remote_fighter, 5000.0, null)
	_check(await _wait_until(func() -> bool: return get_tree().current_scene != duel and get_tree().current_scene is OnlineDuel), "the host loads the next round")
	_check(await _wait_until(_told_the_match_is_over, 25.0), "a player that never loads can't hold the round up for ever (%s)" % _where())

func _check_host_left(duel: OnlineDuel) -> void:
	await _step("fight")
	if _mode == "hostleft_end":
		if _is_host():
			MatchSettings.rounds_to_win = 1
			DamageService.apply_damage(duel.remote_fighter, 5000.0, null)
		await _wait_until(func() -> bool: return duel.match_node.state == ArenaMatch.State.MATCH_OVER)
	await _step("leave")
	if _is_host():
		await _seconds(1.0)
		Network.leave()
		return
	_check(await _wait_until(func() -> bool: return not Network.is_online()), "the client loses the host")
	await _seconds(2.5)
	_check(get_tree().current_scene == duel, "the client isn't thrown to the menu (%s)" % _where())
	_check(_shown_text().contains("host left"), "it reads that the host left (%s)" % _shown_text())
	_check(_mode == "hostleft_end" or not _shown_text().contains("victory"), "and isn't given a win")
	var rematch := duel.match_node.find_child("Rematch", true, false) as Control if is_instance_valid(duel) else null
	_check(rematch != null and not rematch.visible, "no rematch is offered")
	if is_instance_valid(duel):
		duel.match_node._go_to_main_menu()
		_check(await _wait_until(func() -> bool: return get_tree().current_scene != null and get_tree().current_scene.name == "MainMenu"), "MAIN MENU leaves the match")

func _told_the_match_is_over() -> bool:
	var scene := get_tree().current_scene
	if LoadingScreen.is_busy() or scene == null:
		return false
	return not _shown_text().is_empty()

## Every text on the end screen, or the menu's messages, in lower case.
func _shown_text() -> String:
	var texts: PackedStringArray = []
	var scene := get_tree().current_scene
	if scene is OnlineDuel:
		var running := (scene as OnlineDuel).match_node
		if running != null and running.state == ArenaMatch.State.MATCH_OVER and running.get("_end_layer") != null:
			for label in (running.get("_end_layer") as Node).find_children("*", "Label", true, false):
				if (label as Label).visible:
					texts.append((label as Label).text)
	elif scene != null:
		for label in scene.find_children("*", "Label", true, false):
			if (label as Label).text.contains("host left") or (label as Label).text.contains("forfeit") or (label as Label).text.contains("host closed"):
				texts.append((label as Label).text)
	return " | ".join(texts).to_lower()

func _where() -> String:
	var scene := get_tree().current_scene
	var running := (scene as OnlineDuel).match_node if scene is OnlineDuel else null
	return "scene %s, match state %s" % [scene.name if scene != null else &"none", ArenaMatch.State.keys()[running.state] if running != null else "none"]

# --- Helpers ----------------------------------------------------------------------------

func _is_host() -> bool:
	return _role == "host"

func _place_facing(duel: OnlineDuel) -> void:
	duel.local_fighter.velocity = Vector3.ZERO
	duel.local_fighter.global_position = Vector3(0.0, 0.1, 3.0 if _is_host() else -3.0)

func _calm(fighter: CharacterMovement) -> void:
	fighter.velocity = Vector3.ZERO
	fighter._stagger_left = 0.0
	fighter._knockdown_pending = false
	fighter._lying_left = 0.0
	fighter._getup_left = 0.0
	fighter._knockdown_duration = 0.0

@rpc("any_peer", "call_local", "reliable")
func _arrive(step: String) -> void:
	_arrived[step] = int(_arrived.get(step, 0)) + 1

@rpc("any_peer", "call_local", "reliable")
func _share(key: String, value: Variant) -> void:
	_shared[key] = value

## Waits until every process reached `step`.
func _step(step: String) -> void:
	_arrive.rpc(step)
	if not await _wait_until(func() -> bool: return int(_arrived.get(step, 0)) >= _players):
		_check(false, "everyone reaches '%s'" % step)

func _wait_for_duel(previous: OnlineDuel) -> OnlineDuel:
	var holder: Array = [null]
	await _wait_until(func() -> bool:
		var scene := get_tree().current_scene as OnlineDuel
		holder[0] = scene
		return scene != null and scene != previous and scene.match_node != null and scene.match_node.state == ArenaMatch.State.FIGHTING)
	var found := holder[0] as OnlineDuel
	_check(found != null and found != previous, "the round starts")
	if found == null or found == previous:
		return null
	found.local_fighter.get_node("PlayerInput").set_process(false)
	return found

func _wait_until(condition: Callable, timeout: float = TIMEOUT) -> bool:
	var started := Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < timeout * 1000.0:
		if condition.call():
			return true
		await get_tree().process_frame
	return condition.call()

func _seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

func _check(condition: bool, label: String) -> void:
	if not condition:
		_failures += 1
	print("[%s] %s %5.1fs %s" % [_role, "ok  " if condition else "FAIL", Time.get_ticks_msec() / 1000.0, label])
