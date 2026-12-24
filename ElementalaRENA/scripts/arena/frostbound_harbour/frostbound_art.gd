class_name FrostboundArt
extends Node3D
## The visible Frostbound Harbour: loads the art GLB (tools/blender/frostbound_harbour/art.py), gives every `Frost_*`
## material its shader, and runs the snow, spindrift, chimney smoke, lamps and the lighthouse beam. Collision comes
## from the greybox; only ART_DecoSolid* adds more. The GLB is imported without LODs: flat surfaces would lose their
## vertex paint. What the hazards will move are pieces of their own: `piece("ART_ThinIce_A_1")`, `piece("ART_Anchor_1")`,
## `piece("ART_Boom_1")` and `piece("ART_Beam")`.

const HAZARDS: String = "res://assets/environments/frostbound_harbour/frostbound_hazards.glb"
const SCENE: String = "res://assets/environments/frostbound_harbour/harbour_art.glb"
const TEXTURES: String = "res://assets/materials/textures/frostbound_harbour/frostbound_"
const NOISE: String = "res://assets/materials/textures/verdant_valley/verdant_noise.png"
const SHADERS: String = "res://shaders/frostbound/"
## Blue shadows under an amber sun.
const SHADE: Color = Color(0.62, 0.68, 0.86)
const LAMP_LIGHT: Color = Color(1.0, 0.66, 0.32)
const BEAM_TURN: float = 0.22
## Materials that know which way the wind blows, and those a whale's shadow crosses.
const WINDY: Array[String] = ["Frost_Floor", "Frost_Flag", "Frost_Halo", "Frost_Garland", "Frost_GarlandGlow"]
## Material -> shader and its settings. A texture is named by its file ("planks").
const LOOKS: Dictionary[String, Dictionary] = {
	"Frost_Floor": {"shader": "floor"},
	"Frost_ThinIce": {"shader": "thin_ice"},
	# Darker than snow even in full sun, so pale effects stand out; its shade is lifted to match.
	"Frost_Cliff": {"shader": "ice", "outline": true, "body_tint": Color(0.79, 0.83, 0.86), "pale_band": Color(0.63, 0.71, 0.77), "shade_tint": Color(0.75, 0.79, 0.94)},
	"Frost_Ridge": {"shader": "ice", "tile": 2.6, "top_height": 2.6, "band_scale": 5.0, "body_tint": Color(0.78, 0.84, 0.88), "pale_band": Color(0.66, 0.74, 0.80), "outline": true},
	"Frost_Shard": {"shader": "ice", "tile": 1.6, "top_height": 0.5, "band_scale": 9.0, "own_space": true, "body_tint": Color(0.72, 0.85, 0.92), "outline": true},
	"Frost_Ice": {"shader": "ice", "tile": 3.4, "top_height": 5.0, "body_tint": Color(0.59, 0.72, 0.79), "inner_light": 0.05, "outline": true},
	"Frost_Berg": {"shader": "ice", "tile": 30.0, "top_height": 40.0, "body_tint": Color(1.06, 1.08, 1.10)},
	"Frost_Snow": {"shader": "ice"},
	"Frost_Needle": {"shader": "prop", "surface": "snow", "tint": Color(0.30, 0.42, 0.47), "rime_amount": 0.0},
	"Frost_Planks": {"shader": "prop", "surface": "planks", "tint": Color(0.74, 0.80, 0.92), "outline": true},
	"Frost_Timber": {"shader": "prop", "surface": "timber", "tint": Color(0.74, 0.80, 0.92), "outline": true},
	"Frost_Rope": {"shader": "prop", "surface": "timber", "tint": Color(0.85, 1.0, 1.25)},
	"Frost_Stone": {"shader": "prop", "surface": "stone", "use_uv": false, "tile": 3.0, "rime_amount": 0.7, "outline": true},
	"Frost_Iron": {"shader": "prop", "surface": "iron", "use_uv": false, "tile": 1.6, "outline": true},
	"Frost_Cloth": {"shader": "prop", "surface": "snow", "tint": Color(0.74, 0.70, 0.67), "outline": true},
	"Frost_Glow": {"shader": "glow"},
	"Frost_Halo": {"shader": "halo"},
	"Frost_Flag": {"shader": "flag", "outline": false},
	"Frost_Garland": {"shader": "prop", "surface": "iron", "use_uv": false, "tile": 1.6, "rime_amount": 0.0, "swings": true},
	"Frost_GarlandGlow": {"shader": "glow", "swings": true},
	"Frost_Beam": {"shader": "beam"},
	"Frost_Sea": {"shader": "sea"},
	"Frost_Far": {"shader": "far"},
	"Frost_Water": {"shader": "water"},
	"Frost_Whale": {"shader": "whale", "outline": true},
	"Frost_Crown": {"shader": "crown"},
}
## The town's biggest windows and the captain's, as the floor mirrors them (w = strength).
const MIRRORED_WINDOWS: Array[Vector4] = [Vector4(-1.9, 7.8, -35.0, 1.3), Vector4(-15.0, 8.0, -35.0, 1.0), Vector4(5.0, 6.6, -35.0, 0.9)]
const NO_SHADOW: Array[String] = ["Frost_Floor", "Frost_ThinIce", "Frost_Glow", "Frost_GarlandGlow", "Frost_Halo", "Frost_Beam", "Frost_Sea", "Frost_Far", "Frost_Berg", "Frost_Water", "Frost_Crown"]
const NO_SHADOW_PIECES: Array[String] = ["ART_Land", "ART_DriftIce", "ART_CliffSnow_E", "ART_CliffSnow_W"]

var _materials: Dictionary[String, ShaderMaterial] = {}
var _pieces: Dictionary[String, MeshInstance3D] = {}
var _hazard_meshes: Dictionary[String, MeshInstance3D] = {}
var _lights: Array[OmniLight3D] = []
var _beam_on: Vector3 = Vector3.INF
var _searchlight: SpotLight3D
var _driven: GPUParticles3D

func _ready() -> void:
	var art := (load(SCENE) as PackedScene).instantiate() as Node3D
	art.name = "Art"
	add_child(art)
	for node in art.find_children("*", "MeshInstance3D", true, false):
		_dress(node as MeshInstance3D)
		_pieces[String(node.name)] = node
	for lamp in art.find_children("FX_Lamp_*", "Node3D", true, false):
		_light(lamp as Node3D)
	_mirror_lamps(art)
	_weather()
	_searchlight = SpotLight3D.new()
	_searchlight.light_color = LAMP_LIGHT
	_searchlight.light_energy = 0.0
	_searchlight.spot_range = 90.0
	_searchlight.spot_angle = 7.5
	_searchlight.spot_attenuation = 0.35
	add_child(_searchlight)
	_searchlight.global_position = piece("ART_Beam").global_position
	var models := (load(HAZARDS) as PackedScene).instantiate()
	for node in models.find_children("*", "MeshInstance3D", true, false):
		_hazard_meshes[String(node.name)] = node
		node.owner = null
		node.get_parent().remove_child(node)
	models.free()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:                          # the templates never enter the tree
		for mesh: MeshInstance3D in _hazard_meshes.values():
			mesh.free()

func _process(delta: float) -> void:
	var beam := piece("ART_Beam")
	if _beam_on == Vector3.INF:
		beam.basis = Basis(beam.basis.get_rotation_quaternion().slerp(_level(beam.basis.x), 1.0 - exp(-2.0 * delta)))
		beam.rotate_y(BEAM_TURN * delta)
	else:
		beam.basis = Basis(beam.basis.get_rotation_quaternion().slerp(_pointing(_beam_on - beam.global_position), 1.0 - exp(-3.2 * delta)))
	_searchlight.light_energy = move_toward(_searchlight.light_energy, 3.0 if _beam_on != Vector3.INF else 0.0, delta * 8.0)

## Swings the lighthouse beam onto a point and holds it there; INF lets it turn again.
func hold_beam(at: Vector3) -> void:
	_beam_on = at
	if at != Vector3.INF:
		_searchlight.look_at(at, Vector3.UP)

func _level(way: Vector3) -> Quaternion:
	return _pointing(Vector3(way.x, 0.0, way.z))

func _pointing(way: Vector3) -> Quaternion:
	var x := way.normalized()
	var z := x.cross(Vector3.UP).normalized()
	return Basis(x, z.cross(x), z).get_rotation_quaternion()

## A dressed copy of one of the moving pieces (tools/blender/frostbound_harbour/hazards.py), added under `parent`.
func hazard_piece(piece_name: String, parent: Node3D) -> MeshInstance3D:
	var made := _hazard_meshes[piece_name].duplicate() as MeshInstance3D
	parent.add_child(made)
	made.position = Vector3.ZERO
	_dress(made)
	return made

## The wind: 0 = a breeze, 1 = the squall at its height, blowing toward `way`.
func set_gale(strength: float, way: Vector3) -> void:
	for stem in WINDY:
		if _materials.has(stem):
			_materials[stem].set_shader_parameter("gale", strength)
			_materials[stem].set_shader_parameter("wind", Vector2(way.x, way.z))
	_driven.emitting = strength > 0.25
	var process := _driven.process_material as ParticleProcessMaterial
	process.direction = (way + Vector3.DOWN * 0.12).normalized()
	_driven.position = -way * 16.0 + Vector3.UP * 4.5

## The whale's shadow under the floor and the sheets: where its shoulders are, the way it swims, how dark.
func cast_whale(at: Vector3, way: Vector3, dark: float) -> void:
	var looks: Array[ShaderMaterial] = [_materials["Frost_Floor"]]
	for sheet_name: String in _pieces:
		if sheet_name.begins_with("ART_ThinIce_"):
			looks.append(_pieces[sheet_name].get_surface_override_material(0) as ShaderMaterial)
	for look in looks:
		look.set_shader_parameter("whale", Vector4(at.x, at.z, way.x, way.z))
		look.set_shader_parameter("whale_dark", dark)

## The floor mirrors the sky on the sun's side.
func set_sun(way: Vector3) -> void:
	_materials["Frost_Floor"].set_shader_parameter("sun_direction", way)

## Gives a mesh made outside the art GLB the harbour's materials.
func dress(instance: MeshInstance3D) -> void:
	_dress(instance)

## Lamps flicker in the squall and burn brighter as it gets dark.
func set_lamps(energy: float) -> void:
	for light in _lights:
		light.light_energy = energy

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
	if stem == "Frost_Floor":
		made.set_shader_parameter("floor_map", load(TEXTURES + "floor_map.png"))
	for setting: String in look:
		if setting == "surface":
			made.set_shader_parameter("surface_texture", load(TEXTURES + look[setting] + ".png"))
		elif setting not in ["shader", "outline"]:
			made.set_shader_parameter(setting, look[setting])
	made.set_shader_parameter("carried", carried)
	if look.get("outline", false):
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
	if not shadow or piece_name in NO_SHADOW_PIECES:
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
	light.light_energy = 2.2
	light.omni_range = 10.0
	light.omni_attenuation = 1.3
	light.position = lamp.position + Vector3(0.0, -0.1, -0.5 * signf(lamp.position.z))
	add_child(light)
	_lights.append(light)

## Tells the floor where the lamps are, so they stand mirrored in it. Lit windows count as lamps of their own.
func _mirror_lamps(art: Node3D) -> void:
	var lamps := PackedVector4Array()
	for lamp in art.find_children("FX_Lamp_*", "Node3D", true, false):
		var at := (lamp as Node3D).position
		lamps.append(Vector4(at.x, at.y, at.z, 0.8))
	for window: Vector4 in MIRRORED_WINDOWS:
		lamps.append(window)
	lamps.resize(mini(lamps.size(), 16))
	var floor_look := _materials["Frost_Floor"]
	floor_look.set_shader_parameter("lamp_count", lamps.size())
	floor_look.set_shader_parameter("lamps", lamps)

## Fine dim snow, streaks of spindrift low over the ice, smoke from two chimneys.
func _weather() -> void:
	var snow := VerdantArt.emitter(420, 10.0, Vector3(38.0, 7.0, 36.0), Vector3(0.7, -1.0, 0.3), Color(0.80, 0.84, 0.92, 0.65), 0.05)
	snow.position = Vector3(0.0, 8.0, 0.0)
	add_child(snow)
	_driven = VerdantArt.emitter(900, 2.4, Vector3(26.0, 5.0, 32.0), Vector3(17.0, -1.6, 0.0), Color(0.84, 0.88, 0.95, 0.75), 0.10)
	_driven.preprocess = 0.0
	(_driven.process_material as ParticleProcessMaterial).spread = 5.0
	(_driven.process_material as ParticleProcessMaterial).angle_max = 0.0
	(_driven.process_material as ParticleProcessMaterial).angular_velocity_max = 0.0
	# Streaks along the wind instead of dots.
	_driven.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	var streak := _driven.draw_pass_1.duplicate() as QuadMesh
	streak.size = Vector2(0.045, 1.5)
	streak.material = streak.material.duplicate()
	(streak.material as BaseMaterial3D).billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	(streak.material as BaseMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	_driven.draw_pass_1 = streak
	_driven.emitting = false
	add_child(_driven)
	var drift := VerdantArt.emitter(34, 5.0, Vector3(34.0, 0.05, 30.0), Vector3(2.4, 0.03, 0.8), Color(0.72, 0.78, 0.86, 0.10), 2.2)
	drift.position = Vector3(0.0, 0.25, 0.0)
	add_child(drift)
	for at: Vector3 in [Vector3(-26.4, 11.2, -37.9), Vector3(-8.0, 11.4, -37.9), Vector3(3.9, 11.7, -37.9)]:
		var smoke := VerdantArt.emitter(22, 6.0, Vector3(0.2, 0.1, 0.2), Vector3(0.55, 1.1, 0.1), Color(0.52, 0.53, 0.62, 0.16), 2.6)
		smoke.position = at
		add_child(smoke)
