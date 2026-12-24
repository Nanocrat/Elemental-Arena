class_name FrostboundElements
extends ArenaElements
## How Frostbound Harbour answers the elements: Fire melts a thin sheet open, Water's frost closes a hole at once,
## Earth's heavy moves call the whale, Air turns the squall, Lightning charges a hanging anchor. Steel's
## blades can't strike scenery by themselves, so a sweep or a volley past an anchor sets it swinging here.

const FLAME: Array[String] = ["fire_ember_rush", "fire_coal_step", "fire_kiln", "fire_backdraft", "fire_comet_kick", "fire_phoenix_descent"]
const THROWN: Array[String] = ["steel_splinter", "steel_long_blade", "steel_wheel_cut"]
const NEAR_ANCHOR: float = 2.4

var sheets: Dictionary[String, FrostboundSheet] = {}
var anchors: Array[FrostboundAnchor] = []
var whale: FrostboundWhale
var squall: FrostboundSquall

func react(fighter: CharacterMovement, ability: AbilityDefinition, aim: AimContext) -> void:
	var move := move_name(ability)
	if move in FLAME:
		var sheet := _sheet_along(fighter, aim, FrostboundSheet.Stage.SOLID)
		if sheet != null:
			sheet.melt()
	if move in FROST:
		var sheet := _sheet_along(fighter, aim, FrostboundSheet.Stage.OPEN)
		if sheet != null:
			sheet.freeze()
	if move in QUAKE:
		whale.call_to(fighter.global_position)
	if move in WIND:
		squall.turn(flat_aim(aim))
	if move in SHOCK or move in THROWN:
		var spot := first_spot(fighter, aim, func(at: Vector3) -> bool: return _anchor_near(at) != null)
		if spot != Vector3.INF and move in SHOCK:
			_anchor_near(spot).charge(fighter)
		elif spot != Vector3.INF:
			_anchor_near(spot).loosen(fighter)

## The first sheet in that state along a cast.
func _sheet_along(fighter: CharacterMovement, aim: AimContext, state: FrostboundSheet.Stage) -> FrostboundSheet:
	var spot := first_spot(fighter, aim, func(at: Vector3) -> bool: return _sheet_at(at, state) != null)
	return _sheet_at(spot, state) if spot != Vector3.INF else null

func _sheet_at(at: Vector3, state: FrostboundSheet.Stage) -> FrostboundSheet:
	for sheet: FrostboundSheet in sheets.values():
		if sheet.stage == state and sheet.contains(at):
			return sheet
	return null

func _anchor_near(at: Vector3) -> FrostboundAnchor:
	for anchor in anchors:
		if Vector2(at.x - anchor.global_position.x, at.z - anchor.global_position.z).length() < NEAR_ANCHOR:
			return anchor
	return null
