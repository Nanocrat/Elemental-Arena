extends Node
## Two-process online check. Run one instance with `-- --role=host` and one with
## `-- --role=client` (see tools/run_online_test.sh). Covers: connecting, the lobby,
## both peers loading the duel with matching fighters, movement streaming, cast mirroring,
## host-side damage reaching the client, and knockback forwarded to the fighter's owner; then, in
## the rematch, the client switches to Shadow: Grasping Dark's Dread and root land on the host and
## show on the client, and enough of it blinds the host's fighter.
## The driver lives under the scene root so it survives the switch into the duel scene.

const PORT: int = 7791
const TIMEOUT: float = 25.0

var _role: String = "host"
## Where the client connects (`--join-port=`: through tools/net_lag_proxy.py).
var _join_port: int = PORT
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
			_role = argument.trim_prefix("--role=").rstrip("2")
		elif argument.begins_with("--join-port="):
			_join_port = int(argument.trim_prefix("--join-port="))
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
	print("[%s] suspicious messages logged: %s" % [_role, Network.suspicions])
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
	var impacts_before := _hit_impacts()
	_check(await _wait_until(func() -> bool: return them.get_node("NetSync").casts_received > 0), "client's cast is mirrored on the host")
	_check(await _wait_until(func() -> bool: return my_health.current_health < my_health.maximum_health), "client's flying kick damages the host (resolved on the host)")
	_check(them.get_node("NetSync").hits_reported > 0, "the client's own machine decided that hit and reported it")
	await _seconds(0.5)
	_check(_hit_impacts() - impacts_before == 1, "the host shows the client's hit impact once (%d)" % (_hit_impacts() - impacts_before))
	var their_health := HealthComponent.find_on(them)
	var cast := _cast_at(me, them)
	_check(cast, "host casts a flying kick at the client")
	_check(await _wait_until(func() -> bool: return their_health.current_health < their_health.maximum_health), "host's flying kick damages the client's fighter")
	await _seconds(0.4)
	# Holding a charge move must be visible to the client's off-screen warnings.
	var abilities := me.get_node("AbilityController") as AbilityController
	abilities.reset_cooldowns()
	_check(_cast_at(me, them, &"rmb"), "host holds Comet Kick")
	await _seconds(0.8)
	abilities.cancel_ability(&"rmb")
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
	await _host_duel_phase()
	await _host_signature_phase()
	# Wait for the client to finish its own checks and disconnect.
	await _wait_until(func() -> bool: return Network.players.size() < 2 or not Network.is_online())

func _run_client() -> void:
	MatchSettings.player_element = 0
	MatchSettings.player_name = "ClientTester"
	# A client on another version is turned away with the reason, before the lobby.
	var real_version := Network.version
	Network.version = "old"
	for attempt in range(20):
		if Network.join("127.0.0.1", _join_port) == OK and await _wait_until(func() -> bool: return not Network.connect_error.is_empty(), 2.0):
			break
		await _seconds(0.5)
	_check(Network.connect_error.contains(real_version) and Network.connect_error.contains("old"), "another version is refused, naming both versions")
	await _seconds(0.1)
	_check(not Network.is_online() and Network.players.is_empty(), "the refused client is disconnected")
	Network.version = real_version
	var connected := false
	for attempt in range(20):
		if Network.join("127.0.0.1", _join_port) == OK and await _wait_until(func() -> bool: return Network.players.size() == 2, 2.0):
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
	var hud := duel.match_node.get_node("HUD") as MatchHud
	_check(await _wait_until(func() -> bool: return hud._opponent_plate.shown_name() == "HostTester", 3.0), "and stands on their health plate")
	_check((duel.get_node("NameTags") as CanvasLayer).layer < hud.layer, "names lie under the HUD, so the blind darkness covers them")
	var model_scene := (them.get_node("VisualRig") as PlayerAnimationController).element_models.get(&"fire") as PackedScene
	_check(model_scene != null and model_scene.resource_path.contains("_rival_"), "the enemy wears the recoloured rival model")
	me.global_position = Vector3(0.0, 0.1, -3.0)
	_check(await _wait_until(func() -> bool: return them.global_position.distance_to(Vector3(0.0, 0.1, 3.0)) < 1.0), "host's teleport shows up on the client")
	var their_health := HealthComponent.find_on(them)
	var my_health := HealthComponent.find_on(me)
	var impacts_before := _hit_impacts()
	_check(_cast_at(me, them), "client casts a flying kick at the host")
	_check(await _wait_until(func() -> bool: return their_health.current_health < their_health.maximum_health), "host's health drop reaches the client")
	_check(_hit_impacts() - impacts_before == 1, "the client shows its own hit impact (%d)" % (_hit_impacts() - impacts_before))
	impacts_before = _hit_impacts()
	_check(await _wait_until(func() -> bool: return my_health.current_health < my_health.maximum_health), "client takes damage from the host's flying kick")
	_check(await _wait_until(func() -> bool: return _hit_impacts() > impacts_before), "the client shows the host's hit impact")
	_check(await _wait_until(func() -> bool:
		var status := me.get_node_or_null("StatusEffects") as StatusEffects
		return status != null and status.burning), "the host's Fire burn shows on the client's fighter")
	_check(await _wait_until(func() -> bool:
		var charging := (them.get_node("AbilityController") as AbilityController).get_charging_ability()
		return charging != null and charging.ability_id == &"rmb"), "the client can tell that the host is charging Comet Kick")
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
	await _client_duel_phase()
	await _client_signature_phase()
	await _seconds(0.3)

## Rematch duel: the client plays Shadow against the host's fighter.
func _host_shadow_phase() -> void:
	var duel := get_tree().current_scene as OnlineDuel
	duel.local_fighter.get_node("PlayerInput").set_process(false)
	var me := duel.local_fighter
	var them := duel.remote_fighter
	me.global_position = Vector3(0.0, 0.1, 3.0)
	me.aim_forward = Vector3.BACK   # his back to them: Dread only comes from behind (D91)
	me.look_at(me.global_position + Vector3.BACK, Vector3.UP)
	var their_abilities := them.get_node("AbilityController") as AbilityController
	_check(await _wait_until(func() -> bool: return their_abilities.get_element() != null and their_abilities.get_element().element_id == &"shadow"),
		"the client's switch to Shadow reaches the host")
	var status := StatusEffects.for_target(me)
	_check(await _wait_until(func() -> bool: return status.dread_stacks >= 1 and me.is_slowed()), "the client's Grave Hands add Dread and hold the host's fighter")
	_check(await _wait_until(func() -> bool: return StatusEffects.is_blind(me)), "and enough of it blinds the host's fighter")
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
	_check(abilities.begin_ability(&"r", _ground_aim(me, them.global_position)), "client casts Grave Hands on the host")
	_check(await _wait_until(func() -> bool:
		var status := them.get_node_or_null("StatusEffects") as StatusEffects
		return status != null and status.dread_stacks >= 1), "the host's Dread count shows on the client")
	_check(await _wait_until(func() -> bool: return (ElementPassive.of(me) as UnseenPassive).umbra > 0.1), "the client's Umbra fills behind the host's back")
	await _seconds(1.2)
	_check(abilities.begin_ability(&"q", _ground_aim(me, them.global_position + Vector3.UP)), "client throws Crow Feathers at the host")
	_check(await _wait_until(func() -> bool: return abilities.can_recast(&"q"), 2.0), "one of them marks the host's fighter")
	_check(abilities.begin_ability(&"q", _ground_aim(me, them.global_position)), "client follows its feather")
	await _seconds(0.1)
	_check(me.global_position.distance_to(them.global_position) < 2.5, "and stands behind the host")
	await _seconds(2.0)

## The second kit (D90) across the wire: for a few moves of different kinds the client's puppet must play them and the client's
## own fighter must feel them.
const KIT_MOVES: Array = [[0, &"q", 1.6, "Ember Rush"], [2, &"q", 5.0, "Monolith"], [2, &"r", 2.5, "Quake Drum"], [3, &"r", 5.0, "Bell Jar"], [4, &"q", 5.0, "Magnet Pair"], [1, &"q", 4.0, "Undertow"]]

func _host_stone_phase() -> void:
	var duel := get_tree().current_scene as OnlineDuel
	var me := duel.local_fighter
	var them := duel.remote_fighter
	var abilities := me.get_node("AbilityController") as AbilityController
	var health := HealthComponent.find_on(them)
	for move: Array in KIT_MOVES:
		(me.get_node("PlayerInput") as PlayerInput).select_element(move[0])
		me.global_position = Vector3(0.0, 0.1, float(move[2]) - 1.0)
		me.velocity = Vector3.ZERO
		_check(await _wait_until(func() -> bool: return them.global_position.distance_to(Vector3(0.0, 0.1, -1.0)) < 0.6 and them.is_grounded() and not them.is_staggered(), 8.0), "the client's fighter is in place")
		health.reset_to_full()
		abilities.reset_cooldowns()
		await _seconds(0.5)
		var aim := _ground_aim(me, them.global_position + Vector3.UP)
		aim.hit_node = them
		_check(abilities.begin_ability(move[1], aim), "the host casts %s" % move[3])
		_check(await _wait_until(func() -> bool: return health.current_health < health.maximum_health - 4.0, 3.0), "%s hurts the client's fighter" % move[3])
		await _seconds(2.2)

func _client_stone_phase() -> void:
	var duel := get_tree().current_scene as OnlineDuel
	var me := duel.local_fighter
	var abilities := duel.remote_fighter.get_node("AbilityController") as AbilityController
	for move: Array in KIT_MOVES:
		var id := StringName(MatchSettings.ELEMENT_IDS[move[0]])
		_check(await _wait_until(func() -> bool: return abilities.get_element() != null and abilities.get_element().element_id == id, 10.0), "the host's fighter turns to %s" % id)
		await _wait_until(func() -> bool: return me.is_grounded() and not me.is_staggered() and not me.is_knocked_down())
		me.global_position = Vector3(0.0, 0.1, -1.0)
		me.velocity = Vector3.ZERO
		var stirred := [false]
		var feel := func(_impulse: Vector3) -> void: stirred[0] = true
		me.knocked_back.connect(feel)
		_check(await _wait_until(func() -> bool: return abilities.is_active(move[1]), 8.0), "%s plays on the client" % move[3])
		_check(await _wait_until(func() -> bool: return stirred[0], 3.0), "and moves or holds the client's own fighter")
		me.knocked_back.disconnect(feel)
		await _wait_until(func() -> bool: return not abilities.is_active(move[1]), 4.0)

## The host (as Steel) swings its greatsword, then holds and lets go of the Long Blade: the client's puppet must
## draw, sheathe and swing too.
func _host_steel_phase() -> void:
	var duel := get_tree().current_scene as OnlineDuel
	var me := duel.local_fighter
	(me.get_node("PlayerInput") as PlayerInput).select_element(6)
	await _seconds(1.0)
	var combo := me.get_node("BasicAttackComboController") as BasicAttackComboController
	_check(combo.request_attack(), "host swings Steel's greatsword")
	await _seconds(5.0)
	var abilities := me.get_node("AbilityController") as AbilityController
	(ElementPassive.of(me) as WhiteHotPassive).warm(1.0)
	await _seconds(0.6)
	var aim := _ground_aim(me, duel.remote_fighter.global_position)
	_check(abilities.begin_ability(&"rmb", aim), "host lets the Long Blade grow")
	await _seconds(0.8)
	abilities.release_ability(&"rmb", aim)
	await _seconds(2.0)

func _client_steel_phase() -> void:
	var duel := get_tree().current_scene as OnlineDuel
	var them := duel.remote_fighter
	var rig := them.get_node("VisualRig") as PlayerAnimationController
	var sword := them.get_node("SteelGreatsword") as SteelGreatsword
	_check(await _wait_until(func() -> bool: return rig.get_model_element() == &"steel"), "the host's switch to Steel shows on the client")
	_check(await _wait_until(func() -> bool: return sword.is_drawn()), "the host's greatsword swing draws the sword on the client's puppet")
	_check(await _wait_until(func() -> bool: return not sword.is_drawn()), "and it goes back on the puppet's back after")
	var abilities := them.get_node("AbilityController") as AbilityController
	_check(await _wait_until(func() -> bool: return (ElementPassive.of(them) as WhiteHotPassive).is_hot()), "the client sees the host's blade white-hot")
	_check(await _wait_until(func() -> bool: return abilities.is_active(&"rmb")), "the host's Long Blade plays on the client")
	_check(await _wait_until(func() -> bool: return sword.is_drawn()), "with the sword in its hands")
	_check(await _wait_until(func() -> bool: return not abilities.is_active(&"rmb")), "and ends when the host lets go")

## The duel mechanics (D88) across the wire: the client catches the host's blow, then the host breaks the client's
## Balance, lands the Final Stroke, launches and chases.
func _host_duel_phase() -> void:
	var duel := get_tree().current_scene as OnlineDuel
	var me := duel.local_fighter
	var them := duel.remote_fighter
	(me.get_node("PlayerInput") as PlayerInput).select_element(5)
	me.global_position = Vector3(0.0, 0.1, 1.1)
	me.velocity = Vector3.ZERO
	_check(await _wait_until(func() -> bool: return them.global_position.distance_to(Vector3(0.0, 0.1, -1.1)) < 0.6), "the client's fighter steps up")
	me.face_direction(Vector3.FORWARD, 1.0)
	var theirs := Duelist.of(them)
	_check(await _wait_until(func() -> bool: return theirs.is_catching()), "the host sees the client's catch open")
	var blow := load("res://resources/abilities/shadow/shadow_basic_attack_1.tres") as AbilityDefinition
	var own := HealthComponent.find_on(me)
	var own_before := own.current_health
	_check(not DamageService.apply_ability_hit(them, 10.0, me, Vector3.FORWARD, blow, Color.WHITE) and me.is_staggered(), "the host's caught blow does nothing and throws it back")
	_check(await _wait_until(func() -> bool: return theirs.flow_strokes() >= 1), "the client's new Flow shows on the host")
	_check(await _wait_until(func() -> bool: return own.current_health < own_before - 4.0, 1.5), "and the parried blow hurts the host (%.0f)" % (own_before - own.current_health))
	# The guard (D91): the host sees it, and a blow on it loses most of its damage.
	_check(await _wait_until(func() -> bool: return theirs.is_guarding(), 4.0), "the host sees the client's guard")
	var guarded := HealthComponent.find_on(them)
	var full := guarded.current_health
	DamageService.apply_ability_hit(them, 20.0, me, Vector3.FORWARD, blow, Color.WHITE)
	_check(guarded.current_health < full and guarded.current_health > full - 10.0, "a guarded blow of 20 does %.0f" % (full - guarded.current_health))
	await _seconds(1.2)
	var abilities := me.get_node("AbilityController") as AbilityController
	var health := HealthComponent.find_on(them)
	health.reset_to_full()
	theirs.strain(100.0)
	theirs.strain(100.0)
	_check(await _wait_until(func() -> bool: return theirs.is_broken()), "the client's broken Balance shows on the host")
	var before := health.current_health
	var combo := me.get_node("BasicAttackComboController") as BasicAttackComboController
	_check(combo.request_attack() and abilities.is_active(DuelMoveset.FINISHER), "the host starts the Final Stroke")
	_check(await _wait_until(func() -> bool: return not abilities.is_active(DuelMoveset.FINISHER) and health.current_health < before - 40.0), "and it lands (%.0f damage)" % (before - health.current_health))
	await _wait_until(func() -> bool: return them.is_grounded() and not them.is_staggered() and not them.is_knocked_down())
	await _seconds(0.8)
	me.global_position = them.global_position + Vector3(0.0, 0.05, 2.0)
	me.velocity = Vector3.ZERO
	await _seconds(0.3)
	var aim := _ground_aim(me, them.global_position)
	aim.hit_node = them
	_check(abilities.begin_ability(DuelMoveset.RISE, aim), "the host throws its launcher")
	_check(await _wait_until(func() -> bool: return Duelist.of(me).can_chase() and not abilities.is_active(DuelMoveset.RISE) and them.global_position.y > 0.8, 3.0), "the client is launched")
	_check(Duelist.of(me).try_chase(), "the host chases")
	var close := await _wait_until(func() -> bool: return me.global_position.y > 1.5 and me.global_position.distance_to(them.global_position) < 2.6, 1.0)
	_check(close, "and meets them in the air (%.1f m apart, %.1f m up)" % [me.global_position.distance_to(them.global_position), me.global_position.y])
	await _seconds(1.0)

func _client_duel_phase() -> void:
	var duel := get_tree().current_scene as OnlineDuel
	var me := duel.local_fighter
	var them := duel.remote_fighter
	me.global_position = Vector3(0.0, 0.1, -1.1)
	me.velocity = Vector3.ZERO
	var mine := Duelist.of(me)
	var health := HealthComponent.find_on(me)
	_check(await _wait_until(func() -> bool: return them.global_position.distance_to(Vector3(0.0, 0.1, 1.1)) < 0.6), "the host's fighter steps up")
	await _seconds(0.6)
	var before := health.current_health
	_check(mine.press_catch(), "the client opens a catch")
	_check(await _wait_until(func() -> bool: return mine.flow_strokes() >= 1, 2.0), "the host's blow is caught on the client's own machine")
	_check(health.current_health >= before, "and costs nothing")
	me.aim_forward = Vector3.BACK   # facing the host: a guard doesn't cover the back
	me.face_direction(Vector3.BACK, 1.5)
	await _seconds(0.9)
	mine.raise_guard()
	_check(await _wait_until(func() -> bool: return health.current_health < before, 4.0), "the client blocks a blow")
	mine.release_guard()
	_check(await _wait_until(func() -> bool: return mine.is_broken() and me.is_staggered()), "strain sent by the host breaks the client's Balance")
	_check(await _wait_until(func() -> bool: return not mine.is_broken(), 4.0), "the Final Stroke (or time) ends it")
	_check(await _wait_until(func() -> bool: return me.is_launched() and me.global_position.y > 1.5), "the launcher throws the client's own fighter up")
	await _seconds(1.5)

## The host's signature moves (D89): what the second press does has to reach the client's own fighter.
func _host_signature_phase() -> void:
	var duel := get_tree().current_scene as OnlineDuel
	var me := duel.local_fighter
	var them := duel.remote_fighter
	var abilities := me.get_node("AbilityController") as AbilityController
	var health := HealthComponent.find_on(them)
	for element: int in [1, 5]:
		(me.get_node("PlayerInput") as PlayerInput).select_element(element)
		me.global_position = Vector3(0.0, 0.1, 1.5)
		me.velocity = Vector3.ZERO
		health.reset_to_full()
		_check(await _wait_until(func() -> bool: return them.global_position.distance_to(Vector3(0.0, 0.1, -1.0)) < 0.6 and them.is_grounded() and not them.is_staggered(), 8.0), "the client's fighter is in place")
		await _seconds(0.4)
		var aim := _ground_aim(me, them.global_position + Vector3.UP)
		aim.hit_node = them
		var slot: StringName = &"c" if element == 1 else &"f"
		_check(abilities.begin_ability(slot, aim), "the host casts %s" % abilities.get_ability(slot).display_name)
		await _seconds(1.2)
		var before := health.current_health
		_check(abilities.can_recast(slot) and abilities.begin_ability(slot, aim), "and its follow-up")
		_check(await _wait_until(func() -> bool: return health.current_health < before - 5.0, 2.0), "which hurts the client's fighter")
		await _seconds(1.6)

func _client_signature_phase() -> void:
	var duel := get_tree().current_scene as OnlineDuel
	var me := duel.local_fighter
	var them := duel.remote_fighter
	var rig := them.get_node("VisualRig") as PlayerAnimationController
	var abilities := them.get_node("AbilityController") as AbilityController
	for element: StringName in [&"water", &"shadow"]:
		_check(await _wait_until(func() -> bool: return rig.get_model_element() == element, 10.0), "the host's fighter turns to %s" % element)
		await _wait_until(func() -> bool: return me.is_grounded() and not me.is_staggered() and not me.is_knocked_down())
		me.global_position = Vector3(0.0, 0.1, -1.0)
		me.velocity = Vector3.ZERO
		var slot: StringName = &"c" if element == &"water" else &"f"
		_check(await _wait_until(func() -> bool: return abilities.is_active(slot), 8.0), "its signature move plays on the client")
		if element == &"water":
			_check(await _wait_until(func() -> bool: return me.is_slowed(), 3.0), "the pool slows the client's own fighter")
			_check(await _wait_until(func() -> bool: return StatusEffects.for_target(me).frozen_left > 0.0, 4.0), "and freezes it")
		else:
			_check(await _wait_until(func() -> bool: return me.is_leashed(), 3.0), "the client's own fighter is stitched")
			_check(await _wait_until(func() -> bool: return not me.is_leashed(), 5.0), "and let go when the thread is pulled")
		_check(await _wait_until(func() -> bool: return not abilities.is_active(slot), 4.0), "the move is over on the client too")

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

func _cast_at(caster: CharacterMovement, target: CharacterMovement, ability_id: StringName = &"fire_light_rush") -> bool:
	var origin := caster.global_position + Vector3.UP * 1.3
	var aim := AimContext.new(origin, (target.global_position + Vector3.UP * 1.0 - origin).normalized())
	var abilities := caster.get_node("AbilityController") as AbilityController
	return abilities.begin_ability(ability_id, aim)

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

## Hit impacts (any tier) this process has played.
func _hit_impacts() -> int:
	var total := 0
	for id in HitFx.TIER_IDS:
		total += int(VfxSpawner.play_counts.get(StringName(id), 0))
	return total
