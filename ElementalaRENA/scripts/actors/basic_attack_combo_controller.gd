class_name BasicAttackComboController
extends Node
## Input and timing driver shared by element-specific basic attack definitions.

signal attack_started(combo_index: int, attack: AbilityDefinition)
signal attack_rejected(reason: StringName)

@export var combo_definition: BasicAttackComboDefinition
@export var ability_controller_path: NodePath = NodePath("../AbilityController")
@export var aim_provider_path: NodePath = NodePath("../AimProvider")
## Disable on AI fighters so the player's mouse clicks don't trigger their combos.
@export var listen_for_player_input: bool = true

var ability_controller: AbilityController
var aim_provider: AimProvider
var _next_index: int = 0
var _active: bool = false
var _remaining: float = 0.0
var _time_since_last_attack: float = INF
var _buffered: bool = false
## Buffs (Overcharge) make attacks recover faster.
var speed_scale: float = 1.0

func _ready() -> void:
	ability_controller = get_node_or_null(ability_controller_path) as AbilityController
	aim_provider = get_node_or_null(aim_provider_path) as AimProvider

func _unhandled_input(event: InputEvent) -> void:
	if listen_for_player_input and event.is_action_pressed("basic_attack"):
		request_attack()
	elif listen_for_player_input and event.is_action_released("basic_attack"):
		release_attack()

## Letting go of the click fires a held air attack (Steel's Momentum Strike).
func release_attack() -> void:
	var held := combo_definition.air_charge_attack if combo_definition != null else null
	if held != null and ability_controller != null and aim_provider != null:
		ability_controller.release_ability(held.ability_id, aim_provider.get_aim_context())

func _process(delta: float) -> void:
	advance_time(delta)

## Public to support deterministic timing checks and non-player input sources.
func advance_time(delta: float) -> void:
	if _time_since_last_attack < INF:
		_time_since_last_attack += delta
	if not _active:
		if _next_index > 0 and _time_since_last_attack > _combo_reset_time():
			_next_index = 0
		return
	_remaining -= delta
	if _remaining > 0.0:
		return
	_active = false
	if _buffered:
		_buffered = false
		_start_next_attack()

## Each accepted click starts at most one attack. A single late click can be buffered.
func request_attack() -> bool:
	if combo_definition == null or combo_definition.attacks.is_empty():
		attack_rejected.emit(&"missing_combo")
		return false
	if _active:
		if _remaining <= combo_definition.input_buffer_seconds and not _buffered:
			_buffered = true
			return true
		return false
	if _next_index > 0 and _time_since_last_attack > _combo_reset_time():
		_next_index = 0
	var held := combo_definition.air_charge_attack
	var body := get_parent() as CharacterMovement
	if held != null and body != null and ability_controller != null and aim_provider != null \
			and (not body.is_on_floor() or body.is_roped()):
		return ability_controller.begin_ability(held.ability_id, aim_provider.get_aim_context())
	return _start_next_attack()

func get_next_combo_index() -> int:
	return _next_index

func set_combo_definition(definition: BasicAttackComboDefinition) -> void:
	if combo_definition == definition:
		return
	combo_definition = definition
	_next_index = 0
	_time_since_last_attack = INF
	_buffered = false

func is_attack_active() -> bool:
	return _active

func _start_next_attack() -> bool:
	if combo_definition == null or combo_definition.attacks.is_empty():
		return false
	if ability_controller == null or aim_provider == null:
		attack_rejected.emit(&"missing_combat_services")
		return false
	var current_element := ability_controller.get_element()
	if not combo_definition.element_id.is_empty() and (current_element == null or current_element.element_id != combo_definition.element_id):
		attack_rejected.emit(&"wrong_element")
		return false
	var index := clampi(_next_index, 0, combo_definition.attacks.size() - 1)
	var definition := combo_definition.attacks[index]
	if definition == null:
		attack_rejected.emit(&"missing_attack")
		return false
	if ability_controller.is_melded():
		attack_rejected.emit(&"melded")
		return false
	# Soft aim assist (D45): nudge onto an enemy near the aim unless they're dodging.
	var aim := AutoAim.assist(get_parent() as Node3D, aim_provider.get_aim_context(), definition)
	if not _execute_attack(definition, aim):
		attack_rejected.emit(&"activation_failed")
		return false
	_active = true
	_remaining = combo_definition.duration_for(index) / maxf(speed_scale * _attack_slow_rate(), 0.1)
	_time_since_last_attack = 0.0
	_next_index = (index + 1) % combo_definition.attacks.size()
	attack_started.emit(index + 1, definition)
	return true

func _execute_attack(definition: AbilityDefinition, aim: AimContext) -> bool:
	return ability_controller.begin_ability(definition.ability_id, aim)

## Lightning's Static discharge slows the victim's basic attacks for a few seconds.
func _attack_slow_rate() -> float:
	var fighter := get_parent()
	if fighter != null and GameClock.now_msec() < int(fighter.get_meta(&"attack_slow_until", 0)):
		return StatusEffects.DISCHARGE_ATTACK_SLOW_RATE
	return 1.0

func _combo_reset_time() -> float:
	return combo_definition.combo_reset_seconds if combo_definition != null else 0.9
