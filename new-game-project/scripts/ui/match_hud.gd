class_name MatchHud
extends CanvasLayer
## In-match HUD: both fighters' health at the top, the round score between them, the
## player's abilities along the bottom with the ultimate dial, element resource bars,
## centre messages ("ROUND 1", "K.O.") and the ultimate banner.

const ABILITY_IDS: Array[StringName] = [&"rmb", &"q", &"e", &"r", &"f", &"c"]
const ABILITY_KEYS: Array[String] = ["RMB", "Q", "E", "R", "F", "C"]

var message: Label
var sub_message: Label
var fade: ColorRect

var _player: Node3D
var _opponent: Node3D
var _player_abilities: AbilityController
var _opponent_abilities: AbilityController
var _root: Control
var _player_card: FighterCard
var _opponent_card: FighterCard
var _round_label: Label
var _score_row: HBoxContainer
var _slots: Array[AbilitySlot] = []
var _ultimate: UltimateDial
var _resource_row: HBoxContainer
var _resource_bar: ProgressBar
var _resource_fill: StyleBoxFlat
var _resource_label: Label
var _passive_label: Label
var _help: Label
var _banner: Control
var _banner_title: Label
var _banner_caster: Label
var _banner_stripe: ColorRect
var _age: float = 0.0

func setup(player: Node3D, opponent: Node3D, show_crosshair: bool, online: bool) -> void:
	_player = player
	_opponent = opponent
	_player_abilities = player.get_node_or_null("AbilityController") as AbilityController
	_opponent_abilities = opponent.get_node_or_null("AbilityController") as AbilityController
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UiKit.theme()
	add_child(_root)
	_build_top(online)
	_build_bottom()
	_build_messages()
	_build_banner()
	if show_crosshair:
		_root.add_child(Crosshair.new())
	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 1)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(fade)
	for abilities in [_player_abilities, _opponent_abilities]:
		if abilities != null:
			abilities.ultimate_cast.connect(_on_ultimate_cast.bind(abilities == _player_abilities))

## Round number and both scores (filled pips = rounds won).
func set_score(round_number: int, rounds_to_win: int, player_score: int, rival_score: int) -> void:
	_round_label.text = "ROUND %d" % mini(round_number, rounds_to_win * 2 - 1)
	for child in _score_row.get_children():
		child.queue_free()
	_score_row.add_child(_pips(player_score, rounds_to_win, Color(0.4, 0.95, 0.55), true))
	var versus := UiKit.label("VS", 16, UiKit.TEXT_DIM, 4)
	versus.add_theme_font_override("font", UiKit.display_font())
	_score_row.add_child(versus)
	_score_row.add_child(_pips(rival_score, rounds_to_win, Color(1.0, 0.4, 0.35), false))

func _process(delta: float) -> void:
	_age += delta
	if _player_abilities == null:
		return
	_player_card.refresh()
	_opponent_card.refresh()
	var element := _player_abilities.get_element()
	var color := UiKit.element_color(element.element_id if element != null else &"")
	for index in range(_slots.size()):
		_slots[index].refresh(_player_abilities, ABILITY_IDS[index], color)
	_ultimate.refresh(_player_abilities, element)
	_refresh_resource(element, color)
	# The controls reminder fades out once the player has had time to read it.
	_help.modulate.a = clampf(1.0 - (_age - 10.0) / 2.0, 0.0, 1.0) * 0.7

# --- Layout -----------------------------------------------------------------------------

func _build_top(online: bool) -> void:
	_player_card = FighterCard.new(_player, "YOU", false)
	_player_card.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_player_card.position = Vector2(24, 18)
	_root.add_child(_player_card)
	_opponent_card = FighterCard.new(_opponent, "OPPONENT" if online else "RIVAL", true)
	_opponent_card.anchor_left = 1.0
	_opponent_card.anchor_right = 1.0
	_opponent_card.offset_left = -24 - FighterCard.WIDTH
	_opponent_card.offset_right = -24
	_opponent_card.offset_top = 18
	_root.add_child(_opponent_card)
	var center := VBoxContainer.new()
	center.set_anchors_preset(Control.PRESET_CENTER_TOP)
	center.grow_horizontal = Control.GROW_DIRECTION_BOTH
	center.offset_top = 16
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_theme_constant_override("separation", 4)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)
	_round_label = UiKit.label("", 24, UiKit.TEXT, 6)
	_round_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center.add_child(_round_label)
	_score_row = HBoxContainer.new()
	_score_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_score_row.add_theme_constant_override("separation", 14)
	_score_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_score_row)

func _build_bottom() -> void:
	var dock := VBoxContainer.new()
	dock.anchor_left = 0.5
	dock.anchor_right = 0.5
	dock.anchor_top = 1.0
	dock.anchor_bottom = 1.0
	dock.grow_horizontal = Control.GROW_DIRECTION_BOTH
	dock.grow_vertical = Control.GROW_DIRECTION_BEGIN
	dock.offset_bottom = -22
	dock.alignment = BoxContainer.ALIGNMENT_END
	dock.add_theme_constant_override("separation", 8)
	dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dock)
	# Element resource (heat / float / ice) sits just above the bar.
	_resource_row = HBoxContainer.new()
	_resource_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_resource_row.add_theme_constant_override("separation", 10)
	_resource_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock.add_child(_resource_row)
	_resource_label = UiKit.label("", 15, UiKit.TEXT, 4)
	_resource_label.add_theme_font_override("font", UiKit.display_font())
	_resource_label.custom_minimum_size.x = 120
	_resource_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_resource_row.add_child(_resource_label)
	_resource_bar = ProgressBar.new()
	_resource_bar.custom_minimum_size = Vector2(300, 10)
	_resource_bar.show_percentage = false
	_resource_bar.max_value = 1.0
	_resource_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_resource_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_resource_bar.add_theme_stylebox_override("background", _bar_style(Color(0, 0, 0, 0.55)))
	_resource_fill = _bar_style(Color.WHITE)
	_resource_bar.add_theme_stylebox_override("fill", _resource_fill)
	_resource_row.add_child(_resource_bar)
	_passive_label = UiKit.label("", 14, UiKit.TEXT_DIM, 4)
	_passive_label.custom_minimum_size.x = 120
	_resource_row.add_child(_passive_label)

	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 10)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock.add_child(bar)
	for index in range(ABILITY_IDS.size()):
		var slot := AbilitySlot.new(ABILITY_KEYS[index])
		bar.add_child(slot)
		_slots.append(slot)
		if index == 2:
			# The ultimate dial sits in the middle of the bar, bigger than the rest.
			_ultimate = UltimateDial.new()
			bar.add_child(_ultimate)

	_help = UiKit.label("LMB combo · RMB special · Q E R F C abilities · X ultimate · Space jump · Shift sprint · Ctrl dodge · Esc pause", 13, UiKit.TEXT_DIM, 4)
	_help.anchor_top = 1.0
	_help.anchor_bottom = 1.0
	_help.offset_left = 24
	_help.offset_top = -30
	_root.add_child(_help)

func _build_messages() -> void:
	message = UiKit.label("", 72, Color.WHITE, 14)
	message.set_anchors_preset(Control.PRESET_CENTER)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	message.grow_horizontal = Control.GROW_DIRECTION_BOTH
	message.grow_vertical = Control.GROW_DIRECTION_BOTH
	message.position.y -= 90.0
	message.visible = false
	_root.add_child(message)
	sub_message = UiKit.label("", 26, Color.WHITE, 8)
	sub_message.set_anchors_preset(Control.PRESET_CENTER)
	sub_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_message.grow_horizontal = Control.GROW_DIRECTION_BOTH
	sub_message.position.y -= 10.0
	sub_message.visible = false
	_root.add_child(sub_message)

func _build_banner() -> void:
	_banner = Control.new()
	_banner.anchor_left = 0.0
	_banner.anchor_right = 1.0
	_banner.anchor_top = 0.24
	_banner.anchor_bottom = 0.24
	_banner.offset_bottom = 84
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.visible = false
	_root.add_child(_banner)
	# A stripe that fades out toward both edges of the screen.
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 0))
	gradient.set_color(1, Color(1, 1, 1, 0))
	gradient.add_point(0.3, Color(1, 1, 1, 1))
	gradient.add_point(0.7, Color(1, 1, 1, 1))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 256
	texture.height = 4
	var stripe_rect := TextureRect.new()
	stripe_rect.texture = texture
	stripe_rect.stretch_mode = TextureRect.STRETCH_SCALE
	stripe_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	stripe_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_child(stripe_rect)
	_banner_stripe = ColorRect.new()
	_banner_stripe.visible = false
	_banner.add_child(_banner_stripe)
	_banner_stripe.set_meta("rect", stripe_rect)
	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", -6)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_child(column)
	_banner_caster = UiKit.caption("")
	_banner_caster.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_banner_caster)
	_banner_title = UiKit.label("", 54, Color.WHITE, 10)
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_banner_title)

# --- Updates ----------------------------------------------------------------------------

func _refresh_resource(element: ElementDefinition, color: Color) -> void:
	var movement := _player as CharacterMovement
	var fraction := -1.0
	var text := ""
	var fill := color
	if _player_abilities.uses_heat():
		fraction = _player_abilities.get_heat_fraction()
		if _player_abilities.is_overheated():
			var pulse := 0.5 + 0.5 * sin(_age * 20.0)
			fill = Color(1.0, 0.15 + 0.2 * pulse, 0.05)
			text = "OVERHEATED"
		else:
			fill = Color(1.0, 0.85, 0.2).lerp(Color(1.0, 0.18, 0.05), fraction)
			text = "HEAT  x%.1f" % _player_abilities.get_cooldown_rate()
	elif movement != null and movement.can_levitate:
		fraction = movement.get_levitate_fraction()
		text = "FLOAT"
	elif movement != null and movement.can_ice_rail:
		fraction = movement.get_rail_fraction()
		text = "ICE"
	_resource_bar.visible = fraction >= 0.0
	_resource_bar.value = maxf(fraction, 0.0)
	_resource_fill.bg_color = fill
	_resource_label.text = text
	_resource_label.add_theme_color_override("font_color", fill.lightened(0.2))
	# Fire's passive is the heat bar itself; others show their passive's name.
	_passive_label.text = "" if element == null or element.uses_heat else element.passive_name
	_passive_label.visible = not _passive_label.text.is_empty() or fraction >= 0.0

func _on_ultimate_cast(ability: AbilityDefinition, by_player: bool) -> void:
	var abilities := _player_abilities if by_player else _opponent_abilities
	var element := abilities.get_element() if abilities != null else null
	var color := UiKit.element_color(element.element_id if element != null else &"")
	_banner_title.text = ability.display_name.to_upper()
	_banner_title.add_theme_color_override("font_color", color.lightened(0.35))
	_banner_caster.text = "YOUR ULTIMATE" if by_player else "%s ULTIMATE" % _opponent_card.title
	var stripe := _banner_stripe.get_meta("rect") as TextureRect
	stripe.modulate = Color(color.darkened(0.72), 0.0)
	_banner.visible = true
	_banner.modulate.a = 1.0
	_banner_title.position.x = -300.0
	var tween := create_tween().set_ignore_time_scale(true)
	tween.set_parallel(true)
	tween.tween_property(stripe, "modulate:a", 0.8, 0.15)
	tween.tween_property(_banner_title, "position:x", 0.0, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.chain().tween_interval(1.1)
	tween.chain().tween_property(_banner, "modulate:a", 0.0, 0.3)
	tween.chain().tween_callback(func() -> void: _banner.visible = false)

func _pips(score: int, to_win: int, color: Color, left_side: bool) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for index in range(to_win):
		var pip := Panel.new()
		pip.custom_minimum_size = Vector2(22, 8)
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var won := (index < score) if left_side else (to_win - 1 - index < score)
		pip.add_theme_stylebox_override("panel", UiKit.box_style(color if won else Color(0, 0, 0, 0.5), 2, Color(1, 1, 1, 0.35) if not won else color.lightened(0.3), 1))
		row.add_child(pip)
	return row

static func _bar_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(2)
	return style


## Portrait badge, name, element and health bar with a trailing "damage taken" chunk.
class FighterCard extends Control:
	const WIDTH: float = 420.0
	var title: String
	var _fighter: Node3D
	var _abilities: AbilityController
	var _health: HealthComponent
	var _mirrored: bool
	var _shown: float = 1.0
	var _trail: float = 1.0
	var _trail_hold: float = 0.0
	var _flash: float = 0.0
	var _element_id: StringName = &""

	func _init(fighter: Node3D, fighter_title: String, mirrored: bool) -> void:
		_fighter = fighter
		title = fighter_title
		_mirrored = mirrored
		custom_minimum_size = Vector2(WIDTH, 74)
		size = custom_minimum_size
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_abilities = fighter.get_node_or_null("AbilityController") as AbilityController
		_health = HealthComponent.find_on(fighter)
		if _health != null:
			_health.damaged.connect(func(_amount: float, _source: Node) -> void:
				_flash = 1.0
				_trail_hold = 0.35)

	func refresh() -> void:
		var element := _abilities.get_element() if _abilities != null else null
		_element_id = element.element_id if element != null else &""
		var delta := get_process_delta_time()
		var fraction := _health.current_health / _health.maximum_health if _health != null else 1.0
		_shown = move_toward(_shown, fraction, delta * 3.0) if fraction > _shown else fraction
		_trail_hold -= delta
		if _trail_hold <= 0.0:
			_trail = move_toward(_trail, _shown, delta * 1.6)
		_trail = maxf(_trail, _shown)
		_flash = maxf(_flash - delta * 4.0, 0.0)
		queue_redraw()

	func _draw() -> void:
		var color := UiKit.element_color(_element_id)
		var font := UiKit.display_font()
		var badge_center := Vector2(WIDTH - 34.0, 36.0) if _mirrored else Vector2(34.0, 36.0)
		# Badge: dark disc, element-coloured ring, emblem.
		draw_circle(badge_center, 33.0, Color(0.04, 0.05, 0.07, 0.92))
		draw_arc(badge_center, 31.0, 0.0, TAU, 48, color, 3.0, true)
		UiKit.draw_emblem(self, _element_id, badge_center, 20.0, color)
		# Name and element.
		var text_x := 0.0 if _mirrored else 80.0
		var align := HORIZONTAL_ALIGNMENT_RIGHT if _mirrored else HORIZONTAL_ALIGNMENT_LEFT
		var text_width := WIDTH - 80.0
		draw_string_outline(font, Vector2(text_x, 22.0), title, align, text_width, 22, 6, Color(0, 0, 0, 0.8))
		draw_string(font, Vector2(text_x, 22.0), title, align, text_width, 22, UiKit.TEXT)
		var element_name := String(_element_id).to_upper()
		var name_width := font.get_string_size(title + "  ", align, -1, 22).x
		var element_x := text_x + (0.0 if _mirrored else name_width)
		var element_width := text_width - (name_width if _mirrored else name_width)
		draw_string_outline(font, Vector2(element_x, 22.0), element_name, align, element_width, 18, 5, Color(0, 0, 0, 0.8))
		draw_string(font, Vector2(element_x, 22.0), element_name, align, element_width, 18, color.lightened(0.15))
		# Health bar: background, trailing damage chunk, current health, quarter ticks.
		var bar := Rect2(Vector2(text_x, 32.0), Vector2(text_width, 18.0))
		draw_rect(bar.grow(2.0), Color(0, 0, 0, 0.6))
		var fill_color := Color(0.38, 0.92, 0.52).lerp(Color(1.0, 0.35, 0.25), 1.0 - _shown) if not _mirrored else Color(1.0, 0.42, 0.35)
		fill_color = fill_color.lerp(Color.WHITE, _flash * 0.6)
		draw_rect(_part(bar, _trail), Color(1.0, 0.72, 0.45, 0.75))
		draw_rect(_part(bar, _shown), fill_color)
		draw_rect(Rect2(_part(bar, _shown).position, Vector2(_part(bar, _shown).size.x, 5.0)), Color(1, 1, 1, 0.18))
		for quarter in range(1, 4):
			var x := bar.position.x + bar.size.x * quarter / 4.0
			draw_line(Vector2(x, bar.position.y), Vector2(x, bar.end.y), Color(0, 0, 0, 0.45), 2.0)
		if _health != null:
			var numbers := "%d / %d" % [ceili(_health.current_health), roundi(_health.maximum_health)]
			draw_string_outline(font, Vector2(text_x, 68.0), numbers, align, text_width, 15, 4, Color(0, 0, 0, 0.8))
			draw_string(font, Vector2(text_x, 68.0), numbers, align, text_width, 15, UiKit.TEXT)

	func _part(bar: Rect2, fraction: float) -> Rect2:
		var width := bar.size.x * clampf(fraction, 0.0, 1.0)
		if _mirrored:
			return Rect2(Vector2(bar.end.x - width, bar.position.y), Vector2(width, bar.size.y))
		return Rect2(bar.position, Vector2(width, bar.size.y))


## One ability: glyph, key, cooldown sweep with seconds, and a pop when it comes back.
class AbilitySlot extends Control:
	const SIZE: float = 64.0
	var _key: String
	var _glyph: StringName = &"none"
	var _name: String = ""
	var _color: Color = Color.WHITE
	var _cooldown: float = 0.0
	var _fraction: float = 0.0
	var _ready_pop: float = 0.0
	var _was_cooling: bool = false
	var _charges: int = 0
	var _max_charges: int = 1

	func _init(key: String) -> void:
		_key = key
		custom_minimum_size = Vector2(SIZE, SIZE)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func refresh(abilities: AbilityController, ability_id: StringName, color: Color) -> void:
		var ability := abilities.get_ability(ability_id)
		_glyph = UiKit.glyph_for(ability)
		_max_charges = ability.max_charges if ability != null else 1
		_charges = abilities.get_charges(ability_id)
		_name = ability.display_name if ability != null else ""
		_color = color
		_cooldown = abilities.get_cooldown_remaining(ability_id)
		var total := ability.cooldown_seconds / abilities.get_cooldown_rate() if ability != null and ability.cooldown_seconds > 0.0 else 1.0
		_fraction = clampf(_cooldown / total, 0.0, 1.0)
		var cooling := _cooldown > 0.0
		if _was_cooling and not cooling:
			_ready_pop = 1.0
		_was_cooling = cooling
		_ready_pop = maxf(_ready_pop - get_process_delta_time() * 3.0, 0.0)
		queue_redraw()

	func _draw() -> void:
		var box := Rect2(Vector2.ZERO, Vector2(SIZE, SIZE))
		var center := box.get_center()
		var cooling := _cooldown > 0.0
		draw_rect(box, Color(0.05, 0.06, 0.085, 0.9))
		draw_rect(box.grow(-3.0), Color(_color.darkened(0.75), 0.6))
		UiKit.draw_glyph(self, _glyph, center, SIZE * 0.32, _color.lightened(0.1) if not cooling else Color(_color.darkened(0.3), 0.6))
		if cooling:
			# Dark sweep for the part of the cooldown still to go.
			var points := PackedVector2Array([center])
			var steps := 32
			for index in range(steps + 1):
				var angle := -PI * 0.5 + TAU * _fraction * float(index) / float(steps)
				points.append(center + Vector2.from_angle(angle) * SIZE)
			var clipped := Geometry2D.intersect_polygons(points, PackedVector2Array([box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]))
			for polygon in clipped:
				draw_colored_polygon(polygon, Color(0, 0, 0, 0.6))
			var seconds := ("%.1f" % _cooldown) if _cooldown < 1.0 else str(ceili(_cooldown))
			var font := UiKit.display_font()
			draw_string_outline(font, center + Vector2(-SIZE * 0.5, 9.0), seconds, HORIZONTAL_ALIGNMENT_CENTER, SIZE, 24, 5, Color(0, 0, 0, 0.9))
			draw_string(font, center + Vector2(-SIZE * 0.5, 9.0), seconds, HORIZONTAL_ALIGNMENT_CENTER, SIZE, 24, Color.WHITE)
		var border := _color if not cooling else Color(1, 1, 1, 0.15)
		draw_rect(box, border.lerp(Color.WHITE, _ready_pop), false, 2.0 + _ready_pop * 3.0)
		# Charge pips for multi-charge abilities (Blink).
		if _max_charges > 1:
			for index in range(_max_charges):
				var pip := Rect2(Vector2(SIZE - 10.0 - index * 10.0, SIZE - 9.0), Vector2(7.0, 5.0))
				draw_rect(pip, _color.lightened(0.3) if index < _charges else Color(0, 0, 0, 0.6))
				draw_rect(pip, Color(1, 1, 1, 0.4), false, 1.0)
		# Key cap in the corner.
		var cap := Rect2(Vector2(-4.0, -4.0), Vector2(maxf(22.0, 10.0 * _key.length() + 4.0), 20.0))
		draw_rect(cap, Color(0.03, 0.035, 0.05, 0.95))
		draw_rect(cap, Color(UiKit.ACCENT, 0.7), false, 1.0)
		draw_string(UiKit.display_font(), cap.position + Vector2(0, 15.0), _key, HORIZONTAL_ALIGNMENT_CENTER, cap.size.x, 15, UiKit.ACCENT)


## The ultimate: a ring that fills with the meter and glows when it's ready.
class UltimateDial extends Control:
	const SIZE: float = 88.0
	var _fraction: float = 0.0
	var _ready: bool = false
	var _color: Color = Color.WHITE
	var _element_id: StringName = &""
	var _name: String = ""
	var _time: float = 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(SIZE, SIZE + 18.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func refresh(abilities: AbilityController, element: ElementDefinition) -> void:
		_time += get_process_delta_time()
		_fraction = abilities.get_ultimate_fraction()
		_ready = abilities.is_ultimate_ready()
		_element_id = element.element_id if element != null else &""
		_color = UiKit.element_color(_element_id)
		var ultimate := abilities.get_ability(AbilityController.ULTIMATE_ID)
		_name = ultimate.display_name if ultimate != null else ""
		queue_redraw()

	func _draw() -> void:
		var center := Vector2(SIZE * 0.5, SIZE * 0.5 - 6.0)
		var radius := SIZE * 0.5 - 6.0
		if _ready:
			var pulse := 0.5 + 0.5 * sin(_time * 6.0)
			draw_circle(center, radius + 6.0 + pulse * 4.0, Color(_color, 0.18 + pulse * 0.15))
		draw_circle(center, radius, Color(0.04, 0.05, 0.07, 0.94))
		draw_arc(center, radius - 4.0, 0.0, TAU, 64, Color(1, 1, 1, 0.08), 6.0, true)
		if _fraction > 0.0:
			draw_arc(center, radius - 4.0, -PI * 0.5, -PI * 0.5 + TAU * _fraction, 64, _color if _ready else Color(_color, 0.75), 6.0, true)
		var emblem_color := _color.lightened(0.2) if _ready else Color(_color.darkened(0.35), 0.75)
		UiKit.draw_emblem(self, _element_id, center, radius * 0.5, emblem_color)
		var font := UiKit.display_font()
		if not _ready:
			var percent := "%d%%" % floori(_fraction * 100.0)
			draw_string_outline(font, center + Vector2(-radius, radius * 0.72), percent, HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, 14, 4, Color(0, 0, 0, 0.9))
			draw_string(font, center + Vector2(-radius, radius * 0.72), percent, HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, 14, UiKit.TEXT_DIM)
		var cap := Rect2(center + Vector2(-12.0, -radius - 10.0), Vector2(24.0, 20.0))
		draw_rect(cap, Color(0.03, 0.035, 0.05, 0.95))
		draw_rect(cap, Color(UiKit.ACCENT if _ready else UiKit.TEXT_DIM, 0.8), false, 1.0)
		draw_string(font, cap.position + Vector2(0, 15.0), "X", HORIZONTAL_ALIGNMENT_CENTER, cap.size.x, 15, UiKit.ACCENT if _ready else UiKit.TEXT_DIM)
		var label := "READY" if _ready else _name
		draw_string_outline(font, Vector2(-30.0, SIZE + 10.0), label.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, SIZE + 60.0, 14, 5, Color(0, 0, 0, 0.85))
		draw_string(font, Vector2(-30.0, SIZE + 10.0), label.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, SIZE + 60.0, 14, _color.lightened(0.3) if _ready else UiKit.TEXT)


class Crosshair extends Control:
	func _init() -> void:
		set_anchors_preset(Control.PRESET_CENTER)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_arc(Vector2.ZERO, 9.0, 0.0, TAU, 32, Color(0, 0, 0, 0.35), 3.0, true)
		draw_arc(Vector2.ZERO, 9.0, 0.0, TAU, 32, Color(1, 1, 1, 0.75), 1.5, true)
		draw_circle(Vector2.ZERO, 2.0, Color(1, 1, 1, 0.95))
