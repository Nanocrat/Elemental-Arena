class_name FrostboundHarbourBuilder
extends GreyboxArenaBuilder
## The reworked Frostbound Harbour: a frozen basin with a ship snapped in two across its open middle, a quay
## north, a breakwater south and four sheets of thin ice. `tools/blender/frostbound_harbour/greybox.py` gives the
## shapes, collision and markers (CLIFF_## is the foot of the boundary, FLOE_* and ANCHOR_## are for the hazards
## stage); FrostboundArt draws the finished look over it. The thin ice is solid for now: hazards are not in yet.
## Brief: Documentation/03 - Gameplay Systems/Frostbound Harbour.md.

const GREYBOX: String = "res://assets/environments/frostbound_harbour/harbour_greybox.glb"
const SHEET_CORNERS: int = 24

## Draw the finished art over a hidden greybox; off = the plain layout blocks.
@export var show_art: bool = false

## The thin sheets by name: A_1 and A_2 (opposite each other), B_1 and B_2.
var thin_ice: Dictionary[String, MeshInstance3D] = {}
var art: FrostboundArt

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
	_bake_navigation.call_deferred(AABB(Vector3(-42.0, -3.0, -40.0), Vector3(84.0, 14.0, 80.0)))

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
