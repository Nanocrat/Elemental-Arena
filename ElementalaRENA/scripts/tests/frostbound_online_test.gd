extends Node
## Two-process check that Frostbound Harbour's hazards agree online: both sides see the same breach, open water,
## squall and swinging anchor, the host's hits reach the client, and the wind and the throw move the client's fighter
## on both screens. Until the map is in the list it takes the place of map 3, which has the same spawns. Run with
## `bash tools/run_online_test.sh "$GV" frostbound_online_test`.

const PORT: int = 7796
const S := FrostboundSheet.Stage

var _role: String = "host"
var _failures: int = 0
## Set at the end of the script, so one that breaks off can't pass.
var _finished: bool = false
var _harbour: FrostboundHarbourBuilder

func _ready() -> void:
	if get_parent() != get_tree().root or name != "FrostboundDriver":
		var driver := Node.new()
		driver.name = "FrostboundDriver"
		driver.set_script(get_script())
		get_tree().root.add_child.call_deferred(driver)
		return
	if "--role=client" in OS.get_cmdline_user_args():
		_role = "client"
	_run.call_deferred()

func _run() -> void:
	MatchSettings.player_element = 2 if _role == "host" else 0
	MatchSettings.map_index = 3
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
	_check(_finished, "the whole script ran")
	print("[%s] frostbound online test %s." % [_role, "passed" if _failures == 0 else "FAILED (%d)" % _failures])
	Network.leave()
	get_tree().quit(0 if _failures == 0 else 1)

## Both sides walk the same script; only the side named in a step starts it.
func _play(duel: OnlineDuel) -> void:
	_harbour = duel.find_child("Frostbound", true, false) as FrostboundHarbourBuilder
	var host := _role == "host"
	var me := duel.local_fighter
	var victim := duel.remote_fighter if host else me          # the client's fighter
	var sheet := _harbour.sheets["A_1"]
	_put(me, Vector3(0.0, 0.2, 6.0) if host else sheet.global_position + Vector3(1.5, 0.2, 0.0))
	await _seconds(4.0)                                         # both have swapped the map by now
	var health := HealthComponent.find_on(victim)
	var full := health.current_health

	if host:
		_harbour.whale.begin("A_1")
	_check(await _until(func() -> bool: return sheet.stage == S.CRACKING, 4.0), "the whale warns here")
	_check(await _until(func() -> bool: return sheet.stage == S.OPEN and _harbour.sheets["A_2"].stage == S.OPEN, 6.0), "both sheets break here")
	var top := [0.0]
	await _until(func() -> bool:
		top[0] = maxf(top[0], victim.global_position.y)
		return false, 1.3)
	_check(health.current_health < full, "it hurts the client's fighter (%.0f)" % (full - health.current_health))
	_check(top[0] > 0.8, "and throws them up here (%.1f m)" % top[0])
	if not host:
		_put(me, Vector3(-2.0, 0.2, 14.0))
	_check(await _until(func() -> bool: return _harbour.squall.stage == FrostboundSquall.Stage.WARNING, 12.0), "the squall follows here")
	print("[%s] wind %s" % [_role, _harbour.squall.way])
	await _seconds(FrostboundSquall.WARNING_SECONDS - 0.5)
	var from := victim.global_position
	await _seconds(6.5)
	var drift := (victim.global_position - from).dot(_harbour.squall.way)
	_check(drift > 6.0, "it carries the client's fighter here (%.1f m)" % drift)
	await _seconds(0.5)

	# The client strikes an anchor; the host answers for both.
	var anchor := _harbour.anchors[0]
	if not host:
		DamageService.apply_hit(anchor, 8.0, me, Vector3.FORWARD)
	_check(await _until(func() -> bool: return anchor.stage == FrostboundAnchor.Stage.SWINGING, 4.0), "the client's hit sets an anchor swinging here")
	_check(await _until(func() -> bool: return sheet.stage == S.SOLID, 20.0), "the water freezes here")
	await _seconds(2.0)
	_finished = true

func _put(fighter: CharacterMovement, at: Vector3) -> void:
	fighter.global_position = at
	fighter.velocity = Vector3.ZERO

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
