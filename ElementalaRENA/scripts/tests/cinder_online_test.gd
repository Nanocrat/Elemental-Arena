extends Node
## Two-process check that the Cinder Caldera's hazards agree online: host and client see the same eruption,
## bombs, column, vent and crossing, and the host's hits reach the client. Needs the new Caldera as map 2. Run with `-- --role=host` and
## `-- --role=client` (tools/run_online_test.sh takes this scene as its second argument).

const PORT: int = 7795

var _role: String = "host"
var _failures: int = 0
var _caldera: CinderCalderaBuilder

func _ready() -> void:
	if get_parent() != get_tree().root or name != "CinderDriver":
		var driver := Node.new()
		driver.name = "CinderDriver"
		driver.set_script(get_script())
		get_tree().root.add_child.call_deferred(driver)
		return
	if "--role=client" in OS.get_cmdline_user_args():
		_role = "client"
	_run.call_deferred()

func _run() -> void:
	MatchSettings.player_element = 0
	MatchSettings.map_index = 2
	Network.skip_countdown = true
	if _role == "host":
		_check(Network.host(PORT) == OK, "host opens port %d" % PORT)
		_check(await _until(func() -> bool: return Network.players.size() == 2), "client joins")
		await _seconds(0.3)
		Network.start_match()
	else:
		for attempt in range(20):
			if Network.join("127.0.0.1", PORT) == OK and await _until(func() -> bool: return Network.players.size() == 2, 2.0):
				break
			await _seconds(0.5)
	_check(await _until(func() -> bool: return _duel() != null and _duel().remote_fighter != null), "the duel loads")
	var duel := _duel()
	if duel != null:
		await _play(duel)
	print("[%s] caldera online test %s." % [_role, "passed" if _failures == 0 else "FAILED (%d)" % _failures])
	Network.leave()
	get_tree().quit(0 if _failures == 0 else 1)

## Both sides walk the same script; only the host starts anything.
func _play(duel: OnlineDuel) -> void:
	_caldera = duel.find_child("Cinder", true, false) as CinderCalderaBuilder
	_check(_caldera != null, "map 2 is the new Caldera online")
	if _caldera == null:
		return
	var eruption := _caldera.eruption
	eruption.set("_calm_for", INF)
	var me := duel.local_fighter
	var them := duel.remote_fighter
	var host := _role == "host"
	var victim := them if host else me
	var channel := _caldera.lava[0]
	var bank := channel.bank[27]
	# The client's fighter stands on the bank, the host's in the middle.
	me.global_position = Vector3(0.0, 0.5, 6.0) if host else Vector3(bank.x + 1.0, 0.4, bank.y)
	me.velocity = Vector3.ZERO
	await _seconds(3.0)                                         # both have loaded by now
	var health := HealthComponent.find_on(victim)
	var full := health.current_health
	if host:
		eruption.begin()
	_check(await _until(func() -> bool: return eruption.stage == CinderEruption.Stage.WARNING, 4.0), "the eruption warns here")
	print("[%s] bombs %s" % [_role, (eruption.get("_targets") as PackedVector3Array)])
	_check(await _until(func() -> bool: return health.current_health < full, 7.0), "the client's fighter is burnt by the risen lava")
	_check(await _until(func() -> bool: return not channel.contains(victim.global_position), 4.0), "and hops clear (at %s)" % victim.global_position.snapped(Vector3.ONE * 0.1))
	_check(await _until(func() -> bool: return channel.crusted, 8.0), "the lava cools here")

	# The client strikes a column: its own machine reports the hit, the host topples it for both.
	var column := _caldera.columns[1]
	if not host:
		me.global_position = column.global_position + Vector3(2.4, 0.4, 0.0)
		me.velocity = Vector3.ZERO
	await _seconds(1.2)
	if not host:
		DamageService.apply_hit(column, 8.0, me, Vector3.LEFT)
	_check(await _until(func() -> bool: return column.stage == CinderColumn.Stage.DOWN, 5.0), "the client's strike topples a column here")
	print("[%s] column rests %.2f towards %.2f" % [_role, float(column.get("_rest")), (column.get("_way") as Vector3).x])

	# A vent throws the client's fighter on both screens.
	var vent := _caldera.vents[0]
	_check(await _until(func() -> bool: return vent.stage == CinderVent.Stage.CALM, 4.0), "the vent is quiet")
	if not host:
		me.global_position = vent.global_position + Vector3.UP * 0.2
		me.velocity = Vector3.ZERO
	await _seconds(0.4)
	if host:
		vent.set_off()
	_check(await _until(func() -> bool: return victim.global_position.y > 3.5, 10.0), "a vent throws the client's fighter up here")
	if host:
		vent.light.rpc(me.get_path())
		_caldera.elements._cool.rpc(1, 27)
	_check(await _until(func() -> bool: return vent.is_lit() and _caldera.elements.plate_count() == 1, 4.0), "the flame and Water's crossing are here")
	_check(await _until(func() -> bool: return eruption.stage == CinderEruption.Stage.CALM and not channel.crusted, 12.0), "the lava melts again")
	await _seconds(1.5)

func _duel() -> OnlineDuel:
	return get_tree().current_scene as OnlineDuel

func _until(condition: Callable, limit: float = 25.0) -> bool:
	var end := Time.get_ticks_msec() + int(limit * 1000.0)
	while Time.get_ticks_msec() < end:
		if condition.call():
			return true
		await get_tree().process_frame
	return condition.call()

func _seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

func _check(condition: bool, label: String) -> void:
	if condition:
		print("[%s] ok: %s" % [_role, label])
	else:
		_failures += 1
		push_error("[%s] check failed: %s" % [_role, label])
