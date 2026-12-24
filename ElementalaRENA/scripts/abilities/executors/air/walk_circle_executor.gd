class_name WalkCircleExecutor
extends SignatureExecutor
## Walk the Circle (Air C, D89), after Baguazhang's circle walking: he runs half a circle round the enemy, out of reach of
## anything they throw, and puts a palm in their back. The side he is moving to decides which way round.
## Fails (no cooldown) with nobody within reach.

const RUN: float = 0.42
const PALM: float = 0.16
const BEHIND: float = 1.55

var _target: Node3D
var _angle: float = 0.0
var _sweep: float = 0.0
var _start: float = 0.0
var _struck: bool = false

func activate(aim: AimContext) -> bool:
	if not ready_up(aim):
		return false
	_target = SteelMoves.pick_enemy(body, aim, move.reach, 0.3)
	if _target == null:
		return false
	var out := flat(body.global_position - _target.global_position)
	_start = maxf(out.length(), 1.0)
	_angle = atan2(out.z, out.x)
	var side := out.cross(Vector3.UP).dot(body.get_move_direction())
	# End up where they aren't looking: at their back.
	var back := flat(_target.global_basis.z)
	var goal := atan2(back.z, back.x)
	_sweep = wrapf(goal - _angle, -PI, PI)
	if absf(_sweep) < 1.6:
		_sweep = PI * 0.75 * (signf(_sweep) if not is_zero_approx(_sweep) else 1.0)
	if absf(side) > 0.5 and signf(side) != signf(_sweep):
		_sweep -= TAU * signf(_sweep)
		_sweep = clampf(_sweep, -PI * 1.25, PI * 1.25)
	var duel := Duelist.of(body)
	if duel != null:
		duel.evade(RUN + 0.05)
	DuelFx.trail(body, PackedStringArray(["hand_l", "hand_r", "foot_l", "foot_r"]), RUN + PALM, move.tint, 0.26)
	VfxSpawner.play_at("air/ring", body.global_position, 1.4)
	return true

func seconds_to_impact() -> float:
	return RUN + PALM - age if not _struck else INF

func threat_range() -> float:
	return 3.0

func _physics_process(delta: float) -> void:
	if move == null:
		return
	age += delta
	if not is_instance_valid(_target) or (age > 0.05 and body.is_staggered()):
		_end()
		return
	var centre := _target.global_position
	var to := flat(centre - body.global_position)
	if age < RUN:
		var t := (age + delta) / RUN
		t = t * t * (3.0 - 2.0 * t)
		var angle := _angle + _sweep * t
		var wide := lerpf(_start, BEHIND, t) + sin(t * PI) * 0.7
		var next := Vector3(centre.x + cos(angle) * wide, centre.y, centre.z + sin(angle) * wide)
		if not body.net_puppet:
			var step := next - body.global_position
			step.y = clampf(step.y, -0.12, 0.12)
			body.request_zip(step, minf(step.length() / delta, 34.0), 0.08, 2.0)
			body.face_direction(to, 0.2)
	elif not _struck:
		if body.is_zipping():
			body.stop_zip()
		body.face_direction(to, 0.4)
		if age >= RUN + PALM:
			_palm(to)
	elif age > RUN + PALM + 0.15:
		_end()

func _palm(to: Vector3) -> void:
	_struck = true
	var way := to.normalized() if to.length() > 0.05 else flat(-body.global_basis.z).normalized()
	var at := body.global_position + Vector3.UP * 1.2 + way * 0.9
	VfxSpawner.play_at("air/gale", at, 1.5, way)
	Sound.play(&"wind_gust", at, 3.0, 0.1)
	if to.length() <= move.radius and absf(_target.global_position.y - body.global_position.y) < 2.0:
		strike(_target, move.damage, way, 1.5)

func _end() -> void:
	move = null
	if is_instance_valid(body) and body.is_zipping():
		body.stop_zip()
	finish()

func cancel() -> void:
	if move != null:
		_end()
	else:
		super.cancel()
