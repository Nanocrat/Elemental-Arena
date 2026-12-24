extends RefCounted
## Helpers for authoring VfxRecipes in code (tools/vfx/recipes_*.gd). The recipes are saved as
## .tres under resources/vfx/ by tools/vfx/build_recipes.tscn, so they're data the game loads and
## can be tweaked in the editor, and they rebuild identically from these scripts.

const MAT: String = "res://resources/vfx/materials/%s.tres"
const RAMP: String = "res://assets/vfx/shared/ramps/%s.tres"
const MESH := VfxLayer.Kind.MESH
const BODY := VfxLayer.Role.BODY

## A baked curve through `points` ([[x, y], ...], x in 0..1).
static func curve(points: Array) -> Curve:
	var c := Curve.new()
	c.min_value = 0.0
	c.max_value = 10.0
	for point: Array in points:
		c.add_point(Vector2(point[0], point[1]))
	c.bake()
	return c

static func mat(material_name: String) -> Material:
	return load(MAT % material_name)

## A copy of material `template` with the element ramp `ramp_name` (and optional parameter
## overrides), saved as resources/vfx/materials/<save_as>.tres.
static func variant(template: String, save_as: String, ramp_name: String, overrides: Dictionary = {}) -> Material:
	var copy := (load(MAT % template) as ShaderMaterial).duplicate() as ShaderMaterial
	if ramp_name != "":
		copy.set_shader_parameter(&"ramp", load(RAMP % ramp_name))
	for key: String in overrides:
		var value: Variant = overrides[key]
		copy.set_shader_parameter(StringName(key), load(value) if value is String and (value as String).begins_with("res://") else value)
	copy.resource_path = ""
	ResourceSaver.save(copy, MAT % save_as)
	return load(MAT % save_as)

## A new material with `shader_path` and `params` (texture paths are loaded), saved as
## resources/vfx/materials/<save_as>.tres.
static func fresh(shader_path: String, save_as: String, params: Dictionary) -> Material:
	var material := ShaderMaterial.new()
	material.shader = load(shader_path)
	for key: String in params:
		var value: Variant = params[key]
		material.set_shader_parameter(StringName(key), load(value) if value is String and (value as String).begins_with("res://") else value)
	ResourceSaver.save(material, MAT % save_as)
	return load(MAT % save_as)

## A library-mesh layer.
static func mesh(mesh_name: StringName, material: Material, role: VfxLayer.Role, start: float, life: float,
		scale_points: Array = [], erosion_points: Array = [], offset: Transform3D = Transform3D.IDENTITY,
		spin: Vector3 = Vector3.ZERO, loop: bool = false) -> VfxLayer:
	var layer := VfxLayer.new()
	layer.kind = VfxLayer.Kind.MESH
	layer.mesh_name = mesh_name
	layer.material = material
	layer.role = role
	layer.start = start
	layer.life = life
	layer.scale_curve = curve(scale_points) if not scale_points.is_empty() else null
	layer.erosion_curve = curve(erosion_points) if not erosion_points.is_empty() else null
	layer.offset = offset
	layer.spin_degrees_per_second = spin
	layer.loop = loop
	return layer

## A GPU particle layer drawn with `draw_mesh` (a library mesh) and `material`.
static func particles(draw_mesh: StringName, material: Material, amount: int, lifetime: float, start: float,
		process: ParticleProcessMaterial, explosiveness: float = 1.0, loop: bool = false,
		offset: Transform3D = Transform3D.IDENTITY) -> VfxLayer:
	var layer := VfxLayer.new()
	layer.kind = VfxLayer.Kind.PARTICLES
	layer.role = VfxLayer.Role.PARTICLES
	layer.particle_draw_mesh = draw_mesh
	layer.mesh_name = draw_mesh
	layer.material = material
	layer.particle_amount = amount
	layer.particle_lifetime = lifetime
	layer.life = lifetime
	layer.start = start
	layer.particle_process = process
	layer.explosiveness = explosiveness
	layer.loop = loop
	layer.offset = offset
	return layer

## A particle process: emission along `direction` within `spread` degrees.
## opts: radius (sphere emission), damping, align (velocity-aligned Y), spin (deg/s random),
## erode_from (0..1 of life when particles start dissolving, via COLOR.a), grow ([[x, y], ...]
## scale over life), ring (emission ring radius, flat), tint (Color).
static func process(direction: Vector3, spread: float, velocity: Vector2, gravity: Vector3, size: Vector2,
		opts: Dictionary = {}) -> ParticleProcessMaterial:
	var p := ParticleProcessMaterial.new()
	p.direction = direction
	p.spread = spread
	p.initial_velocity_min = velocity.x
	p.initial_velocity_max = velocity.y
	p.gravity = gravity
	p.scale_min = size.x
	p.scale_max = size.y
	p.damping_min = float(opts.get("damping", 0.0))
	p.damping_max = float(opts.get("damping", 0.0)) * 1.3
	if opts.has("radius"):
		p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = float(opts["radius"])
	if opts.has("ring"):
		p.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		p.emission_ring_axis = Vector3.UP
		p.emission_ring_radius = float(opts["ring"])
		p.emission_ring_inner_radius = float(opts["ring"]) * 0.8
		p.emission_ring_height = 0.05
	if bool(opts.get("align", false)):
		p.particle_flag_align_y = true
	if opts.has("spin"):
		p.angular_velocity_min = -float(opts["spin"])
		p.angular_velocity_max = float(opts["spin"])
		p.angle_min = -180.0
		p.angle_max = 180.0
		p.particle_flag_rotate_y = true
	var ramp := Gradient.new()
	var erode_from := float(opts.get("erode_from", 0.5))
	ramp.offsets = PackedFloat32Array([0.0, erode_from, 1.0])
	var tint: Color = opts.get("tint", Color.WHITE)
	ramp.colors = PackedColorArray([tint, tint, Color(tint.r, tint.g, tint.b, 0.0)])
	var ramp_texture := GradientTexture1D.new()
	ramp_texture.gradient = ramp
	p.color_ramp = ramp_texture
	if opts.has("grow"):
		var grow_texture := CurveTexture.new()
		grow_texture.curve = curve(opts["grow"])
		p.scale_curve = grow_texture
	return p

static func light(color: Color, energy: float, light_range: float, start: float, life: float, energy_points: Array = []) -> VfxLayer:
	var layer := VfxLayer.new()
	layer.kind = VfxLayer.Kind.LIGHT
	layer.role = VfxLayer.Role.LIGHT
	layer.light_color = color
	layer.light_energy = energy
	layer.light_range = light_range
	layer.start = start
	layer.life = life
	layer.scale_curve = curve(energy_points if not energy_points.is_empty() else [[0.0, 1.0], [1.0, 0.0]])
	return layer

static func decal(texture: Texture2D, radius: float, color: Color, start: float, life: float, erosion_points: Array = []) -> VfxLayer:
	var layer := VfxLayer.new()
	layer.kind = VfxLayer.Kind.DECAL
	layer.role = VfxLayer.Role.GROUND
	layer.decal_texture = texture
	layer.decal_radius = radius
	layer.decal_color = color
	layer.start = start
	layer.life = life
	layer.erosion_curve = curve(erosion_points) if not erosion_points.is_empty() else null
	return layer

static func save(id: String, layers: Array[VfxLayer], life: float = 0.0, loop: bool = false) -> VfxRecipe:
	var recipe := VfxRecipe.new()
	recipe.id = StringName(id)
	recipe.layers = layers
	recipe.life = life
	recipe.loop = loop
	var path := "res://resources/vfx/%s.tres" % id
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var error := ResourceSaver.save(recipe, path)
	if error != OK:
		push_error("could not save %s (%d)" % [path, error])
	return recipe

## A transform rotated by `degrees` (XYZ euler) and moved to `origin`.
static func at(origin: Vector3, degrees: Vector3 = Vector3.ZERO) -> Transform3D:
	return Transform3D(Basis.from_euler(degrees * (PI / 180.0)), origin)

# ---------------------------------------------------------------- painted effects (2D rework)

const SHEETS: String = "res://assets/vfx/paint/%s.png"
const PAINT: String = "res://shaders/vfx/vfx_paint.gdshader"
const ARC: String = "res://shaders/vfx/vfx_arc.gdshader"

## Colour stories: ramp stops from the thinnest edge to the hottest heart, the dark backing that
## keeps shapes readable on bright arenas, and the glow around them.
const PALETTES: Dictionary = {
	"soot_ground": {"stops": [[0.0, Color(0.05, 0.035, 0.025)], [1.0, Color(0.13, 0.09, 0.07)]],
		"backing": Color(0.05, 0.03, 0.02, 0.5), "halo": Color(0, 0, 0), "halo_strength": 0.0, "hot_boost": 1.0},
	"fire": {"stops": [[0.0, Color(0.30, 0.03, 0.02)], [0.22, Color(0.72, 0.09, 0.02)], [0.45, Color(1.0, 0.33, 0.03)], [0.68, Color(1.0, 0.68, 0.14)], [0.86, Color(1.0, 0.93, 0.55)], [1.0, Color(1.0, 1.0, 0.92)]],
		"backing": Color(0.10, 0.02, 0.02, 0.7), "halo": Color(1.0, 0.32, 0.05), "halo_strength": 0.55, "hot_boost": 1.7},
	"charged": {"stops": [[0.0, Color(0.05, 0.06, 0.34)], [0.22, Color(0.08, 0.22, 0.80)], [0.45, Color(0.16, 0.55, 1.0)], [0.68, Color(0.50, 0.85, 1.0)], [0.86, Color(0.86, 0.97, 1.0)], [1.0, Color(1.0, 1.0, 1.0)]],
		"backing": Color(0.02, 0.03, 0.14, 0.7), "halo": Color(0.2, 0.5, 1.0), "halo_strength": 0.6, "hot_boost": 1.7},
	"smoke": {"stops": [[0.0, Color(0.07, 0.055, 0.06)], [0.4, Color(0.19, 0.16, 0.16)], [0.7, Color(0.34, 0.29, 0.28)], [1.0, Color(0.55, 0.48, 0.44)]],
		"backing": Color(0.06, 0.05, 0.06, 0.3), "halo": Color(0, 0, 0), "halo_strength": 0.0, "hot_boost": 1.0},
	"ink": {"stops": [[0.0, Color(0.012, 0.006, 0.03)], [0.3, Color(0.05, 0.02, 0.10)], [0.5, Color(0.30, 0.09, 0.62)], [0.72, Color(0.60, 0.30, 1.0)], [1.0, Color(0.96, 0.90, 1.0)]],
		"backing": Color(0.08, 0.02, 0.17, 0.85), "halo": Color(0.30, 0.06, 0.62), "halo_strength": 0.3, "hot_boost": 1.4},
	"water": {"stops": [[0.0, Color(0.02, 0.10, 0.36)], [0.28, Color(0.04, 0.30, 0.72)], [0.5, Color(0.12, 0.56, 0.92)], [0.72, Color(0.52, 0.86, 1.0)], [1.0, Color(1.0, 1.0, 1.0)]],
		"backing": Color(0.01, 0.05, 0.20, 0.7), "halo": Color(0.15, 0.55, 1.0), "halo_strength": 0.3, "hot_boost": 1.25},
	"ice": {"stops": [[0.0, Color(0.10, 0.26, 0.56)], [0.3, Color(0.30, 0.60, 0.88)], [0.6, Color(0.66, 0.90, 1.0)], [1.0, Color(1.0, 1.0, 1.0)]],
		"backing": Color(0.04, 0.12, 0.32, 0.7), "halo": Color(0.5, 0.8, 1.0), "halo_strength": 0.35, "hot_boost": 1.25},
	"earth": {"stops": [[0.0, Color(0.10, 0.06, 0.04)], [0.3, Color(0.27, 0.17, 0.10)], [0.6, Color(0.52, 0.36, 0.22)], [1.0, Color(0.86, 0.72, 0.50)]],
		"backing": Color(0.06, 0.03, 0.02, 0.8), "halo": Color(0, 0, 0), "halo_strength": 0.0, "hot_boost": 1.0},
	"dust": {"stops": [[0.0, Color(0.30, 0.22, 0.15)], [0.4, Color(0.50, 0.40, 0.29)], [0.7, Color(0.68, 0.57, 0.43)], [1.0, Color(0.87, 0.79, 0.64)]],
		"backing": Color(0.20, 0.14, 0.09, 0.35), "halo": Color(0, 0, 0), "halo_strength": 0.0, "hot_boost": 1.0},
	"air": {"stops": [[0.0, Color(0.20, 0.42, 0.44)], [0.35, Color(0.50, 0.76, 0.73)], [0.65, Color(0.80, 0.94, 0.89)], [1.0, Color(1.0, 1.0, 1.0)]],
		"backing": Color(0.07, 0.20, 0.22, 0.6), "halo": Color(0.6, 0.95, 0.85), "halo_strength": 0.3, "hot_boost": 1.0},
	"bolt": {"stops": [[0.0, Color(0.12, 0.06, 0.50)], [0.35, Color(0.36, 0.30, 1.0)], [0.65, Color(0.70, 0.78, 1.0)], [1.0, Color(1.0, 1.0, 1.0)]],
		"backing": Color(0.05, 0.02, 0.20, 0.6), "halo": Color(0.40, 0.32, 1.0), "halo_strength": 0.4, "hot_boost": 1.9},
	"steel": {"stops": [[0.0, Color(0.08, 0.12, 0.22)], [0.3, Color(0.28, 0.42, 0.64)], [0.6, Color(0.66, 0.82, 0.98)], [1.0, Color(1.0, 1.0, 1.0)]],
		"backing": Color(0.03, 0.05, 0.11, 0.65), "halo": Color(0.45, 0.65, 1.0), "halo_strength": 0.3, "hot_boost": 1.4},
	"sparks": {"stops": [[0.0, Color(0.75, 0.22, 0.03)], [0.4, Color(1.0, 0.56, 0.12)], [0.75, Color(1.0, 0.90, 0.60)], [1.0, Color(1.0, 1.0, 0.95)]],
		"backing": Color(0.10, 0.03, 0.02, 0.5), "halo": Color(1.0, 0.5, 0.1), "halo_strength": 0.4, "hot_boost": 1.7},
	"violet": {"stops": [[0.0, Color(0.06, 0.01, 0.14)], [0.3, Color(0.24, 0.05, 0.52)], [0.55, Color(0.52, 0.20, 0.95)], [0.8, Color(0.82, 0.58, 1.0)], [1.0, Color(1.0, 0.95, 1.0)]],
		"backing": Color(0.02, 0.0, 0.05, 0.85), "halo": Color(0.45, 0.12, 0.95), "halo_strength": 0.5, "hot_boost": 1.7},
}

static var _sheet_info: Dictionary = {}

## Facts about a painted sheet (tools/vfx/bake_sheets.py): cols, rows, loop, aspect and how much
## of a cell the drawing fills (w, h).
static func sheet(sheet_name: String) -> Dictionary:
	if _sheet_info.is_empty():
		_sheet_info = JSON.parse_string(FileAccess.get_file_as_string("res://assets/vfx/paint/sheets.json"))
	return _sheet_info[sheet_name]

static func palette_ramp(palette: String) -> Texture2D:
	var path := "res://resources/vfx/ramps/%s.tres" % palette
	var gradient := Gradient.new()
	var offsets := PackedFloat32Array()
	var colors := PackedColorArray()
	for stop: Array in PALETTES[palette]["stops"]:
		offsets.append(stop[0])
		colors.append(stop[1])
	gradient.offsets = offsets
	gradient.colors = colors
	var texture := GradientTexture1D.new()
	texture.gradient = gradient
	texture.width = 128
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	ResourceSaver.save(texture, path)
	return load(path)

## Fire is thick enough to hide a fighter, so it opens round them (vfx_clear_view.gdshaderinc).
const CLEARS_VIEW: Array[String] = ["fire", "charged", "smoke"]

## How loud effects are, all elements together (the calm pass): the glow round shapes, how far their
## hottest colour burns past white, and the share of loose sparks, drops and embers kept.
const GLOW: float = 0.5
const HEAT: float = 0.45
const SPECKS: float = 0.5
## Big bursts thin out this near the camera (metres), so one going off on the player isn't a wall.
const BURST_LENS: float = 6.0

## `amount` sparks, toned down.
static func specks(amount: int) -> int:
	return maxi(roundi(amount * SPECKS), 2)

static func _palette_params(palette: String, overrides: Dictionary) -> Dictionary:
	var story: Dictionary = PALETTES[palette]
	var params := {"ramp": palette_ramp(palette), "backing": story["backing"], "halo": story["halo"],
		"halo_strength": story["halo_strength"], "hot_boost": story["hot_boost"]}
	if palette in CLEARS_VIEW:
		params["clear_view"] = 1.0
	params.merge(overrides, true)
	params["halo_strength"] = float(params["halo_strength"]) * GLOW
	params["hot_boost"] = 1.0 + (float(params["hot_boost"]) - 1.0) * HEAT
	return params

## A material that paints `sheet_name` in `palette`. billboard_mode: 1 faces the camera, 2 stands
## upright and turns, 0 lies as placed.
static func paint(save_as: String, sheet_name: String, palette: String, overrides: Dictionary = {}) -> Material:
	var info := sheet(sheet_name)
	var params := {"sheet": SHEETS % sheet_name, "grid": Vector2(info["cols"], info["rows"]), "looping": info["loop"], "billboard_mode": 1}
	params.merge(_palette_params(palette, overrides), true)
	return fresh(PAINT, save_as, params)

## The brush a limb, blade or path paints with (vfx_brush.gdshader). A limb's strokes open in front of fighters.
static func brush(save_as: String, palette: String, overrides: Dictionary = {}) -> Material:
	var params := {"tiles": SHEETS % "tiles"}
	params.merge(_palette_params(palette, {"clear_view": 1.0, "clear_margin": 0.4, "clear_self_margin": 0.2}.merged(overrides, true)))
	return fresh("res://shaders/vfx/vfx_brush.gdshader", save_as, params)

## The toon ice of standing crystals (a lit solid, not a painted card).
static func toon_ice() -> Material:
	var path := "res://resources/vfx/materials/el_toon_ice.tres"
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/toon.gdshader")
	material.set_shader_parameter("albedo", Color(0.66, 0.88, 1.0))
	material.set_shader_parameter("emission_color", Color(0.35, 0.65, 1.0))
	material.set_shader_parameter("emission_energy", 0.35)
	material.set_shader_parameter("spec_amount", 0.8)
	ResourceSaver.save(material, path)
	return load(path)

## The same ice where it stands in front of fighters: it opens round them.
static func toon_ice_clear() -> Material:
	return fresh("res://shaders/vfx/toon_ice.gdshader", "el_toon_ice_clear", {"albedo": Color(0.66, 0.88, 1.0),
		"emission_color": Color(0.35, 0.65, 1.0), "emission_energy": 0.35, "spec_amount": 0.8, "clear_view": 1.0})

## Thin leaf-shaped embers and glints (velocity-aligned particles; no sheet).
static func sliver(save_as: String, palette: String, overrides: Dictionary = {}) -> Material:
	var params := {"mapping": 2, "is_particle": true, "billboard_mode": 2, "soft_distance": 0.0, "backing_width": 0.12}
	params.merge(_palette_params(palette, overrides), true)
	return fresh(PAINT, save_as, params)

## A drawn ring or crescent (see vfx_arc.gdshader).
static func arc(save_as: String, palette: String, overrides: Dictionary = {}) -> Material:
	var params := {"tiles": SHEETS % "tiles"}
	params.merge(_palette_params(palette, overrides), true)
	return fresh(ARC, save_as, params)

## A card whose drawing (not the card) is `width` metres wide.
static func card(sheet_name: String, material: Material, role: VfxLayer.Role, start: float, life: float, width: float,
		scale_points: Array = [], erosion_points: Array = [], origin: Vector3 = Vector3.ZERO, loop: bool = false, roll: bool = false) -> VfxLayer:
	var info := sheet(sheet_name)
	var side := width / float(info["w"])
	var layer := mesh(&"Quad_Card", material, role, start, life, scale_points, erosion_points,
		Transform3D(Basis.from_scale(Vector3(side, side / float(info["aspect"]), side)), origin), Vector3.ZERO, loop)
	layer.drawn_fill = Vector2(info["w"], info["h"])
	layer.faces_camera = int((material as ShaderMaterial).get_shader_parameter(&"billboard_mode")) == 1
	layer.random_roll = roll
	return layer

## A flat ring or crescent card on the ground: its outer edge is exactly `radius` metres.
static func ground_arc(material: Material, role: VfxLayer.Role, start: float, life: float, radius: float,
		erosion_points: Array = [], height: float = 0.05, loop: bool = false, tilt: Vector3 = Vector3.ZERO) -> VfxLayer:
	# The card's up edge (UV -Y) points along -Z, the effect's forward.
	var basis := Basis.from_euler(tilt * (PI / 180.0)) * Basis(Vector3.RIGHT, -PI * 0.5) * Basis.from_scale(Vector3(radius * 2.0, radius * 2.0, 1.0))
	return mesh(&"Quad_Card", material, role, start, life, [], erosion_points, Transform3D(basis, Vector3(0.0, height, 0.0)), Vector3.ZERO, loop)

## Particles that play painted sheets: random frame and turn for each.
static func flecks(material: Material, amount: int, lifetime: float, start: float, process_material: ParticleProcessMaterial,
		explosiveness: float = 1.0, loop: bool = false, offset: Transform3D = Transform3D.IDENTITY) -> VfxLayer:
	process_material.anim_offset_max = 1.0
	return particles(&"Quad_Card", material, amount, lifetime, start, process_material, explosiveness, loop, offset)
