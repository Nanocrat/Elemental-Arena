class_name FrostboundHarbourBuilder
extends GreyboxArenaBuilder
## The reworked Frostbound Harbour: a frozen basin with a ship snapped in two across its open middle, a quay
## north, a breakwater south and four sheets of thin ice. `tools/blender/frostbound_harbour/greybox.py` gives the
## shapes, collision and markers (CLIFF_## is the foot of the boundary, FLOE_* and ANCHOR_## are for the hazards);
## FrostboundArt draws the finished look over it. FrostboundWhale runs the hazards' clock: a breach breaks two sheets
## (FrostboundSheet), a squall follows (FrostboundSquall); anchors (FrostboundAnchor) swing when hit.
## Brief: Documentation/03 - Gameplay Systems/Frostbound Harbour.md.

const GREYBOX: String = "res://assets/environments/frostbound_harbour/harbour_greybox.glb"
const SHEET_CORNERS: int = 24

## Draw the finished art over a hidden greybox; off = the plain layout blocks.
@export var show_art: bool = false

## The thin sheets by name: A_1 and A_2 (opposite each other), B_1 and B_2.
var thin_ice: Dictionary[String, MeshInstance3D] = {}
var art: FrostboundArt
var sheets: Dictionary[String, FrostboundSheet] = {}
var anchors: Array[FrostboundAnchor] = []
var whale: FrostboundWhale
var squall: FrostboundSquall
var elements: FrostboundElements
var life: FrostboundLife
var sun: FrostboundSun

func _ready() -> void:
	marker_prefixes.append_array(["CLIFF_", "ANCHOR_", "FLOE_"])
	_begin(2)
	_load_greybox(GREYBOX, not show_art)
	_set_up_thin_ice()
	_build_cliff_boundary()
	if show_art:
		art = FrostboundArt.new()
		art.name = "FrostboundArt"
		_static_root.add_child(art)
		_add_steps(art)
	_build_hazards()
	if art != null:
		_bring_to_life()
	if MatchSettings.training_mode:
		stand_still()
	_bake_navigation.call_deferred(AABB(Vector3(-42.0, -3.0, -40.0), Vector3(84.0, 14.0, 80.0)))

## Fixed names, so online peers address the same nodes.
func _build_hazards() -> void:
	var names := thin_ice.keys()
	names.sort()
	for sheet_name: String in names:
		var centre := sheet_centre(sheet_name)
		var floes: Array[Vector3] = []
		for floe in markers("FLOE_"):
			if Vector2(marker(floe).x - centre.x, marker(floe).z - centre.z).length() < sheet_radii(sheet_name).x:
				floes.append(marker(floe))
		var sheet := FrostboundSheet.new()
		sheet.name = "Sheet_" + sheet_name
		add_child(sheet)
		sheet.setup(thin_ice[sheet_name], centre, sheet_radii(sheet_name), floes, sheet_name, art)
		sheets[sheet_name] = sheet
	squall = FrostboundSquall.new()
	squall.name = "Squall"
	squall.art = art
	add_child(squall)
	whale = FrostboundWhale.new()
	whale.name = "Whale"
	whale.art = art
	whale.sheets = sheets
	whale.squall = squall
	add_child(whale)
	for index in 2:
		var hangs := marker("ANCHOR_%02d" % (index + 1))
		var blocks: Array[Node3D] = []
		for block in _static_root.find_children("GB_Anchor*", "MeshInstance3D", true, false) + _static_root.find_children("GB_Chain*", "MeshInstance3D", true, false):
			var middle := (block as MeshInstance3D).global_transform * (block as MeshInstance3D).get_aabb().get_center()
			if Vector2(middle.x - hangs.x, middle.z - hangs.z).length() < 1.5:
				blocks.append(block)
		var drawn := art.piece("ART_Anchor_%d" % (index + 1)) if art != null else null
		var anchor := FrostboundAnchor.new()
		anchor.name = "Anchor_%d" % (index + 1)
		add_child(anchor)
		anchor.setup(drawn.global_position if drawn != null else hangs + Vector3.UP * (FrostboundAnchor.LENGTH + 1.1),
			blocks, drawn, art.piece("ART_Boom_%d" % (index + 1)) if art != null else null)
		anchors.append(anchor)
	elements = FrostboundElements.new()
	elements.name = "Elements"
	elements.sheets = sheets
	elements.anchors = anchors
	elements.whale = whale
	elements.squall = squall
	add_child(elements)

## Animals, sounds and the setting sun: looks only, never synced.
func _bring_to_life() -> void:
	sun = FrostboundSun.new()
	sun.name = "SettingSun"
	sun.art = art
	sun.squall = squall
	add_child(sun)
	sun.setup(get_parent())
	var spots: Array[Vector3] = [Vector3(-9.0, 6.0, -27.5), Vector3(9.0, 6.0, 27.5), Vector3(2.0, 6.0, -27.5), Vector3(-2.0, 6.0, 27.5), Vector3(14.0, 6.0, 27.5)]
	for ridge: Vector3 in [Vector3(7.0, 5.0, -6.0), Vector3(5.0, 5.0, 9.0)]:
		spots.append_array([ridge, Vector3(-ridge.x, ridge.y, -ridge.z)])
	for index in 2:
		var hook := anchors[index].global_position               # along the cargo boom, and the ship's rails near it
		var mast := art.piece("ART_Boom_%d" % (index + 1)).global_position
		for along: float in [0.25, 0.5, 0.75]:
			spots.append(Vector3(lerpf(mast.x, hook.x, along), hook.y + 3.0, lerpf(mast.z, hook.z, along)))
	life = FrostboundLife.new()
	life.name = "Life"
	add_child(life)
	life.setup(art, spots)
	life.follow(whale)

## A quiet harbour for training and the select stage: no whale, no wind, the anchors hang still, the sun waits.
func stand_still() -> void:
	whale.set_physics_process(false)
	squall.set_physics_process(false)
	for anchor in anchors:
		anchor.set_physics_process(false)
	if sun != null:
		sun.held = true

## Middle of a sheet's top (x, y, z) and its radii in x and z.
func sheet_centre(sheet: String) -> Vector3:
	var box := _sheet_box(sheet)
	return Vector3(box.get_center().x, box.end.y, box.get_center().z)

func sheet_radii(sheet: String) -> Vector2:
	var box := _sheet_box(sheet)
	return Vector2(box.size.x, box.size.z) * 0.5

## True when a point (x, z) is over a sheet, `margin` metres past its edge included.
func over_thin_ice(at: Vector3, margin: float = 0.0) -> bool:
	for sheet in thin_ice:
		var offset := at - sheet_centre(sheet)
		var radii := sheet_radii(sheet) + Vector2.ONE * margin
		if Vector2(offset.x / radii.x, offset.z / radii.y).length() < 1.0:
			return true
	return false

func _sheet_box(sheet: String) -> AABB:
	var mesh := thin_ice[sheet]
	return mesh.global_transform * mesh.get_aabb()

## Takes the sheets, and the basins under them, out of the path map: it is baked once, and a path must still
## hold when the ice is gone.
func _set_up_thin_ice() -> void:
	for node in _static_root.find_children("GB_ThinIce_*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var sheet := String(mesh.name).trim_prefix("GB_ThinIce_")
		mesh.reparent(self)
		thin_ice[sheet] = mesh
		var centre := sheet_centre(sheet)
		var radii := sheet_radii(sheet)
		var corners := PackedVector3Array()
		for i in SHEET_CORNERS:
			corners.append(Vector3(cos(TAU * i / SHEET_CORNERS) * radii.x, 0.0, sin(TAU * i / SHEET_CORNERS) * radii.y))
		var hole := NavigationObstacle3D.new()
		hole.name = "NoPath_" + sheet
		hole.vertices = corners
		hole.height = 3.0
		hole.affect_navigation_mesh = true
		hole.avoidance_enabled = false
		_static_root.add_child(hole)
		hole.global_position = centre + Vector3.DOWN * 2.0
	if thin_ice.size() != 4:
		push_error("Frostbound Harbour needs four thin sheets, found %d" % thin_ice.size())
