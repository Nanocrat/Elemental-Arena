class_name TimingRing
extends MeshInstance3D
## A brushed ring closing on a mark: press as the two touch (Paper Sun). Only the player it is for sees it, over everything.

const SHADER: Shader = preload("res://shaders/vfx/timing_ring.gdshader")
## The closing ring starts this many times as wide as the mark.
const SPREAD: float = 2.6

var _left: float = 1.0
var _total: float = 1.0
var _window: float = 0.15
var _ink: ShaderMaterial

## A ring round `on` that touches the mark (`radius` metres) after `seconds`, bright within `window` of that.
static func make(on: Node3D, seconds: float, window: float, radius: float) -> TimingRing:
	var ring := TimingRing.new()
	ring._left = seconds
	ring._total = seconds
	ring._window = window
	var card := QuadMesh.new()
	card.size = Vector2.ONE * radius * SPREAD * 2.3
	ring.mesh = card
	ring._ink = ShaderMaterial.new()
	ring._ink.shader = SHADER
	ring._ink.render_priority = 20
	ring._ink.set_shader_parameter("mark", 1.0 / (SPREAD * 1.15))
	ring.material_override = ring._ink
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	on.add_child(ring)
	ring._process(0.0)
	return ring

func _process(delta: float) -> void:
	_left -= delta
	var mark := 1.0 / (SPREAD * 1.15)
	_ink.set_shader_parameter("ring", mark * (1.0 + (SPREAD - 1.0) * maxf(_left / _total, -0.2)))
	_ink.set_shader_parameter("now", 1.0 if absf(_left) <= _window else 0.0)
