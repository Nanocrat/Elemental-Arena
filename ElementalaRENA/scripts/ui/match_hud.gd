class_name MatchHud
extends CanvasLayer
## In-match HUD.
## - Top corners: each fighter's plate: element emblem tile, name and a slim health bar in the
##   fighter's element colour (mirrored for the opponent), in the ability tiles' style.
## - Top centre: the round and both scores as diamonds.
## - Bottom centre: the element gauge over three square ability slots, the ultimate dial,
##   three more slots, with the ultimate as a larger tile whose outline fills as it charges.
## Plus centre messages ("ROUND 1", "K.O.") and the ultimate banner.

const ABILITY_IDS: Array[StringName] = [&"rmb", &"q", &"e", &"r", &"f", &"c"]
## Input actions behind the six slots; their labels follow the player's key bindings.
const ABILITY_ACTIONS: Array[String] = ["secondary", "special_ability", "ability_e", "ability_r", "ability_f", "ability_c"]

## Short key label for an action ("MOUSE 2" -> "RMB", "MOUSE 1" -> "LMB").
static func key_label(action: String) -> String:
	var text := MatchSettings.binding_text(action)
	return {"MOUSE 1": "LMB", "MOUSE 2": "RMB", "MOUSE 3": "MMB"}.get(text, text)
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
## The rival's ultimate-banner connection (swapped for per-side captions by use_squads).
var _opponent_ultimate: Callable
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
	if _player_abilities != null:
		_player_abilities.ultimate_cast.connect(_on_ultimate_cast.bind(_player_abilities, "YOUR ULTIMATE"))
	if _opponent_abilities != null:
		_opponent_ultimate = _on_ultimate_cast.bind(_opponent_abilities, "%s ULTIMATE" % _opponent_plate.title)
		_opponent_abilities.ultimate_cast.connect(_opponent_ultimate)

## Free-for-all and teams: no single rival. The rival's plate goes; every enemy gets an equal
## compact plate on the right and your allies stack under your plate (SquadPlates). Every
## fighter's ultimate shows the banner, captioned by side.
func use_squads(arena_match: ArenaMatch) -> void:
	_opponent_plate.visible = false
	var allies: Array[Node3D] = []
	var enemies: Array[Node3D] = []
	for fighter in arena_match.fighters:
		if fighter != _player:
			(allies if arena_match.is_ally(fighter) else enemies).append(fighter)
	var team_mode := not allies.is_empty()
	for group in [[allies, SquadPlates.Column.ALLIES, "ALLY"], [enemies, SquadPlates.Column.ENEMIES, "ENEMY" if team_mode else "FOE"]]:
		var members: Array[Node3D] = group[0]
		if members.is_empty():
			continue
		var labels: Array[String] = []
		for member in members:
			labels.append(String(group[2]))
		var plates := SquadPlates.new()
		plates.name = "Allies" if group[1] == SquadPlates.Column.ALLIES else "Enemies"
		plates.setup(members, labels, group[1])
		_root.add_child(plates)
		_root.move_child(plates, _player_plate.get_index() + 1)
		if group[1] == SquadPlates.Column.ALLIES:
			# The controls hint moves below the ally column instead of under your plate.
			_help.offset_top = plates.offset_bottom + 6.0
	if _opponent_abilities != null and _opponent_abilities.ultimate_cast.is_connected(_opponent_ultimate):
		_opponent_abilities.ultimate_cast.disconnect(_opponent_ultimate)
	for fighter in allies + enemies:
		var abilities := fighter.get_node_or_null("AbilityController") as AbilityController
		if abilities != null:
			var element := abilities.get_element()
			var caption := "%s · %s ULTIMATE" % ["ALLY" if allies.has(fighter) else "ENEMY",
					element.display_name.to_upper() if element != null else ""]
			abilities.ultimate_cast.connect(_on_ultimate_cast.bind(abilities, caption))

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

## Gauntlet: "STAGE n / total" and one lit diamond per stage cleared.
func set_stage(stage: int, total: int, cleared: int) -> void:
	_round_label.text = "STAGE %d / %d" % [stage, total]
	for child in _score_row.get_children():
		child.queue_free()
	_score_row.add_child(ScorePips.new(cleared, total, PLAYER_GREEN, true))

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
	_wakeup = AbilitySlot.new(key_label("dodge"), RECOVERY_SCALE, "DODGE")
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
		var slot := AbilitySlot.new(key_label(ABILITY_ACTIONS[index]))
		(left_slots if index < 3 else right_slots).add_child(slot)
		_slots.append(slot)
	# The ultimate dial sits in the middle of the bar, bigger than the rest.
	_ultimate = UltimateDial.new()
	_ultimate.size_flags_vertical = Control.SIZE_SHRINK_END
	bar.add_child(_ultimate)
	bar.add_child(right_slots)

	_help = UiKit.label("%s combo · %s special · %s %s %s %s %s abilities · %s ultimate\n%s jump · %s sprint · %s dodge (while down: recover) · Esc pause" % [
		key_label("basic_attack"), key_label("secondary"), key_label("special_ability"), key_label("ability_e"), key_label("ability_r"),
		key_label("ability_f"), key_label("ability_c"), key_label("ultimate"), key_label("jump").capitalize(), key_label("sprint").capitalize(),
		key_label("dodge").capitalize()], 12, UiKit.TEXT_DIM, 4)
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

func _on_ultimate_cast(ability: AbilityDefinition, abilities: AbilityController, caption: String) -> void:
	var element := abilities.get_element() if abilities != null else null
	var color := UiKit.element_color(element.element_id if element != null else &"")
	_banner_title.text = ability.display_name.to_upper()
	_banner_title.add_theme_color_override("font_color", color.lightened(0.45))
	_banner_caster.text = caption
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

## The tiles' translucent dark fill (ability slots, plates, ultimate).
const TILE_BG: Color = Color(0.035, 0.035, 0.05, 0.62)

## A filled (or, with width > 0, outlined) rounded rectangle on `canvas`.
static func draw_round_rect(canvas: CanvasItem, rect: Rect2, radius: int, color: Color, width: float = 0.0) -> void:
	if rect.size.x <= 0.5 or rect.size.y <= 0.5:
		return
	var box := StyleBoxFlat.new()
	box.anti_aliasing = true
	box.set_corner_radius_all(mini(radius, int(minf(rect.size.x, rect.size.y) * 0.5)))
	if width > 0.0:
		box.draw_center = false
		box.bg_color = Color(0, 0, 0, 0)
		box.border_color = color
		box.set_border_width_all(int(ceilf(width)))
	else:
		box.bg_color = color
	canvas.draw_style_box(box, rect)

static func diamond(center: Vector2, half: Vector2) -> PackedVector2Array:
	return PackedVector2Array([center + Vector2(0, -half.y), center + Vector2(half.x, 0), center + Vector2(0, half.y), center + Vector2(-half.x, 0)])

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


## A fighter's corner, in the ability tiles' language (owner pick "A", 2026-12-11): a dark
## translucent rounded plate holding the element emblem in its own rounded tile, the name and
## element, the numbers, and a slim rounded bar in the fighter's own element colour with a
## lagging damage trail and quarter ticks. Mirrored for the opponent.
class PlayerPlate extends Control:
	const WIDTH: float = 440.0
	const HEIGHT: float = 64.0
	const TILE_SIZE: float = 48.0
	const PAD: float = 8.0
	## Health bar inside the plate (unmirrored layout).
	const BAR: Rect2 = Rect2(Vector2(68.0, 38.0), Vector2(358.0, 12.0))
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

	## The bar's rect for `fraction` of it, anchored at the emblem end (mirrored for the opponent).
	func _bar_part(fraction: float) -> Rect2:
		var width := BAR.size.x * clampf(fraction, 0.0, 1.0)
		var x := BAR.position.x if not _mirrored else WIDTH - BAR.position.x - width
		return Rect2(Vector2(x, BAR.position.y), Vector2(width, BAR.size.y))

	func _draw() -> void:
		var color := UiKit.element_color(_element_id)
		var fraction := _track.shown
		var low := fraction < 0.25 and fraction > 0.0
		var pulse := 0.5 + 0.5 * sin(_time * 8.0)
		MatchHud.draw_round_rect(self, Rect2(Vector2.ZERO, Vector2(WIDTH, HEIGHT)), 10, MatchHud.TILE_BG)
		# Emblem tile.
		var tile := Rect2(Vector2(WIDTH - PAD - TILE_SIZE if _mirrored else PAD, PAD), Vector2(TILE_SIZE, TILE_SIZE))
		MatchHud.draw_round_rect(self, tile, 9, Color(color.darkened(0.72), 0.9).lerp(Color.WHITE, _track.flash * 0.2))
		MatchHud.draw_round_rect(self, tile, 9, Color(color.lightened(0.2), 0.55), 1.5)
		UiKit.draw_emblem(self, _element_id, tile.get_center(), TILE_SIZE * 0.3, color.lightened(0.25))
		# Bar: track, damage trail, fill with a soft top highlight, quarter ticks.
		var bar := _bar_part(1.0)
		var radius := int(BAR.size.y * 0.5)
		MatchHud.draw_round_rect(self, bar, radius, Color(1, 1, 1, 0.08))
		if _track.trail > fraction:
			MatchHud.draw_round_rect(self, _bar_part(_track.trail), radius, Color(1.0, 0.92, 0.82, 0.55))
		if fraction > 0.0:
			var fill := color.lerp(Color(1.0, 0.3, 0.25), 0.35 * pulse) if low else color
			fill = fill.lerp(Color.WHITE, _track.flash * 0.6)
			var part := _bar_part(fraction)
			MatchHud.draw_round_rect(self, part, radius, fill)
			if part.size.x > 6.0:
				MatchHud.draw_round_rect(self, Rect2(part.position + Vector2(2, 2), Vector2(part.size.x - 4.0, 3.0)), 2, Color(1, 1, 1, 0.28))
		for quarter in range(1, 4):
			var x := BAR.position.x + BAR.size.x * quarter / 4.0
			if _mirrored:
				x = WIDTH - x
			draw_line(Vector2(x, BAR.position.y + 2.0), Vector2(x, BAR.end.y - 2.0), Color(0, 0, 0, 0.4), 2.0)
		# Name and element above the bar, numbers at its far end.
		var font := UiKit.display_font()
		var element_name := String(_element_id).to_upper()
		var name_width := font.get_string_size(title + "  ", HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		var element_width := font.get_string_size(element_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		var text_y := 27.0
		var bar_left := bar.position.x
		var bar_right := bar.end.x
		if _mirrored:
			MatchHud.text(self, Vector2(bar_right - element_width, text_y), element_name, 14, color.lightened(0.2))
			MatchHud.text(self, Vector2(bar_right - element_width - name_width, text_y), title, 18, UiKit.TEXT)
		else:
			MatchHud.text(self, Vector2(bar_left, text_y), title, 18, UiKit.TEXT)
			MatchHud.text(self, Vector2(bar_left + name_width, text_y), element_name, 14, color.lightened(0.2))
		if _track.health != null:
			var numbers := "%d / %d" % [ceili(_track.health.current_health), roundi(_track.health.maximum_health)]
			var number_color := Color.WHITE if not low else Color(1.0, 0.5 + 0.4 * pulse, 0.45 + 0.4 * pulse)
			var align := HORIZONTAL_ALIGNMENT_RIGHT if not _mirrored else HORIZONTAL_ALIGNMENT_LEFT
			MatchHud.text(self, Vector2(bar_left, text_y), numbers, 15, number_color, bar.size.x, align)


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


## The ultimate (owner pick "A", 2026-12-11): a larger rounded tile in the ability tiles'
## style. Its outline fills clockwise from the top in the element colour as the meter charges,
## with the percentage inside; when ready the icon shows and a soft glow breathes around it.
## Key and name underneath.
class UltimateDial extends Control:
	const WIDTH: float = 124.0
	const HEIGHT: float = 128.0
	const TILE_SIZE: float = 76.0
	const RADIUS: float = 12.0
	## The tile sits on the ability tiles' baseline (their bottom edge), labels below.
	const TILE: Rect2 = Rect2(Vector2((WIDTH - TILE_SIZE) * 0.5, HEIGHT - 18.0 - TILE_SIZE - 1.0), Vector2(TILE_SIZE, TILE_SIZE))
	var _fraction: float = 0.0
	var _ready: bool = false
	var _color: Color = Color.WHITE
	var _icon: Texture2D
	var _name: String = ""
	var _time: float = 0.0
	static var _outline: PackedVector2Array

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

	## The tile's rounded outline as a closed polyline, starting at the top centre, clockwise.
	static func outline() -> PackedVector2Array:
		if not _outline.is_empty():
			return _outline
		var r := TILE
		var points := PackedVector2Array([Vector2(r.get_center().x, r.position.y)])
		var corners := [
			[Vector2(r.end.x - RADIUS, r.position.y + RADIUS), -PI * 0.5],
			[Vector2(r.end.x - RADIUS, r.end.y - RADIUS), 0.0],
			[Vector2(r.position.x + RADIUS, r.end.y - RADIUS), PI * 0.5],
			[Vector2(r.position.x + RADIUS, r.position.y + RADIUS), PI],
		]
		for corner in corners:
			for step in range(9):
				var angle: float = corner[1] + PI * 0.5 * step / 8.0
				points.append(corner[0] + Vector2(cos(angle), sin(angle)) * RADIUS)
		points.append(points[0])
		_outline = points
		return points

	## The first `fraction` of a polyline, by length.
	static func partial(points: PackedVector2Array, fraction: float) -> PackedVector2Array:
		var total := 0.0
		for i in range(1, points.size()):
			total += points[i - 1].distance_to(points[i])
		var left := total * clampf(fraction, 0.0, 1.0)
		var out := PackedVector2Array([points[0]])
		for i in range(1, points.size()):
			var length := points[i - 1].distance_to(points[i])
			if length >= left:
				out.append(points[i - 1].lerp(points[i], left / maxf(length, 0.001)))
				break
			out.append(points[i])
			left -= length
		return out

	func _draw() -> void:
		var pulse := 0.5 + 0.5 * sin(_time * 3.2)
		var center := TILE.get_center()
		if _ready:
			for ring in range(3):
				MatchHud.draw_round_rect(self, TILE.grow(10.0 - ring * 3.0 + pulse * 3.0), int(RADIUS + 8 - ring * 2), Color(_color, 0.05 + ring * 0.04))
		MatchHud.draw_round_rect(self, TILE, int(RADIUS), MatchHud.TILE_BG)
		var ring_points := outline()
		draw_polyline(ring_points, Color(1, 1, 1, 0.14), 1.5, true)
		var charged := 1.0 if _ready else _fraction
		if charged > 0.005:
			var lit := _color.lightened(0.4 + 0.2 * pulse) if _ready else _color.lightened(0.3)
			draw_polyline(partial(ring_points, charged), Color(0, 0, 0, 0.35), 6.0, true)
			draw_polyline(partial(ring_points, charged), lit, 4.0, true)
		if _ready and _icon != null:
			draw_texture_rect(_icon, TILE.grow(-12.0), false, Color(1.1, 1.1, 1.1).lerp(Color(1.35, 1.35, 1.35), pulse))
		elif not _ready:
			MatchHud.text(self, Vector2(TILE.position.x, center.y + 9.0), "%d" % floori(_fraction * 100.0), 28, Color(1, 1, 1, 0.95), TILE.size.x, HORIZONTAL_ALIGNMENT_CENTER)
			MatchHud.text(self, Vector2(TILE.position.x, center.y + 24.0), "%", 11, UiKit.TEXT_DIM, TILE.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		var label := "%s  %s" % [MatchHud.key_label("ultimate"), "READY" if _ready else _name.to_upper()]
		MatchHud.text(self, Vector2(0, HEIGHT - 4.0), label, 12, _color.lightened(0.45) if _ready else UiKit.TEXT_DIM, WIDTH, HORIZONTAL_ALIGNMENT_CENTER)


class Crosshair extends Control:
	func _init() -> void:
		set_anchors_preset(Control.PRESET_CENTER)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_arc(Vector2.ZERO, 9.0, 0.0, TAU, 32, Color(0, 0, 0, 0.35), 3.0, true)
		draw_arc(Vector2.ZERO, 9.0, 0.0, TAU, 32, Color(1, 1, 1, 0.75), 1.5, true)
		draw_circle(Vector2.ZERO, 2.0, Color(1, 1, 1, 0.95))
