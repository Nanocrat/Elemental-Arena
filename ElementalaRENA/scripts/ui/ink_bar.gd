class_name InkBar
extends Control
## A health bar painted as one brush stroke, with the health just lost as a pale stroke under it.

const SHADER: Shader = preload("res://shaders/ink_bar.gdshader")
## Room around the bar for splashes and the paper edge.
const BLEED: float = 8.0

## The stroke runs from right to left (the enemies' side).
var mirrored: bool = false:
	set(value):
		mirrored = value
		_ink.set_shader_parameter("mirrored", value)
## How strongly the pale stroke for the full length shows (0 hides it).
var track: float = 0.5:
	set(value):
		track = value
		_ink.set_shader_parameter("track", value)
## From 0 to 1 the stroke dries away.
var dried: float = 0.0:
	set(value):
		dried = value
		_ink.set_shader_parameter("dried", value)
## 1 keeps the stroke solid to its end, for words on top of it.
var wet: float = 0.0:
	set(value):
		wet = value
		_ink.set_shader_parameter("wet", value)
## Gives each bar its own ragged end.
var stroke_seed: int = 0:
	set(value):
		stroke_seed = value
		_ink.set_shader_parameter("stroke_seed", float(value))

var _ink: ShaderMaterial = ShaderMaterial.new()

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ink.shader = SHADER
	_ink.set_shader_parameter("bleed_px", BLEED)
	material = _ink
	resized.connect(_fit_brush)

## `fraction` and `trail` from 0 to 1; `flash` from 0 to 1 whitens the stroke on a hit. `ember`: how far a smouldering
## wound burns past the health (0 = none).
func show_values(fraction: float, trail: float, flash: float, pigment: Color, ember: float = 0.0) -> void:
	_ink.set_shader_parameter("ember", clampf(ember, 0.0, 1.0))
	_ink.set_shader_parameter("ember_pulse", 0.25 if MatchSettings.reduce_flashes else 1.0)
	_ink.set_shader_parameter("fill", clampf(fraction, 0.0, 1.0))
	_ink.set_shader_parameter("trail", clampf(trail, 0.0, 1.0))
	_ink.set_shader_parameter("flash", clampf(flash, 0.0, 1.0))
	_ink.set_shader_parameter("pigment", pigment)

func _fit_brush() -> void:
	_ink.set_shader_parameter("size_px", size)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size).grow(BLEED), Color.WHITE)
