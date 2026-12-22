extends Node
## Two-process check that the Hollow Colosseum agrees online: host and client see the same floor changes,
## falling braziers, coals and raised blocks, and the host's hits reach the client. Until the map is in the
## list it takes the place of map 1, which has the same spawns. Run with
## `bash tools/run_online_test.sh "$GV" colosseum_online_test`.

const PORT: int = 7794
const ENVIRONMENT: String = "res://scenes/arenas/colosseum_art_environment.tscn"
const S := ColosseumBrazier.Stage

var _role: String = "host"
var _failures: int = 0
var _hall: ColosseumBuilder

func _ready() -> void:
	if get_parent() != get_tree().root or name != "ColosseumDriver":
		var driver := Node.new()
		driver.name = "ColosseumDriver"
		driver.set_script(get_script())
		get_tree().root.add_child.call_deferred(driver)
		return
	if "--role=client" in OS.get_cmdline_user_args():
		_role = "client"
	_run.call_deferred()

func _run() -> void:
	MatchSettings.player_element = 2 if _role == "host" else 0
	MatchSettings.map_index = 1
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
	if _duel() != null:
		await _play(_duel())
	print("[%s] colosseum online test %s." % [_role, "passed" if _failures == 0 else "FAILED (%d)" % _failures])
	Network.leave()
	get_tree().quit(0 if _failures == 0 else 1)

## Both sides walk the same script; only the side named in a step starts it.
func _play(duel: OnlineDuel) -> void:
	duel.get_node("ArenaEnvironment").free()
	duel.add_child((load(ENVIRONMENT) as PackedScene).instantiate())
	_hall = duel.find_child("Colosseum", true, false) as ColosseumBuilder
	var host := _role == "host"
	var me := duel.local_fighter
	var victim := duel.remote_fighter if host else me          # the client's fighter
	var braziers := _hall.braziers
	var under := Vector3(braziers[0].global_position.x, 0.1, braziers[0].global_position.z)
	me.global_position = Vector3(0.0, 0.1, 0.0) if host else under
	me.velocity = Vector3.ZERO
	await _seconds(3.0)                                         # both have swapped the map by now
	var health := HealthComponent.find_on(victim)
	var full := health.current_health

	if host:
		DamageService.apply_hit(braziers[0], 8.0, me, Vector3.FORWARD)
	_check(await _until(func() -> bool: return braziers[0].stage == S.DOWN, 5.0), "the host's hit drops a brazier here")
	_check(await _until(func() -> bool: return health.current_health < full, 2.0), "it hurts the client's fighter")
	_check(braziers[0].is_burning(), "its coals burn here")
	if not host:
		me.global_position = Vector3(0.0, 0.1, 6.0)
		me.velocity = Vector3.ZERO
	await _seconds(1.0)

	if not host:
		DamageService.apply_hit(braziers[1], 8.0, me, Vector3.FORWARD)
	_check(await _until(func() -> bool: return braziers[1].stage == S.DOWN, 5.0), "the client's hit drops one here")
	await _seconds(0.2)
	_check(braziers[1].burn_left > ColosseumBrazier.BURN_SECONDS, "and the client's Fire feeds its coals (%.1f s)" % braziers[1].burn_left)
	print("[%s] landed %s" % [_role, braziers[1].landing.snapped(Vector3.ONE * 0.1)])

	var platform := _hall.moving_floor.blocks.filter(func(b: ColosseumFloor.Block) -> bool: return b.kind == "Platform")[0] as ColosseumFloor.Block
	if host:
		_hall.moving_floor.raise_near(platform.body.global_position, 5.0)
	_check(await _until(func() -> bool: return platform.down < 0.01, 4.0), "a raised block comes up here")

	if not host:                                                # the lift carries a client on its own screen
		me.global_position = Vector3(5.0, 0.1, 0.0)
		me.velocity = Vector3.ZERO
	await _seconds(0.8)
	if host:
		_hall.moving_floor.begin(ColosseumFloor.Layout.LANES)
	_check(await _until(func() -> bool: return _hall.moving_floor.stage == ColosseumFloor.Stage.WARNING, 4.0), "the floor warns here")
	_check(await _until(func() -> bool: return _hall.moving_floor.layout == ColosseumFloor.Layout.LANES, 8.0), "and changes here")
	await _seconds(0.7)
	_check(absf(victim.global_position.y - 3.5) < 0.25, "the client's fighter stands on the raised wall here (y %.2f)" % victim.global_position.y)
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
