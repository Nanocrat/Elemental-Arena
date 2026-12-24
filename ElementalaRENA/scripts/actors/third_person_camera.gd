class_name ThirdPersonCamera
extends Node3D
## Mouse-look orbit rig over the fighter's shoulder. Runs entirely per rendered frame and follows where the model is
## drawn (PlayerAnimationController.get_smooth_position), so it glides at any frame rate. It eases back when he
## sprints or fights up close, pulls in from walls at once and drifts out again, dips on landings, leans into
## wall runs, and takes hits as a short push (`nudge`) on top of the shake.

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
## The rig never falls further behind than this on long falls and launches (metres).
@export_range(0.2, 5.0, 0.1) var max_vertical_lag: float = 1.3
@export_group("Distance")
## Extra metres behind the fighter at full sprint, and with an enemy at arm's length (so both fit in view).
@export_range(0.0, 2.0, 0.05) var sprint_pull_back: float = 0.5
@export_range(0.0, 2.0, 0.05) var close_fight_pull_back: float = 0.45
@export_range(1.0, 12.0, 0.5) var close_fight_range: float = 4.5
## How fast the camera drifts back out after a wall pushed it in.
@export_range(0.5, 20.0, 0.5) var arm_return_sharpness: float = 5.0
@export_range(0.05, 0.5, 0.01) var arm_radius: float = 0.2
@export_group("")
## Roll (radians) towards the wall while wall running.
const WALL_RUN_ROLL: float = 0.06
## The spring that takes hits and landings: stiffness and damping (settles in about a third of a second).
const NUDGE_STIFFNESS: float = 210.0
const NUDGE_DAMPING: float = 21.0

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
## Degrees the view is punched in by a landed blow, and the smoothed view under it.
var _fov_punch: float = 0.0
var _fov_calm: float = 0.0
var _controller_look_speed: float = 3.0
var _invert_y: bool = false
var _arm_length: float = 3.6
var _pull_back: float = 0.0
var _roll: float = 0.0
## Camera-plane push from hits and landings (right, up) and its speed.
var _nudge: Vector2 = Vector2.ZERO
var _nudge_speed: Vector2 = Vector2.ZERO
## The player's "Screen shake" setting: scales the shake and the pushes.
var _shake_scale: float = 1.0
var _enemy_check_left: float = 0.0
var _enemy_close: bool = false
var _arm_shape := SphereShape3D.new()
## This camera is the one opening effects in front of fighters (ClearView).
var _clears_view: bool = false

func _ready() -> void:
	_yaw = global_rotation.y
	_target = get_parent() as Node3D
	_offset = position
	var character_body := get_parent() as CollisionObject3D
	if spring_arm != null and character_body != null:
		spring_arm.add_excluded_object(character_body.get_rid())
	if spring_arm != null:
		_camera = spring_arm.get_node_or_null("Camera3D") as Camera3D
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # moved every frame already; the engine's own would lag it
	if spring_arm != null:
		# This script places the camera on the arm every frame (_update_arm); the node's own 60 Hz pass would fight it.
		spring_arm.set_physics_process_internal(false)
		_arm_length = spring_arm.spring_length
	if _camera != null:
		_base_fov = _camera.fov
	var movement := _target as CharacterMovement
	if movement != null:
		movement.landed.connect(func(fall_speed: float) -> void:
			if fall_speed > 6.0:
				_nudge_speed.y -= clampf(fall_speed * 0.09, 0.0, 1.8)
				GameFeel.rumble(0.0, clampf(fall_speed * 0.02, 0.1, 0.5), 0.1))
		GameFeel.hit_dealt.connect(_on_hit_dealt)
		var health := HealthComponent.find_on(movement)
		if health != null:
			health.damaged.connect(_on_hit_taken)
	# Follow the character with a little lag instead of being rigidly attached.
	top_level = true
	if _target != null:
		global_position = _target.global_position + _offset
	_current_shoulder = shoulder_offset
	var feel := get_tree().root.get_node_or_null(^"GameFeel")
	if feel != null:
		feel.connect("shake_requested", _on_shake_requested)
		feel.connect("fov_kick_requested", _on_fov_kick_requested)
		feel.connect("punch", _on_punch)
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
	_shake_scale = settings.get("screen_shake")

func add_trauma(amount: float) -> void:
	_trauma = clampf(_trauma + amount, 0.0, 1.0)

func _on_hit_taken(amount: float, source: Node) -> void:
	if amount < 2.0 or not GameFeel.enabled:   # burning and the like
		return
	var from := source as Node3D
	var away := _target.global_position - from.global_position if from != null else global_basis.z
	nudge(away, clampf(amount * 0.09, 0.6, 3.0))
	GameFeel.rumble(clampf(amount * 0.02, 0.15, 0.7), clampf(amount * 0.035, 0.2, 1.0), clampf(amount * 0.01, 0.1, 0.3))

func _on_hit_dealt(fighter: Node3D, _at: Vector3, amount: float) -> void:
	if fighter != _target or amount < 2.0:
		return
	GameFeel.rumble(clampf(amount * 0.02, 0.15, 0.6), 0.0, 0.08)

## The player's own blow landed (HitFeel).
func _on_punch(way: Vector3, shove: float, zoom: float) -> void:
	nudge(way, shove)
	_fov_punch = maxf(_fov_punch, zoom * _shake_scale)

## A short push of the view, in world space: a blow shoves the camera the way it lands, then it springs back.
func nudge(direction: Vector3, strength: float) -> void:
	if _camera == null or direction.is_zero_approx():
		return
	var local := _camera.global_basis.inverse() * direction.normalized()
	_nudge_speed = (_nudge_speed + Vector2(local.x, local.y + absf(local.z) * 0.35) * strength).limit_length(6.0)

func _follow(delta: float) -> void:
	if _target == null or not is_instance_valid(_target):
		return
	var goal := PlayerAnimationController.smooth_position_of(_target) + _offset
	var horizontal := 1.0 - exp(-follow_sharpness * delta)
	var vertical := 1.0 - exp(-vertical_follow_sharpness * delta)
	global_position = Vector3(
		lerpf(global_position.x, goal.x, horizontal),
		clampf(lerpf(global_position.y, goal.y, vertical), goal.y - max_vertical_lag, goal.y + max_vertical_lag),
		lerpf(global_position.z, goal.z, horizontal))

func _process(delta: float) -> void:
	# Real-time delta so knockout slow motion doesn't slow camera response.
	var real_delta := delta / maxf(Engine.time_scale, 0.001) if Engine.time_scale < 1.0 else delta
	_follow(delta)
	_update_controller_look(real_delta)
	# Keep camera yaw world-relative while the character turns toward movement.
	global_rotation = Vector3(0.0, _yaw, 0.0)
	_update_shoulder(delta)
	_update_arm(delta)
	_update_shake(real_delta)
	_update_fov(delta)
	if _camera != null and _camera.current and is_instance_valid(_target):
		ClearView.follow(_target)
		_clears_view = true
	elif _clears_view:
		ClearView.close()
		_clears_view = false

func _exit_tree() -> void:
	if _clears_view:
		ClearView.close()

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

## Places the camera at the end of the arm: in at once when something is in the way, back out gently.
func _update_arm(delta: float) -> void:
	if spring_arm == null or _camera == null:
		return
	_enemy_check_left -= delta
	if _enemy_check_left <= 0.0:
		_enemy_check_left = 0.2
		_enemy_close = CombatQuery.nearest_visible_enemy(_target, close_fight_range) != null
	var movement := _target as CharacterMovement
	var wanted_back := close_fight_pull_back if _enemy_close else 0.0
	if movement != null:
		var planar := Vector2(movement.velocity.x, movement.velocity.z).length()
		wanted_back += sprint_pull_back * clampf(inverse_lerp(movement.base_speed, movement.sprint_speed, planar), 0.0, 1.0)
	_pull_back = lerpf(_pull_back, wanted_back, 1.0 - exp(-2.5 * delta))
	var reach := spring_arm.spring_length + _pull_back
	var query := PhysicsShapeQueryParameters3D.new()
	_arm_shape.radius = arm_radius
	query.shape = _arm_shape
	query.transform = Transform3D(Basis.IDENTITY, spring_arm.global_position)
	query.motion = spring_arm.global_basis.z * reach
	query.collision_mask = spring_arm.collision_mask
	if _target is CollisionObject3D:
		query.exclude = [(_target as CollisionObject3D).get_rid()]
	var free := reach * get_world_3d().direct_space_state.cast_motion(query)[0]
	_arm_length = free if free < _arm_length else lerpf(_arm_length, free, 1.0 - exp(-arm_return_sharpness * delta))
	_camera.position = Vector3(0.0, 0.0, _arm_length)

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
	# Gentle enough a curve that a light blow still shows (a square hid it).
	var strength := pow(_trauma, 1.4) * max_shake_offset * _shake_scale
	# Small fixed steps, so the spring feels the same at 30 and 240 frames a second.
	var left := minf(delta, 0.1)
	while left > 0.0:
		var step := minf(left, 0.008)
		_nudge_speed -= (_nudge * NUDGE_STIFFNESS + _nudge_speed * NUDGE_DAMPING) * step
		_nudge += _nudge_speed * step
		left -= step
	_camera.h_offset = strength * sin(_noise_time * 1.7) * cos(_noise_time * 0.9) + _nudge.x * _shake_scale
	_camera.v_offset = strength * cos(_noise_time * 1.3) * sin(_noise_time * 1.1) + _nudge.y * _shake_scale
	var movement := _target as CharacterMovement
	var lean := 0.0
	if movement != null and movement.movement_mode == CharacterMovement.MovementMode.WALL_RUN:
		lean = -signf(global_basis.x.dot(movement.get_wall_run_normal())) * WALL_RUN_ROLL
	_roll = lerpf(_roll, lean, 1.0 - exp(-7.0 * delta))
	_camera.rotation.z = _roll + strength * 0.12 * sin(_noise_time * 1.1)

func _update_fov(delta: float) -> void:
	var movement := _target as CharacterMovement
	if _camera == null or movement == null:
		return
	var planar := Vector2(movement.velocity.x, movement.velocity.z).length()
	var fraction := clampf((planar - movement.base_speed) / maxf(movement.dash_speed - movement.base_speed, 0.1), 0.0, 1.0)
	# Charged shots (Ice Snipe) narrow the view like a scope while held.
	var zoom := float(movement.get_meta(&"aim_zoom", 0.0))
	if _fov_calm <= 0.0:
		_fov_calm = _camera.fov
	_fov_punch *= exp(-13.0 * delta)
	_fov_calm = lerpf(_fov_calm, _base_fov + speed_fov_boost * fraction * (0.0 if zoom > 0.0 else 1.0) - zoom, 1.0 - exp(-(14.0 if zoom > 0.0 else 6.0) * delta))
	_camera.fov = clampf(_fov_calm + _fov_kick - _fov_punch, 20.0, 130.0)

func _on_fov_kick_requested(amount: float, duration: float) -> void:
	if _kick_tween != null:
		_kick_tween.kill()
	_kick_tween = create_tween().set_ignore_time_scale(true)
	_kick_tween.tween_property(self, "_fov_kick", amount, 0.05).set_ease(Tween.EASE_OUT)
	_kick_tween.tween_interval(maxf(duration * 0.5 - 0.05, 0.0))
	_kick_tween.tween_property(self, "_fov_kick", 0.0, duration * 0.6).set_trans(Tween.TRANS_SINE)

var _kick_tween: Tween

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
