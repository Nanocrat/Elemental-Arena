class_name AbilityController
extends Node
## Character capability API; player input and AI call this same interface.

signal ability_started(ability: AbilityDefinition)
signal ability_finished(ability: AbilityDefinition)
signal ability_rejected(ability: AbilityDefinition, reason: StringName)

@export var loadout: AbilityLoadout:
	set(value):
		loadout = value
		_apply_element_traits()
@export var user_path: NodePath = NodePath("..")

const ATTACK_FACING_SECONDS: float = 0.4

var _user: Node3D
var _cooldown_until: Dictionary = {}
var _active_executors: Dictionary = {}
var _activating_ids: Dictionary = {}
var _finished_during_activation: Dictionary = {}

func _ready() -> void:
	_user = get_node_or_null(user_path) as Node3D
	_apply_element_traits()

func _apply_element_traits() -> void:
	if not is_inside_tree():
		return
	var movement := get_node_or_null(user_path) as CharacterMovement
	if movement != null:
		movement.apply_element_traits(get_element())

func get_element() -> ElementDefinition:
	return loadout.element if loadout != null else null

func get_abilities() -> Array[AbilityDefinition]:
	return loadout.get_abilities() if loadout != null else []

func begin_ability(ability_id: StringName, aim: AimContext) -> bool:
	var definition := _find_ability(ability_id)
	if definition == null or definition.executor_scene == null or _user == null:
		ability_rejected.emit(definition, &"unavailable")
		return false
	var user_health := HealthComponent.find_on(_user)
	if user_health != null and not user_health.is_alive():
		ability_rejected.emit(definition, &"dead")
		return false
	var user_movement := _user as CharacterMovement
	if user_movement != null and user_movement.is_staggered():
		ability_rejected.emit(definition, &"staggered")
		return false
	if _active_executors.has(ability_id):
		ability_rejected.emit(definition, &"already_active")
		return false
	if Time.get_ticks_msec() < int(_cooldown_until.get(ability_id, 0)):
		ability_rejected.emit(definition, &"cooldown")
		return false
	var instance := definition.executor_scene.instantiate()
	if instance == null:
		push_error("Ability '%s' executor scene failed to instantiate." % ability_id)
		ability_rejected.emit(definition, &"invalid_executor")
		return false
	var executor := instance as AbilityExecutor
	if executor == null:
		var root_type := instance.get_class()
		var scene_path := definition.executor_scene.resource_path
		push_error("Ability '%s' executor scene '%s' has root type '%s'; expected AbilityExecutor." % [ability_id, scene_path, root_type])
		instance.free()
		ability_rejected.emit(definition, &"invalid_executor")
		return false
	_user.add_child(executor)
	executor.setup(_user, definition)
	executor.completed.connect(_on_executor_completed.bind(ability_id, executor))
	_active_executors[ability_id] = executor
	_activating_ids[ability_id] = true
	var activated := executor.activate(aim)
	_activating_ids.erase(ability_id)
	if not activated:
		_finished_during_activation.erase(ability_id)
		_active_executors.erase(ability_id)
		_stop_movement_if_needed(definition)
		executor.cancel()
		ability_rejected.emit(definition, &"activation_failed")
		return false
	_cooldown_until[ability_id] = Time.get_ticks_msec() + int(definition.cooldown_seconds * 1000.0)
	_face_aim(aim)
	ability_started.emit(definition)
	if _finished_during_activation.has(ability_id):
		_finished_during_activation.erase(ability_id)
		ability_finished.emit(definition)
	return true

## Seconds until the ability can be used again (0 when ready or unknown).
func get_cooldown_remaining(ability_id: StringName) -> float:
	var until := int(_cooldown_until.get(ability_id, 0))
	return maxf(float(until - Time.get_ticks_msec()) / 1000.0, 0.0)

func get_ability(ability_id: StringName) -> AbilityDefinition:
	return _find_ability(ability_id)

func release_ability(ability_id: StringName, aim: AimContext) -> void:
	var executor := _active_executors.get(ability_id) as AbilityExecutor
	if executor == null:
		return
	executor.release(aim)

func cancel_ability(ability_id: StringName) -> void:
	var executor := _active_executors.get(ability_id) as AbilityExecutor
	if executor == null:
		return
	_active_executors.erase(ability_id)
	_stop_movement_if_needed(executor.definition)
	executor.cancel()

func _on_executor_completed(ability_id: StringName, executor: AbilityExecutor) -> void:
	if _active_executors.get(ability_id) == executor:
		_active_executors.erase(ability_id)
		_stop_movement_if_needed(executor.definition)
		if _activating_ids.has(ability_id):
			_finished_during_activation[ability_id] = true
		else:
			ability_finished.emit(executor.definition)

func _face_aim(aim: AimContext) -> void:
	var movement := _user as CharacterMovement
	if movement == null or aim == null:
		return
	var direction := aim.target_position - _user.global_position if aim.has_target_position else aim.direction
	movement.face_direction(direction, ATTACK_FACING_SECONDS)

func _stop_movement_if_needed(definition: AbilityDefinition) -> void:
	if definition == null or definition.behavior_type != AbilityDefinition.BehaviorType.MOVEMENT or _user == null:
		return
	var movement := _user as CharacterMovement
	if movement == null:
		movement = _user.get_node_or_null("CharacterMovement") as CharacterMovement
	if movement != null:
		movement.end_movement_ability()

func _find_ability(ability_id: StringName) -> AbilityDefinition:
	for ability in get_abilities():
		if ability.ability_id == ability_id:
			return ability
	return null
