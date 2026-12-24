class_name PlayerInput
extends Node
## Player input adapter. AI can drive CharacterMovement without using this node.

signal element_changed(element: ElementDefinition)

const SPECIAL_ABILITY_ID: StringName = &"q"

@export var movement_path: NodePath = NodePath("..")
@export var camera_path: NodePath = NodePath("../CameraRig/SpringArm3D/Camera3D")
@export var ability_controller_path: NodePath = NodePath("../AbilityController")
@export var aim_provider_path: NodePath = NodePath("../AimProvider")
@export var health_path: NodePath = NodePath("../HealthComponent")
@export var fire_loadout: AbilityLoadout
@export var water_loadout: AbilityLoadout
@export var earth_loadout: AbilityLoadout
@export var air_loadout: AbilityLoadout
@export var fire_basic_combo: BasicAttackComboDefinition
@export var water_basic_combo: BasicAttackComboDefinition
@export var earth_basic_combo: BasicAttackComboDefinition
@export var air_basic_combo: BasicAttackComboDefinition
@export var basic_attack_combo_path: NodePath = NodePath("../BasicAttackComboController")

@onready var movement: CharacterMovement = get_node_or_null(movement_path) as CharacterMovement
@onready var camera: Camera3D = get_node_or_null(camera_path) as Camera3D
@onready var ability_controller: AbilityController = get_node_or_null(ability_controller_path) as AbilityController
@onready var aim_provider: AimProvider = get_node_or_null(aim_provider_path) as AimProvider
@onready var health: HealthComponent = get_node_or_null(health_path) as HealthComponent
@onready var basic_attack_combo: BasicAttackComboController = get_node_or_null(basic_attack_combo_path) as BasicAttackComboController

func _ready() -> void:
	if ability_controller != null:
		ability_controller.overdraws = true
		ability_controller.ability_rejected.connect(_on_ability_rejected)
	if health != null:
		health.depleted.connect(_on_depleted)
	var settings := get_tree().root.get_node_or_null(^"MatchSettings")
	_select_element(int(settings.call("player_round_element")) if settings != null else 0)
	# Our own fighter wears the colour picked on element select (online puppets keep colour 0).
	var rig := get_parent().get_node_or_null("VisualRig") as PlayerAnimationController
	if rig != null and settings != null and is_multiplayer_authority():
		rig.set_palette(int(settings.get("player_palette")))

## Ability being aimed with hold-to-place (empty when none) and its ground marker.
var _placing: StringName = &""
var _indicator: PlacementIndicator
var _placement_target: Vector3

const ABILITY_ACTIONS: Dictionary = {
	"special_ability": &"q", "ability_e": &"e", "ability_r": &"r",
	"ability_f": &"f", "ability_c": &"c", "ultimate": &"x", "secondary": &"rmb",
}

## A press that can't work yet (staggered, a cooldown about to end, a blow about to land) is remembered this long
## and goes off the moment it can.
const PRESS_MEMORY: float = 0.15
var _remembered: StringName = &""
var _remembered_left: float = 0.0
## The key was already let go: fire as a tap, don't wait for a release that has been and gone.
var _remembered_released: bool = false
var _catch_down: bool = false
const DODGE_PRESS: StringName = &"dodge"

## A press while still committed to a move waits this long for the blow to land; one made earlier fumbles the link (D93).
const LINK_MEMORY: float = 0.22

func _remember(press: StringName) -> void:
	var early := press != DODGE_PRESS and ability_controller != null and ability_controller.get_refusal(ability_controller.version_for_now(press)) == &"committed"
	if not (early and not _remembered.is_empty() and _remembered_left > 0.0):   # mashing doesn't buy more time
		_remembered_left = LINK_MEMORY if early else PRESS_MEMORY
	_remembered = press
	_remembered_released = false

func _update_remembered(delta: float) -> void:
	if _remembered.is_empty():
		return
	_remembered_left -= delta
	if _remembered == DODGE_PRESS:
		var stunned := movement.is_staggered() and not movement.is_knocked_down()
		if stunned and _remembered_left <= 0.0:
			_remembered = &""
		elif not stunned and movement.get_dodge_cooldown_remaining() <= 0.0:
			_remembered = &""
			movement.dodge()
	elif _remembered_left <= 0.0 or not _must_wait(_remembered):
		# Free to go, or out of patience: then it casts over the wind-up, or is refused as before.
		var press := _remembered
		_remembered = &""
		if ability_controller.get_refusal(ability_controller.version_for_now(press)) == &"committed":
			ability_controller.fumble()
			return
		if _remembered_released:
			use_ability(press)
			ability_controller.release_ability(press, aim_provider.get_aim_context())
		else:
			_cast_or_place(press)

## Whether pressing `ability_id` now should wait a moment rather than fire or fail.
func _must_wait(ability_id: StringName) -> bool:
	match ability_controller.get_refusal(ability_controller.version_for_now(ability_id)):
		&"committed":
			return true
		&"":
			var ability := ability_controller.get_ability(ability_id)
			return basic_attack_combo != null and not ability.urgent and basic_attack_combo.is_winding_up() \
				and not ability_controller.can_recast(ability_id)
		&"staggered":
			return true
		&"already_active":
			return not ability_controller.has_recast(ability_id)   # its guard against double taps stays
		&"cooldown":
			return ability_controller.get_cooldown_remaining(ability_id) <= PRESS_MEMORY
	return false

func _process(delta: float) -> void:
	if not _placing.is_empty():
		_update_placement()
	if movement == null or camera == null:
		return
	if ability_controller != null and aim_provider != null:
		_update_remembered(delta)
	var input_vector := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var camera_basis := camera.global_transform.basis
	var forward := -camera_basis.z
	var right := camera_basis.x
	forward.y = 0.0
	right.y = 0.0
	var direction := right.normalized() * input_vector.x + forward.normalized() * -input_vector.y
	movement.set_move_direction(direction)
	# The fighter faces where the camera looks: strafes sideways, walks back slowly (CharacterMovement.aim_forward).
	movement.aim_forward = forward.normalized()
	movement.set_sprint_active(Input.is_action_pressed("sprint"))
	movement.set_descend_held(Input.is_action_pressed("dodge"))

func _switching_allowed() -> bool:
	var settings := get_tree().root.get_node_or_null(^"MatchSettings")
	return settings == null or bool(settings.call("element_switching_allowed"))

func _unhandled_input(event: InputEvent) -> void:
	if _is_element_event(event) and not _switching_allowed():
		return
	if event.is_action_pressed("element_fire"):
		_select_element(0)
	elif event.is_action_pressed("element_water"):
		_select_element(1)
	elif event.is_action_pressed("element_earth"):
		_select_element(2)
	elif event.is_action_pressed("element_air"):
		_select_element(3)
	elif event.is_action_pressed("element_lightning"):
		_select_element(4)
	elif event.is_action_pressed("element_shadow"):
		_select_element(5)
	elif event.is_action_pressed("element_steel"):
		_select_element(6)
	elif _handle_ability_event(event):
		return
	elif movement != null and event.is_action_pressed("jump"):
		var duel := Duelist.of(movement)
		if duel == null or not duel.try_chase():
			movement.jump()
	elif event.is_action_released("catch"):
		_catch_down = false
		var guard := Duelist.of(movement)
		if guard != null:
			guard.release_guard()
	elif movement != null and event.is_action_pressed("catch") and not _catch_down:
		_catch_down = true   # a trigger reports every small movement as another press
		var catcher := Duelist.of(movement)
		if catcher != null:
			catcher.press_guard()
	elif movement != null and event.is_action_released("jump"):
		movement.release_jump()
	elif movement != null and event.is_action_pressed("dodge"):
		var wait := movement.get_dodge_cooldown_remaining()
		if movement.is_staggered() and not movement.is_knocked_down():
			wait = maxf(wait, movement.get_stagger_left())
		if wait > 0.0 and wait <= PRESS_MEMORY:
			_remember(DODGE_PRESS)
		else:
			movement.dodge()

## Presses start a cast (or start aiming a placed ability); releases end held abilities
## (Dragon's Breath, Inferno Vortex) or drop the aimed one where the marker is.
func _handle_ability_event(event: InputEvent) -> bool:
	for action in ABILITY_ACTIONS:
		var ability_id: StringName = ABILITY_ACTIONS[action]
		if event.is_action_pressed(action):
			if not _placing.is_empty() and _placing != ability_id:
				_cancel_placement()
			_press_ability(ability_id)
			return true
		if event.is_action_released(action):
			if _remembered == ability_id:
				_remembered_released = true
			elif _placing == ability_id:
				_finish_placement()
			elif ability_controller != null and aim_provider != null:
				ability_controller.release_ability(ability_id, aim_provider.get_aim_context())
			return true
	return false

func _press_ability(ability_id: StringName) -> void:
	if ability_controller == null:
		return
	if aim_provider != null and _must_wait(ability_id):
		_remember(ability_id)
		return
	_cast_or_place(ability_id)

func _cast_or_place(ability_id: StringName) -> void:
	var ability := ability_controller.get_ability(ability_controller.version_for_now(ability_id))
	var settings := get_tree().root.get_node_or_null(^"MatchSettings")
	var quick := settings != null and bool(settings.get("quick_cast"))
	# Held ultimates aim themselves while the key is down (UltimateExecutor), so they start on the press.
	var held := ability is UltimateDefinition and (ability as UltimateDefinition).ult_hold_max > 0.0
	if ability == null or ability.placement_range <= 0.0 or quick or held or not _can_cast_now(ability_id):
		use_ability(ability_id)
		return
	_placing = ability_id
	_indicator = PlacementIndicator.new()
	var element := ability_controller.get_element()
	_indicator.setup(ability, UiKit.element_color(element.element_id if element != null else &""))
	get_tree().current_scene.add_child(_indicator)
	_update_placement()

## Only show a marker for something that would actually cast (otherwise the press just
## reports cooldown/charging like before).
func _can_cast_now(ability_id: StringName) -> bool:
	if not ability_controller.enabled or ability_controller.get_cooldown_remaining(ability_id) > 0.0:
		return false
	if ability_id == AbilityController.ULTIMATE_ID and not ability_controller.is_ultimate_ready():
		return false
	return not (movement != null and (movement.is_staggered() or movement.is_input_locked()))

func _update_placement() -> void:
	var ability := ability_controller.get_ability(_placing) if ability_controller != null else null
	if ability == null or aim_provider == null or movement == null or not _can_cast_now(_placing):
		_cancel_placement()
		return
	var aim := aim_provider.get_aim_context()
	var point := aim.target_position if aim.has_target_position else aim.origin + aim.direction * ability.placement_range
	var offset := point - movement.global_position
	offset.y = 0.0
	if offset.length_squared() < 0.01:
		offset = -movement.global_transform.basis.z
	var distance := clampf(offset.length(), ability.placement_min_range, ability.placement_range)
	var spot := movement.global_position + offset.normalized() * distance
	var ground := CombatQuery.ground_below(movement, spot + Vector3.UP * 2.0, movement, 8.0, 30.0, 0.2)
	_placement_target = ground.position if not ground.is_empty() else Vector3(spot.x, movement.global_position.y, spot.z)
	if _indicator != null:
		_indicator.place(_placement_target, movement.global_position)

func _finish_placement() -> void:
	var ability_id := _placing
	var origin := movement.global_position + Vector3.UP * 1.5 if movement != null else _placement_target
	_cancel_placement()
	if ability_controller == null:
		return
	var aim := AimContext.new(origin, (_placement_target - origin).normalized())
	aim.target_position = _placement_target
	aim.has_target_position = true
	ability_controller.begin_ability(ability_id, aim)

func _cancel_placement() -> void:
	_placing = &""
	if _indicator != null and is_instance_valid(_indicator):
		_indicator.queue_free()
	_indicator = null

func _is_element_event(event: InputEvent) -> bool:
	for action in ["element_fire", "element_water", "element_earth", "element_air", "element_lightning", "element_shadow", "element_steel"]:
		if event.is_action_pressed(action):
			return true
	return false

func use_special_ability() -> bool:
	return use_ability(SPECIAL_ABILITY_ID)

func use_ability(ability_id: StringName) -> bool:
	if ability_controller == null or aim_provider == null:
		return false
	return ability_controller.begin_ability(ability_id, aim_provider.get_aim_context())

## Public for online play: the fighter's owner tells other peers which element they switched to.
func select_element(index: int) -> void:
	_select_element(index)

func _select_element(index: int) -> void:
	if ability_controller == null or index < 0 or index >= MatchSettings.ELEMENT_IDS.size():
		return
	var selected_loadout := MatchSettings.element_loadout(index)
	if selected_loadout == null:
		return
	_remembered = &""
	ability_controller.loadout = selected_loadout
	if basic_attack_combo != null:
		basic_attack_combo.set_combo_definition(MatchSettings.element_combo(index))
	var element := selected_loadout.element
	if element != null:
		print("Selected element: %s" % element.display_name)
	element_changed.emit(element)

func _on_depleted() -> void:
	_remembered = &""
	_cancel_placement()
	if movement != null:
		movement.set_input_locked(true)

func _on_ability_rejected(ability: AbilityDefinition, reason: StringName) -> void:
	if reason in [&"cooldown", &"dead", &"staggered", &"overheated", &"already_active", &"locked", &"committed"]:
		return
	var ability_name := ability.display_name if ability != null else "Ability"
	print("%s rejected: %s" % [ability_name, reason])
