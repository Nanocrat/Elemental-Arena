class_name SquadPlates
extends Control
## Free-for-all and team HUD (2026-12-11): instead of one "RIVAL" plate, every other fighter gets
## an equal compact plate in the HUD's tile language. ALLIES stack under your plate on the left;
## ENEMIES stack on the right where the rival's plate sits in a duel. Each plate: a team stripe
## (blue ally, red enemy), the element emblem in its own tile, the element name, and a health bar
## in the element's colour with the lagging damage trail. Greyed out with "OUT" once down.

enum Column { ALLIES, ENEMIES }

const WIDTH: float = 300.0
const HEIGHT: float = 44.0
const GAP: float = 6.0
const TILE: float = 32.0
const PAD: float = 6.0
const ALLY_COLOR: Color = Color(0.35, 0.7, 1.0)
const ENEMY_COLOR: Color = Color(1.0, 0.3, 0.25)

var side: Column = Column.ENEMIES
var _fighters: Array[Node3D] = []
var _tracks: Array = []
var _labels: Array[String] = []
var _time: float = 0.0

## `fighters` in display order; `labels` the caption per fighter ("ALLY", "ENEMY"...).
func setup(fighters: Array[Node3D], labels: Array[String], which: Column) -> void:
	side = which
	_fighters = fighters
	_labels = labels
	for fighter in fighters:
		_tracks.append(MatchHud.HealthTrack.new(fighter))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var total := HEIGHT * fighters.size() + GAP * maxf(fighters.size() - 1, 0)
	if side == Column.ENEMIES:
		anchor_left = 1.0
		anchor_right = 1.0
		offset_left = -10.0 - WIDTH
		offset_right = -10.0
		offset_top = 6.0
	else:
		offset_left = 10.0
		offset_right = 10.0 + WIDTH
		offset_top = 6.0 + MatchHud.PlayerPlate.HEIGHT + GAP
	offset_bottom = offset_top + total

func fighter_count() -> int:
	return _fighters.size()

func _process(delta: float) -> void:
	_time += delta
	for track in _tracks:
		(track as MatchHud.HealthTrack).step(delta)
	queue_redraw()

func _draw() -> void:
	var mirrored := side == Column.ENEMIES
	for index in range(_fighters.size()):
		var fighter := _fighters[index]
		if not is_instance_valid(fighter):
			continue
		var track := _tracks[index] as MatchHud.HealthTrack
		var alive := track.health != null and track.health.is_alive()
		var abilities := fighter.get_node_or_null("AbilityController") as AbilityController
		var element := abilities.get_element() if abilities != null else null
		var element_id: StringName = element.element_id if element != null else &""
		var color := UiKit.element_color(element_id)
		var fade := 1.0 if alive else 0.4
		var top := index * (HEIGHT + GAP)
		var plate := Rect2(Vector2(0.0, top), Vector2(WIDTH, HEIGHT))
		MatchHud.draw_round_rect(self, plate, 8, Color(MatchHud.TILE_BG, MatchHud.TILE_BG.a * (0.7 + 0.3 * fade)))
		# Team stripe on the outer edge.
		var team := ALLY_COLOR if side == Column.ALLIES else ENEMY_COLOR
		var stripe_x := WIDTH - 4.0 if mirrored else 0.0
		MatchHud.draw_round_rect(self, Rect2(Vector2(stripe_x, top + 6.0), Vector2(4.0, HEIGHT - 12.0)), 2, Color(team, 0.9 * fade))
		# Emblem tile.
		var tile := Rect2(Vector2(WIDTH - PAD - 4.0 - TILE if mirrored else PAD + 4.0, top + (HEIGHT - TILE) * 0.5), Vector2(TILE, TILE))
		MatchHud.draw_round_rect(self, tile, 7, Color(color.darkened(0.72), 0.9 * fade).lerp(Color.WHITE, track.flash * 0.2))
		MatchHud.draw_round_rect(self, tile, 7, Color(color.lightened(0.2), 0.5 * fade), 1.5)
		UiKit.draw_emblem(self, element_id, tile.get_center(), TILE * 0.3, Color(color.lightened(0.25), fade))
		# Name above, bar below.
		var inner_left := tile.end.x + 8.0 if not mirrored else 10.0
		var inner_right := WIDTH - 10.0 if not mirrored else tile.position.x - 8.0
		var bar_width := inner_right - inner_left
		var name := (element.display_name if element != null else String(fighter.name)).to_upper()
		var caption := _labels[index] if index < _labels.size() else ""
		var align := HORIZONTAL_ALIGNMENT_RIGHT if mirrored else HORIZONTAL_ALIGNMENT_LEFT
		MatchHud.text(self, Vector2(inner_left, top + 19.0), name, 14, Color(color.lightened(0.3), fade), bar_width, align)
		var caption_align := HORIZONTAL_ALIGNMENT_LEFT if mirrored else HORIZONTAL_ALIGNMENT_RIGHT
		MatchHud.text(self, Vector2(inner_left, top + 19.0), caption if alive else "OUT", 11,
				Color(team.lightened(0.3), 0.9) if alive else Color(1, 1, 1, 0.8), bar_width, caption_align)
		var bar := Rect2(Vector2(inner_left, top + 26.0), Vector2(bar_width, 8.0))
		MatchHud.draw_round_rect(self, bar, 4, Color(1, 1, 1, 0.08 * fade))
		if track.trail > track.shown:
			MatchHud.draw_round_rect(self, _part(bar, track.trail, mirrored), 4, Color(1.0, 0.92, 0.82, 0.5 * fade))
		if track.shown > 0.0:
			var low := track.shown < 0.25
			var pulse := 0.5 + 0.5 * sin(_time * 8.0)
			var fill := color.lerp(Color(1.0, 0.3, 0.25), 0.35 * pulse) if low else color
			MatchHud.draw_round_rect(self, _part(bar, track.shown, mirrored), 4, Color(fill.lerp(Color.WHITE, track.flash * 0.6), fade))

## `fraction` of `bar`, anchored at the emblem side (the right on mirrored enemy plates).
func _part(bar: Rect2, fraction: float, mirrored: bool) -> Rect2:
	var width := bar.size.x * clampf(fraction, 0.0, 1.0)
	var x := bar.position.x if not mirrored else bar.end.x - width
	return Rect2(Vector2(x, bar.position.y), Vector2(width, bar.size.y))
