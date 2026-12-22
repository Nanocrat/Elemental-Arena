class_name SquadPlates
extends Control
## Free-for-all and teams: a small plate (InkPlate) for every other fighter. ALLIES stack under
## your plate on the left; ENEMIES on the right, where the rival's plate sits in a duel.

enum Column { ALLIES, ENEMIES }

const ALLY_COLOR: Color = Color(0.35, 0.7, 1.0)
const ENEMY_COLOR: Color = Color(1.0, 0.3, 0.25)
## With "Team marks" on: light blue against dark red, at least 3 to 1 in brightness for normal
## vision and simulated protanopia, deuteranopia and tritanopia.
const MARKED_ALLY_COLOR: Color = Color("6cc4ff")
const MARKED_ENEMY_COLOR: Color = Color("9c2400")

var _fighters: Array[Node3D] = []
var _plates: Array[InkPlate] = []

static func team_color(ally: bool) -> Color:
	if MatchSettings.team_marks:
		return MARKED_ALLY_COLOR if ally else MARKED_ENEMY_COLOR
	return ALLY_COLOR if ally else ENEMY_COLOR

## "Team marks": a disc for you and your allies, a cross for enemies.
static func draw_mark(canvas: CanvasItem, at: Vector2, ally: bool, radius: float) -> void:
	var color := team_color(ally)
	for layer in [[7.0, InkKit.PAPER], [4.6, InkKit.INK], [2.6, color]]:
		if ally:
			canvas.draw_circle(at, radius - 1.0 + float(layer[0]) * 0.5 - 1.3, layer[1], true, -1.0, true)
		else:
			for way: Vector2 in [Vector2.ONE, Vector2(1.0, -1.0)]:
				var arm := way * (radius * 0.72 + float(layer[0]) * 0.25)
				canvas.draw_line(at - arm, at + arm, layer[1], layer[0], true)

## `fighters` in display order.
func setup(fighters: Array[Node3D], side: Column) -> void:
	_fighters = fighters
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var enemies := side == Column.ENEMIES
	for index in range(fighters.size()):
		var plate := InkPlate.new()
		plate.setup(fighters[index], InkPlate.Size.SMALL, enemies, not enemies)
		plate.position.y = index * InkPlate.ROW_HEIGHT
		add_child(plate)
		_plates.append(plate)
	size = Vector2(_plates[0].size.x, InkPlate.ROW_HEIGHT * fighters.size())
	if enemies:
		anchor_left = 1.0
		anchor_right = 1.0
		offset_left = -MatchHud.SIDE - size.x
		offset_right = -MatchHud.SIDE
		offset_top = MatchHud.TOP
	else:
		offset_left = MatchHud.SIDE
		offset_top = MatchHud.TOP + InkPlate.BIG_SIZE.y + 8.0
	offset_bottom = offset_top + InkPlate.ROW_HEIGHT * fighters.size()

func fighter_count() -> int:
	return _fighters.size()

func plate_of(fighter: Node3D) -> InkPlate:
	return _plates[_fighters.find(fighter)]

func refresh(delta: float, hud: MatchHud) -> void:
	for index in range(_plates.size()):
		# Read untyped: a fighter who left the match is a freed object.
		var fighter: Variant = _fighters[index]
		_plates[index].refresh(delta, hud.pigment_of(fighter) if is_instance_valid(fighter) else InkKit.WASH)
