class_name ElementSelectScreen
extends Control
## Element select (panel select, D51, 2026-12-13): the owner's six-panel fighter artwork fills
## the screen, one slanted panel per fighter in the artwork's order (Air, Earth, Fire,
## Lightning, Shadow, Water). Each panel is its own focusable tile (ElementTile): the pick is
## lit, scaled up a little, outlined in its colour, slowly pushes into the art and shows its
## element's particles (PanelFx), with a shine sweep when picked; the rest are darkened; hover
## only brightens. Opening the screen rises the panels in one after another. A dark band along the bottom holds the pick's name, motto and description, the
## five ten-segment stats, the kit as a row of HUD-style ability tiles (name and description
## on hover or focus; the passive by default) and SELECT. BACK top-left. MainMenu still stages
## the 3D fighter underneath (hidden) so match setup opens on them.
##
## Art: assets/ui/select_panels/<id>.png, cut from `Concept Art/Character Select Panels.webp`
## by tools/slice_select_panels.py (PANEL_DIVIDERS here must match its DIVIDERS).

signal element_changed(index: int, celebrate: bool)
signal confirmed
signal back

const KIT_ORDER: Array[StringName] = [&"rmb", &"q", &"e", &"r", &"f", &"c", &"x"]
const KIT_KEYS: Array[String] = ["RMB", "Q", "E", "R", "F", "C", "X"]
## The five budget axes (D22): every fighter's stats sum to 30.
const STAT_NAMES: Array[String] = ["DAMAGE", "DURABILITY", "MOBILITY", "CONTROL", "RANGE"]
## Element indices (MatchSettings.ELEMENT_IDS) left to right on screen: the artwork's order.
const SCREEN_ORDER: Array[int] = [3, 2, 0, 4, 5, 1]
## Size of the source artwork in pixels; it is scaled to cover the screen.
const ART_SIZE: Vector2 = Vector2(1672.0, 941.0)
## Slanted borders between panels in the artwork: [x at y = 20, x at y = 920].
const PANEL_DIVIDERS: Array[Vector2] = [Vector2(383, 173), Vector2(641, 442), Vector2(909, 719), Vector2(1192, 1007), Vector2(1480, 1300)]
## Pixels trimmed from each side of a border (the slicer drops the dark divider line).
const PANEL_INSET: float = 3.0

var accent: Color = UiKit.CRIMSON
var selected: int = 0

var _tiles: Array[ElementTile] = []
var _art: Control
var _header: HBoxContainer
var _name: Label
var _motto: Label
var _motto_style: StyleBoxFlat
var _description: Label
var _stat_bars: Array[StatBar] = []
var _kit_row: HBoxContainer
var _kit_tiles: Array[KitTile] = []
var _ability_name: Label
var _ability_text: Label
var _select_button: PlateButton
var _back_button: PlateButton
## The band's text blocks, faded in fresh on each pick.
var _band_blocks: Array[Control] = []
var _band_tween: Tween

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art = Control.new()
	_art.set_anchors_preset(Control.PRESET_FULL_RECT)
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.clip_contents = true
	_art.resized.connect(_place_panels)
	add_child(_art)
	var backdrop := ColorRect.new()   # under the panels, for screens wider than the art
	backdrop.color = Color(0.03, 0.025, 0.04)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.add_child(backdrop)
	_tiles.resize(MatchSettings.ELEMENT_IDS.size())
	for slot in range(SCREEN_ORDER.size()):
		var index := SCREEN_ORDER[slot]
		var tile := ElementTile.new(index, slot)
		tile.focus_entered.connect(_on_tile_focus.bind(index))
		tile.pressed.connect(select.bind(index, true))
		_art.add_child(tile)
		_tiles[index] = tile
	_header = UiKit.header("Select your element", accent, 20)
	_header.position = Vector2(44, 34)
	add_child(_header)
	_build_band()
	_back_button = PlateButton.new("BACK", UiKit.CRIMSON, 15)
	_back_button.custom_minimum_size = Vector2(130, 34)
	_back_button.position = Vector2(30, 66)
	_back_button.pressed.connect(func() -> void: back.emit())
	add_child(_back_button)
	_wire_focus()
	visibility_changed.connect(_play_intro)

## Opening the screen: the panels rise into place one after another, the band fades in.
func _play_intro() -> void:
	if not is_visible_in_tree():
		return
	for slot in range(SCREEN_ORDER.size()):
		_tiles[SCREEN_ORDER[slot]].play_intro(0.05 * slot)
	_fade_band(0.35)

func _fade_band(duration: float) -> void:
	if not is_inside_tree():
		return
	if _band_tween != null:
		_band_tween.kill()
	_band_tween = create_tween().set_parallel(true)
	for block in _band_blocks:
		block.modulate.a = 0.0
		_band_tween.tween_property(block, "modulate:a", 1.0, duration).set_ease(Tween.EASE_OUT)

## Scales the artwork to cover the screen (centred) and lays each panel over its own slice.
func _place_panels() -> void:
	var scale_factor := maxf(_art.size.x / ART_SIZE.x, _art.size.y / ART_SIZE.y)
	var origin := (_art.size - ART_SIZE * scale_factor) * 0.5
	for tile in _tiles:
		tile.place(origin, scale_factor)

## Panel `slot`'s left (side -1) or right (side 1) border in artwork pixels at height `y`.
static func panel_border(slot: int, side: int, y: float) -> float:
	if side < 0 and slot == 0:
		return 0.0
	if side > 0 and slot == SCREEN_ORDER.size() - 1:
		return ART_SIZE.x
	var divider := PANEL_DIVIDERS[slot - 1 if side < 0 else slot]
	return divider.x + (divider.y - divider.x) * (y - 20.0) / 900.0 - side * PANEL_INSET

## The dark band along the bottom: who (name, motto, description), stats + SELECT, kit.
func _build_band() -> void:
	var band := BandShade.new()
	band.anchor_top = 1.0
	band.anchor_right = 1.0
	band.anchor_bottom = 1.0
	band.offset_top = -290
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(band)
	var who := VBoxContainer.new()
	who.add_theme_constant_override("separation", 6)
	who.anchor_top = 1.0
	who.anchor_bottom = 1.0
	who.offset_left = 44
	who.offset_right = 440
	who.offset_top = -214
	who.offset_bottom = -30
	who.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(who)
	_band_blocks.append(who)
	_name = UiKit.label("", 44, accent, 0)
	_name.add_theme_font_override("font", UiKit.title_font())
	_name.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_name.add_theme_constant_override("shadow_offset_x", 3)
	_name.add_theme_constant_override("shadow_offset_y", 3)
	who.add_child(_name)
	var motto_box := PanelContainer.new()
	motto_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	motto_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_motto_style = StyleBoxFlat.new()
	_motto_style.bg_color = Color(0, 0, 0, 0)
	_motto_style.border_width_left = 3
	_motto_style.content_margin_left = 10
	motto_box.add_theme_stylebox_override("panel", _motto_style)
	who.add_child(motto_box)
	_motto = UiKit.label("", 16, UiKit.TEXT, 0)
	_motto.add_theme_font_override("font", UiKit.display_font())
	motto_box.add_child(_motto)
	_description = UiKit.label("", 13, UiKit.TEXT_DIM, 0)
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.custom_minimum_size = Vector2(390, 0)
	who.add_child(_description)
	var middle := VBoxContainer.new()
	middle.add_theme_constant_override("separation", 5)
	middle.anchor_top = 1.0
	middle.anchor_bottom = 1.0
	middle.offset_left = 470
	middle.offset_right = 770
	middle.offset_top = -200
	middle.offset_bottom = -100
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(middle)
	for stat_name in STAT_NAMES:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var stat_label := UiKit.label(stat_name, 11, UiKit.TEXT_DIM, 0)
		stat_label.custom_minimum_size.x = 92
		row.add_child(stat_label)
		var bar := StatBar.new()
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(bar)
		middle.add_child(row)
		_stat_bars.append(bar)
	_select_button = PlateButton.new("SELECT", accent, 24, true)
	_select_button.anchor_top = 1.0
	_select_button.anchor_bottom = 1.0
	_select_button.offset_left = 470
	_select_button.offset_right = 770
	_select_button.offset_top = -82
	_select_button.offset_bottom = -32
	_select_button.pressed.connect(func() -> void: confirmed.emit())
	add_child(_select_button)
	var kit := VBoxContainer.new()
	kit.add_theme_constant_override("separation", 4)
	kit.anchor_top = 1.0
	kit.anchor_bottom = 1.0
	kit.offset_left = 800
	kit.offset_right = 1240
	kit.offset_top = -214
	kit.offset_bottom = -30
	kit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(kit)
	_band_blocks.append(kit)
	_kit_row = HBoxContainer.new()
	_kit_row.add_theme_constant_override("separation", 5)
	kit.add_child(_kit_row)
	_ability_name = UiKit.label("", 15, accent, 0)
	_ability_name.add_theme_font_override("font", UiKit.display_font())
	kit.add_child(_ability_name)
	_ability_text = UiKit.label("", 13, UiKit.TEXT_DIM, 0)
	_ability_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ability_text.custom_minimum_size = Vector2(430, 0)
	kit.add_child(_ability_text)

## Left/right walk the panels in screen order; down from any panel reaches SELECT.
func _wire_focus() -> void:
	ready.connect(func() -> void:
		for slot in range(SCREEN_ORDER.size()):
			var tile := _tiles[SCREEN_ORDER[slot]]
			tile.focus_neighbor_left = tile.get_path_to(_tiles[SCREEN_ORDER[slot - 1]] if slot > 0 else _back_button)
			tile.focus_neighbor_right = tile.get_path_to(_tiles[SCREEN_ORDER[slot + 1]] if slot < SCREEN_ORDER.size() - 1 else _select_button)
			tile.focus_neighbor_bottom = tile.get_path_to(_select_button)
		_select_button.focus_neighbor_top = _select_button.get_path_to(_tiles[selected])
		_select_button.focus_neighbor_left = _select_button.get_path_to(_tiles[SCREEN_ORDER[SCREEN_ORDER.size() - 1]])
		_back_button.focus_neighbor_right = _back_button.get_path_to(_tiles[SCREEN_ORDER[0]]))

func _on_tile_focus(index: int) -> void:
	if index != selected:
		select(index, false)

## Pick an element: stores it for the match, lights its panel, refills the band.
func select(index: int, celebrate: bool) -> void:
	selected = index
	MatchSettings.player_element = index
	var element := load("res://resources/elements/%s.tres" % MatchSettings.ELEMENT_IDS[index]) as ElementDefinition
	accent = UiKit.menu_accent(index)
	for tile_index in range(_tiles.size()):
		_tiles[tile_index].set_chosen(tile_index == index, celebrate)
	if _select_button.is_inside_tree():
		_select_button.focus_neighbor_top = _select_button.get_path_to(_tiles[index])
	(_header.get_child(0) as UiKit.Diamond).color = accent
	_header.get_child(0).queue_redraw()
	_name.text = element.display_name.to_upper()
	_name.add_theme_color_override("font_color", accent.lightened(0.2))
	_motto.text = element.motto
	_motto_style.border_color = accent
	_description.text = element.menu_description
	var stats := [element.stat_offense, element.stat_defense, element.stat_mobility, element.stat_control, element.stat_range]
	for stat_index in range(_stat_bars.size()):
		_stat_bars[stat_index].set_value(stats[stat_index] / 10.0, accent)
	for tile in _kit_tiles:
		tile.queue_free()
	_kit_tiles.clear()
	for slot in range(KIT_ORDER.size()):
		for ability in element.abilities:
			if ability.ability_id == KIT_ORDER[slot]:
				var kit_tile := KitTile.new(ability, KIT_KEYS[slot], accent, KIT_ORDER[slot] == &"x")
				kit_tile.mouse_entered.connect(_show_ability.bind(ability))
				kit_tile.focus_entered.connect(_show_ability.bind(ability))
				_kit_row.add_child(kit_tile)
				_kit_tiles.append(kit_tile)
	_ability_name.add_theme_color_override("font_color", accent.lightened(0.25))
	_ability_name.text = "PASSIVE  ·  %s" % element.passive_name.to_upper()
	_ability_text.text = element.passive_description
	_select_button.accent = accent
	if is_visible_in_tree() and not celebrate:
		_fade_band(0.22)
	element_changed.emit(index, celebrate)

func _show_ability(ability: AbilityDefinition) -> void:
	_ability_name.text = ability.display_name.to_upper()
	_ability_text.text = ability.description

func focus_selected() -> void:
	_tiles[selected].grab_focus()

## Number of element tiles (one per fighter).
func plate_count() -> int:
	return _tiles.size()

## The panel for element `index` (MatchSettings.ELEMENT_IDS order, not screen order).
func tile(index: int) -> ElementTile:
	return _tiles[index]

func kit_tiles() -> Array[KitTile]:
	return _kit_tiles


## Shared HUD tile look: a dark translucent rounded tile (as MatchHud.AbilitySlot).
static func tile_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.035, 0.05, 0.62)
	style.set_corner_radius_all(9)
	style.anti_aliasing = true
	return style


## The bottom band's shade: clear at the top, near-black at the bottom, so the art fades into it.
class BandShade extends Control:
	func _draw() -> void:
		var fade := Color(0.03, 0.025, 0.045, 0.0)
		var deep := Color(0.03, 0.025, 0.045, 0.9)
		var split := size.y * 0.3
		draw_polygon([Vector2.ZERO, Vector2(size.x, 0), Vector2(size.x, split), Vector2(0, split)], [fade, fade, deep, deep])
		draw_rect(Rect2(0, split, size.x, size.y - split), Color(deep, 0.95))


## One fighter's slanted panel of the artwork. Clicks and hover only count inside the slant
## (`_has_point`). Drawn through shaders/select_panel.gdshader: the pick is full brightness,
## drawn over its neighbours, scaled up a little, slowly pushes into the art, gets a shine
## sweep when picked and its element's particles (PanelFx); the others are darkened and hover
## or focus brightens them a little. `play_intro` rises the panel into place. The name sits on
## the panel in Cinzel. Focusable and clickable (`text` is the element name, for focus code
## and tests).
class ElementTile extends Button:
	const PANEL_SHADER: Shader = preload("res://shaders/select_panel.gdshader")
	## Height of the panel name, as a fraction of the artwork's height.
	const NAME_HEIGHT: float = 0.64
	const DIM: float = 0.46
	const LIT: float = 0.7
	## How far below its place a panel starts its intro (pixels) and how long it takes.
	const INTRO_DROP: float = 90.0
	const INTRO_TIME: float = 0.5
	const SHINE_TIME: float = 0.7
	var _index: int
	var _slot: int
	var _color: Color
	var _art: Texture2D
	var _material: ShaderMaterial
	## The art, drawn behind the tile's own outline and name through the panel shader.
	var _layer: Control
	var _fx: PanelFx
	var _x0: float = 0.0
	var _scale: float = 1.0
	var _home: Vector2 = Vector2.ZERO
	## The panel's outline in local (screen) coordinates.
	var _outline: PackedVector2Array = []
	var _chosen: bool = false
	var _hovered: bool = false
	var _time: float = 0.0
	var _glow: float = 0.0
	var _flash: float = 0.0
	var _shine: float = 2.0
	## Intro progress 0 → 1 (1 = in place), started after `_intro_delay`.
	var _intro: float = 1.0
	var _intro_delay: float = 0.0

	func _init(index: int, slot: int) -> void:
		_index = index
		_slot = slot
		_color = UiKit.menu_accent(index)
		_art = load("res://assets/ui/select_panels/%s.png" % MatchSettings.ELEMENT_IDS[index]) as Texture2D
		text = MatchSettings.ELEMENT_NAMES[index].to_upper()
		focus_mode = Control.FOCUS_ALL
		flat = true
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var empty := StyleBoxEmpty.new()
		for state in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
			add_theme_stylebox_override(state, empty)
		for color_name in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
			add_theme_color_override(color_name, Color.TRANSPARENT)
		_material = ShaderMaterial.new()
		_material.shader = PANEL_SHADER
		_material.set_shader_parameter("shine_color", _color.lerp(Color.WHITE, 0.6))
		_layer = Control.new()
		_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_layer.show_behind_parent = true
		_layer.material = _material
		_layer.draw.connect(func() -> void: _layer.draw_texture_rect(_art, Rect2(Vector2.ZERO, _layer.size), false))
		add_child(_layer)
		_fx = PanelFx.new(MatchSettings.ELEMENT_IDS[index], _color)
		add_child(_fx)
		# The panel's left edge in the artwork, as the slicer cropped it.
		_x0 = maxf(0.0, floorf(minf(ElementSelectScreen.panel_border(slot, -1, 0.0), ElementSelectScreen.panel_border(slot, -1, ElementSelectScreen.ART_SIZE.y))))
		pressed.connect(func() -> void: Sound.play(&"ui_click"))
		# Hover only brightens the panel: it never takes focus or changes the pick, so crossing
		# the screen on the way to SELECT keeps the fighter you clicked (owner, 2026-12-11).
		mouse_entered.connect(func() -> void:
			_hovered = true
			Sound.play(&"ui_hover", null, -6.0, 0.0))
		mouse_exited.connect(func() -> void: _hovered = false)

	## Sits the panel over its slice of the artwork drawn at `origin` and `scale_factor`.
	func place(origin: Vector2, scale_factor: float) -> void:
		_scale = scale_factor
		_home = origin + Vector2(_x0 * scale_factor, 0.0)
		position = _home
		size = Vector2(_art.get_width(), _art.get_height()) * scale_factor
		pivot_offset = Vector2(size.x * 0.5, size.y * 0.55)
		_layer.size = size
		_layer.queue_redraw()
		var height := ElementSelectScreen.ART_SIZE.y
		_outline = PackedVector2Array([
			Vector2(ElementSelectScreen.panel_border(_slot, -1, 0.0) - _x0, 0.0) * scale_factor,
			Vector2(ElementSelectScreen.panel_border(_slot, 1, 0.0) - _x0, 0.0) * scale_factor,
			Vector2(ElementSelectScreen.panel_border(_slot, 1, height) - _x0, height) * scale_factor,
			Vector2(ElementSelectScreen.panel_border(_slot, -1, height) - _x0, height) * scale_factor])
		_fx.set_area(_outline)
		queue_redraw()

	func _has_point(point: Vector2) -> bool:
		return _outline.size() == 4 and Geometry2D.is_point_in_polygon(point, _outline)

	func set_chosen(on: bool, celebrate: bool = false) -> void:
		var newly := on and not _chosen
		_chosen = on
		_fx.active = on
		if on and get_parent() != null:
			get_parent().move_child(self, -1)   # drawn over its neighbours, still under the band
		if newly or (on and celebrate):
			_shine = 0.0
		if on and celebrate:
			_flash = 1.0
			_fx.burst(46)
		elif newly:
			_fx.burst(18)
		queue_redraw()

	func is_chosen() -> bool:
		return _chosen

	## Rises the panel into place after `delay` seconds (the screen opening).
	func play_intro(delay: float) -> void:
		_intro = 0.0
		_intro_delay = delay

	func _process(delta: float) -> void:
		_time += delta
		var target := 1.0 if _chosen else (0.4 if (_hovered or has_focus()) else 0.0)
		_glow = move_toward(_glow, target, delta * 4.0)
		_flash = move_toward(_flash, 0.0, delta * 2.2)
		_shine = minf(_shine + delta / SHINE_TIME, 2.0)
		if _intro < 1.0:
			_intro_delay -= delta
			if _intro_delay <= 0.0:
				_intro = minf(_intro + delta / INTRO_TIME, 1.0)
		var rise := 1.0 - pow(1.0 - _intro, 3.0)   # ease out
		var lit := clampf((_glow - 0.4) / 0.6, 0.0, 1.0)
		position = _home + Vector2(0.0, INTRO_DROP * (1.0 - rise) * (1.0 if _slot % 2 == 0 else -1.0))
		scale = Vector2.ONE * (1.0 + 0.03 * lit + 0.035 * _flash)
		# Dim → hover → lit; the pick also breathes slowly into the art.
		var brightness := lerpf(DIM, LIT, clampf(_glow / 0.4, 0.0, 1.0))
		brightness = lerpf(brightness, 1.0, lit) + 0.4 * _flash + _fx.flicker
		_material.set_shader_parameter("brightness", brightness)
		modulate.a = rise
		_material.set_shader_parameter("zoom", 1.0 + lit * (0.035 + 0.012 * sin(_time * 0.45)))
		_material.set_shader_parameter("pan", Vector2(0.006 * sin(_time * 0.31), 0.004 * cos(_time * 0.23)) * lit)
		_material.set_shader_parameter("shine", lerpf(-0.3, 1.3, _shine))
		_material.set_shader_parameter("shine_strength", 0.55 if _shine < 1.0 else 0.0)
		queue_redraw()

	func _draw() -> void:
		if _art == null or _outline.is_empty():
			return
		var closed := PackedVector2Array(_outline)
		closed.append(_outline[0])
		var lit := clampf((_glow - 0.4) / 0.6, 0.0, 1.0)
		if _chosen:
			var pulse := 0.5 + 0.5 * sin(_time * 3.0)
			draw_polyline(closed, Color(_color.lightened(0.2), (0.16 + 0.1 * pulse) * lit), 12.0, true)
			draw_polyline(closed, Color(_color.lightened(0.45), 0.9 * lit), 2.5, true)
		else:
			draw_polyline(closed, Color(0, 0, 0, 0.85), 3.0, true)
		# Name on the panel, centred on the slant at NAME_HEIGHT.
		var height := ElementSelectScreen.ART_SIZE.y
		var y := height * NAME_HEIGHT
		var centre_x := ((ElementSelectScreen.panel_border(_slot, -1, y) + ElementSelectScreen.panel_border(_slot, 1, y)) * 0.5 - _x0) * _scale
		var font := UiKit.title_font()
		var font_size := int(lerpf(18.0, 24.0, _glow))
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var at := Vector2(centre_x - width * 0.5, y * _scale)
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 6, Color(0, 0, 0, 0.8))
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(1, 1, 1, 0.55 + 0.45 * _glow).lerp(_color.lightened(0.55), _glow * 0.5))
		if _chosen:
			draw_colored_polygon(MatchHud.diamond(Vector2(centre_x, at.y + 14.0), Vector2(4.0, 5.0)), Color(_color.lightened(0.35), lit))


## A panel's element effects, drawn additively over its art while it is the pick: Fire embers
## rising, Water bubbles and droplets, Earth dust and rock chips, Air wind streaks, Lightning
## sparks with an occasional forked arc that flickers the panel (`flicker`), Shadow wisps.
## `burst` throws a handful at once (picking, showing off). Particles spawn inside the slant.
class PanelFx extends Control:
	## Particles per second while active.
	const RATE: float = 34.0
	const MAX_PARTICLES: int = 160
	var active: bool = false
	## Extra panel brightness from a lightning arc (read by the tile).
	var flicker: float = 0.0
	var _element: StringName
	var _color: Color
	var _area: PackedVector2Array = []
	var _bounds: Rect2 = Rect2()
	var _particles: Array[Dictionary] = []
	var _spawn: float = 0.0
	var _arc: PackedVector2Array = []
	var _arc_life: float = 0.0
	var _arc_wait: float = 1.0

	func _init(element: StringName, color: Color) -> void:
		_element = element
		_color = color
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var blend := CanvasItemMaterial.new()
		blend.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = blend

	func set_area(outline: PackedVector2Array) -> void:
		_area = outline
		_bounds = Rect2(outline[0], Vector2.ZERO)
		for point in outline:
			_bounds = _bounds.expand(point)
		size = _bounds.end

	func burst(count: int) -> void:
		for i in range(count):
			_add(true)

	func _random_point() -> Vector2:
		for attempt in range(12):
			var point := Vector2(randf_range(_bounds.position.x, _bounds.end.x), randf_range(_bounds.position.y, _bounds.end.y))
			if Geometry2D.is_point_in_polygon(point, _area):
				return point
		return _bounds.get_center()

	func _add(burst_kick: bool) -> void:
		if _area.is_empty() or _particles.size() >= MAX_PARTICLES:
			return
		var h := _bounds.size.y
		var at := _random_point()
		var velocity := Vector2.ZERO
		var life := randf_range(1.2, 2.6)
		var radius := randf_range(1.5, 3.5) * h / 720.0
		match _element:
			&"fire":
				at.y = lerpf(h * 0.55, h, randf())
				velocity = Vector2(randf_range(-12, 12), randf_range(-90, -45)) * h / 720.0
			&"water":
				velocity = Vector2(randf_range(-6, 6), randf_range(-40, -18)) * h / 720.0
				radius *= 1.4
			&"earth":
				velocity = Vector2(randf_range(-10, 10), randf_range(-30, -8)) * h / 720.0
				life = randf_range(1.6, 3.0)
			&"air":
				velocity = Vector2(randf_range(120, 220), randf_range(-30, 10)) * h / 720.0
				life = randf_range(0.5, 1.0)
			&"lightning":
				velocity = Vector2(randf_range(-60, 60), randf_range(-60, 60)) * h / 720.0
				life = randf_range(0.15, 0.45)
				radius *= 0.8
			_:
				at.y = lerpf(h * 0.4, h, randf())
				velocity = Vector2(randf_range(-10, 10), randf_range(-35, -15)) * h / 720.0
				radius *= 3.0
				life = randf_range(1.6, 3.0)
		if burst_kick:
			velocity *= 1.8
		_particles.append({"p": at, "v": velocity, "life": life, "age": 0.0, "r": radius, "seed": randf() * TAU})

	func _process(delta: float) -> void:
		if active:
			_spawn += delta * RATE
			while _spawn >= 1.0:
				_spawn -= 1.0
				_add(false)
			if _element == &"lightning":
				_arc_wait -= delta
				if _arc_wait <= 0.0:
					_arc_wait = randf_range(0.7, 1.8)
					_make_arc()
		_arc_life = maxf(_arc_life - delta, 0.0)
		flicker = 0.35 * (_arc_life / 0.14) if _arc_life > 0.0 else 0.0
		var alive: Array[Dictionary] = []
		for particle in _particles:
			particle.age += delta
			if particle.age >= particle.life:
				continue
			var wobble := sin(particle.age * 3.0 + particle.seed)
			if _element == &"fire" or _element == &"shadow":
				particle.v.x += wobble * 18.0 * delta
			particle.p += particle.v * delta
			alive.append(particle)
		_particles = alive
		if active or not _particles.is_empty() or _arc_life > 0.0:
			queue_redraw()

	## A forked bolt from the top of the panel down through it.
	func _make_arc() -> void:
		_arc = PackedVector2Array()
		var point := _random_point()
		point.y = _bounds.position.y + _bounds.size.y * 0.05
		var step := _bounds.size.y * 0.07
		for i in range(9):
			_arc.append(point)
			point += Vector2(randf_range(-0.6, 0.6) * step, step)
		_arc_life = 0.14

	func _draw() -> void:
		var light := _color.lerp(Color.WHITE, 0.45)
		for particle in _particles:
			var t: float = particle.age / particle.life
			var fade := sin(t * PI)
			var p: Vector2 = particle.p
			var r: float = particle.r
			match _element:
				&"fire":
					var ember := Color(1.0, 0.55 + 0.35 * (1.0 - t), 0.15, fade)
					draw_circle(p, r * 2.4, Color(ember, fade * 0.18))
					draw_circle(p, r, ember)
				&"water":
					draw_arc(p, r * 1.6, 0.0, TAU, 12, Color(0.6, 0.85, 1.0, fade * 0.7), maxf(1.0, r * 0.4), true)
					draw_circle(p - Vector2(r * 0.5, r * 0.5), r * 0.35, Color(1, 1, 1, fade * 0.6))
				&"earth":
					var chip := PackedVector2Array([p + Vector2(-r, 0).rotated(particle.seed), p + Vector2(0, -r * 1.3).rotated(particle.seed), p + Vector2(r * 1.1, r * 0.4).rotated(particle.seed)])
					draw_colored_polygon(chip, Color(0.95, 0.75, 0.4, fade * 0.75))
					draw_circle(p + Vector2(r * 3.0, r), r * 0.5, Color(0.9, 0.8, 0.6, fade * 0.35))
				&"air":
					var tail: Vector2 = particle.v.normalized() * r * 14.0
					draw_line(p - tail, p, Color(0.9, 0.97, 1.0, fade * 0.55), maxf(1.0, r * 0.6), true)
				&"lightning":
					var spark := Color(1.0, 0.95, 0.55, fade)
					draw_line(p, p - particle.v.normalized() * r * 5.0, spark, maxf(1.0, r * 0.7), true)
					draw_circle(p, r * 2.0, Color(spark, fade * 0.25))
				_:
					draw_circle(p, r, Color(light.r * 0.6, light.g * 0.35, light.b, fade * 0.22))
					draw_circle(p, r * 0.45, Color(light, fade * 0.35))
		if _arc_life > 0.0 and _arc.size() > 1:
			var strength := _arc_life / 0.14
			draw_polyline(_arc, Color(1.0, 0.95, 0.6, 0.35 * strength), 9.0, true)
			draw_polyline(_arc, Color(1, 1, 1, strength), 2.5, true)


## One move in the kit row, drawn like the HUD's ability tile: icon on a dark rounded tile, an
## accent bar, the key underneath; the ultimate's tile carries a small diamond. Hover or focus
## shows its name and description in the panel.
class KitTile extends Control:
	const SIZE: float = 42.0
	var _icon: Texture2D
	var _glyph: StringName
	var _key: String
	var _color: Color
	var _ultimate: bool
	var _style: StyleBoxFlat

	func _init(ability: AbilityDefinition, key: String, color: Color, ultimate: bool) -> void:
		_icon = UiKit.icon_for(ability)
		_glyph = UiKit.glyph_for(ability)
		_key = key
		_color = color
		_ultimate = ultimate
		tooltip_text = ""
		focus_mode = Control.FOCUS_ALL
		mouse_filter = Control.MOUSE_FILTER_STOP
		custom_minimum_size = Vector2(SIZE + 2.0, SIZE + 18.0)
		_style = ElementSelectScreen.tile_style()
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func _draw() -> void:
		var lit := has_focus() or get_global_rect().has_point(get_global_mouse_position())
		var box := Rect2(Vector2(1.0, 6.0), Vector2(SIZE, SIZE))
		_style.bg_color = Color(0.035, 0.035, 0.05, 0.75 if lit else 0.58)
		draw_style_box(_style, box)
		if _icon != null:
			draw_texture_rect(_icon, box.grow(-5.0), false)
		else:
			UiKit.draw_glyph(self, _glyph, box.get_center(), SIZE * 0.3, _color.lightened(0.15))
		draw_rect(Rect2(box.position + Vector2(7.0, SIZE - 4.0), Vector2(SIZE - 14.0, 2.0)), Color(_color.lightened(0.15), 1.0 if lit else 0.55))
		if _ultimate:
			draw_colored_polygon(MatchHud.diamond(Vector2(box.get_center().x, 2.0), Vector2(3.0, 4.0)), _color.lightened(0.3))
		MatchHud.text(self, Vector2(0.0, SIZE + 18.0), _key, 11, _color.lightened(0.4) if lit else UiKit.TEXT_DIM, SIZE + 2.0, HORIZONTAL_ALIGNMENT_CENTER)


class StatBar extends Control:
	var _value: float = 0.0
	var _color: Color = UiKit.CRIMSON

	func _init() -> void:
		custom_minimum_size = Vector2(160, 10)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_value(value: float, color: Color) -> void:
		_color = color
		create_tween().tween_property(self, "_value", clampf(value, 0.0, 1.0), 0.25).set_ease(Tween.EASE_OUT)

	func _process(_delta: float) -> void:
		queue_redraw()

	## Ten thin segments (stats are 1-10), lit in the element's accent.
	func _draw() -> void:
		var gap := 3.0
		var segment := (size.x - gap * 9.0) / 10.0
		for index in range(10):
			var lit := float(index) < _value * 10.0 - 0.01
			var rect := Rect2(index * (segment + gap), size.y * 0.25, segment, size.y * 0.5)
			draw_rect(rect, _color.lightened(0.1) if lit else Color(1, 1, 1, 0.08))
