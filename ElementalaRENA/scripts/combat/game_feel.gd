extends Node
## Autoload "GameFeel": slow motion (knockouts only), camera shake requests and hit feedback.
## There is deliberately no hitstop: freezing the game on hits let attackers chain abilities
## before the victim could react (owner, D40). Hits read through shake, flashes and the victim's
## own flinch/squash instead, none of which change time.

signal shake_requested(strength: float, origin: Vector3)
## `fighter` just landed a blow (on the machine that decided it).
signal hit_dealt(fighter: Node3D, at: Vector3, amount: float)
## The player's own blow landed: the view is shoved along `way` and punches in by `zoom` degrees (HitFeel).
signal punch(way: Vector3, shove: float, zoom: float)
signal fov_kick_requested(amount: float, duration: float)

## Turn off to make tests/time-sensitive tools deterministic.
var enabled: bool = true
var _slow_motion_token: int = 0
var _flash_rect: ColorRect
var _flash_tween: Tween

func _ready() -> void:
	# Drawing between physics ticks is switched on per object (Vfx.glide): fighters, projectiles, thrown props.
	# Everything else is moved by tweens and per-frame code, which it would only make lag.
	get_tree().root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

## Only a player holding a controller feels it: true while the last input came from one.
var _on_pad: bool = false

func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.4):
		_on_pad = true
	elif event is InputEventKey or event is InputEventMouseButton:
		_on_pad = false

## Controller vibration (0..1 light and heavy motor). Settings can turn it off.
func rumble(light: float, heavy: float, seconds: float) -> void:
	if enabled and _on_pad and MatchSettings.vibration:
		for pad in Input.get_connected_joypads():
			Input.start_joy_vibration(pad, clampf(light, 0.0, 1.0), clampf(heavy, 0.0, 1.0), seconds)

func report_hit_dealt(source: Node, at: Vector3, amount: float) -> void:
	var fighter := DamageService.find_movement(source) if source != null and is_instance_valid(source) else null
	if enabled and fighter != null:
		hit_dealt.emit(fighter, at, amount)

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

## With "Reduce flashes" on: how much of a screen flash is left, and how far an ultimate's edges
## close in and how slowly (seconds).
const REDUCED_FLASH: float = 0.25
const REDUCED_EDGES: float = 0.4
const REDUCED_EDGES_IN: float = 0.7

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
	var peak := clampf(alpha, 0.0, 0.6) * (REDUCED_FLASH if MatchSettings.reduce_flashes else 1.0)
	_flash_rect.color = Color(tint, maxf(_flash_rect.color.a, peak))
	_flash_tween = create_tween()
	_flash_tween.set_ignore_time_scale(true)
	_flash_tween.tween_property(_flash_rect, "color:a", 0.0, seconds).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)

## An ultimate going off: a wash of the element's colour, a camera punch-in and a heavy shake.
## Time is never slowed, so the target can still dodge.
func ultimate_moment(position: Vector3, color: Color) -> void:
	if not enabled:
		return
	screen_flash(0.2, 0.35, color.lightened(0.2))
	fov_kick(-9.0, 0.55)
	shake(0.45, position)

## How each element colours the edges of the screen while its ultimate runs: tint, and how much
## it glows (0 = dark ink, 1 = light).
const SCREEN_TINTS: Dictionary = {
	&"fire": [Color(1.0, 0.30, 0.04), 0.75], &"water": [Color(0.10, 0.45, 0.95), 0.4], &"earth": [Color(0.42, 0.27, 0.12), 0.15],
	&"air": [Color(0.75, 0.95, 0.88), 0.7], &"lightning": [Color(0.45, 0.42, 1.0), 0.8], &"shadow": [Color(0.03, 0.0, 0.07), 0.0],
	&"steel": [Color(0.55, 0.72, 0.95), 0.6]}
var _edge_rect: ColorRect
var _edge_tween: Tween

## An ultimate running: torn, moving edges in the element's colour close in on the screen for
## `seconds`, under the HUD. The middle stays clear, so nothing hides the fight.
func ultimate_screen(element_id: StringName, seconds: float) -> void:
	if not enabled or not SCREEN_TINTS.has(element_id):
		return
	if _edge_rect == null:
		var layer := CanvasLayer.new()
		layer.name = "UltimateScreen"
		layer.layer = -1
		add_child(layer)
		_edge_rect = ColorRect.new()
		_edge_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_edge_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		var material := ShaderMaterial.new()
		material.shader = load("res://shaders/vfx/ultimate_screen.gdshader")
		material.set_shader_parameter(&"tiles", load("res://assets/vfx/paint/tiles.png"))
		_edge_rect.material = material
		layer.add_child(_edge_rect)
	var edge := _edge_rect.material as ShaderMaterial
	edge.set_shader_parameter(&"tint", SCREEN_TINTS[element_id][0])
	edge.set_shader_parameter(&"glow", SCREEN_TINTS[element_id][1])
	if _edge_tween != null:
		_edge_tween.kill()
	edge.set_shader_parameter(&"amount", 0.0)
	_edge_rect.visible = true
	var reach := REDUCED_EDGES if MatchSettings.reduce_flashes else 1.0
	_edge_tween = create_tween()
	_edge_tween.tween_property(edge, "shader_parameter/amount", reach, REDUCED_EDGES_IN if MatchSettings.reduce_flashes else 0.18).set_ease(Tween.EASE_OUT)
	_edge_tween.tween_property(edge, "shader_parameter/amount", 0.4 * reach, 0.6)
	_edge_tween.tween_interval(maxf(seconds - 0.8, 0.0))
	_edge_tween.tween_property(edge, "shader_parameter/amount", 0.0, 0.5)
	_edge_tween.tween_callback(func() -> void: _edge_rect.visible = false)

var _ink_rect: ColorRect
var _ink_tween: Tween
const REDUCED_INK: float = 0.45

## The world turns into an ink painting for `seconds` (Duelist, D88); the elements keep their colours.
## `edges` 1 leaves the middle of the screen as it is. Drawn under the HUD; time is never touched.
func ink_world(amount: float, seconds: float, edges: float) -> void:
	if not enabled:
		return
	if _ink_rect == null:
		var layer := CanvasLayer.new()
		layer.name = "InkWorld"
		layer.layer = -2
		add_child(layer)
		_ink_rect = ColorRect.new()
		_ink_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ink_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		var material := ShaderMaterial.new()
		material.shader = load("res://shaders/vfx/ink_world.gdshader")
		material.set_shader_parameter(&"tiles", load("res://assets/vfx/paint/tiles.png"))
		_ink_rect.material = material
		layer.add_child(_ink_rect)
	var painting := _ink_rect.material as ShaderMaterial
	painting.set_shader_parameter(&"edges", edges)
	if _ink_tween != null:
		_ink_tween.kill()
	_ink_rect.visible = true
	var calm := MatchSettings.reduce_flashes
	_ink_tween = create_tween()
	var paint := func(value: float) -> void: painting.set_shader_parameter(&"amount", value)
	var full := amount * (REDUCED_INK if calm else 1.0)
	_ink_tween.tween_method(paint, 0.0, full, 0.35 if calm else 0.1)
	_ink_tween.tween_interval(maxf(seconds, 0.0))
	_ink_tween.tween_method(paint, full, 0.0, 0.45).set_ease(Tween.EASE_IN)
	_ink_tween.tween_callback(func() -> void: _ink_rect.visible = false)

func _exit_tree() -> void:
	VfxSpawner.release()

## Standard feedback for a landed hit. feel scales the shake (0 = numbers only); the element's
## hit feel (ElementDefinition "Hit Feel") scales it further per element.
func on_hit(position: Vector3, amount: float, color: Color, feel: float = 1.0, shake_scale: float = 1.0) -> void:
	Vfx.damage_number(position + Vector3.UP * 1.9, amount, color.lightened(0.35))
	if feel <= 0.0:
		return
	Sound.play(&"hit_heavy" if amount * feel >= 24.0 else &"hit_light", position + Vector3.UP, clampf(-9.0 + amount * 0.2, -9.0, 1.0), 0.12)
	# A low thump under solid hits, for weight.
	if amount * feel >= 12.0:
		Sound.play(&"land", position + Vector3.UP * 0.5, clampf(-12.0 + amount * 0.25, -10.0, -2.0), 0.1)
	shake(clampf(0.12 + amount * 0.006, 0.12, 0.5) * feel * shake_scale, position)
