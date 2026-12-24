class_name GreyboxArenaBuilder
extends ArenaBuilder
## Shared plumbing for maps built from a Blender **greybox** GLB (Grand Dojo, Stone Arena): its blocks
## give the trimesh collision and its empties the named markers (SPAWN_*, HAZARD_*, VIEW_* ...).
## Spawns are read from the markers: SPAWN_DUEL_1/2, SPAWN_FFA_01..08, SPAWN_TEAM_A/B_01..03.
## ArenaMatch places free-for-all and team fighters through ffa_spawn() / team_spawn().

## Marker name prefixes kept from the greybox's empties.
var marker_prefixes: Array[String] = ["SPAWN_", "HAZARD_", "INTERACT_", "VIEW_"]

## Invisible wall this far behind the cliff foot, so the cliff faces themselves stay in play.
const BOUNDARY_SETBACK: float = 1.5

var _markers: Dictionary = {}

## Marker position in world space by exact name (e.g. "SPAWN_DUEL_1"); Vector3.INF if missing.
func marker(marker_name: String) -> Vector3:
	return _markers.get(marker_name, Vector3.INF)

## Every marker whose name starts with `prefix`, sorted by name.
func markers(prefix: String) -> Array[String]:
	var names: Array[String] = []
	for marker_name: String in _markers:
		if marker_name.begins_with(prefix):
			names.append(marker_name)
	names.sort()
	return names

## Duel spawn for fighter `index` (0 = player, south; 1 = rival, north).
func spawn_position(index: int) -> Vector3:
	return marker("SPAWN_DUEL_%d" % (index + 1)) + Vector3(0.0, 0.1, 0.0)

## Free-for-all spawn `slot` (0-7).
func ffa_spawn(slot: int) -> Vector3:
	return marker("SPAWN_FFA_%02d" % (slot % 8 + 1)) + Vector3(0.0, 0.1, 0.0)

## Team spawn: team 0 (yours) at the A markers, team 1 at the B markers; `slot` 0-2.
func team_spawn(team: int, slot: int) -> Vector3:
	return marker("SPAWN_TEAM_%s_%02d" % ["A" if team == 0 else "B", slot % 3 + 1]) + Vector3(0.0, 0.1, 0.0)

## Loads the visible art GLB at `path` under the navigation root as "Art" and converts it to the game's look:
## every material goes through ToonStyle (thin ink outline), meshes named ART_DecoSolid* get trimesh
## collision (reachable decoration). Material names are the contract with Blender: a material
## `<prefix>RoofTile` without an image uses `<texture_dir><prefix lowercased>roof_tile.png`; flat materials
## without a PNG keep their colour. Returns the art root (null if the GLB is missing).
func _load_art_scene(path: String, texture_dir: String, material_prefix: String) -> Node3D:
	var scene := load(path) as PackedScene
	if scene == null:
		push_error("Missing map art at %s" % path)
		return null
	var root := scene.instantiate() as Node3D
	root.name = "Art"
	_static_root.add_child(root)
	var converted: Dictionary = {}
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		for surface in range(instance.mesh.get_surface_count()):
			var source := instance.mesh.surface_get_material(surface)
			if source == null:
				continue
			if not converted.has(source):
				_attach_texture(source, texture_dir, material_prefix)
				var toon := ToonStyle.to_toon(source, 0.0016, ToonStyle.INK, false)
				converted[source] = toon if toon != null else source
			instance.set_surface_override_material(surface, converted[source])
		if String(instance.name).begins_with("ART_DecoSolid"):
			var body := StaticBody3D.new()
			body.name = "DecoCollision"
			var shape := CollisionShape3D.new()
			shape.shape = instance.mesh.create_trimesh_shape()
			body.add_child(shape)
			instance.add_child(body)
	_add_steps(root)
	return root

## Feet stand on the stairs as drawn (FootPlacement), not on the slope inside them that fighters walk up: whatever level
## faces of the art lie within a GB_Stair block. Kept out of the navigation root: nothing else may notice these.
func _add_steps(art_root: Node) -> void:
	var map: String = (get_script() as Script).resource_path
	if not _known_steps.has(map):
		_known_steps[map] = _find_steps(art_root)
	if _known_steps[map] == null:
		return
	var shape := CollisionShape3D.new()
	shape.shape = _known_steps[map]
	var body := StaticBody3D.new()
	body.name = "Steps"
	body.collision_layer = FootPlacement.STEPS_LAYER
	body.collision_mask = 0
	body.add_child(shape)
	add_child(body)
	body.global_transform = Transform3D.IDENTITY

## Per map: looking through the art takes a quarter of a second, and it is the same every match.
static var _known_steps: Dictionary = {}

func _find_steps(art_root: Node) -> ConcavePolygonShape3D:
	var stairs: Array[AABB] = []
	for node in _static_root.find_children("GB_Stair*", "MeshInstance3D", true, false):
		stairs.append(((node as MeshInstance3D).global_transform * (node as MeshInstance3D).get_aabb()).grow(0.3))
	var steps := PackedVector3Array()
	for node in art_root.find_children("*", "MeshInstance3D", true, false) if not stairs.is_empty() else []:
		var mesh := node as MeshInstance3D
		if mesh.mesh == null or mesh.is_queued_for_deletion():
			continue
		var place := mesh.global_transform
		var bounds := place * mesh.get_aabb()
		var near := stairs.filter(func(stair: AABB) -> bool: return stair.intersects(bounds))
		if near.is_empty():
			continue
		var faces := mesh.mesh.get_faces()
		for index in range(0, faces.size(), 3):
			var a := place * faces[index]
			var b := place * faces[index + 1]
			var c := place * faces[index + 2]
			var across := (c - a).cross(b - a)
			if across.y <= 0.7 * across.length():
				continue
			var box := AABB(a, Vector3.ZERO).expand(b).expand(c)
			for stair: AABB in near:
				if stair.intersects(box):
					steps.append_array([a, b, c])
					break
	if steps.is_empty():
		return null
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(steps)
	return shape

func _attach_texture(source: Material, texture_dir: String, material_prefix: String) -> void:
	var standard := source as BaseMaterial3D
	if standard == null or standard.albedo_texture != null:
		return
	var stem := material_prefix.to_lower() + standard.resource_name.trim_prefix(material_prefix).to_snake_case()
	var path := texture_dir + stem + ".png"
	if ResourceLoader.exists(path):
		standard.albedo_texture = load(path) as Texture2D
		standard.albedo_color = Color.WHITE

## Loads the greybox at `path` under the navigation root: every block gets trimesh collision; with
## `visible_blocks` they are drawn cel-shaded (greybox stage), otherwise hidden (the art draws the map).
func _load_greybox(path: String, visible_blocks: bool) -> void:
	var scene := load(path) as PackedScene
	if scene == null:
		push_error("Missing greybox at %s" % path)
		return
	var root := scene.instantiate() as Node3D
	root.name = "Greybox"
	_static_root.add_child(root)
	var converted: Dictionary = {}
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		if visible_blocks:
			for surface in range(instance.mesh.get_surface_count()):
				var source := instance.mesh.surface_get_material(surface)
				if source == null:
					continue
				if not converted.has(source):
					var toon := ToonStyle.to_toon(source, 0.0016, ToonStyle.INK, false)
					converted[source] = toon if toon != null else source
				instance.set_surface_override_material(surface, converted[source])
		else:
			instance.visible = false
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = instance.mesh.create_trimesh_shape()
		body.add_child(shape)
		instance.add_child(body)
	for node in root.find_children("*", "Node3D", true, false):
		for prefix in marker_prefixes:
			if String(node.name).begins_with(prefix):
				_markers[String(node.name)] = (node as Node3D).global_position

## The markers starting with `prefix` as a line on the ground (x, z), in name order.
func _course(prefix: String) -> PackedVector2Array:
	var points := PackedVector2Array()
	for marker_name in markers(prefix):
		var at := marker(marker_name)
		points.append(Vector2(at.x, at.z))
	return points

## Tall invisible walls along the CLIFF_ markers (the foot of the cliffs), so nobody climbs out of the map.
func _build_cliff_boundary() -> void:
	var body := StaticBody3D.new()
	body.name = "Boundary"
	add_child(body)
	var foot := _course("CLIFF_")
	for i in range(foot.size()):
		var from := foot[i]
		var to := foot[(i + 1) % foot.size()]
		var along := (to - from).normalized()
		var outward := Vector2(along.y, -along.x)
		if outward.dot((from + to) * 0.5) < 0.0:
			outward = -outward
		var centre := (from + to) * 0.5 + outward * (BOUNDARY_SETBACK + 0.5)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(from.distance_to(to) + 3.0, 60.0, 1.0)
		shape.shape = box
		shape.position = Vector3(centre.x, 20.0, centre.y)
		shape.rotation.y = -along.angle()
		body.add_child(shape)
