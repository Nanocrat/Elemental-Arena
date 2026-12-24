class_name MatchHud
extends CanvasLayer
## In-match HUD in brush and ink ("Stillness"; look and rules in InkKit).
## - Top corners: a plate per fighter (InkPlate): you on the left with your allies under you
##   (SquadPlates), the rival or all enemies on the right.
## - Top centre: the round, and each side's wins as brush strokes.
## - Bottom centre: the dodge, three abilities, the ultimate's ring, three more, and the element
##   gauge above the left group.
## Plus centre messages, the ultimate's stroke and markers for what is off screen (EdgeMarkers).

const ABILITY_IDS: Array[StringName] = [&"rmb", &"q", &"e", &"r", &"f", &"c"]
## Input actions behind the six slots; their labels follow the player's key bindings.
const ABILITY_ACTIONS: Array[String] = ["secondary", "special_ability", "ability_e", "ability_r", "ability_f", "ability_c"]

## Short key label for an action ("MOUSE 2" -> "RMB", "MOUSE 1" -> "LMB").
static func key_label(action: String) -> String:
	var text := MatchSettings.binding_text(action)
	return {"MOUSE 1": "LMB", "MOUSE 2": "RMB", "MOUSE 3": "MMB"}.get(text, text)
const PLAYER_GREEN: Color = Color(0.42, 0.96, 0.5)
const RIVAL_RED: Color = Color(1.0, 0.33, 0.27)
## Distance of the plates from the sides and the top of the screen.
const SIDE: float = 45.0
const TOP: float = 16.0
const SLOT_DIAMETER: float = 62.0
## Centre messages sit this far from the middle of the screen (up).
const MESSAGE_RISE: float = -90.0
const BLIND_FADE_IN: float = 0.25
const BLIND_FADE_OUT: float = 0.6
## The ultimate's stroke: across the upper part of the screen, clear of the fight in the middle.
const BANNER_SIZE: Vector2 = Vector2(980.0, 92.0)
const BANNER_HEIGHT: float = 0.31
const BANNER_TILT: float = -0.07
## Painting, reading and drying, in real seconds.
const BANNER_SECONDS: float = 1.9

var message: InkText
var sub_message: Label
var fade: ColorRect

var _player: Node3D
var _opponent: Node3D
var _allies: Array[Node3D] = []
var _enemies: Array[Node3D] = []
var _player_abilities: AbilityController
var _root: Control
var _player_plate: InkPlate
var _opponent_plate: InkPlate
var _squads: Array[SquadPlates] = []
var _pigments: Dictionary = {}
var _round_marks: RoundMarks
var _slots: Array[InkSlot] = []
var _ultimate: InkRing
var _gauge: ResourceGauge
## Dodge, and while knocked down the wake-up roll.
var _dodge: DodgeMark
var _combo: ComboCounter
var _help: Label
var _banner: Control
var _banner_stroke: InkBar
var _banner_title: InkText
var _banner_caster: InkText
## The caster's character, stamped on the start of the stroke.
var _banner_mark: InkText
var _banner_tween: Tween
var _age: float = 0.0
## The slash of ink under a K.O.
var _strike: InkBar
var _strike_tween: Tween
## Darkness over the screen while the player is blinded (Shadow's mist, Night-blind).
var _blind_veil: TextureRect

func setup(player: Node3D, opponent: Node3D, show_crosshair: bool, _online: bool) -> void:
	_player = player
	_opponent = opponent
	_enemies = [opponent]
	_player_abilities = player.get_node_or_null("AbilityController") as AbilityController
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UiKit.theme()
	add_child(_root)
	_build_blind_veil()
	_build_top()
	_build_bottom()
	_build_messages()
	_build_banner()
	if show_crosshair:
		var crosshair := Crosshair.new()
		crosshair.fighter = player
		_root.add_child(crosshair)
	fade = ColorRect.new()
	fade.color = InkKit.GROUND
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(fade)
	for fighter in [player, opponent]:
		_announce_ultimates(fighter)
	_assign_pigments()

## Free-for-all and teams: no single rival. The rival's plate goes; every enemy gets an equal
## small plate on the right and your allies stack under your plate.
func use_squads(arena_match: ArenaMatch) -> void:
	_opponent_plate.visible = false
	_allies.clear()
	_enemies.clear()
	for fighter in arena_match.fighters:
		if fighter != _player:
			(_allies if arena_match.is_ally(fighter) else _enemies).append(fighter)
			if fighter != _opponent:
				_announce_ultimates(fighter)
	for side in [SquadPlates.Column.ALLIES, SquadPlates.Column.ENEMIES]:
		var members := _allies if side == SquadPlates.Column.ALLIES else _enemies
		if members.is_empty():
			continue
		var plates := SquadPlates.new()
		plates.name = "Allies" if side == SquadPlates.Column.ALLIES else "Enemies"
		plates.setup(members, side)
		_root.add_child(plates)
		_root.move_child(plates, _player_plate.get_index() + 1)
		_squads.append(plates)
		if side == SquadPlates.Column.ALLIES:
			# The controls hint moves below the ally column instead of under your plate.
			_help.offset_top = plates.offset_bottom + 6.0
	_assign_pigments()

## Adds the off-screen markers for `arena_match` (allies you can't see, charges coming at you).
func use_markers(arena_match: ArenaMatch) -> void:
	var markers := EdgeMarkers.new()
	markers.name = "EdgeMarkers"
	markers.setup(self, arena_match)
	_root.add_child(markers)
	_root.move_child(markers, _blind_veil.get_index() + 1)

## The colour that stands for `fighter` in this match (no two alike while colours last).
func pigment_of(fighter: Node3D) -> Color:
	return _pigments.get(fighter, InkKit.INK)

## Round number and both scores (a painted stroke per round won).
func set_score(round_number: int, rounds_to_win: int, player_score: int, rival_score: int) -> void:
	var last := rounds_to_win > 1 and player_score == rounds_to_win - 1 and rival_score == rounds_to_win - 1
	_round_marks.show_score("Last round" if last else "Round %d" % mini(round_number, rounds_to_win * 2 - 1), rounds_to_win, player_score, rival_score)

## Gauntlet: "Stage n of total" and one stroke per stage cleared.
func set_stage(stage: int, total: int, cleared: int) -> void:
	_round_marks.show_score("Stage %d of %d" % [stage, total], total, cleared, -1)

func round_text() -> String:
	return _round_marks.caption

func _process(delta: float) -> void:
	_age += delta
	if _player_abilities == null:
		return
	_assign_pigments()
	var pigment := pigment_of(_player)
	_player_plate.refresh(delta, pigment)
	if _opponent_plate.visible:
		_opponent_plate.refresh(delta, pigment_of(_opponent) if is_instance_valid(_opponent) else InkKit.WASH)
	for plates in _squads:
		plates.refresh(delta, self)
	_round_marks.refresh(pigment, pigment_of(_opponent) if _squads.is_empty() and is_instance_valid(_opponent) else InkKit.INK)
	for index in range(_slots.size()):
		_slots[index].refresh(_player_abilities, ABILITY_IDS[index], pigment)
	_ultimate.refresh(_player_abilities, pigment)
	_gauge.refresh()
	var movement := _player as CharacterMovement
	if movement != null:
		_dodge.refresh(movement, delta)
	var blind := 1.0 if StatusEffects.is_blind(_player) else 0.0
	var fade_time := BLIND_FADE_IN if blind > _blind_veil.modulate.a else BLIND_FADE_OUT
	_blind_veil.modulate.a = move_toward(_blind_veil.modulate.a, blind, delta / fade_time)
	_blind_veil.visible = _blind_veil.modulate.a > 0.001
	# The controls reminder fades out once the player has had time to read it.
	_help.modulate.a = clampf(1.0 - (_age - 10.0) / 2.0, 0.0, 1.0)

## Every frame: elements change mid-match and fighters leave.
func _assign_pigments() -> void:
	var fighters: Array[Node3D] = []
	var ids: Array[StringName] = []
	for group in [[_player], _enemies, _allies]:
		for fighter: Variant in group:
			if is_instance_valid(fighter):
				var abilities := (fighter as Node3D).get_node_or_null("AbilityController") as AbilityController
				var element := abilities.get_element() if abilities != null else null
				fighters.append(fighter)
				ids.append(element.element_id if element != null else &"")
	var colors := InkKit.assign_pigments(ids)
	_pigments.clear()
	for index in range(fighters.size()):
		_pigments[fighters[index]] = colors[index]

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

func _build_top() -> void:
	_round_marks = RoundMarks.new()
	_root.add_child(_round_marks)
	_player_plate = InkPlate.new()
	_player_plate.setup(_player, InkPlate.Size.BIG, false, true)
	_player_plate.position = Vector2(SIDE, TOP)
	_root.add_child(_player_plate)
	_opponent_plate = InkPlate.new()
	_opponent_plate.setup(_opponent, InkPlate.Size.BIG, true, false)
	_opponent_plate.anchor_left = 1.0
	_opponent_plate.anchor_right = 1.0
	_opponent_plate.offset_left = -SIDE - InkPlate.BIG_SIZE.x
	_opponent_plate.offset_right = -SIDE
	_opponent_plate.offset_top = TOP
	_opponent_plate.offset_bottom = TOP + InkPlate.BIG_SIZE.y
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
	bar.add_theme_constant_override("separation", 12)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bar)
	# Left group: the element gauge sits right above the first three slots.
	var left := VBoxContainer.new()
	left.size_flags_vertical = Control.SIZE_SHRINK_END
	left.add_theme_constant_override("separation", 8)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(left)
	_gauge = ResourceGauge.new(_player)
	left.add_child(_gauge)
	var left_slots := HBoxContainer.new()
	left_slots.add_theme_constant_override("separation", 11)
	left_slots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(left_slots)
	var right_slots := HBoxContainer.new()
	right_slots.size_flags_vertical = Control.SIZE_SHRINK_END
	right_slots.add_theme_constant_override("separation", 11)
	right_slots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for index in range(ABILITY_IDS.size()):
		var slot := InkSlot.new(key_label(ABILITY_ACTIONS[index]), SLOT_DIAMETER)
		(left_slots if index < 3 else right_slots).add_child(slot)
		_slots.append(slot)
	_ultimate = InkRing.new()
	bar.add_child(_ultimate)
	# Right group: Flow sits above it, as the gauge does on the left.
	var right := VBoxContainer.new()
	right.size_flags_vertical = Control.SIZE_SHRINK_END
	right.add_theme_constant_override("separation", 8)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(DuelMarks.new(_player, DuelMarks.Part.FLOW))
	right.add_child(right_slots)
	bar.add_child(right)
	_dodge = DodgeMark.new()
	_dodge.name = "DodgeMark"
	_root.add_child(_dodge)
	_combo = ComboCounter.new(_player)
	_combo.name = "ComboCounter"
	_root.add_child(_combo)
	var prompt := DuelMarks.new(_player, DuelMarks.Part.PROMPT)
	prompt.name = "DuelPrompt"
	prompt.set_anchors_preset(Control.PRESET_CENTER)
	prompt.offset_left = -200.0
	prompt.offset_right = 200.0
	prompt.offset_top = 84.0
	prompt.offset_bottom = 120.0
	_root.add_child(prompt)

	_help = _label("%s combo (hold: heavy), %s guard (just in time: parry), %s special, %s %s %s %s %s abilities, %s ultimate\n%s jump, %s sprint, %s dodge (while down: recover), Esc pause" % [
		key_label("basic_attack"), key_label("catch"), key_label("secondary"), key_label("special_ability"), key_label("ability_e"), key_label("ability_r"),
		key_label("ability_f"), key_label("ability_c"), key_label("ultimate"), key_label("jump").capitalize(), key_label("sprint").capitalize(),
		key_label("dodge").capitalize()], 14, false)
	_help.offset_left = SIDE
	_help.offset_top = TOP + InkPlate.BIG_SIZE.y + 14.0
	_root.add_child(_help)

## Ink lettering with a paper edge, as a Label.
func _label(value: String, font_size: int, title: bool) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", InkKit.title_font() if title else InkKit.body_font())
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", InkKit.INK)
	label.add_theme_color_override("font_outline_color", InkKit.PAPER)
	label.add_theme_constant_override("outline_size", InkKit.outline(font_size))
	label.add_theme_constant_override("line_spacing", 0)
	return label

func _build_messages() -> void:
	_strike = InkBar.new()
	_strike.track = 0.0
	_strike.set_anchors_preset(Control.PRESET_CENTER)
	_strike.rotation = -0.09
	_strike.visible = false
	_root.add_child(_strike)
	message = InkText.new(true, 72)
	message.set_anchors_preset(Control.PRESET_CENTER)
	message.grow_horizontal = Control.GROW_DIRECTION_BOTH
	message.grow_vertical = Control.GROW_DIRECTION_BOTH
	message.offset_top = MESSAGE_RISE
	message.offset_bottom = MESSAGE_RISE
	message.visible = false
	message.visibility_changed.connect(func() -> void: _strike.visible = _strike.visible and message.visible)
	_root.add_child(message)
	sub_message = _label("", 22, false)
	sub_message.set_anchors_preset(Control.PRESET_CENTER)
	sub_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_message.grow_horizontal = Control.GROW_DIRECTION_BOTH
	sub_message.position.y -= 10.0
	sub_message.visible = false
	_root.add_child(sub_message)

## A centre message, written with the brush.
func announce(value: String, color: Color, font_size: int) -> void:
	_strike.visible = false
	message.visible = true
	message.say(value, font_size, color)
	message.write(0.12 + 0.02 * value.length())

## A decided round: a slash of ink across the screen and the words stamped onto it.
func strike(value: String, color: Color, font_size: int) -> void:
	if _banner_tween != null:
		_banner_tween.kill()
	_banner.visible = false   # the ultimate that decided the round makes way
	message.visible = true
	message.say(value, font_size, color)
	_strike.visible = true
	_strike.dried = 0.0
	_strike.size = Vector2(minf(message.text_width() + font_size * 5.5, _root.size.x * 0.92), font_size * 1.1)
	_strike.pivot_offset = _strike.size * 0.5
	_strike.position = _root.size * 0.5 + Vector2(0.0, MESSAGE_RISE) - _strike.size * 0.5
	_strike.show_values(0.0, 0.0, 0.0, InkKit.INK)
	if _strike_tween != null:
		_strike_tween.kill()
	_strike_tween = create_tween().set_ignore_time_scale(true)
	_strike_tween.tween_method(func(painted: float) -> void: _strike.show_values(painted, 0.0, 0.0, InkKit.INK), 0.03, 1.0, 0.16) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var middle := _root.size * 0.5 + Vector2(0.0, MESSAGE_RISE)
	InkSplash.throw(_root, middle - Vector2(_strike.size.x * 0.42, 0.0), InkKit.INK, font_size * 1.6, 12)
	message.slam(0.13, 0.1, func() -> void: InkSplash.throw(_root, middle, InkKit.INK, font_size * 3.2, 26))

## The centre message, and its stroke if it has one, dry away.
func end_message() -> void:
	message.dry(0.35)
	if _strike.visible:
		_strike_tween = create_tween().set_ignore_time_scale(true)
		_strike_tween.tween_property(_strike, "dried", 1.0, 0.4)

func _build_banner() -> void:
	_banner = Control.new()
	_banner.anchor_left = 0.5
	_banner.anchor_right = 0.5
	_banner.anchor_top = BANNER_HEIGHT
	_banner.anchor_bottom = BANNER_HEIGHT
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.visible = false
	_banner.rotation = BANNER_TILT
	_root.add_child(_banner)
	_banner_stroke = InkBar.new()
	_banner_stroke.track = 0.0
	_banner_stroke.size = BANNER_SIZE
	_banner_stroke.position = -BANNER_SIZE * 0.5
	_banner.add_child(_banner_stroke)
	_banner_title = InkText.new(true, 50)
	_banner_caster = InkText.new(false, 18)
	_banner_mark = InkText.new(true, 74)
	_banner_mark.add_theme_font_override("font", InkKit.character_font())
	for label: InkText in [_banner_title, _banner_caster, _banner_mark]:
		_banner.add_child(label)
	_place(_banner_title, Rect2(-BANNER_SIZE.x * 0.5, -46.0, BANNER_SIZE.x, 72.0))
	_place(_banner_caster, Rect2(-BANNER_SIZE.x * 0.5, 22.0, BANNER_SIZE.x, 30.0))
	_place(_banner_mark, Rect2(-BANNER_SIZE.x * 0.5 + 40.0, -60.0, 120.0, 120.0))

func _place(label: InkText, box: Rect2) -> void:
	label.position = box.position
	label.size = box.size

## The lowest point the ultimate's stroke reaches, in screen pixels.
func banner_bottom() -> float:
	return _root.size.y * BANNER_HEIGHT + sin(absf(BANNER_TILT)) * BANNER_SIZE.x * 0.5 + cos(BANNER_TILT) * BANNER_SIZE.y * 0.5

func _announce_ultimates(fighter: Node3D) -> void:
	var abilities := fighter.get_node_or_null("AbilityController") as AbilityController
	if abilities != null:
		abilities.ultimate_cast.connect(_on_ultimate_cast.bind(fighter))

func _on_ultimate_cast(ability: AbilityDefinition, fighter: Node3D) -> void:
	var pigment := pigment_of(fighter)
	var element := (fighter.get_node("AbilityController") as AbilityController).get_element()
	_banner_title.say(ability.display_name, 50, InkKit.INK)
	var side := "" if _allies.is_empty() else ("Ally " if _allies.has(fighter) else "Enemy ")
	_banner_caster.say("Your ultimate" if fighter == _player else "%s%s's ultimate" % [side, InkPlate.name_of(fighter)], 18, InkKit.INK)
	_banner_mark.say(InkKit.CHARACTERS.get(element.element_id if element != null else &"", ""), 74, InkKit.INK)
	_banner.visible = true
	_banner_stroke.dried = 0.0
	if _banner_tween != null:
		_banner_tween.kill()
	# The stroke lashes across, the character is stamped on it, the name is written; after a
	# moment's reading all of it dries away. It never quite stands still.
	_banner_tween = create_tween().set_ignore_time_scale(true)
	_banner_tween.tween_method(func(painted: float) -> void: _banner_stroke.show_values(painted, 0.0, 0.0, pigment), 0.03, 1.0, 0.24) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_banner_tween.parallel().tween_method(func(x: float) -> void: _banner.position.x = _root.size.x * 0.5 + x, -26.0, 10.0, BANNER_SECONDS) \
		.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	_banner_tween.parallel().tween_property(_banner_stroke, "dried", 1.0, 0.45).set_delay(BANNER_SECONDS - 0.45)
	for label: InkText in [_banner_title, _banner_caster, _banner_mark]:
		_banner_tween.parallel().tween_callback(label.dry.bind(0.4)).set_delay(BANNER_SECONDS - 0.45)
	_banner_tween.tween_callback(func() -> void: _banner.visible = false)
	var landing := Vector2(-BANNER_SIZE.x * 0.5 + 50.0, 0.0)
	InkSplash.throw(_banner, landing, pigment, 130.0, 12)
	_banner_mark.slam(0.12, 0.12, func() -> void: InkSplash.throw(_banner, _banner_mark.position + _banner_mark.size * 0.5, pigment, 170.0, 16))
	_banner_title.write(0.32, 0.2)
	_banner_caster.write(0.22, 0.42)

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


## Top centre: the round, and per round needed a small circle that becomes an upright stroke once
## it is won. Yours are on the left, the other side's on the right.
class RoundMarks extends Control:
	const STROKE: Vector2 = Vector2(32.0, 9.0)
	const STEP: float = 15.0
	var caption: String = ""
	var _mine: Array[InkBar] = []
	var _theirs: Array[InkBar] = []
	var _my_score: int = 0
	var _their_score: int = 0

	func _init() -> void:
		set_anchors_preset(Control.PRESET_CENTER_TOP)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## `theirs` below 0: one side only (Gauntlet stages), centred.
	func show_score(value: String, to_win: int, mine: int, theirs: int) -> void:
		caption = value
		_my_score = mine
		_their_score = theirs
		for stroke in _mine + _theirs:
			stroke.queue_free()
		_mine.clear()
		_theirs.clear()
		var single := theirs < 0
		for index in range(to_win):
			_mine.append(_stroke((index - (to_win - 1) * 0.5) * STEP if single else -20.0 - index * STEP, index))
			if not single:
				_theirs.append(_stroke(20.0 + index * STEP, index + 10))
		queue_redraw()

	func refresh(mine: Color, theirs: Color) -> void:
		for index in range(_mine.size()):
			_mine[index].visible = index < _my_score
			_mine[index].show_values(1.0, 0.0, 0.0, mine)
		for index in range(_theirs.size()):
			_theirs[index].visible = index < _their_score
			_theirs[index].show_values(1.0, 0.0, 0.0, theirs)

	func _stroke(x: float, stroke_seed: int) -> InkBar:
		var stroke := InkBar.new()
		stroke.stroke_seed = stroke_seed
		stroke.size = STROKE
		stroke.rotation = PI * 0.5
		stroke.position = Vector2(x + STROKE.y * 0.5, 16.0)
		add_child(stroke)
		return stroke

	func _draw() -> void:
		if not _theirs.is_empty():
			draw_line(Vector2(-4.0, 32.0), Vector2(4.0, 32.0), InkKit.PAPER, 6.0, true)
			draw_line(Vector2(-4.0, 32.0), Vector2(4.0, 32.0), InkKit.INK, 2.5, true)
		# Rounds still to win: small open circles.
		for index in range(_mine.size() + _theirs.size()):
			var mine := index < _mine.size()
			var place := index if mine else index - _mine.size()
			if place >= (_my_score if mine else _their_score):
				var at := Vector2((_mine if mine else _theirs)[place].position.x - STROKE.y * 0.5, 32.0)
				draw_circle(at, 5.0, InkKit.INK, true, -1.0, true)
				draw_circle(at, 3.2, InkKit.PAPER, true, -1.0, true)
		InkKit.text(self, Vector2(-120.0, 70.0), caption, 16, false, 240.0, HORIZONTAL_ALIGNMENT_CENTER)


## The passive (ElementPassive.gauge), then the element resource (heat, ice) as thin strokes of
## ink above the left ability slots; an element without one shows its passive's name.
class ResourceGauge extends Control:
	const ROW_HEIGHT: float = 32.0
	const STROKE: float = 12.0
	var _fighter: Node3D
	var _abilities: AbilityController
	var _strokes: Array[InkBar] = []
	## [label, fraction, colour, text at the far end] per bar.
	var _bars: Array = []
	var _notches: int = 1

	func _init(fighter: Node3D) -> void:
		_fighter = fighter
		_abilities = fighter.get_node_or_null("AbilityController") as AbilityController
		custom_minimum_size = Vector2(0.0, ROW_HEIGHT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		for index in range(2):
			var stroke := InkBar.new()
			stroke.stroke_seed = 30 + index
			stroke.show_behind_parent = true
			add_child(stroke)
			_strokes.append(stroke)

	func refresh() -> void:
		var movement := _fighter as CharacterMovement
		var element := _abilities.get_element() if _abilities != null else null
		_bars.clear()
		var passive := ElementPassive.of(_fighter)
		var own := passive.gauge() if passive != null else []
		if not own.is_empty():
			_bars.append([own[0], own[1], own[2], own[4]])
		if _abilities != null and _abilities.uses_heat():
			var heat := _abilities.get_heat_fraction()
			if _abilities.is_overheated():
				_bars.append(["Overheated", heat, InkKit.SEAL, ""])
			else:
				_bars.append(["Heat %d%%" % roundi(heat * 100.0), heat, InkKit.INK, "x%.1f" % _abilities.get_cooldown_rate()])
		elif own.is_empty() and movement != null and movement.can_levitate:
			_bars.append(["Float", movement.get_levitate_fraction(), InkKit.INK, ""])
		elif movement != null and movement.can_ice_rail:
			_bars.append(["Ice", movement.get_rail_fraction(), InkKit.INK, ""])
		if _abilities != null and _abilities.uses_gauge():
			var fraction := _abilities.get_gauge_fraction()
			_bars.append([_abilities.get_gauge_name().capitalize() + (", full" if fraction >= 0.999 else ""), fraction, InkKit.INK, ""])
		_notches = int(own[3]) if not own.is_empty() else element.temper_hits if element != null and element.gauge_source == ElementDefinition.GaugeSource.TEMPER else 1
		custom_minimum_size.y = ROW_HEIGHT * maxi(_bars.size(), 1)
		for index in range(_strokes.size()):
			_strokes[index].visible = index < _bars.size()
			if index < _bars.size():
				_strokes[index].position = Vector2(0.0, index * ROW_HEIGHT + 19.0)
				_strokes[index].size = Vector2(size.x, STROKE)
				_strokes[index].show_values(_bars[index][1], 0.0, 0.0, _bars[index][2])
		queue_redraw()

	func _draw() -> void:
		if _bars.is_empty():
			var element := _abilities.get_element() if _abilities != null else null
			InkKit.text(self, Vector2(2.0, ROW_HEIGHT - 8.0), element.passive_name if element != null else "", 14)
			return
		for index in range(_bars.size()):
			var top := index * ROW_HEIGHT
			InkKit.text(self, Vector2(2.0, top + 14.0), _bars[index][0], 14, false, -1.0, HORIZONTAL_ALIGNMENT_LEFT, _bars[index][2])
			InkKit.text(self, Vector2(0.0, top + 14.0), _bars[index][3], 14, false, size.x, HORIZONTAL_ALIGNMENT_RIGHT)
			for cut in range(1, _notches if index == 0 else 1):
				var x := size.x * cut / _notches
				draw_line(Vector2(x + 2.0, top + 17.0), Vector2(x - 2.0, top + 33.0), InkKit.PAPER, 3.0, true)


## A dot of ink between two brush brackets. When `fighter` lands a hit, four strokes snap in round it
## (red for a heavy hit).
class Crosshair extends Control:
	## Outlasts the gap between two felt ticks of a held stream, so it stays lit while the stream touches.
	const HIT_SECONDS: float = 0.4
	const HEAVY_HIT: float = 14.0
	var fighter: Node3D
	var hit_left: float = 0.0
	var _heavy: bool = false

	func _ready() -> void:
		GameFeel.hit_dealt.connect(_on_hit_dealt)

	func _on_hit_dealt(by: Node3D, _at: Vector3, amount: float) -> void:
		if by != fighter:
			return
		_heavy = amount >= HEAVY_HIT
		hit_left = HIT_SECONDS

	## Seconds of the answer to a well timed link (ink) or a fumbled one (red).
	const LINK_SECONDS: float = 0.35
	var link_left: float = 0.0
	var fumble_left: float = 0.0
	## 0 free .. 1 tied up in a move: the brackets open until it has landed.
	var _tied: float = 0.0

	func _process(delta: float) -> void:
		hit_left = maxf(hit_left - delta, 0.0)
		link_left = maxf(link_left - delta, 0.0)
		fumble_left = maxf(fumble_left - delta, 0.0)
		if _abilities == null and is_instance_valid(fighter):
			_abilities = fighter.get_node_or_null("AbilityController") as AbilityController
			if _abilities != null:
				_abilities.linked.connect(func(_move: AbilityDefinition) -> void: link_left = LINK_SECONDS)
				_abilities.fumbled.connect(func() -> void:
					fumble_left = LINK_SECONDS
					Sound.play(&"wood_crack", null, -9.0, 0.05))
		var tied := 1.0 if _abilities != null and _abilities.is_committed() else 0.0
		_tied = move_toward(_tied, tied, delta * 12.0)
		queue_redraw()

	var _abilities: AbilityController

	func _init() -> void:
		set_anchors_preset(Control.PRESET_CENTER)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var linked := link_left / LINK_SECONDS
		var stumble := fumble_left / LINK_SECONDS
		var wide := 15.0 + 5.0 * _tied - 4.0 * linked
		var span := 0.62 - 0.2 * _tied + 0.5 * linked
		var shake := Vector2(sin(stumble * 30.0) * 5.0 * stumble, 0.0)
		for layer in [[5.5 + 3.0 * linked, InkKit.PAPER], [2.6 + 3.0 * linked, InkKit.SEAL if stumble > 0.0 else InkKit.INK]]:
			for side in [0.0, PI]:
				draw_arc(shake, wide, side - span, side + span, 12, layer[1], layer[0], true)
			draw_circle(Vector2.ZERO, 1.0 + float(layer[0]) * 0.5, layer[1])
		if hit_left <= 0.0:
			return
		var age := 1.0 - hit_left / HIT_SECONDS
		var inner := lerpf(19.0, 12.0, minf(age * 5.0, 1.0))
		var length := 14.0 if _heavy else 10.0
		var alpha := minf(hit_left / 0.12, 1.0)
		for layer in [[7.5, InkKit.PAPER], [3.6, InkKit.SEAL if _heavy else InkKit.INK]]:
			for quarter in range(4):
				var out := Vector2.from_angle(PI * 0.25 + PI * 0.5 * quarter)
				draw_line(out * inner, out * (inner + length), Color(layer[1] as Color, alpha), layer[0], true)


## Under the reticle: a short brush stroke for each dodge, inked in as it comes back and faint while there is nothing to
## say. Launched or knocked down it is the recovery instead, which both share one long cooldown.
class DodgeMark extends Control:
	const STROKE: float = 34.0
	const GAP: float = 7.0
	const FAINT: float = 0.4
	var _filled: float = 1.0
	var _uses: int = 1
	var _most: int = 1
	var _caption: String = ""
	var _text: String = ""
	var _shown: float = 0.0
	var _bloom: float = 0.0
	var _recovering: bool = false

	func _init() -> void:
		set_anchors_preset(Control.PRESET_CENTER)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func refresh(movement: CharacterMovement, delta: float) -> void:
		_recovering = movement.is_knocked_down()
		var left := movement.get_wakeup_cooldown() if _recovering else movement.get_dodge_cooldown_remaining()
		var total := movement.wakeup_roll_cooldown if _recovering else movement.get_dodge_cooldown_total()
		_most = 1 if _recovering else maxi(movement.dodge_charges_max, 1)
		_uses = (1 if left <= 0.0 else 0) if _recovering or _most == 1 else movement.get_dodge_charges()
		var filled := 1.0 if left <= 0.0 or _uses >= _most else clampf(1.0 - left / maxf(total, 0.1), 0.0, 0.99)
		if filled >= 1.0 and _filled < 1.0:
			_bloom = 1.0
		_filled = filled
		_bloom = maxf(_bloom - delta * 2.6, 0.0)
		_caption = "Recover" if _recovering else MatchHud.key_label("dodge")
		_text = "" if left <= 0.0 else (("%.1f" % left) if left < 1.0 else str(ceili(left)))
		var wanted := 1.0 if _recovering or _filled < 1.0 or _bloom > 0.0 else FAINT
		_shown = move_toward(_shown, wanted, delta * (9.0 if wanted > _shown else 1.6))
		queue_redraw()

	func state() -> Dictionary:
		return {"filled": _filled, "text": _text, "caption": _caption, "uses": _uses, "shown": _shown}

	func _draw() -> void:
		var width := STROKE * (1.7 if _most == 1 else 1.0)
		var across := _most * width + (_most - 1) * GAP
		for index in range(_most):
			var from := Vector2(index * (width + GAP) - across * 0.5, 36.0)
			var along := Vector2(width, -2.5)
			var share := 1.0 if index < _uses else (_filled if index == _uses else 0.0)
			InkKit.flick(self, from, from + along, 8.5 + 4.0 * _bloom, Color(InkKit.PAPER, 0.85 * _shown))
			InkKit.flick(self, from, from + along, 3.0, Color(InkKit.INK, 0.25 * _shown))
			if share > 0.03:
				var ink := InkKit.INK if share >= 1.0 else InkKit.SEAL
				InkKit.flick(self, from, from + along * share, 4.8 + 4.0 * _bloom, Color(ink, _shown))
		if _recovering:
			var words := "%s  Recover" % MatchHud.key_label("dodge") if _text == "" else "Recover in %s" % _text
			InkKit.text(self, Vector2(-120.0, 62.0), words, 17, false, 240.0, HORIZONTAL_ALIGNMENT_CENTER, InkKit.SEAL if _text == "" else InkKit.INK)


## Blows in a row, brushed large to the right of the fight: the count, what it has done, a word for how it is going and
## a stroke that dries as the time to land the next one runs out.
class ComboCounter extends Control:
	const RANKS: Array = [[3, "Flowing"], [6, "Fierce"], [10, "Relentless"], [15, "Unbroken"], [22, "Masterpiece"]]
	const LINGER: float = 1.1
	var fighter: Node3D
	var count: int = 0
	var damage: float = 0.0
	var _pop: float = 0.0
	var _rank_pop: float = 0.0
	var _left: float = 0.0
	var _over_for: float = 0.0

	func _init(who: Node3D) -> void:
		fighter = who
		set_anchors_preset(Control.PRESET_CENTER)
		offset_left = 250.0
		offset_right = 250.0
		offset_top = -70.0
		offset_bottom = -70.0
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	static func rank_of(hits: int) -> String:
		var word := ""
		for rank: Array in RANKS:
			if hits >= int(rank[0]):
				word = rank[1]
		return word

	func _process(delta: float) -> void:
		var now := HitFeel.string_of(fighter) if is_instance_valid(fighter) else 0
		if now > 0:
			if now != count:
				_pop = 1.0
				if rank_of(now) != rank_of(count) and now > count:
					_rank_pop = 1.0
			count = now
			damage = HitFeel.string_damage(fighter)
			_left = HitFeel.string_left(fighter)
			_over_for = 0.0
		elif count > 0:
			_left = 0.0
			_over_for += delta
			if _over_for > LINGER:
				count = 0
		_pop = maxf(_pop - delta * 6.0, 0.0)
		_rank_pop = maxf(_rank_pop - delta * 3.0, 0.0)
		visible = count >= 2
		if visible:
			queue_redraw()

	func _draw() -> void:
		var alpha := clampf((LINGER - _over_for) / 0.35, 0.0, 1.0)
		var red := count >= 10
		var ink := Color(InkKit.SEAL if red else InkKit.INK, alpha)
		var grown := minf(64.0 + count * 1.8, 100.0) * (1.0 + 0.3 * _pop)
		var digits := str(count)
		InkKit.text(self, Vector2(0.0, 0.0), digits, roundi(grown), true, -1.0, HORIZONTAL_ALIGNMENT_LEFT, ink)
		var wide := InkKit.title_font().get_string_size(digits, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(grown)).x
		InkKit.text(self, Vector2(wide + 12.0, -4.0), "hits", 24, true, -1.0, HORIZONTAL_ALIGNMENT_LEFT, Color(InkKit.INK, alpha))
		InkKit.flick(self, Vector2(0.0, 18.0), Vector2(150.0, 13.0), 9.0, Color(InkKit.PAPER, 0.85 * alpha))
		if _left > 0.03:
			InkKit.flick(self, Vector2(0.0, 18.0), Vector2(150.0 * _left, 18.0 - 5.0 * _left), 5.5, ink)
		InkKit.text(self, Vector2(0.0, 42.0), "%d damage" % roundi(damage), 18, false, -1.0, HORIZONTAL_ALIGNMENT_LEFT, Color(InkKit.INK, alpha))
		var word := rank_of(count)
		if word != "":
			InkKit.text(self, Vector2(0.0, 74.0), word, roundi(28.0 * (1.0 + 0.4 * _rank_pop)), true, -1.0, HORIZONTAL_ALIGNMENT_LEFT, ink)
