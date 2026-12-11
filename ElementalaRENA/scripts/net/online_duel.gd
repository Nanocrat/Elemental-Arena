class_name OnlineDuel
extends Node3D
## Online 1v1: builds the chosen map, spawns one player fighter per connected peer and hands
## the round flow to ArenaMatch. Every peer spawns the same nodes with the same names
## ("Fighter_<peer id>"), so RPCs line up without a spawner.

const PLAYER_SCENE: PackedScene = preload("res://scenes/actors/player/player.tscn")
const ENVIRONMENTS: Array[String] = ["res://scenes/arenas/valley_environment.tscn", "res://scenes/arenas/arena_environment.tscn",
	"res://scenes/arenas/caldera_environment.tscn", "res://scenes/arenas/harbor_environment.tscn", "res://scenes/arenas/dojo_environment.tscn"]
## Spawn [position, yaw] per map, host first.
const SPAWNS: Array = [
	[[Vector3(0.0, 3.0, 22.0), 0.0], [Vector3(0.0, 3.0, -22.0), PI]],
	[[Vector3(0.0, 0.05, 9.0), 0.0], [Vector3(0.0, 0.05, -9.0), PI]],
	[[Vector3(0.0, 2.0, 17.0), 0.0], [Vector3(0.0, 2.0, -17.0), PI]],
	[[Vector3(0.0, 2.0, 17.0), 0.0], [Vector3(0.0, 2.0, -17.0), PI]],
	[[Vector3(0.0, 2.0, 17.0), 0.0], [Vector3(0.0, 2.0, -17.0), PI]],
]

var local_fighter: CharacterMovement
var remote_fighter: CharacterMovement
var match_node: ArenaMatch

func _ready() -> void:
	var network := get_tree().root.get_node_or_null(^"Network")
	var settings := get_tree().root.get_node_or_null(^"MatchSettings")
	if network == null or not bool(network.call("is_online")):
		push_warning("OnlineDuel opened without a connection; returning to the menu.")
		get_tree().change_scene_to_file.call_deferred("res://scenes/ui/main_menu.tscn")
		return
	var map_index := clampi(int(settings.get("map_index")) if settings != null else 0, 0, ENVIRONMENTS.size() - 1)
	add_child((load(ENVIRONMENTS[map_index]) as PackedScene).instantiate())
	var ids: Array[int] = network.call("get_peer_ids")
	var local_id := multiplayer.get_unique_id()
	for index in range(ids.size()):
		var spawn: Array = SPAWNS[map_index][mini(index, 1)]
		var fighter := _spawn_fighter(ids[index], ids[index] == local_id, int(network.call("get_element", ids[index])), spawn[0], spawn[1])
		# Both come from the player scene (team 1); give each its own team so they can hit each other.
		HealthComponent.find_on(fighter).team_id = index + 1
		if ids[index] == local_id:
			local_fighter = fighter
		else:
			remote_fighter = fighter
	if local_fighter == null or remote_fighter == null:
		push_error("OnlineDuel needs exactly two players.")
		return
	match_node = ArenaMatch.new()
	match_node.name = "ArenaMatch"
	match_node.online = true
	match_node.countdown_enabled = not bool(network.get("skip_countdown"))
	match_node.player_path = NodePath("../" + String(local_fighter.name))
	match_node.opponent_path = NodePath("../" + String(remote_fighter.name))
	add_child(match_node)

func _spawn_fighter(peer_id: int, is_local: bool, element: int, position: Vector3, yaw: float) -> CharacterMovement:
	var fighter := PLAYER_SCENE.instantiate() as CharacterMovement
	fighter.name = "Fighter_%d" % peer_id
	if not is_local:
		# Someone else drives this one: no camera, no local input.
		var rig := fighter.get_node_or_null("CameraRig")
		if rig != null:
			fighter.remove_child(rig)
			rig.free()
		var combo := fighter.get_node_or_null("BasicAttackComboController") as BasicAttackComboController
		if combo != null:
			combo.listen_for_player_input = false
	var sync := NetworkFighterSync.new()
	sync.name = "NetSync"
	fighter.add_child(sync)
	# Recursive, so set it once every child (NetSync included) is in place.
	fighter.set_multiplayer_authority(peer_id)
	add_child(fighter)
	fighter.global_position = position
	fighter.rotation.y = yaw
	var input := fighter.get_node_or_null("PlayerInput") as PlayerInput
	if input != null:
		if not is_local:
			input.set_process(false)
			input.set_process_unhandled_input(false)
		input.select_element(element)
	return fighter
