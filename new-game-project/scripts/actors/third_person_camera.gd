class_name ThirdPersonCamera
extends Node3D
## Mouse-look orbit rig with smoothed follow, trauma-based shake and speed FOV kick.

@export var spring_arm_path: NodePath = NodePath("SpringArm3D")
@export var mouse_sensitivity: float = 0.0025
@export_range(-89.0, 0.0, 1.0) var minimum_pitch_degrees: float = -65.0
@export_range(0.0, 89.0, 1.0) var maximum_pitch_degrees: float = 35.0
@export_group("Over The Shoulder")
## Sideways offset of the camera from the character (positive = right shoulder).
@export_range(-2.0, 2.0, 0.05) var shoulder_offset: float = 0.75
## Keeps the camera this far from walls when the shoulder side is blocked.
@export_range(0.05, 1.0, 0.05) var shoulder_wall_margin: float = 0.3
@export_range(1.0, 40.0, 0.5) var shoulder_sharpness: float = 12.0
@export_group("Feel")
## How quickly the rig catches up with the character (higher = tighter).
@export_range(1.0, 60.0, 0.5) var follow_sharpness: float = 16.0
@export_range(1.0, 60.0, 0.5) var vertical_follow_sharpness: float = 9.0
@export_range(0.0, 1.0, 0.01) var max_shake_offset: float = 0.35
@export_range(0.1, 10.0, 0.1) var shake_decay: float = 2.4
@export_range(0.0, 30.0, 0.5) var speed_fov_boost: float = 9.0

@onready var spring_arm: SpringArm3D = get_node_or_null(spring_arm_path) as SpringArm3D
var _yaw: float = 0.0
var _target: Node3D
var _offset: Vector3
var _camera: Camera3D
var _base_fov: float = 75.0
var _trauma: float = 0.0
var _noise_time: float = 0.0
var _current_shoulder: float = 0.0

func _ready() -> void:
	_yaw = global_rotation.y
	_target = get_parent() as Node3D
	_offset = position
	var character_body := get_parent() as CollisionObject3D
	if spring_arm != null and character_body != null:
		spring_arm.add_excluded_object(character_body.get_rid())
	if spring_arm != null:
		_camera = spring_arm.get_node_or_null("Camera3D") as Camera3D
	if _camera != null:
		_base_fov = _camera.fov
	# Follow the character with a little lag instead of being rigidly attached.
	top_level = true
	if _target != null:
		global_position = _target.global_position + _offset
	_current_shoulder = shoulder_offset
	var feel := get_tree().root.get_node_or_null(^"GameFeel")
	if feel != null:
		feel.connect("shake_requested", _on_shake_requested)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func add_trauma(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)

func _process(delta: float) -> void:
	# Real-time delta so hitstop doesn't freeze camera response.
	var real_delta := delta / maxf(Engine.time_scale, 0.001) if Engine.time_scale < 1.0 else delta
	if _target != null and is_instance_valid(_target):
		var goal := _target.global_position + _offset
		var horizontal := 1.0 - exp(-follow_sharpness * delta)
		var vertical := 1.0 - exp(-vertical_follow_sharpness * delta)
		global_position = Vector3(
			lerpf(global_position.x, goal.x, horizontal),
			lerpf(global_position.y, goal.y, vertical),
			lerpf(global_position.z, goal.z, horizontal))
	# Keep camera yaw world-relative while the character turns toward movement.
	global_rotation = Vector3(0.0, _yaw, 0.0)
	_update_shoulder(delta)
	_update_shake(real_delta)
	_update_fov(delta)

## Pushes the spring arm out to the side so the character sits left of the reticle.
## A ray from the head toward the shoulder stops the camera sliding into walls.
func _update_shoulder(delta: float) -> void:
	if spring_arm == null:
		return
	var wanted := shoulder_offset
	if not is_zero_approx(wanted) and is_inside_tree():
		var side := global_transform.basis.x * signf(wanted)
		var from := global_position
		var to := from + side * (absf(wanted) + shoulder_wall_margin)
		var exclusions: Array[RID] = []
		var body := _target as CollisionObject3D
		if body != null:
			exclusions.append(body.get_rid())
		var hit := get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(from, to, spring_arm.collision_mask, exclusions))
		if not hit.is_empty():
			var room := maxf(from.distance_to(hit.position) - shoulder_wall_margin, 0.0)
			wanted = signf(wanted) * minf(absf(wanted), room)
	# Snap in quickly when blocked, ease back out when clear.
	var rate := shoulder_sharpness * (3.0 if absf(wanted) < absf(_current_shoulder) else 1.0)
	_current_shoulder = lerpf(_current_shoulder, wanted, 1.0 - exp(-rate * delta))
	spring_arm.position = Vector3(_current_shoulder, 0.0, 0.0)

func _update_shake(delta: float) -> void:
	if _camera == null:
		return
	_trauma = maxf(_trauma - shake_decay * delta, 0.0)
	_noise_time += delta * 60.0
	var strength := _trauma * _trauma * max_shake_offset
	_camera.h_offset = strength * sin(_noise_time * 1.7) * cos(_noise_time * 0.9)
	_camera.v_offset = strength * cos(_noise_time * 1.3) * sin(_noise_time * 1.1)

func _update_fov(delta: float) -> void:
	var movement := _target as CharacterMovement
	if _camera == null or movement == null:
		return
	var planar := Vector2(movement.velocity.x, movement.velocity.z).length()
	var fraction := clampf((planar - movement.base_speed) / maxf(movement.dash_speed - movement.base_speed, 0.1), 0.0, 1.0)
	_camera.fov = lerpf(_camera.fov, _base_fov + speed_fov_boost * fraction, 1.0 - exp(-6.0 * delta))

func _on_shake_requested(strength: float, origin: Vector3) -> void:
	var attenuation := 1.0
	if origin != Vector3.INF and _target != null:
		attenuation = clampf(1.0 - _target.global_position.distance_to(origin) / 30.0, 0.25, 1.0)
	add_trauma(strength * attenuation)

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
