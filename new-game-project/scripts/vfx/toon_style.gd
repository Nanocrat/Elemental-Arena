class_name ToonStyle
extends RefCounted
## Converts a model's materials to the game's cel-shaded look (shaders/toon.gdshader),
## optionally with an ink outline pass. Converted materials are cached per source material,
## so every instance of a model shares them.

const TOON_SHADER: Shader = preload("res://shaders/toon.gdshader")
const OUTLINE_SHADER: Shader = preload("res://shaders/toon_outline.gdshader")
const INK: Color = Color(0.07, 0.06, 0.1, 1.0)

static var _cache: Dictionary = {}
static var _outlines: Dictionary = {}

## Every MeshInstance3D under `root` gets toon materials; outline_width 0 = no outline.
## rim = false for world geometry: on big flat surfaces seen at a grazing angle the rim
## light covers everything and washes them white.
static func apply(root: Node, outline_width: float = 0.0028, outline_color: Color = INK, rim: bool = true) -> void:
	if root == null:
		return
	var meshes: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		meshes.append(root)
	for node in meshes:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for surface in range(mesh_instance.mesh.get_surface_count()):
			var source := mesh_instance.get_active_material(surface)
			var toon := to_toon(source, outline_width, outline_color, rim)
			if toon != null:
				mesh_instance.set_surface_override_material(surface, toon)

## A toon version of a StandardMaterial3D (colour, texture, vertex colours, emission kept).
static func to_toon(source: Material, outline_width: float = 0.0, outline_color: Color = INK, rim: bool = true) -> Material:
	var standard := source as BaseMaterial3D
	if standard == null:
		return null
	# Glowing bits (gems, effects) stay unshaded/emissive as they are.
	if standard.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED or standard.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return null
	# Small facial features (eyes, brows, mouth) would turn into ink blobs with an outline.
	if standard.resource_name.begins_with("face"):
		outline_width = 0.0
	var key := "%d:%.4f:%s" % [standard.get_instance_id(), outline_width, rim]
	if _cache.has(key):
		return _cache[key]
	var toon := ShaderMaterial.new()
	# Single-sided cloth (capes, flaps, sash tails) must render from both sides.
	toon.shader = _shader(standard.cull_mode == BaseMaterial3D.CULL_DISABLED)
	toon.set_shader_parameter("albedo", standard.albedo_color)
	if standard.albedo_texture != null:
		toon.set_shader_parameter("albedo_texture", standard.albedo_texture)
		toon.set_shader_parameter("use_texture", true)
		if standard.uv1_triplanar:
			toon.set_shader_parameter("use_triplanar", true)
			toon.set_shader_parameter("triplanar_scale", standard.uv1_scale)
	toon.set_shader_parameter("use_vertex_color", standard.vertex_color_use_as_albedo)
	toon.set_shader_parameter("vertex_color_is_srgb", standard.vertex_color_is_srgb)
	if standard.emission_enabled:
		toon.set_shader_parameter("emission_color", standard.emission)
		toon.set_shader_parameter("emission_energy", standard.emission_energy_multiplier)
	# Shiny materials (metal trims) get a stronger glint; matte ones barely any.
	toon.set_shader_parameter("spec_amount", lerpf(0.15, 0.9, standard.metallic) * (1.0 - standard.roughness * 0.5))
	if not rim:
		toon.set_shader_parameter("rim_amount", 0.0)
		toon.set_shader_parameter("spec_amount", 0.0)
	if outline_width > 0.0:
		toon.next_pass = outline(outline_width, outline_color)
	_cache[key] = toon
	return toon

static var _double_sided: Shader

## A toon material for world geometry (terrain, mountains, bark) built from parameters.
static func world(use_vertex_color: bool, vertex_srgb: bool = false, softness: float = 0.08, texture: Texture2D = null,
		double_sided: bool = false, tint: Color = Color(0.5, 0.52, 0.66)) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = _shader(double_sided)
	material.set_shader_parameter("use_vertex_color", use_vertex_color)
	material.set_shader_parameter("vertex_color_is_srgb", vertex_srgb)
	material.set_shader_parameter("shade_softness", softness)
	material.set_shader_parameter("shade_tint", tint)
	material.set_shader_parameter("rim_amount", 0.0)
	material.set_shader_parameter("spec_amount", 0.0)
	material.set_shader_parameter("mid_strength", 0.06)
	if texture != null:
		material.set_shader_parameter("albedo_texture", texture)
		material.set_shader_parameter("use_texture", true)
	return material

static func _shader(double_sided: bool) -> Shader:
	if not double_sided:
		return TOON_SHADER
	if _double_sided == null:
		_double_sided = Shader.new()
		_double_sided.code = TOON_SHADER.code.replace("cull_back", "cull_disabled")
	return _double_sided

static func outline(width: float, color: Color = INK) -> ShaderMaterial:
	var key := "%.4f:%s" % [width, color.to_html()]
	if _outlines.has(key):
		return _outlines[key]
	var material := ShaderMaterial.new()
	material.shader = OUTLINE_SHADER
	material.set_shader_parameter("width", width)
	material.set_shader_parameter("outline_color", color)
	_outlines[key] = material
	return material
