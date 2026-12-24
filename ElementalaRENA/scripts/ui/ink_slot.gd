class_name InkSlot
extends Control
## One ability at the bottom of the HUD: an ink blot with the icon left in paper,
## the key underneath. Recovering, it turns to paper with the seconds in the middle. An ability with several uses shows
## a dot for each (and the seconds to the next one); one that a stroke of Flow would cast anyway says so in red.

const SHADER: Shader = preload("res://shaders/ink_slot.gdshader")
const BLEED: float = 8.0
const LABEL_HEIGHT: float = 22.0

var _key: String
var _diameter: float
var _blot: ColorRect
var _brush: ShaderMaterial = ShaderMaterial.new()
var _glyph: StringName = &"none"
var _icon: Texture2D
var _filled: float = 1.0
var _text: String = ""
var _caption: String = ""
## Uses left, for abilities that hold more than one; -1 for the rest.
var _uses: int = -1
var _most: int = 1
## Seconds until the next use comes back, while some are left.
var _next_use: float = 0.0
## Still recovering, but a press spends a stroke of Flow and casts it (Duelist.try_overdraw).
var _by_flow: bool = false
var _pop: float = 0.0

func _init(key: String, diameter: float) -> void:
	_key = key
	_diameter = diameter
	custom_minimum_size = Vector2(diameter, diameter + LABEL_HEIGHT)
	size_flags_vertical = Control.SIZE_SHRINK_END
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_brush.shader = SHADER
	_brush.set_shader_parameter("size_px", diameter)
	_brush.set_shader_parameter("bleed_px", BLEED)
	_brush.set_shader_parameter("stroke_seed", float(hash(key) % 50))
	_blot = ColorRect.new()
	_blot.material = _brush
	_blot.position = Vector2(-BLEED, -BLEED)
	_blot.size = Vector2.ONE * (diameter + BLEED * 2.0)
	_blot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blot.show_behind_parent = true
	add_child(_blot)

func refresh(abilities: AbilityController, ability_id: StringName, pigment: Color) -> void:
	var ability := abilities.get_ability(ability_id)
	visible = ability != null   # fighters carry different numbers of abilities
	if ability == null:
		return
	_set_icon(UiKit.icon_for(ability))
	_glyph = UiKit.glyph_for(ability)
	_uses = abilities.get_charges(ability_id) if ability.max_charges > 1 else -1
	_most = ability.max_charges
	_next_use = abilities.get_recharge_remaining(ability_id) if _uses > 0 and _uses < _most else 0.0
	var again := abilities.can_recast(ability_id)
	_by_flow = not again and abilities.would_overdraw(ability_id)
	# A long key (RMB) and "again" would run into the next slot's label.
	_caption = _key if not again else ("Again" if _key.length() > 1 else "%s again" % _key)
	if _by_flow:
		_caption = "%s: Flow" % _key
	var left := abilities.get_cooldown_remaining(ability_id)
	_show(0.0 if again or _uses > 0 else left, ability.cooldown_seconds / abilities.get_cooldown_rate(), pigment, again)

## What the slot shows now: `filled` (1 = ready), the `text` in the middle, and the `caption` below.
func state() -> Dictionary:
	return {"filled": _filled, "text": _text, "caption": _caption, "uses": _uses, "flow": _by_flow, "next_use": _next_use}

func _show(left: float, total: float, pigment: Color, again: bool) -> void:
	var was_ready := _filled >= 1.0
	_filled = 1.0 if left <= 0.0 else clampf(1.0 - left / maxf(total, 0.1), 0.0, 0.99)
	if _filled >= 1.0 and not was_ready:
		_pop = 1.0
	_pop = maxf(_pop - get_process_delta_time() * 3.0, 0.0)
	_text = "" if left <= 0.0 else (("%.1f" % left) if left < 1.0 else str(ceili(left)))
	_brush.set_shader_parameter("filled", _filled)
	_brush.set_shader_parameter("swell", _pop)
	_brush.set_shader_parameter("pigment", pigment)
	_brush.set_shader_parameter("again", 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.01) if again else 0.0)
	queue_redraw()

func _set_icon(icon: Texture2D) -> void:
	if icon == _icon:
		return
	_icon = icon
	_brush.set_shader_parameter("icon", icon)
	_brush.set_shader_parameter("has_icon", icon != null)

func _draw() -> void:
	var middle := Vector2.ONE * _diameter * 0.5
	if _text != "":
		var size := roundi(_diameter * 0.42)
		InkKit.text(self, Vector2(-20.0, middle.y + size * 0.36), _text, size, true, _diameter + 40.0, HORIZONTAL_ALIGNMENT_CENTER)
	elif _icon == null:
		UiKit.draw_glyph(self, _glyph, middle, _diameter * 0.26, InkKit.PAPER)
	if _uses >= 0:
		for index in range(_most):   # a dot for each use, filled while it is there
			var dot := Vector2(middle.x + (index - (_most - 1) * 0.5) * 15.0, -5.0)
			draw_circle(dot, 6.5, InkKit.PAPER, true, -1.0, true)
			draw_circle(dot, 4.8, InkKit.INK, true, -1.0, true)
			if index >= _uses:
				draw_circle(dot, 3.2, InkKit.PAPER, true, -1.0, true)
		if _next_use > 0.0:
			InkKit.text(self, Vector2(_diameter - 16.0, _diameter - 1.0), "+%d" % ceili(_next_use), 16, true)
	if _by_flow:
		InkKit.flick(self, Vector2(_diameter * 0.2, _diameter * 0.86), Vector2(_diameter * 0.8, _diameter * 0.8), 9.0, InkKit.PAPER)
		InkKit.flick(self, Vector2(_diameter * 0.22, _diameter * 0.86), Vector2(_diameter * 0.78, _diameter * 0.8), 5.5, InkKit.SEAL)
	InkKit.text(self, Vector2(-30.0, _diameter + 18.0), _caption, 16, false, _diameter + 60.0, HORIZONTAL_ALIGNMENT_CENTER, InkKit.SEAL if _by_flow else InkKit.INK)
