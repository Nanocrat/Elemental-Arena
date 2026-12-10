class_name MatchHud
extends CanvasLayer
## In-match HUD.
## - Top corners: each fighter's diamond emblem badge and a pointed health bar running toward
##   the centre (mirrored for the opponent), in the menu's plate style.
## - Top centre: the round and both scores as diamonds.
## - Bottom centre: the element gauge over three square ability slots, the ultimate dial,
##   three more slots.
## Plus centre messages ("ROUND 1", "K.O.") and the ultimate banner.

const ABILITY_IDS: Array[StringName] = [&"rmb", &"q", &"e", &"r", &"f", &"c"]
const ABILITY_KEYS: Array[String] = ["RMB", "Q", "E", "R", "F", "C"]
## The recovery (wake-up roll) slot is drawn at this fraction of an ability slot's size.
const RECOVERY_SCALE: float = 0.72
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
var _gauge: ResourceGauge
## Dodge-while-down wake-up roll and its long cooldown.
var _wakeup: AbilitySlot
var _help: Label
var _banner: Control
var _banner_title: Label
var _banner_caster: Label
var _banner_stripe: Polygon2D
var _age: float = 0.0
## Darkness over the screen while the player is blinded (Shadow's mist, Night-blind).
var _blind_veil: TextureRect
const BLIND_FADE_IN: float = 0.25
const BLIND_FADE_OUT: float = 0.6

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
	_build_blind_veil()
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
	_gauge.refresh(_age)
	var movement := _player as CharacterMovement
	if movement != null:
		_wakeup.refresh_wakeup(movement, color)
	var blind := 1.0 if StatusEffects.is_blind(_player) else 0.0
	var fade_time := BLIND_FADE_IN if blind > _blind_veil.modulate.a else BLIND_FADE_OUT
	_blind_veil.modulate.a = move_toward(_blind_veil.modulate.a, blind, delta / fade_time)
	_blind_veil.visible = _blind_veil.modulate.a > 0.001
	# The controls reminder fades out once the player has had time to read it.
	_help.modulate.a = clampf(1.0 - (_age - 10.0) / 2.0, 0.0, 1.0) * 0.7

# --- Layout -----------------------------------------------------------------------------

## Under the HUD: near-black, a touch lighter in the middle so the player isn't fully lost.
func _build_blind_veil() -> void:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0.0, 0.0, 0.01, 0.86))
	gradient.set_color(1, Color(0.0, 0.0, 0.0, 1.0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 256
	texture.height = 256
	_blind_veil = TextureRect.new()
	_blind_veil.texture = texture
	_blind_veil.stretch_mode = TextureRect.STRETCH_SCALE
	_blind_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_blind_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blind_veil.modulate.a = 0.0
	_blind_veil.visible = false
	_root.add_child(_blind_veil)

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
	bar.add_theme_constant_override("separation", 10)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bar)
	# Recovery (dodge while knocked down) sits apart at the far left, smaller than the
	# ability slots so it doesn't read as one of them.
	_wakeup = AbilitySlot.new("ALT", RECOVERY_SCALE, "DODGE")
	bar.add_child(_wakeup)
	# Left group: the element gauge sits right above the first three slots.
	var left := VBoxContainer.new()
	left.size_flags_vertical = Control.SIZE_SHRINK_END
	left.add_theme_constant_override("separation", 8)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(left)
	_gauge = ResourceGauge.new(_player)
	left.add_child(_gauge)
	var left_slots := HBoxContainer.new()
	left_slots.add_theme_constant_override("separation", 6)
	left_slots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(left_slots)
	var right_slots := HBoxContainer.new()
	right_slots.size_flags_vertical = Control.SIZE_SHRINK_END
	right_slots.add_theme_constant_override("separation", 6)
	right_slots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for index in range(ABILITY_IDS.size()):
		var slot := AbilitySlot.new(ABILITY_KEYS[index])
		(left_slots if index < 3 else right_slots).add_child(slot)
		_slots.append(slot)
	# The ultimate dial sits in the middle of the bar, bigger than the rest.
	_ultimate = UltimateDial.new()
	_ultimate.size_flags_vertical = Control.SIZE_SHRINK_END
	bar.add_child(_ultimate)
	bar.add_child(right_slots)

	_help = UiKit.label("LMB combo · RMB special · Q E R F C abilities · X ultimate\nSpace jump · Shift sprint · Alt dodge (while down: recover) · Esc pause", 12, UiKit.TEXT_DIM, 4)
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


## A fighter's corner, in the menu's plate language: the element emblem in a gold diamond badge
## and a pointed (hex) health bar running toward the centre with a lagging damage trail and the
## numbers inside. Mirrored for the opponent. (Element resources live by the ability bar.)
class PlayerPlate extends Control:
	const WIDTH: float = 470.0
	const HEIGHT: float = 84.0
	const BADGE: Vector2 = Vector2(42.0, 44.0)
	const BADGE_HALF: float = 38.0
	const BAR: Rect2 = Rect2(Vector2(76.0, 38.0), Vector2(384.0, 26.0))
	const POINT: float = 13.0
	var title: String
	var _fighter: Node3D
	var _abilities: AbilityController
	var _track: HealthTrack
	var _element_id: StringName = &""
	var _time: float = 0.0
	var _mirrored: bool = false

	func _init(fighter: Node3D, fighter_title: String, mirrored: bool) -> void:
		_fighter = fighter
		title = fighter_title
		_mirrored = mirrored
		custom_minimum_size = Vector2(WIDTH, HEIGHT)
		size = custom_minimum_size
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_abilities = fighter.get_node_or_null("AbilityController") as AbilityController
		_track = HealthTrack.new(fighter)

	func refresh(time: float) -> void:
		_time = time
		var element := _abilities.get_element() if _abilities != null else null
		_element_id = element.element_id if element != null else &""
		_track.step(get_process_delta_time())
		queue_redraw()

	## Mirrors a layout x for the opponent's plate.
	func _mx(x: float) -> float:
		return WIDTH - x if _mirrored else x

	## The part of the bar holding `fraction` of it, anchored at the badge end.
	func _bar_part(fraction: float) -> Rect2:
		var width := BAR.size.x * clampf(fraction, 0.0, 1.0)
		var x := BAR.position.x if not _mirrored else WIDTH - BAR.position.x - width
		return Rect2(Vector2(x, BAR.position.y), Vector2(width, BAR.size.y))

	func _draw() -> void:
		var color := UiKit.element_color(_element_id)
		var fraction := _track.shown
		var low := fraction < 0.25 and fraction > 0.0
		var pulse := 0.5 + 0.5 * sin(_time * 8.0)
		var bar := _bar_part(1.0)
		# Channel: gold edge around an ink hex.
		var frame := PlateButton._hex(bar.grow(3.0), POINT + 2.0)
		draw_colored_polygon(frame, GOLD_DARK)
		draw_colored_polygon(PlateButton._hex(bar, POINT), INK)
		# A hex narrower than its two points is a degenerate polygon, so tiny slivers are skipped.
		var trail_part := _bar_part(_track.trail).grow(-2.0)
		if _track.trail > fraction and trail_part.size.x > POINT * 2.0:
			draw_colored_polygon(PlateButton._hex(trail_part, POINT - 1.0), Color(1.0, 0.78, 0.5, 0.8))
		if fraction > 0.0 and _bar_part(fraction).size.x - 4.0 > POINT * 2.0:
			var base := RIVAL_RED.lerp(Color(1.0, 0.55, 0.4), fraction * 0.4) if _mirrored else MatchHud.health_color(fraction)
			var fill := base.lerp(Color.WHITE, _track.flash * 0.7)
			var part := _bar_part(fraction).grow(-2.0)
			draw_colored_polygon(PlateButton._hex(part, POINT - 1.0), fill.darkened(0.2))
			var band := Rect2(part.position + Vector2(0, 3.0), Vector2(part.size.x, part.size.y * 0.38))
			draw_colored_polygon(PlateButton._hex(band, POINT * 0.45), Color(fill.lightened(0.25), 0.9))
		for quarter in range(1, 4):
			var x := _mx(BAR.position.x + BAR.size.x * quarter / 4.0)
			draw_line(Vector2(x, BAR.position.y + 3.0), Vector2(x, BAR.end.y - 3.0), Color(0, 0, 0, 0.45), 2.0)
		frame.append(frame[0])
		draw_polyline(frame, GOLD if not low else GOLD.lerp(RIVAL_RED, pulse), 1.5, true)

		# Badge: gold diamond with the element emblem.
		var badge := Vector2(_mx(BADGE.x), BADGE.y)
		draw_colored_polygon(MatchHud.diamond(badge, Vector2(BADGE_HALF + 4.0, BADGE_HALF + 4.0)), GOLD_DARK)
		draw_colored_polygon(MatchHud.diamond(badge, Vector2(BADGE_HALF + 2.0, BADGE_HALF + 2.0)), GOLD)
		draw_colored_polygon(MatchHud.diamond(badge, Vector2(BADGE_HALF - 1.0, BADGE_HALF - 1.0)), Color(color.darkened(0.8), 0.97).lerp(Color.WHITE, _track.flash * 0.25))
		draw_colored_polygon(MatchHud.diamond(badge, Vector2(BADGE_HALF - 9.0, BADGE_HALF - 9.0)), Color(color.darkened(0.55), 0.9))
		UiKit.draw_emblem(self, _element_id, badge, BADGE_HALF * 0.55, color.lightened(0.25))

		# Name and element above the bar; numbers inside it.
		var font := UiKit.display_font()
		var element_name := String(_element_id).to_upper()
		var name_width := font.get_string_size(title + "  ", HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
		var element_width := font.get_string_size(element_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		var text_y := BAR.position.y - 9.0
		if _mirrored:
			var right_edge := WIDTH - BAR.position.x - 6.0
			MatchHud.text(self, Vector2(right_edge - element_width, text_y), element_name, 14, color.lightened(0.2))
			MatchHud.text(self, Vector2(right_edge - element_width - name_width, text_y), title, 19, UiKit.TEXT)
		else:
			MatchHud.text(self, Vector2(BAR.position.x + 6.0, text_y), title, 19, UiKit.TEXT)
			MatchHud.text(self, Vector2(BAR.position.x + 6.0 + name_width, text_y), element_name, 14, color.lightened(0.2))
		if _track.health != null:
			var numbers := "%d / %d" % [ceili(_track.health.current_health), roundi(_track.health.maximum_health)]
			var number_color := Color.WHITE if not low else RIVAL_RED.lerp(Color.WHITE, pulse * 0.5)
			var align := HORIZONTAL_ALIGNMENT_RIGHT if not _mirrored else HORIZONTAL_ALIGNMENT_LEFT
			MatchHud.text(self, Vector2(bar.position.x + POINT + 4.0, BAR.end.y - 7.0), numbers, 15, number_color, bar.size.x - POINT * 2.0 - 8.0, align)


## The element resource (heat / float / ice / Shadow's Umbra) and any left-click energy as
## pointed gauges stacked above the left ability slots, where the eye already is.
class ResourceGauge extends Control:
	const BAR_HEIGHT: float = 26.0
	var _fighter: Node3D
	var _abilities: AbilityController
	var _time: float = 0.0

	func _init(fighter: Node3D) -> void:
		_fighter = fighter
		_abilities = fighter.get_node_or_null("AbilityController") as AbilityController
		custom_minimum_size = Vector2(0.0, BAR_HEIGHT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func refresh(time: float) -> void:
		_time = time
		queue_redraw()

	func _draw() -> void:
		var movement := _fighter as CharacterMovement
		var element := _abilities.get_element() if _abilities != null else null
		var color := UiKit.element_color(element.element_id if element != null else &"")
		# Each bar: [label, fraction, fill colour]. Element resource first, then left-click energy.
		var bars: Array = []
		if _abilities != null and _abilities.uses_heat():
			var heat := _abilities.get_heat_fraction()
			if _abilities.is_overheated():
				var pulse := 0.5 + 0.5 * sin(_time * 20.0)
				bars.append(["OVERHEATED", heat, Color(1.0, 0.15 + 0.2 * pulse, 0.05)])
			else:
				bars.append(["HEAT  x%.1f" % _abilities.get_cooldown_rate(), heat, Color(1.0, 0.85, 0.2).lerp(Color(1.0, 0.18, 0.05), heat)])
		elif movement != null and movement.can_levitate:
			bars.append(["FLOAT", movement.get_levitate_fraction(), color])
		elif movement != null and movement.can_ice_rail:
			bars.append(["ICE", movement.get_rail_fraction(), color])
		if _abilities != null and _abilities.uses_gauge():
			var fraction := _abilities.get_gauge_fraction()
			var full := fraction >= 0.999
			var glow := 0.5 + 0.5 * sin(_time * 6.0) if full else 0.0
			bars.append([_abilities.get_gauge_name().to_upper() + ("  FULL" if full else ""), fraction, color.lightened(0.1 + 0.25 * glow)])
		custom_minimum_size.y = BAR_HEIGHT * maxi(bars.size(), 1)
		if bars.is_empty():
			var passive := element.passive_name.to_upper() if element != null else ""
			MatchHud.text(self, Vector2(2.0, BAR_HEIGHT - 6.0), passive, 14, UiKit.TEXT_DIM)
			return
		for index in range(bars.size()):
			_draw_bar(index * BAR_HEIGHT, bars[index][0], bars[index][1], bars[index][2])

	## A thin minimal bar: small spaced caps label, a hairline track and a 4 px fill.
	func _draw_bar(top: float, label: String, fraction: float, fill: Color) -> void:
		MatchHud.text(self, Vector2(1.0, top + 12.0), label, 11, Color(fill.lightened(0.35), 0.9))
		var track := Rect2(Vector2(0.0, top + 18.0), Vector2(size.x, 4.0))
		draw_rect(track, Color(1, 1, 1, 0.08))
		var filled := Rect2(track.position, Vector2(track.size.x * clampf(fraction, 0.0, 1.0), track.size.y))
		if filled.size.x > 0.5:
			draw_rect(filled, fill)
			draw_rect(Rect2(filled.end.x - 2.0, track.position.y - 2.0, 2.0, track.size.y + 4.0), fill.lightened(0.5))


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


## One ability, minimal: a dark translucent rounded tile with the painted icon, a thin accent
## bar in the element colour along the bottom that refills with the cooldown, a dark drain over
## the icon while it recovers (with the seconds), a small diamond above that lights when ready,
## a pulsing outline when it can be recast, charge dots, and the key as small text underneath.
class AbilitySlot extends Control:
	const SIZE: float = 56.0
	## Room under the tile for the key label.
	const LABEL_HEIGHT: float = 18.0
	var _key: String
	## Optional caption next to the key (the Alt slot's DODGE / RECOVER).
	var _caption: String
	## Pressing the key again would recast the active ability: glow instead of a cooldown.
	var _recast: bool = false
	var _draw_scale: float = 1.0
	var _icon: Texture2D
	var _glyph: StringName = &"none"
	var _color: Color = Color.WHITE
	var _cooldown: float = 0.0
	var _fraction: float = 0.0
	var _ready_pop: float = 0.0
	var _was_cooling: bool = false
	var _charges: int = 0
	var _max_charges: int = 1
	static var _tile: StyleBoxFlat
	static var _edge: StyleBoxFlat

	## `draw_scale` shrinks the whole slot (drawn at SIZE, then scaled) for minor slots.
	func _init(key: String, draw_scale: float = 1.0, caption: String = "") -> void:
		_key = key
		_caption = caption
		_draw_scale = draw_scale   # containers reset `scale`, so _draw scales itself
		custom_minimum_size = Vector2(SIZE, SIZE + LABEL_HEIGHT) * draw_scale
		size_flags_vertical = Control.SIZE_SHRINK_END
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	static func _styles() -> void:
		if _tile != null:
			return
		_tile = StyleBoxFlat.new()
		_tile.bg_color = Color(0.035, 0.035, 0.05, 0.62)
		_tile.set_corner_radius_all(9)
		_tile.anti_aliasing = true
		_edge = StyleBoxFlat.new()
		_edge.bg_color = Color(0, 0, 0, 0)
		_edge.draw_center = false
		_edge.set_border_width_all(2)
		_edge.set_corner_radius_all(10)
		_edge.anti_aliasing = true

	func refresh(abilities: AbilityController, ability_id: StringName, color: Color) -> void:
		var ability := abilities.get_ability(ability_id)
		visible = ability != null  # fighters carry different numbers of abilities
		_icon = UiKit.icon_for(ability)
		_glyph = UiKit.glyph_for(ability)
		_max_charges = ability.max_charges if ability != null else 1
		_charges = abilities.get_charges(ability_id)
		_color = color
		_cooldown = abilities.get_cooldown_remaining(ability_id)
		_recast = abilities.can_recast(ability_id)
		var total := ability.cooldown_seconds / abilities.get_cooldown_rate() if ability != null and ability.cooldown_seconds > 0.0 else 1.0
		_fraction = clampf(_cooldown / total, 0.0, 1.0)
		var cooling := _cooldown > 0.0
		if _was_cooling and not cooling:
			_ready_pop = 1.0
		_was_cooling = cooling
		_ready_pop = maxf(_ready_pop - get_process_delta_time() * 3.0, 0.0)
		queue_redraw()

	## The dodge (Alt): its cooldown when standing; while knocked down the same key is the
	## wake-up roll, so the slot shows that cooldown and reads RECOVER.
	func refresh_wakeup(movement: CharacterMovement, color: Color) -> void:
		_icon = null
		_glyph = &"dash"
		_max_charges = 1
		_charges = 0
		_color = color
		if movement.is_knocked_down():
			_caption = "RECOVER"
			_cooldown = movement.get_wakeup_cooldown()
			_fraction = clampf(_cooldown / maxf(movement.wakeup_roll_cooldown, 0.1), 0.0, 1.0)
		else:
			_caption = "DODGE"
			_cooldown = movement.get_dodge_cooldown_remaining()
			_fraction = clampf(_cooldown / maxf(movement.get_dodge_cooldown_total(), 0.1), 0.0, 1.0)
		var cooling := _cooldown > 0.0
		if _was_cooling and not cooling:
			_ready_pop = 1.0
		_was_cooling = cooling
		_ready_pop = maxf(_ready_pop - get_process_delta_time() * 3.0, 0.0)
		queue_redraw()

	func _draw() -> void:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * _draw_scale)
		_styles()
		var box := Rect2(Vector2.ZERO, Vector2(SIZE, SIZE))
		var center := box.get_center()
		var cooling := _cooldown > 0.0 and _charges <= 0 and not _recast
		var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * TAU * 1.6)
		draw_style_box(_tile, box)
		# Icon: full colour when ready, dimmed while recovering.
		var icon_rect := box.grow(-7.0)
		var tint := Color.WHITE if not cooling else Color(0.4, 0.4, 0.46, 0.7)
		if _icon != null:
			draw_texture_rect(_icon, icon_rect, false, tint.lerp(Color(1.8, 1.8, 1.8), _ready_pop * 0.5))
		else:
			UiKit.draw_glyph(self, _glyph, center, SIZE * 0.3, _color.lightened(0.15) if not cooling else Color(_color.darkened(0.3), 0.55))
		if cooling:
			# A dark drain from the top for the part still to go, and the seconds.
			var drain := Rect2(icon_rect.position, Vector2(icon_rect.size.x, icon_rect.size.y * _fraction))
			draw_rect(drain, Color(0, 0, 0, 0.45))
			var seconds := ("%.1f" % _cooldown) if _cooldown < 1.0 else str(ceili(_cooldown))
			MatchHud.text(self, center + Vector2(-SIZE * 0.5, 8.0), seconds, 22, Color(1, 1, 1, 0.92), SIZE, HORIZONTAL_ALIGNMENT_CENTER)
		# Accent bar: refills with the cooldown, full and bright when ready.
		var bar := Rect2(Vector2(10.0, SIZE - 5.0), Vector2(SIZE - 20.0, 2.5))
		draw_rect(bar, Color(1, 1, 1, 0.08))
		var ready_amount := 1.0 - _fraction if cooling else 1.0
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * ready_amount, bar.size.y)), _color.lightened(0.15) if not cooling else Color(_color, 0.55))
		# Ready diamond above the tile.
		var gem := Vector2(SIZE * 0.5, -5.0)
		draw_colored_polygon(MatchHud.diamond(gem, Vector2(3.5, 4.5)), _color.lightened(0.3) if not cooling else Color(1, 1, 1, 0.12))
		if _recast:
			_edge.border_color = Color(_color.lightened(0.4), 0.5 + 0.5 * pulse)
			draw_style_box(_edge, box.grow(2.0))
		elif _ready_pop > 0.0:
			_edge.border_color = Color(1, 1, 1, _ready_pop)
			draw_style_box(_edge, box.grow(1.0 + 3.0 * (1.0 - _ready_pop)))
		# Charge dots (Blink).
		if _max_charges > 1:
			for index in range(_max_charges):
				draw_circle(Vector2(SIZE - 9.0 - index * 8.0, 9.0), 2.6, _color.lightened(0.3) if index < _charges else Color(1, 1, 1, 0.15))
		# Key (and caption) under the tile.
		var label := _key if _caption.is_empty() else "%s  %s" % [_key, _caption]
		if _recast:
			label = "%s  RECAST" % _key
		var label_color := Color(_color.lightened(0.45), 0.95) if (_recast or not cooling) else UiKit.TEXT_DIM
		MatchHud.text(self, Vector2(-SIZE * 0.5, SIZE + 14.0), label, 12, label_color, SIZE * 2.0, HORIZONTAL_ALIGNMENT_CENTER)


## The ultimate, minimal: a diamond tile. The meter rises inside it as a soft fill in the
## element colour under a hairline outline, with the percentage; when ready the outline and fill
## light up, a soft glow breathes around it and the ultimate's icon shows. Key and name underneath.
class UltimateDial extends Control:
	const WIDTH: float = 124.0
	const HEIGHT: float = 128.0
	const CENTER: Vector2 = Vector2(62.0, 54.0)
	const HALF: float = 44.0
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

	func _diamond(half: float) -> PackedVector2Array:
		return MatchHud.diamond(CENTER, Vector2(half, half))

	func _outline(half: float, color: Color, width: float) -> void:
		var points := _diamond(half)
		points.append(points[0])
		draw_polyline(points, color, width, true)

	func _draw() -> void:
		var pulse := 0.5 + 0.5 * sin(_time * 3.2)
		if _ready:
			for ring in range(3):
				draw_colored_polygon(_diamond(HALF + 12.0 - ring * 4.0 + pulse * 3.0), Color(_color, 0.05 + ring * 0.04))
		draw_colored_polygon(_diamond(HALF), Color(0.035, 0.035, 0.05, 0.62))
		var inner := _diamond(HALF - 2.0)
		if _ready:
			draw_colored_polygon(inner, Color(_color, 0.22 + 0.1 * pulse))
		elif _fraction > 0.01:
			var top := CENTER.y + (HALF - 2.0) - (HALF - 2.0) * 2.0 * _fraction
			var level := PackedVector2Array([Vector2(0.0, top), Vector2(WIDTH, top), Vector2(WIDTH, HEIGHT), Vector2(0.0, HEIGHT)])
			for part in Geometry2D.intersect_polygons(inner, level):
				draw_colored_polygon(part, Color(_color, 0.42))
			for segment in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([Vector2(0.0, top), Vector2(WIDTH, top)]), inner):
				draw_polyline(segment, Color(_color.lightened(0.4), 0.9), 1.5, true)
		_outline(HALF, Color(_color.lightened(0.3), 0.85 + 0.15 * pulse) if _ready else Color(1, 1, 1, 0.18), 2.0 if _ready else 1.5)
		if _ready and _icon != null:
			draw_texture_rect(_icon, Rect2(CENTER - Vector2(26, 26), Vector2(52, 52)), false, Color(1.1, 1.1, 1.1).lerp(Color(1.35, 1.35, 1.35), pulse))
		elif not _ready:
			MatchHud.text(self, CENTER + Vector2(-HALF, 10.0), "%d" % floori(_fraction * 100.0), 28, Color(1, 1, 1, 0.95), HALF * 2.0, HORIZONTAL_ALIGNMENT_CENTER)
			MatchHud.text(self, CENTER + Vector2(-HALF, 24.0), "%", 11, UiKit.TEXT_DIM, HALF * 2.0, HORIZONTAL_ALIGNMENT_CENTER)
		var label := "X  %s" % ("READY" if _ready else _name.to_upper())
		MatchHud.text(self, Vector2(0, HEIGHT - 4.0), label, 12, _color.lightened(0.45) if _ready else UiKit.TEXT_DIM, WIDTH, HORIZONTAL_ALIGNMENT_CENTER)


class Crosshair extends Control:
	func _init() -> void:
		set_anchors_preset(Control.PRESET_CENTER)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_arc(Vector2.ZERO, 9.0, 0.0, TAU, 32, Color(0, 0, 0, 0.35), 3.0, true)
		draw_arc(Vector2.ZERO, 9.0, 0.0, TAU, 32, Color(1, 1, 1, 0.75), 1.5, true)
		draw_circle(Vector2.ZERO, 2.0, Color(1, 1, 1, 0.95))
