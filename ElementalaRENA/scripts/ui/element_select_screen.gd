class_name ElementSelectScreen
extends Control
## Element select (Layout A splash, 2026-12-13): the chosen fighter's 2D splash art fills the
## screen behind everything (SplashArt: painted accent backdrop, inked fighter, name plate).
## Six portrait cards along the bottom (the fighter's art on an accent gradient, the name, an
## accent bar and a small diamond that light up for the pick); a detail panel (name, motto,
## description, five ten-segment stats, the kit as a row of HUD-style ability tiles whose name
## and description show on hover or focus); a COLOUR row of swatches above SELECT (the fighter's
## alternate colours, owner 2026-12-19: the splash, cards and 3D fighter follow); SELECT and BACK. Clicking the fighter emits
## `stage_clicked` (they show off). MainMenu still stages the 3D fighter underneath for the
## match setup screen.

signal element_changed(index: int, celebrate: bool)
signal palette_changed(colour: int)
signal confirmed
signal back
signal stage_clicked

const KIT_ORDER: Array[StringName] = [&"rmb", &"q", &"e", &"r", &"f", &"c", &"x"]
const KIT_KEYS: Array[String] = ["RMB", "Q", "E", "R", "F", "C", "X"]
## The five budget axes (D22): every fighter's stats sum to 30.
const STAT_NAMES: Array[String] = ["DAMAGE", "DURABILITY", "MOBILITY", "CONTROL", "RANGE"]

var accent: Color = UiKit.CRIMSON
var selected: int = 0

var _tiles: Array[ElementTile] = []
var _splash: SplashArt
var _header: HBoxContainer
var _panel: PanelContainer
var _emblem: MainMenu.EmblemIcon
var _emblem_holder: Control
var _name: Label
var _motto: Label
## WORK IN PROGRESS badge beside the name (ElementDefinition.work_in_progress).
var _wip_badge: PanelContainer
var _rule: ColorRect
var _description: Label
var _stat_bars: Array[StatBar] = []
var _kit_row: HBoxContainer
var _kit_tiles: Array[KitTile] = []
var _ability_name: Label
var _ability_text: Label
var _select_button: PlateButton
var _back_button: PlateButton
var _swatches: Array[Swatch] = []

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_splash = SplashArt.new()
	_splash.clicked.connect(func() -> void:
		_splash.show_element(selected, true)
		stage_clicked.emit())
	add_child(_splash)
	_header = UiKit.header("Select your element", accent, 20)
	_header.position = Vector2(44, 34)
	add_child(_header)
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 10)
	strip.anchor_top = 1.0
	strip.anchor_bottom = 1.0
	strip.offset_left = 44
	strip.offset_top = -150
	strip.offset_bottom = -36
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(strip)
	for index in range(MatchSettings.ELEMENT_IDS.size()):
		var tile := ElementTile.new(index)
		tile.focus_entered.connect(_on_tile_focus.bind(index))
		tile.pressed.connect(select.bind(index, true))
		strip.add_child(tile)
		_tiles.append(tile)
	_build_panel()
	_select_button = PlateButton.new("SELECT", accent, 24, true)
	_select_button.anchor_left = 1.0
	_select_button.anchor_right = 1.0
	_select_button.anchor_top = 1.0
	_select_button.anchor_bottom = 1.0
	_select_button.offset_left = -330
	_select_button.offset_right = -44
	_select_button.offset_top = -96
	_select_button.offset_bottom = -44
	_select_button.pressed.connect(func() -> void: confirmed.emit())
	add_child(_select_button)
	_build_swatches()
	_back_button = PlateButton.new("BACK", UiKit.CRIMSON, 15)
	_back_button.custom_minimum_size = Vector2(130, 34)
	_back_button.position = Vector2(30, 66)
	_back_button.pressed.connect(func() -> void: back.emit())
	add_child(_back_button)
	_wire_focus()

func _build_panel() -> void:
	_panel = UiKit.facet_panel(accent)
	_panel.anchor_left = 1.0
	_panel.anchor_right = 1.0
	_panel.offset_left = -430
	_panel.offset_right = -44
	_panel.offset_top = 80
	_panel.custom_minimum_size.x = 386
	add_child(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_panel.add_child(column)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 16)
	column.add_child(title_row)
	_emblem_holder = Control.new()
	_emblem_holder.custom_minimum_size = Vector2(56, 56)
	title_row.add_child(_emblem_holder)
	var names := VBoxContainer.new()
	names.add_theme_constant_override("separation", 0)
	title_row.add_child(names)
	_name = UiKit.label("", 36, accent, 4)
	_name.add_theme_font_override("font", UiKit.title_font())
	names.add_child(_name)
	_motto = UiKit.label("", 14, UiKit.TEXT, 0)
	names.add_child(_motto)
	_wip_badge = PanelContainer.new()
	var wip_style := StyleBoxFlat.new()
	wip_style.bg_color = WIP_COLOR
	wip_style.set_corner_radius_all(4)
	wip_style.content_margin_left = 8
	wip_style.content_margin_right = 8
	wip_style.content_margin_top = 2
	wip_style.content_margin_bottom = 2
	_wip_badge.add_theme_stylebox_override("panel", wip_style)
	_wip_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_wip_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var wip_label := UiKit.label("WORK IN PROGRESS", 12, Color(0.08, 0.06, 0.02), 0)
	wip_label.add_theme_font_override("font", UiKit.display_font())
	_wip_badge.add_child(wip_label)
	_wip_badge.visible = false
	title_row.add_child(_wip_badge)
	_rule = ColorRect.new()
	_rule.custom_minimum_size = Vector2(0, 1)
	_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_rule)
	_description = UiKit.label("", 14, UiKit.TEXT_DIM, 0)
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.custom_minimum_size = Vector2(334, 0)
	column.add_child(_description)
	var stats := VBoxContainer.new()
	stats.add_theme_constant_override("separation", 5)
	column.add_child(stats)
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
		stats.add_child(row)
		_stat_bars.append(bar)
	column.add_child(UiKit.label("KIT", 11, UiKit.TEXT_DIM, 0))
	_kit_row = HBoxContainer.new()
	_kit_row.add_theme_constant_override("separation", 5)
	column.add_child(_kit_row)
	_ability_name = UiKit.label("", 15, accent, 0)
	_ability_name.add_theme_font_override("font", UiKit.display_font())
	column.add_child(_ability_name)
	_ability_text = UiKit.label("", 13, UiKit.TEXT_DIM, 0)
	_ability_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ability_text.custom_minimum_size = Vector2(334, 54)
	column.add_child(_ability_text)

## COLOUR label and one swatch per colour, right-aligned just above SELECT.
func _build_swatches() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_END
	row.anchor_left = 1.0
	row.anchor_right = 1.0
	row.anchor_top = 1.0
	row.anchor_bottom = 1.0
	row.offset_left = -430
	row.offset_right = -44
	row.offset_top = -148
	row.offset_bottom = -106
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	var label := UiKit.label("COLOUR", 11, UiKit.TEXT_DIM, 0)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	for colour in range(4):
		var swatch := Swatch.new(colour)
		swatch.pressed.connect(set_palette.bind(colour))
		row.add_child(swatch)
		_swatches.append(swatch)

## Pick colour `colour` of the current fighter: stored for the match; the splash, cards and
## swatches follow, and MainMenu recolours the 3D fighter (palette_changed).
func set_palette(colour: int) -> void:
	MatchSettings.player_palette = colour
	for swatch in _swatches:
		swatch.set_chosen(swatch.colour == colour)
	for tile_index in range(_tiles.size()):
		_tiles[tile_index].set_art(SplashArt.art(tile_index, colour))
	_splash.show_element(selected, false, colour)
	palette_changed.emit(colour)

func swatches() -> Array[Swatch]:
	return _swatches

## Left/right walk the element tiles; down from any tile reaches SELECT, up the kit.
func _wire_focus() -> void:
	ready.connect(func() -> void:
		for index in range(_tiles.size()):
			var tile := _tiles[index]
			tile.focus_neighbor_left = tile.get_path_to(_tiles[index - 1] if index > 0 else _back_button)
			tile.focus_neighbor_right = tile.get_path_to(_tiles[index + 1] if index < _tiles.size() - 1 else _select_button)
			tile.focus_neighbor_bottom = tile.get_path_to(_select_button)
		_select_button.focus_neighbor_left = _select_button.get_path_to(_tiles[_tiles.size() - 1])
		_back_button.focus_neighbor_right = _back_button.get_path_to(_tiles[0]))

func _on_tile_focus(index: int) -> void:
	if index != selected:
		select(index, false)

## Pick an element: stores it for the match, recolours the screen, refills the panel.
func select(index: int, celebrate: bool) -> void:
	selected = index
	MatchSettings.player_element = index
	var element := load("res://resources/elements/%s.tres" % MatchSettings.ELEMENT_IDS[index]) as ElementDefinition
	accent = UiKit.menu_accent(index)
	for tile_index in range(_tiles.size()):
		_tiles[tile_index].set_chosen(tile_index == index)
	(_header.get_child(0) as UiKit.Diamond).color = accent
	_header.get_child(0).queue_redraw()
	(_panel.get_theme_stylebox("panel") as StyleBoxFlat).border_color = Color(accent, 0.3)
	_panel.queue_redraw()
	if _emblem != null:
		_emblem.queue_free()
	_emblem = MainMenu.EmblemIcon.new(MatchSettings.ELEMENT_IDS[index], 26.0)
	_emblem_holder.add_child(_emblem)
	_name.text = element.display_name
	_name.add_theme_color_override("font_color", accent.lightened(0.1))
	_motto.text = element.motto
	_wip_badge.visible = element.work_in_progress
	_rule.color = Color(accent, 0.45)
	_description.text = element.menu_description
	var stats := [element.stat_offense, element.stat_defense, element.stat_mobility, element.stat_control, element.stat_range]
	for stat_index in range(_stat_bars.size()):
		_stat_bars[stat_index].set_value(stats[stat_index] / 10.0, accent)
	for tile in _kit_tiles:
		tile.queue_free()
	_kit_tiles.clear()
	for slot in range(KIT_ORDER.size()):
		for ability in element.abilities:
			if ability.ability_id == KIT_ORDER[slot] and ability.form.is_empty():
				var kit_tile := KitTile.new(ability, KIT_KEYS[slot], accent, KIT_ORDER[slot] == &"x")
				kit_tile.mouse_entered.connect(_show_ability.bind(ability))
				kit_tile.focus_entered.connect(_show_ability.bind(ability))
				_kit_row.add_child(kit_tile)
				_kit_tiles.append(kit_tile)
	_ability_name.add_theme_color_override("font_color", accent.lightened(0.25))
	_ability_name.text = "PASSIVE  ·  %s" % element.passive_name.to_upper()
	_ability_text.text = element.passive_description
	_select_button.accent = accent
	var colours := element.alt_palettes.size() + 1
	if MatchSettings.player_palette >= colours:
		MatchSettings.player_palette = 0
	for swatch in _swatches:
		swatch.visible = swatch.colour < colours
		swatch.set_colours(element, index)
		swatch.set_chosen(swatch.colour == MatchSettings.player_palette)
	_splash.show_element(index, celebrate, MatchSettings.player_palette)
	element_changed.emit(index, celebrate)

func _show_ability(ability: AbilityDefinition) -> void:
	_ability_name.text = ability.display_name.to_upper()
	_ability_text.text = ability.description

func focus_selected() -> void:
	_tiles[selected].grab_focus()

## Number of element tiles (one per fighter).
func plate_count() -> int:
	return _tiles.size()

func tile(index: int) -> ElementTile:
	return _tiles[index]

func kit_tiles() -> Array[KitTile]:
	return _kit_tiles

func splash() -> SplashArt:
	return _splash


## Shared HUD tile look: a dark translucent rounded tile (as MatchHud.AbilitySlot).
static func tile_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.035, 0.05, 0.62)
	style.set_corner_radius_all(9)
	style.anti_aliasing = true
	return style


## One fighter on the strip: a portrait card (their splash art, cropped to head and shoulders,
## on a gradient from their accent; the name along the bottom). The pick sits higher with a
## pulsing ring, a lit accent bar and a small diamond above; the others are dimmed. Focusable
## and clickable (its `text` is the element name, for focus code and tests).
## Amber of the WORK IN PROGRESS badges (name plate and portrait card).
const WIP_COLOR: Color = Color(1.0, 0.72, 0.18)

class ElementTile extends Button:
	const CARD: Vector2 = Vector2(76.0, 98.0)
	## The art is drawn this many card heights tall, from this far down the card.
	const ART_ZOOM: float = 1.7
	const ART_TOP: float = 0.06
	var _index: int
	var _element_id: StringName
	var _color: Color
	var _art: Texture2D
	## Where the figure starts in the art (fraction of its height): splashes can carry empty space
	## above the fighter (Steel's lounge), the card crops from the figure, not the image.
	var _art_top: float = 0.0
	var _chosen: bool = false
	var _hovered: bool = false
	var _pulse: float = 0.0
	var _glow: float = 0.0
	var _style: StyleBoxFlat
	var _wip: bool = false

	func _init(index: int) -> void:
		_index = index
		_element_id = MatchSettings.ELEMENT_IDS[index]
		_color = UiKit.menu_accent(index)
		set_art(SplashArt.art(index, MatchSettings.player_palette))
		var element := load("res://resources/elements/%s.tres" % _element_id) as ElementDefinition
		_wip = element != null and element.work_in_progress
		text = MatchSettings.ELEMENT_NAMES[index].to_upper()
		custom_minimum_size = Vector2(CARD.x + 8.0, CARD.y + 16.0)
		focus_mode = Control.FOCUS_ALL
		flat = true
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var empty := StyleBoxEmpty.new()
		for state in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
			add_theme_stylebox_override(state, empty)
		for color_name in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
			add_theme_color_override(color_name, Color.TRANSPARENT)
		_style = ElementSelectScreen.tile_style()
		_style.set_corner_radius_all(5)
		pressed.connect(func() -> void: Sound.play(&"ui_click"))
		# Hover only brightens the tile a little: it never takes focus or changes the pick, so
		# crossing the strip on the way to SELECT keeps the fighter you clicked (owner, 2026-12-11).
		mouse_entered.connect(func() -> void:
			_hovered = true
			Sound.play(&"ui_hover", null, -6.0, 0.0))
		mouse_exited.connect(func() -> void: _hovered = false)

	func set_chosen(on: bool) -> void:
		_chosen = on
		queue_redraw()

	func is_chosen() -> bool:
		return _chosen

	## The splash the card crops (follows the picked colour).
	func set_art(texture: Texture2D) -> void:
		_art = texture
		_art_top = 0.0
		if texture != null:
			var image := texture.get_image()
			if image != null and image.get_height() > 0:
				_art_top = float(image.get_used_rect().position.y) / image.get_height()
		queue_redraw()

	func art() -> Texture2D:
		return _art

	func _process(delta: float) -> void:
		var target := 1.0 if _chosen else (0.4 if (_hovered or has_focus()) else 0.0)
		if not is_equal_approx(_glow, target):
			_glow = move_toward(_glow, target, delta * 6.0)
		_pulse += delta
		queue_redraw()

	func _draw() -> void:
		var box := Rect2(Vector2(4.0, 12.0 - (6.0 if _chosen else 0.0)), CARD)
		if _chosen:
			var pulse := 0.5 + 0.5 * sin(_pulse * 4.0)
			_draw_ring(box.grow(5.0), 6.0, Color(_color.lightened(0.2), 0.18 + 0.14 * pulse))
		_style.bg_color = Color(0.035, 0.035, 0.05, 0.85)
		draw_style_box(_style, box)
		# Accent gradient from the top-left corner into the dark card.
		var fade := Color(_color, 0.25 + 0.45 * _glow)
		draw_polygon([box.position, box.position + Vector2(box.size.x, 0), box.end, box.position + Vector2(0, box.size.y)],
			[fade, Color(_color, fade.a * 0.5), Color(_color, 0.0), Color(_color, fade.a * 0.3)])
		if _art != null:
			var art_height := box.size.y * ART_ZOOM
			var art_width := art_height * _art.get_width() / _art.get_height()
			var art := Rect2(Vector2(box.get_center().x - art_width * 0.5, box.position.y + box.size.y * ART_TOP - art_height * _art_top), Vector2(art_width, art_height))
			var shown := art.intersection(box)
			var texel := Vector2(_art.get_size()) / art.size
			var source := Rect2((shown.position - art.position) * texel, shown.size * texel)
			var tint := Color(0.6, 0.6, 0.66).lerp(Color.WHITE, _glow)
			draw_texture_rect_region(_art, shown, source, tint)
		draw_rect(Rect2(Vector2(box.position.x, box.end.y - 18.0), Vector2(box.size.x, 18.0)), Color(0, 0, 0, 0.78))
		MatchHud.text(self, Vector2(box.position.x, box.end.y - 4.0), text, 11, _color.lightened(0.45) if _glow > 0.5 else UiKit.TEXT_DIM, box.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		var bar := Rect2(Vector2(box.position.x, box.end.y), Vector2(box.size.x, 3.0))
		draw_rect(bar, Color(1, 1, 1, 0.08))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * (0.35 + 0.65 * _glow), bar.size.y)), Color(_color.lightened(0.15), 0.4 + 0.6 * _glow))
		_draw_ring(box, 2.0 if _chosen else 1.0, Color(_color.lightened(0.35), 0.9) if _chosen else Color(1, 1, 1, 0.14 + 0.2 * _glow))
		draw_colored_polygon(MatchHud.diamond(Vector2(box.get_center().x, box.position.y - 7.0), Vector2(3.5, 4.5)), _color.lightened(0.3) if _chosen else Color(1, 1, 1, 0.12))
		if _wip:
			# An amber banner across the top of the card: WORK IN / PROGRESS.
			var banner := Rect2(Vector2(box.position.x, box.position.y + 6.0), Vector2(box.size.x, 22.0))
			draw_rect(banner, Color(ElementSelectScreen.WIP_COLOR, 0.92))
			var ink := Color(0.08, 0.06, 0.02)
			var font := UiKit.display_font()
			draw_string(font, Vector2(banner.position.x, banner.position.y + 10.0), "WORK IN", HORIZONTAL_ALIGNMENT_CENTER, banner.size.x, 9, ink)
			draw_string(font, Vector2(banner.position.x, banner.position.y + 19.5), "PROGRESS", HORIZONTAL_ALIGNMENT_CENTER, banner.size.x, 9, ink)

	func _draw_ring(rect: Rect2, width: float, color: Color) -> void:
		var ring := StyleBoxFlat.new()
		ring.draw_center = false
		ring.border_color = color
		ring.set_border_width_all(int(width))
		ring.set_corner_radius_all(int(_style.corner_radius_top_left + width))
		draw_style_box(ring, rect)


## One colour in the COLOUR row: a small rounded tile split diagonally into the colour's two
## most vivid hues (colour 0: the fighter's accent); the picked one is ringed and raised.
class Swatch extends Button:
	const SIZE: float = 30.0
	var colour: int
	var _main: Color = Color.GRAY
	var _second: Color = Color.DIM_GRAY
	var _chosen: bool = false

	func _init(index: int) -> void:
		colour = index
		text = "COLOUR %d" % (index + 1)
		clip_text = true   # the (invisible) text names it for focus code and tests; no width from it
		custom_minimum_size = Vector2(SIZE + 6.0, SIZE + 8.0)
		focus_mode = Control.FOCUS_ALL
		flat = true
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var empty := StyleBoxEmpty.new()
		for state in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
			add_theme_stylebox_override(state, empty)
		for color_name in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
			add_theme_color_override(color_name, Color.TRANSPARENT)
		pressed.connect(func() -> void: Sound.play(&"ui_click"))
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	## Takes the two most vivid colours of this palette (the accent and its shade for colour 0).
	func set_colours(element: ElementDefinition, element_index: int) -> void:
		var accent := UiKit.menu_accent(element_index)
		if colour == 0 or colour > element.alt_palettes.size():
			_main = accent
			_second = accent.darkened(0.45)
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

	func _draw() -> void:
		var lit := _chosen or has_focus() or is_hovered()
		var box := Rect2(Vector2(3.0, 5.0 - (3.0 if _chosen else 0.0)), Vector2(SIZE, SIZE))
		var style := ElementSelectScreen.tile_style()
		style.set_corner_radius_all(6)
		style.bg_color = _second
		draw_style_box(style, box)
		draw_colored_polygon([box.position + Vector2(3, 3), Vector2(box.end.x - 3, box.position.y + 3), Vector2(box.position.x + 3, box.end.y - 3)], _main)
		var ring := StyleBoxFlat.new()
		ring.draw_center = false
		ring.border_color = Color.WHITE if _chosen else Color(1, 1, 1, 0.4 if lit else 0.15)
		ring.set_border_width_all(2 if _chosen else 1)
		ring.set_corner_radius_all(7)
		draw_style_box(ring, box.grow(2.0 if _chosen else 0.0))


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
