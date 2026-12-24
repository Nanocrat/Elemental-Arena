class_name ValleyPercher
extends Node3D
## A valley bird that lives on the ground: it stands, looks round, feeds and sings on a perch, bursts into
## the air when something comes close, circles, and settles again somewhere quiet. Cosmetic only, so each
## online peer has its own birds. `ValleyWildlife` picks the perches and raises the alarm.

enum Mode { PERCHED, FLYING, LANDING }

const FLYING_MODEL: PackedScene = preload("res://assets/environments/verdant_valley/valley_bird.glb")
const PERCHED_MODEL: PackedScene = preload("res://assets/environments/verdant_valley/valley_bird_perched.glb")
const CRUISE: float = 9.5
const BURST: float = 11.5
const SIZE: float = 0.62
const CIRCLE_HEIGHT: Vector2 = Vector2(7.5, 12.0)

var mode: Mode = Mode.PERCHED
var perch: Vector3
## Birds in the grass feed; birds on rocks and branches only look round.
var on_ground: bool = false

var _wings: Node3D
var _stand: Node3D
var _fly: AnimationPlayer
var _rest: AnimationPlayer
var _velocity := Vector3.ZERO
var _target := Vector3.ZERO
var _alarm: float = -1.0
var _threat := Vector3.ZERO
var _clock: float = 0.0
var _air_for: float = 0.0
var _bank: float = 0.0

func setup(at: Vector3, grass: bool) -> void:
	scale = Vector3.ONE * SIZE * randf_range(0.9, 1.1)
	_wings = Node3D.new()
	_stand = Node3D.new()
	add_child(_wings)
	add_child(_stand)
	_fly = ValleyBird.dress(_wings, FLYING_MODEL)
	_rest = ValleyBird.dress(_stand, PERCHED_MODEL)
	_settle(at, grass)

## Something frightening at `from`: up and away after `delay` seconds.
func startle(from: Vector3, delay: float) -> void:
	if mode == Mode.FLYING or _alarm >= 0.0:
		return
	_threat = from
	_alarm = delay

func free_to_land() -> bool:
	return mode == Mode.FLYING and _clock > _air_for

func land_on(at: Vector3, grass: bool) -> void:
	perch = at
	on_ground = grass
	mode = Mode.LANDING

func _settle(at: Vector3, grass: bool) -> void:
	mode = Mode.PERCHED
	perch = at
	on_ground = grass
	_clock = 0.0
	_air_for = randf_range(1.5, 6.0)
	global_position = at
	rotation = Vector3(0.0, rotation.y if _velocity != Vector3.ZERO else randf() * TAU, 0.0)
	_velocity = Vector3.ZERO
	_show(true)
	_rest.play("Perch", 0.1)
	_rest.seek(randf() * 4.0)
	_rest.speed_scale = randf_range(0.85, 1.15)

func _show(standing: bool) -> void:
	_stand.visible = standing
	_wings.visible = not standing
	_rest.active = standing
	_fly.active = not standing

func _take_off() -> void:
	mode = Mode.FLYING
	_clock = 0.0
	_air_for = randf_range(7.0, 13.0)
	var away := global_position - _threat
	away.y = 0.0
	away = away.normalized().rotated(Vector3.UP, randf_range(-0.6, 0.6)) if away.length_squared() > 0.01 else Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
	_velocity = away * 3.0 + Vector3.UP * 6.0
	_target = _over(global_position + away * 14.0)
	_show(false)
	_fly.play("Flap")
	_fly.speed_scale = 2.1
	Sound.play(&"bird_flutter", global_position, -4.0, 0.12)

## A point in the open air over the bowl, clear of the cliffs and the oak's trunk.
func _over(near: Vector3) -> Vector3:
	var flat := Vector2(near.x, near.z).limit_length(24.0)
	return Vector3(flat.x, randf_range(CIRCLE_HEIGHT.x, CIRCLE_HEIGHT.y), flat.y)

func _process(delta: float) -> void:
	_clock += delta
	if _alarm >= 0.0:
		_alarm -= delta
		if _alarm < 0.0:
			_take_off()
	match mode:
		Mode.PERCHED:
			if _clock > _air_for:
				_clock = 0.0
				_fidget()
		Mode.FLYING:
			if global_position.distance_to(_target) < 4.0:
				_target = _over(Vector3(-global_position.z, 0.0, global_position.x) + Vector3(randf_range(-9.0, 9.0), 0.0, randf_range(-9.0, 9.0)))
			_steer(_target, BURST if _clock < 1.2 else CRUISE, 2.6, delta)
			_fly.speed_scale = move_toward(_fly.speed_scale, 1.15, delta * 0.7)
			if _clock > 1.5:
				_beat("Glide" if _velocity.y < -0.4 else "Flap")
		Mode.LANDING:
			# In over the perch, then down onto it with wings beating hard.
			var left := global_position.distance_to(perch)
			var flat := Vector2(global_position.x - perch.x, global_position.z - perch.z).length()
			if left < 0.22:
				_settle(perch, on_ground)
				return
			_steer(perch + Vector3.UP * minf(flat * 0.35, 5.0), clampf(left * 1.7, 1.4, CRUISE), 9.0 if left < 5.0 else 3.2, delta)
			_beat("Flap" if left < 6.0 or _velocity.y > -0.4 else "Glide")
			_fly.speed_scale = lerpf(2.0, 1.1, clampf(left / 7.0, 0.0, 1.0))

func _beat(clip: String) -> void:
	if _fly.current_animation != clip:
		_fly.play(clip, 0.25)

func _steer(to: Vector3, speed: float, grip: float, delta: float) -> void:
	var wanted := (to - global_position).normalized() * speed
	var before := atan2(_velocity.x, _velocity.z)
	_velocity = _velocity.lerp(wanted, 1.0 - exp(-grip * delta))
	global_position += _velocity * delta
	var turn := wrapf(atan2(_velocity.x, _velocity.z) - before, -PI, PI) / maxf(delta, 0.001)
	_bank = lerpf(_bank, clampf(turn * 0.35, -0.9, 0.9), 1.0 - exp(-5.0 * delta))
	var flat := Vector3(_velocity.x, 0.0, _velocity.z)
	if flat.length() < 0.15:
		return
	# Nose up while slow: a landing bird flares.
	var pitch := atan2(_velocity.y, flat.length()) * 0.6 + clampf(1.0 - speed / 5.0, 0.0, 1.0) * 0.8
	var size := scale
	basis = Basis.looking_at(flat.normalized(), Vector3.UP) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, _bank)
	scale = size

func _fidget() -> void:
	_air_for = randf_range(2.0, 6.0)
	var roll := randf()
	if on_ground and roll < 0.6:
		_rest.play("Peck", 0.15)
		_air_for = randf_range(2.0, 4.2)
		return
	_rest.play("Perch", 0.2)
	if roll > 0.75:
		Sound.play(&"bird_song", global_position, -11.0, 0.1)
	else:
		var turn := create_tween()
		turn.tween_property(self, "rotation:y", rotation.y + randf_range(-1.2, 1.2), 0.18)
