extends Node
## Autoload "Network": hosts or joins a 1v1 online duel over ENet and keeps the lobby
## (who is connected and which element each picked). The host is the authority for
## damage; each player is the authority for their own fighter's movement and casts.

signal lobby_changed
signal connection_succeeded
signal connection_failed
## Fired when the session ends for any reason (host left, client left, leave()).
signal session_ended(reason: String)

const DEFAULT_PORT: int = 7777
const MAX_CLIENTS: int = 1
const ONLINE_DUEL_SCENE: String = "res://scenes/arenas/online_duel.tscn"
const MAIN_MENU_SCENE: String = "res://scenes/ui/main_menu.tscn"

## peer_id -> { "element": int }
var players: Dictionary = {}
var in_match: bool = false
## Tests set this so the round starts without the 3-2-1 countdown.
var skip_countdown: bool = false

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

# --- RPCs -------------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func _register(element: int) -> void:
	if not multiplayer.is_server():
		return
	players[multiplayer.get_remote_sender_id()] = {"element": clampi(element, 0, 3)}
	_broadcast_lobby()

@rpc("authority", "call_remote", "reliable")
func _sync_lobby(lobby: Dictionary) -> void:
	players = lobby.duplicate(true)
	lobby_changed.emit()

@rpc("authority", "call_local", "reliable")
func _begin_match(map_index: int, rounds_to_win: int, lobby: Dictionary) -> void:
	players = lobby.duplicate(true)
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
