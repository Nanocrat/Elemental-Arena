class_name MoveListPanel
extends PanelContainer
## Pause menu MOVE LIST: the current fighter's passive and every move with its key (following the
## player's bindings) and description, read straight from the loadout, so it never goes stale.

signal closed

var _abilities: AbilityController
var _list: VBoxContainer
var _back: PlateButton

func setup(abilities: AbilityController) -> void:
	_abilities = abilities

func _ready() -> void:
	add_theme_stylebox_override("panel", UiKit.facet_panel().get_theme_stylebox("panel"))
	custom_minimum_size = Vector2(760, 0)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	column.add_child(UiKit.header("Move list"))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(740, 440)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 10)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	_back = PlateButton.new("BACK", UiKit.CRIMSON, 16)
	_back.custom_minimum_size = Vector2(160, 38)
	_back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_back.pressed.connect(_close)
	column.add_child(_back)

func open() -> void:
	visible = true
	_fill()
	_back.grab_focus()

func _fill() -> void:
	for child in _list.get_children():
		child.queue_free()
	var element := _abilities.get_element() if _abilities != null else null
	if element == null:
		return
	var accent := UiKit.element_color(element.element_id)
	_row(element.display_name.to_upper() + " · " + element.passive_name.to_upper(), element.passive_description, accent)
	var rows := [["basic_attack", "Combo", "Three-hit basic attack chain; the third hit is the finisher."]]
	for entry in rows:
		_row("%s  ·  %s" % [MatchHud.key_label(entry[0]), String(entry[1]).to_upper()], entry[2], UiKit.TEXT)
	var slots := [["secondary", &"rmb"], ["special_ability", &"q"], ["ability_e", &"e"], ["ability_r", &"r"],
		["ability_f", &"f"], ["ability_c", &"c"], ["ultimate", &"x"]]
	for slot in slots:
		var ability := _abilities.get_ability(slot[1])
		if ability == null:
			continue
		_row("%s  ·  %s" % [MatchHud.key_label(slot[0]), ability.display_name.to_upper()], ability.description, UiKit.TEXT)
	_row("%s  ·  JUMP / DOUBLE JUMP" % MatchHud.key_label("jump"), "Press again in the air to double jump. Jump at a wall to kick off it.", UiKit.TEXT_DIM)
	_row("%s  ·  DODGE" % MatchHud.key_label("dodge"), "Roll or step out of the way, even in the middle of an attack; while knocked down, a quick recovery roll.", UiKit.TEXT_DIM)

func _row(title: String, body: String, color: Color) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var heading := UiKit.label(title, 16, color, 4)
	heading.add_theme_font_override("font", UiKit.title_font())
	box.add_child(heading)
	var text := UiKit.label(body, 14, UiKit.TEXT_DIM, 0)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size.x = 700
	box.add_child(text)
	_list.add_child(box)

func _close() -> void:
	visible = false
	closed.emit()

func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		get_viewport().set_input_as_handled()
		_close()
