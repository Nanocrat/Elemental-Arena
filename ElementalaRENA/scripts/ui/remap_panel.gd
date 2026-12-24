class_name RemapPanel
extends VBoxContainer
## The Keys page of the settings: one row per action with its key and its controller button. Press a
## row, then the new key, mouse button or controller button (a key or mouse press replaces the
## keyboard binding, a controller button the pad one; sticks and triggers stay). Esc cancels.

## Action -> label, in the order shown.
const ACTIONS: Array = [
	["move_forward", "Move forward"], ["move_back", "Move back"], ["move_left", "Move left"], ["move_right", "Move right"],
	["jump", "Jump"], ["dodge", "Dodge"], ["sprint", "Sprint"], ["basic_attack", "Attack"], ["catch", "Guard, parry"], ["secondary", "Special"],
	["special_ability", "Ability 1"], ["ability_e", "Ability 2"], ["ability_r", "Ability 3"], ["ability_f", "Ability 4"],
	["ability_c", "Ability 5"], ["ultimate", "Ultimate"]]

var _rows: Dictionary = {}   # action -> KeyRow
var _waiting: String = ""

func _ready() -> void:
	add_theme_constant_override("separation", 12)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 26)
	grid.add_theme_constant_override("v_separation", 6)
	add_child(grid)
	for entry in ACTIONS:
		var action: String = entry[0]
		var row := KeyRow.new(entry[1])
		row.pressed.connect(_begin_rebind.bind(action))
		grid.add_child(row)
		_rows[action] = row
	var reset := PlateButton.new("Back to the usual keys", 18, InkKit.SEAL)
	reset.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	reset.pressed.connect(func() -> void:
		MatchSettings.reset_bindings()
		_refresh())
	add_child(reset)
	visibility_changed.connect(func() -> void:
		_waiting = ""
		_refresh())
	_refresh()

## True while the next press becomes a binding.
func is_waiting() -> bool:
	return not _waiting.is_empty()

func _refresh() -> void:
	for action: String in _rows:
		(_rows[action] as KeyRow).show_keys(MatchHud.key_label(action), MatchSettings.pad_binding_text(action), action == _waiting)

func _begin_rebind(action: String) -> void:
	_waiting = action
	_refresh()

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _waiting.is_empty():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if (event as InputEventKey).physical_keycode != KEY_ESCAPE:
			MatchSettings.rebind(_waiting, event)
	elif event is InputEventMouseButton and event.pressed:
		MatchSettings.rebind(_waiting, event)
	elif event is InputEventJoypadButton and event.pressed:
		MatchSettings.rebind_pad(_waiting, int((event as InputEventJoypadButton).button_index))
	else:
		return
	get_viewport().set_input_as_handled()
	_waiting = ""
	_refresh()


## "Jump      Space    A"; while it waits, a red line asks for the press.
class KeyRow extends PlateButton:
	var _key: String = ""
	var _pad: String = ""
	var _asking: bool = false

	func _init(caption: String) -> void:
		super(caption, 16)
		title = false
		hover_focuses = false

	func show_keys(key: String, pad: String, asking: bool) -> void:
		_key = key
		_pad = pad
		_asking = asking
		queue_redraw()

	func _least_size() -> Vector2:
		return Vector2(306.0, 36.0)

	func _fit_stroke() -> void:
		_stroke.visible = false

	func _draw() -> void:
		var body := InkKit.body_font()
		var base := size.y * 0.5 + 6.0
		var lit := maxf(_lit, _hint * 0.5)
		if lit > 0.0 or _asking:
			InkKit.flick(self, Vector2(2.0, size.y - 3.0), Vector2(lerpf(2.0, size.x - 6.0, 1.0 if _asking else lit), size.y - 4.0), 5.0,
				InkKit.SEAL if _asking else Color(InkKit.INK, lit), 1.0)
		draw_string(body, Vector2(4.0, base), text, HORIZONTAL_ALIGNMENT_LEFT, 130.0, 16, InkKit.INK)
		if _asking:
			draw_string(body, Vector2(134.0, base), "Press the new key", HORIZONTAL_ALIGNMENT_RIGHT, size.x - 140.0, 16, InkKit.SEAL)
			return
		draw_string(body, Vector2(134.0, base), InkKit.fit(_key.capitalize(), body, 16, 100.0), HORIZONTAL_ALIGNMENT_LEFT, 104.0, 16, InkKit.INK)
		draw_string(body, Vector2(240.0, base), _pad.capitalize(), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 246.0, 16, Color(InkKit.INK, 0.65))
