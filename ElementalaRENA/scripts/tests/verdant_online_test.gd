extends Node
## Two-process check that the Verdant Valley's hazards agree online: host and client see the same flood,
## log, boulder, ice and grass fire, and the host's hits reach the client. Run with `-- --role=host` and
## `-- --role=client` (tools/run_online_test.sh takes this scene as its second argument).

const PORT: int = 7793

var _role: String = "host"
var _failures: int = 0
var _valley: VerdantValleyBuilder

func _ready() -> void:
	if get_parent() != get_tree().root or name != "ValleyDriver":
		var driver := Node.new()
		driver.name = "ValleyDriver"
		driver.set_script(get_script())
		get_tree().root.add_child.call_deferred(driver)
		return
	if "--role=client" in OS.get_cmdline_user_args():
		_role = "client"
	_run.call_deferred()

func _run() -> void:
	MatchSettings.player_element = 0
	MatchSettings.map_index = 0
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
	print("[%s] valley online test %s." % [_role, "passed" if _failures == 0 else "FAILED (%d)" % _failures])
	Network.leave()
	get_tree().quit(0 if _failures == 0 else 1)

## Both sides walk the same script; only the host starts anything.
func _play(duel: OnlineDuel) -> void:
	_valley = duel.find_child("Verdant", true, false) as VerdantValleyBuilder
	_check(_valley != null, "map 0 is the new valley online")
	var me := duel.local_fighter
	var them := duel.remote_fighter
	var host := _role == "host"
	var river := _valley.river
	var spot := river.point_at(34.0)
	# The client's fighter stands in the river, the host's on the shelf beside a boulder.
	var boulder := _valley.boulders[1]
	var safe := boulder.global_position + Vector3(-2.6, 0.4, 0.0)
	me.global_position = safe if host else spot + Vector3.UP * 0.5
	me.velocity = Vector3.ZERO
	var health := HealthComponent.find_on(them if host else me)
	await _seconds(3.0)                                         # both have loaded by now
	health = HealthComponent.find_on(them if host else me)
	var full := health.current_health

	if host:
		(_valley.flood).begin()
	_check(await _until(func() -> bool: return _valley.flood.stage == ValleyFlood.Stage.SURGE, 6.0), "the flood runs here")
	_check(await _until(func() -> bool: return health.current_health < full, 6.0), "the client's fighter is hurt by it")
	var victim := them if host else me
	_check(await _until(func() -> bool: return river.locate(victim.global_position).x > 41.0, 4.0), "and carried downstream (%.0f m)" % river.locate(victim.global_position).x)
	_check(await _until(func() -> bool: return _valley.flood.stage == ValleyFlood.Stage.CALM, 10.0), "the river calms again")

	if host:
		DamageService.apply_hit(_valley.fallen_log, 200.0, me, Vector3.FORWARD)
	_check(await _until(func() -> bool: return _valley.fallen_log.broken, 4.0), "the log breaks here")

	# The client strikes the boulder: its own machine reports the hit, the host rolls it for both.
	if not host:
		me.global_position = safe + Vector3(0.0, 0.0, 6.0)
		me.velocity = Vector3.ZERO
	await _seconds(1.2)
	if not host:
		DamageService.apply_hit(_valley.boulders[2], 8.0, me, Vector3.RIGHT)
	_check(await _until(func() -> bool: return _valley.boulders[2].stage == ValleyBoulder.Stage.ROLLING, 4.0), "the client's strike rolls a boulder here")
	_check(await _until(func() -> bool: return _valley.boulders[2].stage == ValleyBoulder.Stage.GONE, 6.0), "it breaks up")

	if host:
		_valley.elements._freeze.rpc(34.0)
	_check(await _until(func() -> bool: return _valley.elements.ice_count() == 1, 4.0), "the ice crossing is here")
	var patch := _valley.marker("GRASS_01")
	GrassFire.ignite_at(get_tree(), patch, null)
	await _seconds(9.0)
	print("[%s] burnt %s" % [_role, _burnt()])
	await _seconds(1.5)

## The burnt cells, for comparing the two logs.
func _burnt() -> String:
	var cells: Array = (GrassFire.get_for(get_tree()).get("_burnt") as Dictionary).keys()
	cells.sort()
	return str(cells)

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
