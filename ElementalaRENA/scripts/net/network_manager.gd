extends Node
## Autoload "Network": hosts or joins an online match (1v1 modes, or up to four players in
## Free-for-all and 2 vs 2, D47) over ENet and keeps the lobby
## (who is connected and which element each picked). The host is the authority for
## damage; each player is the authority for their own fighter's movement and casts.

signal lobby_changed
signal connection_succeeded
signal connection_failed
## Fired when the session ends for any reason (host left, client left, leave()).
signal session_ended(reason: String)
## Both players have loaded this round's arena: start the countdown now.
signal round_start
signal rematch_votes_changed(votes: int, needed: int)
## The host decided a round (D47): `winner` is the winning side (see side_of; -1 = nobody),
## `scores` side -> rounds won, `match_over` once someone reached rounds_to_win.
signal round_result(winner: int, scores: Dictionary, match_over: bool, headline: String)
## A player left mid-match (D49): their fighter drops out; the match goes on.
signal player_left(peer_id: int)
## Everyone on the other side(s) left (D49): `winner` side wins the match by forfeit.
signal match_forfeited(winner: int)

const DEFAULT_PORT: int = 7777
## Up to four players online: the host and three friends (D47).
const MAX_CLIENTS: int = 3
## Modes that can be played online, in lobby order (MatchSettings.GameMode). Gauntlet (vs AI) and
## 3 vs 3 (six players) stay offline.
const ONLINE_MODES: Array[int] = [MatchSettings.GameMode.DUEL, MatchSettings.GameMode.KING_OF_THE_HILL,
	MatchSettings.GameMode.ELEMENT_DRAFT, MatchSettings.GameMode.FFA, MatchSettings.GameMode.TEAMS_2V2]
## The online mode the host picked (shared with everyone through the lobby).
var mode: int = MatchSettings.GameMode.DUEL
## Host: rounds won per side this match.
var _scores: Dictionary = {}
## The offline mode to put back when the session ends (an online match borrows MatchSettings.game_mode).
var _offline_mode: int = -1

## UPnP (D48): when hosting, ask the router to forward the port automatically so friends can
## join the public IP without manual port forwarding. Runs on a thread (discovery takes ~2 s);
## skipped in headless runs (tests). `ok` false = the router refused or has no UPnP.
signal upnp_finished(ok: bool, public_ip: String, port: int)
var upnp_enabled: bool = true
var _upnp: UPNP
var _upnp_port: int = 0
var _upnp_thread: Thread
## The host's public address once UPnP opened the port ("" otherwise).
var public_address: String = ""

func _start_upnp(port: int) -> void:
	if not upnp_enabled or DisplayServer.get_name() == "headless" or _upnp_thread != null:
		return
	_upnp_thread = Thread.new()
	_upnp_thread.start(_upnp_work.bind(port))

## Thread body: discover the router, map UDP `port` to this PC, read the public IP.
func _upnp_work(port: int) -> void:
	var upnp := UPNP.new()
	var ok := upnp.discover(2000, 2, "InternetGatewayDevice") == UPNP.UPNP_RESULT_SUCCESS
	ok = ok and upnp.get_gateway() != null and upnp.get_gateway().is_valid_gateway()
	ok = ok and upnp.add_port_mapping(port, port, "Elemental Arena", "UDP", 0) == UPNP.UPNP_RESULT_SUCCESS
	var address := upnp.query_external_address() if ok else ""
	_upnp_done.call_deferred(upnp if ok else null, port, address)

func _upnp_done(upnp: UPNP, port: int, address: String) -> void:
	if _upnp_thread != null:
		_upnp_thread.wait_to_finish()
		_upnp_thread = null
	if not is_host():
		# Stopped hosting while the router was asked: take the mapping back down.
		if upnp != null:
			upnp.delete_port_mapping(port, "UDP")
		return
	_upnp = upnp
	_upnp_port = port if upnp != null else 0
	public_address = address
	upnp_finished.emit(upnp != null, address, port)

func _stop_upnp() -> void:
	if _upnp != null and _upnp_port > 0:
		_upnp.delete_port_mapping(_upnp_port, "UDP")
	_upnp = null
	_upnp_port = 0
	public_address = ""

func _exit_tree() -> void:
	_stop_upnp()
	if _upnp_thread != null:
		_upnp_thread.wait_to_finish()
const ONLINE_DUEL_SCENE: String = "res://scenes/arenas/online_duel.tscn"
const MAIN_MENU_SCENE: String = "res://scenes/ui/main_menu.tscn"

## peer_id -> { "element": int, "name": String }
var players: Dictionary = {}
var in_match: bool = false
## Tests set this so the round starts without the 3-2-1 countdown.
var skip_countdown: bool = false
## Host: peers whose arena has loaded for the round being started.
var _round_ready: Dictionary = {}
var _rematch_votes: Dictionary = {}
## True while the host applies a hit a client reported (so it isn't routed again).
var applying_remote_hit: bool = false
## Why the last online match ended early (shown once on the title screen).
var last_end_reason: String = ""

func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

func is_online() -> bool:
	var peer := multiplayer.multiplayer_peer
	return peer != null and not (peer is OfflineMultiplayerPeer) \
		and peer.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED

func is_host() -> bool:
	return is_online() and multiplayer.is_server()

## Clients never resolve damage themselves; the host does and sends health out.
func blocks_local_damage() -> bool:
	return is_online() and not multiplayer.is_server()

func local_id() -> int:
	return multiplayer.get_unique_id() if is_online() else 1

func host(port: int = DEFAULT_PORT) -> Error:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_server(port, MAX_CLIENTS)
	if error != OK:
		return error
	multiplayer.multiplayer_peer = peer
	players = {1: {"element": _local_element(), "name": _local_name()}}
	lobby_changed.emit()
	_start_upnp(port)
	return OK

func join(address: String, port: int = DEFAULT_PORT) -> Error:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_client(address.strip_edges() if not address.strip_edges().is_empty() else "127.0.0.1", port)
	if error != OK:
		return error
	multiplayer.multiplayer_peer = peer
	return OK

## Closes the connection (if any) and forgets the lobby.
func leave(reason: String = "") -> void:
	var was_online := is_online() or not players.is_empty()
	var peer := multiplayer.multiplayer_peer
	if peer != null and not (peer is OfflineMultiplayerPeer):
		peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_stop_upnp()
	players.clear()
	in_match = false
	_round_ready.clear()
	_rematch_votes.clear()
	_scores.clear()
	var settings := _settings()
	if _offline_mode >= 0 and settings != null:
		settings.set("game_mode", _offline_mode)
	_offline_mode = -1
	if was_online:
		session_ended.emit(reason)

## Tells the host which element this player picked (call again after changing it).
func update_local_element() -> void:
	if not is_online():
		return
	if multiplayer.is_server():
		players[1] = {"element": _local_element(), "name": _local_name()}
		_broadcast_lobby()
	else:
		_register.rpc_id(1, _local_element(), _local_name())

func get_element(peer_id: int) -> int:
	return int(players.get(peer_id, {}).get("element", 0))

## The name a peer chose ("Player <n>" if they gave none).
func get_player_name(peer_id: int) -> String:
	var chosen := str(players.get(peer_id, {}).get("name", ""))
	if not chosen.is_empty():
		return chosen
	var ids := get_peer_ids()
	return "Player %d" % (ids.find(peer_id) + 1 if ids.has(peer_id) else peer_id)

## Sorted ids: index 0 is the host, so every peer agrees on spawn points.
func get_peer_ids() -> Array[int]:
	var ids: Array[int] = []
	for id in players.keys():
		ids.append(int(id))
	ids.sort()
	return ids

## How many players `for_mode` takes: [fewest, most].
static func players_for(for_mode: int) -> Vector2i:
	match for_mode:
		MatchSettings.GameMode.FFA:
			return Vector2i(3, 4)
		MatchSettings.GameMode.TEAMS_2V2:
			return Vector2i(4, 4)
	return Vector2i(2, 2)

func is_team_mode() -> bool:
	return mode == MatchSettings.GameMode.TEAMS_2V2

func is_multi_fighter() -> bool:
	return mode == MatchSettings.GameMode.FFA or mode == MatchSettings.GameMode.TEAMS_2V2

## Host: picks the online mode (shared through the lobby).
func set_mode(new_mode: int) -> void:
	if not is_host() or in_match or not ONLINE_MODES.has(new_mode):
		return
	mode = new_mode
	_broadcast_lobby()

func can_start() -> bool:
	var needed := players_for(mode)
	return is_host() and players.size() >= needed.x and players.size() <= needed.y

## Why the host can't start yet ("" when it can).
func start_blocker() -> String:
	var needed := players_for(mode)
	if players.size() < needed.x:
		return "%s needs %s players (%d here)." % [MatchSettings.MODE_NAMES[mode], str(needed.x) if needed.x == needed.y else "%d-%d" % [needed.x, needed.y], players.size()]
	if players.size() > needed.y:
		return "%s is for %d players; %d are here. Pick Free-for-all or 2 vs 2." % [MatchSettings.MODE_NAMES[mode], needed.y, players.size()]
	return ""

## The side a peer plays for: its team in 2 vs 2, else itself (its peer id).
func side_of(peer_id: int) -> int:
	if is_team_mode():
		return int(players.get(peer_id, {}).get("team", 1))
	return peer_id

## The element a peer fights with this round (its Element Draft deck, else its pick).
func round_element(peer_id: int, round_number: int) -> int:
	var deck: Array = players.get(peer_id, {}).get("deck", [])
	if mode == MatchSettings.GameMode.ELEMENT_DRAFT and not deck.is_empty():
		return int(deck[(round_number - 1) % deck.size()])
	return get_element(peer_id)

## Host only: moves everyone into the online match with the host's map, round count and mode.
func start_match() -> bool:
	if not can_start():
		return false
	var settings := _settings()
	var map_index := int(settings.get("map_index")) if settings != null else 0
	var rounds := int(settings.get("rounds_to_win")) if settings != null else 2
	# Teams by join order (host + third vs second + fourth) and a shuffled draft deck each.
	var ids := get_peer_ids()
	for index in range(ids.size()):
		var entry: Dictionary = players[ids[index]]
		entry["team"] = (index % 2) + 1
		var deck: Array = []
		for element in range(MatchSettings.ELEMENT_IDS.size()):
			deck.append(element)
		deck.shuffle()
		entry["deck"] = deck
	_scores.clear()
	_begin_match.rpc(map_index, rounds, players, mode)
	return true

# --- Round results (the host decides, D47) ----------------------------------------------

## Host only: a round was decided (`winner` side, -1 = nobody). Scores it and tells everyone.
func report_round_end(winner: int, headline: String = "K.O.") -> void:
	if not is_host():
		return
	if winner >= 0:
		_scores[winner] = int(_scores.get(winner, 0)) + 1
	var settings := _settings()
	var needed := int(settings.get("rounds_to_win")) if settings != null else 2
	var over := false
	for side in _scores:
		over = over or int(_scores[side]) >= needed
	_round_result.rpc(winner, _scores, over, headline)

@rpc("authority", "call_local", "reliable")
func _round_result(winner: int, scores: Dictionary, over: bool, headline: String) -> void:
	round_result.emit(winner, scores, over, headline)

# --- Hits (attacker decides, host applies) --------------------------------------------

## Called by DamageService for every direct hit. Returns DamageService.ROUTE_*.
## - Hits by a fighter someone else controls are dropped: that player's machine decides them.
## - A client's own hits are sent to the host to apply, with instant local feedback.
## - The host applies its own hits (and everything when offline).
func route_hit(target: Node, amount: float, source: Node, push: Vector3, knockback: float, knockup: float,
		stun: float, color: Color, feel: float, knockdown: float, freeze: float) -> int:
	if not is_online() or applying_remote_hit:
		return DamageService.ROUTE_APPLY
	var attacker := DamageService.find_movement(source)
	var sync := attacker.get_node_or_null("NetSync") as NetworkFighterSync if attacker != null else null
	if sync == null:
		return DamageService.ROUTE_APPLY
	if attacker.net_puppet:
		return DamageService.ROUTE_DROP
	if multiplayer.is_server():
		return DamageService.ROUTE_APPLY
	var health := HealthComponent.find_on(target)
	if health == null or not health.is_alive() or not DamageService.can_damage(source, health):
		return DamageService.ROUTE_DROP
	var victim := health.get_parent() as Node3D
	if victim == null:
		return DamageService.ROUTE_DROP
	sync.report_hit(victim, amount, push, knockback, knockup, stun, color, feel, knockdown, freeze)
	var feel_node := get_tree().root.get_node_or_null(^"GameFeel")
	if feel_node != null:
		feel_node.call("on_hit", victim.global_position, amount, color, feel)
	return DamageService.ROUTE_SENT

## A stone wall or pillar smashed on this machine breaks on every other one too (see StoneWall.smash).
func broadcast_smash(stone: Node3D, victim: Node3D) -> void:
	var scene := get_tree().current_scene
	if scene == null or not scene.is_ancestor_of(stone):
		return
	var victim_path := scene.get_path_to(victim) if victim != null and scene.is_ancestor_of(victim) else NodePath("")
	_smash_rpc.rpc(scene.get_path_to(stone), victim_path)

@rpc("any_peer", "call_remote", "reliable")
func _smash_rpc(stone_path: NodePath, victim_path: NodePath) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var stone := scene.get_node_or_null(stone_path) as Node3D
	var victim := scene.get_node_or_null(victim_path) as Node3D if not victim_path.is_empty() else null
	StoneWall.smash(stone, victim, true)

# --- Rounds and rematches ---------------------------------------------------------------

## Each peer calls this once its arena for the round has loaded.
func mark_round_ready() -> void:
	if not is_online():
		round_start.emit()
	elif multiplayer.is_server():
		_on_round_ready(1)
	else:
		_round_ready_rpc.rpc_id(1)

@rpc("any_peer", "call_remote", "reliable")
func _round_ready_rpc() -> void:
	if multiplayer.is_server():
		_on_round_ready(multiplayer.get_remote_sender_id())

func _on_round_ready(peer_id: int) -> void:
	_round_ready[peer_id] = true
	if _round_ready.size() >= players.size():
		_round_ready.clear()
		_start_round.rpc()

@rpc("authority", "call_local", "reliable")
func _start_round() -> void:
	round_start.emit()

## Both players must ask for a rematch; then everyone restarts the match together.
func request_rematch() -> void:
	if multiplayer.is_server():
		_on_rematch_vote(1)
	else:
		_rematch_vote_rpc.rpc_id(1)

@rpc("any_peer", "call_remote", "reliable")
func _rematch_vote_rpc() -> void:
	if multiplayer.is_server():
		_on_rematch_vote(multiplayer.get_remote_sender_id())

func _on_rematch_vote(peer_id: int) -> void:
	if peer_id >= 0:
		_rematch_votes[peer_id] = true
	_rematch_status.rpc(_rematch_votes.size(), players.size())
	if _rematch_votes.size() >= players.size() and can_rematch():
		_rematch_votes.clear()
		_round_ready.clear()
		_scores.clear()
		_do_rematch.rpc()

@rpc("authority", "call_local", "reliable")
func _rematch_status(votes: int, needed: int) -> void:
	rematch_votes_changed.emit(votes, needed)

@rpc("authority", "call_local", "reliable")
func _do_rematch() -> void:
	var settings := _settings()
	if settings != null:
		settings.call("start_new_match")
	get_tree().paused = false
	LoadingScreen.change_scene(ONLINE_DUEL_SCENE)

# --- RPCs -------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func _register(element: int, player_name: String = "") -> void:
	if not multiplayer.is_server():
		return
	players[multiplayer.get_remote_sender_id()] = {"element": clampi(element, 0, MatchSettings.ELEMENT_IDS.size() - 1),
		"name": MatchSettings.clean_name(player_name)}
	_broadcast_lobby()

@rpc("authority", "call_remote", "reliable")
func _sync_lobby(lobby: Dictionary, lobby_mode: int = MatchSettings.GameMode.DUEL) -> void:
	mode = lobby_mode
	players = lobby.duplicate(true)
	lobby_changed.emit()

@rpc("authority", "call_local", "reliable")
func _begin_match(map_index: int, rounds_to_win: int, lobby: Dictionary, match_mode: int = MatchSettings.GameMode.DUEL) -> void:
	players = lobby.duplicate(true)
	mode = match_mode
	_round_ready.clear()
	_rematch_votes.clear()
	var settings := _settings()
	if settings != null:
		settings.set("map_index", map_index)
		settings.set("rounds_to_win", rounds_to_win)
		# The online match borrows the offline mode setting (Draft locks element keys, etc.).
		if _offline_mode < 0:
			_offline_mode = int(settings.get("game_mode"))
		settings.set("game_mode", match_mode)
		settings.set("training_mode", false)
		settings.call("start_new_match")
	in_match = true
	get_tree().paused = false
	LoadingScreen.change_scene(ONLINE_DUEL_SCENE)

# --- Connection events ------------------------------------------------------------------

func _broadcast_lobby() -> void:
	_sync_lobby.rpc(players, mode)
	lobby_changed.emit()

func _on_peer_connected(id: int) -> void:
	if multiplayer.is_server() and in_match:
		# A duel is already running; a late joiner can't take part.
		(multiplayer.multiplayer_peer as ENetMultiplayerPeer).disconnect_peer(id)

## A player dropped (D49). In the lobby: update it. In a match: the others play on without them
## (their fighter leaves the round); the host makes sure they can't hold up the next round or a
## rematch, and if only one side is left it wins by forfeit. The host leaving still ends the match
## (_on_server_disconnected): it runs the match.
func _on_peer_disconnected(id: int) -> void:
	if not players.has(id) or (id == 1 and not multiplayer.is_server()):
		return
	players.erase(id)
	_round_ready.erase(id)
	_rematch_votes.erase(id)
	if not in_match:
		_broadcast_lobby()
		return
	player_left.emit(id)
	if not multiplayer.is_server():
		return
	if not _round_ready.is_empty() and _round_ready.size() >= players.size():
		_round_ready.clear()
		_start_round.rpc()
	if not _rematch_votes.is_empty():
		_on_rematch_vote(-1)   # recount: the rest may all have voted already
	var sides: Dictionary = {}
	for peer in players:
		sides[side_of(int(peer))] = true
	if sides.size() <= 1:
		_forfeit.rpc(int(sides.keys()[0]) if sides.size() == 1 else -1)

@rpc("authority", "call_local", "reliable")
func _forfeit(winner: int) -> void:
	match_forfeited.emit(winner)

## True when a rematch can still happen (at least two players left).
func can_rematch() -> bool:
	return players.size() >= 2

func _on_connected_to_server() -> void:
	connection_succeeded.emit()
	_register.rpc_id(1, _local_element(), _local_name())

func _on_connection_failed() -> void:
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	connection_failed.emit()

func _on_server_disconnected() -> void:
	if in_match:
		_end_match("The host closed the match.")
	else:
		leave("The host closed the lobby.")

func _end_match(reason: String) -> void:
	last_end_reason = reason
	leave(reason)
	get_tree().paused = false
	var feel := get_tree().root.get_node_or_null(^"GameFeel")
	if feel != null:
		feel.call("reset_time")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if get_tree().current_scene != null and get_tree().current_scene.scene_file_path == ONLINE_DUEL_SCENE:
		LoadingScreen.change_scene(MAIN_MENU_SCENE)

func _local_element() -> int:
	var settings := _settings()
	return int(settings.get("player_element")) if settings != null else 0

func _local_name() -> String:
	var settings := _settings()
	return MatchSettings.clean_name(str(settings.get("player_name"))) if settings != null else ""

func _settings() -> Node:
	return get_tree().root.get_node_or_null(^"MatchSettings")
