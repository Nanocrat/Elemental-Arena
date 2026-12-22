class_name CinderCalderaBuilder
extends GreyboxArenaBuilder
## The reworked Cinder Caldera: a crater with an open middle, a lava channel down each side and a raised
## terrace beyond each. Greybox stage: `tools/blender/cinder_caldera/greybox.py` gives the shapes, collision
## and markers (LAVA_W_## / LAVA_E_## are the channels' centre lines, CLIFF_## the foot of the cliffs).
## It also sets up the hazards: eruption, lava bombs, toppling columns, steam vents and element reactions.
## Brief: Documentation/03 - Gameplay Systems/Cinder Caldera.md.

const GREYBOX: String = "res://assets/environments/cinder_caldera/caldera_greybox.glb"
## Draw the finished art over a hidden greybox; off = the plain layout blocks.
@export var show_art: bool = false

const LAVA_HALF: float = 2.5
## The hop out of the lava lands this far past its edge.
const BANK_MARGIN: float = 1.0
## Stone arch over the lava, as the AI sees it: half its length along x and half its width.
const ARCH_HALF_LENGTH: float = 5.5
const ARCH_HALF_WIDTH: float = 1.9

var lava: Array[LavaChannel] = []
var art: CalderaArt
var eruption: CinderEruption
var vents: Array[CinderVent] = []
var columns: Array[CinderColumn] = []
var elements: CinderElements

func _ready() -> void:
	marker_prefixes.append_array(["LAVA_", "CLIFF_", "ARCH_", "VENT_", "COLUMN_"])
	_begin(2)
	_load_greybox(GREYBOX, not show_art)
	_build_lava("W")
	_build_lava("E")
	_build_cliff_boundary()
	if show_art:
		_build_art()
	_build_hazards()
	_bake_navigation.call_deferred(AABB(Vector3(-44.0, -3.0, -44.0), Vector3(88.0, 14.0, 88.0)))

func _build_art() -> void:
	art = CalderaArt.new()
	art.name = "CalderaArt"
	_static_root.add_child(art)
	var mouths: Array[Vector3] = []
	for marker_name in markers("VENT_"):
		mouths.append(marker(marker_name))
	art.build(lava, mouths)

## Everything here is made in a fixed order with fixed names, so online peers address the same nodes.
func _build_hazards() -> void:
	for side: String in ["W", "E"]:
		var sheet := CalderaArt.hazard_mesh("HZ_LavaRisen_" + side)
		var body := StaticBody3D.new()
		body.name = "Crust" + side
		var shape := CollisionShape3D.new()
		shape.shape = sheet.create_trimesh_shape()
		body.add_child(shape)
		body.process_mode = Node.PROCESS_MODE_DISABLED         # leaves the physics world until the lava cools
		body.disable_mode = CollisionObject3D.DISABLE_MODE_REMOVE
		add_child(body)
		lava[0 if side == "W" else 1].crust = body
	eruption = CinderEruption.new()
	eruption.name = "Eruption"
	eruption.lava = lava
	eruption.art = art
	add_child(eruption)
	var mouths := markers("VENT_")
	for i in mouths.size():
		var vent := CinderVent.new()
		vent.name = mouths[i]
		add_child(vent)
		vent.setup(marker(mouths[i]), CinderVent.EVERY * i / mouths.size())
		vents.append(vent)
	var blocks := _static_root.find_children("GB_Column*", "MeshInstance3D", true, false)
	for marker_name in markers("COLUMN_"):
		var at := marker(marker_name)
		for node in blocks:
			var block := node as MeshInstance3D
			var middle := (block.global_transform * block.get_aabb()).get_center()
			if Vector2(middle.x - at.x, middle.z - at.z).length() < 1.0:
				var column := CinderColumn.new()
				column.name = marker_name.capitalize().replace(" ", "")
				add_child(column)
				column.setup(at, block, art.piece("ART_Column_" + marker_name.trim_prefix("COLUMN_")) if art != null else block)
				columns.append(column)
	elements = CinderElements.new()
	elements.name = "Elements"
	elements.lava = lava
	elements.vents = vents
	elements.columns = columns
	elements.eruption = eruption
	elements.art = art
	add_child(elements)

func _build_lava(side: String) -> void:
	var channel := LavaChannel.new()
	channel.name = "Lava" + side
	channel.course = _course("LAVA_%s_" % side)
	channel.half_width = LAVA_HALF
	channel.surface_y = marker("LAVA_%s_01" % side).y
	channel.reach = 41.0
	for i in range(channel.course.size()):
		var at := channel.course[i]
		var along := (channel.course[mini(i + 1, channel.course.size() - 1)] - channel.course[maxi(i - 1, 0)]).normalized()
		var inward := Vector2(along.y, -along.x)
		channel.bank.append(at + inward * (channel.half_at(at) + BANK_MARGIN))
	var arch := marker("ARCH_" + side)
	channel.bridges.append(Vector4(arch.x, arch.z, 1.0, 0.0))
	channel.bridge_half_length = ARCH_HALF_LENGTH
	channel.bridge_half_width = ARCH_HALF_WIDTH
	add_child(channel)
	lava.append(channel)

## The lava sheets are only drawn: whoever falls in sinks to the bed, where LavaChannel scorches them.
func _load_greybox(path: String, visible_blocks: bool) -> void:
	super(path, visible_blocks)
	for sheet in _static_root.find_children("GB_Lava*", "MeshInstance3D", true, false):
		for body in sheet.find_children("*", "StaticBody3D", true, false):
			body.free()
