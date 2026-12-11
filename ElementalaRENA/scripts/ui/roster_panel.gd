class_name RosterPanel
extends Control
## Free-for-all / team HUD list on the right, under the rival's plate: one compact row per other
## fighter (team diamond: blue ally, red enemy; element; health bar), greyed out once they're down.
## Allies first.

const ROW_HEIGHT: float = 26.0
const WIDTH: float = 250.0
const ALLY_COLOR: Color = Color(0.35, 0.7, 1.0)
const ENEMY_COLOR: Color = Color(1.0, 0.3, 0.25)

var _match: ArenaMatch
var _rows: Array[Node3D] = []

func setup(arena_match: ArenaMatch) -> void:
	_match = arena_match
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 1.0
	anchor_right = 1.0
	offset_left = -WIDTH - 28.0
	offset_right = -28.0
	offset_top = 128.0
	for fighter in arena_match.fighters:
		if fighter != arena_match.player and arena_match.is_ally(fighter):
			_rows.append(fighter)
	for fighter in arena_match.fighters:
		if fighter != arena_match.player and not arena_match.is_ally(fighter):
			_rows.append(fighter)
	offset_bottom = offset_top + ROW_HEIGHT * _rows.size()

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	var font := UiKit.title_font()
	# Dark backing so the list reads over bright walls and sky.
	var backing := StyleBoxFlat.new()
	backing.bg_color = Color(0.03, 0.025, 0.05, 0.62)
	backing.set_corner_radius_all(6)
	draw_style_box(backing, Rect2(-10.0, -4.0, WIDTH + 18.0, ROW_HEIGHT * _rows.size() + 8.0))
	for index in range(_rows.size()):
		var fighter := _rows[index]
		if not is_instance_valid(fighter):
			continue
		var health := HealthComponent.find_on(fighter)
		var alive := health != null and health.is_alive()
		var fraction := health.current_health / maxf(health.maximum_health, 1.0) if health != null else 0.0
		var abilities := fighter.get_node_or_null("AbilityController") as AbilityController
		var element := abilities.get_element() if abilities != null else null
		var top := index * ROW_HEIGHT
		var fade := 1.0 if alive else 0.35
		var team := ALLY_COLOR if _match.is_ally(fighter) else ENEMY_COLOR
		# Team diamond.
		var c := Vector2(8.0, top + ROW_HEIGHT * 0.5)
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -6), c + Vector2(6, 0), c + Vector2(0, 6), c + Vector2(-6, 0)]), Color(team, fade))
		var name_text := (element.display_name if element != null else String(fighter.name)).to_upper()
		draw_string_outline(font, Vector2(22.0, top + 17.0), name_text, HORIZONTAL_ALIGNMENT_LEFT, 110.0, 12, 4, Color(0, 0, 0, 0.8 * fade))
		draw_string(font, Vector2(22.0, top + 17.0), name_text, HORIZONTAL_ALIGNMENT_LEFT, 110.0, 12, Color(UiKit.TEXT, fade))
		# Health bar.
		var bar := Rect2(136.0, top + 9.0, WIDTH - 140.0, 8.0)
		draw_rect(bar, Color(0.0, 0.0, 0.0, 0.55 * fade))
		var fill_color := UiKit.element_color(element.element_id if element != null else &"")
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(fraction, 0.0, 1.0), bar.size.y)), Color(fill_color, 0.9 * fade))
		draw_rect(bar, Color(1, 1, 1, 0.25 * fade), false, 1.0)
		if not alive:
			draw_string(font, Vector2(bar.position.x, top + 17.0), "OUT", HORIZONTAL_ALIGNMENT_CENTER, bar.size.x, 11, Color(1, 1, 1, 0.7))
