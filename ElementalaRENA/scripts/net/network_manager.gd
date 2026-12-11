extends Node
## Autoload "Network": hosts or joins a 1v1 online duel over ENet and keeps the lobby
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

const DEFAULT_PORT: int = 7777
const MAX_CLIENTS: int = 1
const ONLINE_DUEL_SCENE: String = "res://scenes/arenas/online_duel.tscn"
const MAIN_MENU_SCENE: String = "res://scenes/ui/main_menu.tscn"

## peer_id -> { "element": int }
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
	players = {1: {"element": _local_element()}}
	lobby_changed.emit()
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
	players.clear()
	in_match = false
	_round_ready.clear()
	_rematch_votes.clear()
	if was_online:
		session_ended.emit(reason)

## Tells the host which element this player picked (call again after changing it).
func update_local_element() -> void:
	if not is_online():
		return
	if multiplayer.is_server():
		players[1] = {"element": _local_element()}
		_broadcast_lobby()
	else:
		_register.rpc_id(1, _local_element())

func get_element(peer_id: int) -> int:
	return int(players.get(peer_id, {}).get("element", 0))

## Sorted ids: index 0 is the host, so every peer agrees on spawn points.
func get_peer_ids() -> Array[int]:
	var ids: Array[int] = []
	for id in players.keys():
		ids.append(int(id))
	ids.sort()
	return ids

func can_start() -> bool:
	return is_host() and players.size() == MAX_CLIENTS + 1

## Host only: moves everyone into the online duel with the host's map and round count.
func start_match() -> bool:
	if not can_start():
		return false
	var settings := _settings()
	var map_index := int(settings.get("map_index")) if settings != null else 0
	var rounds := int(settings.get("rounds_to_win")) if settings != null else 2
	_begin_match.rpc(map_index, rounds, players)
	return true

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
	_rematch_votes[peer_id] = true
	_rematch_status.rpc(_rematch_votes.size(), players.size())
	if _rematch_votes.size() >= players.size():
		_rematch_votes.clear()
		_round_ready.clear()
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
	get_tree().change_scene_to_file(ONLINE_DUEL_SCENE)

# --- RPCs -------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func _register(element: int) -> void:
	if not multiplayer.is_server():
		return
	players[multiplayer.get_remote_sender_id()] = {"element": clampi(element, 0, MatchSettings.ELEMENT_IDS.size() - 1)}
	_broadcast_lobby()

@rpc("authority", "call_remote", "reliable")
func _sync_lobby(lobby: Dictionary) -> void:
	players = lobby.duplicate(true)
	lobby_changed.emit()

@rpc("authority", "call_local", "reliable")
func _begin_match(map_index: int, rounds_to_win: int, lobby: Dictionary) -> void:
	players = lobby.duplicate(true)
	_round_ready.clear()
	_rematch_votes.clear()
	var settings := _settings()
	if settings != null:
		settings.set("map_index", map_index)
		settings.set("rounds_to_win", rounds_to_win)
		settings.call("start_new_match")
	in_match = true
	get_tree().paused = false
	get_tree().change_scene_to_file(ONLINE_DUEL_SCENE)

# --- Connection events ------------------------------------------------------------------

func _broadcast_lobby() -> void:
	_sync_lobby.rpc(players)
	lobby_changed.emit()

func _on_peer_connected(id: int) -> void:
	if multiplayer.is_server() and in_match:
		# A duel is already running; a late joiner can't take part.
		(multiplayer.multiplayer_peer as ENetMultiplayerPeer).disconnect_peer(id)

func _on_peer_disconnected(id: int) -> void:
	if not players.has(id):
		return
	players.erase(id)
	if in_match:
		_end_match("Your opponent left the match.")
	else:
		_broadcast_lobby()

func _on_connected_to_server() -> void:
	connection_succeeded.emit()
	_register.rpc_id(1, _local_element())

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
		get_tree().change_scene_to_file(MAIN_MENU_SCENE)

func _local_element() -> int:
	var settings := _settings()
	return int(settings.get("player_element")) if settings != null else 0

func _settings() -> Node:
	return get_tree().root.get_node_or_null(^"MatchSettings")
