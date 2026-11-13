class_name ThirdPersonCamera
extends Node3D
## Mouse-look orbit rig. Attach to the player and place at head height.

@export var spring_arm_path: NodePath = NodePath("SpringArm3D")
@export var mouse_sensitivity: float = 0.0025
@export_range(-89.0, 0.0, 1.0) var minimum_pitch_degrees: float = -65.0
@export_range(0.0, 89.0, 1.0) var maximum_pitch_degrees: float = 35.0

@onready var spring_arm: SpringArm3D = get_node_or_null(spring_arm_path) as SpringArm3D
var _yaw: float = 0.0

func _ready() -> void:
	_yaw = global_rotation.y
	var character_body := get_parent() as CollisionObject3D
	if spring_arm != null and character_body != null:
		spring_arm.add_excluded_object(character_body.get_rid())
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _process(_delta: float) -> void:
	# Keep camera yaw world-relative while the character turns toward movement.
	global_rotation.y = _yaw

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= event.relative.x * mouse_sensitivity
		if spring_arm != null:
			var pitch: float = spring_arm.rotation.x - event.relative.y * mouse_sensitivity
			spring_arm.rotation.x = clampf(
				pitch,
				deg_to_rad(minimum_pitch_degrees),
				deg_to_rad(maximum_pitch_degrees)
			)
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
