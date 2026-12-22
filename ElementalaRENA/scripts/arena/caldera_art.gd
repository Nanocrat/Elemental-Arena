class_name CalderaArt
extends Node3D
## The visible Cinder Caldera: loads the art GLB (tools/blender/cinder_caldera/art.py), gives every `Caldera_*`
## material its shader, and runs the ash, embers, vent steam and lava light. Collision comes from the greybox;
## only ART_DecoSolid* adds more. The GLB is imported without LODs: flat surfaces would lose their vertex paint. `eruption` (0-1) drives every shader at once.

const SCENE: String = "res://assets/environments/cinder_caldera/caldera_art.glb"
const HAZARDS: String = "res://assets/environments/cinder_caldera/caldera_hazards.glb"
const TEXTURES: String = "res://assets/materials/textures/cinder_caldera/caldera_"
const NOISE: String = "res://assets/materials/textures/verdant_valley/verdant_noise.png"
const SHADERS: String = "res://shaders/caldera/"
## Violet shadows under a warm sky.
const SHADE: Color = Color(0.66, 0.62, 0.82)
const LAVA_LIGHT: Color = Color(1.0, 0.36, 0.12)
const LAVA_ENERGY: float = 1.1
const PLUME_SIZE: Vector2 = Vector2(80.0, 95.0)

var _materials: Dictionary = {}
var _pieces: Dictionary = {}
var _lights: Array[OmniLight3D] = []
var _risen: Array[MeshInstance3D] = []
var _fountain: GPUParticles3D

func build(channels: Array[LavaChannel], vents: Array[Vector3]) -> void:
	var art := (load(SCENE) as PackedScene).instantiate() as Node3D
	art.name = "Art"
	add_child(art)
	for node in art.find_children("*", "MeshInstance3D", true, false):
		_dress(node as MeshInstance3D)
		_pieces[String(node.name)] = node
	for channel in channels:
		_light_channel(channel)
	for vent in vents:
		_steam(vent)
	for side: String in ["W", "E"]:
		var sheet := hazard_piece("HZ_LavaRisen_" + side)
		sheet.name = "LavaRisen" + side
		add_child(sheet)
		_risen.append(sheet)
	set_risen_lava(0.0, 0.0, 0.0, 0.0)
	_plume(art.find_child("FX_SpireMouth") as Node3D)
	_drift()

## A mesh of the art GLB by its Blender name (e.g. "ART_Column_01"), null if missing.
func piece(piece_name: String) -> MeshInstance3D:
	return _pieces.get(piece_name) as MeshInstance3D

static func hazard_mesh(piece_name: String) -> Mesh:
	var scene := (load(HAZARDS) as PackedScene).instantiate()
	var found := (scene.find_child(piece_name) as MeshInstance3D).mesh
	scene.free()
	return found

## A new copy of a hazard model, dressed. The caller adds it to the tree.
func hazard_piece(piece_name: String) -> MeshInstance3D:
	var made := MeshInstance3D.new()
	made.mesh = hazard_mesh(piece_name)
	made.set_surface_override_material(0, _material(made.mesh.surface_get_material(0).resource_name, not piece_name.begins_with("HZ_Lava")))
	return made

## The lava over its banks: `rise` 0-1 up from the channel, `cooled` 0-1 into crust, `melt` 0-1 cracks glowing
## again, `flow` its own clock (it stands still while it is crust).
func set_risen_lava(rise: float, cooled: float, melt: float, flow: float) -> void:
	for sheet in _risen:
		sheet.visible = rise > 0.0
		var lava := sheet.get_surface_override_material(0) as ShaderMaterial
		lava.set_shader_parameter("rise", rise)
		lava.set_shader_parameter("cooled", cooled)
		lava.set_shader_parameter("melt", melt)
		lava.set_shader_parameter("clock", flow)

## The Ember Spire throws fire: the first sign of an eruption.
func erupt() -> void:
	_fountain.restart()
	_fountain.emitting = true

func set_eruption(value: float) -> void:
	for material: Material in _materials.values():
		if material is ShaderMaterial:
			(material as ShaderMaterial).set_shader_parameter("eruption", value)
	for light in _lights:
		light.light_energy = LAVA_ENERGY + 1.6 * value

func _material(stem: String, carried: bool = false) -> Material:
	var key := stem + ("|carried" if carried else "")
	if _materials.has(key):
		return _materials[key]
	var made := ShaderMaterial.new()
	var shader: String = {"Caldera_Ground": "ground", "Caldera_Rock": "rock", "Caldera_Lava": "lava", "Caldera_LavaRisen": "lava", "Caldera_Fall": "lavafall",
			"Caldera_SpireFire": "lavafall", "Caldera_Mineral": "mineral", "Caldera_Far": "far"}.get(stem, "")
	if stem == "Caldera_Obsidian":
		made = ToonStyle.world(false, false, 0.05, null, false, Color(0.40, 0.34, 0.62))
		made.set_shader_parameter("albedo", Color(0.13, 0.11, 0.19))
		made.set_shader_parameter("rim_amount", 0.5)
		made.set_shader_parameter("spec_amount", 0.5)
	elif shader.is_empty():
		push_warning("No caldera material for %s" % stem)
	else:
		made.shader = load(SHADERS + shader + ".gdshader") as Shader
		made.set_shader_parameter("valley_noise", load(NOISE))
		made.set_shader_parameter("shade_tint", SHADE)
		made.set_shader_parameter("cloud_strength", 0.45)
		for texture: String in ["paving", "ash", "rock"]:
			made.set_shader_parameter(texture + "_texture", load(TEXTURES + texture + ".png"))
		made.set_shader_parameter("carried", carried)
	if stem in ["Caldera_Rock", "Caldera_Obsidian"]:
		made.next_pass = ToonStyle.outline(0.0016)
	if stem == "Caldera_SpireFire":
		made.set_shader_parameter("torn_sides", false)
		made.set_shader_parameter("drop", 26.0)
	_materials[key] = made
	return made

func _dress(instance: MeshInstance3D) -> void:
	var stem := instance.mesh.surface_get_material(0).resource_name
	instance.set_surface_override_material(0, _material(stem, String(instance.name).begins_with("ART_Column_")))
	if stem in ["Caldera_Far", "Caldera_Lava", "Caldera_Fall", "Caldera_SpireFire", "Caldera_Ground", "Caldera_Mineral"]:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if String(instance.name).begins_with("ART_DecoSolid"):
		var body := StaticBody3D.new()
		body.name = "DecoCollision"
		var shape := CollisionShape3D.new()
		shape.shape = instance.mesh.create_trimesh_shape()
		body.add_child(shape)
		instance.add_child(body)

## Warm light from below, so fighters near the lava are lit by it too.
func _light_channel(channel: LavaChannel) -> void:
	for part: float in [0.22, 0.5, 0.76, 1.0]:
		var at := channel.course[int(part * (channel.course.size() - 1))]
		var light := OmniLight3D.new()
		light.light_color = LAVA_LIGHT
		light.light_energy = LAVA_ENERGY
		light.omni_range = 9.5
		light.omni_attenuation = 1.4
		light.position = Vector3(at.x, channel.surface_y + 1.1, at.y)
		add_child(light)
		_lights.append(light)

func _plume(mouth: Node3D) -> void:
	var card := QuadMesh.new()
	card.size = PLUME_SIZE
	card.center_offset = Vector3(0.08 * PLUME_SIZE.x, PLUME_SIZE.y * 0.5, 0.0)
	var smoke := ShaderMaterial.new()
	smoke.shader = load(SHADERS + "plume.gdshader") as Shader
	smoke.set_shader_parameter("valley_noise", load(NOISE))
	_materials["plume"] = smoke
	var plume := MeshInstance3D.new()
	plume.name = "Plume"
	plume.mesh = card
	plume.material_override = smoke
	plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plume.extra_cull_margin = PLUME_SIZE.x
	plume.position = mouth.position - Vector3.UP * 3.0
	add_child(plume)
	_fountain = VerdantArt.emitter(150, 3.2, Vector3(1.6, 0.4, 1.6), Vector3(0.0, 24.0, 2.0), Color(1.0, 0.45, 0.12, 1.0), 0.9)
	(_fountain.process_material as ParticleProcessMaterial).gravity = Vector3(0.0, -14.0, 0.0)
	_fountain.preprocess = 0.0
	_fountain.one_shot = true
	_fountain.explosiveness = 0.35
	_fountain.emitting = false
	_fountain.position = mouth.position
	add_child(_fountain)

func _steam(at: Vector3) -> void:
	var wisps := VerdantArt.emitter(9, 2.6, Vector3(0.35, 0.05, 0.35), Vector3(0.15, 1.3, 0.0), Color(0.88, 0.86, 0.92, 0.22), 1.1)
	wisps.position = at + Vector3.UP * 0.1
	add_child(wisps)

## Ash falling everywhere, embers rising off the lava.
func _drift() -> void:
	var ash := VerdantArt.emitter(260, 12.0, Vector3(36.0, 6.0, 36.0), Vector3(0.7, -0.55, 0.4), Color(0.62, 0.59, 0.64, 0.7), 0.055)
	ash.position = Vector3(0.0, 7.0, 0.0)
	add_child(ash)
	for side: float in [-1.0, 1.0]:
		var embers := VerdantArt.emitter(70, 4.5, Vector3(3.0, 0.2, 21.0), Vector3(0.3, 1.3, 0.2), Color(1.0, 0.42, 0.12, 0.95), 0.06)
		embers.position = Vector3(16.5 * side, -0.4, 6.0 * side)
		embers.rotation.y = -0.05
		add_child(embers)
