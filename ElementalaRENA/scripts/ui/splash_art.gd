class_name SplashArt
extends Control
## Element select's 2D splash (owner's Layout A, 2026-12-13): fills the screen behind the select
## UI with a painted backdrop in the fighter's accent (radial glow, slowly turning speed lines,
## two jagged brush sweeps, the element name in huge outlined letters) and the fighter's splash
## art standing left of the detail panel, inked with a dark outline and an offset accent
## shadow. A name plate (name + motto) sits above the element cards. Picking a fighter slides
## their art in; `show_element(..., true)` punches it (the "show off"). Clicking the fighter
## emits `clicked`.
##
## Art: assets/ui/splash/<element id>.png (colour 0) and <element id>_alt<n>.png (colour n),
## transparent cutouts with a ≥24 px clear border, rendered in-engine by tools/splash_capture.

signal clicked

const INK_SHADER: Shader = preload("res://shaders/splash_ink.gdshader")
const BASE: Color = Color(0.047, 0.04, 0.063)
const INK: Color = Color(0.07, 0.05, 0.09)
## Fighter placement as fractions of the screen: centre x, feet below the bottom edge, height.
const HERO_CENTER_X: float = 0.3
const HERO_FOOT: float = 1.04
const HERO_HEIGHT: float = 1.0
## Offset of the accent shadow behind the fighter (fraction of screen width).
const SHADOW_OFFSET: Vector2 = Vector2(0.012, 0.01)
## Jagged brush outline in unit space (x along the stroke, y across it).
const SWEEP: PackedVector2Array = [Vector2(0, 0.3), Vector2(0.08, 0.12), Vector2(0.3, 0.18), Vector2(0.52, 0), Vector2(0.78, 0.1), Vector2(1, 0.04), Vector2(0.96, 0.7), Vector2(0.7, 0.92), Vector2(0.44, 0.8), Vector2(0.2, 1), Vector2(0.04, 0.84)]

var index: int = -1
var palette: int = 0
var accent: Color = UiKit.CRIMSON

var _hero: TextureRect
var _shadow: TextureRect
var _name: Label
var _motto: Label
var _motto_style: StyleBoxFlat
var _spin: float = 0.0
var _flash: float = 0.0
var _tween: Tween

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	clip_contents = true
	_shadow = _art_rect(true)
	_hero = _art_rect(false)
	var plate := VBoxContainer.new()
	plate.add_theme_constant_override("separation", 6)
	plate.anchor_top = 1.0
	plate.anchor_bottom = 1.0
	plate.offset_left = 44
	plate.offset_top = -268
	plate.offset_bottom = -160
	plate.grow_vertical = Control.GROW_DIRECTION_BEGIN
	plate.alignment = BoxContainer.ALIGNMENT_END
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(plate)
	_name = UiKit.label("", 64, UiKit.TEXT, 0)
	_name.add_theme_font_override("font", UiKit.title_font())
	_name.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_name.add_theme_constant_override("shadow_offset_x", 4)
	_name.add_theme_constant_override("shadow_offset_y", 4)
	plate.add_child(_name)
	var motto_box := PanelContainer.new()
	motto_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	motto_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_motto_style = StyleBoxFlat.new()
	_motto_style.bg_color = Color(0, 0, 0, 0.62)
	_motto_style.border_width_left = 4
	_motto_style.content_margin_left = 12
	_motto_style.content_margin_right = 12
	_motto_style.content_margin_top = 3
	_motto_style.content_margin_bottom = 3
	motto_box.add_theme_stylebox_override("panel", _motto_style)
	plate.add_child(motto_box)
	_motto = UiKit.label("", 18, UiKit.TEXT, 0)
	_motto.add_theme_font_override("font", UiKit.display_font())
	motto_box.add_child(_motto)
	resized.connect(_place_art)

func _art_rect(silhouette: bool) -> TextureRect:
	var rect := TextureRect.new()
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = INK_SHADER
	material.set_shader_parameter("ink", INK)
	material.set_shader_parameter("silhouette", silhouette)
	rect.material = material
	add_child(rect)
	return rect

## A fighter's splash in colour `colour` (colour 0's art when that colour has none; null if neither exists).
static func art(element_index: int, colour: int) -> Texture2D:
	var base := "res://assets/ui/splash/%s" % MatchSettings.ELEMENT_IDS[element_index]
	var path := "%s_alt%d.png" % [base, colour]
	if colour <= 0 or not ResourceLoader.exists(path):
		path = base + ".png"
	return load(path) as Texture2D if ResourceLoader.exists(path) else null

## Shows fighter `element_index` in colour `colour`; a new pick slides in (a new colour just swaps
## the art), `celebrate` punches the art.
func show_element(element_index: int, celebrate: bool, colour: int = 0) -> void:
	var element := load("res://resources/elements/%s.tres" % MatchSettings.ELEMENT_IDS[element_index]) as ElementDefinition
	var changed := element_index != index
	index = element_index
	palette = colour
	accent = UiKit.menu_accent(element_index)
	_hero.texture = art(element_index, colour)
	_shadow.texture = _hero.texture
	(_shadow.material as ShaderMaterial).set_shader_parameter("fill", Color(accent.darkened(0.35), 0.85))
	_name.text = element.display_name.to_upper()
	_motto.text = element.motto
	_motto_style.border_color = accent
	_place_art()
	if _tween != null:
		_tween.kill()
		_tween = null
	if (changed or celebrate) and is_inside_tree():
		_tween = create_tween().set_parallel(true)
	if changed and is_inside_tree():
		_hero.modulate.a = 0.0
		_shadow.modulate.a = 0.0
		var slide := Vector2(size.x * 0.12, 0.0)
		for rect in [_hero, _shadow]:
			var home: Vector2 = rect.position
			rect.position = home + slide
			rect.scale = Vector2.ONE * 1.06
			_tween.tween_property(rect, "position", home, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			_tween.tween_property(rect, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			_tween.tween_property(rect, "modulate:a", 1.0, 0.18)
	if celebrate and _tween != null:
		_flash = 1.0
		for rect in [_hero, _shadow]:
			rect.scale = Vector2.ONE * 1.08
			_tween.tween_property(rect, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	queue_redraw()

## The fighter's art (tests and screenshots).
func hero() -> TextureRect:
	return _hero

func _place_art() -> void:
	var texture := _hero.texture
	if texture == null or size.y <= 0.0:
		return
	var height := size.y * HERO_HEIGHT
	var art_size := Vector2(height * texture.get_width() / texture.get_height(), height)
	var art_position := Vector2(size.x * HERO_CENTER_X - art_size.x * 0.5, size.y * HERO_FOOT - height)
	for rect in [_hero, _shadow]:
		rect.size = art_size
		rect.pivot_offset = Vector2(art_size.x * 0.5, art_size.y)
		rect.position = art_position
	_shadow.position += SHADOW_OFFSET * size.x
	# The ink width is in texels; keep it about 3 screen pixels whatever the art's resolution.
	var ink := 3.0 * texture.get_height() / height
	for rect in [_hero, _shadow]:
		(rect.material as ShaderMaterial).set_shader_parameter("width", ink)

func _gui_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT and _hero.get_rect().has_point(button.position):
		clicked.emit()
		accept_event()

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_spin += delta * 0.05
	_flash = move_toward(_flash, 0.0, delta * 2.5)
	queue_redraw()

func _draw() -> void:
	var w := size.x
	var h := size.y
	draw_rect(Rect2(Vector2.ZERO, size), BASE)
	var focus := Vector2(w * HERO_CENTER_X, h * 0.42)
	# Radial glow in the accent, centred on the fighter.
	var glow := BASE.lerp(accent, 0.42 + 0.25 * _flash)
	var ring := PackedVector2Array()
	var colors := PackedColorArray()
	ring.append(focus)
	colors.append(glow)
	for step in range(49):
		var angle := TAU * step / 48.0
		ring.append(focus + Vector2(cos(angle) * w * 0.95, sin(angle) * h * 1.15))
		colors.append(BASE)
	for step in range(48):
		draw_polygon([ring[0], ring[step + 1], ring[step + 2]], [colors[0], colors[step + 1], colors[step + 2]])
	# Speed lines: thin wedges radiating from behind the fighter.
	var reach := w * 1.6
	for line in range(52):
		var angle := _spin + TAU * line / 52.0
		var spread := 0.011 + 0.006 * sin(line * 2.3)
		draw_colored_polygon([focus, focus + Vector2.from_angle(angle - spread) * reach, focus + Vector2.from_angle(angle + spread) * reach], Color(1, 1, 1, 0.045))
	# Two brush sweeps across the fighter's half of the screen.
	_draw_sweep(Rect2(-w * 0.08, h * 0.2, w * 0.82, h * 0.6), -0.21, 0.8)
	_draw_sweep(Rect2(-w * 0.05, h * 0.42, w * 0.8, h * 0.4), 0.14, 0.32)
	# The element name in huge outlined letters behind the fighter.
	var title := UiKit.title_font()
	var word := _name.text
	var word_size := int(w * 0.17)
	var outline := Color(accent.lightened(0.35), 0.4)
	draw_string_outline(title, Vector2(w * 0.02, h * 0.66), word, HORIZONTAL_ALIGNMENT_LEFT, -1, word_size, maxi(2, int(w * 0.0016)), outline)

func _draw_sweep(box: Rect2, angle: float, strength: float) -> void:
	var centre := box.get_center()
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var bright := accent.lerp(Color.WHITE, 0.35)
	for unit in SWEEP:
		var local := Vector2((unit.x - 0.5) * box.size.x, (unit.y - 0.5) * box.size.y)
		points.append(centre + local.rotated(angle))
		# Fades in from the left, brightest past the middle, fades out at the tip.
		var along := unit.x
		var tint := accent.lerp(bright, clampf((along - 0.2) / 0.35, 0.0, 1.0))
		var alpha := strength * clampf(along / 0.22, 0.0, 1.0) * clampf((1.0 - along) / 0.45, 0.0, 1.0)
		colors.append(Color(tint, alpha * (0.75 + 0.25 * _flash)))
	draw_polygon(points, colors)
