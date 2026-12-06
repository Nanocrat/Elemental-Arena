extends Node
## Autoload "GameFeel": hitstop, camera shake requests and hit feedback.

signal shake_requested(strength: float, origin: Vector3)

## Turn off to make tests/time-sensitive tools deterministic.
var enabled: bool = true
var _hitstop_depth: int = 0
var _saved_time_scale: float = 1.0

## Freezes the game almost completely for a few frames to sell impact.
func hitstop(duration: float, slow_scale: float = 0.05) -> void:
	if not enabled or duration <= 0.0:
		return
	if _hitstop_depth == 0:
		_saved_time_scale = Engine.time_scale
	_hitstop_depth += 1
	Engine.time_scale = _saved_time_scale * slow_scale
	await get_tree().create_timer(duration, true, false, true).timeout
	_hitstop_depth -= 1
	if _hitstop_depth == 0:
		Engine.time_scale = _saved_time_scale

func shake(strength: float, origin: Vector3 = Vector3.INF) -> void:
	if enabled and strength > 0.0:
		shake_requested.emit(strength, origin)

## Standard feedback for a landed hit. feel scales hitstop/shake (0 = numbers only).
func on_hit(position: Vector3, amount: float, color: Color, feel: float = 1.0) -> void:
	Vfx.damage_number(position + Vector3.UP * 1.9, amount, color.lightened(0.35))
	if feel <= 0.0:
		return
	Vfx.burst(position + Vector3.UP * 1.0, color, 10, 5.0, 0.07, 0.3, -4.0)
	hitstop(clampf(0.035 + amount * 0.0013, 0.035, 0.11) * feel)
	shake(clampf(0.12 + amount * 0.006, 0.12, 0.5) * feel, position)
