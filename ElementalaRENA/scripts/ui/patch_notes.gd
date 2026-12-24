class_name PatchNotes
extends PanelContainer
## What this version changed: a sheet at the bottom right of the main menu, scrolled with the wheel or the right stick.
## UPDATE is also the tag stamped beside the title (UpdateTag). Rewrite both for each published version.

const UPDATE: String = "Thunder Drums"
## [heading, [line, …]]
const NOTES: Array = [
	["Lightning, rebuilt", ["A new model from the ground up: a masked drummer with six thunder drums mounted on his back.", "Lightning tattoos on a bare, muscular arm, and a wide sleeve over the other.", "His skirts, sleeve, rope ends and hair move as he does."]],
	["New colours", ["Three new alternate colours for Lightning, and new art on the select screen."]],
	["Drawn shadows", ["Lightning, Fire and Shadow now have shadows drawn on by hand: under hair, cloth and armour, and along Lightning's muscles."]],
	["Fixed", ["Fire's and Shadow's boots no longer come off their legs when a heel lifts."]]]
const WIDTH: float = 304.0

var _scroll: ScrollContainer

func _init() -> void:
	add_theme_stylebox_override("panel", InkKit.sheet_style())
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	column.add_child(InkKit.label("Patch notes", 27, true))
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 5)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(list)
	for section: Array in NOTES:
		list.add_child(InkKit.label(section[0], 20, true, InkKit.SEAL))
		for line: String in section[1]:
			list.add_child(InkKit.paragraph(line, 15, WIDTH - 60.0))
		var gap := Control.new()
		gap.custom_minimum_size.y = 5.0
		list.add_child(gap)

func _process(delta: float) -> void:
	var tilt := Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
	if is_visible_in_tree() and absf(tilt) > 0.25:
		_scroll.scroll_vertical += roundi(tilt * 600.0 * delta)


## The version's name, stamped in red beside the title.
class UpdateTag extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		rotation = -0.05

	func _draw() -> void:
		InkKit.draw_stamp(self, Rect2(Vector2.ZERO, size), 7, InkKit.SEAL)
		var font := InkKit.title_font()
		var wide := font.get_string_size(PatchNotes.UPDATE, HORIZONTAL_ALIGNMENT_LEFT, -1, 27).x
		draw_string(font, Vector2((size.x - wide) * 0.5, size.y * 0.5 + 10.0), PatchNotes.UPDATE, HORIZONTAL_ALIGNMENT_LEFT, -1, 27, InkKit.PAPER)
