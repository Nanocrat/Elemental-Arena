class_name VerdantArt
extends Node3D
## The visible Verdant Valley: loads the art and plant GLBs (tools/blender/verdant_valley/), gives every
## `Verdant_*` material its shader, scatters grass, flowers, ferns and trees over the painted ground,
## and runs the swifts, butterflies, petals, mist and shafts of sunlight. Collision comes from the greybox; only ART_DecoSolid* adds more.
## It is also the valley's `flammable_terrain`: grass burns where grass was planted, and a burn map tells
## the ground and grass shaders which cells glow, blacken and shrivel.

const FOLDER: String = "res://assets/environments/verdant_valley/"
const TEXTURES: String = "res://assets/materials/textures/verdant_valley/verdant_"
const SHADERS: String = "res://shaders/valley/"
const BIRD: PackedScene = preload("res://assets/environments/verdant_valley/valley_bird.glb")
## Scattered plants are grouped in squares this wide, so whole patches off screen are skipped.
const CELL: float = 16.0
const GRASS_RANGE: float = 62.0
## Half of the grass only shows this close; the other half carries the meadow into the distance.
const GRASS_NEAR: float = 26.0
const MAX_PUSHERS: int = 8
const BIRD_COUNT: int = 7
## The burn map: one texel per GrassFire cell, r = burnt, g = glowing; covers the bowl.
const BURN_CELLS: int = 64
const FLAMES_PER_CELL: int = 4
const BUTTERFLIES: int = 60

var _materials: Dictionary = {}
var _kit: Dictionary = {}
var _placed: Dictionary = {}
var _grass_materials: Array[ShaderMaterial] = []
var _rng := RandomNumberGenerator.new()
var _patches := FastNoiseLite.new()
var _pieces: Dictionary = {}
## Cells with grass in them -> ground height there.
var _grass_cells: Dictionary = {}
## Burning cells -> Vector2(seconds burnt so far, seconds it burns).
var _burning: Dictionary = {}
var _burn_image := Image.create(BURN_CELLS, BURN_CELLS, false, Image.FORMAT_RG8)
var _burn_map: ImageTexture
var _burn_wait: float = 0.0
var _flames: MultiMesh
var _fire_glow: OmniLight3D
var _fire_sound: AudioStreamPlayer3D
var _sun: DirectionalLight3D
## Where flowers grow: butterflies keep to them.
var _blooms: PackedVector3Array = []

## `trunks` are the feet of the valley-floor trees (they already have greybox collision).
func build(trunks: Array[Vector3], tall_grass: Array[Vector3], sun: DirectionalLight3D) -> void:
	_sun = sun
	_rng.seed = 41
	_patches.seed = 7
	_patches.frequency = 0.06
	_burn_map = ImageTexture.create_from_image(_burn_image)
	add_to_group(&"flammable_terrain")
	var art := (load(FOLDER + "verdant_art.glb") as PackedScene).instantiate() as Node3D
	art.name = "Art"
	add_child(art)
	var hazards := (load(FOLDER + "verdant_hazards.glb") as PackedScene).instantiate() as Node3D
	hazards.name = "HazardPieces"
	add_child(hazards)
	for node in art.find_children("*", "MeshInstance3D", true, false) + hazards.find_children("*", "MeshInstance3D", true, false):
		_dress(node as MeshInstance3D)
		_pieces[String(node.name)] = node
	for node in hazards.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).visible = false
	for file: String in ["verdant_plants.glb", "verdant_life.glb"]:
		var parts := (load(FOLDER + file) as PackedScene).instantiate()
		for node in parts.find_children("*", "MeshInstance3D", true, false):
			_kit[String(node.name)] = (node as MeshInstance3D).mesh
		parts.free()
	for node in art.find_children("ART_*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		if instance.mesh.surface_get_material(0).resource_name == "Verdant_Ground":
			_scatter(instance, tall_grass)
	for foot in trunks:
		_place_tree(foot, 1.0)
	for node in art.find_children("RIMTREE_*", "Node3D", true, false):
		_place_tree((node as Node3D).global_position, _rng.randf_range(0.85, 1.3))
	_flush()
	var foot := art.find_child("FX_FallFoot", true, false) as Node3D
	if foot != null:
		_build_mist(foot.global_position)
	_build_drift()
	_build_birds()
	_build_butterflies()
	if _sun != null:
		_build_shafts(trunks)
	_build_flames()

## A mesh of the art or hazard GLB by its Blender name (e.g. "ART_Log"), null if missing.
func piece(piece_name: String) -> MeshInstance3D:
	return _pieces.get(piece_name) as MeshInstance3D

## A plant or animal mesh by its Blender name (e.g. "LIFE_Fish").
func plant(plant_name: String) -> Mesh:
	return _kit[plant_name] as Mesh

## The shared material behind a Blender material name (hazards drive the water and fall through it).
func shared_material(material_name: String) -> ShaderMaterial:
	return _material(material_name) as ShaderMaterial

func _process(delta: float) -> void:
	_update_burning(delta)
	_follow_sun_and_fighters()

## The light shafts lie along the sun; grass bends away from fighters.
func _follow_sun_and_fighters() -> void:
	if _sun != null:
		var shafts := shared_material("Verdant_Shaft")
		shafts.set_shader_parameter("sun_way", _sun.global_basis.z)
		shafts.set_shader_parameter("sun_colour", _sun.light_color)
	var pushers := PackedVector4Array()
	for node in get_tree().get_nodes_in_group(&"fighters"):
		var fighter := node as Node3D
		if fighter != null and pushers.size() < MAX_PUSHERS:
			pushers.append(Vector4(fighter.global_position.x, fighter.global_position.y, fighter.global_position.z, 1.1))
	pushers.resize(MAX_PUSHERS)
	for material in _grass_materials:
		material.set_shader_parameter("pushers", pushers)

# --- Grass fire (the `flammable_terrain` contract, see GrassFire) ---------------------------

func _cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / GrassFire.CELL), floori(z / GrassFire.CELL))

func is_flammable(at: Vector3) -> bool:
	return _grass_cells.has(_cell_of(at.x, at.z))

func ground_height(x: float, z: float) -> float:
	return _grass_cells.get(_cell_of(x, z), 0.0)

func grass_lit(cell: Vector2i, seconds: float) -> void:
	_burning[cell] = Vector2(0.0, seconds)

## Burnt out, or put out early by water: then it stays only as singed as it got.
func grass_out(cell: Vector2i, burnt: bool) -> void:
	var at := cell + Vector2i.ONE * (BURN_CELLS / 2)
	if _burning.erase(cell) and Rect2i(0, 0, BURN_CELLS, BURN_CELLS).has_point(at):
		_burn_image.set_pixelv(at, Color(1.0 if burnt else _burn_image.get_pixelv(at).r, 0.0, 0.0))
		_burn_map.update(_burn_image)

## How burnt a spot is, 0-1.
func burnt_at(x: float, z: float) -> float:
	return _burn_image.get_pixelv(_cell_of(x, z) + Vector2i.ONE * (BURN_CELLS / 2)).r

func _update_burning(delta: float) -> void:
	if _burning.is_empty():
		_flames.visible_instance_count = 0
		_fire_glow.visible = false
		if _fire_sound != null:
			Sound.stop(_fire_sound, 0.8)
			_fire_sound = null
		return
	if _fire_sound == null:
		_fire_sound = Sound.loop(&"fire_loop", _fire_glow, -7.0)
	for cell: Vector2i in _burning:
		_burning[cell] += Vector2(delta, 0.0)
	_burn_wait -= delta
	if _burn_wait > 0.0:
		return
	_burn_wait = 0.08
	for cell: Vector2i in _burning:
		var at := cell + Vector2i.ONE * (BURN_CELLS / 2)
		if Rect2i(0, 0, BURN_CELLS, BURN_CELLS).has_point(at):
			var t := clampf((_burning[cell] as Vector2).x / (_burning[cell] as Vector2).y, 0.0, 1.0)
			_burn_image.set_pixelv(at, Color(t, minf(t * 6.0, 1.0) * (1.0 - t * t * 0.6), 0.0))
	_burn_map.update(_burn_image)
	_place_flames()

## One draw call of flame cards for every burning cell; they grow in, then shrink as the grass runs out.
func _build_flames() -> void:
	_flames = MultiMesh.new()
	_flames.transform_format = MultiMesh.TRANSFORM_3D
	_flames.use_custom_data = true
	var card := QuadMesh.new()
	card.center_offset = Vector3(0.0, 0.46, 0.0)
	_flames.mesh = card
	_flames.instance_count = GrassFire.MAX_BURNING * FLAMES_PER_CELL
	_flames.visible_instance_count = 0
	var material := ShaderMaterial.new()
	material.shader = load(SHADERS + "flame.gdshader") as Shader
	# The same painted flame and colours as Fire's abilities.
	var painted := load("res://resources/vfx/materials/fire_grass_flame.tres") as ShaderMaterial
	for parameter: StringName in [&"sheet", &"ramp", &"backing", &"halo", &"halo_strength", &"hot_boost"]:
		material.set_shader_parameter(parameter, painted.get_shader_parameter(parameter))
	var instance := MultiMeshInstance3D.new()
	instance.name = "GrassFlames"
	instance.multimesh = _flames
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.custom_aabb = AABB(Vector3(-52.0, -3.0, -52.0), Vector3(104.0, 16.0, 104.0))
	add_child(instance)
	_fire_glow = OmniLight3D.new()
	_fire_glow.light_color = Color(1.0, 0.5, 0.16)
	_fire_glow.omni_range = 9.0
	_fire_glow.visible = false
	add_child(_fire_glow)

func _place_flames() -> void:
	var index := 0
	var centre := Vector3.ZERO
	for cell: Vector2i in _burning:
		var t := clampf((_burning[cell] as Vector2).x / (_burning[cell] as Vector2).y, 0.0, 1.0)
		var strength := smoothstep(0.0, 0.12, t) * (1.0 - 0.75 * smoothstep(0.55, 1.0, t))
		var ground: float = _grass_cells.get(cell, 0.0)
		centre += Vector3((cell.x + 0.5) * GrassFire.CELL, ground, (cell.y + 0.5) * GrassFire.CELL) / _burning.size()
		for i in range(FLAMES_PER_CELL):
			if index >= _flames.instance_count:
				break
			var luck := fposmod(sin(cell.x * 12.99 + cell.y * 78.23 + i * 37.7) * 43758.5, 1.0)
			var other := fposmod(luck * 57.3, 1.0)
			var at := Vector3((cell.x + (i % 2 + luck) * 0.5) * GrassFire.CELL, ground - 0.05, (cell.y + (i / 2 + other) * 0.5) * GrassFire.CELL)
			_flames.set_instance_transform(index, Transform3D(Basis.IDENTITY, at))
			_flames.set_instance_custom_data(index, Color(luck, 1.1 + other * 0.9, strength, 0.0))
			index += 1
	_flames.visible_instance_count = index
	_fire_glow.visible = true
	_fire_glow.position = centre + Vector3.UP * 1.6
	_fire_glow.light_energy = minf(_burning.size() * 0.16, 1.8) * randf_range(0.85, 1.1)

# --- Materials ---------------------------------------------------------------------------

func _texture(stem: String) -> Texture2D:
	return load(TEXTURES + stem + ".png") as Texture2D

func _shader_material(shader: String, textures: Dictionary, values: Dictionary = {}) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load(SHADERS + shader + ".gdshader") as Shader
	material.set_shader_parameter("valley_noise", _texture("noise"))
	if shader in ["ground", "grass", "flower", "butterfly"]:
		material.set_shader_parameter("burn_map", _burn_map)
	for parameter: String in textures:
		material.set_shader_parameter(parameter, _texture(textures[parameter]))
	for parameter: String in values:
		material.set_shader_parameter(parameter, values[parameter])
	return material

## The game material for a Blender material name (`variant` recolours leaves: "tall", "blossom"; "carried"
## keeps the painted stone and moss fixed to a piece that moves).
func _material(material_name: String, variant: String = "") -> Material:
	if variant == "near":
		variant = ""
	var key := material_name + variant
	if _materials.has(key):
		return _materials[key]
	var made: Material
	match material_name:
		"Verdant_Ground":
			made = _shader_material("ground", {"meadow_texture": "meadow", "path_texture": "path", "pebble_texture": "pebbles"})
		"Verdant_Rock":
			made = _shader_material("rock", {"rock_texture": "rock", "moss_texture": "meadow"})
			made.next_pass = ToonStyle.outline(0.0016)
		"Verdant_Bark":
			made = _shader_material("bark", {"bark_texture": "bark", "moss_texture": "meadow"})
			made.next_pass = ToonStyle.outline(0.0016)
		"Verdant_Splinter":
			made = ToonStyle.world(false, false, 0.1)
			made.set_shader_parameter("albedo", Color(0.80, 0.62, 0.40))
		"Verdant_Ice":
			made = _shader_material("ice", {})
		"Verdant_Leaves":
			made = _shader_material("leaves", {"leaf_texture": "blossom" if variant == "blossom" else "leaves"}, {"back_light": 0.5})
			if variant == "tall":
				made.set_shader_parameter("low_tint", Vector3(0.50, 0.66, 0.52))
				made.set_shader_parameter("top_tint", Vector3(1.20, 1.02, 0.66))
			elif variant == "blossom":
				made.set_shader_parameter("low_tint", Vector3(0.74, 0.66, 0.84))
				made.set_shader_parameter("top_tint", Vector3(1.08, 1.0, 0.98))
		"Verdant_LeafCore":
			var core := Color(0.17, 0.31, 0.12) if variant != "blossom" else Color(0.45, 0.26, 0.33)
			made = ToonStyle.world(false, false, 0.2)
			made.set_shader_parameter("albedo", core)
		"Verdant_Ivy":
			made = _shader_material("leaves", {"leaf_texture": "ivy"}, {"hang": true, "sway": 0.12, "back_light": 0.3})
		"Verdant_Fern":
			made = _shader_material("leaves", {"leaf_texture": "fern"}, {"sway": 0.05, "back_light": 0.35})
		"Verdant_Grass":
			made = _shader_material("grass", {}, {"back_light": 0.35, "blade_height": 0.9 if variant == "tall" else 0.4})
			_grass_materials.append(made)
		"Verdant_Flower":
			made = _shader_material("flower", {}, {"back_light": 0.3})
		"Verdant_Butterfly":
			made = _shader_material("butterfly", {}, {"back_light": 0.3})
			_grass_materials.append(made)                          # it also needs to know where the fighters are
		"Verdant_Fish":
			made = _shader_material("fish", {})
		"Verdant_Shaft":
			made = _shader_material("shaft", {})
		"Verdant_Water":
			made = _shader_material("river", {})
		"Verdant_Fall":
			made = _shader_material("waterfall", {})
		"Verdant_Far":
			made = _shader_material("far", {})
		_:
			push_warning("No valley material for %s" % material_name)
			made = StandardMaterial3D.new()
	if variant == "carried":
		(made as ShaderMaterial).set_shader_parameter("carried", true)
	_materials[key] = made
	return made

func _dress(instance: MeshInstance3D) -> void:
	var material_name := instance.mesh.surface_get_material(0).resource_name
	var moves := String(instance.name).begins_with("HZ_") or String(instance.name).begins_with("ART_Boulder") or String(instance.name) == "ART_Log"
	for surface in range(instance.mesh.get_surface_count()):
		var stem := instance.mesh.surface_get_material(surface).resource_name
		instance.set_surface_override_material(surface, _material(stem, "carried" if moves and stem in ["Verdant_Rock", "Verdant_Bark"] else ""))
	if material_name in ["Verdant_Far", "Verdant_Water", "Verdant_Fall", "Verdant_Ground"]:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if String(instance.name).begins_with("ART_DecoSolid"):
		var body := StaticBody3D.new()
		body.name = "DecoCollision"
		var shape := CollisionShape3D.new()
		shape.shape = instance.mesh.create_trimesh_shape()
		body.add_child(shape)
		instance.add_child(body)

# --- Scatter -----------------------------------------------------------------------------

## Walks the painted ground's triangles and plants by their vertex colours (r meadow, g path, b pebbles, a shade).
func _scatter(ground: MeshInstance3D, tall_grass: Array[Vector3]) -> void:
	var arrays := ground.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var floor_level := String(ground.name) == "ART_Ground"
	var density := 6.5 if String(ground.name) != "ART_Rim" else 0.12
	for t in range(0, index.size(), 3):
		var a := points[index[t]]
		var b := points[index[t + 1]]
		var c := points[index[t + 2]]
		var wanted := (b - a).cross(c - a).length() * 0.5 * density
		var count := int(wanted) + (1 if _rng.randf() < wanted - floorf(wanted) else 0)
		for _i in range(count):
			var u := _rng.randf()
			var v := _rng.randf()
			if u + v > 1.0:
				u = 1.0 - u
				v = 1.0 - v
			var at := a + (b - a) * u + (c - a) * v
			var paint := colours[index[t]] * (1.0 - u - v) + colours[index[t + 1]] * u + colours[index[t + 2]] * v
			_plant(at, paint, floor_level, tall_grass)

func _plant(at: Vector3, paint: Color, floor_level: bool, tall_grass: Array[Vector3]) -> void:
	var patch := _patches.get_noise_2d(at.x, at.z)
	if floor_level and paint.b > 0.25 and paint.b < 0.9:
		if patch > 0.12 and _rng.randf() < 0.32:
			_put("Reeds", at, _rng.randf_range(0.7, 1.15), "tall")
		return
	if paint.r < 0.55:
		return
	if floor_level and paint.a < 0.93:                          # the strip along the cliffs
		var roll := _rng.randf()
		if roll < 0.10:
			_put("Fern", at, _rng.randf_range(0.8, 1.5))
			return
		if roll < 0.135:
			_put("Bush_Leaves", at, _rng.randf_range(0.7, 1.25))
			return
	for spot in tall_grass:
		if Vector2(at.x - spot.x, at.z - spot.z).length() < 4.6 + patch * 3.0:
			_put("TallGrass", at, _rng.randf_range(0.85, 1.2), "tall")
			return
	var flowers := _patches.get_noise_2d(at.x * 2.3 + 200.0, at.z * 2.3)
	if flowers > 0.16 and _rng.randf() < 0.3:
		var kind := _patches.get_noise_2d(at.x * 0.8 - 300.0, at.z * 0.8)
		if at.y < 9.0:
			_blooms.append(at)
		_put("Bluebell" if kind > 0.12 else "Poppy" if kind < -0.2 else "Daisy", at, _rng.randf_range(0.95, 1.4) * (0.8 if kind < -0.2 else 1.0))
	_put("Grass", at, _rng.randf_range(0.65, 1.15) * (1.0 + patch * 0.45), "near" if _rng.randf() < 0.55 else "")

func _place_tree(foot: Vector3, size: float) -> void:
	var tall := _rng.randf() < 0.45
	var variant := "blossom" if not tall and _rng.randf() < 0.3 else "tall" if tall else ""
	var tree := "TreeTall" if tall else "TreeRound"
	var turn := _rng.randf() * TAU
	for part: String in ["_Wood", "_Leaves", "_Leaves_Core"]:
		_put(tree + part, foot, size, variant, turn)

func _put(kind: String, at: Vector3, size: float, variant: String = "", turn: float = INF) -> void:
	if kind in ["Grass", "TallGrass"] and at.y < 9.0:                 # not the rim's turf, high above the fight
		var cell := _cell_of(at.x, at.z)
		_grass_cells[cell] = maxf(at.y, _grass_cells.get(cell, -INF))
	if kind == "Bush_Leaves":
		turn = _rng.randf() * TAU
		_put("Bush_Leaves_Core", at, size, variant, turn)
	var angle := turn if turn != INF else _rng.randf() * TAU
	var key := "%s|%s|%d|%d" % [kind, variant, floori(at.x / CELL), floori(at.z / CELL)]
	if not _placed.has(key):
		_placed[key] = [] as Array[Transform3D]
	(_placed[key] as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP, angle).scaled(Vector3.ONE * size), at))

func _flush() -> void:
	for key: String in _placed:
		var parts := key.split("|")
		var spots: Array[Transform3D] = _placed[key]
		var mesh := _kit[parts[0]] as Mesh
		var centre := Vector3.ZERO
		for spot in spots:
			centre += spot.origin / spots.size()
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = mesh
		multi.instance_count = spots.size()
		for i in range(spots.size()):
			multi.set_instance_transform(i, spots[i].translated(-centre))
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = multi
		instance.position = centre
		var material_name := mesh.surface_get_material(0).resource_name
		instance.material_override = _material(material_name, parts[1])
		if material_name in ["Verdant_Grass", "Verdant_Flower", "Verdant_Fern"]:
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			instance.visibility_range_end = GRASS_NEAR if parts[1] == "near" else GRASS_RANGE
		elif material_name == "Verdant_Leaves":                 # the rounder core casts the tree's shadow
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)
	_placed.clear()

# --- Life --------------------------------------------------------------------------------

func _build_mist(at: Vector3) -> void:
	var mist := emitter(46, 3.2, Vector3(2.8, 0.3, 1.2), Vector3(0.0, 1.1, 0.7), Color(0.94, 0.99, 1.0, 0.16), 2.6)
	mist.position = at + Vector3(0.0, 0.5, 0.4)
	add_child(mist)
	var spray := emitter(70, 0.9, Vector3(2.4, 0.1, 0.8), Vector3(0.0, 3.0, 1.0), Color(1.0, 1.0, 1.0, 0.75), 0.13)
	(spray.process_material as ParticleProcessMaterial).gravity = Vector3(0.0, -7.0, 0.0)
	spray.position = at + Vector3(0.0, 0.1, 0.3)
	add_child(spray)

## Petals and seed fluff on the wind, over the whole valley.
func _build_drift() -> void:
	for look: Array in [[90, Color(0.99, 0.80, 0.83, 0.95), 0.11, -0.45], [110, Color(1.0, 0.99, 0.86, 0.8), 0.05, 0.05]]:
		var drift := emitter(look[0], 11.0, Vector3(34.0, 5.0, 36.0), Vector3(1.4, look[3], 0.8), look[1], look[2])
		drift.position = Vector3(-6.0, 6.0, -4.0)
		add_child(drift)

## A soft-dot particle cloud (mist, spray, petals).
static func emitter(amount: int, lifetime: float, extents: Vector3, velocity: Vector3, colour: Color, size: float) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.amount = amount
	particles.lifetime = lifetime
	particles.preprocess = lifetime
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = extents
	process.direction = velocity.normalized()
	process.spread = 28.0
	process.initial_velocity_min = velocity.length() * 0.6
	process.initial_velocity_max = velocity.length() * 1.2
	process.gravity = Vector3.ZERO
	process.angle_max = 360.0
	process.angular_velocity_max = 60.0
	process.scale_min = 0.6
	process.scale_max = 1.4
	var fade := Gradient.new()
	fade.set_color(0, Color(colour, 0.0))
	fade.add_point(0.2, colour)
	fade.add_point(0.65, colour)
	fade.set_color(fade.get_point_count() - 1, Color(colour, 0.0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	process.color_ramp = ramp
	particles.process_material = process
	var dot := GradientTexture2D.new()
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	dot.gradient = Gradient.new()
	dot.gradient.colors = PackedColorArray([Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)] if size < 0.5 else [Color.WHITE, Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)])
	dot.gradient.offsets = PackedFloat32Array([0.0, 0.7 if size < 0.5 else 0.45, 1.0])
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = dot
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size * (0.6 if size < 0.5 else 1.0))
	quad.material = material
	particles.draw_pass_1 = quad
	particles.visibility_aabb = AABB(-extents - Vector3.ONE * 16.0, extents * 2.0 + Vector3.ONE * 32.0)
	return particles

## One draw call; butterfly.gdshader flies them.
func _build_butterflies() -> void:
	var swarm := _cards(_kit["LIFE_Butterfly"] as Mesh, BUTTERFLIES, _material("Verdant_Butterfly"))
	for i in range(BUTTERFLIES):
		var home := _blooms[_rng.randi() % _blooms.size()]
		swarm.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * _rng.randf_range(0.8, 1.2)), home))
		swarm.multimesh.set_instance_custom_data(i, Color(_rng.randf(), _rng.randf(), 0.0, 0.0))
	swarm.name = "Butterflies"

## Sunbeams through the oak, under the floor's trees and into the waterfall's mist.
func _build_shafts(trunks: Array[Vector3]) -> void:
	var beams: Array[Array] = []                                  # foot, width, length, strength
	var oak := (_pieces["ART_DecoSolid_Oak"] as MeshInstance3D).get_aabb().get_center()
	for i in range(13):
		var out := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 13.0) * _rng.randf_range(4.5, 10.5)
		beams.append([Vector3(oak.x + out.x, ground_height(oak.x + out.x, oak.z + out.z), oak.z + out.z), _rng.randf_range(1.6, 3.4), 14.0, 0.40])
	for foot in trunks:
		for _i in range(2):
			beams.append([foot + Vector3(_rng.randf_range(-2.2, 2.2), 0.0, _rng.randf_range(-2.2, 2.2)), _rng.randf_range(1.2, 2.2), 8.0, 0.30])
	for i in range(4):
		beams.append([Vector3(-9.0 + i * 2.8, 0.0, -32.0 + _rng.randf_range(-2.0, 2.0)), _rng.randf_range(2.6, 4.0), 17.0, 0.26])
	var card := QuadMesh.new()
	card.center_offset = Vector3(0.0, 0.5, 0.0)
	var shafts := _cards(card, beams.size(), _material("Verdant_Shaft"))
	shafts.name = "SunShafts"
	for i in range(beams.size()):
		shafts.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, beams[i][0]))
		shafts.multimesh.set_instance_custom_data(i, Color(beams[i][1], beams[i][2], _rng.randf(), beams[i][3]))

## `count` instances of a mesh placed by its shader, drawn in one call and never culled by their rest pose.
func _cards(mesh: Mesh, count: int, material: Material) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_custom_data = true
	multi.mesh = mesh
	multi.instance_count = count
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multi
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.custom_aabb = AABB(Vector3(-52.0, -3.0, -52.0), Vector3(104.0, 30.0, 104.0))
	add_child(instance)
	return instance

func _build_birds() -> void:
	for i in range(BIRD_COUNT):
		var bird := ValleyBird.new()
		bird.setup(BIRD, _rng.randi())
		add_child(bird)
