class_name ArenaMatch
extends Node
## Runs a best-of-N duel: countdown, fight, slow-motion knockout, round results, match end,
## plus the HUD and pause menu. Rounds reload the arena scene; the score lives in MatchSettings.

enum State { COUNTDOWN, FIGHTING, KNOCKOUT, ROUND_OVER, MATCH_OVER }

const MAIN_MENU_SCENE: String = "res://scenes/ui/main_menu.tscn"
const AI_FIGHTER_SCENE: String = "res://scenes/actors/enemies/ai_fighter.tscn"
## Team ids in team modes (HealthComponent.team_id): yours and the enemy's. Free-for-all uses 0 (hostile to all).
const PLAYER_TEAM: int = 1
const ENEMY_TEAM: int = 2

signal round_ended(player_won: bool)

@export var player_path: NodePath
@export var opponent_path: NodePath
@export var show_crosshair: bool = true
## Tests turn this off to start fighting immediately.
@export var countdown_enabled: bool = true
## Online duel: the pause menu doesn't stop the game, and leaving closes the connection.
@export var online: bool = false
## Online: every player's fighter, in peer-id order (OnlineDuel). Empty offline.
var online_fighters: Array[Node3D] = []
## Online: set by the host's round result before the knockout plays out (D47).
var _online_match_over: bool = false
## Online: why the connection ended, for an end screen that is still to come.
var _end_note: String = ""
@export_range(0.05, 1.0, 0.05) var knockout_time_scale: float = 0.2
@export_range(0.2, 4.0, 0.1) var knockout_real_seconds: float = 1.6

var player: Node3D
var opponent: Node3D
## Every fighter in the match: the player, the rival, then any bots (free-for-all and team modes).
var fighters: Array[Node3D] = []
var state: State = State.COUNTDOWN
## Kept for older callers/tests: true once this round has been decided.
var match_over: bool = false

var _settings: Node
var _player_health: HealthComponent
var _opponent_health: HealthComponent
var _player_abilities: AbilityController
var _opponent_abilities: AbilityController
var _hud: MatchHud
var _message: Label
var _sub_message: Label
var _fade: ColorRect
var _pause_layer: CanvasLayer
var _pause_menu: Control
var _settings_panel: SettingsPanel
var _move_list: MoveListPanel
var _end_layer: CanvasLayer
var _message_token: int = 0
var _rematch_button: Button
var _menu_button: Button
var _note_label: Label
## Training mode (offline only): no countdown or rounds; a knockout just refills both fighters.
var _training: bool = false
## Free-for-all or team match (offline, Grand Dojo): bots fill the extra seats.
var _multi: bool = false
var _teams: bool = false
## Where the player and rival started (the map's duel spawns), for computed multi-fighter spawns.
var _duel_spawns: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
## The mode being played (MatchSettings.GameMode; online and training are always DUEL).
var _mode: int = 0
## King of the Hill's shrine (null in other modes).
var _hill: HillZone

func _ready() -> void:
	player = get_node_or_null(player_path) as Node3D
	opponent = get_node_or_null(opponent_path) as Node3D
	if player == null or opponent == null:
		push_error("ArenaMatch needs both player_path and opponent_path.")
		return
	StoneWall.reset_names()
	HitFx.warm()
	var fighting: Array = []
	for fighter in get_tree().get_nodes_in_group(&"fighters"):
		var controller := fighter.get_node_or_null("AbilityController") as AbilityController
		if controller != null and controller.get_element() != null and not fighting.has(controller.get_element().element_id):
			fighting.append(controller.get_element().element_id)
	VfxSpawner.warm(fighting)
	var network := get_tree().root.get_node_or_null(^"Network")
	if online:
		_mode = int(network.get("mode")) if network != null else 0
	else:
		_mode = int(get_tree().root.get_node(^"MatchSettings").call("active_mode")) if get_tree().root.has_node(^"MatchSettings") else 0
	# Keep running while paused so the pause key can unpause; gameplay timers below opt out.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_settings = get_tree().root.get_node_or_null(^"MatchSettings")
	var feel := get_tree().root.get_node_or_null(^"GameFeel")
	if feel != null:
		feel.call("reset_time")
	_player_health = HealthComponent.find_on(player)
	_opponent_health = HealthComponent.find_on(opponent)
	_player_abilities = player.get_node_or_null("AbilityController") as AbilityController
	_opponent_abilities = opponent.get_node_or_null("AbilityController") as AbilityController
	_apply_rival_element()
	fighters = [player, opponent]
	if online and online_fighters.size() >= 2:
		fighters = online_fighters.duplicate()
	if online:
		_multi = network != null and bool(network.call("is_multi_fighter"))
		if _multi:
			_setup_online_multi_fighter(network)
	else:
		_multi = _settings != null and bool(_settings.call("is_multi_fighter"))
		if _multi:
			_setup_multi_fighter()
	if online and network != null:
		for fighter in fighters:
			var abilities := fighter.get_node_or_null("AbilityController") as AbilityController
			if abilities != null:
				abilities.set_ultimate_charge(float((network.get("round_charges") as Dictionary).get(OnlineDuel.peer_of(fighter), 0.0)))
	elif _settings != null and int(_settings.get("round_number")) > 1:
		if _player_abilities != null:
			_player_abilities.set_ultimate_charge(float(_settings.get("player_ultimate_charge")))
		if _opponent_abilities != null:
			_opponent_abilities.set_ultimate_charge(float(_settings.get("rival_ultimate_charge")))
	_training = not online and _settings != null and bool(_settings.get("training_mode"))
	_player_spawn = player.global_position
	_build_hud()
	_build_pause_menu()
	if _mode == MatchSettings.GameMode.KING_OF_THE_HILL:
		_setup_hill()
	if _mode == MatchSettings.GameMode.GAUNTLET and int(_settings.get("round_number")) > 1:
		_player_health.current_health = _player_health.maximum_health * clampf(float(_settings.get("player_carry_health")), 0.05, 1.0)
		_player_health.health_changed.emit(_player_health.current_health, _player_health.maximum_health)
	if _training:
		add_child(TrainingPanel.new(self))
		add_child(TrialsPanel.new(self))
	_track_stats()
	if online:
		# Online every machine sees the same K.O.s, but only the host decides the round (D47).
		for fighter in fighters:
			HealthComponent.find_on(fighter).depleted.connect(_on_online_fighter_down.bind(fighter))
		network.connect("round_result", _on_online_round_result)
		network.connect("player_left", _on_online_player_left)
		network.connect("match_forfeited", _on_online_forfeit)
	elif _multi:
		for fighter in fighters:
			HealthComponent.find_on(fighter).depleted.connect(_on_fighter_down.bind(fighter))
	else:
		_player_health.depleted.connect(_on_knockout.bind(false))
		_opponent_health.depleted.connect(_on_knockout.bind(true))
	_update_score_display()
	Sound.music("battle")
	create_tween().tween_property(_fade, "color:a", 0.0, 0.45)
	if online and bool(network.get("forfeited")):
		_on_online_forfeit(int(network.get("forfeit_winner")))   # decided while this arena loaded
	elif online:
		# Wait until both players have loaded this round, then everyone counts down together.
		_set_fighters_active(false)
		network.connect("round_start", _begin_online_round, CONNECT_ONE_SHOT)
		network.connect("rematch_votes_changed", _on_rematch_votes)
		_sub_message.text = "Waiting for your opponent…" if fighters.size() <= 2 else "Waiting for the other players…"
		_sub_message.visible = true
		network.call("mark_round_ready")
	elif countdown_enabled and not _training:
		_run_countdown()
	else:
		state = State.FIGHTING
		if _hill != null:
			_hill.active = true

func _begin_online_round() -> void:
	_sub_message.visible = false
	if countdown_enabled:
		_run_countdown()
	else:
		state = State.FIGHTING
		_set_fighters_active(true)

func _apply_rival_element() -> void:
	var brain := opponent.get_node_or_null("AIFighterBrain") as AIFighterBrain
	if brain == null or _settings == null:
		return
	brain.select_element((int(_settings.call("get_rival_element")) + 1) as AIFighterBrain.ElementChoice)
	brain.apply_difficulty(int(_settings.call("rival_difficulty")))

# --- King of the Hill -------------------------------------------------------------------

## The shrine goes in the middle, between the duel spawns, on the ground; holding it wins the round.
func _setup_hill() -> void:
	var centre := (player.global_position + opponent.global_position) * 0.5
	var ground := CombatQuery.ground_below(player, centre + Vector3.UP * 10.0, null, 0.0, 40.0)
	_hill = HillZone.new()
	_hill.name = "HillZone"
	_hill.position = (ground.position as Vector3) if not ground.is_empty() else centre
	_hill.setup(fighters, is_ally)
	get_parent().add_child.call_deferred(_hill)
	_hill.captured.connect(func(fighter: Node3D) -> void:
		if not online:
			_on_knockout(is_ally(fighter), "SHRINE TAKEN")
			return
		# Online only the host's shrine counts; everyone plays out its verdict (D47).
		var network := get_tree().root.get_node_or_null(^"Network")
		if network != null and bool(network.call("is_host")) and state == State.FIGHTING:
			network.call("report_round_end", int(network.call("side_of", OnlineDuel.peer_of(fighter))), "SHRINE TAKEN"))
	_hill.show_meter(_hud, player)

## King of the Hill's shrine, once placed (else null).
func get_hill() -> HillZone:
	return _hill

# --- Free-for-all and teams -------------------------------------------------------------

## Adds the bots, sets every fighter's team and puts everyone on the mode's spawns.
func _setup_multi_fighter() -> void:
	_teams = bool(_settings.call("is_team_mode"))
	var count := int(_settings.call("fighter_count"))
	var scene := load(AI_FIGHTER_SCENE) as PackedScene
	for slot in range(2, count):
		var bot := scene.instantiate() as Node3D
		bot.name = "Bot%d" % slot
		var brain := bot.get_node_or_null("AIFighterBrain") as AIFighterBrain
		if brain != null:
			brain.element_choice = AIFighterBrain.ElementChoice.RANDOM
		# The arena root is still readying its children, so bots live under this node; they
		# pause with the game like the other fighters (this node keeps running for the menu).
		bot.process_mode = Node.PROCESS_MODE_PAUSABLE
		add_child(bot)
		fighters.append(bot)
		if brain != null:
			brain.apply_difficulty(int(_settings.get("ai_difficulty")))
	# Teams: the player and the first bots against the rival and the rest.
	var allies: Array[Node3D] = [player]
	var enemies: Array[Node3D] = [opponent]
	for index in range(2, fighters.size()):
		(allies if _teams and allies.size() < int(count / 2.0) else enemies).append(fighters[index])
	var dojo := _find_marker_map()
	_duel_spawns = [player.global_position, opponent.global_position]
	for index in range(allies.size()):
		_set_team(allies[index], PLAYER_TEAM if _teams else 0)
		_place(allies[index], _spawn_for(dojo, true, index, fighters.find(allies[index])))
	for index in range(enemies.size()):
		_set_team(enemies[index], ENEMY_TEAM if _teams else 0)
		_place(enemies[index], _spawn_for(dojo, false, index, fighters.find(enemies[index])))
	if _teams:
		for fighter in fighters:
			if fighter != player:
				_add_team_marker(fighter, is_ally(fighter))

## Online Free-for-all / 2 vs 2 (D47): no bots, every seat is a player. Spawns are chosen from
## absolute facts (team id, peer order) so every machine puts everyone in the same place.
func _setup_online_multi_fighter(network: Node) -> void:
	_teams = bool(network.call("is_team_mode"))
	var dojo := _find_marker_map()
	_duel_spawns = [fighters[0].global_position, fighters[1].global_position]
	var per_team := {1: 0, 2: 0}
	for index in range(fighters.size()):
		var fighter := fighters[index]
		var spot: Vector3
		if _teams:
			var team := HealthComponent.find_on(fighter).team_id
			spot = _spawn_for(dojo, team == 1, int(per_team.get(team, 0)), index)
			per_team[team] = int(per_team.get(team, 0)) + 1
		else:
			spot = _spawn_for(dojo, true, index, index)
		_place(fighter, spot)
	if _teams:
		for fighter in fighters:
			if fighter != player:
				_add_team_marker(fighter, is_ally(fighter))

func _set_team(fighter: Node3D, team: int) -> void:
	var health := HealthComponent.find_on(fighter)
	if health != null:
		health.team_id = team

func _spawn_for(dojo: GreyboxArenaBuilder, ally_side: bool, side_index: int, fighter_index: int) -> Vector3:
	if dojo == null:
		return _computed_spawn(ally_side, side_index, fighter_index)
	if _teams:
		return dojo.team_spawn(0 if ally_side else 1, side_index)
	return dojo.ffa_spawn(fighter_index)

## Maps without authored spawns: free-for-all fighters on a ring around the arena centre, teams in
## two lines facing each other, sized from the duel spawns (the player's and the rival's start).
func _computed_spawn(ally_side: bool, side_index: int, fighter_index: int) -> Vector3:
	var half := maxf(Vector2(_duel_spawns[0].x - _duel_spawns[1].x, _duel_spawns[0].z - _duel_spawns[1].z).length() * 0.5, 8.0)
	var centre := (_duel_spawns[0] + _duel_spawns[1]) * 0.5
	var spot: Vector3
	if _teams:
		var axis := (_duel_spawns[0] - centre)
		axis.y = 0.0
		axis = axis.normalized() if axis.length_squared() > 0.01 else Vector3.BACK
		var across := axis.cross(Vector3.UP)
		spot = centre + axis * half * (1.0 if ally_side else -1.0) + across * (float(side_index) - 1.0) * 4.0
	else:
		var count := maxi(fighters.size(), 2)
		var start := atan2(_duel_spawns[0].x - centre.x, _duel_spawns[0].z - centre.z)
		var angle := start + TAU * float(fighter_index) / float(count)
		spot = centre + Vector3(sin(angle), 0.0, cos(angle)) * half
	# Walk the spot toward the centre until it's out of lava and water.
	for step in range(8):
		if not _in_hazard(spot):
			break
		spot = spot.lerp(centre, 0.2)
	var ground := CombatQuery.ground_below(player, spot + Vector3.UP * 20.0, null, 0.0, 60.0)
	return (ground.position as Vector3) + Vector3.UP * 0.1 if not ground.is_empty() else spot + Vector3.UP * 2.0

func _in_hazard(point: Vector3) -> bool:
	for node in get_parent().find_children("*", "Node", true, false):
		if (node is LavaZone and (node as LavaZone).contains(point)) or (node is WaterZone and (node as WaterZone).contains(point)):
			return true
	return false

func _place(fighter: Node3D, spot: Vector3) -> void:
	if spot == Vector3.INF or not spot.is_finite():
		return
	fighter.global_position = spot
	var toward := Vector3(-spot.x, 0.0, -spot.z)
	if toward.length_squared() > 0.01:
		fighter.look_at(spot + toward, Vector3.UP)

func _find_marker_map() -> GreyboxArenaBuilder:
	var scene := get_parent()
	for node in scene.find_children("*", "Node3D", true, false):
		if node is GreyboxArenaBuilder:
			return node as GreyboxArenaBuilder
	return null

## True for the player and, in team modes, their teammates.
func is_ally(fighter: Node3D) -> bool:
	if fighter == player:
		return true
	if not _teams:
		return false
	var health := HealthComponent.find_on(fighter)
	# Your team (online you may be on team 2).
	var mine := HealthComponent.find_on(player)
	return health != null and health.team_id == (mine.team_id if mine != null else PLAYER_TEAM)

## A small diamond over a bot's head in its team colour (allies blue, enemies red).
func _add_team_marker(fighter: Node3D, ally: bool) -> void:
	var marker := Label3D.new()
	marker.name = "TeamMarker"
	marker.text = "◆"
	marker.font_size = 48
	marker.outline_size = 10
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.no_depth_test = true
	marker.fixed_size = true
	marker.pixel_size = 0.0007
	marker.modulate = Color(0.35, 0.7, 1.0) if ally else Color(1.0, 0.3, 0.25)
	marker.position = Vector3.UP * 2.45
	fighter.add_child(marker)

## A fighter went down: the round ends when your side (you alone in free-for-all) or every enemy is out.
func _on_fighter_down(fighter: Node3D) -> void:
	var brain := fighter.get_node_or_null("AIFighterBrain") as AIFighterBrain
	if brain != null:
		brain.active = false
	var marker := fighter.get_node_or_null("TeamMarker") as Node3D
	if marker != null:
		marker.visible = false
	if state != State.FIGHTING and state != State.COUNTDOWN:
		return
	var allies_up := false
	var enemies_up := false
	for other in fighters:
		var health := HealthComponent.find_on(other)
		if health == null or not health.is_alive():
			continue
		if is_ally(other):
			allies_up = true
		else:
			enemies_up = true
	if not allies_up:
		_on_knockout(false)
	elif not enemies_up:
		_on_knockout(true)
	elif fighter == player:
		_start_spectating()

## Online (D47): a fighter went down. Everyone hides its marker (and watches if it was them);
## the host decides once one side is left, and its round_result plays out on every machine.
func _on_online_fighter_down(fighter: Node3D) -> void:
	var marker := fighter.get_node_or_null("TeamMarker") as Node3D
	if marker != null:
		marker.visible = false
	if state != State.FIGHTING and state != State.COUNTDOWN:
		return
	var network := get_tree().root.get_node_or_null(^"Network")
	if network == null:
		return
	if _check_online_round(network):
		return
	if fighter == player:
		_start_spectating()

## Host: if only one side still has someone standing, the round is decided. True when it was.
func _check_online_round(network: Node) -> bool:
	var sides_up: Dictionary = {}
	for other in fighters:
		var health := HealthComponent.find_on(other)
		if health != null and health.is_alive():
			sides_up[int(network.call("side_of", OnlineDuel.peer_of(other)))] = true
	if sides_up.size() > 1:
		return false
	if bool(network.call("is_host")):
		network.call("report_round_end", int(sides_up.keys()[0]) if sides_up.size() == 1 else -1, "KO" if sides_up.size() == 1 else "Double KO")
	return true

## Online (D49): a player dropped. Their fighter leaves the round (hidden, out of reach, its plate
## emptied quietly); the match goes on. The host re-checks whether that decided the round.
func _on_online_player_left(peer_id: int) -> void:
	var gone: Node3D = null
	for fighter in fighters:
		if OnlineDuel.peer_of(fighter) == peer_id:
			gone = fighter
	if gone == null:
		return
	fighters.erase(gone)
	gone.remove_from_group(&"fighters")
	gone.visible = false
	gone.process_mode = Node.PROCESS_MODE_DISABLED
	var body := gone as CollisionObject3D
	if body != null:
		body.collision_layer = 0
		body.collision_mask = 0
	var health := HealthComponent.find_on(gone)
	if health != null:
		health.current_health = 0.0
		health.health_changed.emit(0.0, health.maximum_health)
	_flash_message("A player left", 1.4, InkKit.INK, 44)
	var network := get_tree().root.get_node_or_null(^"Network")
	if network != null and (state == State.FIGHTING or state == State.COUNTDOWN):
		_check_online_round(network)

## Online (D49): every other side left; `winner` takes the match by forfeit.
func _on_online_forfeit(winner: int) -> void:
	if state == State.MATCH_OVER:
		return
	var network := get_tree().root.get_node_or_null(^"Network")
	var mine := int(network.call("side_of", OnlineDuel.peer_of(player))) if network != null else 0
	_set_fighters_active(false)
	_show_match_end(winner == mine, "Your opponent left: you win by forfeit." if not _multi else "Everyone else left: you win by forfeit.")

## Online: the host is gone, so the match can't go on. Says so and waits for the player; nobody gets
## a win, since this machine can't tell a host that quit from its own connection failing. A result
## that was already decided stays (or still plays out), only without a rematch.
func show_host_left(reason: String) -> void:
	_end_note = reason
	if state == State.MATCH_OVER:
		_note_label.text = reason
		_note_label.visible = true
		_rematch_button.visible = false
		_menu_button.grab_focus()
	elif not (state == State.KNOCKOUT and _online_match_over):
		_show_match_end(false, reason + "\nThis match doesn't count.", "HOST LEFT")
	else:
		return
	get_tree().paused = true   # nobody drives the others any more

## Online: the host's verdict for this round (D47). Scores are per side; yours is the left number.
func _on_online_round_result(winner: int, scores: Dictionary, over: bool, headline: String) -> void:
	var network := get_tree().root.get_node_or_null(^"Network")
	if network == null or state == State.KNOCKOUT or state == State.ROUND_OVER or state == State.MATCH_OVER:
		return
	var mine := int(network.call("side_of", OnlineDuel.peer_of(player)))
	var best_other := 0
	for side in scores:
		if int(side) != mine:
			best_other = maxi(best_other, int(scores[side]))
	if _settings != null:
		_settings.set("player_score", int(scores.get(mine, 0)))
		_settings.set("rival_score", best_other)
		_settings.set("round_number", int(_settings.get("round_number")) + 1)
	_online_match_over = over
	_on_knockout(winner == mine, headline)

## You're out but teammates fight on: watch them until the round ends.
func _start_spectating() -> void:
	var allies: Array[Node3D] = []
	for other in fighters:
		# Teams watch their teammates; free-for-all watches whoever is still fighting.
		if other != player and (is_ally(other) or not _teams):
			allies.append(other)
	var spectator := SpectatorCamera.new()
	spectator.name = "SpectatorCamera"
	add_child(spectator)
	spectator.setup(allies)
	spectator.current = true
	_sub_message.text = "You're out: watching your team" if _teams else "You're out: watching the fight"
	_sub_message.visible = true

## The spectator view, while you're watching your team (else null).
func get_spectator() -> SpectatorCamera:
	return get_node_or_null(^"SpectatorCamera") as SpectatorCamera

# --- Match stats --------------------------------------------------------------------------

## Credits damage and knockouts to whoever dealt them (MatchSettings.match_stats).
func _track_stats() -> void:
	if _settings == null or _training:
		return
	for fighter in fighters:
		var victim := fighter
		var health := HealthComponent.find_on(victim)
		victim.set_meta(&"stat_health", health.current_health)
		health.damaged.connect(func(amount: float, source: Node) -> void:
			# Count only the health actually taken (no overkill).
			var dealt := minf(amount, float(victim.get_meta(&"stat_health", amount)))
			victim.set_meta(&"stat_health", health.current_health)
			_credit_damage(victim, DamageService.find_movement(source), dealt))
		# Online clients hear who dealt the damage from the host, beside the health itself.
		var sync := victim.get_node_or_null("NetSync") as NetworkFighterSync if online else null
		if sync != null:
			sync.damage_credited.connect(func(amount: float, attacker: CharacterMovement) -> void: _credit_damage(victim, attacker, amount))
		health.health_changed.connect(func(current: float, _maximum: float) -> void: victim.set_meta(&"stat_health", current))
		health.depleted.connect(func() -> void:
			var killer: Variant = victim.get_meta(&"last_attacker") if victim.has_meta(&"last_attacker") else null
			if killer is Node3D and is_instance_valid(killer):
				_settings.call("add_stat", String((killer as Node3D).name), _stat_label(killer as Node3D), 0.0, 1))

func _credit_damage(victim: Node3D, attacker: CharacterMovement, dealt: float) -> void:
	if attacker != null and attacker != victim and fighters.has(attacker):
		victim.set_meta(&"last_attacker", attacker)
		_settings.call("add_stat", String(attacker.name), _stat_label(attacker), dealt, 0, 1 if dealt > 0.0 else 0)

func _stat_label(fighter: Node3D) -> String:
	var abilities := fighter.get_node_or_null("AbilityController") as AbilityController
	var element := abilities.get_element().display_name.to_upper() if abilities != null and abilities.get_element() != null else ""
	if fighter == player:
		return "YOU · " + element
	if _teams and is_ally(fighter):
		return "ALLY · " + element
	return ("RIVAL · " if fighter == opponent else "") + element

## Fighters still standing (for the HUD roster).
func get_fighters() -> Array[Node3D]:
	return fighters

# --- Round flow -------------------------------------------------------------------------

## Round 1 intro: your side's elements against the other side's.
func _show_versus() -> void:
	var left: Array[StringName] = []
	var right: Array[StringName] = []
	var left_colors: Array[Color] = []
	var right_colors: Array[Color] = []
	for fighter in fighters:
		var abilities := fighter.get_node_or_null("AbilityController") as AbilityController
		var element := abilities.get_element() if abilities != null else null
		if element == null:
			continue
		(left if is_ally(fighter) else right).append(element.element_id)
		(left_colors if is_ally(fighter) else right_colors).append(_hud.pigment_of(fighter))
	var banner := VersusBanner.new()
	banner.name = "Versus"
	_hud.add_child(banner)
	banner.setup(left, right, left_colors, right_colors)

func _run_countdown() -> void:
	state = State.COUNTDOWN
	_set_fighters_active(false)
	var round_number := int(_settings.get("round_number")) if _settings != null else 1
	var final_round := _settings != null and int(_settings.get("rounds_to_win")) > 1 and int(_settings.get("player_score")) == int(_settings.get("rounds_to_win")) - 1 \
		and int(_settings.get("rival_score")) == int(_settings.get("rounds_to_win")) - 1
	# Draft and Gauntlet change elements every round, so show who's fighting each time.
	if round_number == 1 or _mode == MatchSettings.GameMode.ELEMENT_DRAFT or _mode == MatchSettings.GameMode.GAUNTLET:
		_show_versus()
		await _wait(VersusBanner.SHOW_SECONDS)
	await _wait(0.5)
	var title := "Last round" if final_round else "Round %d" % round_number
	if _mode == MatchSettings.GameMode.GAUNTLET:
		title = "Last stage" if round_number == MatchSettings.GAUNTLET_STAGES else "Stage %d" % round_number
	# The music carries on across rounds, so every round sets its own intensity.
	Sound.music_intensity(1.0 if title.begins_with("Last") else 0.0)
	_flash_message(title, 1.0, InkKit.INK, 60)
	await _wait(1.1)
	for count in ["3", "2", "1"]:
		Sound.play(&"countdown_beep", null, 0.0, 0.0)
		_flash_message(count, 0.55, InkKit.INK, 96)
		await _wait(0.6)
		if state != State.COUNTDOWN:
			return   # decided meanwhile (online: the others left)
	Sound.play(&"fight_go", null, 0.0, 0.0)
	_flash_message("Fight", 0.7, InkKit.INK, 96)
	state = State.FIGHTING
	_set_fighters_active(true)

## The round is decided: by a K.O. (or a full shrine meter in King of the Hill, `headline`).
func _on_knockout(player_won: bool, headline: String = "KO") -> void:
	if state != State.FIGHTING and state != State.COUNTDOWN:
		return
	if _training:
		_training_knockout(player_won)
		return
	state = State.KNOCKOUT
	match_over = true
	_set_fighters_active(false)
	var feel := get_tree().root.get_node_or_null(^"GameFeel")
	if feel != null:
		feel.call("slow_motion", knockout_time_scale, knockout_real_seconds)
		feel.call("fov_kick", -14.0, knockout_real_seconds + 0.4)
		feel.call("shake", 0.55)
	Sound.play(&"ko_sting", null, 2.0, 0.0)
	_flash_message(headline, knockout_real_seconds, InkKit.SEAL, 120 if headline.length() <= 4 else 84, true)
	if _mode == MatchSettings.GameMode.GAUNTLET and player_won and _settings != null:
		# The next stage starts with the health you finished on, plus a partial heal.
		_settings.set("player_carry_health", minf(_player_health.current_health / _player_health.maximum_health + MatchSettings.GAUNTLET_HEAL, 1.0))
	var match_decided := false
	if online:
		match_decided = _online_match_over   # the host already scored it (_on_online_round_result)
	elif _settings != null:
		match_decided = bool(_settings.call("record_round", player_won))
	round_ended.emit(player_won)
	_update_score_display()
	await _wait_real(knockout_real_seconds + 0.3)
	if state == State.MATCH_OVER:
		return   # decided meanwhile (online: everyone else left, D49)
	if match_decided:
		_show_match_end(player_won)
		return
	state = State.ROUND_OVER
	_flash_message(_round_result_text(player_won), 1.8, InkKit.INK if player_won else InkKit.SEAL, 64)
	await _wait_real(1.9)
	if state == State.MATCH_OVER:
		return
	await _fade_out()
	if state == State.MATCH_OVER:
		return
	if online:
		var charges := get_tree().root.get_node(^"Network").get("round_charges") as Dictionary
		for fighter in fighters:
			var abilities := fighter.get_node_or_null("AbilityController") as AbilityController
			if abilities != null:
				charges[OnlineDuel.peer_of(fighter)] = abilities.ultimate_charge
	elif _settings != null:
		_settings.set("player_ultimate_charge", _player_abilities.ultimate_charge if _player_abilities != null else 0.0)
		_settings.set("rival_ultimate_charge", _opponent_abilities.ultimate_charge if _opponent_abilities != null else 0.0)
	_reload_arena()

func _round_result_text(player_won: bool) -> String:
	if _mode == MatchSettings.GameMode.GAUNTLET:
		return "Stage cleared"
	if _teams:
		return "Your team's round" if player_won else "Their round"
	if _multi:
		return "Last one standing" if player_won else "You're out"
	return "Your round" if player_won else "Their round"

## Training: flash K.O., then both fighters get back up at full health; nothing is scored.
func _training_knockout(player_won: bool) -> void:
	state = State.KNOCKOUT
	Sound.play(&"ko_sting", null, 0.0, 0.0)
	_flash_message("KO", 1.0, InkKit.SEAL, 96, true)
	await _wait(1.4)
	for health in [_player_health, _opponent_health]:
		health.current_health = health.maximum_health
		health.health_changed.emit(health.maximum_health, health.maximum_health)
	var fallen := opponent if player_won else player
	var rig := fallen.get_node_or_null("VisualRig") as PlayerAnimationController
	if rig != null:
		rig.revive()
	state = State.FIGHTING
	_set_fighters_active(true)

func _set_fighters_active(active: bool) -> void:
	for fighter in fighters:
		var movement := fighter as CharacterMovement
		if movement != null:
			movement.set_input_locked(not active)
		var abilities := fighter.get_node_or_null("AbilityController") as AbilityController
		if abilities != null:
			abilities.enabled = active
			if not active:
				for ability_id in [&"q", &"e", &"r"]:
					abilities.cancel_ability(ability_id)
	for fighter in fighters:
		if fighter == player:
			continue
		var brain := fighter.get_node_or_null("AIFighterBrain") as AIFighterBrain
		var health := HealthComponent.find_on(fighter)
		if brain != null:
			brain.active = active and health != null and health.is_alive()
	if _hill != null:
		_hill.active = active

func _reload_arena() -> void:
	# Only change scenes when this arena *is* the running scene (not when embedded in a test).
	if not _is_scene_root_match():
		return
	LoadingScreen.reload_current()

func _is_scene_root_match() -> bool:
	var scene := get_tree().current_scene
	return scene != null and (owner == scene or (owner == null and get_parent() == scene))

func _go_to_main_menu() -> void:
	get_tree().paused = false
	var feel := get_tree().root.get_node_or_null(^"GameFeel")
	if feel != null:
		feel.call("reset_time")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var scene_root := _is_scene_root_match()
	if online:
		var network := get_tree().root.get_node_or_null(^"Network")
		if network != null:
			network.call("leave")
			network.set("last_end_reason", "")   # the end screen already said it
	if scene_root:
		LoadingScreen.change_scene(MAIN_MENU_SCENE)

func _rematch() -> void:
	get_tree().paused = false
	if _settings != null:
		_settings.call("start_new_match")
	await _fade_out()
	_reload_arena()

# --- Match end --------------------------------------------------------------------------

## `verdict` replaces VICTORY / DEFEAT when nobody won (HOST LEFT).
func _show_match_end(player_won: bool, note: String = "", verdict: String = "") -> void:
	state = State.MATCH_OVER
	if note.is_empty():
		note = _end_note
	# A pause menu left open over the K.O. (online it doesn't pause the game) would cover the end
	# screen, and resuming it would capture the mouse with no way back: close it first.
	if _pause_layer != null and _pause_layer.visible:
		_pause_layer.visible = false
		get_tree().paused = false
	if _settings != null and not online:
		_settings.call("record_match", player_won)
	if verdict.is_empty():
		Sound.play(&"victory" if player_won else &"defeat", null, 0.0, 0.0)
	_message.visible = false
	_sub_message.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_set_camera_capture(false)
	_end_layer = CanvasLayer.new()
	_end_layer.layer = 20
	add_child(_end_layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.0)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_end_layer.add_child(dim)
	create_tween().tween_property(dim, "color:a", 0.55, 0.4)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.theme = UiKit.theme()
	_end_layer.add_child(center)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 18)
	center.add_child(column)
	var headline := "VICTORY" if player_won else "DEFEAT"
	if _mode == MatchSettings.GameMode.GAUNTLET:
		headline = "GAUNTLET CLEARED" if player_won else "RUN OVER"
	if not verdict.is_empty():
		headline = verdict
	var title := UiKit.label(headline, 104 if headline.length() <= 8 else 76, Color(0.95, 0.92, 0.97) if player_won else UiKit.CRIMSON.lightened(0.15), 14)
	title.add_theme_font_override("font", UiKit.title_font())
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var score_text := "%d  —  %d" % [_score(true), _score(false)]
	if _mode == MatchSettings.GameMode.GAUNTLET:
		score_text = "STAGES CLEARED  %d / %d" % [_score(true), MatchSettings.GAUNTLET_STAGES]
	var score := UiKit.label(score_text, 40, Color.WHITE, 10)
	score.add_theme_font_override("font", UiKit.title_font())
	score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(score)
	_note_label = UiKit.label(note, 20, UiKit.TEXT_DIM, 6)
	_note_label.name = "Note"
	_note_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note_label.visible = not note.is_empty()
	column.add_child(_note_label)
	column.add_child(_stats_table())
	if _settings != null and not online:
		var record: Dictionary = _settings.get("record")
		var line := "RECORD  %d WINS / %d MATCHES" % [int(record.get("wins", 0)), int(record.get("played", 0))]
		if _mode == MatchSettings.GameMode.GAUNTLET:
			line += "   ·   BEST GAUNTLET  %d / %d" % [int(record.get("best_gauntlet", 0)), MatchSettings.GAUNTLET_STAGES]
		var record_label := UiKit.label(line, 14, UiKit.TEXT_DIM, 4)
		record_label.name = "Record"
		record_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(record_label)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	column.add_child(buttons)
	var rematch := PlateButton.new("REMATCH", UiKit.CRIMSON, 22, true)
	rematch.name = "Rematch"
	rematch.custom_minimum_size = Vector2(260, 54)
	_rematch_button = rematch
	if online:
		rematch.pressed.connect(func() -> void:
			rematch.disabled = true
			rematch.text = "WAITING…"
			get_tree().root.get_node(^"Network").call("request_rematch"))
	else:
		rematch.pressed.connect(_rematch)
	buttons.add_child(rematch)
	if online and not bool(get_tree().root.get_node(^"Network").call("can_rematch")):
		rematch.visible = false   # nobody left to play (D49)
	var menu := PlateButton.new("MAIN MENU", UiKit.CRIMSON, 22)
	menu.centered = true
	menu.custom_minimum_size = Vector2(260, 54)
	menu.pressed.connect(_go_to_main_menu)
	buttons.add_child(menu)
	_menu_button = menu
	column.modulate.a = 0.0
	column.scale = Vector2(0.9, 0.9)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(column, "modulate:a", 1.0, 0.35)
	tween.tween_property(column, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	(rematch if rematch.visible else menu).grab_focus()

## Damage dealt and knockouts over the whole match, best first.
func _stats_table() -> Control:
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 36)
	grid.add_theme_constant_override("v_separation", 4)
	if _settings == null:
		return grid
	var stats: Dictionary = _settings.get("match_stats")
	if stats.is_empty():
		return grid
	for heading in ["FIGHTER", "DAMAGE", "HITS", "K.O."]:
		grid.add_child(UiKit.label(heading, 14, UiKit.TEXT_DIM, 4))
	var names := stats.keys()
	names.sort_custom(func(a: Variant, b: Variant) -> bool: return float(stats[a]["damage"]) > float(stats[b]["damage"]))
	for key in names:
		var entry: Dictionary = stats[key]
		var mine: bool = String(key) == String(player.name)
		var color := UiKit.ACCENT if mine else UiKit.TEXT
		grid.add_child(UiKit.label(String(entry["label"]), 16, color, 4))
		grid.add_child(UiKit.label("%d" % roundi(float(entry["damage"])), 16, color, 4))
		grid.add_child(UiKit.label("%d" % int(entry.get("hits", 0)), 16, color, 4))
		grid.add_child(UiKit.label("%d" % int(entry["kos"]), 16, color, 4))
	var center := CenterContainer.new()
	center.add_child(grid)
	return center

func _on_rematch_votes(votes: int, needed: int) -> void:
	if _rematch_button != null and is_instance_valid(_rematch_button):
		_rematch_button.text = "REMATCH  %d/%d" % [votes, needed]

func _score(for_player: bool) -> int:
	if _settings == null:
		return 0
	return int(_settings.get("player_score" if for_player else "rival_score"))

# --- Pause ------------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and state != State.MATCH_OVER:
		if (_settings_panel != null and _settings_panel.visible) or (_move_list != null and _move_list.visible):
			return
		get_viewport().set_input_as_handled()
		set_paused(not _pause_layer.visible)

func set_paused(paused: bool) -> void:
	# Online the world keeps running for the other player; the menu is just an overlay.
	if not online:
		get_tree().paused = paused
	_pause_layer.visible = paused
	if paused:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_settings_panel.visible = false
		_pause_menu.visible = true
		(_pause_menu.find_child("Resume", true, false) as Button).grab_focus()
	elif state != State.MATCH_OVER:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

## The end screen always keeps the cursor free: nothing may capture it while REMATCH is up.
func _process(delta: float) -> void:
	if state == State.MATCH_OVER and Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_update_unstuck(delta)

# --- Unstuck (playtest 2026-12-19) ------------------------------------------------------

const UNSTUCK_SECONDS: float = 3.0
## Where the player started this round (Unstuck puts them back here).
var _player_spawn: Vector3
## Seconds until the Unstuck respawn; negative = none pending.
var unstuck_left: float = -1.0

## Settings → UNSTUCK: after a short countdown the player is put back at their spawn point.
func request_unstuck() -> void:
	if state != State.FIGHTING or not _player_health.is_alive() or unstuck_left >= 0.0:
		return
	unstuck_left = UNSTUCK_SECONDS
	set_paused(false)

func _update_unstuck(delta: float) -> void:
	if unstuck_left < 0.0 or get_tree().paused:
		return
	if state != State.FIGHTING or not _player_health.is_alive():
		unstuck_left = -1.0
		_sub_message.visible = false
		return
	unstuck_left -= delta
	_sub_message.text = "Unstuck in %d…" % ceili(maxf(unstuck_left, 0.0))
	_sub_message.visible = true
	if unstuck_left <= 0.0:
		unstuck_left = -1.0
		_sub_message.visible = false
		player.velocity = Vector3.ZERO
		player.global_position = _player_spawn
		Vfx.burst(_player_spawn + Vector3.UP, Color(0.85, 0.9, 1.0), 24, 4.0, 0.08, 0.4, 0.0, Vector3.UP, 120.0)

func _build_pause_menu() -> void:
	_pause_layer = CanvasLayer.new()
	_pause_layer.layer = 30
	_pause_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	_pause_layer.visible = false
	add_child(_pause_layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause_layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.theme = UiKit.theme()
	_pause_layer.add_child(center)
	_pause_menu = UiKit.facet_panel()
	_pause_menu.custom_minimum_size.x = 380.0
	center.add_child(_pause_menu)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	_pause_menu.add_child(column)
	column.add_child(UiKit.header("Paused", UiKit.CRIMSON, 26))
	var entries := [["Resume", func() -> void: set_paused(false)],
		["Move List", func() -> void:
			_pause_menu.visible = false
			_move_list.open()],
		["Settings", func() -> void:
			_pause_menu.visible = false
			_settings_panel.open()],
		["Restart Match", func() -> void:
			get_tree().paused = false
			_pause_layer.visible = false
			_rematch()],
		["Main Menu", _go_to_main_menu],
		["Quit Game", func() -> void: get_tree().quit()]]
	for entry in entries:
		if online and entry[0] == "Restart Match":
			continue
		var button := PlateButton.new(String(entry[0]).to_upper(), UiKit.CRIMSON, 20)
		button.custom_minimum_size = Vector2(330, 44)
		button.name = String(entry[0]).replace(" ", "")
		button.pressed.connect(entry[1])
		column.add_child(button)
	_move_list = MoveListPanel.new()
	_move_list.setup(_player_abilities)
	_move_list.visible = false
	center.add_child(_move_list)
	_move_list.closed.connect(func() -> void:
		_pause_menu.visible = true
		(_pause_menu.find_child("MoveList", true, false) as Button).grab_focus())
	_settings_panel = SettingsPanel.new()
	_settings_panel.show_unstuck = true
	_settings_panel.unstuck_requested.connect(request_unstuck)
	_settings_panel.visible = false
	center.add_child(_settings_panel)
	_settings_panel.closed.connect(func() -> void:
		_pause_menu.visible = true
		(_pause_menu.find_child("Settings", true, false) as Button).grab_focus())

func _set_camera_capture(enabled: bool) -> void:
	var camera := player.get_node_or_null("CameraRig") as ThirdPersonCamera
	if camera != null:
		camera.capture_on_click = enabled

# --- HUD messages -----------------------------------------------------------------------

func _flash_message(text: String, hold: float, color: Color, size: int, struck: bool = false) -> void:
	_message_token += 1
	var token := _message_token
	if struck:
		_hud.strike(text, color, size)
	else:
		_hud.announce(text, color, size)
	await _wait_real(hold)
	if token == _message_token and state != State.MATCH_OVER:
		_hud.end_message()

func _update_score_display() -> void:
	if _settings == null:
		_hud.set_score(1, 1, 0, 0)
		return
	if _mode == MatchSettings.GameMode.GAUNTLET:
		_hud.set_stage(mini(int(_settings.get("round_number")), MatchSettings.GAUNTLET_STAGES), MatchSettings.GAUNTLET_STAGES, _score(true))
		return
	_hud.set_score(int(_settings.get("round_number")), int(_settings.get("rounds_to_win")), _score(true), _score(false))

func _fade_out() -> void:
	var tween := create_tween().set_ignore_time_scale(true)
	tween.tween_property(_fade, "color:a", 1.0, 0.35)
	await tween.finished

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout

func _wait_real(seconds: float) -> void:
	await get_tree().create_timer(seconds, false, false, true).timeout

# --- HUD --------------------------------------------------------------------------------

func _build_hud() -> void:
	_hud = MatchHud.new()
	_hud.name = "HUD"
	add_child(_hud)
	_hud.setup(player, opponent, show_crosshair, online)
	if _multi:
		var bars := OverheadBars.new()
		bars.name = "OverheadBars"
		bars.setup(self)
		_hud.add_child(bars)
		_hud.move_child(bars, 0)   # under the plates and messages
		_hud.use_squads(self)
	_hud.use_markers(self)
	_message = _hud.message
	_sub_message = _hud.sub_message
	_fade = _hud.fade
