class_name PlayerInput
extends Node
## Player input adapter. AI can drive CharacterMovement without using this node.

@export var movement_path: NodePath = NodePath("..")
@export var camera_path: NodePath = NodePath("../CameraRig/SpringArm3D/Camera3D")
@export var ability_controller_path: NodePath = NodePath("../AbilityController")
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
@onready var basic_attack_combo: BasicAttackComboController = get_node_or_null(basic_attack_combo_path) as BasicAttackComboController

func _ready() -> void:
	if ability_controller != null:
		ability_controller.ability_rejected.connect(_on_ability_rejected)
	_select_element(0)

func _process(_delta: float) -> void:
	if movement == null or camera == null:
		return
	var input_vector := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var camera_basis := camera.global_transform.basis
	var forward := -camera_basis.z
	var right := camera_basis.x
	forward.y = 0.0
	right.y = 0.0
	var direction := right.normalized() * input_vector.x + forward.normalized() * -input_vector.y
	movement.set_move_direction(direction)
	movement.set_sprint_active(Input.is_action_pressed("sprint"))

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("element_fire"):
		_select_element(0)
	elif event.is_action_pressed("element_water"):
		_select_element(1)
	elif event.is_action_pressed("element_earth"):
		_select_element(2)
	elif event.is_action_pressed("element_air"):
		_select_element(3)
	elif movement != null and event.is_action_pressed("jump"):
		movement.jump()
	elif movement != null and event.is_action_released("jump"):
		movement.release_jump()
	elif movement != null and event.is_action_pressed("dodge"):
		movement.dodge()

func _select_element(index: int) -> void:
	if ability_controller == null:
		return
	var selected_loadout: AbilityLoadout
	var selected_combo: BasicAttackComboDefinition
	match index:
		0:
			selected_loadout = fire_loadout
			selected_combo = fire_basic_combo
		1:
			selected_loadout = water_loadout
			selected_combo = water_basic_combo
		2:
			selected_loadout = earth_loadout
			selected_combo = earth_basic_combo
		3:
			selected_loadout = air_loadout
			selected_combo = air_basic_combo
	if selected_loadout == null:
		return
	ability_controller.loadout = selected_loadout
	if basic_attack_combo != null:
		basic_attack_combo.set_combo_definition(selected_combo)
	var element := selected_loadout.element
	if element != null:
		print("Selected element: %s" % element.display_name)

func _on_ability_rejected(ability: AbilityDefinition, reason: StringName) -> void:
	var ability_name := ability.display_name if ability != null else "Ability"
	print("%s rejected: %s" % [ability_name, reason])
