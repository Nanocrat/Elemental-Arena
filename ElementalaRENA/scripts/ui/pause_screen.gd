class_name PauseScreen
extends InkScreen
## The pause menu: a sheet of paper laid over the fight, with what to do on the left and the
## current fighter's moves always in view on the right. Online the fight goes on behind it, so
## the sheet is thinner there.

signal chosen(what: StringName)

var _title: InkText
var _about: Label
var _entries: Array[PlateButton] = []
var _moves: MoveListPanel

func _init(online: bool, abilities: AbilityController) -> void:
	super()
	_title = InkText.new(true, 84)
	_title.text = "Paused"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	put(_title, Rect2(64, 62, 460, 108))
	_about = InkKit.label("", 16)
	put(_about, Rect2(68, 174, 480, 26))
	var list: Array = [["Resume", &"resume"], ["Settings", &"settings"], ["Unstick me", &"unstuck"]]
	if not online:
		list.append(["Restart match", &"restart"])
	list.append_array([["Leave match" if online else "Main menu", &"menu"], ["Quit game", &"quit"]])
	for index in range(list.size()):
		var button := PlateButton.new(list[index][0], 30)
		button.name = String(list[index][0]).to_pascal_case()
		button.pressed.connect(func() -> void: chosen.emit(list[index][1]))
		put(button, Rect2(48, 238 + index * 54, 300, 48))
		_entries.append(button)
	_moves = MoveListPanel.new()
	_moves.setup(abilities)
	add_child(_moves)
	_moves.set_anchors_preset(Control.PRESET_FULL_RECT)
	_moves.offset_left = 556.0
	_moves.offset_top = 64.0
	_moves.offset_right = -56.0
	_moves.offset_bottom = -40.0

## `about` says how the match stands.
func open(about: String, pigment: Color) -> void:
	_about.text = about
	for button in _entries:
		button.accent = pigment
	_moves.fill()
	enter()
	_entries[0].grab_focus()

func focus_settings() -> void:
	_entries[1].grab_focus()

func _arrive() -> void:
	_title.write(0.3)
	InkMotion.arrive(_about, 0.05)
	InkMotion.arrive_all(_entries, 0.03)
	InkMotion.arrive(_moves, 0.08, Vector2(26.0, 0.0))
