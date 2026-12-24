class_name StoneArenaBuilder
extends GreyboxArenaBuilder
## The reworked Stone Arena: a quarry colosseum with an octagonal floor (44 m across the flats) inside
## a +2.5 m terrace ring, team gates north (B) and south (A), four diagonal ramps, low-wall cover
## and breakable standing stones that regrow. Two GLBs from Blender: the hidden **greybox**
## (`tools/blender/stone_arena/greybox.py`: collision and markers) and the visible **art**
## (`build_stone_art.py`: the stone kit placed on the greybox layout, LIGHT_* empties for braziers and
## obelisk crystals). Brief: Documentation/03 - Gameplay Systems/Stone Arena.md.

const GREYBOX: String = "res://assets/environments/stone_arena/stone_greybox.glb"
const ART: String = "res://assets/environments/stone_arena/stone_art.glb"
const TEXTURE_DIR: String = "res://assets/materials/textures/stone_arena/"
## Obelisk crystal light colours by element (LIGHT_Crystal_<Element>).
const CRYSTAL_COLORS: Dictionary = {"Fire": Color(1.0, 0.45, 0.2), "Water": Color(0.3, 0.7, 1.0),
	"Earth": Color(0.65, 0.9, 0.35), "Air": Color(0.9, 0.95, 1.0)}
## Apothem of the invisible octagonal boundary (the terrace's back edge, greybox TERRACE_A + 0.5).
const BOUNDARY_APOTHEM: float = 30.0
## Terrace top height (greybox TERRACE_Y).
const TERRACE_Y: float = 2.5
## Standing stones (GB_Break_Monolith_##): health and seconds until they rise again after breaking.
const MONOLITH_HEALTH: float = 90.0
const MONOLITH_REGROW_SECONDS: float = 12.0

## Debug: draw the greybox blocks instead of the art.
@export var show_greybox: bool = false

var _art: Node3D

func _ready() -> void:
	_begin(2)
	_load_greybox(GREYBOX, show_greybox)
	if not show_greybox:
		_art = _load_art_scene(ART, TEXTURE_DIR, "Stone_")
		if _art != null:
			_add_lights(_art)
	_build_octagon_boundary(BOUNDARY_APOTHEM)
	_add_breakables()
	var reach := BOUNDARY_APOTHEM + 1.0
	_bake_navigation.call_deferred(AABB(Vector3(-reach, -2.0, -reach), Vector3(reach * 2.0, 12.0, reach * 2.0)))

## The standing stones break under attacks and regrow (owner 2026-12-11). Nav is baked with them in place.
func _add_breakables() -> void:
	for node in _static_root.find_children("GB_Break_Monolith_*", "MeshInstance3D", true, false):
		var art_stone: Node3D = null
		if _art != null:   # GB_Break_Monolith_03 is drawn by ART_Monolith_03; it hides and rises with the block
			art_stone = _art.find_child(String(node.name).replace("GB_Break_", "ART_"), true, false) as Node3D
		var breakable := DojoBreakable.attach(node as MeshInstance3D, art_stone, null, MONOLITH_HEALTH, MONOLITH_REGROW_SECONDS)
		breakable.debris_colors = [Color(0.36, 0.38, 0.37), Color(0.62, 0.58, 0.5)]

## Warm omni lights at the gate braziers and small coloured glows at the obelisk crystals. The open-air
## floor is lit by the sun and the sky; these only add warmth at the gates and colour on the terrace.
func _add_lights(art: Node3D) -> void:
	var lights := Node3D.new()
	lights.name = "Lights"
	add_child(lights)
	for node in art.find_children("LIGHT_*", "Node3D", true, false):
		var marker := node as Node3D
		var light := OmniLight3D.new()
		light.name = String(marker.name)
		if light.name.begins_with("LIGHT_Brazier"):
			light.light_color = Color(1.0, 0.62, 0.32)
			light.light_energy = 1.6
			light.omni_range = 9.0
		else:
			light.light_color = CRYSTAL_COLORS.get(light.name.trim_prefix("LIGHT_Crystal_"), Color.WHITE)
			light.light_energy = 1.0
			light.omni_range = 5.0
			light.shadow_enabled = false
		lights.add_child(light)
		light.global_position = marker.global_position

## Tall invisible walls on the octagon's eight flats (normals along the axes and diagonals), so nobody
## climbs onto the seating behind the terrace.
func _build_octagon_boundary(apothem: float) -> void:
	var body := StaticBody3D.new()
	body.name = "Boundary"
	add_child(body)
	var face_length := 2.0 * apothem * tan(PI / 8.0) + 2.0
	for k in range(8):
		var angle := PI / 4.0 * k
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.0, 60.0, face_length)
		shape.shape = box
		shape.position = Vector3(cos(angle) * (apothem + 0.5), 20.0, sin(angle) * (apothem + 0.5))
		shape.rotation.y = -angle
		body.add_child(shape)
