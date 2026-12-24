class_name ColosseumBuilder
extends GreyboxArenaBuilder
## The Hollow Colosseum (second Stone Arena rework): the approved octagon floor and terrace ring inside a
## hollowed mesa, with a solid vault, a skylight, four giants, breakable standing stones and a floor that
## moves (ColosseumFloor). Hidden greybox from `tools/blender/hollow_colosseum/greybox.py` = collision and
## markers. Brief: Documentation/03 - Gameplay Systems/Stone Arena.md.

const GREYBOX: String = "res://assets/environments/hollow_colosseum/colosseum_greybox.glb"
## Apothem of the invisible octagonal boundary (the terrace's back edge).
const BOUNDARY_APOTHEM: float = 30.0
const TERRACE_Y: float = 2.5
## The skylight's invisible lid: nobody leaves through the roof.
const LID: AABB = AABB(Vector3(-12.0, 27.0, -12.0), Vector3(24.0, 2.0, 24.0))
const MONOLITH_HEALTH: float = 90.0
const MONOLITH_REGROW_SECONDS: float = 12.0
const NAV_AREA: AABB = AABB(Vector3(-31.0, -0.6, -31.0), Vector3(62.0, 8.0, 62.0))

## Draw the finished art over a hidden greybox; off = the plain layout blocks.
@export var show_art: bool = false

var moving_floor: ColosseumFloor
## Null while only the plain blocks are drawn.
var art: ColosseumArt
## Null while only the plain blocks are drawn.
var life: ColosseumLife
var braziers: Array[ColosseumBrazier] = []
var elements: ColosseumElements
## One navigation mesh per ColosseumFloor.Layout.
var _nav_meshes: Array[NavigationMesh] = []

func _ready() -> void:
	marker_prefixes.append("GIANT_")
	_begin(2)
	_load_greybox(GREYBOX, not show_art)
	_build_boundary()
	moving_floor = ColosseumFloor.new()
	moving_floor.name = "MovingFloor"
	_static_root.add_child(moving_floor)
	if show_art:
		art = ColosseumArt.new()
		art.name = "ColosseumArt"
		add_child(art)
		art.build(get_node("../Sun") as DirectionalLight3D)
		_add_steps(art)
		art.follow(moving_floor)
		life = ColosseumLife.new()
		life.name = "ColosseumLife"
		add_child(life)
		life.setup(art.piece("ART_Pool").get_aabb().get_center(), art.piece("ART_SandFall").get_aabb().get_center())
		life.follow(moving_floor)
	for kind: String in ColosseumFloor.STANDS_IN:
		var stem := "GB_Break_Monolith" if kind == "Monolith" else "GB_Move_" + kind
		for node in _static_root.find_children(stem + "_*", "MeshInstance3D", true, false):
			var block := node as MeshInstance3D
			moving_floor.add_block(kind, block)
			var piece := art.ride(moving_floor.blocks.back()) if show_art else null
			if kind == "Monolith":
				DojoBreakable.attach(block, piece, null, MONOLITH_HEALTH, MONOLITH_REGROW_SECONDS).debris_colors = [Color(0.36, 0.38, 0.37), Color(0.62, 0.58, 0.5)]
	moving_floor.settled.connect(func(now: ColosseumFloor.Layout) -> void: _nav_region.navigation_mesh = _nav_meshes[now])
	_build_braziers()
	if MatchSettings.training_mode:
		stand_still()
	_bake_layouts.call_deferred()

## Fixed names, so online peers address the same nodes. Not under the navigation root: nobody walks up there.
func _build_braziers() -> void:
	var hooks := markers("HAZARD_Brazier_")
	for i in range(hooks.size()):
		var brazier := ColosseumBrazier.new()
		brazier.name = "Brazier_%02d" % (i + 1)
		add_child(brazier)
		var at := marker("HAZARD_Brazier_%02d" % (i + 1))
		if show_art:
			var coals := art.make_fire(7, 0.8, 3.1, 19.0)
			coals.global_position = at + Vector3.UP * 0.55
			brazier.setup(at, art.piece("ART_Brazier_%02d" % (i + 1)), art.piece("ART_Chain_%02d" % (i + 1)), coals, art.make_fire(18, ColosseumBrazier.BURN_RADIUS - 0.3, 2.0, 9.0))
		else:
			brazier.setup(at)
		braziers.append(brazier)
	elements = ColosseumElements.new()
	elements.name = "Elements"
	elements.braziers = braziers
	elements.moving_floor = moving_floor
	add_child(elements)

## A quiet arena for training and the select stage: the floor stays as it is, the braziers stay up and the
## sun stands still (so nothing puts the bats up either).
func stand_still() -> void:
	moving_floor.set_physics_process(false)
	for brazier in braziers:
		brazier.set_physics_process(false)
	if art != null:
		art.hold_sun()

## Reads the solid geometry of every floor layout at once (blocks jump there and back within this call),
## then bakes the four meshes in the background. Fighters on foot are routed by the current layout's mesh.
func _bake_layouts() -> void:
	if not is_inside_tree():                                     # the menu swaps stages at once
		return
	var waiting := [ColosseumFloor.Layout.size()]
	for where: ColosseumFloor.Layout in ColosseumFloor.Layout.values():
		moving_floor.set_layout(where)
		var geometry := NavigationMeshSourceGeometryData3D.new()
		var nav_mesh := _nav_settings(NAV_AREA)
		NavigationServer3D.parse_source_geometry_data(nav_mesh, geometry, _nav_region)
		_nav_meshes.append(nav_mesh)
		NavigationServer3D.bake_from_source_geometry_data_async(nav_mesh, geometry, func() -> void:
			waiting[0] -= 1
			if waiting[0] == 0 and is_instance_valid(self):
				_nav_region.navigation_mesh = _nav_meshes[moving_floor.layout]
				add_to_group(&"navigation_ready")
				navigation_ready.emit())
	moving_floor.set_layout(ColosseumFloor.Layout.HALL)

## Tall invisible walls on the octagon's eight flats, and the lid over the skylight.
func _build_boundary() -> void:
	var body := StaticBody3D.new()
	body.name = "Boundary"
	add_child(body)
	var length := 2.0 * BOUNDARY_APOTHEM * tan(PI / 8.0) + 2.0
	for k in range(8):
		var angle := PI / 4.0 * k
		_wall(body, Vector3(1.0, 60.0, length), Vector3(cos(angle) * (BOUNDARY_APOTHEM + 0.5), 20.0, sin(angle) * (BOUNDARY_APOTHEM + 0.5)), -angle)
	_wall(body, LID.size, LID.get_center(), 0.0)

func _wall(body: StaticBody3D, size: Vector3, at: Vector3, yaw: float) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = at
	shape.rotation.y = yaw
	body.add_child(shape)
