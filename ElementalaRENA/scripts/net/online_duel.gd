class_name OnlineDuel
extends Node3D
## An online match: builds the chosen map, spawns one player fighter per connected peer and hands
## the round flow to ArenaMatch. Every peer spawns the same nodes with the same names
## ("Fighter_<peer id>"), so RPCs line up without a spawner. 1v1 modes (Duel, King of the Hill,
## Element Draft) use the map's two duel spawns; Free-for-all and 2 vs 2 (up to four players,
## D47) are placed by ArenaMatch like its offline multi-fighter modes.

const PLAYER_SCENE: PackedScene = preload("res://scenes/actors/player/player.tscn")
const ENVIRONMENTS: Array[String] = ["res://scenes/arenas/verdant_art_environment.tscn", "res://scenes/arenas/colosseum_art_environment.tscn",
	"res://scenes/arenas/caldera_environment.tscn", "res://scenes/arenas/frostbound_art_environment.tscn", "res://scenes/arenas/dojo_v3_environment.tscn"]
## Spawn [position, yaw] per map, host first.
const SPAWNS: Array = [
	[[Vector3(0.0, 3.0, 22.0), 0.0], [Vector3(0.0, 3.0, -22.0), PI]],
	[[Vector3(0.0, 0.05, 9.0), 0.0], [Vector3(0.0, 0.05, -9.0), PI]],
	[[Vector3(0.0, 2.0, 17.0), 0.0], [Vector3(0.0, 2.0, -17.0), PI]],
	[[Vector3(0.0, 2.0, 17.0), 0.0], [Vector3(0.0, 2.0, -17.0), PI]],
	[[Vector3(0.0, 2.0, 17.0), 0.0], [Vector3(0.0, 2.0, -17.0), PI]],
]

var local_fighter: CharacterMovement
## The first other player (the rival plate in 1v1 modes).
var remote_fighter: CharacterMovement
## Every fighter, in peer-id order (host first).
var all_fighters: Array[Node3D] = []
var match_node: ArenaMatch

const ENEMY_TAG: Color = Color(1.0, 0.42, 0.38)
const ALLY_TAG: Color = Color(0.45, 0.75, 1.0)
## Enemies wear the recoloured rival models of the AI rivals (D32) so they stand out.
const RIVAL_SCENE: PackedScene = preload("res://scenes/actors/enemies/ai_fighter.tscn")

func _ready() -> void:
	var network := get_tree().root.get_node_or_null(^"Network")
	var settings := get_tree().root.get_node_or_null(^"MatchSettings")
	if network == null or not bool(network.call("is_online")):
		push_warning("OnlineDuel opened without a connection; returning to the menu.")
		get_tree().change_scene_to_file.call_deferred("res://scenes/ui/main_menu.tscn")
		return
	var map_index := clampi(int(settings.get("map_index")) if settings != null else 0, 0, ENVIRONMENTS.size() - 1)
	var round_number := int(settings.get("round_number")) if settings != null else 1
	add_child((load(ENVIRONMENTS[map_index]) as PackedScene).instantiate())
	var ids: Array[int] = network.call("get_peer_ids")
	var local_id := multiplayer.get_unique_id()
	var teams := bool(network.call("is_team_mode"))
	var tags := NameTags.new()
	for index in range(ids.size()):
		var spawn: Array = SPAWNS[map_index][index % 2]
		var element := int(network.call("round_element", ids[index], round_number))
		var enemy := ids[index] != local_id and (not teams or int(network.call("side_of", ids[index])) != int(network.call("side_of", local_id)))
		var fighter := _spawn_fighter(ids[index], ids[index] == local_id, element, spawn[0], spawn[1], enemy)
		if ids[index] != local_id:
			tags.add_tag(fighter, String(network.call("get_player_name", ids[index])), ENEMY_TAG if enemy else ALLY_TAG)
		# Every player comes from the player scene (team 1): give each side its own team so they
		# can hit each other (2 vs 2: the two teams; otherwise one per player).
		HealthComponent.find_on(fighter).team_id = int(network.call("side_of", ids[index])) if teams else index + 1
		all_fighters.append(fighter)
		if ids[index] == local_id:
			local_fighter = fighter
		elif remote_fighter == null:
			remote_fighter = fighter
	if local_fighter == null or remote_fighter == null:
		# Everyone else left while this round was loading: there is nobody to play.
		network.call("finish_alone")
		return
	match_node = ArenaMatch.new()
	match_node.name = "ArenaMatch"
	match_node.online = true
	match_node.online_fighters = all_fighters
	match_node.countdown_enabled = not bool(network.get("skip_countdown"))
	match_node.player_path = NodePath("../" + String(local_fighter.name))
	match_node.opponent_path = NodePath("../" + String(remote_fighter.name))
	add_child(match_node)
	var tag_layer := CanvasLayer.new()
	tag_layer.name = "NameTags"
	tag_layer.layer = 0   # under the HUD, whose blind darkness must cover the names
	add_child(tag_layer)
	tag_layer.add_child(tags)

## The peer that drives `fighter` (its multiplayer authority).
static func peer_of(fighter: Node) -> int:
	return fighter.get_multiplayer_authority() if fighter != null else 0

static func rival_models() -> Dictionary:
	var rival := RIVAL_SCENE.instantiate()
	var models := (rival.get_node("VisualRig") as PlayerAnimationController).element_models.duplicate()
	rival.free()
	return models

func _spawn_fighter(peer_id: int, is_local: bool, element: int, position: Vector3, yaw: float, enemy: bool = false) -> CharacterMovement:
	var fighter := PLAYER_SCENE.instantiate() as CharacterMovement
	fighter.name = "Fighter_%d" % peer_id
	var visual := fighter.get_node_or_null("VisualRig") as PlayerAnimationController
	if enemy and visual != null:
		visual.element_models = rival_models()
	if not is_local:
		# Someone else drives this one: no camera, no local input.
		var rig := fighter.get_node_or_null("CameraRig")
		if rig != null:
			fighter.remove_child(rig)
			rig.free()
		# Nor this machine's camera as its aim (guards and held shots ask for it every frame).
		var own_aim := fighter.get_node("AimProvider")
		fighter.remove_child(own_aim)
		own_aim.free()
		var aim := NetAimProvider.new()
		aim.name = "AimProvider"
		fighter.add_child(aim)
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
