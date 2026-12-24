class_name FrostboundGuillemot
extends Node3D
## A black guillemot on the harbour's rails, booms and ridges: it stands and looks about, whirrs off low and fast when
## something comes near, and settles again on a quiet perch. Cosmetic, so every online peer has its own.

enum Mode { PERCHED, FLYING, LANDING }

const SIZE: float = 1.5
const SPEED: float = 10.5

var mode: Mode = Mode.PERCHED
var perch: Vector3

var _body: MeshInstance3D
var _velocity: Vector3 = Vector3.ZERO
var _goal: Vector3
var _clock: float = 0.0
var _wait: float = 2.0
var _alarm: float = -1.0
var _stride: float = 0.0

func setup(body: MeshInstance3D, at: Vector3) -> void:
	_body = body
	_body.scale = Vector3.ONE * SIZE
	_settle(at)
	rotation.y = randf() * TAU

func startle(delay: float) -> void:
	if mode != Mode.FLYING and _alarm < 0.0:
		_alarm = delay

func free_to_land() -> bool:
	return mode == Mode.FLYING and _clock > _wait

func land_on(at: Vector3) -> void:
	perch = at
	mode = Mode.LANDING

func _settle(at: Vector3) -> void:
	mode = Mode.PERCHED
	perch = at
	global_position = at
	rotation = Vector3(0.0, rotation.y, 0.0)
	_velocity = Vector3.ZERO
	_wait = randf_range(1.5, 5.0)
	_clock = 0.0
	_body.set_instance_shader_parameter(&"effort", 0.0)
	_body.set_instance_shader_parameter(&"folded", 1.0)

func _process(delta: float) -> void:
	_clock += delta
	if _alarm >= 0.0:
		_alarm -= delta
		if _alarm < 0.0:
			_take_off()
	match mode:
		Mode.PERCHED:
			if _clock > _wait:
				_clock = 0.0
				_wait = randf_range(1.5, 5.0)
				create_tween().tween_property(self, "rotation:y", rotation.y + randf_range(-1.3, 1.3), 0.2)
		Mode.FLYING:
			if global_position.distance_to(_goal) < 5.0:
				_goal = _round_the_harbour()
			_steer(_goal, SPEED, 2.0, delta)
		Mode.LANDING:
			var away := global_position.distance_to(perch)
			if away < 0.25:
				_settle(perch)
				return
			var flat := Vector2(global_position.x - perch.x, global_position.z - perch.z).length()
			_steer(perch + Vector3.UP * minf(flat * 0.3, 4.0), clampf(away * 1.8, 1.4, SPEED), 9.0 if away < 5.0 else 3.0, delta)

func _take_off() -> void:
	mode = Mode.FLYING
	_clock = 0.0
	_wait = randf_range(7.0, 14.0)
	_velocity = Vector3(randf_range(-1, 1), 0.7, randf_range(-1, 1)).normalized() * 6.0
	_goal = _round_the_harbour()
	_body.set_instance_shader_parameter(&"folded", 0.0)
	_body.set_instance_shader_parameter(&"effort", 1.0)
	if randf() < 0.5:
		Sound.play(&"frostbound_guillemot", global_position, -5.0, 0.08)
	Sound.play(&"bird_flutter", global_position, -9.0, 0.12)

## Over the ice, above the fight and clear of cliffs and masts.
func _round_the_harbour() -> Vector3:
	var angle := atan2(global_position.z, global_position.x) + randf_range(0.7, 1.5)
	var reach := randf_range(13.0, 24.0)
	return Vector3(cos(angle) * reach, randf_range(8.0, 12.5), sin(angle) * reach)

func _steer(to: Vector3, speed: float, grip: float, delta: float) -> void:
	var before := atan2(_velocity.x, _velocity.z)
	_velocity = _velocity.lerp((to - global_position).normalized() * speed, 1.0 - exp(-grip * delta))
	global_position += _velocity * delta
	_stride += delta * 46.0                                      # they never glide: short wings, very fast beats
	_body.set_instance_shader_parameter(&"stride", _stride)
	var flat := Vector3(_velocity.x, 0.0, _velocity.z)
	if flat.length() > 0.2:
		var bank := clampf(wrapf(atan2(_velocity.x, _velocity.z) - before, -PI, PI) / maxf(delta, 0.001) * 0.3, -0.9, 0.9)
		basis = Basis.looking_at(flat.normalized(), Vector3.UP) * Basis(Vector3.RIGHT, atan2(_velocity.y, flat.length()) * 0.6) * Basis(Vector3.BACK, bank)
