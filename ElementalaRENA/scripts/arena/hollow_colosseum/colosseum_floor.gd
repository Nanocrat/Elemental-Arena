class_name ColosseumFloor
extends Node3D
## The Hollow Colosseum's moving floor. Every so often a gong sounds and the seams of the pieces about to
## move glow (WARNING); then stone grinds up or down (MOVING) into the next layout. A rising block lifts
## whoever stands on it and never hurts: it is a tool, not an attack.
## The host picks the layout; every peer moves the same blocks from that moment.

signal warned(next: Layout)
signal settled(now: Layout)
## An Earth fighter brought up one block on its own.
signal raised(block: Block)

enum Stage { CALM, WARNING, MOVING }
## HALL is how every round starts (standing stones and low walls); the others take turns after it.
enum Layout { HALL, STEPS, LANES, PIT }

const FIRST_AFTER: float = 30.0
const CALM_SECONDS: Vector2 = Vector2(40.0, 50.0)
const WARNING_SECONDS: float = 3.0
const MOVE_SECONDS: float = 1.3
## Name part of each kind of block -> the layouts it stands in.
const STANDS_IN: Dictionary = {
	"Monolith": [Layout.HALL, Layout.STEPS, Layout.LANES],
	"Low": [Layout.HALL, Layout.STEPS, Layout.LANES],
	"Platform": [Layout.STEPS],
	"Lane": [Layout.LANES],
}
## Sunk blocks end this far under the floor.
const CLEARANCE: float = 0.02
const RAISE_SECONDS: float = 0.8
const HOLD_SECONDS: float = 8.0

class Block:
	var kind: String
	var body: Node3D
	## How far down it goes, and how much of that it is down now and at the start of a move.
	var depth: float
	var down: float = 0.0
	var from: float = 0.0
	## Seconds an Earth fighter's quake still holds it up, outside its layouts.
	var held: float = 0.0

var stage: Stage = Stage.CALM
var layout: Layout = Layout.HALL
var next: Layout = Layout.HALL
var blocks: Array[Block] = []

var _clock: float = 0.0
var _calm_for: float = FIRST_AFTER

## Takes a greybox block (with its collision) and hangs it, and later its art, on a body that can move.
## Returns that body. Every block starts where the HALL layout has it.
func add_block(kind: String, mesh: MeshInstance3D) -> Node3D:
	var box := mesh.global_transform * mesh.get_aabb()
	var block := Block.new()
	block.kind = kind
	block.depth = box.size.y + CLEARANCE
	if kind == "Monolith":                       # a DojoBreakable owns its collision, so that stays on the mesh
		block.body = Node3D.new()
	else:
		var body := AnimatableBody3D.new()
		body.sync_to_physics = false              # it would undo the jumps set_layout makes for the navigation bake
		var shape := CollisionShape3D.new()
		var solid := BoxShape3D.new()
		solid.size = box.size
		shape.shape = solid
		shape.position = Vector3(0.0, box.size.y * 0.5, 0.0)
		body.add_child(shape)
		block.body = body
		for old in mesh.find_children("*", "StaticBody3D", true, false):
			old.free()
	block.body.name = "%s_%02d" % [kind, blocks.filter(func(b: Block) -> bool: return b.kind == kind).size() + 1]
	# Placed first: added at the origin, it would stand in the middle for rays until the next physics step.
	block.body.position = to_local(Vector3(box.get_center().x, box.position.y, box.get_center().z))
	add_child(block.body)
	Vfx.glide(block.body)
	mesh.reparent(block.body)
	blocks.append(block)
	_lower(block, 0.0 if stands(kind, Layout.HALL) else 1.0)
	block.body.reset_physics_interpolation()
	return block.body

static func stands(kind: String, where: Layout) -> bool:
	return where in STANDS_IN[kind]

## The blocks that would move to reach `where` from the current layout.
func movers(where: Layout) -> Array[Block]:
	return blocks.filter(func(b: Block) -> bool: return stands(b.kind, where) != stands(b.kind, layout))

## Starts the warning for `where` on every peer (host or offline only).
func begin(where: Layout) -> void:
	if stage == Stage.CALM and where != layout and multiplayer.is_server():
		_warn.rpc(where)

## Puts every block straight into place, without a warning (the navigation bake, tests, still stages).
func set_layout(where: Layout) -> void:
	stage = Stage.CALM
	layout = where
	next = where
	for block in blocks:
		block.held = 0.0
		_lower(block, 0.0 if stands(block.kind, where) else 1.0)

## Brings up the sunken block nearest to `at` for a few seconds (host or offline only). Not the standing
## stones: a broken one would come up as nothing.
func raise_near(at: Vector3, reach: float) -> void:
	if stage == Stage.MOVING or not multiplayer.is_server() or not is_physics_processing():
		return
	var nearest := -1
	for i in range(blocks.size()):
		var offset := blocks[i].body.global_position - at
		var away := Vector2(offset.x, offset.z).length()
		if blocks[i].kind != "Monolith" and blocks[i].down >= 1.0 and away < reach:
			reach = away
			nearest = i
	if nearest >= 0:
		_raise.rpc(nearest)

@rpc("authority", "call_local", "reliable")
func _raise(index: int) -> void:
	blocks[index].held = HOLD_SECONDS
	Sound.play(&"stone_slide", blocks[index].body.global_position, 0.0, 0.1)
	raised.emit(blocks[index])

func _hold_blocks(delta: float) -> void:
	for block in blocks:
		if block.held > 0.0 or (block.down < 1.0 and not stands(block.kind, layout)):
			block.held = maxf(block.held - delta, 0.0)
			_lower(block, move_toward(block.down, 0.0 if block.held > 0.0 else 1.0, delta / RAISE_SECONDS))

@rpc("authority", "call_local", "reliable")
func _warn(where: Layout) -> void:
	stage = Stage.WARNING
	next = where
	_clock = 0.0
	Sound.play(&"colosseum_gong", null, -2.0, 0.0)
	Sound.play(&"earth_rumble", null, -6.0, 0.0)
	warned.emit(where)

func _physics_process(delta: float) -> void:
	_clock += delta
	if stage != Stage.MOVING:
		_hold_blocks(delta)
	match stage:
		Stage.CALM:
			if _clock >= _calm_for and multiplayer.is_server():
				var choices: Array[Layout] = [Layout.STEPS, Layout.LANES, Layout.PIT]
				choices.erase(layout)
				begin(choices.pick_random())
		Stage.WARNING:
			if _clock >= WARNING_SECONDS:
				_clock = 0.0
				stage = Stage.MOVING
				for block in blocks:
					block.from = block.down
					block.held = 0.0
				Sound.play(&"colosseum_grind", null, 0.0, 0.0)
				ValleyHazard.shake(self, 0.35, Vector3.ZERO)
		Stage.MOVING:
			var t := minf(_clock / MOVE_SECONDS, 1.0)
			for block in blocks:
				_lower(block, lerpf(block.from, 0.0 if stands(block.kind, next) else 1.0, smoothstep(0.0, 1.0, t)))
			if t >= 1.0:
				stage = Stage.CALM
				layout = next
				_clock = 0.0
				_calm_for = randf_range(CALM_SECONDS.x, CALM_SECONDS.y)
				Sound.play(&"boulder_impact", null, -8.0, 0.0)
				settled.emit(layout)

func _lower(block: Block, amount: float) -> void:
	block.down = amount
	block.body.position.y = -block.depth * amount
