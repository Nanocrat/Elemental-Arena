class_name DojoArt
extends VerdantArt
## The visible Grand Dojo: loads the art and garden GLBs (tools/blender/grand_dojo_v2/), gives every `Dojo_*`
## material the dojo's surface shader, plants the garden, and lights the hall: lamps, light shafts from the high
## windows, one reflection probe for the polished floor. Plants, rock and water reuse the Verdant Valley's.
## Object names carry the shadow rule: *_NoShadow casts none, *_Lid casts from both sides.

const DOJO_FOLDER: String = "res://assets/environments/grand_dojo_v2/"
const DOJO_TEXTURES: String = "res://assets/materials/textures/grand_dojo_v2/dojo_"
const SURFACE: Shader = preload("res://shaders/dojo/surface.gdshader")
const OUTLINE: Shader = preload("res://shaders/dojo/outline.gdshader")
## Surface shader settings that differ from its defaults, by material.
const LOOKS: Dictionary = {
	"Floor": {"polish": 1.0, "patches": 0.35}, "Emblem": {"polish": 1.0, "patches": 0.35}, "Deck": {"polish": 0.45},
	"Granite": {"tint": Vector3(0.84, 0.82, 0.80), "patches": 0.8}, "Tatami": {"patches": 0.4}, "Plaster": {"patches": 0.35}, "Lacquer": {"polish": 0.35}, "Moss": {"patches": 1.0, "tint": Vector3(0.86, 0.72, 0.58)},
	"Paper": {"glow": Color(1.0, 0.93, 0.78), "glow_energy": 0.55, "patches": 0.15},
	"Glow": {"glow": Color(1.0, 0.78, 0.46), "glow_energy": 1.25, "patches": 0.0},
}
## Flat ground and lit paper need no ink line.
const NO_OUTLINE: Array[String] = ["Paper", "Glow", "Gravel", "Floor", "Emblem", "Tatami", "Moss", "Paving"]
## Lamp light by marker name: energy, range.
const LAMPS: Dictionary = {"LIGHT_Lantern": Vector2(1.5, 13.0), "LIGHT_Aisle": Vector2(0.9, 8.0), "LIGHT_Porch": Vector2(0.9, 7.0),
	"LIGHT_Hall": Vector2(1.1, 10.0), "LIGHT_Candle": Vector2(0.8, 6.0)}

var _ink := ShaderMaterial.new()

func build_dojo(sun: DirectionalLight3D) -> void:
	_sun = sun
	_rng.seed = 41
	_ink.shader = OUTLINE
	_burn_map = ImageTexture.create_from_image(_burn_image)
	for file: String in ["dojo_art.glb", "dojo_garden.glb"]:
		var part := (load(DOJO_FOLDER + file) as PackedScene).instantiate() as Node3D
		part.name = "Art" if file == "dojo_art.glb" else "Garden"
		add_child(part)
		for node in part.find_children("*", "MeshInstance3D", true, false):
			var instance := node as MeshInstance3D
			if String(instance.name).begins_with("Maple"):       # a plant to scatter, not a placed piece
				_kit[String(instance.name)] = instance.mesh
				instance.queue_free()
			else:
				_dress_dojo(instance)
	var plants := (load(FOLDER + "verdant_plants.glb") as PackedScene).instantiate()
	for node in plants.find_children("*", "MeshInstance3D", true, false):
		_kit[String(node.name)] = (node as MeshInstance3D).mesh
	plants.free()
	_plant_garden()
	_build_lamps()
	_build_reflections()
	_build_air()

func _process(_delta: float) -> void:
	_follow_sun_and_fighters()

func _dress_dojo(instance: MeshInstance3D) -> void:
	for surface in range(instance.mesh.get_surface_count()):
		var material_name := instance.mesh.surface_get_material(surface).resource_name
		instance.set_surface_override_material(surface, _material(material_name, "carried" if material_name == "Verdant_Rock" else ""))
	var title := String(instance.name)
	if title.contains("_NoShadow") or title.contains("_Far_"):
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	elif title.contains("_Lid"):
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	if title.begins_with("ART_DecoSolid"):
		var body := StaticBody3D.new()
		body.name = "DecoCollision"
		var shape := CollisionShape3D.new()
		shape.shape = instance.mesh.create_trimesh_shape()
		body.add_child(shape)
		instance.add_child(body)

func _material(material_name: String, variant: String = "") -> Material:
	var key := material_name + variant
	if _materials.has(key):
		return _materials[key]
	var stem := material_name.trim_prefix("Dojo_")
	var made: ShaderMaterial
	if material_name == "Dojo_Maple" or variant == "gold":
		made = _shader_material("leaves", {"leaf_texture": "leaves"}, {"back_light": 0.5, "low_tint": Vector3(1.05, 0.72, 0.42), "top_tint": Vector3(1.6, 1.02, 0.5)})
		if material_name == "Dojo_Maple":
			made.set_shader_parameter("leaf_texture", load(DOJO_TEXTURES + "maple.png"))
			made.set_shader_parameter("low_tint", Vector3(0.62, 0.52, 0.62))
			made.set_shader_parameter("top_tint", Vector3(1.08, 1.0, 0.9))
	elif material_name == "Dojo_MapleCore":
		made = ToonStyle.world(false, false, 0.2)
		made.set_shader_parameter("albedo", Color(0.42, 0.10, 0.07))
	elif not material_name.begins_with("Dojo_"):
		made = super._material(material_name, variant) as ShaderMaterial
		if material_name == "Verdant_Far":
			made.set_shader_parameter("near_colour", Color(0.44, 0.45, 0.42))
			made.set_shader_parameter("far_colour", Color(0.55, 0.60, 0.76))
			made.set_shader_parameter("haze", Color(1.0, 0.89, 0.75))
			made.set_shader_parameter("sun_direction", _sun.global_basis.z)
	else:
		made = ShaderMaterial.new()
		made.shader = SURFACE
		made.set_shader_parameter("valley_noise", _texture("noise"))
		made.set_shader_parameter("cloud_strength", 0.35)
		made.set_shader_parameter("shade_tint", Color(0.46, 0.46, 0.58))
		made.set_shader_parameter("albedo_texture", _texture("meadow") if stem == "Moss" else load(DOJO_TEXTURES + stem.to_snake_case() + ".png"))
		var look: Dictionary = LOOKS.get(stem, {})
		for parameter: String in look:
			made.set_shader_parameter(parameter, look[parameter])
		if stem not in NO_OUTLINE:
			made.next_pass = _ink
	_materials[key] = made
	return made

## Plants at the garden's PUT_<Plant>_<n> empties; the wild trees around the walls vary in kind and colour.
func _plant_garden() -> void:
	for node in find_children("PUT_*", "Node3D", true, false):
		var spot := node as Node3D
		var at := spot.global_position
		var size := spot.global_basis.get_scale().x
		var turn := spot.global_rotation.y
		match String(spot.name).get_slice("_", 1):
			"Maple":
				for part: String in ["Maple_Wood", "Maple_Leaves", "Maple_Leaves_Core"]:
					_put(part, at, size, "", turn)
			"Tree":
				var tall := _rng.randf() < 0.55
				var variant := "gold" if _rng.randf() < 0.3 else "tall" if tall else ""
				for part: String in ["_Wood", "_Leaves", "_Leaves_Core"]:
					_put(("TreeTall" if tall else "TreeRound") + part, at, size, variant if part == "_Leaves" else "", turn)
			"Bush":
				_put("Bush_Leaves", at, size)
			var kind:
				_put(kind, at, size, "tall" if kind == "Reeds" else "", turn)
	_flush()
	for node in get_children():                                  # the forest outside the walls needs no cast shadows
		var patch := node as MultiMeshInstance3D
		if patch != null and (absf(patch.position.x) > 34.0 or patch.position.z < 30.0 or patch.position.z > 70.0):
			patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _build_lamps() -> void:
	for node in find_children("LIGHT_*", "Node3D", true, false):
		var look: Vector2 = LAMPS[String(node.name).rsplit("_", true, String(node.name).count("_") - 1)[0]]
		var lamp := OmniLight3D.new()
		lamp.name = "Lamp_" + String(node.name).trim_prefix("LIGHT_")
		lamp.light_color = Color(1.0, 0.72, 0.42)
		lamp.light_energy = look.x
		lamp.omni_range = look.y
		add_child(lamp)
		lamp.global_position = (node as Node3D).global_position

## Polished floors mirror their room, not the sky; the same probes give each room its own warm ambient light.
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
		probe.ambient_color = Color(1.0, 0.94, 0.88)
		probe.ambient_color_energy = 0.72
		probe.max_distance = 90.0
		add_child(probe)

## Shafts of sun from the east windows, dust drifting in them, and red leaves on the wind outside.
func _build_air() -> void:
	var way := _sun.global_basis.z
	var card := QuadMesh.new()
	card.center_offset = Vector3(0.0, 0.5, 0.0)
	var feet: Array[Vector3] = []
	for z: float in [-18.0, -12.0, -6.0, 0.0, 6.0, 12.0, 18.0]:
		for x: float in [-1.7, 0.0, 1.7]:
			var window := Vector3(20.8, 12.4, z + x)
			feet.append(window - way * (window.y / way.y))
	var shafts := _cards(card, feet.size(), _material("Verdant_Shaft"))
	shafts.name = "SunShafts"
	for i in range(feet.size()):
		shafts.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, feet[i]))
		shafts.multimesh.set_instance_custom_data(i, Color(1.7, 12.6 / way.y, _rng.randf(), 0.2))
	var dust := emitter(140, 14.0, Vector3(18.0, 5.0, 18.0), Vector3(-0.12, 0.06, 0.05), Color(1.0, 0.9, 0.7, 0.5), 0.035)
	dust.position = Vector3(4.0, 5.5, -2.0)
	add_child(dust)
	var leaves := emitter(70, 9.0, Vector3(28.0, 2.5, 17.0), Vector3(0.7, -0.75, 0.35), Color(0.85, 0.30, 0.14, 1.0), 0.13)
	leaves.position = Vector3(0.0, 4.0, 50.0)
	add_child(leaves)
