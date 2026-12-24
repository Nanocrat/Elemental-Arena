class_name ElementSelectScreen
extends InkScreen
## Choosing a fighter: the fighter inside a circle of their pigment (SplashArt), who they are on
## the left, their moves and strengths on the right, and a row of seals along the foot, one per
## element (it fits a dozen and more). Click a seal, or walk the row with keys or pad, to pick;
## the mouse passing over changes nothing. Hovering or focusing a move explains it. Four drops of
## colour under the description recolour the fighter. Clicking the fighter emits `stage_clicked`.

signal element_changed(index: int, celebrate: bool)
signal palette_changed(colour: int)
signal confirmed
signal back
signal stage_clicked

const KIT_ORDER: Array[StringName] = [&"rmb", &"q", &"e", &"r", &"f", &"c", &"x"]
const KIT_ACTIONS: Array[String] = ["secondary", "special_ability", "ability_e", "ability_r", "ability_f", "ability_c", "ultimate"]
## The five budget axes (D22): every fighter's stats sum to 30.
const STAT_NAMES: Array[String] = ["Damage", "Durability", "Mobility", "Control", "Range"]
const COLUMN: float = 320.0
const NAME_SIZE: int = 104
const GROUND: float = 124.0

var accent: Color = InkKit.INK
var selected: int = 0

var _tiles: Array[ElementSeal] = []
var _splash: SplashArt
var _name: InkText
var _motto: Label
var _wip: Label
var _description: Label
var _swatches: Array[Swatch] = []
var _stats: Array[InkBar] = []
var _stat_values: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
var _stat_tween: Tween
var _kit_rows: Array[KitRow] = []
var _kit_box: Control
var _ability_name: Label
var _ability_text: Label
var _ground: InkBar
var _row: Control
var _begin: SealButton
var _back_button: PlateButton
var _side: Array = []

func _init() -> void:
	super()
	_splash = SplashArt.new()
	_splash.clicked.connect(func() -> void:
		_splash.show_element(selected, true, MatchSettings.player_palette)
		stage_clicked.emit())
	add_child(_splash)
	_back_button = PlateButton.new("Back", 18)
	_back_button.title = false
	_back_button.pressed.connect(func() -> void: back.emit())
	put(_back_button, Rect2(48, 26, 90, 34))
	_build_left()
	_build_right()
	_ground = put_ground(GROUND)
	_build_seals()
	_begin = SealButton.new("Begin", 27)
	_begin.pressed.connect(func() -> void: confirmed.emit())
	put(_begin, Rect2(-148, -112, 88, 88), Vector2.ONE)
	ready.connect(_wire_focus)

func _build_left() -> void:
	_name = InkText.new(true, NAME_SIZE)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	put(_name, Rect2(62, 66, 440, 128))
	_motto = InkKit.label("", 21)
	put(_motto, Rect2(66, 200, COLUMN, 30))
	_description = InkKit.paragraph("", 16, COLUMN)
	put(_description, Rect2(66, 240, COLUMN, 100))
	_wip = InkKit.label("Work in progress", 15, false, InkKit.SEAL)
	put(_wip, Rect2(66, 176, COLUMN, 24))
	var drops := HBoxContainer.new()
	drops.add_theme_constant_override("separation", 6)
	for colour in range(4):
		var swatch := Swatch.new(colour)
		swatch.pressed.connect(set_palette.bind(colour))
		drops.add_child(swatch)
		_swatches.append(swatch)
	put(drops, Rect2(60, 356, COLUMN, 44))
	_ability_name = InkKit.label("", 22, true)
	put(_ability_name, Rect2(66, 420, COLUMN, 30))
	_ability_text = InkKit.paragraph("", 13, COLUMN + 30.0)
	_ability_text.add_theme_constant_override("line_spacing", 1)
	put(_ability_text, Rect2(66, 451, COLUMN + 16.0, 130))
	_side = [_motto, _description, drops, _ability_name, _ability_text]

func _build_right() -> void:
	_kit_box = Control.new()
	put(_kit_box, Rect2(-306, 40, 262, 7 * KitRow.TALL), Vector2(1.0, 0.0))
	for index in range(STAT_NAMES.size()):
		var y := 384.0 + index * 30.0
		var caption := InkKit.label(STAT_NAMES[index], 16)
		put(caption, Rect2(-300, y, 100, 24), Vector2(1.0, 0.0))
		var bar := InkBar.new()
		bar.track = 0.0
		bar.wet = 0.35
		bar.stroke_seed = index + 3
		put(bar, Rect2(-198, y + 4.0, 150, 17), Vector2(1.0, 0.0))
		_stats.append(bar)

func _build_seals() -> void:
	_row = Control.new()
	put(_row, Rect2(48, -112, 0, 104), Vector2(0.0, 1.0))
	_row.anchor_right = 1.0
	_row.offset_right = -190.0
	for index in range(MatchSettings.ELEMENT_IDS.size()):
		var tile := ElementSeal.new(index)
		tile.focus_entered.connect(_on_tile_focus.bind(index))
		tile.pressed.connect(select.bind(index, true))
		_row.add_child(tile)
		_tiles.append(tile)
	_row.resized.connect(_space_seals)

## The seals share the row: wide apart while they are few, closer as fighters are added.
func _space_seals() -> void:
	var apart := minf(_row.size.x / _tiles.size(), 134.0)
	for index in range(_tiles.size()):
		_tiles[index].size = Vector2(minf(apart, ElementSeal.WIDE), 104.0)
		_tiles[index].position = Vector2(index * apart, 0.0)
		InkMotion.moved(_tiles[index])

func _wire_focus() -> void:
	for index in range(_tiles.size()):
		var tile := _tiles[index]
		tile.focus_neighbor_left = tile.get_path_to(_tiles[index - 1] if index > 0 else _back_button)
		tile.focus_neighbor_right = tile.get_path_to(_tiles[index + 1] if index < _tiles.size() - 1 else _begin)
		tile.focus_neighbor_bottom = tile.get_path_to(_begin)
		tile.focus_neighbor_top = tile.get_path_to(_swatches[0])
	_begin.focus_neighbor_left = _begin.get_path_to(_tiles[_tiles.size() - 1])
	_back_button.focus_neighbor_right = _back_button.get_path_to(_tiles[0])
	for swatch in _swatches:
		swatch.focus_neighbor_bottom = swatch.get_path_to(_tiles[0])

func _arrive() -> void:
	_splash.replay()
	_name.write(0.5, 0.08)
	InkMotion.arrive(_back_button, 0.0)
	InkMotion.arrive_all(_side, 0.12)
	InkMotion.arrive_all(_kit_rows, 0.10, Vector2(26.0, 0.0))
	paint(_ground, 0.8)
	InkMotion.arrive_all(_tiles, 0.15, Vector2(0.0, 30.0))
	InkMotion.arrive(_begin, 0.45, Vector2(0.0, 30.0))
	_paint_stats()

func _on_tile_focus(index: int) -> void:
	if index != selected:
		select(index, false)

## Pick an element: stores it for the match and repaints the sheet.
func select(index: int, celebrate: bool) -> void:
	var changed := index != selected or _name.text.is_empty()
	selected = index
	MatchSettings.player_element = index
	var element := load("res://resources/elements/%s.tres" % MatchSettings.ELEMENT_IDS[index]) as ElementDefinition
	accent = InkKit.pigment(element.element_id)
	for tile_index in range(_tiles.size()):
		_tiles[tile_index].set_chosen(tile_index == index)
	var size_now := NAME_SIZE
	while size_now > 50 and InkKit.title_font().get_string_size(element.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, size_now).x > 370.0:
		size_now -= 2
	_name.say(element.display_name, size_now, InkKit.INK)
	_motto.text = element.motto
	_description.text = element.menu_description
	_wip.visible = element.work_in_progress
	if changed:
		_fill_kit(element)
	_explain(element.passive_name, element.passive_description)
	_stat_values = [element.stat_offense / 10.0, element.stat_defense / 10.0, element.stat_mobility / 10.0, element.stat_control / 10.0, element.stat_range / 10.0]
	var colours := element.alt_palettes.size() + 1
	if MatchSettings.player_palette >= colours:
		MatchSettings.player_palette = 0
	for swatch in _swatches:
		swatch.visible = swatch.colour < colours
		swatch.set_colours(element)
		swatch.set_chosen(swatch.colour == MatchSettings.player_palette)
	_splash.show_element(index, celebrate, MatchSettings.player_palette)
	if changed and is_open:
		_name.write(0.38)
		InkMotion.arrive_all(_side, 0.05, Vector2(-14.0, 0.0))
		InkMotion.arrive_all(_kit_rows, 0.05, Vector2(16.0, 0.0))
		_paint_stats()
	element_changed.emit(index, celebrate)

func _fill_kit(element: ElementDefinition) -> void:
	for row in _kit_rows:
		row.queue_free()
	_kit_rows.clear()
	for slot in range(KIT_ORDER.size()):
		for ability in element.abilities:
			if ability.ability_id == KIT_ORDER[slot] and ability.form.is_empty():
				var row := KitRow.new(ability, MatchHud.key_label(KIT_ACTIONS[slot]), accent)
				row.position = Vector2(0.0, _kit_rows.size() * KitRow.TALL)
				row.size = Vector2(262.0, KitRow.TALL)
				row.mouse_entered.connect(_explain.bind(ability.display_name, ability.description))
				row.mouse_exited.connect(_explain.bind(element.passive_name, element.passive_description))
				row.focus_entered.connect(_explain.bind(ability.display_name, ability.description))
				_kit_box.add_child(row)
				_kit_rows.append(row)

func _explain(title: String, body: String) -> void:
	_ability_name.text = title
	_ability_text.text = body

func _paint_stats() -> void:
	if _stat_tween != null:
		_stat_tween.kill()
	_stat_tween = create_tween().set_ignore_time_scale(true)
	var goal := _stat_values.duplicate()
	var color := accent
	var show := func(f: float) -> void:
		for index in range(_stats.size()):
			_stats[index].show_values(float(goal[index]) * clampf(f * 1.6 - index * 0.12, 0.0, 1.0), 0.0, 0.0, color)
	show.call(0.0)
	_stat_tween.tween_method(show, 0.0, 1.0, 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).set_delay(0.1)

## Pick colour `colour` of the current fighter: stored for the match.
func set_palette(colour: int) -> void:
	MatchSettings.player_palette = colour
	for swatch in _swatches:
		swatch.set_chosen(swatch.colour == colour)
	_splash.show_element(selected, false, colour)
	palette_changed.emit(colour)

func swatches() -> Array[Swatch]:
	return _swatches

func focus_selected() -> void:
	_tiles[selected].grab_focus()

## Number of element seals (one per fighter).
func plate_count() -> int:
	return _tiles.size()

func tile(index: int) -> ElementSeal:
	return _tiles[index]

func kit_tiles() -> Array[KitRow]:
	return _kit_rows

func splash() -> SplashArt:
	return _splash


## One element: its seal, and its name under it. The pick is stamped in its pigment and stands
## taller; the others wait in plain ink.
class ElementSeal extends Button:
	const WIDE: float = 96.0
	const EDGE: float = 50.0
	var _id: StringName
	var _chosen: bool = false
	var _lit: float = 0.0
	var _hint: float = 0.0
	var _stamp: float = 0.0

	func _init(index: int) -> void:
		_id = MatchSettings.ELEMENT_IDS[index]
		text = MatchSettings.ELEMENT_NAMES[index]
		clip_text = true
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		PlateButton.silence(self)
		pressed.connect(func() -> void: Sound.play(&"ui_click"))
		mouse_entered.connect(func() -> void: Sound.play(&"ui_hover", null, -6.0, 0.0))

	func set_chosen(on: bool) -> void:
		if on and not _chosen:
			_stamp = 1.0
		_chosen = on
		queue_redraw()

	func is_chosen() -> bool:
		return _chosen

	func _process(delta: float) -> void:
		var before := [_lit, _hint, _stamp]
		_lit = move_toward(_lit, 1.0 if _chosen else 0.0, delta * 8.0)
		_hint = move_toward(_hint, 1.0 if (is_hovered() or has_focus()) and not _chosen else 0.0, delta * 8.0)
		_stamp = move_toward(_stamp, 0.0, delta * 5.0)
		if before != [_lit, _hint, _stamp]:
			queue_redraw()

	func _draw() -> void:
		var edge := EDGE + 8.0 * _lit + 4.0 * _hint + 16.0 * _stamp * _stamp
		var middle := Vector2(size.x * 0.5, 40.0 - 3.0 * _lit - 3.0 * _hint)
		var box := Rect2(middle - Vector2.ONE * edge * 0.5, Vector2.ONE * edge)
		InkKit.draw_seal(self, box, _id, InkKit.INK.lerp(InkKit.pigment(_id), maxf(_lit, _hint * 0.55)))
		var shown := 17 if _chosen else 15
		draw_string(InkKit.body_font(), Vector2(0.0, 90.0), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, shown, Color(InkKit.INK, 0.72 + 0.28 * maxf(_lit, _hint)))
		if _lit > 0.0:
			var half := (InkKit.body_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, shown).x * 0.5 + 6.0) * _lit
			InkKit.flick(self, Vector2(middle.x - half, 97.0), Vector2(middle.x + half, 96.0), 5.0, InkKit.pigment(_id), 1.0)


## A drop of one of the fighter's colours, split between its two strongest hues.
class Swatch extends Button:
	const RADIUS: float = 13.0
	var colour: int
	var _main: Color = Color.GRAY
	var _second: Color = Color.DIM_GRAY
	var _chosen: bool = false
	var _lit: float = 0.0

	func _init(index: int) -> void:
		colour = index
		text = "Colour %d" % (index + 1)
		clip_text = true
		custom_minimum_size = Vector2(42.0, 42.0)
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		PlateButton.silence(self)
		pressed.connect(func() -> void: Sound.play(&"ui_click"))

	## The two most vivid colours of this palette (the pigment and its shade for colour 0).
	func set_colours(element: ElementDefinition) -> void:
		if colour == 0 or colour > element.alt_palettes.size():
			_main = InkKit.pigment(element.element_id)
			_second = _main.darkened(0.45)
		else:
			var vivid: Array = element.alt_palettes[colour - 1].values()
			vivid.sort_custom(func(a: Color, b: Color) -> bool: return a.s * a.v > b.s * b.v)
			_main = vivid[0]
			_second = vivid[mini(1, vivid.size() - 1)]
		queue_redraw()

	func set_chosen(on: bool) -> void:
		_chosen = on
		queue_redraw()

	func is_chosen() -> bool:
		return _chosen

	func _process(delta: float) -> void:
		var target := 1.0 if _chosen else (0.5 if has_focus() or is_hovered() else 0.0)
		if not is_equal_approx(_lit, target):
			_lit = move_toward(_lit, target, delta * 7.0)
			queue_redraw()

	func _draw() -> void:
		var middle := size * 0.5
		var radius := RADIUS + 2.0 * _lit
		draw_circle(middle, radius, _second, true, -1.0, true)
		var half := PackedVector2Array()
		for step in range(17):
			half.append(middle + Vector2.from_angle(PI * 0.75 + PI * step / 16.0) * radius)
		draw_colored_polygon(half, _main)
		if _lit > 0.0:
			draw_arc(middle, radius + 4.0, -2.2, -2.2 + TAU * 0.93 * _lit, 40, InkKit.INK, 2.6, true)
		if has_focus():
			draw_arc(middle, radius + 4.0, 0.0, TAU, 40, InkKit.INK, 2.6, true)


## One move: its blot of ink with the icon left in paper, its key and its name.
class KitRow extends Button:
	const TALL: float = 46.0
	const BLOT: float = 38.0
	var _key: String
	var _accent: Color
	var _glyph: StringName
	var _drawn_icon: bool
	var _lit: float = 0.0
	var _brush: ShaderMaterial = ShaderMaterial.new()

	func _init(ability: AbilityDefinition, key: String, color: Color) -> void:
		text = ability.display_name
		_key = key
		_accent = color
		_glyph = UiKit.glyph_for(ability)
		clip_text = true
		focus_mode = Control.FOCUS_ALL
		PlateButton.silence(self)
		var icon := UiKit.icon_for(ability)
		_drawn_icon = icon == null
		_brush.shader = InkSlot.SHADER
		_brush.set_shader_parameter("size_px", BLOT)
		_brush.set_shader_parameter("bleed_px", 6.0)
		_brush.set_shader_parameter("stroke_seed", float(absi(hash(text)) % 50))
		_brush.set_shader_parameter("icon", icon)
		_brush.set_shader_parameter("has_icon", icon != null)
		_brush.set_shader_parameter("pigment", color)
		var blot := ColorRect.new()
		blot.material = _brush
		blot.position = Vector2(-6.0, TALL * 0.5 - BLOT * 0.5 - 6.0)
		blot.size = Vector2.ONE * (BLOT + 12.0)
		blot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		blot.show_behind_parent = true
		add_child(blot)

	func _process(delta: float) -> void:
		var target := 1.0 if has_focus() or is_hovered() else 0.0
		if not is_equal_approx(_lit, target):
			_lit = move_toward(_lit, target, delta * 8.0)
			_brush.set_shader_parameter("swell", _lit * 0.6)
			queue_redraw()

	func _draw() -> void:
		if _drawn_icon:
			UiKit.draw_glyph(self, _glyph, Vector2(BLOT * 0.5, TALL * 0.5), BLOT * 0.26, InkKit.PAPER)
		var base := TALL * 0.5 + 6.0
		draw_string(InkKit.body_font(), Vector2(50.0, base), _key, HORIZONTAL_ALIGNMENT_LEFT, 48.0, 14, Color(InkKit.INK, 0.7))
		var x := 98.0 + 3.0 * _lit
		if _lit > 0.0:
			var reach := InkKit.body_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x * _lit
			InkKit.flick(self, Vector2(x - 2.0, base + 7.0), Vector2(x + reach + 4.0, base + 6.0), 6.0, _accent, 1.0)
		draw_string(InkKit.body_font(), Vector2(x, base), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, InkKit.INK)
