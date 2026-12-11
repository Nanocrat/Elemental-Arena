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

## Menus disable this so clicking a button doesn't grab the mouse.
var capture_on_click: bool = true

@onready var spring_arm: SpringArm3D = get_node_or_null(spring_arm_path) as SpringArm3D
var _yaw: float = 0.0
var _target: Node3D
var _offset: Vector3
var _camera: Camera3D
var _base_fov: float = 75.0
var _trauma: float = 0.0
var _noise_time: float = 0.0
var _current_shoulder: float = 0.0
var _fov_kick: float = 0.0
var _controller_look_speed: float = 3.0
var _invert_y: bool = false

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
		feel.connect("fov_kick_requested", _on_fov_kick_requested)
	var settings := get_tree().root.get_node_or_null(^"MatchSettings")
	if settings != null:
		settings.connect("settings_changed", _apply_settings)
	_apply_settings()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _apply_settings() -> void:
	var settings := get_tree().root.get_node_or_null(^"MatchSettings")
	if settings == null:
		return
	mouse_sensitivity = settings.get("mouse_sensitivity")
	_controller_look_speed = settings.get("controller_look_speed")
	_invert_y = settings.get("invert_y")
	_base_fov = settings.get("field_of_view")

func add_trauma(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)

## Follow runs on the physics tick, the same tick the character moves on. Following every
## rendered frame instead made the character shake on screens faster than 60 Hz.
func _physics_process(delta: float) -> void:
	if _target != null and is_instance_valid(_target):
		var goal := _target.global_position + _offset
		var horizontal := 1.0 - exp(-follow_sharpness * delta)
		var vertical := 1.0 - exp(-vertical_follow_sharpness * delta)
		global_position = Vector3(
			lerpf(global_position.x, goal.x, horizontal),
			lerpf(global_position.y, goal.y, vertical),
			lerpf(global_position.z, goal.z, horizontal))

func _process(delta: float) -> void:
	# Real-time delta so knockout slow motion doesn't slow camera response.
	var real_delta := delta / maxf(Engine.time_scale, 0.001) if Engine.time_scale < 1.0 else delta
	# Keep camera yaw world-relative while the character turns toward movement.
	global_rotation = Vector3(0.0, _yaw, 0.0)
	_update_controller_look(real_delta)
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

func _update_controller_look(delta: float) -> void:
	if get_tree().paused:
		return
	var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
	if look.is_zero_approx():
		return
	# Ease-in curve: precise near the centre, fast at full tilt.
	look = look * look.length()
	_yaw -= look.x * _controller_look_speed * delta
	_apply_pitch(look.y * _controller_look_speed * 0.7 * delta)

func _apply_pitch(amount: float) -> void:
	if spring_arm == null:
		return
	var pitch: float = spring_arm.rotation.x - amount * (-1.0 if _invert_y else 1.0)
	spring_arm.rotation.x = clampf(pitch, deg_to_rad(minimum_pitch_degrees), deg_to_rad(maximum_pitch_degrees))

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
	# Charged shots (Ice Snipe) narrow the view like a scope while held.
	var zoom := float(movement.get_meta(&"aim_zoom", 0.0))
	_camera.fov = lerpf(_camera.fov, _base_fov + speed_fov_boost * fraction * (0.0 if zoom > 0.0 else 1.0) + _fov_kick - zoom, 1.0 - exp(-(14.0 if zoom > 0.0 else 6.0) * delta))

func _on_fov_kick_requested(amount: float, duration: float) -> void:
	_fov_kick = amount
	var tween := create_tween().set_ignore_time_scale(true)
	tween.tween_interval(duration * 0.6)
	tween.tween_property(self, "_fov_kick", 0.0, duration * 0.4)

func _on_shake_requested(strength: float, origin: Vector3) -> void:
	var attenuation := 1.0
	if origin != Vector3.INF and _target != null:
		attenuation = clampf(1.0 - _target.global_position.distance_to(origin) / 30.0, 0.25, 1.0)
	add_trauma(strength * attenuation)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= event.relative.x * mouse_sensitivity
		_apply_pitch(event.relative.y * mouse_sensitivity)
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE 			and not get_tree().paused and capture_on_click:
		# Clicking back into the window recaptures the mouse (menus turn this off).
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
