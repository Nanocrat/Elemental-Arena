extends Node
## Autoload "GameFeel": slow motion (knockouts only), camera shake requests and hit feedback.
## There is deliberately no hitstop: freezing the game on hits let attackers chain abilities
## before the victim could react (owner, D40). Hits read through shake, flashes and the victim's
## own flinch/squash instead, none of which change time.

signal shake_requested(strength: float, origin: Vector3)
signal fov_kick_requested(amount: float, duration: float)

## Turn off to make tests/time-sensitive tools deterministic.
var enabled: bool = true
var _slow_motion_token: int = 0
var _flash_rect: ColorRect
var _flash_tween: Tween

## Dramatic slow motion for `real_seconds` of wall-clock time (e.g. on a knockout).
func slow_motion(scale: float, real_seconds: float) -> void:
	if not enabled:
		return
	_slow_motion_token += 1
	var token := _slow_motion_token
	Engine.time_scale = scale
	await get_tree().create_timer(real_seconds, true, false, true).timeout
	if token != _slow_motion_token:
		return
	_slow_motion_token = 0
	Engine.time_scale = 1.0

## Cancels slow motion immediately (scene changes, pausing).
func reset_time() -> void:
	_slow_motion_token = 0
	Engine.time_scale = 1.0

func shake(strength: float, origin: Vector3 = Vector3.INF) -> void:
	if enabled and strength > 0.0:
		shake_requested.emit(strength, origin)

func fov_kick(amount: float, duration: float) -> void:
	if enabled:
		fov_kick_requested.emit(amount, duration)

## Full-screen flash (white unless `tint` is given) that fades over `seconds` of real time.
func screen_flash(alpha: float, seconds: float = 0.09, tint: Color = Color.WHITE) -> void:
	if not enabled or alpha <= 0.0:
		return
	if _flash_rect == null:
		var layer := CanvasLayer.new()
		layer.name = "ScreenFlash"
		layer.layer = 50
		add_child(layer)
		_flash_rect = ColorRect.new()
		_flash_rect.color = Color(1.0, 1.0, 1.0, 0.0)
		_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		layer.add_child(_flash_rect)
	if _flash_tween != null:
		_flash_tween.kill()
	_flash_rect.color = Color(tint, maxf(_flash_rect.color.a, clampf(alpha, 0.0, 0.6)))
	_flash_tween = create_tween()
	_flash_tween.set_ignore_time_scale(true)
	_flash_tween.tween_property(_flash_rect, "color:a", 0.0, seconds).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)

## An ultimate going off: a wash of the element's colour, a camera punch-in and a heavy shake.
## Time is never slowed, so the target can still dodge.
func ultimate_moment(position: Vector3, color: Color) -> void:
	if not enabled:
		return
	screen_flash(0.32, 0.45, color.lightened(0.2))
	fov_kick(-9.0, 0.55)
	shake(0.45, position)

## Standard feedback for a landed hit. feel scales the shake (0 = numbers only); the element's
## hit feel (ElementDefinition "Hit Feel") scales it further per element.
func on_hit(position: Vector3, amount: float, color: Color, feel: float = 1.0, shake_scale: float = 1.0) -> void:
	Vfx.damage_number(position + Vector3.UP * 1.9, amount, color.lightened(0.35))
	if feel <= 0.0:
		return
	Sound.play(&"hit_heavy" if amount * feel >= 24.0 else &"hit_light", position + Vector3.UP, clampf(-6.0 + amount * 0.2, -6.0, 3.0), 0.12)
	Vfx.burst(position + Vector3.UP * 1.0, color, 10, 5.0, 0.07, 0.3, -4.0)
	shake(clampf(0.12 + amount * 0.006, 0.12, 0.5) * feel * shake_scale, position)
