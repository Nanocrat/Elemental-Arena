class_name CastleBuilder
extends RefCounted
## The Valley's gothic castle, cut into the north cliff behind the rival's spawn.
##
## A processional causeway lined with spired posts leads to a pointed-arch gate in a tall
## facade between two spired towers. Through it is a long vaulted great hall: two rows of
## pillars, tall glowing lancet windows that throw light shafts, braziers, a rose window
## and a raised dais at the back. Every wall, pillar and buttress is solid, so the hall is
## built for wall splats, wall runs and close fights. All of it is generated here from
## boxes and pyramids in the game's toon style.

## Hall interior half width and the z range the castle covers (world space).
const HALL_HALF: float = 12.0
const WALL: float = 1.5
const FRONT_Z: float = -36.0
const FACADE_DEPTH: float = 3.0
const BACK_Z: float = -74.0
const WALL_HEIGHT: float = 15.0
const ROOF_RISE: float = 8.0
const CAUSEWAY_START_Z: float = -25.0
## Footprint used to flatten terrain and keep trees and rocks out (x half width, z min, z max).
const FOOTPRINT: Rect2 = Rect2(-24.0, -80.0, 48.0, 54.0)

var _root: Node3D
var _floor: float = 0.0
var _boxes: Dictionary = {}
var _spires: Dictionary = {}
var _stone: Material
var _trim: Material
var _roof: Material
var _iron: Material
var _carpet: Material
var _glass: Material
var _rose: Material
var _flame: Material

## Builds the castle under `parent`; `ground` is the flattened terrain height under it.
func build(parent: Node3D, ground: float, detail: Texture2D) -> Node3D:
	_root = Node3D.new()
	_root.name = "Castle"
	parent.add_child(_root)
	_floor = ground + 0.45
	_make_materials(detail)
	_causeway()
	_facade()
	_towers()
	_hall()
	_interior()
	_crossing_spire()
	return _root

## True when x/z is on or right around the castle (no trees, rocks or burning grass there).
static func covers(x: float, z: float, margin: float = 0.0) -> bool:
	return FOOTPRINT.grow(margin).has_point(Vector2(x, z))

# --- Materials --------------------------------------------------------------------------

func _make_materials(detail: Texture2D) -> void:
	_stone = _toon_stone(Color(0.4, 0.42, 0.5), detail, 0.22, 0.0016)
	_trim = _toon_stone(Color(0.62, 0.62, 0.66), detail, 0.35, 0.0016)
	_roof = _toon_stone(Color(0.2, 0.22, 0.3), detail, 0.3, 0.0)
	_iron = _toon_stone(Color(0.1, 0.1, 0.13), null, 1.0, 0.0)
	_carpet = _toon_stone(Color(0.42, 0.05, 0.08), null, 1.0, 0.0)
	_glass = _glow(Color(0.45, 0.62, 1.0), 2.2)
	_rose = _glow(Color(0.85, 0.45, 1.0), 2.4)
	_flame = _glow(Color(1.0, 0.55, 0.15), 3.0)

func _toon_stone(color: Color, detail: Texture2D, scale: float, outline_width: float) -> Material:
	var material := ToonStyle.world(false, false, 0.08, detail, false, Color(0.5, 0.52, 0.7))
	material.set_shader_parameter("albedo", color)
	if detail != null:
		material.set_shader_parameter("use_triplanar", true)
		material.set_shader_parameter("triplanar_scale", Vector3.ONE * scale)
	if outline_width > 0.0:
		material.next_pass = ToonStyle.outline(outline_width)
	return material

func _glow(color: Color, energy: float) -> Material:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	return material

# --- Building blocks --------------------------------------------------------------------

func _box_mesh(material: Material) -> BoxMesh:
	var key := material.get_instance_id()
	if not _boxes.has(key):
		var mesh := BoxMesh.new()
		mesh.size = Vector3.ONE
		mesh.material = material
		_boxes[key] = mesh
	return _boxes[key]

## A box centred at `center` (y measured from the castle floor). Solid unless collide = false.
func _block(center: Vector3, size: Vector3, material: Material, collide: bool = true, rotation: Vector3 = Vector3.ZERO) -> Node3D:
	var visual := MeshInstance3D.new()
	visual.mesh = _box_mesh(material)
	visual.scale = size
	var node: Node3D = visual
	if collide:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		body.add_child(shape)
		body.add_child(visual)
		node = body
	_root.add_child(node)
	node.position = center + Vector3(0.0, _floor, 0.0)
	node.rotation = rotation
	return node

## A solid triangular gable wall standing on `base` (centre of its bottom edge).
func _gable(base: Vector3, width: float, rise: float, depth: float) -> void:
	var mesh := PrismMesh.new()
	mesh.size = Vector3(width, rise, depth)
	mesh.material = _stone
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_convex_shape()
	body.add_child(shape)
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	body.add_child(visual)
	_root.add_child(body)
	body.position = base + Vector3(0.0, _floor + rise * 0.5, 0.0)

## A four-sided gothic spire (pyramid) standing on `base`.
func _spire(base: Vector3, radius: float, height: float, material: Material = null) -> void:
	var use: Material = material if material != null else _roof
	var key := "%d:%.2f:%.2f" % [use.get_instance_id(), radius, height]
	if not _spires.has(key):
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.0
		mesh.bottom_radius = radius
		mesh.height = height
		mesh.radial_segments = 4
		mesh.rings = 1
		mesh.material = use
		_spires[key] = mesh
	var visual := MeshInstance3D.new()
	visual.mesh = _spires[key]
	_root.add_child(visual)
	visual.position = base + Vector3(0.0, _floor + height * 0.5, 0.0)
	visual.rotation.y = PI * 0.25

## A small stone pinnacle: a plinth with a spire on top.
func _pinnacle(base: Vector3, width: float, height: float) -> void:
	_block(base + Vector3(0.0, height * 0.22, 0.0), Vector3(width, height * 0.44, width), _trim, false)
	_spire(base + Vector3(0.0, height * 0.44, 0.0), width * 0.62, height * 0.56, _trim)

## Height of an equilateral pointed arch of half width `half` at horizontal offset `x`.
static func _arch_height(x: float, half: float) -> float:
	var r := half * 2.0
	var from := half + absf(x)
	return sqrt(maxf(r * r - from * from, 0.0))

## A wall (spanning x_min..x_max, at depth z_center with thickness `depth`) with a pointed
## arch opening of half width `half`, centred on x = 0, springing at `spring`.
func _arched_wall(z_center: float, depth: float, x_min: float, x_max: float, height: float, half: float, spring: float) -> void:
	_block(Vector3((x_min - half) * 0.5, height * 0.5, z_center), Vector3(-half - x_min, height, depth), _stone)
	_block(Vector3((x_max + half) * 0.5, height * 0.5, z_center), Vector3(x_max - half, height, depth), _stone)
	var apex := spring + _arch_height(0.0, half)
	var slices := 24
	for i in range(slices):
		var x0 := -half + half * 2.0 * i / slices
		var x1 := x0 + half * 2.0 / slices
		var bottom := spring + minf(_arch_height(x0, half), _arch_height(x1, half))
		_block(Vector3((x0 + x1) * 0.5, (bottom + height) * 0.5, z_center), Vector3(x1 - x0 + 0.02, height - bottom, depth), _stone)
	# Moulded trim following the arch on both faces.
	var steps := 16
	for face: float in [-1.0, 1.0]:
		var z := z_center + face * (depth * 0.5 + 0.12)
		for i in range(steps):
			var t0 := float(i) / steps
			var t1 := float(i + 1) / steps
			var a := Vector2(lerpf(-half, half, t0), spring + _arch_height(lerpf(-half, half, t0), half))
			var b := Vector2(lerpf(-half, half, t1), spring + _arch_height(lerpf(-half, half, t1), half))
			var mid := (a + b) * 0.5
			var length := a.distance_to(b) + 0.08
			_block(Vector3(mid.x, mid.y + 0.25, z), Vector3(length, 0.5, 0.3), _trim, false, Vector3(0.0, 0.0, atan2(b.y - a.y, b.x - a.x)))
		for side: float in [-1.0, 1.0]:  # jambs
			_block(Vector3(side * (half + 0.25), spring * 0.5, z), Vector3(0.5, spring, 0.3), _trim, false)
	# Keystone.
	_block(Vector3(0.0, apex + 0.45, z_center), Vector3(0.9, 0.9, depth + 0.4), _trim, false)

## A glowing lancet window set into a wall that runs along `axis` ("x" or "z").
func _lancet(center: Vector3, width: float, height: float, through: float, along_x: bool, material: Material = null) -> void:
	var glass: Material = material if material != null else _glass
	var straight := height - width * 0.75
	var size := Vector3(width, straight, through) if along_x else Vector3(through, straight, width)
	_block(center + Vector3(0.0, straight * 0.5, 0.0), size, glass, false)
	# Pointed head: two leaning panes meeting at the top.
	for side: float in [-1.0, 1.0]:
		var pane := Vector3(width * 0.62, width * 0.32, through) if along_x else Vector3(through, width * 0.32, width * 0.62)
		var offset := Vector3(side * width * 0.22, straight + width * 0.18, 0.0) if along_x else Vector3(0.0, straight + width * 0.18, side * width * 0.22)
		var rotation := Vector3(0.0, 0.0, -side * 0.75) if along_x else Vector3(side * 0.75, 0.0, 0.0)
		_block(center + offset, pane, glass, false, rotation)
	# Stone frame and a mullion down the middle.
	var frame := Vector3(width + 0.5, 0.3, through + 0.1) if along_x else Vector3(through + 0.1, 0.3, width + 0.5)
	_block(center + Vector3(0.0, -0.15, 0.0), frame, _trim, false)
	var mullion := Vector3(0.14, straight, through + 0.06) if along_x else Vector3(through + 0.06, straight, 0.14)
	_block(center + Vector3(0.0, straight * 0.5, 0.0), mullion, _trim, false)

# --- Pieces -----------------------------------------------------------------------------

func _causeway() -> void:
	var length := FRONT_Z - CAUSEWAY_START_Z
	var mid := (FRONT_Z + CAUSEWAY_START_Z) * 0.5
	# Deck (top at the castle floor) with a step at the front.
	_block(Vector3(0.0, -0.5, mid), Vector3(9.0, 1.0, absf(length)), _stone)
	_block(Vector3(0.0, -0.72, CAUSEWAY_START_Z + 0.6), Vector3(9.0, 0.56, 1.2), _trim)
	# Iron grates set into the deck.
	for z: float in [-27.5, -31.0, -34.3]:
		_block(Vector3(0.0, 0.01, z), Vector3(3.0, 0.04, 2.4), _iron, false)
		for k in range(5):
			_block(Vector3(-1.2 + k * 0.6, 0.035, z), Vector3(0.08, 0.03, 2.4), _trim, false)
	# Low parapets with spired posts, and tall obelisk spires outside them.
	for side: float in [-1.0, 1.0]:
		_block(Vector3(side * 4.2, 0.5, mid), Vector3(0.6, 1.0, absf(length)), _stone)
		_block(Vector3(side * 4.2, 1.05, mid), Vector3(0.8, 0.12, absf(length)), _trim, false)
		var z := CAUSEWAY_START_Z - 0.6
		while z > FRONT_Z + 0.5:
			_block(Vector3(side * 4.2, 0.8, z), Vector3(0.95, 1.6, 0.95), _stone)
			_pinnacle(Vector3(side * 4.2, 1.6, z), 0.6, 1.8)
			z -= 3.2
		for z_obelisk: float in [-27.0, -32.5]:
			_block(Vector3(side * 6.6, 1.6, z_obelisk), Vector3(1.5, 3.2, 1.5), _stone)
			_block(Vector3(side * 6.6, 3.3, z_obelisk), Vector3(1.8, 0.3, 1.8), _trim, false)
			_spire(Vector3(side * 6.6, 3.45, z_obelisk), 1.0, 8.5)
			for corner: Vector2 in [Vector2(-0.75, -0.75), Vector2(0.75, -0.75), Vector2(-0.75, 0.75), Vector2(0.75, 0.75)]:
				_spire(Vector3(side * 6.6 + corner.x, 3.45, z_obelisk + corner.y), 0.22, 1.6, _trim)

func _facade() -> void:
	var z := FRONT_Z - FACADE_DEPTH * 0.5
	var half_width := 16.0
	var height := 17.0
	_arched_wall(z, FACADE_DEPTH, -half_width, half_width, height, 3.6, 5.2)
	# Triangular gable above the facade, rising to a peak over the gate.
	var gable := 9.0
	_gable(Vector3(0.0, height, z + 0.5), half_width * 2.0, gable, FACADE_DEPTH - 1.0)
	# Cornice, lancet windows over the gate, and pinnacles along the gable.
	_block(Vector3(0.0, height + 0.2, z), Vector3(half_width * 2.0 + 0.6, 0.4, FACADE_DEPTH + 0.6), _trim, false)
	for x: float in [-2.2, 2.2]:
		_lancet(Vector3(x, 13.0, z), 1.6, 3.6, FACADE_DEPTH + 0.1, true)
	_lancet(Vector3(0.0, height + 2.0, z + 0.5), 2.0, 4.4, FACADE_DEPTH - 0.9, true, _rose)
	for i in range(1, 6):
		var x := half_width * i / 6.0
		var y := height + gable * (1.0 - x / half_width)
		for side: float in [-1.0, 1.0]:
			_pinnacle(Vector3(side * x, y - 0.4, z + 0.5), 0.7, 3.0)
	_pinnacle(Vector3(0.0, height + gable - 0.4, z + 0.5), 1.2, 7.5)
	# Buttresses either side of the gate on the front face.
	for side: float in [-1.0, 1.0]:
		for x: float in [6.0, 11.0]:
			_block(Vector3(side * x, 4.5, FRONT_Z + 0.6), Vector3(1.4, 9.0, 1.2), _stone)
			_block(Vector3(side * x, 10.0, FRONT_Z + 0.3), Vector3(1.0, 2.0, 0.8), _stone)
			_pinnacle(Vector3(side * x, 11.0, FRONT_Z + 0.3), 0.8, 3.2)

func _towers() -> void:
	var z := FRONT_Z - FACADE_DEPTH * 0.5
	for side: float in [-1.0, 1.0]:
		var x := side * 19.0
		_block(Vector3(x, 12.0, z), Vector3(6.0, 24.0, 6.5), _stone)
		_block(Vector3(x, 0.6, z), Vector3(6.6, 1.2, 7.1), _trim)
		_block(Vector3(x, 24.2, z), Vector3(6.8, 0.6, 7.3), _trim, false)
		for y: float in [6.0, 14.0]:
			_lancet(Vector3(x, y, z - 3.26), 1.2, 3.4, 0.12, true)
			_lancet(Vector3(x + side * 3.01, y, z), 1.2, 3.4, 0.12, false)
		_spire(Vector3(x, 24.5, z), 4.0, 19.0)
		for corner: Vector2 in [Vector2(-2.6, -2.8), Vector2(2.6, -2.8), Vector2(-2.6, 2.8), Vector2(2.6, 2.8)]:
			_pinnacle(Vector3(x + corner.x, 24.5, z + corner.y), 0.9, 5.0)

func _hall() -> void:
	var length := FRONT_Z - FACADE_DEPTH - BACK_Z
	var mid := (FRONT_Z - FACADE_DEPTH + BACK_Z) * 0.5
	# Floor (top at the castle floor).
	_block(Vector3(0.0, -0.5, mid - 0.5), Vector3(HALL_HALF * 2.0 + WALL * 2.0, 1.0, absf(length) + 2.0), _stone)
	_block(Vector3(0.0, 0.025, mid + 3.0), Vector3(3.6, 0.05, absf(length) - 8.0), _carpet, false)
	for side: float in [-1.0, 1.0]:
		var x := side * (HALL_HALF + WALL * 0.5)
		_block(Vector3(x, WALL_HEIGHT * 0.5, mid), Vector3(WALL, WALL_HEIGHT, absf(length)), _stone)
		_block(Vector3(x, WALL_HEIGHT + 0.2, mid), Vector3(WALL + 0.5, 0.4, absf(length)), _trim, false)
		_block(Vector3(x, 0.4, mid), Vector3(WALL + 0.3, 0.8, absf(length)), _trim)
		# Buttresses with pinnacles, and tall windows between them.
		for i in range(5):
			var z := FRONT_Z - FACADE_DEPTH - 4.0 - i * 7.0
			_block(Vector3(side * (HALL_HALF + WALL + 0.9), 5.5, z), Vector3(1.8, 11.0, 2.0), _stone)
			_block(Vector3(side * (HALL_HALF + WALL + 0.6), 12.5, z), Vector3(1.2, 3.0, 1.5), _stone)
			_pinnacle(Vector3(side * (HALL_HALF + WALL + 0.6), 14.0, z), 0.9, 4.2)
			if i < 4:
				_lancet(Vector3(x, 3.4, z - 3.5), 2.2, 8.0, WALL + 0.12, false)
	# Back wall with a rose window and a gable up to the roof ridge.
	var back := BACK_Z - WALL * 0.5
	_block(Vector3(0.0, WALL_HEIGHT * 0.5, back), Vector3(HALL_HALF * 2.0 + WALL * 2.0, WALL_HEIGHT, WALL), _stone)
	var half := HALL_HALF + WALL
	_gable(Vector3(0.0, WALL_HEIGHT, back), half * 2.0, ROOF_RISE, WALL)
	var rose := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 3.4
	disc.bottom_radius = 3.4
	disc.height = WALL + 0.12
	disc.radial_segments = 24
	disc.material = _rose
	rose.mesh = disc
	_root.add_child(rose)
	rose.position = Vector3(0.0, _floor + 10.0, back)
	rose.rotation.x = PI * 0.5
	var ring := CylinderMesh.new()
	ring.top_radius = 3.9
	ring.bottom_radius = 3.9
	ring.height = WALL + 0.06
	ring.radial_segments = 24
	ring.material = _trim
	var frame := MeshInstance3D.new()
	frame.mesh = ring
	_root.add_child(frame)
	frame.position = rose.position
	frame.rotation.x = PI * 0.5
	for k in range(8):  # tracery spokes
		_block(Vector3(0.0, 10.0, back), Vector3(6.6, 0.16, WALL + 0.2), _trim, false, Vector3(0.0, 0.0, PI * k / 8.0))
	_block(Vector3(0.0, 10.0, back), Vector3(1.2, 1.2, WALL + 0.24), _trim, false, Vector3(0.0, 0.0, PI * 0.25))
	# Pitched roof (solid, so nobody leaves through the top), with a ridge cap.
	var span := Vector2(half + 0.6, ROOF_RISE)
	var slope := atan2(span.y, span.x)
	for side: float in [-1.0, 1.0]:
		_block(Vector3(side * span.x * 0.5, WALL_HEIGHT + ROOF_RISE * 0.5 + 0.3, mid - 0.5), Vector3(span.length() + 0.4, 0.6, absf(length) + 4.0),
			_roof, true, Vector3(0.0, 0.0, -side * slope))
	_block(Vector3(0.0, WALL_HEIGHT + ROOF_RISE + 0.5, mid - 0.5), Vector3(0.8, 0.5, absf(length) + 4.2), _trim, false)

func _interior() -> void:
	# Two rows of pillars with bases, capitals and ribs to the walls.
	for side: float in [-1.0, 1.0]:
		var x := side * 6.5
		for i in range(4):
			var z := FRONT_Z - FACADE_DEPTH - 7.5 - i * 7.0
			_block(Vector3(x, WALL_HEIGHT * 0.5, z), Vector3(1.5, WALL_HEIGHT, 1.5), _stone)
			_block(Vector3(x, 0.35, z), Vector3(2.2, 0.7, 2.2), _trim)
			_block(Vector3(x, WALL_HEIGHT - 2.2, z), Vector3(2.0, 0.5, 2.0), _trim, false)
			_block(Vector3(side * 9.25, WALL_HEIGHT - 1.6, z), Vector3(5.5, 0.6, 0.7), _trim, false)
			_block(Vector3(0.0, WALL_HEIGHT - 1.2, z), Vector3(13.0, 0.5, 0.6), _trim, false)
		_block(Vector3(x, WALL_HEIGHT - 1.4, FRONT_Z - FACADE_DEPTH - 18.0), Vector3(0.6, 0.5, 30.0), _trim, false)
	# Dais and throne at the far end.
	var dais_z := BACK_Z + 4.0
	_block(Vector3(0.0, 0.35, dais_z), Vector3(16.0, 0.7, 8.0), _trim)
	_block(Vector3(0.0, 0.17, dais_z + 4.5), Vector3(16.0, 0.35, 1.2), _trim)
	_block(Vector3(0.0, 1.1, dais_z - 1.5), Vector3(2.2, 0.8, 1.8), _stone)
	_block(Vector3(0.0, 2.6, dais_z - 2.3), Vector3(2.4, 3.8, 0.5), _stone)
	_pinnacle(Vector3(0.0, 4.5, dais_z - 2.3), 1.0, 2.6)
	_block(Vector3(0.0, 0.72, dais_z + 0.5), Vector3(2.4, 0.04, 5.0), _carpet, false)
	# Braziers: light and warmth in the dark hall.
	for spot: Vector2 in [Vector2(-4.0, -46.0), Vector2(4.0, -46.0), Vector2(-4.0, -60.0), Vector2(4.0, -60.0), Vector2(-6.5, BACK_Z + 6.5), Vector2(6.5, BACK_Z + 6.5)]:
		_brazier(Vector3(spot.x, 0.0 if spot.y > BACK_Z + 8.0 else 0.7, spot.y))
	# Light shafts: cool light falling in through each tall window.
	for side: float in [-1.0, 1.0]:
		for i in range(4):
			var z := FRONT_Z - FACADE_DEPTH - 7.5 - i * 7.0
			var light := SpotLight3D.new()
			light.light_color = Color(0.62, 0.72, 1.0)
			light.light_energy = 2.2
			light.light_volumetric_fog_energy = 4.0
			light.spot_range = 22.0
			light.spot_angle = 16.0
			light.shadow_enabled = false
			_root.add_child(light)
			light.position = Vector3(side * (HALL_HALF - 0.3), _floor + 10.5, z)
			light.look_at(Vector3(-side * 2.0, _floor, z - 1.0))
	var fill := OmniLight3D.new()
	fill.light_color = Color(0.55, 0.6, 0.9)
	fill.light_energy = 1.2
	fill.omni_range = 26.0
	fill.light_volumetric_fog_energy = 0.0
	_root.add_child(fill)
	fill.position = Vector3(0.0, _floor + 9.0, (FRONT_Z + BACK_Z) * 0.5)

func _brazier(base: Vector3) -> void:
	_block(base + Vector3(0.0, 0.5, 0.0), Vector3(0.5, 1.0, 0.5), _iron)
	var bowl := CylinderMesh.new()
	bowl.top_radius = 0.7
	bowl.bottom_radius = 0.35
	bowl.height = 0.45
	bowl.radial_segments = 10
	bowl.material = _iron
	var visual := MeshInstance3D.new()
	visual.mesh = bowl
	_root.add_child(visual)
	visual.position = base + Vector3(0.0, _floor + 1.2, 0.0)
	for k in range(3):
		var flame := CylinderMesh.new()
		flame.top_radius = 0.0
		flame.bottom_radius = 0.28 - k * 0.05
		flame.height = 0.9 - k * 0.18
		flame.radial_segments = 6
		flame.material = _flame
		var tongue := MeshInstance3D.new()
		tongue.mesh = flame
		_root.add_child(tongue)
		tongue.position = base + Vector3((k - 1) * 0.18, _floor + 1.7 - k * 0.05, (k % 2) * 0.12)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.25)
	light.light_energy = 2.6
	light.omni_range = 11.0
	light.light_volumetric_fog_energy = 0.6
	_root.add_child(light)
	light.position = base + Vector3(0.0, _floor + 2.2, 0.0)

func _crossing_spire() -> void:
	var z := BACK_Z + 8.0
	var base := WALL_HEIGHT + 3.0
	_block(Vector3(0.0, base + 7.0, z), Vector3(7.0, 14.0, 7.0), _stone, false)
	_block(Vector3(0.0, base + 14.2, z), Vector3(7.8, 0.5, 7.8), _trim, false)
	for side: float in [-1.0, 1.0]:
		_lancet(Vector3(0.0, base + 5.0, z + side * 3.52), 1.6, 5.0, 0.12, true)
		_lancet(Vector3(side * 3.52, base + 5.0, z), 1.6, 5.0, 0.12, false)
	_spire(Vector3(0.0, base + 14.4, z), 4.6, 26.0)
	for corner: Vector2 in [Vector2(-3.1, -3.1), Vector2(3.1, -3.1), Vector2(-3.1, 3.1), Vector2(3.1, 3.1)]:
		_pinnacle(Vector3(corner.x, base + 14.4, z + corner.y), 1.0, 6.5)
