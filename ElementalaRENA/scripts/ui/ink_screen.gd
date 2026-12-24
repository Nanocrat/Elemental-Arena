class_name InkScreen
extends Control
## One screen of the menus: a full sheet whose parts arrive one after another and lift off
## together. `open` is the truth about which screen is up; `visible` lags behind it while the
## old screen fades.

const LEAVE_SECONDS: float = 0.16

var is_open: bool = false
var _leaving: Tween
## Swallows clicks while the screen fades out.
var _shield: Control

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

## Shows the screen; override `_arrive` to bring its parts in.
func enter() -> void:
	if _leaving != null:
		_leaving.kill()
		_leaving = null
	if _shield != null:
		_shield.queue_free()
		_shield = null
	modulate.a = 1.0
	visible = true
	if not is_open:
		is_open = true
		_arrive()

func leave() -> void:
	if not is_open:
		return
	is_open = false
	var focused := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if focused != null and is_ancestor_of(focused):
		focused.release_focus()
	_shield = Control.new()
	_shield.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_shield)
	_leaving = create_tween().set_ignore_time_scale(true)
	_leaving.tween_property(self, "modulate:a", 0.0, LEAVE_SECONDS)
	_leaving.tween_callback(func() -> void:
		visible = false
		_shield.queue_free()
		_shield = null)

func _arrive() -> void:
	pass

## Puts `item` at `box`, measured from the corner or edge of the screen given by `anchor`
## (0 = left/top, 0.5 = middle, 1 = right/bottom).
func put(item: Control, box: Rect2, anchor: Vector2 = Vector2.ZERO) -> Control:
	item.anchor_left = anchor.x
	item.anchor_right = anchor.x
	item.anchor_top = anchor.y
	item.anchor_bottom = anchor.y
	add_child(item)
	item.offset_left = box.position.x
	item.offset_top = box.position.y
	item.offset_right = box.end.x
	item.offset_bottom = box.end.y
	return item

## The ground line: one long dry stroke across the foot of the screen.
func put_ground(height: float) -> InkBar:
	var line := InkBar.new()
	line.track = 0.0
	line.stroke_seed = 7
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(line)
	line.anchor_right = 1.0
	line.anchor_top = 1.0
	line.anchor_bottom = 1.0
	line.offset_left = -30.0
	line.offset_right = 70.0
	line.offset_top = -height - 9.0
	line.offset_bottom = -height + 9.0
	line.show_values(1.0, 0.0, 0.0, InkKit.INK)
	return line

## Paints a stroke from its start to its full length.
static func paint(line: InkBar, seconds: float, delay: float = 0.0, color: Color = InkKit.INK) -> void:
	line.dried = 0.0
	line.show_values(0.0, 0.0, 0.0, color)
	line.create_tween().set_ignore_time_scale(true).tween_method(func(f: float) -> void: line.show_values(f, 0.0, 0.0, color), 0.0, 1.0, seconds) \
		.set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
