class_name InkLandscape
extends Control
## The one painted scroll behind every menu. Going to another screen travels along it (`go`),
## so the menus feel like one place. It leans with the mouse, mist drifts, birds pass and flecks
## of the fighter's pigment float by.

const SHADER: Shader = preload("res://shaders/ink_landscape.gdshader")
const TRAVEL_SECONDS: float = 1.1
const FLECKS: int = 22

var scroll: float = 0.0
var calm: float = 0.0
var painted: float = 1.0
var pigment: Color = InkKit.PIGMENTS[&"fire"]

var _sheet: ColorRect
var _brush: ShaderMaterial = ShaderMaterial.new()
var _sway: Vector2 = Vector2.ZERO
var _travel: Tween
var _tint: Tween
var _time: float = 0.0
## [place 0..1, depth 0.4..1, phase] per fleck.
var _flecks: Array = []

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_brush.shader = SHADER
	_sheet = ColorRect.new()
	_sheet.material = _brush
	_sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.show_behind_parent = true
	add_child(_sheet)
	for index in range(FLECKS):
		_flecks.append([Vector2(randf(), randf()), randf_range(0.4, 1.0), randf() * TAU])

## Travels to `place` px along the scroll; `paleness` 1 makes it quiet enough to read over.
func go(place: float, paleness: float, seconds: float = TRAVEL_SECONDS) -> void:
	if _travel != null:
		_travel.kill()
	_travel = create_tween().set_ignore_time_scale(true).set_parallel(true)
	_travel.tween_property(self, "scroll", place, seconds).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	_travel.tween_property(self, "calm", paleness, seconds * 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func paint_in(seconds: float) -> void:
	painted = 0.0
	create_tween().set_ignore_time_scale(true).tween_property(self, "painted", 1.0, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func set_pigment(color: Color, seconds: float = 0.6) -> void:
	if _tint != null:
		_tint.kill()
	_tint = create_tween().set_ignore_time_scale(true)
	_tint.tween_property(self, "pigment", color, seconds)

## Where the top of the front hill is now, for whoever stands on it.
func hill_top() -> Vector2:
	return Vector2(size.x * 0.5 + 265.0 - scroll, size.y * 0.80) + _sway

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	var middle := size * 0.5
	var lean := ((middle - get_local_mouse_position()) / middle.max(Vector2.ONE)).clamp(-Vector2.ONE, Vector2.ONE)
	_sway = _sway.lerp(lean * Vector2(16.0, 7.0), 1.0 - exp(-delta * 3.0))
	_brush.set_shader_parameter("size_px", size)
	_brush.set_shader_parameter("scroll", scroll + (size.x - 1280.0) * -0.5)
	_brush.set_shader_parameter("sway", _sway * Vector2(-1.0, 1.0))
	_brush.set_shader_parameter("calm", calm)
	_brush.set_shader_parameter("painted", painted)
	_brush.set_shader_parameter("pigment", pigment)
	_brush.set_shader_parameter("sun", Vector2(size.x * 0.5 + 172.0, size.y * 0.37))
	queue_redraw()

func _draw() -> void:
	var strength := (1.0 - 0.65 * calm) * clampf(painted * 3.0 - 2.0, 0.0, 1.0)
	for fleck in _flecks:
		var depth: float = fleck[1]
		var place: Vector2 = fleck[0]
		var x := fposmod(place.x * (size.x + 80.0) + _time * 26.0 * depth - scroll * depth * 0.6, size.x + 80.0) - 40.0
		var y := fposmod(place.y * size.y + _time * 9.0 * depth, size.y + 40.0) - 20.0 + sin(_time * 0.9 + float(fleck[2])) * 14.0
		var way := Vector2.from_angle(sin(_time * 0.7 + float(fleck[2])) * 0.9 + 0.4)
		var length := 7.0 * depth
		draw_line(Vector2(x, y) - way * length * 0.5, Vector2(x, y) + way * length * 0.5, Color(pigment, 0.55 * depth * strength), 3.0 * depth, true)
	# A few birds, now and then: two flicks of the brush each.
	var flight := fposmod(_time, 34.0) / 16.0
	if flight < 1.0:
		for bird in range(5):
			var at := Vector2(lerpf(-160.0, size.x + 160.0, flight) - absf(bird - 1.6) * 34.0, size.y * 0.20 + bird * 13.0 - 50.0 * sin(flight * PI) + 6.0 * sin(_time * 1.3 + bird))
			var beat := sin(_time * 7.5 + bird * 1.1)
			for side in [-1.0, 1.0]:
				var wing := PackedVector2Array([at, at + Vector2(side * 6.0, -4.0 - 2.0 * beat), at + Vector2(side * 13.0, -1.0 - 6.0 * beat)])
				draw_polyline(wing, Color(InkKit.INK, 0.75 * strength), 2.0, true)
