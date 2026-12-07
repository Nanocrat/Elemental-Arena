class_name MatchHud
extends CanvasLayer
## In-match HUD.
## - Top corners: each fighter's medallion with a health bar wrapping around it and running
##   toward the centre (mirrored for the opponent); the player's element resource sits under
##   theirs. (The medallion look is a placeholder until a final health bar design.)
## - Top centre: the round and both scores as diamonds.
## - Bottom centre: three slanted ability slots, the ultimate dial, three more slots.
## Plus centre messages ("ROUND 1", "K.O.") and the ultimate banner.

const ABILITY_IDS: Array[StringName] = [&"rmb", &"q", &"e", &"r", &"f", &"c"]
const ABILITY_KEYS: Array[String] = ["RMB", "Q", "E", "R", "F", "C"]
const GOLD: Color = Color(0.93, 0.74, 0.4)
const GOLD_DARK: Color = Color(0.42, 0.3, 0.14)
const INK: Color = Color(0.03, 0.03, 0.05, 0.9)
const PLAYER_GREEN: Color = Color(0.42, 0.96, 0.5)
const RIVAL_RED: Color = Color(1.0, 0.33, 0.27)

var message: Label
var sub_message: Label
var fade: ColorRect

var _player: Node3D
var _opponent: Node3D
var _player_abilities: AbilityController
var _opponent_abilities: AbilityController
var _root: Control
var _player_plate: PlayerPlate
var _opponent_plate: PlayerPlate
var _round_label: Label
var _score_row: HBoxContainer
var _slots: Array[AbilitySlot] = []
var _ultimate: UltimateDial
var _help: Label
var _banner: Control
var _banner_title: Label
var _banner_caster: Label
var _banner_stripe: Polygon2D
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

## Round number and both scores (lit diamonds = rounds won).
func set_score(round_number: int, rounds_to_win: int, player_score: int, rival_score: int) -> void:
	_round_label.text = "ROUND %d" % mini(round_number, rounds_to_win * 2 - 1)
	for child in _score_row.get_children():
		child.queue_free()
	_score_row.add_child(ScorePips.new(player_score, rounds_to_win, PLAYER_GREEN, true))
	var versus := UiKit.label("VS", 14, UiKit.TEXT_DIM, 4)
	versus.add_theme_font_override("font", UiKit.display_font())
	_score_row.add_child(versus)
	_score_row.add_child(ScorePips.new(rival_score, rounds_to_win, RIVAL_RED, false))

func _process(delta: float) -> void:
	_age += delta
	if _player_abilities == null:
		return
	_player_plate.refresh(_age)
	_opponent_plate.refresh(_age)
	var element := _player_abilities.get_element()
	var color := UiKit.element_color(element.element_id if element != null else &"")
	for index in range(_slots.size()):
		_slots[index].refresh(_player_abilities, ABILITY_IDS[index], color)
	_ultimate.refresh(_player_abilities, element)
	# The controls reminder fades out once the player has had time to read it.
	_help.modulate.a = clampf(1.0 - (_age - 10.0) / 2.0, 0.0, 1.0) * 0.7

# --- Layout -----------------------------------------------------------------------------

func _build_top(online: bool) -> void:
	var center := VBoxContainer.new()
	center.set_anchors_preset(Control.PRESET_CENTER_TOP)
	center.grow_horizontal = Control.GROW_DIRECTION_BOTH
	center.offset_top = 6
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_theme_constant_override("separation", 0)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)
	_round_label = UiKit.label("", 20, UiKit.TEXT, 6)
	_round_label.add_theme_font_override("font", UiKit.display_font())
	_round_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center.add_child(_round_label)
	_score_row = HBoxContainer.new()
	_score_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_score_row.add_theme_constant_override("separation", 10)
	_score_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(_score_row)
	_player_plate = PlayerPlate.new(_player, "YOU", false)
	_player_plate.offset_left = 10
	_player_plate.offset_top = 6
	_root.add_child(_player_plate)
	_opponent_plate = PlayerPlate.new(_opponent, "OPPONENT" if online else "RIVAL", true)
	_opponent_plate.anchor_left = 1.0
	_opponent_plate.anchor_right = 1.0
	_opponent_plate.offset_left = -10 - PlayerPlate.WIDTH
	_opponent_plate.offset_right = -10
	_opponent_plate.offset_top = 6
	_root.add_child(_opponent_plate)

func _build_bottom() -> void:
	var bar := HBoxContainer.new()
	bar.anchor_left = 0.5
	bar.anchor_right = 0.5
	bar.anchor_top = 1.0
	bar.anchor_bottom = 1.0
	bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bar.offset_bottom = -10
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 2)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bar)
	for index in range(ABILITY_IDS.size()):
		var slot := AbilitySlot.new(ABILITY_KEYS[index])
		bar.add_child(slot)
		_slots.append(slot)
		if index == 2:
			# The ultimate dial sits in the middle of the bar, bigger than the rest.
			_ultimate = UltimateDial.new()
			_ultimate.size_flags_vertical = Control.SIZE_SHRINK_END
			bar.add_child(_ultimate)

	_help = UiKit.label("LMB combo · RMB special · Q E R F C abilities · X ultimate\nSpace jump · Shift sprint · Ctrl dodge · Esc pause", 12, UiKit.TEXT_DIM, 4)
	_help.offset_left = 18
	_help.offset_top = PlayerPlate.HEIGHT + 8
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
	# A slanted stripe sweeping across the screen with the ultimate's name on it.
	_banner = Control.new()
	_banner.anchor_left = 0.0
	_banner.anchor_right = 1.0
	_banner.anchor_top = 0.26
	_banner.anchor_bottom = 0.26
	_banner.offset_bottom = 86
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.visible = false
	_root.add_child(_banner)
	_banner_stripe = Polygon2D.new()
	_banner_stripe.polygon = PackedVector2Array([Vector2(-200, 6), Vector2(1600, -6), Vector2(1600, 82), Vector2(-200, 92)])
	_banner.add_child(_banner_stripe)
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
	_banner_title.add_theme_font_override("font", UiKit.display_font())
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_banner_title)

func _on_ultimate_cast(ability: AbilityDefinition, by_player: bool) -> void:
	var abilities := _player_abilities if by_player else _opponent_abilities
	var element := abilities.get_element() if abilities != null else null
	var color := UiKit.element_color(element.element_id if element != null else &"")
	_banner_title.text = ability.display_name.to_upper()
	_banner_title.add_theme_color_override("font_color", color.lightened(0.45))
	_banner_caster.text = "YOUR ULTIMATE" if by_player else "%s ULTIMATE" % _opponent_plate.title
	var dark := color.darkened(0.7)
	_banner_stripe.vertex_colors = PackedColorArray([Color(dark, 0.0), Color(dark, 0.85), Color(dark, 0.85), Color(dark, 0.0)])
	_banner_stripe.color = Color.WHITE
	_banner.visible = true
	_banner.modulate.a = 0.0
	_banner_title.position.x = -300.0
	var tween := create_tween().set_ignore_time_scale(true)
	tween.set_parallel(true)
	tween.tween_property(_banner, "modulate:a", 1.0, 0.12)
	tween.tween_property(_banner_title, "position:x", 0.0, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.chain().tween_interval(1.1)
	tween.chain().tween_property(_banner, "modulate:a", 0.0, 0.3)
	tween.chain().tween_callback(func() -> void: _banner.visible = false)


# --- Shared drawing ---------------------------------------------------------------------

## Text with a dark outline (the HUD's standard lettering).
static func text(canvas: CanvasItem, at: Vector2, value: String, size: int, color: Color, width: float = -1.0,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var font := UiKit.display_font()
	canvas.draw_string_outline(font, at, value, align, width, size, 6, Color(0, 0, 0, 0.85))
	canvas.draw_string(font, at, value, align, width, size, color)

static func diamond(center: Vector2, half: Vector2) -> PackedVector2Array:
	return PackedVector2Array([center + Vector2(0, -half.y), center + Vector2(half.x, 0), center + Vector2(0, half.y), center + Vector2(-half.x, 0)])

## Health colour: green when healthy, through gold, to red when low.
static func health_color(fraction: float) -> Color:
	if fraction > 0.5:
		return Color(1.0, 0.86, 0.3).lerp(PLAYER_GREEN, (fraction - 0.5) * 2.0)
	return Color(1.0, 0.26, 0.2).lerp(Color(1.0, 0.86, 0.3), fraction * 2.0)


## Smoothly animated health values shared by both bars: a fast fill and a lagging damage trail.
class HealthTrack extends RefCounted:
	var health: HealthComponent
	var shown: float = 1.0
	var trail: float = 1.0
	var hold: float = 0.0
	var flash: float = 0.0

	func _init(fighter: Node3D) -> void:
		health = HealthComponent.find_on(fighter)
		if health != null:
			health.damaged.connect(func(_amount: float, _source: Node) -> void:
				flash = 1.0
				hold = 0.45)

	func step(delta: float) -> void:
		var fraction := health.current_health / health.maximum_health if health != null else 1.0
		shown = move_toward(shown, fraction, delta * 3.0) if fraction > shown else fraction
		hold -= delta
		if hold <= 0.0:
			trail = move_toward(trail, shown, delta * 1.4)
		trail = maxf(trail, shown)
		flash = maxf(flash - delta * 4.0, 0.0)


## The player's corner: a gold-rimmed element medallion; the health bar curls around its top
## and runs out to the right; the element resource (heat / float / ice) sits beneath it.
class PlayerPlate extends Control:
	const WIDTH: float = 500.0
	const HEIGHT: float = 150.0
	const MEDALLION: Vector2 = Vector2(76.0, 88.0)
	const RADIUS: float = 50.0
	const BAR_RADIUS: float = 64.0
	const BAR_WIDTH: float = 15.0
	var title: String
	var _fighter: Node3D
	var _abilities: AbilityController
	var _track: HealthTrack
	var _path := PackedVector2Array()
	var _lengths := PackedFloat32Array()
	var _element_id: StringName = &""
	var _time: float = 0.0
	## The opponent's plate is a mirror image: medallion on the right, bar running left.
	var _mirrored: bool = false
	var _medallion: Vector2

	func _init(fighter: Node3D, fighter_title: String, mirrored: bool) -> void:
		_fighter = fighter
		title = fighter_title
		_mirrored = mirrored
		_medallion = _m(MEDALLION)
		custom_minimum_size = Vector2(WIDTH, HEIGHT)
		size = custom_minimum_size
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_abilities = fighter.get_node_or_null("AbilityController") as AbilityController
		_track = HealthTrack.new(fighter)
		# The bar's centre line: up around the medallion, then straight out to the right.
		var steps := 22
		for index in range(steps + 1):
			var angle := lerpf(PI * 0.88, PI * 1.5, float(index) / steps)
			_path.append(_m(MEDALLION + Vector2.from_angle(angle) * BAR_RADIUS))
		_path.append(_m(Vector2(WIDTH - 18.0, MEDALLION.y - BAR_RADIUS)))
		var total := 0.0
		_lengths.append(0.0)
		for index in range(1, _path.size()):
			total += _path[index].distance_to(_path[index - 1])
			_lengths.append(total)

	func refresh(time: float) -> void:
		_time = time
		var element := _abilities.get_element() if _abilities != null else null
		_element_id = element.element_id if element != null else &""
		_track.step(get_process_delta_time())
		queue_redraw()

	## Mirrors a layout point for the opponent's plate.
	func _m(point: Vector2) -> Vector2:
		return Vector2(WIDTH - point.x, point.y) if _mirrored else point

	## The bar's centre line up to `fraction` of its length.
	func _sub_path(fraction: float) -> PackedVector2Array:
		var goal := _lengths[_lengths.size() - 1] * clampf(fraction, 0.0, 1.0)
		var points := PackedVector2Array([_path[0]])
		for index in range(1, _path.size()):
			if _lengths[index] <= goal:
				points.append(_path[index])
				continue
			var span := _lengths[index] - _lengths[index - 1]
			var t := (goal - _lengths[index - 1]) / span if span > 0.0 else 0.0
			points.append(_path[index - 1].lerp(_path[index], t))
			break
		return points

	func _point_at(fraction: float) -> Vector2:
		var points := _sub_path(fraction)
		return points[points.size() - 1]

	func _draw() -> void:
		var color := UiKit.element_color(_element_id)
		var fraction := _track.shown
		var low := fraction < 0.25 and fraction > 0.0
		var pulse := 0.5 + 0.5 * sin(_time * 8.0)
		# Bar frame: gold edge, dark channel.
		draw_polyline(_path, GOLD_DARK, BAR_WIDTH + 10.0, true)
		draw_polyline(_path, GOLD if not low else GOLD.lerp(RIVAL_RED, pulse), BAR_WIDTH + 6.0, true)
		draw_polyline(_path, INK, BAR_WIDTH + 2.0, true)
		# Damage trail, then health with a glossy core.
		if _track.trail > fraction:
			draw_polyline(_sub_path(_track.trail), Color(1.0, 0.78, 0.5, 0.85), BAR_WIDTH - 2.0, true)
		if fraction > 0.0:
			var base := RIVAL_RED.lerp(Color(1.0, 0.55, 0.4), clampf(fraction, 0.0, 1.0) * 0.4) if _mirrored else MatchHud.health_color(fraction)
			var fill := base.lerp(Color.WHITE, _track.flash * 0.7)
			var part := _sub_path(fraction)
			draw_polyline(part, fill.darkened(0.25), BAR_WIDTH - 2.0, true)
			draw_polyline(part, fill, BAR_WIDTH - 6.0, true)
			draw_polyline(part, Color(1, 1, 1, 0.35), 3.0, true)
			var tip := part[part.size() - 1]
			draw_circle(tip, 4.0, Color(1, 1, 1, 0.6 + 0.3 * pulse))
		# Quarter notches.
		for quarter in range(1, 4):
			var at := _point_at(quarter / 4.0)
			draw_rect(Rect2(at - Vector2(1.5, BAR_WIDTH * 0.5), Vector2(3.0, BAR_WIDTH)), Color(0, 0, 0, 0.55))
		# Gold finial at the bar's end.
		var end := _path[_path.size() - 1] + Vector2(-10.0 if _mirrored else 10.0, 0.0)
		draw_colored_polygon(MatchHud.diamond(end, Vector2(12, 14)), GOLD_DARK)
		draw_colored_polygon(MatchHud.diamond(end, Vector2(9, 11)), GOLD)
		draw_colored_polygon(MatchHud.diamond(end, Vector2(4, 5)), color)

		# The medallion: gold rim with studs, dark face lit by the element, the emblem on top.
		draw_circle(_medallion, RADIUS + 9.0, GOLD_DARK)
		draw_circle(_medallion, RADIUS + 6.0, GOLD)
		draw_circle(_medallion, RADIUS + 1.0, GOLD_DARK)
		for ring in range(6):
			var t := float(ring) / 6.0
			draw_circle(_medallion + Vector2(0, -RADIUS * 0.12 * t), RADIUS * (1.0 - t * 0.55), color.darkened(0.82 - t * 0.35).lerp(Color.WHITE, _track.flash * 0.3))
		for stud in range(8):
			var at := _medallion + Vector2.from_angle(TAU * stud / 8.0 + PI / 8.0) * (RADIUS + 3.5)
			draw_colored_polygon(MatchHud.diamond(at, Vector2(4, 4)), Color(1.0, 0.92, 0.7))
		UiKit.draw_emblem(self, _element_id, _medallion + Vector2(0, 2), RADIUS * 0.62, color.lightened(0.25))
		draw_arc(_medallion, RADIUS - 3.0, (PI * -0.65 if _mirrored else PI * 1.1), (PI * -0.1 if _mirrored else PI * 1.65), 16, Color(1, 1, 1, 0.18), 3.0, true)

		# Name, element and numbers along the straight run.
		var font := UiKit.display_font()
		var text_x := MEDALLION.x + BAR_RADIUS + 8.0
		var line_y := MEDALLION.y - BAR_RADIUS
		var element_name := String(_element_id).to_upper()
		var name_width := font.get_string_size(title + "  ", HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		var element_width := font.get_string_size(element_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		if _mirrored:
			var right_edge := WIDTH - text_x
			MatchHud.text(self, Vector2(right_edge - element_width, line_y + 30.0), element_name, 16, color.lightened(0.2))
			MatchHud.text(self, Vector2(right_edge - element_width - name_width, line_y + 30.0), title, 20, UiKit.TEXT)
		else:
			MatchHud.text(self, Vector2(text_x, line_y + 30.0), title, 20, UiKit.TEXT)
			MatchHud.text(self, Vector2(text_x + name_width, line_y + 30.0), element_name, 16, color.lightened(0.2))
		if _track.health != null:
			var numbers := "%d" % ceili(_track.health.current_health)
			var cap := " / %d" % roundi(_track.health.maximum_health)
			var cap_width := font.get_string_size(cap, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
			var number_width := font.get_string_size(numbers, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
			var number_color := Color.WHITE if not low else RIVAL_RED.lerp(Color.WHITE, pulse * 0.5)
			var start := WIDTH - 32.0 - cap_width - number_width if not _mirrored else 32.0
			MatchHud.text(self, Vector2(start, line_y + 30.0), numbers, 22, number_color)
			MatchHud.text(self, Vector2(start + number_width, line_y + 30.0), cap, 15, UiKit.TEXT_DIM)
		if not _mirrored:
			_draw_resource(color, text_x, line_y + 40.0)

	## Element resource under the health bar: heat (Fire), float (Air), ice (Water).
	func _draw_resource(color: Color, x: float, y: float) -> void:
		var movement := _fighter as CharacterMovement
		var fraction := -1.0
		var label := ""
		var fill := color
		if _abilities != null and _abilities.uses_heat():
			fraction = _abilities.get_heat_fraction()
			if _abilities.is_overheated():
				var pulse := 0.5 + 0.5 * sin(_time * 20.0)
				fill = Color(1.0, 0.15 + 0.2 * pulse, 0.05)
				label = "OVERHEATED"
			else:
				fill = Color(1.0, 0.85, 0.2).lerp(Color(1.0, 0.18, 0.05), fraction)
				label = "HEAT  x%.1f" % _abilities.get_cooldown_rate()
		elif movement != null and movement.can_levitate:
			fraction = movement.get_levitate_fraction()
			label = "FLOAT"
		elif movement != null and movement.can_ice_rail:
			fraction = movement.get_rail_fraction()
			label = "ICE"
		var element := _abilities.get_element() if _abilities != null else null
		if fraction < 0.0:
			if element != null and not element.passive_name.is_empty():
				MatchHud.text(self, Vector2(x, y + 8.0), element.passive_name.to_upper(), 14, UiKit.TEXT_DIM)
			return
		var width := WIDTH - 40.0 - x
		var bar := Rect2(Vector2(x, y), Vector2(width, 9.0))
		var slant := PackedVector2Array([bar.position + Vector2(6, 0), Vector2(bar.end.x, bar.position.y), bar.end - Vector2(6, 0), Vector2(bar.position.x, bar.end.y)])
		draw_colored_polygon(slant, INK)
		var filled := Rect2(bar.position, Vector2(width * clampf(fraction, 0.0, 1.0), bar.size.y))
		if filled.size.x > 0.0:
			draw_colored_polygon(PackedVector2Array([filled.position + Vector2(minf(6.0, filled.size.x), 0), Vector2(filled.end.x, filled.position.y),
				filled.end, Vector2(filled.position.x, filled.end.y)]), fill)
			draw_line(filled.position + Vector2(6, 2), Vector2(filled.end.x, filled.position.y + 2), Color(1, 1, 1, 0.35), 2.0)
		draw_polyline(PackedVector2Array([slant[0], slant[1], slant[2], slant[3], slant[0]]), Color(GOLD, 0.6), 1.5, true)
		MatchHud.text(self, Vector2(x, y + 26.0), label, 14, fill.lightened(0.2))
		if element != null and not element.uses_heat and not element.passive_name.is_empty():
			MatchHud.text(self, Vector2(x, y + 26.0), element.passive_name.to_upper(), 14, UiKit.TEXT_DIM, width, HORIZONTAL_ALIGNMENT_RIGHT)


## Rounds won, as a row of diamonds.
class ScorePips extends Control:
	var _score: int
	var _to_win: int
	var _color: Color
	var _left: bool

	func _init(score: int, to_win: int, color: Color, left_side: bool) -> void:
		_score = score
		_to_win = to_win
		_color = color
		_left = left_side
		custom_minimum_size = Vector2(to_win * 20.0, 20.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		for index in range(_to_win):
			var won := (index < _score) if _left else (_to_win - 1 - index < _score)
			var center := Vector2(10.0 + index * 20.0, 10.0)
			draw_colored_polygon(MatchHud.diamond(center, Vector2(8, 9)), GOLD_DARK)
			draw_colored_polygon(MatchHud.diamond(center, Vector2(6, 7)), _color if won else INK)
			if won:
				draw_colored_polygon(MatchHud.diamond(center + Vector2(-1, -2), Vector2(2, 3)), Color(1, 1, 1, 0.7))


## One ability: a slanted slot with the painted icon, a cooldown wash and countdown, a ready
## flash, charge pips, and the key on a tag underneath.
class AbilitySlot extends Control:
	const W: float = 76.0
	const H: float = 66.0
	const SKEW: float = 12.0
	var _key: String
	var _icon: Texture2D
	var _glyph: StringName = &"none"
	var _color: Color = Color.WHITE
	var _cooldown: float = 0.0
	var _fraction: float = 0.0
	var _ready_pop: float = 0.0
	var _was_cooling: bool = false
	var _charges: int = 0
	var _max_charges: int = 1

	func _init(key: String) -> void:
		_key = key
		custom_minimum_size = Vector2(W + SKEW, H + 22.0)
		size_flags_vertical = Control.SIZE_SHRINK_END
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func refresh(abilities: AbilityController, ability_id: StringName, color: Color) -> void:
		var ability := abilities.get_ability(ability_id)
		_icon = UiKit.icon_for(ability)
		_glyph = UiKit.glyph_for(ability)
		_max_charges = ability.max_charges if ability != null else 1
		_charges = abilities.get_charges(ability_id)
		_color = color
		_cooldown = abilities.get_cooldown_remaining(ability_id)
		var total := ability.cooldown_seconds / abilities.get_cooldown_rate() if ability != null and ability.cooldown_seconds > 0.0 else 1.0
		_fraction = clampf(_cooldown / total, 0.0, 1.0)
		var cooling := _cooldown > 0.0
		if _was_cooling and not cooling:
			_ready_pop = 1.0
		_was_cooling = cooling
		_ready_pop = maxf(_ready_pop - get_process_delta_time() * 2.5, 0.0)
		queue_redraw()

	func _shape(inset: float) -> PackedVector2Array:
		return PackedVector2Array([Vector2(SKEW + inset, inset), Vector2(W + SKEW - inset, inset), Vector2(W - inset, H - inset), Vector2(inset, H - inset)])

	func _draw() -> void:
		var cooling := _cooldown > 0.0 and _charges <= 0
		var outer := _shape(0.0)
		var inner := _shape(3.0)
		# Frame and a dark face washed with the element colour from below.
		draw_colored_polygon(outer, Color(0, 0, 0, 0.55))
		var dark := Color(0.05, 0.06, 0.09, 0.92)
		var tint := Color(_color.darkened(0.55), 0.95) if not cooling else Color(0.08, 0.08, 0.1, 0.95)
		draw_polygon(inner, PackedColorArray([dark, dark, tint, tint]))
		# Icon.
		var icon_rect := Rect2(Vector2((W + SKEW) * 0.5 - 30.0, H * 0.5 - 30.0), Vector2(60, 60))
		var modulate_icon := Color.WHITE if not cooling else Color(0.45, 0.45, 0.5, 0.75)
		if _icon != null:
			draw_texture_rect(_icon, icon_rect, false, modulate_icon.lerp(Color(2, 2, 2), _ready_pop * 0.5))
		else:
			UiKit.draw_glyph(self, _glyph, icon_rect.get_center(), 20.0, _color if not cooling else Color(_color, 0.5))
		if cooling:
			# The part still cooling is a dark wash that drains downward; the countdown sits on top.
			var drain := H * _fraction
			draw_colored_polygon(PackedVector2Array([Vector2(SKEW + 3.0, 3.0), Vector2(W + SKEW - 3.0, 3.0),
				Vector2(W + SKEW - 3.0 - SKEW * drain / H, drain), Vector2(SKEW + 3.0 - SKEW * drain / H, drain)]), Color(0, 0, 0, 0.45))
			var seconds := ("%.1f" % _cooldown) if _cooldown < 1.0 else str(ceili(_cooldown))
			MatchHud.text(self, Vector2(0, H * 0.5 + 11.0), seconds, 28, Color.WHITE, W + SKEW, HORIZONTAL_ALIGNMENT_CENTER)
		else:
			# Ready: a bright stripe along the bottom edge.
			draw_line(Vector2(3.0, H - 2.5), Vector2(W - 3.0, H - 2.5), _color.lightened(0.3), 4.0)
		var edge := Color(1, 1, 1, 0.22) if cooling else Color(_color.lightened(0.2), 0.9)
		edge = edge.lerp(Color.WHITE, _ready_pop)
		draw_polyline(PackedVector2Array([outer[0], outer[1], outer[2], outer[3], outer[0]]), edge, 1.5 + _ready_pop * 3.0, true)
		if _ready_pop > 0.0:
			draw_colored_polygon(inner, Color(1, 1, 1, _ready_pop * 0.25))
		# Charge pips.
		if _max_charges > 1:
			for index in range(_max_charges):
				var center := Vector2(W + SKEW - 12.0 - index * 13.0, 10.0)
				draw_colored_polygon(MatchHud.diamond(center, Vector2(5, 6)), Color(0, 0, 0, 0.8))
				draw_colored_polygon(MatchHud.diamond(center, Vector2(4, 5)), _color.lightened(0.35) if index < _charges else Color(0.2, 0.2, 0.25))
		# Key tag under the slot.
		var tag_width := maxf(26.0, 9.0 * _key.length() + 10.0)
		var tag_x := (W + SKEW) * 0.5 - tag_width * 0.5 - 4.0
		var tag := PackedVector2Array([Vector2(tag_x + 4, H + 4), Vector2(tag_x + tag_width + 4, H + 4), Vector2(tag_x + tag_width, H + 20), Vector2(tag_x, H + 20)])
		draw_colored_polygon(tag, Color(0.03, 0.035, 0.05, 0.92))
		draw_polyline(PackedVector2Array([tag[0], tag[1], tag[2], tag[3], tag[0]]), Color(GOLD, 0.55), 1.0, true)
		MatchHud.text(self, Vector2(tag_x + 2, H + 17.0), _key, 13, GOLD, tag_width, HORIZONTAL_ALIGNMENT_CENTER)


## The ultimate: a ring of ticks that fills with the meter around a big percentage; when it's
## ready the ultimate's icon appears inside a spinning, pulsing ring.
class UltimateDial extends Control:
	const WIDTH: float = 150.0
	const HEIGHT: float = 140.0
	const CENTER: Vector2 = Vector2(75.0, 60.0)
	const RADIUS: float = 50.0
	var _fraction: float = 0.0
	var _ready: bool = false
	var _color: Color = Color.WHITE
	var _icon: Texture2D
	var _name: String = ""
	var _time: float = 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(WIDTH, HEIGHT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func refresh(abilities: AbilityController, element: ElementDefinition) -> void:
		_time += get_process_delta_time()
		_fraction = abilities.get_ultimate_fraction()
		_ready = abilities.is_ultimate_ready()
		_color = UiKit.element_color(element.element_id if element != null else &"")
		var ultimate := abilities.get_ability(AbilityController.ULTIMATE_ID)
		_name = ultimate.display_name if ultimate != null else ""
		_icon = UiKit.icon_for(ultimate)
		queue_redraw()

	func _draw() -> void:
		var pulse := 0.5 + 0.5 * sin(_time * 5.0)
		if _ready:
			for ring in range(4):
				draw_circle(CENTER, RADIUS + 14.0 - ring * 3.0 + pulse * 4.0, Color(_color, 0.07 + ring * 0.03))
		draw_circle(CENTER, RADIUS + 4.0, GOLD_DARK)
		draw_circle(CENTER, RADIUS + 2.0, Color(0.03, 0.035, 0.05, 0.95))
		# Ticks around the rim.
		var ticks := 40
		for index in range(ticks):
			var angle := -PI * 0.5 + TAU * (index + 0.5) / ticks
			var lit := float(index) / ticks < _fraction
			var a := CENTER + Vector2.from_angle(angle) * (RADIUS - 9.0)
			var b := CENTER + Vector2.from_angle(angle) * (RADIUS - 1.0)
			var tick_color := _color.lightened(0.25 + (pulse * 0.3 if _ready else 0.0)) if lit else Color(1, 1, 1, 0.1)
			draw_line(a, b, tick_color, 4.0, true)
		if _ready:
			var spin := _time * 1.6
			for dash in range(6):
				var start := spin + TAU * dash / 6.0
				draw_arc(CENTER, RADIUS + 9.0, start, start + 0.6, 8, _color.lightened(0.4), 2.5, true)
			if _icon != null:
				draw_texture_rect(_icon, Rect2(CENTER - Vector2(34, 34), Vector2(68, 68)), false, Color(1.15, 1.15, 1.15).lerp(Color(1.4, 1.4, 1.4), pulse))
		else:
			var percent := "%d" % floori(_fraction * 100.0)
			MatchHud.text(self, CENTER + Vector2(-RADIUS, 11.0), percent, 34, Color.WHITE, RADIUS * 2.0, HORIZONTAL_ALIGNMENT_CENTER)
			MatchHud.text(self, CENTER + Vector2(-RADIUS, 27.0), "%", 13, UiKit.TEXT_DIM, RADIUS * 2.0, HORIZONTAL_ALIGNMENT_CENTER)
		# Key and name underneath.
		var tag := MatchHud.diamond(CENTER + Vector2(0, RADIUS + 3.0), Vector2(13, 13))
		draw_colored_polygon(tag, GOLD if _ready else GOLD_DARK)
		draw_colored_polygon(MatchHud.diamond(CENTER + Vector2(0, RADIUS + 3.0), Vector2(10, 10)), Color(0.03, 0.035, 0.05))
		MatchHud.text(self, CENTER + Vector2(-20, RADIUS + 8.0), "X", 14, GOLD if _ready else UiKit.TEXT_DIM, 40.0, HORIZONTAL_ALIGNMENT_CENTER)
		var label := "READY" if _ready else _name.to_upper()
		MatchHud.text(self, Vector2(0, HEIGHT - 4.0), label, 14, _color.lightened(0.35) if _ready else UiKit.TEXT, WIDTH, HORIZONTAL_ALIGNMENT_CENTER)


class Crosshair extends Control:
	func _init() -> void:
		set_anchors_preset(Control.PRESET_CENTER)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_arc(Vector2.ZERO, 9.0, 0.0, TAU, 32, Color(0, 0, 0, 0.35), 3.0, true)
		draw_arc(Vector2.ZERO, 9.0, 0.0, TAU, 32, Color(1, 1, 1, 0.75), 1.5, true)
		draw_circle(Vector2.ZERO, 2.0, Color(1, 1, 1, 0.95))
