class_name PlayerInput
extends Node
## Player input adapter. AI can drive CharacterMovement without using this node.

@export var movement_path: NodePath = NodePath("..")
@export var camera_path: NodePath = NodePath("../CameraRig/SpringArm3D/Camera3D")
@export var aim_provider_path: NodePath = NodePath("../AimProvider")
@export var ability_controller_path: NodePath = NodePath("../AbilityController")
@export var fire_loadout: AbilityLoadout
@export var water_loadout: AbilityLoadout
@export var earth_loadout: AbilityLoadout
@export var air_loadout: AbilityLoadout

@onready var movement: CharacterMovement = get_node_or_null(movement_path) as CharacterMovement
@onready var camera: Camera3D = get_node_or_null(camera_path) as Camera3D
@onready var aim_provider: AimProvider = get_node_or_null(aim_provider_path) as AimProvider
@onready var ability_controller: AbilityController = get_node_or_null(ability_controller_path) as AbilityController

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
	elif event.is_action_pressed("ability_q"):
		_use_q_ability()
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
	match index:
		0:
			selected_loadout = fire_loadout
		1:
			selected_loadout = water_loadout
		2:
			selected_loadout = earth_loadout
		3:
			selected_loadout = air_loadout
	if selected_loadout == null:
		return
	ability_controller.loadout = selected_loadout
	var element := selected_loadout.element
	if element != null:
		print("Selected element: %s" % element.display_name)

func _use_q_ability() -> void:
	if ability_controller == null or aim_provider == null:
		return
	ability_controller.begin_ability(&"q", aim_provider.get_aim_context())

func _on_ability_rejected(ability: AbilityDefinition, reason: StringName) -> void:
	var ability_name := ability.display_name if ability != null else "Q ability"
	print("%s rejected: %s" % [ability_name, reason])
