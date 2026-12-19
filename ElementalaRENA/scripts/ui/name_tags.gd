class_name NameTags
extends Control
## Online (playtest 2026-12-19): every other player's name over their head, red for enemies and
## blue for teammates, so players can tell who is who.

const HEAD_HEIGHT: float = 2.55
const MAX_DISTANCE: float = 60.0

## [fighter, name, color] per tagged fighter.
var entries: Array = []

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

func add_tag(fighter: Node3D, player_name: String, color: Color) -> void:
	entries.append([fighter, player_name, color])

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var font := UiKit.title_font()
	for entry in entries:
		var fighter := entry[0] as Node3D
		if not is_instance_valid(fighter):
			continue
		var health := HealthComponent.find_on(fighter)
		if health != null and not health.is_alive():
			continue
		var head := fighter.global_position + Vector3.UP * HEAD_HEIGHT
		if camera.is_position_behind(head) or camera.global_position.distance_to(head) > MAX_DISTANCE:
			continue
		var text := String(entry[1])
		var size := 17
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var point := camera.unproject_position(head) - Vector2(width * 0.5, 0.0)
		draw_string_outline(font, point, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, Color(0, 0, 0, 0.85))
		draw_string(font, point, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, entry[2] as Color)
