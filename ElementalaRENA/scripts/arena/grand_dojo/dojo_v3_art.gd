class_name DojoV3Art
extends DojoArt
## The visible Grand Dojo v3: v2's building with painted kamiza screens, worn polished floors, a sun that crosses
## them, a deeper garden and misty mountains (tools/blender/grand_dojo_v3/). Object names carry the same rules as
## in DojoArt; meshes with a second UV set swing from their hooks. `DojoV3Life` adds the animals, wind and sound.

const V3_FOLDER: String = "res://assets/environments/grand_dojo_v3/dojo_v3_"
const V3_TEXTURES: String = "res://assets/materials/textures/grand_dojo_v3/dojo_"
const V3_SHADERS: String = "res://shaders/dojo/dojo_v3_"
const V3_SURFACE: Shader = preload("res://shaders/dojo/dojo_v3_surface.gdshader")
const V3_OUTLINE: Shader = preload("res://shaders/dojo/dojo_v3_outline.gdshader")
## Surface shader settings that differ from its defaults, by material.
const V3_LOOKS: Dictionary = {
	"Floor": {"polish": 1.0, "patches": 0.42}, "Emblem": {"polish": 1.0, "patches": 0.42}, "Deck": {"polish": 0.55, "patches": 0.4},
	"Granite": {"tint": Vector3(0.98, 0.95, 0.90), "patches": 0.7, "weather": 0.85}, "Statue": {"patches": 0.6, "tint": Vector3(1.0, 0.97, 0.92)},
	"Stone": {"patches": 0.6, "weather": 0.55}, "Paving": {"patches": 0.65, "tint": Vector3(0.90, 0.88, 0.86)},
	"Gravel": {"tint": Vector3(0.78, 0.77, 0.77), "patches": 0.45}, "Tatami": {"patches": 0.45}, "Plaster": {"patches": 0.4}, "Lacquer": {"polish": 0.5},
	"Bronze": {"polish": 0.6}, "Gilt": {"polish": 0.8}, "Iron": {"polish": 0.5}, "Moss2": {"patches": 0.9}, "Roof": {"settle": 1.0, "patches": 0.6},
	"MuralWest": {"patches": 0.1}, "MuralEast": {"patches": 0.1},
	"Paper": {"glow": Color(1.0, 0.91, 0.74), "glow_energy": 0.62, "patches": 0.15},
	"Glow": {"glow": Color(1.0, 0.74, 0.40), "glow_energy": 1.7, "patches": 0.0, "lamp": 1.0},
}
## Painted textures whose file isn't simply the material's name.
const FILES: Dictionary = {"Moss2": "moss2", "Culm": "bamboo"}
## Flat ground, paint and lit paper need no ink line.
const V3_NO_OUTLINE: Array[String] = ["Paper", "Glow", "Gravel", "Floor", "Emblem", "Tatami", "Moss2", "Paving", "MuralWest", "MuralEast", "InkReeds", "InkBamboo", "Lily", "Leaf"]
## Lamp light by marker name: energy, range.
const V3_LAMPS: Dictionary = {"LIGHT_Lantern": Vector2(2.6, 15.0), "LIGHT_Aisle": Vector2(1.7, 9.0), "LIGHT_Porch": Vector2(1.2, 7.0),
	"LIGHT_Hall": Vector2(1.7, 11.0), "LIGHT_Candle": Vector2(0.5, 5.0), "LIGHT_Kamiza": Vector2(2.1, 13.0)}
## High windows by wall: where the shafts of sun begin (x, z in metres; height), and how strong they are.
const WINDOW_HEIGHT: float = 13.3
const SHAFT_STRENGTH: float = 0.20
## Layer of whatever reads the screen or its depth. Room probes skip it: they have neither, and one invalid pixel in a
## probe spreads through all its blur levels and turns every polished surface black.
const SCREEN_READERS: int = 1 << 10

var _hanging_ink := ShaderMaterial.new()
var _beams: ShaderMaterial

func build_dojo(sun: DirectionalLight3D) -> void:
	_sun = sun
	_rng.seed = 41
	_hanging_ink.shader = V3_OUTLINE
	_hanging_ink.set_shader_parameter("valley_noise", _texture("noise"))
	_burn_map = ImageTexture.create_from_image(_burn_image)
	for part_name: String in ["hall", "court", "props", "garden"]:
		var part := (load(V3_FOLDER + part_name + ".glb") as PackedScene).instantiate() as Node3D
		part.name = part_name.capitalize()
		add_child(part)
		for node in part.find_children("*", "MeshInstance3D", true, false):
			var instance := node as MeshInstance3D
			var title := String(instance.name)
			if part_name == "garden" and not title.begins_with("ART_") or title.begins_with("LIFE_"):
				_kit[title] = instance.mesh                          # a plant or animal to scatter, not a placed piece
				instance.queue_free()
			else:
				_dress_dojo(instance)
				_pieces[title] = instance
	var plants := (load(FOLDER + "verdant_plants.glb") as PackedScene).instantiate()
	for node in plants.find_children("*", "MeshInstance3D", true, false):
		_kit[String(node.name)] = (node as MeshInstance3D).mesh
	plants.free()
	_plant_garden()
	_build_lamps()
	_build_reflections()
	_build_air()

## An empty exported with the art, e.g. "FX_Incense"; INF if missing.
func spot(marker_name: String) -> Vector3:
	var node := find_child(marker_name, true, false) as Node3D
	return node.global_position if node != null else Vector3.INF

func _follow_sun_and_fighters() -> void:
	super()
	if _sun != null and _beams != null:
		_beams.set_shader_parameter("sun_way", _sun.global_basis.z)
		_beams.set_shader_parameter("sun_colour", _sun.light_color)
		shared_material("Dojo_Range").set_shader_parameter("sun_direction", _sun.global_basis.z)

func _v3_shader(shader: String, values: Dictionary = {}) -> ShaderMaterial:
	var made := ShaderMaterial.new()
	made.shader = load(V3_SHADERS + shader + ".gdshader") as Shader
	made.set_shader_parameter("valley_noise", _texture("noise"))
	for parameter: String in values:
		made.set_shader_parameter(parameter, values[parameter])
	return made

func _painted(stem: String) -> Texture2D:
	var file: String = FILES.get(stem, stem.to_snake_case()) + ".png"
	return load((V3_TEXTURES if ResourceLoader.exists(V3_TEXTURES + file) else DOJO_TEXTURES) + file) as Texture2D

func _material(material_name: String, variant: String = "") -> Material:
	var key := material_name + variant
	if _materials.has(key):
		return _materials[key]
	var made: ShaderMaterial
	if not material_name.begins_with("Dojo_") or material_name == "Dojo_Maple" or material_name == "Dojo_MapleCore" or variant == "gold":
		made = super(material_name, variant) as ShaderMaterial
		if material_name.begins_with("Verdant") and made.get_shader_parameter("top_tint") != null:      # deeper greens than the valley's
			made.set_shader_parameter("top_tint", (made.get_shader_parameter("top_tint") as Vector3) * (Vector3(0.80, 0.70, 0.62) if variant == "gold" else Vector3(0.46, 0.58, 0.50)))
			made.set_shader_parameter("low_tint", (made.get_shader_parameter("low_tint") as Vector3) * Vector3(0.62, 0.76, 0.78))
		return made
	var stem := material_name.trim_prefix("Dojo_")
	match stem:
		"Woods":
			made = _v3_shader("woods", {"rock_texture": _texture("rock"), "moss_texture": _painted("Moss2"), "forest_texture": _painted("Forest"), "cloud_strength": 0.6})
		"Range":
			made = _v3_shader("range")
		"Mist":
			made = _v3_shader("mist")
		"PondWater":
			made = _v3_shader("pond")
		"BambooLeaves":
			made = _shader_material("leaves", {}, {"leaf_texture": _painted("BambooLeaf"), "back_light": 0.6, "sway": 0.30,
				"low_tint": Vector3(0.34, 0.46, 0.44), "top_tint": Vector3(0.80, 0.86, 0.52)})
		"PineLeaves":
			made = _shader_material("leaves", {}, {"leaf_texture": _painted("PineLeaf"), "back_light": 0.25, "sway": 0.05,
				"low_tint": Vector3(0.46, 0.58, 0.60), "top_tint": Vector3(0.98, 0.98, 0.74)})
		"PineCore":
			made = ToonStyle.world(false, false, 0.2)
			made.set_shader_parameter("albedo", Color(0.13, 0.20, 0.11))
		_:
			made = ShaderMaterial.new()
			made.shader = V3_SURFACE
			made.set_shader_parameter("valley_noise", _texture("noise"))
			made.set_shader_parameter("albedo_texture", _painted(stem))
			var look: Dictionary = V3_LOOKS.get(stem, {})
			for parameter: String in look:
				made.set_shader_parameter(parameter, look[parameter])
			if stem.begins_with("Banner"):
				made.set_shader_parameter("flutter", 0.055)
			if stem not in V3_NO_OUTLINE and not stem.begins_with("Banner"):
				made.next_pass = _hanging_ink if stem != "Roof" else _v3_shader("outline", {"reach": 34.0})
	_materials[key] = made
	return made

func _dress_dojo(instance: MeshInstance3D) -> void:
	super(instance)
	if String(instance.name).begins_with("ART_Water"):
		instance.layers = SCREEN_READERS
	if String(instance.name).begins_with("ART_Far_Mist"):
		instance.sorting_offset = -200.0

## v2's planting plus bamboo and trained pines; woods and far plants cast no shadows.
func _plant_garden() -> void:
	for node in find_children("PUT_*", "Node3D", true, false):
		var spot_node := node as Node3D
		var kind := String(spot_node.name).get_slice("_", 1)
		if kind in ["Bamboo", "Pine"]:
			var parts: Array[String] = ["_Wood", "_Leaves"]
			if kind == "Pine":
				parts.append("_Leaves_Core")
			for part in parts:
				_put(kind + part, spot_node.global_position, spot_node.global_basis.get_scale().x, "", spot_node.global_rotation.y)
			spot_node.name = "DONE_" + String(spot_node.name)        # DojoArt plants the rest
	super()

func _build_lamps() -> void:
	for node in find_children("LIGHT_*", "Node3D", true, false):
		var title := String(node.name)
		var look: Vector2 = V3_LAMPS["_".join(title.split("_").slice(0, 2))]
		var lamp := OmniLight3D.new()
		lamp.name = "Lamp_" + title.trim_prefix("LIGHT_")
		lamp.light_color = Color(1.0, 0.70, 0.38) if not title.contains("Kamiza") else Color(1.0, 0.84, 0.60)
		lamp.light_energy = look.x
		lamp.omni_range = look.y
		add_child(lamp)
		lamp.global_position = (node as Node3D).global_position

## Polished floors mirror their room, not the sky; the same probes give each room its own ambient light: cooler and
## lower than v2's, so the pools of sun and the lamps do the lighting.
func _build_reflections() -> void:
	for room: AABB in [AABB(Vector3(-31.0, -0.9, -31.0), Vector3(62.0, 29.0, 62.0)), AABB(Vector3(31.0, -0.5, -20.5), Vector3(11.0, 8.0, 41.0)),
			AABB(Vector3(-42.0, -0.5, -20.5), Vector3(11.0, 8.0, 41.0))]:
		var probe := ReflectionProbe.new()
		probe.size = room.size
		probe.position = room.get_center()
		probe.origin_offset = Vector3(0.0, 3.6 - room.get_center().y, 0.0)
		probe.box_projection = true
		probe.interior = true
		probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
		probe.ambient_color = Color(0.93, 0.90, 0.95)
		probe.ambient_color_energy = 0.58
		probe.max_distance = 90.0
		probe.cull_mask &= ~SCREEN_READERS
		add_child(probe)

## Shafts of sun that follow the sun from the high east and south windows, with dust drifting in them.
func _build_air() -> void:
	var card := QuadMesh.new()
	card.center_offset = Vector3(0.0, 0.5, 0.0)
	var windows: Array[Vector3] = []
	for along: float in [-18.0, -12.0, -6.0, 0.0, 6.0, 12.0, 18.0]:
		for pane: float in [-1.7, 0.0, 1.7]:
			windows.append(Vector3(20.6, WINDOW_HEIGHT, along + pane))
	for along: float in [-20.0, -12.5, -5.0, 2.5, 10.0, 17.0]:       # the lantern in the roof
		windows.append(Vector3(5.0, 24.3, along))
	_beams = _v3_shader("beam")
	var shafts := _cards(card, windows.size(), _beams)
	shafts.name = "SunShafts"
	shafts.layers = SCREEN_READERS
	for i in range(windows.size()):
		var roof := i >= 21
		shafts.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, windows[i]))
		shafts.multimesh.set_instance_custom_data(i, Color(5.0 if roof else 1.8, 2.0, _rng.randf(), SHAFT_STRENGTH * (0.55 if roof else 1.0)))
	var dust := emitter(170, 14.0, Vector3(18.0, 5.0, 18.0), Vector3(-0.12, 0.06, 0.05), Color(1.0, 0.9, 0.7, 0.55), 0.032)
	dust.position = Vector3(4.0, 5.5, -2.0)
	add_child(dust)
	_leaves_on_the_wind(90, Vector3(0.0, 5.0, 50.0), Vector3(28.0, 3.0, 17.0), Vector3(0.8, -0.85, 0.35), 9.0)
	_leaves_on_the_wind(9, Vector3(0.0, 4.0, 28.5), Vector3(4.5, 1.0, 2.5), Vector3(0.15, -0.36, -0.75), 11.0)       # a few come in by the great door
	_leaves_on_the_wind(26, Vector3(0.0, 4.0, 90.0), Vector3(22.0, 5.0, 10.0), Vector3(1.1, -0.5, 0.5), 9.0)

func _leaves_on_the_wind(amount: int, at: Vector3, extents: Vector3, velocity: Vector3, lifetime: float) -> void:
	var cloud := emitter(amount, lifetime, extents, velocity, Color.WHITE, 0.2)
	cloud.name = "Leaves"
	cloud.draw_pass_1 = _kit["LIFE_Leaf"] as Mesh
	cloud.material_override = _v3_shader("leaf", {"leaf_texture": _painted("Leaf")})
	cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cloud.position = at
	add_child(cloud)
