class_name SplashArt
extends Control
## The chosen fighter on paper: their splash art inside one turn of the brush (InkEnso) in their
## pigment. A new pick sweeps a new circle, the fighter rises out of ink and the colour runs in;
## `show_element(..., true)` punches them (the "show off"). Clicking the fighter emits `clicked`.
##
## Art: assets/ui/splash/<element id>.png (colour 0) and <element id>_alt<n>.png (colour n),
## transparent cutouts with a clear border of 24 px or more, rendered in-engine by tools/splash_capture.

signal clicked

const FIGHTER_SHADER: Shader = preload("res://shaders/ink_fighter.gdshader")
const ENSO_SIZE: float = 610.0
## Where the fighter stands: middle (from the screen's middle), feet and height as fractions of the height.
const MIDDLE: float = 34.0
const FEET: float = 0.845
const HEIGHT: float = 0.80
const WIDEST: float = 560.0
const ARRIVE_SECONDS: float = 0.75

var index: int = -1
var palette: int = 0
var pigment: Color = InkKit.INK

var _enso: InkEnso
var _hero: TextureRect
var _brush: ShaderMaterial = ShaderMaterial.new()
var _tween: Tween
var _shift: float = 0.0:
	set(value):
		_shift = value
		_place()

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	_enso = InkEnso.new()
	add_child(_enso)
	_hero = TextureRect.new()
	_hero.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hero.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_hero.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_brush.shader = FIGHTER_SHADER
	_hero.material = _brush
	add_child(_hero)
	resized.connect(_place)

## A fighter's splash in colour `colour` (colour 0's art when that colour has none; null if neither exists).
static func art(element_index: int, colour: int) -> Texture2D:
	var base := "res://assets/ui/splash/%s" % MatchSettings.ELEMENT_IDS[element_index]
	var path := "%s_alt%d.png" % [base, colour]
	if colour <= 0 or not ResourceLoader.exists(path):
		path = base + ".png"
	return load(path) as Texture2D if ResourceLoader.exists(path) else null

func show_element(element_index: int, celebrate: bool, colour: int = 0) -> void:
	var changed := element_index != index
	var recoloured := not changed and colour != palette
	index = element_index
	palette = colour
	pigment = InkKit.pigment(MatchSettings.ELEMENT_IDS[element_index])
	_hero.texture = art(element_index, colour)
	_place()
	if not is_inside_tree() or not (changed or celebrate or recoloured):
		return
	if _tween != null:
		_tween.kill()
	_tween = create_tween().set_ignore_time_scale(true).set_parallel(true)
	_hero.scale = Vector2.ONE
	_shift = 0.0
	if changed:
		_enso.paint(pigment)
		_shift = 46.0
		_tween.tween_property(self, "_shift", 0.0, ARRIVE_SECONDS).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
		_arrive_from(0.0, ARRIVE_SECONDS)
	elif recoloured:
		_arrive_from(0.42, 0.45)   # back to ink, and the new colours run in
	else:
		_arrive_from(1.0, 0.1)
	if celebrate:
		_hero.scale = Vector2.ONE * 1.07
		_tween.tween_property(_hero, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		InkSplash.throw(self, _enso.position + _enso.size * 0.5, pigment, 420.0, 26)

## Plays the arrival again without changing the pick (coming back to the screen).
func replay() -> void:
	if index >= 0:
		var element := index
		index = -1
		show_element(element, false, palette)

## The fighter's art (tests and screenshots).
func hero() -> TextureRect:
	return _hero

func _arrive_from(start: float, seconds: float) -> void:
	_brush.set_shader_parameter("arrived", start)
	_tween.tween_property(_brush, "shader_parameter/arrived", 1.0, seconds)

func _place() -> void:
	var middle := Vector2(size.x * 0.5 + MIDDLE, size.y * 0.44)
	_enso.size = Vector2.ONE * ENSO_SIZE * size.y / 720.0
	_enso.position = middle - _enso.size * 0.5
	var texture := _hero.texture
	if texture == null or size.y <= 0.0:
		return
	var height := size.y * HEIGHT
	var ratio := float(texture.get_width()) / texture.get_height()
	height = minf(height, WIDEST / ratio)
	_hero.size = Vector2(height * ratio, height)
	_hero.pivot_offset = Vector2(_hero.size.x * 0.5, _hero.size.y)
	_hero.position = Vector2(middle.x - _hero.size.x * 0.5 + _shift, size.y * FEET - height)
	# The outline's width is in texels: about 2 px on screen whatever the art's size.
	_brush.set_shader_parameter("width", 2.2 * texture.get_height() / height)

func _gui_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT and _hero.get_rect().has_point(button.position):
		clicked.emit()
		accept_event()
