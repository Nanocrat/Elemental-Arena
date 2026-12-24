class_name ColosseumArt
extends Node3D
## The visible Hollow Colosseum: loads the art GLB (tools/blender/hollow_colosseum/art.py), gives every
## `Colo_*` material its shader, hangs the moving pieces' art on ColosseumFloor's blocks, lights the seams
## and the giants' eyes before the floor moves, burns the braziers and walks the sunbeam over the floor.
## Runs nothing that touches the fight.

const ART: String = "res://assets/environments/hollow_colosseum/colosseum_art.glb"
const PLANTS: String = "res://assets/environments/verdant_valley/verdant_plants.glb"
const TEXTURES: String = "res://assets/materials/textures/hollow_colosseum/colosseum_"
const VALLEY_TEXTURES: String = "res://assets/materials/textures/verdant_valley/verdant_"
## The beam's spot wanders between these two points on the floor and back.
const BEAM_FROM: Vector3 = Vector3(-7.0, 0.0, 5.0)
const BEAM_TO: Vector3 = Vector3(8.0, 0.0, -4.0)
const BEAM_SECONDS: float = 150.0
const SKYLIGHT: Vector3 = Vector3(0.0, 31.0, 0.0)
const FLAME_LIGHT: Color = Color(1.0, 0.68, 0.34)
const LAMP_LIGHT: Color = Color(1.0, 0.66, 0.26)
## The floor is on its own render layer, so the bounce light under the vault leaves it alone.
const FLOOR_LAYER: int = 1 << 10
## The vault too: the even cave light (CaveFill, by its cull mask) skips it, so the braziers can warm it.
const VAULT_LAYER: int = 1 << 11
## The pool of sun on the floor, and the narrower column of lit air above it.
const POOL_RADIUS: float = 10.0
const BEAM_RADIUS: float = 7.5
const MOTES: int = 420
const CALM_EYES: float = 1.3
## Light of a hanging brazier (its fires on the floor burn at half of it).
const BRAZIER_LIGHT: float = 3.6
const ELEMENT_COLOURS: Dictionary = {
	"Fire": Color(1.0, 0.42, 0.14), "Water": Color(0.24, 0.68, 1.0), "Earth": Color(0.36, 0.95, 0.42), "Air": Color(0.86, 0.96, 1.0),
}
## Pieces the sunbeam can reach; everything else skips the shadow pass.
const CASTERS: Array[String] = ["ART_Rock", "ART_Crags", "ART_Ribs", "ART_Ivy", "ART_Roots", "ART_Monolith", "ART_Low", "ART_Platform", "ART_Lane", "ART_Brazier"]

var _materials: Dictionary = {}
var _pieces: Dictionary = {}
var _eyes: Array[MeshInstance3D] = []
var _fires: Array[OmniLight3D] = []
var _sun: DirectionalLight3D
var _bounce: OmniLight3D
## Materials that follow the sun: the beam and the dust in it.
var _sunlit: Array[ShaderMaterial] = []
var _held: bool = false
var _clock: float = 0.0
var _sun_clock: float = 0.0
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
	_bounce.light_energy = 0.85
	_bounce.light_cull_mask = 0xFFFFF & ~FLOOR_LAYER
	_bounce.omni_range = 46.0
	_bounce.omni_attenuation = 0.9
	add_child(_bounce)
	_build_motes()
	_move_beam()

## Holds the sun where it is (the select stage and training), or lets it go.
func hold_sun(hold: bool = true) -> void:
	_held = hold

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
	if not _held:
		_sun_clock += delta
		_move_beam()
	for i in range(_fires.size()):
		var flicker := 1.0 + 0.10 * sin(_clock * 7.3 + i * 2.1) + 0.05 * sin(_clock * 17.0 + i)
		_fires[i].light_energy = flicker * (BRAZIER_LIGHT if _fires[i].omni_range > 12.0 else BRAZIER_LIGHT * 0.5)

func _move_beam() -> void:
	var t := smoothstep(0.0, 1.0, pingpong(_sun_clock / BEAM_SECONDS + 0.25, 1.0))
	var spot := BEAM_FROM.lerp(BEAM_TO, t)
	_sun.global_basis = Basis.looking_at(spot - SKYLIGHT, Vector3.FORWARD)
	_bounce.position = spot + Vector3.UP * 2.5
	for material in _sunlit:
		material.set_shader_parameter("spot", spot)
		material.set_shader_parameter("sun_way", _sun.global_basis.z)

func _dress(instance: MeshInstance3D) -> void:
	var piece_name := String(instance.name)
	for surface in range(instance.mesh.get_surface_count()):
		instance.set_surface_override_material(surface, _material(instance.mesh.surface_get_material(surface).resource_name))
	var casts := CASTERS.any(func(stem: String) -> bool: return piece_name.begins_with(stem))
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED if casts else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if piece_name == "ART_Floor":
		instance.layers = FLOOR_LAYER
	elif piece_name == "ART_Rock":
		instance.layers = VAULT_LAYER
	elif piece_name == "ART_Beam":
		instance.custom_aabb = AABB(Vector3(-30.0, -1.0, -30.0), Vector3(60.0, 40.0, 60.0))
		_sunlit.append(_material("Colo_Beam") as ShaderMaterial)
	elif piece_name == "ART_Lamps":
		instance.set_instance_shader_parameter("colour", LAMP_LIGHT)
		instance.set_instance_shader_parameter("power", 1.5)
	elif piece_name.begins_with("GIANT_"):
		for element: String in ELEMENT_COLOURS:
			if piece_name.contains(element):
				instance.set_instance_shader_parameter("accent", (ELEMENT_COLOURS[element] as Color) * 0.16)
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
			made = _shader("res://shaders/colosseum/floor.gdshader")
			made.set_shader_parameter("floor_map", load(TEXTURES + "floor.png"))
			made.set_shader_parameter("grain", load(TEXTURES + "grain.png"))
			made.set_shader_parameter("side_texture", load(TEXTURES + "sandstone.png"))
			made.set_shader_parameter("radius", POOL_RADIUS)
			_sunlit.append(made)
		"Colo_Sandstone":
			made = _stone("sandstone", 4.0, 1.0)
			made.set_shader_parameter("moss_from", 8.6)
			made.next_pass = ToonStyle.outline(0.0016)
		"Colo_Slate":
			made = _stone("slate", 3.0, 0.9)
			made.next_pass = ToonStyle.outline(0.0016)
		"Colo_Giant":
			made = _stone("sandstone", 5.0, 0.8)
			made.set_shader_parameter("daylight_strength", 1.25)
			made.set_shader_parameter("edge_light", 1.6)
			made.set_shader_parameter("moss_from", 6.0)
			made.next_pass = ToonStyle.outline(0.0016)
		"Colo_Dune":
			made = _stone("sandstone", 6.0, 0.6)
		"Colo_Vault":
			made = _stone("rock", 15.0, 0.55)
			made.set_shader_parameter("daylight_strength", 0.44)
			made.set_shader_parameter("calm", 0.45)
			made.set_shader_parameter("fire_lit", 2.2)
			made.set_shader_parameter("lichen", 1.0)
			made.set_shader_parameter("strata", 1.0)
		"Colo_Rock":
			made = _stone("rock", 9.0, 0.8)
			made.set_shader_parameter("moss_from", 9.0)
			made.set_shader_parameter("lichen", 1.0)
			made.set_shader_parameter("strata", 1.0)
		"Colo_Bronze":
			made = _stone("bronze", 1.6, 1.0)
			made.next_pass = ToonStyle.outline(0.0016)
		"Colo_Glow", "Colo_Seam":
			made = _shader("res://shaders/colosseum/glow.gdshader")
		"Colo_Cloth":
			made = _shader("res://shaders/colosseum/banner.gdshader")
		"Colo_Beam":
			made = _shader("res://shaders/colosseum/beam.gdshader")
			made.set_shader_parameter("radius", BEAM_RADIUS)
		"Colo_Sand":
			made = _shader("res://shaders/colosseum/falling.gdshader")
		"Colo_Water":
			made = _shader("res://shaders/colosseum/falling.gdshader")
			for value: Array in [["body", Color(0.45, 0.78, 0.86)], ["bright", Color(0.95, 1.0, 1.0)], ["speed", 1.1], ["steady", 1.0], ["solid", 0.85]]:
				made.set_shader_parameter(value[0], value[1])
		"Colo_Pool":
			made = _shader("res://shaders/colosseum/pool.gdshader")
		"Colo_Coal":
			made = ToonStyle.world(false)
			made.set_shader_parameter("albedo", Color(0.16, 0.08, 0.06))
		"Colo_Root":
			made = ToonStyle.world(false)
			made.set_shader_parameter("albedo", Color(0.44, 0.32, 0.22))
		"Verdant_Ivy":
			made = _leaves("ivy", {"hang": true, "sway": 0.12, "back_light": 0.5})
		"Verdant_Fern":
			made = _leaves("fern", {"sway": 0.05, "back_light": 0.35})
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

## Dust that shows where the beam is (motes.gdshader flies it).
func _build_motes() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_custom_data = true
	multi.mesh = QuadMesh.new()
	multi.instance_count = MOTES
	for i in range(MOTES):
		var out := Vector2.from_angle(rng.randf() * TAU) * 20.0 * sqrt(rng.randf())
		multi.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(out.x, rng.randf() * 17.0, out.y)))
		multi.set_instance_custom_data(i, Color(rng.randf(), rng.randf_range(0.014, 0.038), rng.randf_range(0.6, 1.4)))
	var motes := MultiMeshInstance3D.new()
	motes.name = "Motes"
	motes.multimesh = multi
	motes.material_override = _shader("res://shaders/colosseum/motes.gdshader")
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	motes.custom_aabb = AABB(Vector3(-24.0, 0.0, -24.0), Vector3(48.0, 20.0, 48.0))
	add_child(motes)
	_sunlit.append(motes.material_override as ShaderMaterial)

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
	light.omni_attenuation = 0.65                                # carries to the walls and the roof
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
