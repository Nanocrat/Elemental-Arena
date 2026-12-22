class_name NameTags
extends Control
## Online (playtest 2026-12-19): every other player's name over their head, underlined red for
## enemies and blue for teammates, so players can tell who is who.

const HEAD_HEIGHT: float = 2.55
const MAX_DISTANCE: float = 60.0

## [fighter, name, color] per tagged fighter.
var entries: Array = []

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

func add_tag(fighter: Node3D, player_name: String, color: Color) -> void:
	entries.append([fighter, player_name, color])

## [ally, underline colour] of an entry, following the "Team marks" setting.
static func side_of(entry: Array) -> Array:
	var ally := (entry[2] as Color) != OnlineDuel.ENEMY_TAG
	return [ally, SquadPlates.team_color(ally) if MatchSettings.team_marks else (entry[2] as Color)]

## No name over the fallen, a melded Shadow, or the real Shadow among Masquerade's copies.
static func shows(fighter: Node3D) -> bool:
	var health := HealthComponent.find_on(fighter)
	if health != null and not health.is_alive():
		return false
	return not fighter.get_meta(&"shadow_melded", false) and not fighter.has_meta(&"masquerade_copies")

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var font := InkKit.body_font()
	for entry in entries:
		var fighter := entry[0] as Node3D
		if not is_instance_valid(fighter):
			continue
		if not shows(fighter):
			continue
		var head := PlayerAnimationController.smooth_position_of(fighter) + Vector3.UP * HEAD_HEIGHT
		if camera.is_position_behind(head) or camera.global_position.distance_to(head) > MAX_DISTANCE:
			continue
		var text := String(entry[1])
		var size := 16
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var point := camera.unproject_position(head) - Vector2(width * 0.5, 0.0)
		var side := side_of(entry)
		InkKit.text(self, point, text, size)
		draw_line(point + Vector2(0.0, 5.0), point + Vector2(width, 5.0), InkKit.PAPER, 5.0)
		draw_line(point + Vector2(0.0, 5.0), point + Vector2(width, 5.0), side[1], 3.0)
		if MatchSettings.team_marks:
			SquadPlates.draw_mark(self, point + Vector2(-15.0, -5.0), side[0], 7.0)
