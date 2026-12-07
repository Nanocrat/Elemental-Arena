class_name AIFighterBrain
extends Node
## Drives an AI fighter through the same APIs the player uses:
## CharacterMovement, BasicAttackComboController and AbilityController.

enum ElementChoice { RANDOM, FIRE, WATER, EARTH, AIR }

const FIGHTER_GROUP: StringName = &"fighters"
const ABILITY_IDS: Array[StringName] = [&"q", &"e", &"r", &"f", &"c"]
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
@export_range(0.1, 3.0, 0.05) var min_attack_delay: float = 0.7
@export_range(0.1, 3.0, 0.05) var max_attack_delay: float = 1.4
## Multiplies every ability's ai_use_chance. Higher = uses Q/E/R more often.
@export_range(0.0, 5.0, 0.05) var ability_aggression: float = 1.0
## Chance to dodge sideways after taking a hit.
@export_range(0.0, 1.0, 0.01) var dodge_on_hit_chance: float = 0.3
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
var _think_left: float = 0.0
var _attack_delay_left: float = 1.5
var _strafe_sign: float = 1.0
var _strafe_switch_left: float = 1.5
var _agent: NavigationAgent3D
var _stuck_time: float = 0.0
var _last_position: Vector3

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
		choice = (randi() % 4 + 1) as ElementChoice
	var loadouts := [null, fire_loadout, water_loadout, earth_loadout, air_loadout]
	var combos := [null, fire_basic_combo, water_basic_combo, earth_basic_combo, air_basic_combo]
	var loadout := loadouts[choice] as AbilityLoadout
	if loadout == null:
		return
	ability_controller.loadout = loadout
	combo.set_combo_definition(combos[choice] as BasicAttackComboDefinition)

func get_element() -> ElementDefinition:
	return ability_controller.get_element() if ability_controller != null else null

func _physics_process(delta: float) -> void:
	if not active or movement == null:
		return
	_attack_delay_left -= delta
	_strafe_switch_left -= delta
	_think_left -= delta
	if _think_left > 0.0:
		return
	_think_left = think_interval
	_think()

func _think() -> void:
	target = _find_target()
	aim_provider.target = target
	if target == null:
		movement.set_move_direction(Vector3.ZERO)
		movement.set_sprint_active(false)
		return

	var me := movement as Node3D
	var to_target := target.global_position - me.global_position
	to_target.y = 0.0
	var distance := to_target.length()
	var toward := to_target / distance if distance > 0.01 else -me.global_transform.basis.z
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
	# Obstacles in the way: follow the navigation mesh instead of walking into them.
	if _navigation_available() and not _direct_path_clear(target):
		var next := _agent.get_next_path_position()
		var to_next := next - me.global_position
		to_next.y = 0.0
		if to_next.length() > 0.2:
			move = to_next.normalized()
			sprint = distance > 6.0
	movement.set_move_direction(move)
	movement.set_sprint_active(sprint)
	_check_stuck(move)

	var can_see := _has_line_of_sight(target)
	if can_see and _attack_delay_left <= 0.0 and distance <= _next_attack_range():
		if combo.request_attack():
			_attack_delay_left = randf_range(min_attack_delay, max_attack_delay)
	if can_see and _attack_delay_left <= 0.0:
		_try_ability(distance)

## Each ability declares the range band where the AI should use it (AbilityDefinition.ai_*).
func _try_ability(distance: float) -> void:
	# Heat elements back off before overheating.
	if ability_controller.uses_heat() and ability_controller.get_heat_fraction() > 0.65:
		return
	for ability_id in ABILITY_IDS:
		var ability := ability_controller.get_ability(ability_id)
		if ability == null or ability.ai_max_range <= 0.0:
			continue
		if ability.ai_max_health_fraction < 1.0 and health != null 				and health.current_health / health.maximum_health > ability.ai_max_health_fraction:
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

func _navigation_available() -> bool:
	if _agent == null or not _agent.is_inside_tree():
		return false
	if get_tree().get_first_node_in_group(&"navigation_ready") == null:
		return false
	_agent.target_position = target.global_position
	return true

## True when nothing static blocks a straight run at knee and chest height.
func _direct_path_clear(other: Node3D) -> bool:
	var me := movement as Node3D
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
		movement.jump()
		get_tree().create_timer(0.35, false).timeout.connect(movement.release_jump)
		_stuck_time = 0.0
		_strafe_sign = -_strafe_sign

func _find_target() -> Node3D:
	var my_health := health
	var best: Node3D
	var best_distance := INF
	for node in get_tree().get_nodes_in_group(FIGHTER_GROUP):
		var fighter := node as Node3D
		if fighter == null or fighter == movement:
			continue
		var fighter_health := HealthComponent.find_on(fighter)
		if fighter_health == null or not fighter_health.is_alive():
			continue
		if my_health != null and my_health.team_id != 0 and my_health.team_id == fighter_health.team_id:
			continue
		var distance := (movement as Node3D).global_position.distance_squared_to(fighter.global_position)
		if distance < best_distance:
			best_distance = distance
			best = fighter
	return best

func _first_combo_attack() -> AbilityDefinition:
	if combo.combo_definition == null or combo.combo_definition.attacks.is_empty():
		return null
	return combo.combo_definition.attacks[0]

func _preferred_range() -> float:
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
