class_name CastleBuilder
extends RefCounted
## The Valley's gothic castle, cut into the north cliff behind the rival's spawn, assembled from the
## Blender castle kit (`assets/environments/castle_kit.glb`, made by `tools/blender/build_castle_kit.py`).
##
## Three floors joined by stairs:
## - Ground: a causeway through an archway between spires and statues to the gate, then the grand
##   hall: carpet, braziers, chandeliers, torches and two rows of pillars.
## - Terrace (+3 m): the throne at the back of the hall, up a wide central staircase.
## - Galleries (+6 m): walkways along both hall walls, reached by stairs from the terrace, each with
##   a balcony over the hall. A library on the west gallery, a storeroom on the east.
## Every visible piece comes from the kit; collision is added here (boxes and hulls where they fit,
## exact trimesh for walls with openings), so the visible and solid castle can't drift apart.

const KIT: String = "res://assets/environments/castle_kit.glb"

## Hall interior half width and the z range the castle covers (world space).
const HALL_HALF: float = 12.0
const WALL: float = 2.1
const FRONT_Z: float = -36.0
const BACK_Z: float = -74.1
const WALL_HEIGHT: float = 10.5
const CAUSEWAY_START_Z: float = -25.0
## Footprint used to flatten terrain and keep trees and rocks out (x half width, z min, z max).
const FOOTPRINT: Rect2 = Rect2(-24.0, -80.0, 48.0, 54.0)
## Upper floors, measured from the hall floor.
const TERRACE_HEIGHT: float = 3.0
const TERRACE_FRONT_Z: float = -66.0
const GALLERY_HEIGHT: float = 6.0
const GALLERY_INNER: float = 8.0

## Walls sink this far below the floor so they meet the terrain outside without a gap.
const SINK: float = 0.5

## TRIMESH is exact but hollow (a fighter knocked through a face ends up stuck inside), so it is kept
## for big architecture whose walls are thick; free-standing stonework uses PARTS instead: a solid
## convex decomposition that always pushes fighters back out.
enum Collide { NONE, BOX, CONVEX, TRIMESH, PARTS }

## How each kit piece collides; pieces not listed are decoration only.
const COLLISION: Dictionary = {
	"Hall_Gate": Collide.TRIMESH, "Hall_Wall_Window": Collide.TRIMESH, "Hall_Back": Collide.TRIMESH,
	"Gable": Collide.TRIMESH, "Roof_Hall": Collide.TRIMESH, "Archway": Collide.TRIMESH, "Balcony": Collide.TRIMESH,
	"Tower_Square_Large": Collide.TRIMESH, "Tower_Round_Large": Collide.TRIMESH, "Tower_Round": Collide.TRIMESH,
	"Floor_Tile": Collide.BOX, "Platform": Collide.BOX, "Railing": Collide.BOX, "Table": Collide.BOX, "Chair": Collide.BOX,
	"Bookshelf": Collide.BOX, "Crate": Collide.BOX, "Chest": Collide.BOX,
	"Spire": Collide.CONVEX, "Statue": Collide.CONVEX, "Gargoyle": Collide.CONVEX, "Pedestal": Collide.CONVEX,
	"Throne": Collide.CONVEX, "Hall_Pillar": Collide.CONVEX, "Barrel": Collide.CONVEX, "Brazier": Collide.CONVEX,
	"Rubble": Collide.CONVEX,
	"Ruin_Arch": Collide.PARTS, "Ruin_Wall": Collide.PARTS, "Ruin_Column_Fallen": Collide.PARTS,
"Ruin_Column": Collide.CONVEX, "Ruin_Column_Broken": Collide.CONVEX, "Ruin_Column_Stump": Collide.CONVEX,
	"Ruin_Pillar_Tall": Collide.CONVEX, "Ruin_Pillar_Broken": Collide.CONVEX, "Ruin_Pillar_Short": Collide.CONVEX,
	"Lake_Bridge": Collide.TRIMESH, "Giant_Statue": Collide.PARTS,
	"Rock_Boulder_Large": Collide.CONVEX, "Rock_Boulder": Collide.CONVEX, "Rock_Small": Collide.CONVEX,
	"Standing_Stone": Collide.CONVEX, "Stone_Slab": Collide.CONVEX,
}

static var _meshes: Dictionary = {}
static var _shapes: Dictionary = {}

var _root: Node3D
var _floor: float = 0.0

## Builds the castle under `parent`; `ground` is the flattened terrain height under it.
func build(parent: Node3D, ground: float, _detail: Texture2D) -> Node3D:
	_root = Node3D.new()
	_root.name = "Castle"
	parent.add_child(_root)
	_floor = ground + 0.45
	if _meshes.is_empty():
		_load_kit()
	_approach()
	_shell()
	_ground_floor()
	_terrace()
	_galleries()
	_lights()
	return _root

## True when x/z is on or right around the castle (no trees, rocks or burning grass there).
static func covers(x: float, z: float, margin: float = 0.0) -> bool:
	return FOOTPRINT.grow(margin).has_point(Vector2(x, z))

# --- Kit --------------------------------------------------------------------------------

## Loads every kit mesh and gives it game materials: toon-shaded painted textures with an ink
## outline, glowing stained glass, and unshaded flames.
static func _load_kit() -> void:
	var scene := load(KIT) as PackedScene
	if scene == null:
		push_error("Missing castle kit at %s" % KIT)
		return
	var converted: Dictionary = {}
	var root := scene.instantiate()
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		var mesh := instance.mesh.duplicate() as Mesh
		for surface in range(mesh.get_surface_count()):
			var source := mesh.surface_get_material(surface) as BaseMaterial3D
			if source == null:
				continue
			if not converted.has(source.resource_name):
				converted[source.resource_name] = _game_material(source)
			mesh.surface_set_material(surface, converted[source.resource_name])
		_meshes[String(instance.name)] = mesh
	root.free()

static func _game_material(source: BaseMaterial3D) -> Material:
	match source.resource_name:
		"Glass":
			var glass := StandardMaterial3D.new()
			glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			glass.albedo_texture = source.albedo_texture
			glass.albedo_color = Color(1.25, 1.1, 1.15)
			return glass
		"Glow":
			var flame := StandardMaterial3D.new()
			flame.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			flame.albedo_color = Color(1.0, 0.58, 0.22)
			return flame
	var toon := ToonStyle.to_toon(source, 0.0016, ToonStyle.INK, false)
	return toon if toon != null else source

## Solid convex pieces approximating a concave mesh (cached per kind).
static func _parts(kind: String) -> Array:
	var key := kind + ":parts"
	if not _shapes.has(key):
		var settings := MeshConvexDecompositionSettings.new()
		settings.max_convex_hulls = 24
		settings.resolution = 50000
		# Only MeshInstance3D can decompose: build one, let it add its collision body, keep the shapes.
		var probe := MeshInstance3D.new()
		probe.mesh = _meshes[kind]
		probe.create_multiple_convex_collisions(settings)
		var parts: Array = []
		for shape_node in probe.find_children("*", "CollisionShape3D", true, false):
			parts.append((shape_node as CollisionShape3D).shape)
		probe.free()
		if parts.is_empty():  # decomposition unavailable: fall back to one hull rather than none
			parts.append(_shape(kind, Collide.CONVEX))
		_shapes[key] = parts
	return _shapes[key]

static func _shape(kind: String, mode: int) -> Shape3D:
	var key := "%s:%d" % [kind, mode]
	if not _shapes.has(key):
		var mesh: Mesh = _meshes[kind]
		match mode:
			Collide.TRIMESH:
				_shapes[key] = mesh.create_trimesh_shape()
			Collide.CONVEX:
				_shapes[key] = mesh.create_convex_shape(true, true)
			_:
				var box := BoxShape3D.new()
				box.size = mesh.get_aabb().size
				_shapes[key] = box
	return _shapes[key]

## Places a kit piece; `at.y` is measured from the castle floor. At yaw 0 a piece's front faces +z
## (toward the valley). Colliding pieces may only be scaled uniformly.
func _piece(kind: String, at: Vector3, yaw: float = 0.0, scale: float = 1.0) -> Node3D:
	return place(kind, _root, at + Vector3(0.0, _floor, 0.0), yaw, scale)

## A kit mesh by name, for visuals the caller sizes itself (e.g. outcrops stretched to a collision box).
static func kit_mesh(kind: String) -> Mesh:
	if _meshes.is_empty():
		_load_kit()
	return _meshes.get(kind)

## Places a kit piece under any parent (used by the valley ruins too), with its collision.
static func place(kind: String, parent: Node3D, position: Vector3, yaw: float = 0.0, scale: float = 1.0) -> Node3D:
	if _meshes.is_empty():
		_load_kit()
	if not _meshes.has(kind):
		push_error("Castle kit has no piece %s" % kind)
		return null
	var visual := MeshInstance3D.new()
	visual.mesh = _meshes[kind]
	var node: Node3D = visual
	var mode: int = COLLISION.get(kind, Collide.NONE)
	if mode != Collide.NONE:
		var body := StaticBody3D.new()
		for part in (_parts(kind) if mode == Collide.PARTS else [_shape(kind, mode)]):
			var shape := CollisionShape3D.new()
			shape.shape = part
			if mode == Collide.BOX:
				shape.position = (_meshes[kind] as Mesh).get_aabb().get_center()
			body.add_child(shape)
		body.add_child(visual)
		node = body
	node.name = kind
	parent.add_child(node)
	node.position = position
	node.rotation.y = yaw
	node.scale = Vector3.ONE * scale
	return node

## A decorative piece stretched non-uniformly (no collision).
func _stretched(kind: String, at: Vector3, yaw: float, scale: Vector3) -> void:
	var visual := MeshInstance3D.new()
	visual.mesh = _meshes[kind]
	visual.name = kind
	_root.add_child(visual)
	visual.position = at + Vector3(0.0, _floor, 0.0)
	visual.rotation.y = yaw
	visual.scale = scale

## Invisible walkable slope from `from` up to `to` (floor-relative), `width` wide: stairs and steps.
func _ramp(from: Vector3, to: Vector3, width: float) -> void:
	var run := Vector2(to.x - from.x, to.z - from.z)
	var side := Vector3(-run.y, 0.0, run.x).normalized() * width * 0.5
	var points := PackedVector3Array()
	for s: float in [-1.0, 1.0]:
		points.append(from + side * s)
		points.append(Vector3(to.x, from.y, to.z) + side * s)
		points.append(to + side * s)
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	var body := StaticBody3D.new()
	body.name = "Ramp"
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	_root.add_child(body)
	body.position = Vector3(0.0, _floor, 0.0)

## Kit stairs (10 steps, 3 m up over 4.5 m) starting at `at` and climbing along `yaw`
## (yaw 0 climbs toward +x), with a walkable ramp under the steps.
func _stairs(kind: String, at: Vector3, yaw: float, width: float) -> void:
	var visual := MeshInstance3D.new()
	visual.mesh = _meshes[kind]
	visual.name = kind
	_root.add_child(visual)
	visual.position = at + Vector3(0.0, _floor, 0.0)
	visual.rotation.y = yaw
	var forward := Vector3(cos(yaw), 0.0, -sin(yaw))
	_ramp(at, at + forward * 4.5 + Vector3.UP * 3.0, width)
	# Side walls are solid too.
	var side := Vector3(-forward.z, 0.0, forward.x)
	for s: float in [-1.0, 1.0]:
		var wall := BoxShape3D.new()
		wall.size = Vector3(4.9, 3.4, 0.4)
		var body := StaticBody3D.new()
		var collider := CollisionShape3D.new()
		collider.shape = wall
		body.add_child(collider)
		_root.add_child(body)
		body.position = at + forward * 2.45 + side * s * (width * 0.5 + 0.2) + Vector3(0.0, _floor + 1.4, 0.0)
		body.rotation.y = yaw

func _light(at: Vector3, color: Color, energy: float, reach: float, fog: float = 0.4) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	light.light_volumetric_fog_energy = fog
	_root.add_child(light)
	light.position = at + Vector3(0.0, _floor, 0.0)
	return light

func _brazier(at: Vector3) -> void:
	_piece("Brazier", at)
	_light(at + Vector3(0.0, 1.6, 0.0), Color(1.0, 0.6, 0.25), 2.4, 10.0, 0.6)

# --- Layout -----------------------------------------------------------------------------

## Causeway from the meadow: a gentle step, an archway between spires, statues and braziers.
func _approach() -> void:
	var start := CAUSEWAY_START_Z
	for z: float in [start - 2.0, start - 6.0, start - 10.0]:
		for x: float in [-2.0, 2.0]:
			_piece("Floor_Tile", Vector3(x, 0.0, z))
	_stretched("Stairs", Vector3(0.0, -0.45, start + 1.5), PI * 0.5, Vector3(0.33, 0.15, 2.0))
	_ramp(Vector3(0.0, -0.45, start + 1.5), Vector3(0.0, 0.0, start), 8.0)
	_piece("Archway", Vector3(0.0, 0.0, start - 1.5), 0.0, 1.3)
	for side: float in [-1.0, 1.0]:
		_piece("Railing", Vector3(side * 4.1, 0.0, start - 4.0), PI * 0.5)
		_piece("Railing", Vector3(side * 4.1, 0.0, start - 8.0), PI * 0.5)
		_piece("Statue", Vector3(side * 5.4, -0.45, start - 5.0), -side * PI * 0.5)
		for z: float in [start - 2.5, start - 7.6]:
			_piece("Spire", Vector3(side * 7.5, -0.45, z), 0.0, 1.6)
		_brazier(Vector3(side * 3.4, -0.45, start + 2.0))

## Walls, towers, gables and roof.
func _shell() -> void:
	var facade_z := FRONT_Z - WALL * 0.5
	var back_z := BACK_Z - WALL * 0.5
	var wall_x := HALL_HALF + WALL * 0.5
	_piece("Hall_Gate", Vector3(0.0, -SINK, facade_z))
	for side: float in [-1.0, 1.0]:
		_piece("Tower_Square_Large", Vector3(side * 9.0, -SINK, FRONT_Z - 1.0))
		_piece("Gargoyle", Vector3(side * 9.0, 16.0, FRONT_Z + 1.7), 0.0, 1.4)
		for i in range(3):
			_piece("Hall_Wall_Window", Vector3(side * wall_x, -SINK, FRONT_Z - WALL - 6.0 - i * 12.0), side * PI * 0.5)
		_piece("Tower_Round", Vector3(side * 15.4, -SINK, -47.0))
		_piece("Tower_Round_Large", Vector3(side * 15.5, -SINK, back_z - 1.0))
	_piece("Hall_Back", Vector3(0.0, -SINK, back_z), PI)
	var top := WALL_HEIGHT - SINK
	_piece("Gable", Vector3(0.0, top, facade_z))
	_piece("Gable", Vector3(0.0, top, back_z), PI)
	for z: float in [-40.1, -52.1, -64.1, -76.1]:
		_piece("Roof_Hall", Vector3(0.0, top, z))
	_piece("Spire", Vector3(0.0, top + 8.4, -62.0), 0.0, 2.2)  # base hidden inside the roof ridge

## The grand hall: floor, carpet, pillars under the galleries, statues, braziers, torches, banners.
func _ground_floor() -> void:
	var z := FRONT_Z - 3.0
	while z > TERRACE_FRONT_Z - 2.0:  # the last row runs under the terrace so the floor has no gap
		for x: float in [-10.0, -6.0, -2.0, 2.0, 6.0, 10.0]:
			_piece("Floor_Tile", Vector3(x, 0.0, z))
		z -= 4.0
	for carpet_z: float in [-40.5, -46.5, -52.5, -58.5]:
		_piece("Carpet", Vector3(0.0, 0.0, carpet_z))
	for side: float in [-1.0, 1.0]:
		_piece("Statue", Vector3(side * 4.2, 0.0, FRONT_Z - 5.0), -side * PI * 0.5)
		for pillar_z: float in [-44.0, -50.0, -58.0, -64.0]:
			_piece("Hall_Pillar", Vector3(side * 8.6, 0.0, pillar_z), 0.0, 0.64)
		_brazier(Vector3(side * 4.0, 0.0, -48.0))
		_brazier(Vector3(side * 4.0, 0.0, -58.5))
		# Torches on the walls under the galleries; banners above them.
		for torch_z: float in [-44.1, -50.1, -56.1, -62.1]:
			_piece("Torch", Vector3(side * (HALL_HALF - 0.05), 3.6, torch_z), -side * PI * 0.5)
			_light(Vector3(side * (HALL_HALF - 0.6), 4.0, torch_z), Color(1.0, 0.6, 0.3), 1.0, 5.5, 0.2)
		for banner_z: float in [-50.1, -62.1]:
			_piece("Banner", Vector3(side * (HALL_HALF - 0.1), 6.8, banner_z), -side * PI * 0.5)
	# A collapsed corner and some supplies by the gate.
	_piece("Pedestal", Vector3(-10.0, 0.0, -63.5))
	_piece("Rubble", Vector3(-8.8, 0.0, -62.0), 0.7)
	_piece("Barrel", Vector3(10.2, 0.0, -43.0))
	_piece("Barrel", Vector3(10.8, 0.0, -44.2), 1.3)
	_piece("Crate", Vector3(-10.4, 0.0, -43.2), 0.3)
	for chandelier_z: float in [-45.5, -55.5]:
		_piece("Chandelier", Vector3(0.0, 9.0, chandelier_z))
		_light(Vector3(0.0, 7.6, chandelier_z), Color(1.0, 0.72, 0.42), 2.0, 13.0, 0.4)

## The raised throne terrace at the back of the hall, up a wide central staircase.
func _terrace() -> void:
	for x: float in [-10.0, -6.0, -2.0, 2.0, 6.0, 10.0]:
		for z: float in [TERRACE_FRONT_Z - 2.0, TERRACE_FRONT_Z - 6.0]:
			_piece("Platform", Vector3(x, 0.0, z))
	_stairs("Stairs_Wide", Vector3(0.0, 0.0, TERRACE_FRONT_Z + 4.5), PI * 0.5, 8.0)
	for side: float in [-1.0, 1.0]:
		_piece("Railing", Vector3(side * 6.4, TERRACE_HEIGHT, TERRACE_FRONT_Z - 0.15))
		_piece("Statue", Vector3(side * 5.6, TERRACE_HEIGHT, TERRACE_FRONT_Z - 1.6))
		_piece("Candle_Stand", Vector3(side * 2.4, TERRACE_HEIGHT, -71.6))
		_brazier(Vector3(side * 5.0, TERRACE_HEIGHT, -71.0))
		_piece("Banner", Vector3(side * 4.0, TERRACE_HEIGHT + 4.0, BACK_Z + 0.1))
	_piece("Throne", Vector3(0.0, TERRACE_HEIGHT, -72.6))
	_light(Vector3(0.0, TERRACE_HEIGHT + 2.5, -70.5), Color(1.0, 0.45, 0.4), 1.4, 8.0, 0.3)

## Galleries along both walls at +6 m, reached by stairs from the terrace, with balconies.
func _galleries() -> void:
	var x_mid := (GALLERY_INNER + HALL_HALF) * 0.5
	for side: float in [-1.0, 1.0]:
		# Start 2.5 m off the back wall so there is room to walk round onto the first step.
		_stairs("Stairs", Vector3(side * x_mid, TERRACE_HEIGHT, -71.6), -PI * 0.5, 4.0)
		var z := -65.1
		while z < FRONT_Z - 5.0:
			_piece("Floor_Tile", Vector3(side * x_mid, GALLERY_HEIGHT, z))
			if absf(z + 53.1) > 1.0:  # the balcony replaces this stretch of railing
				_piece("Railing", Vector3(side * (GALLERY_INNER + 0.1), GALLERY_HEIGHT, z), PI * 0.5)
			z += 4.0
		_piece("Balcony", Vector3(side * GALLERY_INNER, GALLERY_HEIGHT, -53.1), -side * PI * 0.5)
	# West gallery: the library.
	var gx := -(HALL_HALF - 0.3)
	for z: float in [-43.3, -45.0, -55.3, -57.0]:
		_piece("Bookshelf", Vector3(gx, GALLERY_HEIGHT, z), PI * 0.5)
	# A reading table out on the balcony, so the walkway itself stays clear.
	_piece("Table", Vector3(-6.9, GALLERY_HEIGHT, -53.1), PI * 0.5)
	_piece("Chair", Vector3(-6.9, GALLERY_HEIGHT, -51.6), PI)
	_piece("Chair", Vector3(-6.9, GALLERY_HEIGHT, -54.6))
	_piece("Candle_Stand", Vector3(-9.2, GALLERY_HEIGHT, -47.0))
	_light(Vector3(-9.2, GALLERY_HEIGHT + 1.6, -47.0), Color(1.0, 0.7, 0.4), 1.0, 6.0, 0.2)
	# East gallery: the storeroom, and a cage hung out over the hall.
	_piece("Chest", Vector3(11.0, GALLERY_HEIGHT, -44.0), -PI * 0.5)
	_piece("Chest", Vector3(11.0, GALLERY_HEIGHT, -61.0), -PI * 0.5)
	_piece("Crate", Vector3(10.6, GALLERY_HEIGHT, -47.0), 0.2)
	_piece("Crate", Vector3(10.4, GALLERY_HEIGHT, -48.3), -0.4)
	_piece("Crate", Vector3(10.5, GALLERY_HEIGHT + 1.0, -47.6), 0.6)
	_piece("Barrel", Vector3(11.3, GALLERY_HEIGHT, -63.2))
	_piece("Barrel", Vector3(11.3, GALLERY_HEIGHT, -64.3))
	_piece("Cage", Vector3(5.0, 10.0, -50.0))

## Cool light falling through the tall windows, and a soft fill.
func _lights() -> void:
	for side: float in [-1.0, 1.0]:
		for window_z: float in [-41.1, -53.1, -65.1]:
			var light := SpotLight3D.new()
			light.light_color = Color(0.85, 0.45, 0.55)
			light.light_energy = 1.8
			light.light_volumetric_fog_energy = 3.0
			light.spot_range = 20.0
			light.spot_angle = 16.0
			_root.add_child(light)
			light.position = Vector3(side * (HALL_HALF - 0.4), _floor + 8.5, window_z)
			light.look_at(Vector3(-side * 2.0, _floor, window_z - 1.0))
	_light(Vector3(0.0, 8.0, (FRONT_Z + BACK_Z) * 0.5), Color(0.55, 0.55, 0.85), 1.0, 26.0, 0.0)
