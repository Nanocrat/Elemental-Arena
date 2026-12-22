class_name ColosseumArt
extends Node3D
## The visible Hollow Colosseum: loads the art GLB (tools/blender/hollow_colosseum/art.py), gives every
## `Colo_*` material its shader, hangs the moving pieces' art on ColosseumFloor's blocks, lights the seams
## and the giants' eyes before the floor moves, burns the braziers and walks the sunbeam over the floor.

const ART: String = "res://assets/environments/hollow_colosseum/colosseum_art.glb"
const PLANTS: String = "res://assets/environments/verdant_valley/verdant_plants.glb"
const TEXTURES: String = "res://assets/materials/textures/hollow_colosseum/colosseum_"
const VALLEY_TEXTURES: String = "res://assets/materials/textures/verdant_valley/verdant_"
## The beam's spot wanders between these two points on the floor and back.
const BEAM_FROM: Vector3 = Vector3(-7.0, 0.0, 5.0)
const BEAM_TO: Vector3 = Vector3(8.0, 0.0, -4.0)
const BEAM_SECONDS: float = 150.0
const SKYLIGHT: Vector3 = Vector3(0.0, 31.0, 0.0)
const FLAME_LIGHT: Color = Color(1.0, 0.62, 0.30)
const CALM_EYES: float = 0.85
const ELEMENT_COLOURS: Dictionary = {
	"Fire": Color(1.0, 0.42, 0.14), "Water": Color(0.24, 0.68, 1.0), "Earth": Color(0.36, 0.95, 0.42), "Air": Color(0.86, 0.96, 1.0),
}
## Pieces the sunbeam can reach; everything else skips the shadow pass.
const CASTERS: Array[String] = ["ART_Rock", "ART_Crags", "ART_Ivy", "ART_Roots", "ART_Monolith", "ART_Low", "ART_Platform", "ART_Lane", "ART_Brazier"]

var _materials: Dictionary = {}
var _pieces: Dictionary = {}
var _eyes: Array[MeshInstance3D] = []
var _fires: Array[OmniLight3D] = []
var _sun: DirectionalLight3D
var _bounce: OmniLight3D
var _shafts: MultiMeshInstance3D
var _clock: float = 0.0
var _warning: Tween

func build(sun: DirectionalLight3D) -> void:
	_sun = sun
	var art := (load(ART) as PackedScene).instantiate() as Node3D
	art.name = "Art"
	add_child(art)
	for node in art.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		_pieces[String(instance.name)] = instance
		_dress(instance)
	_build_trees(art.find_children("RIMTREE_*", "Node3D", true, false))
	_bounce = OmniLight3D.new()                                  # the beam's light thrown back up off the pale floor
	_bounce.light_color = Color(1.0, 0.86, 0.66)
	_bounce.light_energy = 1.7
	_bounce.omni_range = 46.0
	_bounce.omni_attenuation = 0.9
	add_child(_bounce)
	var motes := VerdantArt.emitter(110, 12.0, Vector3(11.0, 9.0, 11.0), Vector3(0.12, -0.16, 0.08), Color(1.0, 0.92, 0.72, 0.55), 0.045)
	motes.position = Vector3(0.0, 10.0, 0.0)
	add_child(motes)
	_build_shafts()
	_move_beam()

## Hangs the art of one moving block on the body that carries it; returns that art.
func ride(block: ColosseumFloor.Block) -> MeshInstance3D:
	var foot := Vector3(block.body.global_position.x, 0.0, block.body.global_position.z)
	for piece_name: String in _pieces:
		if not piece_name.begins_with("ART_%s_" % block.kind):
			continue
		var piece := _pieces[piece_name] as MeshInstance3D
		var middle := piece.get_aabb().get_center()              # modelled in place, so this is where it stands
		if Vector2(middle.x - foot.x, middle.z - foot.z).length() < 0.5:
			piece.reparent(block.body, false)
			piece.position = -foot
			return piece
	push_error("No art for the %s at %s" % [block.kind, foot])
	return null

## Follows the floor's warnings: the seams round the pieces about to move, and all the giants' eyes.
func follow(moving_floor: ColosseumFloor) -> void:
	moving_floor.warned.connect(func(next: ColosseumFloor.Layout) -> void:
		var bright: Array[MeshInstance3D] = []
		for block in moving_floor.movers(next):
			bright.append(_seam(block))
		if _warning != null:
			_warning.kill()
		_warning = create_tween()
		_warning.tween_method(_blaze.bind(bright), 0.0, 1.0, ColosseumFloor.WARNING_SECONDS)
		_warning.tween_interval(ColosseumFloor.MOVE_SECONDS)
		_warning.tween_method(func(t: float) -> void: _set_glow(bright, 1.0 - t, 2.2), 0.0, 1.0, 0.8))
	moving_floor.raised.connect(func(block: ColosseumFloor.Block) -> void:
		var seam := _seam(block)
		create_tween().tween_method(func(t: float) -> void: seam.set_instance_shader_parameter("power", 2.2 * (1.0 - t)), 0.0, 1.0, 1.4))

func _seam(block: ColosseumFloor.Block) -> MeshInstance3D:
	var number := String(block.body.name).get_slice("_", 1)
	return _pieces["ART_Seam_%s_%s" % [block.kind, number]] as MeshInstance3D

## Three slow pulses, each brighter: one for every second left.
func _blaze(t: float, bright: Array[MeshInstance3D]) -> void:
	_set_glow(bright, clampf(t * 2.5, 0.0, 1.0) * (0.72 + 0.28 * cos(t * TAU * 3.0 + PI)), lerpf(1.2, 2.2, t))

func _set_glow(bright: Array[MeshInstance3D], amount: float, height: float) -> void:
	for seam in bright:
		seam.set_instance_shader_parameter("power", amount * height)
	for eyes in _eyes:
		eyes.set_instance_shader_parameter("power", CALM_EYES + amount * (height + 0.6))

func _process(delta: float) -> void:
	_clock += delta
	_move_beam()
	for i in range(_fires.size()):
		_fires[i].light_energy = 2.3 + 0.35 * sin(_clock * 7.3 + i * 2.1) + 0.2 * sin(_clock * 17.0 + i)

func _move_beam() -> void:
	var t := smoothstep(0.0, 1.0, pingpong(_clock / BEAM_SECONDS + 0.25, 1.0))
	var spot := BEAM_FROM.lerp(BEAM_TO, t)
	_sun.global_basis = Basis.looking_at(spot - SKYLIGHT, Vector3.FORWARD)
	_bounce.position = spot + Vector3.UP * 2.5
	_shafts.position = spot
	(_shafts.material_override as ShaderMaterial).set_shader_parameter("sun_way", _sun.global_basis.z)

func _dress(instance: MeshInstance3D) -> void:
	var piece_name := String(instance.name)
	for surface in range(instance.mesh.get_surface_count()):
		instance.set_surface_override_material(surface, _material(instance.mesh.surface_get_material(surface).resource_name))
	var casts := CASTERS.any(func(stem: String) -> bool: return piece_name.begins_with(stem))
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED if casts else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if piece_name.begins_with("GIANT_"):
		for element: String in ELEMENT_COLOURS:
			if piece_name.contains(element) and (piece_name.ends_with("Glow") or piece_name.ends_with("Sign")):
				instance.set_instance_shader_parameter("colour", ELEMENT_COLOURS[element])
				instance.set_instance_shader_parameter("power", CALM_EYES)
				_eyes.append(instance)
	elif piece_name.begins_with("ART_Monolith"):
		instance.set_instance_shader_parameter("power", 0.55)
	elif piece_name == "ART_Walls":
		instance.set_instance_shader_parameter("power", 0.7)

func _material(material_name: String) -> Material:
	if _materials.has(material_name):
		return _materials[material_name]
	var made: Material
	match material_name:
		"Colo_Floor":
			made = _stone("floor", 5.0, 0.55)
		"Colo_Sandstone":
			made = _stone("sandstone", 4.0, 1.0)
			made.next_pass = ToonStyle.outline(0.0016)
		"Colo_Slate":
			made = _stone("slate", 3.0, 0.9)
			made.next_pass = ToonStyle.outline(0.0016)
		"Colo_Rock":
			made = _stone("rock", 14.0, 0.8)
			made.set_shader_parameter("lichen", 1.0)
			made.set_shader_parameter("strata", 1.0)
		"Colo_Bronze":
			made = _stone("bronze", 1.6, 1.0)
			made.next_pass = ToonStyle.outline(0.0016)
		"Colo_Glow", "Colo_Seam":
			made = _shader("res://shaders/colosseum/glow.gdshader")
		"Colo_Cloth":
			made = _shader("res://shaders/colosseum/banner.gdshader")
		"Colo_Coal":
			made = ToonStyle.world(false)
			made.set_shader_parameter("albedo", Color(0.16, 0.08, 0.06))
		"Colo_Root":
			made = ToonStyle.world(false)
			made.set_shader_parameter("albedo", Color(0.34, 0.25, 0.18))
		"Verdant_Ivy":
			made = _leaves("ivy", {"hang": true, "sway": 0.12, "back_light": 0.5})
		"Verdant_Leaves":
			made = _leaves("leaves", {"back_light": 0.5})
		_:
			push_warning("No colosseum material for %s" % material_name)
			made = StandardMaterial3D.new()
	_materials[material_name] = made
	return made

func _shader(path: String) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load(path) as Shader
	material.set_shader_parameter("valley_noise", load(VALLEY_TEXTURES + "noise.png"))
	material.set_shader_parameter("cloud_strength", 0.0)
	return material

func _stone(texture: String, metres: float, tone_range: float) -> ShaderMaterial:
	var material := _shader("res://shaders/colosseum/stone.gdshader")
	material.set_shader_parameter("stone_texture", load(TEXTURES + texture + ".png"))
	material.set_shader_parameter("texture_metres", metres)
	material.set_shader_parameter("tone_range", tone_range)
	return material

func _leaves(texture: String, values: Dictionary) -> ShaderMaterial:
	var material := _shader("res://shaders/valley/leaves.gdshader")
	material.set_shader_parameter("leaf_texture", load(VALLEY_TEXTURES + texture + ".png"))
	for parameter: String in values:
		material.set_shader_parameter(parameter, values[parameter])
	return material

## The valley's round trees, looking in over the skylight's edge.
func _build_trees(spots: Array[Node]) -> void:
	var plants := (load(PLANTS) as PackedScene).instantiate()
	for part: String in ["TreeRound_Wood", "TreeRound_Leaves"]:
		var mesh := (plants.find_child(part, true, false) as MeshInstance3D).mesh
		for spot in spots:
			var tree := MeshInstance3D.new()
			tree.mesh = mesh
			tree.material_override = _material("Colo_Root" if part.ends_with("Wood") else "Verdant_Leaves")
			tree.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			tree.position = (spot as Node3D).position
			tree.rotation.y = tree.position.x * 3.0
			add_child(tree)
	plants.free()

## Streaks of light inside the beam, standing on its spot and leaning with the sun.
func _build_shafts() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_custom_data = true
	var card := QuadMesh.new()
	card.center_offset = Vector3(0.0, 0.5, 0.0)
	multi.mesh = card
	multi.instance_count = 14
	for i in range(multi.instance_count):
		var out := Vector3(rng.randf_range(1.0, 8.5), 0.0, 0.0).rotated(Vector3.UP, TAU * i / multi.instance_count)
		multi.set_instance_transform(i, Transform3D(Basis.IDENTITY, out))
		multi.set_instance_custom_data(i, Color(rng.randf_range(2.2, 5.0), 31.0, rng.randf(), rng.randf_range(0.16, 0.34)))
	_shafts = MultiMeshInstance3D.new()
	_shafts.name = "SunShafts"
	_shafts.multimesh = multi
	_shafts.material_override = _shader("res://shaders/valley/shaft.gdshader")
	(_shafts.material_override as ShaderMaterial).set_shader_parameter("sun_colour", _sun.light_color)
	_shafts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shafts.custom_aabb = AABB(Vector3(-24.0, 0.0, -24.0), Vector3(48.0, 34.0, 48.0))
	add_child(_shafts)

## A mesh of the art GLB by its Blender name, null if missing.
func piece(piece_name: String) -> MeshInstance3D:
	return _pieces.get(piece_name) as MeshInstance3D

## Fire's own painted flames round a point, with a warm light: a brazier's coals or a burning patch of floor.
## `tall` is the middle flame's height; the ring's flames are a little over half of it.
func make_fire(count: int, radius: float, tall: float, light_range: float) -> Node3D:
	var fire := Node3D.new()
	add_child(fire)
	var flames := MultiMesh.new()
	flames.transform_format = MultiMesh.TRANSFORM_3D
	flames.use_custom_data = true
	var card := QuadMesh.new()
	card.center_offset = Vector3(0.0, 0.46, 0.0)
	flames.mesh = card
	flames.instance_count = count
	for j in range(count):
		var out := Vector3(radius * sqrt(float(j) / count), 0.0, 0.0).rotated(Vector3.UP, 2.4 * j)
		flames.set_instance_transform(j, Transform3D(Basis.IDENTITY, out))
		flames.set_instance_custom_data(j, Color(fposmod(_fires.size() * 0.37 + j * 0.29, 1.0), tall if j == 0 else tall * 0.62, 1.0, 0.0))
	var instance := MultiMeshInstance3D.new()
	instance.name = "Flames"
	instance.multimesh = flames
	instance.material_override = _flame_material()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.custom_aabb = AABB(Vector3(-radius - 2.0, -0.5, -radius - 2.0), Vector3(radius * 2.0 + 4.0, tall + 2.0, radius * 2.0 + 4.0))
	fire.add_child(instance)
	var light := OmniLight3D.new()
	light.light_color = FLAME_LIGHT
	light.omni_range = light_range
	light.position = Vector3.UP * 0.9
	fire.add_child(light)
	_fires.append(light)
	return fire

func _flame_material() -> ShaderMaterial:
	if _materials.has("Flame"):
		return _materials["Flame"]
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/valley/flame.gdshader") as Shader
	var painted := load("res://resources/vfx/materials/fire_grass_flame.tres") as ShaderMaterial
	for parameter: StringName in [&"sheet", &"ramp", &"backing", &"halo", &"halo_strength", &"hot_boost"]:
		material.set_shader_parameter(parameter, painted.get_shader_parameter(parameter))
	_materials["Flame"] = material
	return material
