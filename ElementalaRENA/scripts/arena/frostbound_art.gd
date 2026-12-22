class_name FrostboundArt
extends Node3D
## The visible Frostbound Harbour: loads the art GLB (tools/blender/frostbound_harbour/art.py), gives every `Frost_*`
## material its shader, and runs the snow, spindrift, chimney smoke, lamps and the lighthouse beam. Collision comes
## from the greybox; only ART_DecoSolid* adds more. The GLB is imported without LODs: flat surfaces would lose their
## vertex paint. What the hazards will move are pieces of their own: `piece("ART_ThinIce_A_1")`, `piece("ART_Anchor_1")`,
## `piece("ART_Boom_1")` and `piece("ART_Beam")`.

const SCENE: String = "res://assets/environments/frostbound_harbour/harbour_art.glb"
const TEXTURES: String = "res://assets/materials/textures/frostbound_harbour/frostbound_"
const NOISE: String = "res://assets/materials/textures/verdant_valley/verdant_noise.png"
const SHADERS: String = "res://shaders/frostbound/"
## Blue shadows under an amber sun.
const SHADE: Color = Color(0.62, 0.68, 0.86)
const LAMP_LIGHT: Color = Color(1.0, 0.66, 0.32)
const BEAM_TURN: float = 0.22
## Material -> shader and its settings. A texture is named by its file ("planks").
const LOOKS: Dictionary[String, Dictionary] = {
	"Frost_Floor": {"shader": "floor"},
	"Frost_ThinIce": {"shader": "thin_ice"},
	"Frost_Cliff": {"shader": "ice", "outline": true},
	"Frost_Ice": {"shader": "ice", "tile": 2.6, "top_height": 5.0, "body_tint": Color(0.90, 0.97, 1.0), "inner_light": 0.05, "outline": true},
	"Frost_Berg": {"shader": "ice", "tile": 26.0, "top_height": 40.0, "body_tint": Color(1.06, 1.08, 1.10)},
	"Frost_Snow": {"shader": "ice"},
	"Frost_Planks": {"shader": "prop", "surface": "planks", "tint": Color(0.74, 0.80, 0.92), "outline": true},
	"Frost_Timber": {"shader": "prop", "surface": "timber", "tint": Color(0.74, 0.80, 0.92), "outline": true},
	"Frost_Rope": {"shader": "prop", "surface": "timber", "tint": Color(0.85, 1.0, 1.25)},
	"Frost_Stone": {"shader": "prop", "surface": "stone", "use_uv": false, "tile": 3.0, "rime_amount": 0.7, "outline": true},
	"Frost_Iron": {"shader": "prop", "surface": "iron", "use_uv": false, "tile": 1.6, "outline": true},
	"Frost_Cloth": {"shader": "prop", "surface": "snow", "tint": Color(0.80, 0.76, 0.72), "outline": true},
	"Frost_Glow": {"shader": "glow"},
	"Frost_Beam": {"shader": "beam"},
	"Frost_Sea": {"shader": "sea"},
	"Frost_Far": {"shader": "far"},
}
const NO_SHADOW: Array[String] = ["Frost_Floor", "Frost_ThinIce", "Frost_Glow", "Frost_Beam", "Frost_Sea", "Frost_Far", "Frost_Berg"]

var _materials: Dictionary[String, ShaderMaterial] = {}
var _pieces: Dictionary[String, MeshInstance3D] = {}

func _ready() -> void:
	var art := (load(SCENE) as PackedScene).instantiate() as Node3D
	art.name = "Art"
	add_child(art)
	for node in art.find_children("*", "MeshInstance3D", true, false):
		_dress(node as MeshInstance3D)
		_pieces[String(node.name)] = node
	for lamp in art.find_children("FX_Lamp_*", "Node3D", true, false):
		_light(lamp as Node3D)
	_weather()

func _process(delta: float) -> void:
	piece("ART_Beam").rotate_y(BEAM_TURN * delta)

## A mesh of the art GLB by its Blender name, null if missing.
func piece(piece_name: String) -> MeshInstance3D:
	return _pieces.get(piece_name) as MeshInstance3D

func _material(stem: String, carried: bool) -> ShaderMaterial:
	var key := stem + ("|carried" if carried else "")
	if _materials.has(key):
		return _materials[key]
	var look: Dictionary = LOOKS.get(stem, {})
	if look.is_empty():
		push_warning("No harbour look for %s" % stem)
		look = LOOKS["Frost_Stone"]
	var made := ShaderMaterial.new()
	made.shader = load(SHADERS + look["shader"] + ".gdshader") as Shader
	made.set_shader_parameter("valley_noise", load(NOISE))
	made.set_shader_parameter("shade_tint", SHADE)
	made.set_shader_parameter("cloud_strength", 0.35)
	for texture: String in ["ice", "deep", "snow", "cliff"]:
		made.set_shader_parameter(texture + "_texture", load(TEXTURES + texture + ".png"))
	for setting: String in look:
		if setting == "surface":
			made.set_shader_parameter("surface_texture", load(TEXTURES + look[setting] + ".png"))
		elif setting not in ["shader", "outline"]:
			made.set_shader_parameter(setting, look[setting])
	made.set_shader_parameter("carried", carried)
	if look.has("outline"):
		made.next_pass = ToonStyle.outline(0.0016)
	_materials[key] = made
	return made

func _dress(instance: MeshInstance3D) -> void:
	var piece_name := String(instance.name)
	var carried := piece_name.begins_with("ART_Anchor_") or piece_name.begins_with("ART_Boom_")
	var shadow := false
	for surface in instance.mesh.get_surface_count():
		var stem := instance.mesh.surface_get_material(surface).resource_name
		instance.set_surface_override_material(surface, _material(stem, carried))
		shadow = shadow or stem not in NO_SHADOW
	if not shadow:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if piece_name == "ART_Beam":
		instance.extra_cull_margin = 8.0
	if piece_name.begins_with("ART_DecoSolid"):
		var body := StaticBody3D.new()
		body.name = "DecoCollision"
		var shape := CollisionShape3D.new()
		shape.shape = instance.mesh.create_trimesh_shape()
		body.add_child(shape)
		instance.add_child(body)

func _light(lamp: Node3D) -> void:
	var light := OmniLight3D.new()
	light.light_color = LAMP_LIGHT
	light.light_energy = 1.3
	light.omni_range = 8.5
	light.omni_attenuation = 1.3
	light.position = lamp.position + Vector3(0.0, -0.1, -0.5 * signf(lamp.position.z))
	add_child(light)

## Fine dim snow, streaks of spindrift low over the ice, smoke from two chimneys.
func _weather() -> void:
	var snow := VerdantArt.emitter(420, 10.0, Vector3(38.0, 7.0, 36.0), Vector3(0.7, -1.0, 0.3), Color(0.80, 0.84, 0.92, 0.65), 0.05)
	snow.position = Vector3(0.0, 8.0, 0.0)
	add_child(snow)
	var drift := VerdantArt.emitter(34, 5.0, Vector3(34.0, 0.05, 30.0), Vector3(2.4, 0.03, 0.8), Color(0.72, 0.78, 0.86, 0.10), 2.2)
	drift.position = Vector3(0.0, 0.25, 0.0)
	add_child(drift)
	for at: Vector3 in [Vector3(-26.4, 11.2, -37.9), Vector3(-8.0, 11.4, -37.9), Vector3(3.9, 11.7, -37.9)]:
		var smoke := VerdantArt.emitter(22, 6.0, Vector3(0.2, 0.1, 0.2), Vector3(0.55, 1.1, 0.1), Color(0.52, 0.53, 0.62, 0.16), 2.6)
		smoke.position = at
		add_child(smoke)
