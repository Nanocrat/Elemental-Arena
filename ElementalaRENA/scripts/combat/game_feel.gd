extends Node
## Autoload "GameFeel": hitstop, slow motion, camera shake requests and hit feedback.

signal shake_requested(strength: float, origin: Vector3)
signal fov_kick_requested(amount: float, duration: float)

## Turn off to make tests/time-sensitive tools deterministic.
var enabled: bool = true
var _hitstop_depth: int = 0
## Time scale the game returns to after a hitstop (lowered during slow motion).
var _base_time_scale: float = 1.0
var _slow_motion_token: int = 0

## Freezes the game almost completely for a few frames to sell impact.
func hitstop(duration: float, slow_scale: float = 0.05) -> void:
	if not enabled or duration <= 0.0:
		return
	if _hitstop_depth == 0 and _slow_motion_token == 0:
		_base_time_scale = Engine.time_scale
	_hitstop_depth += 1
	Engine.time_scale = _base_time_scale * slow_scale
	await get_tree().create_timer(duration, true, false, true).timeout
	_hitstop_depth -= 1
	if _hitstop_depth == 0:
		Engine.time_scale = _base_time_scale

## Dramatic slow motion for `real_seconds` of wall-clock time (e.g. on a knockout).
func slow_motion(scale: float, real_seconds: float) -> void:
	if not enabled:
		return
	_slow_motion_token += 1
	var token := _slow_motion_token
	_base_time_scale = scale
	if _hitstop_depth == 0:
		Engine.time_scale = scale
	await get_tree().create_timer(real_seconds, true, false, true).timeout
	if token != _slow_motion_token:
		return
	_slow_motion_token = 0
	_base_time_scale = 1.0
	if _hitstop_depth == 0:
		Engine.time_scale = 1.0

## Cancels slow motion/hitstop immediately (scene changes, pausing).
func reset_time() -> void:
	_slow_motion_token = 0
	_hitstop_depth = 0
	_base_time_scale = 1.0
	Engine.time_scale = 1.0

func shake(strength: float, origin: Vector3 = Vector3.INF) -> void:
	if enabled and strength > 0.0:
		shake_requested.emit(strength, origin)

func fov_kick(amount: float, duration: float) -> void:
	if enabled:
		fov_kick_requested.emit(amount, duration)

## Standard feedback for a landed hit. feel scales hitstop/shake (0 = numbers only).
func on_hit(position: Vector3, amount: float, color: Color, feel: float = 1.0) -> void:
	Vfx.damage_number(position + Vector3.UP * 1.9, amount, color.lightened(0.35))
	if feel <= 0.0:
		return
	Sound.play(&"hit_heavy" if amount * feel >= 24.0 else &"hit_light", position + Vector3.UP, clampf(-6.0 + amount * 0.2, -6.0, 3.0))
	Vfx.burst(position + Vector3.UP * 1.0, color, 10, 5.0, 0.07, 0.3, -4.0)
	hitstop(clampf(0.035 + amount * 0.0013, 0.035, 0.11) * feel)
	shake(clampf(0.12 + amount * 0.006, 0.12, 0.5) * feel, position)
