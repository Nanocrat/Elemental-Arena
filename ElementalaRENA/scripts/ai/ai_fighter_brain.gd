class_name AIFighterBrain
extends Node
## Drives an AI fighter through the same APIs the player uses:
## CharacterMovement, BasicAttackComboController and AbilityController.
##
## Each think tick it (1) reacts to threats: incoming projectiles, telegraphed blasts, flame cones
## and burning ground, (2) punishes a downed or frozen target, (3) plays its element's tactics, then
## (4) spaces, strafes and attacks. Difficulty scales reaction speed, accuracy, aggression and how
## often the smarter behaviours kick in.

enum ElementChoice { RANDOM, FIRE, WATER, EARTH, AIR, LIGHTNING, SHADOW, STEEL }
enum Difficulty { EASY, NORMAL, HARD }

const FIGHTER_GROUP: StringName = &"fighters"
const ABILITY_IDS: Array[StringName] = [&"x", &"rmb", &"q", &"e", &"r", &"f", &"c"]
const PROJECTILE_ATTACK_RANGE: float = 18.0

@export var element_choice: ElementChoice = ElementChoice.RANDOM
@export var fire_loadout: AbilityLoadout
@export var water_loadout: AbilityLoadout
@export var earth_loadout: AbilityLoadout
@export var air_loadout: AbilityLoadout
@export var fire_basic_combo: BasicAttackComboDefinition
@export var water_basic_combo: BasicAttackComboDefinition
@export var earth_basic_combo: BasicAttackComboDefinition
@export var air_basic_combo: BasicAttackComboDefinition

@export_group("Behaviour")
## How often the AI re-evaluates movement (seconds). Lower = sharper reactions.
@export_range(0.05, 1.0, 0.01) var think_interval: float = 0.15
## Chance to press the next combo hit inside the combo window (set per difficulty).
@export_range(0.0, 1.0, 0.05) var combo_follow_through: float = 0.7
@export_range(0.1, 3.0, 0.05) var min_attack_delay: float = 0.7
@export_range(0.1, 3.0, 0.05) var max_attack_delay: float = 1.4
## Multiplies every ability's ai_use_chance. Higher = uses abilities more often.
@export_range(0.0, 5.0, 0.05) var ability_aggression: float = 1.0
## Chance to dodge sideways after taking a hit.
@export_range(0.0, 1.0, 0.01) var dodge_on_hit_chance: float = 0.3
## Chance to react to a specific incoming projectile or telegraphed blast.
@export_range(0.0, 1.0, 0.01) var threat_reaction_chance: float = 0.45
## Steer around burning ground and hazards.
@export var avoid_hazards: bool = true
## Rush in and use big moves on a knocked-down or frozen target (chance per opening).
@export_range(0.0, 1.0, 0.01) var punish_chance: float = 0.6
## Chance per think to flip upright out of a launch once it's allowed.
@export_range(0.0, 1.0, 0.01) var air_recover_chance: float = 0.35
## Chance per think to use element-specific tactics (floating, ice rail, cover walls...).
@export_range(0.0, 1.0, 0.01) var tactic_chance: float = 0.08
## Heat level (0-1) above which a Fire AI stops casting abilities.
@export_range(0.0, 1.0, 0.01) var heat_limit: float = 0.65
@export_range(0.5, 5.0, 0.1) var strafe_switch_min: float = 1.0
@export_range(0.5, 5.0, 0.1) var strafe_switch_max: float = 2.6

@export_group("Nodes")
@export var movement_path: NodePath = NodePath("..")
@export var ability_controller_path: NodePath = NodePath("../AbilityController")
@export var combo_path: NodePath = NodePath("../BasicAttackComboController")
@export var aim_provider_path: NodePath = NodePath("../AimProvider")
@export var health_path: NodePath = NodePath("../HealthComponent")

@onready var movement: CharacterMovement = get_node_or_null(movement_path) as CharacterMovement
@onready var ability_controller: AbilityController = get_node_or_null(ability_controller_path) as AbilityController
@onready var combo: BasicAttackComboController = get_node_or_null(combo_path) as BasicAttackComboController
@onready var aim_provider: AIAimProvider = get_node_or_null(aim_provider_path) as AIAimProvider
@onready var health: HealthComponent = get_node_or_null(health_path) as HealthComponent

var active: bool = true
var target: Node3D
var difficulty: Difficulty = Difficulty.NORMAL
var _think_left: float = 0.0
var _attack_delay_left: float = 1.5
var _strafe_sign: float = 1.0
var _strafe_switch_left: float = 1.5
var _agent: NavigationAgent3D
var _stuck_time: float = 0.0
var _last_position: Vector3
var _reacted: Dictionary = {}        # instance id -> true (each threat considered once)
var _evade_until: int = 0            # msec: keep evading direction until then
var _evade_direction: Vector3 = Vector3.ZERO
var _jump_release_at: int = 0        # msec: when to let go of a held jump (float / rail)
var _guard_release_at: int = 0       # msec: when to drop a held guard (Tide Guard)
var _air_jump_at: int = 0
var _last_seen: Vector3 = Vector3.INF   # where the target was when last seen (for when blinded)            # msec: when to press jump again in the air (double jump)
var _guard_id: StringName = &""
var _punishing: Object = null        # the target we decided to punish this opening

func _ready() -> void:
	if movement == null or ability_controller == null or combo == null or aim_provider == null:
		push_error("AIFighterBrain is missing one of its sibling nodes.")
		active = false
		return
	select_element(element_choice)
	_agent = NavigationAgent3D.new()
	_agent.path_desired_distance = 1.2
	_agent.target_desired_distance = 1.5
	_agent.avoidance_enabled = false
	movement.add_child.call_deferred(_agent)
	if health != null:
		health.damaged.connect(_on_damaged)
		health.depleted.connect(_on_depleted)

func select_element(choice: ElementChoice) -> void:
	if choice == ElementChoice.RANDOM:
		choice = (randi() % MatchSettings.ELEMENT_IDS.size() + 1) as ElementChoice
	var loadout := MatchSettings.element_loadout(int(choice) - 1)
	if loadout == null:
		return
	ability_controller.loadout = loadout
	combo.set_combo_definition(MatchSettings.element_combo(int(choice) - 1))

## Tunes reaction speed, accuracy, aggression and smart behaviours.
func apply_difficulty(level: int) -> void:
	difficulty = clampi(level, 0, 2) as Difficulty
	var aim := 6.0
	match difficulty:
		Difficulty.EASY:
			think_interval = 0.3
			min_attack_delay = 1.2
			max_attack_delay = 2.2
			ability_aggression = 0.55
			dodge_on_hit_chance = 0.08
			threat_reaction_chance = 0.12
			avoid_hazards = false
			punish_chance = 0.15
			air_recover_chance = 0.06
			tactic_chance = 0.02
			heat_limit = 0.95
			aim = 11.0
		Difficulty.NORMAL:
			think_interval = 0.15
			min_attack_delay = 0.7
			max_attack_delay = 1.4
			ability_aggression = 1.0
			dodge_on_hit_chance = 0.3
			threat_reaction_chance = 0.45
			avoid_hazards = true
			punish_chance = 0.6
			air_recover_chance = 0.25
			tactic_chance = 0.08
			heat_limit = 0.65
			aim = 6.0
		Difficulty.HARD:
			think_interval = 0.08
			min_attack_delay = 0.4
			max_attack_delay = 0.9
			ability_aggression = 1.6
			dodge_on_hit_chance = 0.55
			threat_reaction_chance = 0.85
			avoid_hazards = true
			punish_chance = 1.0
			air_recover_chance = 0.6
			tactic_chance = 0.16
			heat_limit = 0.8
			aim = 3.0
	if aim_provider != null:
		aim_provider.inaccuracy_degrees = aim
		# Leading moving targets: Easy barely, Hard fully.
		aim_provider.lead_factor = [0.15, 0.6, 0.9][clampi(int(difficulty), 0, 2)]
	combo_follow_through = [0.3, 0.7, 0.95][clampi(int(difficulty), 0, 2)]

func get_element() -> ElementDefinition:
	return ability_controller.get_element() if ability_controller != null else null

func _physics_process(delta: float) -> void:
	if not active or movement == null:
		return
	_attack_delay_left -= delta
	_strafe_switch_left -= delta
	_think_left -= delta
	if _jump_release_at > 0 and GameClock.now_msec() >= _jump_release_at:
		_jump_release_at = 0
		movement.release_jump()
	if _air_jump_at > 0 and GameClock.now_msec() >= _air_jump_at:
		_air_jump_at = 0
		if not movement.is_on_floor():
			movement.jump()
			_jump_release_at = GameClock.now_msec() + 250
	if _guard_release_at > 0 and GameClock.now_msec() >= _guard_release_at:
		_guard_release_at = 0
		ability_controller.release_ability(_guard_id, aim_provider.get_aim_context())
	if _think_left > 0.0:
		return
	_think_left = think_interval
	_think()

func _think() -> void:
	target = _see_through_masquerade(_find_target())
	aim_provider.target = target
	if movement.is_launched():
		if randf() < air_recover_chance:
			movement.try_air_recover()
		return
	if target == null or movement.is_knocked_down():
		movement.set_move_direction(Vector3.ZERO)
		movement.set_sprint_active(false)
		return
	if StatusEffects.is_blind(movement):
		_blind_wander()
		return
	_last_seen = target.global_position
	movement.aim_forward = target.global_position - (movement as Node3D).global_position

	var me := movement as Node3D
	var to_target := target.global_position - me.global_position
	to_target.y = 0.0
	var distance := to_target.length()
	var toward := to_target / distance if distance > 0.01 else -me.global_transform.basis.z

	# 1. Threats first: dodge projectiles, leave telegraphed zones and fire.
	if _react_to_threats(me):
		return
	if GameClock.now_msec() < _evade_until:
		_run_towards(_evade_direction)
		return

	# 2. Punish a downed / frozen target.
	var opening := _target_opening()
	if opening and _punish(distance, toward):
		return

	# 3. Element tactics (and the defensive tricks: Counter Surge, Blink, Stone Command).
	if _special_moves(distance, toward):
		return
	if not combo.is_winding_up():   # let its own blow land first, as players' presses do
		_element_tactics(distance, toward)

	# 4. Spacing, strafing, pathing.
	var preferred := _preferred_range()
	if _strafe_switch_left <= 0.0:
		_strafe_switch_left = randf_range(strafe_switch_min, strafe_switch_max)
		_strafe_sign = -_strafe_sign if randf() < 0.7 else _strafe_sign
	var strafe := toward.cross(Vector3.UP) * _strafe_sign
	var move := Vector3.ZERO
	if distance > preferred + 1.5:
		move = toward + strafe * 0.25
	elif distance < preferred - 1.5:
		move = -toward + strafe * 0.5
	else:
		move = strafe + toward * 0.15
	var sprint := distance > preferred + 8.0
	# Team modes: badly hurt, fall back toward a teammate instead of trading blows alone.
	if health != null and health.current_health < health.maximum_health * 0.25 and distance < 8.0:
		var ally := _nearest_ally()
		if ally != null and ally.global_position.distance_to(me.global_position) > 4.0:
			var to_ally := ally.global_position - me.global_position
			to_ally.y = 0.0
			move = to_ally.normalized() + strafe * 0.3
			sprint = true
	var around := _way_around()
	if not around.is_zero_approx():
		move = around
		sprint = distance > 6.0
	if avoid_hazards:
		move = _steer_around_hazards(me.global_position, move)
	movement.set_move_direction(move)
	movement.set_sprint_active(sprint)
	# Backing off faces the target (a slow walk back); well inside its range, it turns and runs, as a player would.
	if sprint or distance < preferred - TURN_AND_RUN_MARGIN:
		movement.aim_forward = move
	_check_stuck(move)

	# Target standing well above (balcony, wall, pillar) and close: double-jump up to them.
	if movement.is_on_floor() and target.global_position.y - me.global_position.y > 1.6 and distance < 7.0 			and _air_jump_at == 0 and randf() < 0.35:
		movement.set_move_direction(toward)
		_double_jump()
	var can_see := _has_line_of_sight(target)
	# Some combos open with an ability: fighters whose autos reach far would otherwise never use theirs.
	if can_see and _attack_delay_left <= 0.0 and combo.get_next_combo_index() == 0 and randf() < ABILITY_OPENER_CHANCE:
		_try_ability(distance)
	if can_see and _attack_delay_left <= 0.0 and distance <= _next_attack_range():
		if combo.request_attack():
			_attack_delay_left = randf_range(min_attack_delay, max_attack_delay)
			# Mid-combo: follow through inside the combo window (most of the time) so the chain
			# reaches its later hits and finisher instead of restarting at hit 1.
			if combo.get_next_combo_index() > 0 and combo.combo_definition != null and randf() < combo_follow_through:
				_attack_delay_left = minf(_attack_delay_left, combo.combo_definition.combo_reset_seconds * 0.6)
	if can_see and _attack_delay_left <= 0.0:
		_try_ability(distance)

## Blinded (Shadow's mist, Night-blind): it can't see or use abilities, so it does what a player
## would: backs away from where the enemy last stood, weaving side to side, and swings at that
## spot if the enemy was right next to it. No aim assist.
func _blind_wander() -> void:
	aim_provider.target = null
	var me := movement as Node3D
	if GameClock.now_msec() >= _evade_until:
		var away := Vector3.ZERO
		if _last_seen != Vector3.INF:
			away = me.global_position - _last_seen
			away.y = 0.0
		var weave := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
		_evade_direction = (away.normalized() + weave * 0.7).normalized() if away.length() > 0.3 else weave.normalized()
		_evade_until = GameClock.now_msec() + 600
	_run_towards(_evade_direction)
	var close := _last_seen != Vector3.INF and me.global_position.distance_to(_last_seen) < 2.5
	if close and _attack_delay_left <= 0.0 and randf() < 0.4 and combo.request_attack():
		_attack_delay_left = randf_range(min_attack_delay, max_attack_delay)

## How often it looks for an ability to use before starting a combo.
const ABILITY_OPENER_CHANCE: float = 0.35
## This much closer than its preferred range (metres), it turns its back and runs instead of walking back.
const TURN_AND_RUN_MARGIN: float = 3.5

## Turns to run flat out in `direction` (walking backwards is slow).
func _run_towards(direction: Vector3) -> void:
	movement.aim_forward = direction
	movement.set_move_direction(direction)
	movement.set_sprint_active(true)

# --- Threats ----------------------------------------------------------------------------

## Returns true if it committed to an evasive action this tick.
func _react_to_threats(me: Node3D) -> bool:
	var here := me.global_position
	# Incoming projectiles: will it pass close in the next ~0.7 s?
	for node in get_tree().get_nodes_in_group(ElementalProjectile.GROUP):
		var projectile := node as ElementalProjectile
		if projectile == null or projectile.get_owner_node() == movement or projectile.velocity.length_squared() < 1.0:
			continue
		var id := projectile.get_instance_id()
		if _reacted.has(id):
			continue
		var relative := here + Vector3.UP - projectile.global_position
		var velocity := projectile.velocity
		var t := relative.dot(velocity) / velocity.length_squared()
		if t < 0.0 or t > 0.7:
			continue
		var closest := (relative - velocity * t).length()
		if closest > 1.4:
			continue
		_reacted[id] = true
		if randf() < threat_reaction_chance and _try_guard():
			return true
		if randf() < threat_reaction_chance:
			var side := velocity.cross(Vector3.UP).normalized()
			if side.dot(relative) < 0.0:
				side = -side
			if projectile.get_home_target() == movement:
				# A homing auto follows a hop or a sidestep; only a dodge breaks its lock (D45).
				_evade(side, 0.35, false)
				movement.dodge()
			else:
				_evade(side, 0.35, true)
			return true
	# Telegraphed blasts and flame cones.
	for node in get_tree().get_nodes_in_group(&"danger_zone"):
		var radius: float = node.get("danger_radius")
		if radius <= 0.0 or node.get("user") == movement:
			continue
		var centre: Vector3 = node.get("danger_center")
		var offset := Vector3(here.x - centre.x, 0.0, here.z - centre.z)
		if offset.length() > radius + 0.8:
			continue
		var id := node.get_instance_id()
		if not _reacted.has(id):
			_reacted[id] = randf() < threat_reaction_chance
		if _reacted[id]:
			var away := offset.normalized() if offset.length() > 0.1 else Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
			_evade(away, 0.45, offset.length() < radius * 0.7)
			return true
	# Standing in fire.
	if avoid_hazards:
		var burn := _nearest_burning(here, 1.6)
		if burn != Vector3.INF:
			var away := Vector3(here.x - burn.x, 0.0, here.z - burn.z)
			_evade(away.normalized() if away.length() > 0.1 else -movement.global_transform.basis.z, 0.4, false)
			return true
	if _reacted.size() > 64:
		_reacted.clear()
	return false

func _evade(direction: Vector3, seconds: float, dash: bool) -> void:
	direction.y = 0.0
	if direction.is_zero_approx():
		return
	_evade_direction = direction.normalized()
	_evade_until = GameClock.now_msec() + int(seconds * 1000.0)
	_run_towards(_evade_direction)
	if dash:
		# Air hops out of trouble; everyone else mostly dodge-rolls, sometimes double-jumps over it.
		if movement.can_levitate and movement.is_on_floor() and randf() < 0.25:
			_hold_jump(0.3)
		elif movement.max_air_jumps > 0 and movement.is_on_floor() and randf() < 0.25:
			_double_jump()
		else:
			movement.dodge()

func _nearest_burning(position: Vector3, within: float) -> Vector3:
	var best := Vector3.INF
	var best_distance := within
	var fire := get_tree().get_first_node_in_group(&"grass_fire") as GrassFire
	if fire != null:
		for point in fire.burning_positions():
			var d := Vector2(point.x - position.x, point.z - position.z).length()
			if d < best_distance:
				best_distance = d
				best = point
	for node in get_tree().get_nodes_in_group(&"hazards"):
		var hazard := node as Node3D
		if hazard == null or hazard.get("_source") == movement:
			continue
		var d := Vector2(hazard.global_position.x - position.x, hazard.global_position.z - position.z).length()
		if d < best_distance:
			best_distance = d
			best = hazard.global_position
	return best

## Bends a desired move direction away from burning patches ahead.
func _steer_around_hazards(position: Vector3, move: Vector3) -> Vector3:
	if move.is_zero_approx():
		return move
	var ahead := position + move.normalized() * 1.8
	var burn := _nearest_burning(ahead, 1.8)
	if burn == Vector3.INF:
		return move
	var push := Vector3(ahead.x - burn.x, 0.0, ahead.z - burn.z).normalized()
	return (move.normalized() + push * 1.2).normalized()

# --- Punishing --------------------------------------------------------------------------

func _target_opening() -> bool:
	var body := target as CharacterMovement
	if body == null:
		return false
	var open := body.is_knocked_down() or body.is_launched() or (body.is_staggered() and _target_frozen())
	if not open:
		_punishing = null
	return open

func _target_frozen() -> bool:
	for child in target.get_children():
		if child is MeshInstance3D and (child as MeshInstance3D).mesh is BoxMesh:
			return true  # the Frostbind ice block
	return false

func _punish(distance: float, toward: Vector3) -> bool:
	if _punishing != target:
		_punishing = target if randf() < punish_chance else null
	if _punishing == null:
		return false
	var around := _way_around()
	movement.set_move_direction(around if not around.is_zero_approx() else (toward if distance > 2.0 else Vector3.ZERO))
	movement.set_sprint_active(distance > 4.0)
	# Biggest hitter in range, ignoring the usual dice roll.
	var best_id := StringName()
	var best_damage := 0.0
	for ability_id in ABILITY_IDS:
		var ability := ability_controller.get_ability(ability_id)
		if ability == null or ability.ai_max_range <= 0.0 or ability_controller.get_cooldown_remaining(ability_id) > 0.0:
			continue
		if ability_id == AbilityController.ULTIMATE_ID and not ability_controller.is_ultimate_ready():
			continue
		if distance < ability.ai_min_range or distance > ability.ai_max_range or ability.ai_max_health_fraction < 1.0:
			continue
		var damage := _estimated_damage(ability)
		if damage > best_damage:
			best_damage = damage
			best_id = ability_id
	if _attack_delay_left > 0.0 or combo.is_winding_up():
		return true
	if not best_id.is_empty() and _heat_ok() and ability_controller.begin_ability(best_id, aim_provider.get_aim_context()):
		_attack_delay_left = min_attack_delay * 0.6
		return true
	if distance <= _next_attack_range() and _attack_delay_left <= 0.0 and combo.request_attack():
		_attack_delay_left = min_attack_delay * 0.5
	return true

func _estimated_damage(ability: AbilityDefinition) -> float:
	for property in ["burst_damage", "roll_damage", "strike_damage", "takeoff_damage", "eruption_damage", "lash_damage", "final_damage", "ult_damage"]:
		var value = ability.get(property)
		if value != null and float(value) > 0.0:
			return float(value)
	return ability.projectile_damage + ability.explosion_damage

# --- Element tactics --------------------------------------------------------------------


func _element_tactics(distance: float, toward: Vector3) -> void:
	if randf() >= tactic_chance:
		return
	var element := get_element()
	if element == null:
		return
	var hurt := health != null and health.current_health < health.maximum_health * 0.5
	match element.element_id:
		&"air":
			# Air's autos are kicks, so it stays in range: Updraft out when hurt and pressed, and
			# only takes to the air to chase a launched target (its juggle hits harder up there).
			var target_body := target as CharacterMovement
			if distance < 4.0 and movement.is_on_floor():
				if hurt and _ability_ready(&"f"):
					ability_controller.begin_ability(&"f", aim_provider.get_aim_context())
				elif target_body != null and target_body.is_launched():
					_hold_jump(0.5)
		&"water":
			# Ride an ice rail to close long gaps.
			if distance > 12.0 and movement.is_on_floor() and movement.get_rail_fraction() > 0.6:
				movement.set_move_direction(toward)
				movement.set_sprint_active(true)
				_hold_jump(0.6)
		&"steel":
			# Steel: fly to his thrown sword when the target isn't in reach (up close his swing calls it
			# back); roll into a close target; Razor Orbit up close, launching the blades once the
			# target backs off; Anvil Drop at range, or ride it down onto a close one from the air.
			var aim := aim_provider.get_aim_context()
			if distance > 4.0 and ability_controller.can_recast(&"rmb") and randf() < 0.3:
				ability_controller.begin_ability(&"rmb", aim)
			if ability_controller.can_recast(&"r") and distance > 5.0 and distance < 16.0:
				ability_controller.begin_ability(&"r", aim)
			elif movement.is_on_floor() and distance < 4.5 and _ability_ready(&"e"):
				ability_controller.begin_ability(&"e", aim)
			elif not movement.is_on_floor() and distance < 6.0 and _ability_ready(&"f"):
				ability_controller.begin_ability(&"f", aim)
			elif movement.is_on_floor() and distance > 5.0 and distance < 16.0 and _ability_ready(&"f"):
				ability_controller.begin_ability(&"f", aim)
			elif distance < 4.0 and _ability_ready(&"r"):
				ability_controller.begin_ability(&"r", aim)
		&"shadow":
			# Hurt and pressed: swap into the Shadow Double (or drop one on the enemy to blind them).
			if hurt and distance < 5.0 and ability_controller.get_ability(&"c") != null:
				ability_controller.begin_ability(&"c", aim_provider.get_aim_context())
		&"earth":
			# Throw up cover against ranged opponents when hurt.
			if hurt and distance > 8.0 and _ability_ready(&"q"):
				var me := movement as Node3D
				var aim := AimContext.new(me.global_position + Vector3.UP, toward)
				aim.target_position = me.global_position + toward * 4.0
				aim.has_target_position = true
				ability_controller.begin_ability(&"q", aim)

## Moves that need timing rather than a range band (their ai_max_range is 0, so _try_ability
## skips them): Counter Surge against an incoming swing, Blink to close or escape, and Earth's
## Stone Command to shove a wall into the target. Returns true when it acted this tick.
func _special_moves(distance: float, toward: Vector3) -> bool:
	var element := get_element()
	if element == null or randf() >= tactic_chance:
		return false
	var hurt := health != null and health.current_health < health.maximum_health * 0.4
	var me := movement as Node3D
	for ability_id in [&"e", &"f", &"c"]:
		var ability := ability_controller.get_ability(ability_id)
		if ability == null or not _ability_ready(ability_id):
			continue
		if ability.display_name == "Counter Surge":
			var swinging := target.get_node_or_null("BasicAttackComboController") as BasicAttackComboController
			if distance < 3.2 and swinging != null and swinging.is_attack_active() and randf() < threat_reaction_chance:
				return ability_controller.begin_ability(ability_id, aim_provider.get_aim_context())
		elif ability.display_name == "Blink":
			var direction := Vector3.ZERO
			if distance > 14.0:
				direction = toward                     # close the gap
			elif hurt and distance < 3.5:
				direction = -toward                    # get out
			if direction != Vector3.ZERO:
				movement.set_move_direction(direction)
				return ability_controller.begin_ability(ability_id, AimContext.new(me.global_position + Vector3.UP, direction))
		elif ability is StoneCommandDefinition:
			if combo.is_winding_up():
				continue
			var command := ability as StoneCommandDefinition
			var wall := StoneCommandExecutor.find_wall(me, toward, command)
			if wall == null:
				continue
			var to_wall := wall.global_position - me.global_position
			var wall_to_target := target.global_position - wall.global_position
			to_wall.y = 0.0
			wall_to_target.y = 0.0
			# Target beyond the wall, roughly in line and within reach of a shove: push it.
			if to_wall.length() < distance and wall_to_target.length() < command.push_distance * 0.8 					and to_wall.normalized().dot(wall_to_target.normalized()) > 0.8:
				var aim := AimContext.new(me.global_position + Vector3.UP, to_wall.normalized())
				if ability_controller.begin_ability(ability_id, aim):
					ability_controller.release_ability(ability_id, aim)
					return true
	return false

## Raises a guard against an incoming projectile (Boulder Shield and Tide Guard are held for 0.8 s).
func _try_guard() -> bool:
	for ability_id in [&"e", &"rmb"]:
		var ability := ability_controller.get_ability(ability_id)
		if ability is GuardDefinition and _ability_ready(ability_id) and _guard_release_at == 0:
			if ability_controller.begin_ability(ability_id, aim_provider.get_aim_context()):
				_guard_id = ability_id
				_guard_release_at = GameClock.now_msec() + 800
				movement.set_move_direction(Vector3.ZERO)
				return true
	# Air's Wind Barrier throws the shot back; it lasts by itself, so there is nothing to hold or let go.
	if ability_controller.get_ability(&"c") is BarrierDefinition and _ability_ready(&"c"):
		return ability_controller.begin_ability(&"c", aim_provider.get_aim_context())
	return false

## Jump, then jump again near the top (every fighter has one air jump since D29).
func _double_jump() -> void:
	_hold_jump(0.3)
	if movement.max_air_jumps > 0:
		_air_jump_at = GameClock.now_msec() + 380

func _hold_jump(seconds: float) -> void:
	movement.jump()
	_jump_release_at = GameClock.now_msec() + int(seconds * 1000.0)

func _ability_ready(ability_id: StringName) -> bool:
	return ability_controller.get_ability(ability_id) != null and ability_controller.get_cooldown_remaining(ability_id) <= 0.0

func _heat_ok() -> bool:
	return not ability_controller.uses_heat() or ability_controller.get_heat_fraction() <= heat_limit

# --- Abilities --------------------------------------------------------------------------

## Each ability declares the range band where the AI should use it (AbilityDefinition.ai_*).
func _try_ability(distance: float) -> void:
	if not _heat_ok() or combo.is_winding_up():
		return
	for ability_id in ABILITY_IDS:
		var ability := ability_controller.get_ability(ability_id)
		if ability == null or ability.ai_max_range <= 0.0:
			continue
		if ability_id == AbilityController.ULTIMATE_ID and not ability_controller.is_ultimate_ready():
			continue
		if ability.ai_max_health_fraction < 1.0 and health != null \
				and health.current_health / health.maximum_health > ability.ai_max_health_fraction:
			continue
		if distance < ability.ai_min_range or distance > ability.ai_max_range:
			continue
		if ability_controller.get_cooldown_remaining(ability_id) > 0.0:
			continue
		if randf() >= ability.ai_use_chance * ability_aggression:
			continue
		if ability_controller.begin_ability(ability_id, aim_provider.get_aim_context()):
			_attack_delay_left = randf_range(min_attack_delay, max_attack_delay)
			return

# --- Navigation helpers -----------------------------------------------------------------

func _navigation_available() -> bool:
	if _agent == null or not _agent.is_inside_tree():
		return false
	if get_tree().get_first_node_in_group(&"navigation_ready") == null:
		return false
	_agent.target_position = target.global_position
	return true

## The way along the path map when a straight run to the target would hit a wall or lava, else zero.
func _way_around() -> Vector3:
	if not _navigation_available() or _direct_path_clear(target):
		return Vector3.ZERO
	var to_next := _agent.get_next_path_position() - (movement as Node3D).global_position
	to_next.y = 0.0
	return to_next.normalized() if to_next.length() > 0.2 else Vector3.ZERO

## True when nothing static blocks a straight run at knee and chest height.
func _direct_path_clear(other: Node3D) -> bool:
	var me := movement as Node3D
	# Never run straight through a hazard (lava): go round by the navigation path instead.
	for hazard in get_tree().get_nodes_in_group(&"terrain_hazards"):
		if bool(hazard.call("crosses", me.global_position, other.global_position)):
			return false
	var space := me.get_world_3d().direct_space_state
	var exclude: Array[RID] = [(movement as CollisionObject3D).get_rid()]
	for height in [0.5, 1.2]:
		var query := PhysicsRayQueryParameters3D.create(me.global_position + Vector3.UP * height, other.global_position + Vector3.UP * height, 1, exclude)
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			continue
		var collider := hit.get("collider") as Node
		if collider != other and not other.is_ancestor_of(collider):
			return false
	return true

## Hops over small obstacles if we're pushing into something and not moving.
func _check_stuck(move: Vector3) -> void:
	var me := movement as Node3D
	var moved := Vector2(me.global_position.x - _last_position.x, me.global_position.z - _last_position.z).length()
	_last_position = me.global_position
	if move.length_squared() > 0.01 and moved < think_interval * 0.8:
		_stuck_time += think_interval
	else:
		_stuck_time = 0.0
	if _stuck_time > 0.6 and movement.is_on_floor():
		_double_jump()
		_stuck_time = 0.0
		_strafe_sign = -_strafe_sign

var _masquerade_guess: Node3D

## Shadow's Masquerade: the AI can't tell the copies apart either, so it commits to one guess
## (the real Shadow or a copy) and only guesses again once that copy is gone.
func _see_through_masquerade(found: Node3D) -> Node3D:
	if found == null or not found.has_meta(UltimateExecutor.MasqueradeEffect.META):
		_masquerade_guess = null
		return found
	var copies: Array = found.get_meta(UltimateExecutor.MasqueradeEffect.META)
	if _masquerade_guess == found or (is_instance_valid(_masquerade_guess) and copies.has(_masquerade_guess)):
		return _masquerade_guess
	var live: Array[Node3D] = []
	for copy in copies:
		if is_instance_valid(copy):
			live.append(copy)
	var pick := randi() % (live.size() + 1)
	_masquerade_guess = found if pick == live.size() else live[pick]
	return _masquerade_guess

func _find_target() -> Node3D:
	var my_health := health
	var best: Node3D
	var best_distance := INF
	for node in get_tree().get_nodes_in_group(FIGHTER_GROUP):
		var fighter := node as Node3D
		if fighter == null or fighter == movement:
			continue
		var fighter_health := HealthComponent.find_on(fighter)
		if fighter_health == null or not fighter_health.is_alive() or DamageService.is_untargetable(fighter):
			continue
		if my_health != null and my_health.team_id != 0 and my_health.team_id == fighter_health.team_id:
			continue
		# Nearest first, but stick with the current target and finish off weakened enemies
		# (matters with several fighters; in a duel there is only one choice).
		var score := (movement as Node3D).global_position.distance_to(fighter.global_position)
		if fighter == target:
			score -= TARGET_STICKINESS
		score -= WEAK_TARGET_BONUS * (1.0 - fighter_health.current_health / maxf(fighter_health.maximum_health, 1.0))
		if score < best_distance:
			best_distance = score
			best = fighter
	return best

## Metres of preference for keeping the current target / for a nearly dead one.
const TARGET_STICKINESS: float = 5.0
const WEAK_TARGET_BONUS: float = 8.0

## The closest living teammate (team modes only), or null.
func _nearest_ally() -> Node3D:
	if health == null or health.team_id == 0:
		return null
	var best: Node3D = null
	var best_distance := INF
	for node in get_tree().get_nodes_in_group(FIGHTER_GROUP):
		var fighter := node as Node3D
		if fighter == null or fighter == movement:
			continue
		var fighter_health := HealthComponent.find_on(fighter)
		if fighter_health == null or not fighter_health.is_alive() or fighter_health.team_id != health.team_id:
			continue
		var distance := (movement as Node3D).global_position.distance_to(fighter.global_position)
		if distance < best_distance:
			best_distance = distance
			best = fighter
	return best

func _first_combo_attack() -> AbilityDefinition:
	if combo.combo_definition == null or combo.combo_definition.attacks.is_empty():
		return null
	return combo.combo_definition.attacks[0]

func _preferred_range() -> float:
	var base := _combo_range()
	# Close in when a ready short-range ability (Dragon's Breath, Inferno Nova, Thunderclap...)
	# needs it; otherwise ranged fighters never get to use their close-up kit.
	for ability_id in ABILITY_IDS:
		var ability := ability_controller.get_ability(ability_id)
		if ability == null or ability.ai_max_range <= 0.0 or ability.ai_use_chance <= 0.0 or ability_id == AbilityController.ULTIMATE_ID:
			continue
		if ability.ai_max_range < base and ability_controller.get_cooldown_remaining(ability_id) <= 0.0 and _heat_ok():
			base = maxf(ability.ai_max_range * 0.75, ability.ai_min_range + 0.5)
	return base

func _combo_range() -> float:
	var attack := _first_combo_attack()
	if attack is MeleeAttackDefinition:
		return (attack as MeleeAttackDefinition).attack_range * 0.75
	if attack is EarthAttackDefinition:
		return 7.0
	return 9.0

func _next_attack_range() -> float:
	if combo.combo_definition == null or combo.combo_definition.attacks.is_empty():
		return 0.0
	var index := clampi(combo.get_next_combo_index(), 0, combo.combo_definition.attacks.size() - 1)
	var attack := combo.combo_definition.attacks[index]
	if attack is MeleeAttackDefinition:
		return (attack as MeleeAttackDefinition).attack_range + 0.3
	if attack is EarthAttackDefinition:
		return (attack as EarthAttackDefinition).target_range - 0.5
	return PROJECTILE_ATTACK_RANGE

func _has_line_of_sight(other: Node3D) -> bool:
	var me := movement as Node3D
	var origin := me.global_position + Vector3.UP * 1.2
	var destination := other.global_position + Vector3.UP * 1.0
	var query := PhysicsRayQueryParameters3D.create(origin, destination, 1, [(movement as CollisionObject3D).get_rid()])
	var hit := me.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return true
	var collider := hit.get("collider") as Node
	return collider == other or other.is_ancestor_of(collider)

func _on_damaged(_amount: float, _source: Node) -> void:
	if not active or target == null or movement.is_staggered() or randf() >= dodge_on_hit_chance:
		return
	var to_target := target.global_position - (movement as Node3D).global_position
	to_target.y = 0.0
	if to_target.is_zero_approx():
		return
	movement.set_move_direction(to_target.normalized().cross(Vector3.UP) * (1.0 if randf() < 0.5 else -1.0))
	movement.dodge()

func _on_depleted() -> void:
	active = false
	movement.set_input_locked(true)
