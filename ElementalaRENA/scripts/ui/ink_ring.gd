class_name InkRing
extends Control
## The ultimate in the middle of the HUD's bar: an enso that paints itself round as the meter
## charges, around the element's character and the percentage; full, the disc takes the fighter's pigment and breathes.

const SHADER: Shader = preload("res://shaders/ink_ring.gdshader")
const DIAMETER: float = 112.0
const BLEED: float = 10.0

var _brush: ShaderMaterial = ShaderMaterial.new()
var _element_id: StringName = &""
var _carved: Color = InkKit.PAPER
var _percent: int = 0
var _ready_now: bool = false

func _init() -> void:
	custom_minimum_size = Vector2(DIAMETER, DIAMETER + InkSlot.LABEL_HEIGHT)
	size_flags_vertical = Control.SIZE_SHRINK_END
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_brush.shader = SHADER
	_brush.set_shader_parameter("size_px", DIAMETER)
	_brush.set_shader_parameter("bleed_px", BLEED)
	var disc := ColorRect.new()
	disc.material = _brush
	disc.position = Vector2(-BLEED, -BLEED)
	disc.size = Vector2.ONE * (DIAMETER + BLEED * 2.0)
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	disc.show_behind_parent = true
	add_child(disc)

func refresh(abilities: AbilityController, pigment: Color) -> void:
	var ultimate := abilities.get_ability(AbilityController.ULTIMATE_ID)
	visible = ultimate != null
	_ready_now = abilities.is_ultimate_ready()
	_percent = floori(abilities.get_ultimate_fraction() * 100.0)
	_brush.set_shader_parameter("charged", 1.0 if _ready_now else abilities.get_ultimate_fraction())
	_brush.set_shader_parameter("ready", _ready_now)
	_brush.set_shader_parameter("breath", 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.0035))
	_brush.set_shader_parameter("pigment", pigment)
	var element := abilities.get_element()
	_element_id = element.element_id if element != null else &""
	_carved = InkKit.carved_on(pigment) if _ready_now else InkKit.PAPER
	queue_redraw()

func _draw() -> void:
	var character: String = InkKit.CHARACTERS.get(_element_id, "")
	var size_px := 50 if _ready_now else 36
	draw_string(InkKit.character_font(), Vector2(0.0, DIAMETER * 0.5 + (18.0 if _ready_now else 6.0)), character, HORIZONTAL_ALIGNMENT_CENTER, DIAMETER, size_px, _carved)
	if not _ready_now:
		InkKit.text(self, Vector2(0.0, DIAMETER * 0.5 + 29.0), "%d%%" % _percent, 16, true, DIAMETER, HORIZONTAL_ALIGNMENT_CENTER)
	InkKit.text(self, Vector2(-30.0, DIAMETER + 18.0), "%s ready" % MatchHud.key_label("ultimate") if _ready_now else MatchHud.key_label("ultimate"),
		16, false, DIAMETER + 60.0, HORIZONTAL_ALIGNMENT_CENTER)
