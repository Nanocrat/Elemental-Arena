class_name ElementSelectScreen
extends Control
## Element select from the owner's concept: a centred strip of five name plates, a detail
## panel (name, motto, description, stat bars or the full kit) and a SELECT button. Everything
## takes the selected element's accent. The 3D fighters belong to MainMenu; it listens to
## `element_changed` (and centres the camera on the pick) and feeds each fighter's on-screen
## box back through `place_fighters`, so hovering or clicking a fighter selects them too.

signal element_changed(index: int, celebrate: bool)
signal confirmed
signal back

const KIT_ORDER: Array[StringName] = [&"rmb", &"q", &"e", &"r", &"f", &"c", &"x"]
const KIT_KEYS: Array[String] = ["RMB", "Q", "E", "R", "F", "C", "X"]
const STAT_NAMES: Array[String] = ["OFFENSE", "DEFENSE", "RANGE", "MOBILITY"]
const PLATE_SIZE: Vector2 = Vector2(126, 38)   # six plates fit left of SELECT
## Centre of the stage area left of the detail panel (the camera frames the pick here too).
const STAGE_CENTER_X: float = 440.0

var accent: Color = UiKit.CRIMSON
var selected: int = 0

var _plates: Array[PlateButton] = []
var _hit_zones: Array[Control] = []
var _header: HBoxContainer
var _panel: PanelContainer
var _emblem: MainMenu.EmblemIcon
var _emblem_holder: Control
var _name: Label
var _motto: Label
var _rule: ColorRect
var _description: Label
var _stats_box: VBoxContainer
var _stat_bars: Array[StatBar] = []
var _kit_box: VBoxContainer
var _kit_toggle: PlateButton
var _select_button: PlateButton

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header = UiKit.header("Select your element", accent, 20)
	_header.position = Vector2(44, 34)
	add_child(_header)
	for index in range(MatchSettings.ELEMENT_IDS.size()):
		# Invisible box over each 3D fighter: hover selects, click selects with a flourish.
		var zone := Control.new()
		zone.mouse_filter = Control.MOUSE_FILTER_STOP
		zone.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		zone.mouse_entered.connect(func() -> void: _plates[index].grab_focus())
		zone.gui_input.connect(func(event: InputEvent) -> void:
			var click := event as InputEventMouseButton
			if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
				_plates[index].pressed.emit())
		add_child(zone)
		_hit_zones.append(zone)
	var strip_width := PLATE_SIZE.x * _hit_zones.size() + 12.0 * (_hit_zones.size() - 1)
	for index in range(MatchSettings.ELEMENT_IDS.size()):
		var plate := PlateButton.new(MatchSettings.ELEMENT_NAMES[index].to_upper(), UiKit.menu_accent(index), 15)
		plate.centered = true
		plate.custom_minimum_size = PLATE_SIZE
		plate.size = PLATE_SIZE
		plate.position = Vector2(STAGE_CENTER_X - strip_width * 0.5 + index * (PLATE_SIZE.x + 12.0), 604)
		plate.focus_entered.connect(_on_plate_focus.bind(index))
		plate.pressed.connect(select.bind(index, true))
		add_child(plate)
		_plates.append(plate)
	_build_panel()
	_select_button = PlateButton.new("SELECT", accent, 26, true)
	_select_button.anchor_left = 1.0
	_select_button.anchor_right = 1.0
	_select_button.anchor_top = 1.0
	_select_button.anchor_bottom = 1.0
	_select_button.offset_left = -360
	_select_button.offset_right = -44
	_select_button.offset_top = -100
	_select_button.offset_bottom = -44
	_select_button.pressed.connect(func() -> void: confirmed.emit())
	add_child(_select_button)
	var back_button := PlateButton.new("BACK", UiKit.CRIMSON, 16)
	back_button.custom_minimum_size = Vector2(150, 36)
	back_button.anchor_top = 1.0
	back_button.anchor_bottom = 1.0
	back_button.offset_left = 30
	back_button.offset_right = 180
	back_button.offset_top = -66
	back_button.offset_bottom = -30
	back_button.pressed.connect(func() -> void: back.emit())
	add_child(back_button)
	_wire_focus(back_button)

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
	_name = UiKit.label("", 38, accent, 4)
	_name.add_theme_font_override("font", UiKit.title_font())
	names.add_child(_name)
	_motto = UiKit.label("", 15, UiKit.TEXT, 0)
	names.add_child(_motto)
	_rule = ColorRect.new()
	_rule.custom_minimum_size = Vector2(0, 1)
	_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_rule)
	_description = UiKit.label("", 15, UiKit.TEXT_DIM, 0)
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.custom_minimum_size = Vector2(334, 0)
	column.add_child(_description)
	_stats_box = VBoxContainer.new()
	_stats_box.add_theme_constant_override("separation", 6)
	column.add_child(_stats_box)
	for stat_name in STAT_NAMES:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var stat_label := UiKit.label(stat_name, 13, UiKit.TEXT_DIM, 0)
		stat_label.custom_minimum_size.x = 96
		row.add_child(stat_label)
		var bar := StatBar.new()
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(bar)
		_stats_box.add_child(row)
		_stat_bars.append(bar)
	_kit_box = VBoxContainer.new()
	_kit_box.add_theme_constant_override("separation", 1)
	_kit_box.visible = false
	column.add_child(_kit_box)
	_kit_toggle = PlateButton.new("VIEW KIT", accent, 15)
	_kit_toggle.custom_minimum_size = Vector2(190, 34)
	_kit_toggle.size_flags_horizontal = Control.SIZE_SHRINK_END
	_kit_toggle.pressed.connect(func() -> void: show_kit(not _kit_box.visible))
	column.add_child(_kit_toggle)

## Up from any plate reaches the panel's kit toggle, down reaches SELECT, so a pad can do it all.
func _wire_focus(back_button: PlateButton) -> void:
	ready.connect(func() -> void:
		for index in range(_plates.size()):
			var plate := _plates[index]
			plate.focus_neighbor_left = plate.get_path_to(_plates[index - 1] if index > 0 else back_button)
			plate.focus_neighbor_right = plate.get_path_to(_plates[index + 1] if index < _plates.size() - 1 else _select_button)
			plate.focus_neighbor_bottom = plate.get_path_to(_select_button)
			plate.focus_neighbor_top = plate.get_path_to(_kit_toggle)
		_select_button.focus_neighbor_left = _select_button.get_path_to(_plates[_plates.size() - 1])
		_select_button.focus_neighbor_top = _select_button.get_path_to(_kit_toggle)
		_kit_toggle.focus_neighbor_bottom = _kit_toggle.get_path_to(_select_button))

## Show the full ability list instead of the overview and stats.
func show_kit(on: bool) -> void:
	_kit_box.visible = on
	_stats_box.visible = not on
	_description.visible = not on
	_kit_toggle.text = "OVERVIEW" if on else "VIEW KIT"
	_kit_toggle.queue_redraw()

func _on_plate_focus(index: int) -> void:
	if index != selected:
		select(index, false)

## Pick an element: stores it for the match, recolours the screen, refills the panel.
func select(index: int, celebrate: bool) -> void:
	selected = index
	MatchSettings.player_element = index
	var element := load("res://resources/elements/%s.tres" % MatchSettings.ELEMENT_IDS[index]) as ElementDefinition
	accent = UiKit.menu_accent(index)
	for plate_index in range(_plates.size()):
		_plates[plate_index].always_lit = plate_index == index
		_plates[plate_index].accent = UiKit.menu_accent(plate_index)
		_plates[plate_index].queue_redraw()
	(_header.get_child(0) as UiKit.Diamond).color = accent
	_header.get_child(0).queue_redraw()
	(_panel.get_theme_stylebox("panel") as StyleBoxFlat).border_color = Color(accent, 0.45)
	_panel.queue_redraw()
	if _emblem != null:
		_emblem.queue_free()
	_emblem = MainMenu.EmblemIcon.new(MatchSettings.ELEMENT_IDS[index], 26.0)
	_emblem_holder.add_child(_emblem)
	_name.text = element.display_name
	_name.add_theme_color_override("font_color", accent.lightened(0.1))
	_motto.text = element.motto
	_rule.color = Color(accent, 0.55)
	_description.text = element.menu_description
	var stats := [element.stat_offense, element.stat_defense, element.stat_range, element.stat_mobility]
	for stat_index in range(_stat_bars.size()):
		_stat_bars[stat_index].set_value(stats[stat_index] / 10.0, accent)
	for child in _kit_box.get_children():
		child.queue_free()
	for slot in range(KIT_ORDER.size()):
		for ability in element.abilities:
			if ability.ability_id == KIT_ORDER[slot]:
				_kit_box.add_child(_kit_row(KIT_KEYS[slot], ability, KIT_ORDER[slot] == &"x"))
	var passive := UiKit.label("PASSIVE  ·  %s" % element.passive_name.to_upper(), 13, accent.lightened(0.2), 0)
	_kit_box.add_child(passive)
	_kit_toggle.accent = accent
	_select_button.accent = accent
	element_changed.emit(index, celebrate)

## Each fighter's box on screen (from MainMenu), so the fighter itself can be hovered and clicked.
func place_fighters(boxes: Array[Rect2]) -> void:
	for index in range(mini(boxes.size(), _hit_zones.size())):
		_hit_zones[index].position = boxes[index].position
		_hit_zones[index].size = boxes[index].size

func hit_zone(index: int) -> Control:
	return _hit_zones[index]

func focus_selected() -> void:
	_plates[selected].grab_focus()

func plate_count() -> int:
	return _plates.size()

func _kit_row(key: String, ability: AbilityDefinition, ultimate: bool) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.add_child(MainMenu.GlyphIcon.new(ability, accent, key, ultimate))
	var name_label := UiKit.label(ability.display_name.to_upper(), 15, accent.lightened(0.3) if ultimate else UiKit.TEXT, 0)
	name_label.add_theme_font_override("font", UiKit.display_font())
	name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name_label.tooltip_text = ability.description
	row.add_child(name_label)
	return row


## A slanted stat bar: dark track with an accent fill.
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

	func _draw() -> void:
		draw_colored_polygon(_slant(size.x), Color(1, 1, 1, 0.08))
		if _value > 0.01:
			draw_colored_polygon(_slant(size.x * _value), _color)

	func _slant(width: float) -> PackedVector2Array:
		var h := size.y
		return PackedVector2Array([Vector2(0, h), Vector2(h * 0.6, 0), Vector2(width, 0), Vector2(maxf(width - h * 0.6, h * 0.6), h)])
