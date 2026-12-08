class_name ValleyBuilder
extends Node3D
## Builds an enclosed valley at runtime from a seed: heightmap terrain ringed by cliffs, rocky hills,
## a shallow lake (Water benders can stand on it), trees, boulders, wind-blown grass, element shrines,
## and a navigation mesh for the AI. Everything collidable lives on layer 1 except the lake surface (layer 2).

signal navigation_ready

const WATER_SURFACE_LAYER: int = 2
## Terrain height of the shelf the castle stands on.
const CASTLE_GROUND: float = 0.2

@export var world_seed: int = 7
## Half-size of the generated square (metres). The playable bowl is smaller; cliffs fill the rest.
@export var half_size: int = 75
@export var bowl_radius: float = 54.0
@export var cliff_height: float = 16.0
@export var water_level: float = -0.4
@export var lake_center: Vector2 = Vector2(-30.0, 2.0)
@export var lake_radii: Vector2 = Vector2(13.0, 17.0)
@export var lake_depth: float = 1.3
@export var tree_count: int = 70
@export var boulder_count: int = 28
@export var mountains_enabled: bool = true
## Grass blades are off for now; flip this to bring them back.
@export var grass_enabled: bool = false
@export var grass_count: int = 40000
@export var bake_navigation: bool = true

## (x, z, radius, height) rocky hills inside the bowl.
var hills: Array[Vector4] = [
	Vector4(30.0, 4.0, 11.0, 6.5),
	Vector4(24.0, -14.0, 6.0, 3.0),
	Vector4(-12.0, 34.0, 7.0, 3.5),
	Vector4(36.0, -26.0, 7.0, 5.0),
	Vector4(-36.0, -30.0, 8.0, 4.5),
]

var _noise := FastNoiseLite.new()
var _detail := FastNoiseLite.new()
var _rim_noise := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()
var _heights := PackedFloat32Array()
var _size: int = 0
var _nav_region: NavigationRegion3D
var _static_root: Node3D
## Broadleaf crown positions: the falling-leaf particles start here.
var _leaf_spots := PackedVector3Array()

func _ready() -> void:
	add_to_group(&"flammable_terrain")
	_rng.seed = world_seed
	_noise.seed = world_seed
	_noise.frequency = 0.018
	_noise.fractal_octaves = 3
	_detail.seed = world_seed + 11
	_detail.frequency = 0.09
	_rim_noise.seed = world_seed + 23
	_rim_noise.frequency = 0.05
	_size = half_size * 2 + 1
	_compute_heights()
	_nav_region = NavigationRegion3D.new()
	_nav_region.name = "Navigation"
	add_child(_nav_region)
	_static_root = _nav_region
	_build_terrain()
	_build_lake()
	_build_rocks()
	_build_trees()
	if mountains_enabled:
		_build_mountains()
	_build_clouds()
	if grass_enabled:
		_build_grass()
	_build_shrines()
	CastleBuilder.new().build(_static_root, CASTLE_GROUND, _detail_texture())
	var dressing := ValleyDressing.new()
	add_child(dressing)
	dressing.build(self, _static_root, _detail_texture(), _leaf_spots)
	_build_boundary()
	if bake_navigation:
		_bake_navigation.call_deferred()

# --- Height field -----------------------------------------------------------------------

## World-space terrain height (before mesh sampling) for any x/z.
func height_at(x: float, z: float) -> float:
	var h := _noise.get_noise_2d(x, z) * 0.9 + _detail.get_noise_2d(x, z) * 0.12
	var radius := Vector2(x, z).length()
	var angle := atan2(z, x)
	var rim := bowl_radius + _rim_noise.get_noise_2d(cos(angle) * 30.0, sin(angle) * 30.0) * 6.0
	var cliff := smoothstep(rim - 5.0, rim + 9.0, radius)
	h += cliff * (cliff_height + _rim_noise.get_noise_2d(x * 1.7, z * 1.7) * 6.0)
	for hill in hills:
		var d := Vector2(x - hill.x, z - hill.y).length() / hill.z
		if d < 1.6:
			var bump := exp(-d * d * 1.6) * hill.w
			bump *= 1.0 + _detail.get_noise_2d(x * 2.0, z * 2.0) * 0.25
			h += bump
	# Keep the central fighting meadow gentle.
	var center_flatten := 1.0 - smoothstep(10.0, 22.0, radius)
	h = lerpf(h, h * 0.25, center_flatten)
	# Lake bowl.
	var lake := Vector2((x - lake_center.x) / lake_radii.x, (z - lake_center.y) / lake_radii.y).length()
	if lake < 1.35:
		var bed := water_level - lake_depth * (1.0 - clampf(lake, 0.0, 1.0) ** 2) - 0.15
		var shore := smoothstep(1.0, 1.35, lake)
		h = lerpf(minf(h, bed), h, shore)
	# The castle sits on a level shelf cut into the north cliff.
	var outside := Vector2(maxf(absf(x) - CastleBuilder.FOOTPRINT.end.x, 0.0),
		maxf(z - CastleBuilder.FOOTPRINT.end.y, 0.0) + maxf(CastleBuilder.FOOTPRINT.position.y - z, 0.0)).length()
	h = lerpf(h, CASTLE_GROUND, 1.0 - smoothstep(0.0, 5.0, outside))
	return h

## Grass that can catch fire: inside the bowl, away from the lake shore, not rock or steep slopes.
func is_flammable(position: Vector3) -> bool:
	if _heights.is_empty():
		return false
	var x := position.x
	var z := position.z
	if Vector2(x, z).length() > bowl_radius - 4.0 or is_in_lake(x, z, 3.5) or CastleBuilder.covers(x, z, 1.0) or ValleyDressing.covers(x, z):
		return false
	return slope_at(x, z) < 0.38 and ground_height(x, z) < 4.5

func is_in_lake(x: float, z: float, margin: float = 0.0) -> bool:
	return Vector2((x - lake_center.x) / (lake_radii.x + margin), (z - lake_center.y) / (lake_radii.y + margin)).length() < 1.0

## Sampled height (matches collision) at a world position.
func ground_height(x: float, z: float) -> float:
	var fx := clampf(x + half_size, 0.0, _size - 1.001)
	var fz := clampf(z + half_size, 0.0, _size - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var h00 := _heights[iz * _size + ix]
	var h10 := _heights[iz * _size + ix + 1]
	var h01 := _heights[(iz + 1) * _size + ix]
	var h11 := _heights[(iz + 1) * _size + ix + 1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)

func slope_at(x: float, z: float) -> float:
	var dx := ground_height(x + 1.0, z) - ground_height(x - 1.0, z)
	var dz := ground_height(x, z + 1.0) - ground_height(x, z - 1.0)
	return Vector2(dx, dz).length() * 0.5

func _compute_heights() -> void:
	_heights.resize(_size * _size)
	for iz in range(_size):
		for ix in range(_size):
			_heights[iz * _size + ix] = height_at(ix - half_size, iz - half_size)

# --- Terrain ----------------------------------------------------------------------------

func _build_terrain() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz in range(_size):
		for ix in range(_size):
			var x := float(ix - half_size)
			var z := float(iz - half_size)
			var h := _heights[iz * _size + ix]
			var slope := slope_at(x, z)
			var variation := _detail.get_noise_2d(x * 0.6, z * 0.6) * 0.5 + 0.5
			# Weights for the painted terrain shader: r grass, g dirt, b rock, a darkening.
			var dirt := clampf(_path_weight(x, z) + smoothstep(0.62, 0.95, _noise.get_noise_2d(x * 2.0, z * 2.0) * 0.5 + 0.5) * 0.35, 0.0, 1.0)
			var shade := 0.12 * variation
			if is_in_lake(x, z, 3.5) and h < water_level + 0.6:
				dirt = 1.0
				shade = smoothstep(water_level + 0.3, water_level - 0.6, h) * 0.6
			# Steep faces are rock; the rim tops stay partly grassy so the cliffs blend into the peaks.
			var rock := clampf(smoothstep(0.42, 0.85, slope) + smoothstep(10.0, 18.0, h) * 0.45, 0.0, 1.0)
			var color := Color((1.0 - dirt) * (1.0 - rock), dirt * (1.0 - rock), rock, shade)
			tool.set_color(color)
			tool.set_uv(Vector2(x, z) * 0.25)
			tool.add_vertex(Vector3(x, h, z))
	for iz in range(_size - 1):
		for ix in range(_size - 1):
			var a := iz * _size + ix
			var b := a + 1
			var c := a + _size
			var d := c + 1
			tool.add_index(a)
			tool.add_index(b)
			tool.add_index(c)
			tool.add_index(b)
			tool.add_index(d)
			tool.add_index(c)
	tool.generate_normals()
	var mesh := tool.commit()
	# Cel-shaded ground: soft two-tone light with the noise detail on top.
	mesh.surface_set_material(0, _painted_ground(false, 0.0))

	var body := StaticBody3D.new()
	body.name = "Terrain"
	_static_root.add_child(body)
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	body.add_child(visual)
	var shape := HeightMapShape3D.new()
	shape.map_width = _size
	shape.map_depth = _size
	shape.map_data = _heights
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)

func _detail_texture() -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.seed = world_seed + 5
	noise.frequency = 0.06
	noise.fractal_octaves = 4
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0.72, 0.72, 0.72))
	gradient.set_color(1, Color(1, 1, 1))
	var texture := NoiseTexture2D.new()
	texture.width = 256
	texture.height = 256
	texture.seamless = true
	texture.noise = noise
	texture.color_ramp = gradient
	return texture

const TERRAIN_SHADER: Shader = preload("res://shaders/terrain_paint.gdshader")
const TERRAIN_TEXTURES: String = "res://assets/environments/terrain/%s.png"

## Worn dirt roads: from the south pass through the meadow to the castle gate, and from the meadow
## down to the lake bridge. Polylines in x/z.
const PATHS: Array = [
	[Vector2(9.0, 54.0), Vector2(6.5, 38.0), Vector2(-1.5, 22.0), Vector2(0.5, 4.0), Vector2(0.0, -12.0), Vector2(0.0, -25.0)],
	[Vector2(-1.0, 10.0), Vector2(-7.0, 9.0), Vector2(-13.0, 8.0)],
]

## How much a point is on a road (1 on the centre line, fading out at its edges).
func _path_weight(x: float, z: float) -> float:
	var point := Vector2(x, z)
	var best := INF
	for path: Array in PATHS:
		for i in range(path.size() - 1):
			best = minf(best, Geometry2D.get_closest_point_to_segment(point, path[i], path[i + 1]).distance_to(point))
	var width := 1.8 + _detail.get_noise_2d(x * 1.3, z * 1.3) * 0.9
	return 1.0 - smoothstep(width - 0.8, width + 0.8, best)

## The painted grass/dirt/rock (or forest/snow/rock) terrain material.
func _painted_ground(mountains: bool, haze: float, rock_scale: float = 0.16) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = TERRAIN_SHADER
	for kind: String in ["grass", "dirt", "rock"]:
		material.set_shader_parameter(kind + "_texture", load(TERRAIN_TEXTURES % kind))
	material.set_shader_parameter("snow_instead_of_dirt", mountains)
	material.set_shader_parameter("rock_scale", rock_scale)
	material.set_shader_parameter("ground_scale", 0.06 if mountains else 0.22)
	material.set_shader_parameter("haze", haze)
	return material

# --- Lake -------------------------------------------------------------------------------

func _build_lake() -> void:
	var size := Vector2(lake_radii.x * 2.9, lake_radii.y * 2.9)
	var plane := PlaneMesh.new()
	plane.size = size
	plane.subdivide_width = 24
	plane.subdivide_depth = 24
	var shader := Shader.new()
	# Painted toon water: stepped depth bands, slow ripple streaks, and a foam line wherever the
	# water meets the shore (found from the scene depth, so it follows the real shoreline).
	shader.code = """
shader_type spatial;
render_mode cull_disabled, unshaded;
uniform vec4 shallow : source_color = vec4(0.36, 0.66, 0.68, 0.55);
uniform vec4 deep : source_color = vec4(0.12, 0.25, 0.42, 0.9);
uniform vec4 foam : source_color = vec4(0.9, 0.95, 1.0, 1.0);
uniform sampler2D ripple : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_texture : hint_depth_texture, filter_linear_mipmap;
uniform vec2 center;
uniform vec2 radii;
varying vec3 world_pos;
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(world_pos.x * 0.6 + TIME * 1.3) * 0.03 + cos(world_pos.z * 0.5 + TIME * 1.1) * 0.03;
}
void fragment() {
	float d = length((world_pos.xz - center) / radii);
	if (d > 1.32) { discard; }
	float scene = texture(depth_texture, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene, 1.0);
	float water_depth = -view.z / view.w + VERTEX.z;
	float n1 = texture(ripple, world_pos.xz * 0.045 + vec2(TIME * 0.012, TIME * 0.008)).r;
	float n2 = texture(ripple, world_pos.xz * 0.08 - vec2(TIME * 0.016, -TIME * 0.01)).r;
	float band = floor(clamp(water_depth / 1.1, 0.0, 1.0) * 3.0 + 0.5) / 3.0;
	vec4 col = mix(shallow, deep, band);
	float streak = step(0.68, n1 * 0.55 + n2 * 0.45);
	col.rgb = mix(col.rgb, vec3(0.72, 0.88, 0.94), streak * 0.4);
	float wobble = (n2 - 0.5) * 0.25;
	float shore = 1.0 - smoothstep(0.05, 0.11, water_depth + wobble * 0.4);
	col = mix(col, foam, shore * 0.85);
	ALBEDO = col.rgb;
	ALPHA = col.a;
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	var ripple := NoiseTexture2D.new()
	ripple.seamless = true
	var ripple_noise := FastNoiseLite.new()
	ripple_noise.frequency = 0.05
	ripple.noise = ripple_noise
	material.set_shader_parameter("ripple", ripple)
	material.set_shader_parameter("center", lake_center)
	material.set_shader_parameter("radii", lake_radii)
	var water := MeshInstance3D.new()
	water.name = "LakeSurface"
	water.mesh = plane
	water.material_override = material
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)
	water.position = Vector3(lake_center.x, water_level, lake_center.y)

	# A thin solid surface on its own layer: Water benders (who also collide with this layer)
	# can stand and skate on the lake, everyone else wades through it.
	var surface := StaticBody3D.new()
	surface.name = "LakeWalkableSurface"
	surface.collision_layer = WATER_SURFACE_LAYER
	surface.collision_mask = 0
	add_child(surface)
	var polygon := PackedVector2Array()
	for i in range(28):
		var angle := TAU * i / 28.0
		polygon.append(Vector2(cos(angle) * lake_radii.x * 1.02, sin(angle) * lake_radii.y * 1.02))
	var shape := CollisionPolygon3D.new()
	shape.polygon = polygon
	shape.depth = 0.2
	shape.rotation.x = PI * 0.5
	surface.add_child(shape)
	surface.position = Vector3(lake_center.x, water_level - 0.1, lake_center.y)

	var zone := WaterZone.new()
	zone.name = "LakeZone"
	zone.surface_height = water_level
	zone.center = lake_center
	zone.radii = lake_radii
	add_child(zone)

# --- Rocks and trees --------------------------------------------------------------------

## Placed boulders and outcrops as (x, z, radius), so trees don't grow through them.
var _rock_spots: Array[Vector3] = []

func _on_rock(x: float, z: float, margin: float) -> bool:
	for rock in _rock_spots:
		if Vector2(x - rock.x, z - rock.y).length() < rock.z + margin:
			return true
	return false

func _build_rocks() -> void:
	var placed := 0
	var attempts := 0
	while placed < boulder_count and attempts < boulder_count * 20:
		attempts += 1
		var angle := _rng.randf() * TAU
		# Rockfall: most boulders lie at the foot of the cliffs they broke from.
		var radius := sqrt(sqrt(_rng.randf())) * (bowl_radius - 4.0)
		var x := cos(angle) * radius
		var z := sin(angle) * radius
		if is_in_lake(x, z, 2.0) or _near_spawn(x, z, 7.0) or CastleBuilder.covers(x, z, 3.0) or ValleyDressing.covers(x, z, 2.0):
			continue
		var near_cliff := radius > bowl_radius - 14.0
		var kind := "Rock_Boulder_Large" if near_cliff and _rng.randf() < 0.6 else ("Rock_Boulder" if _rng.randf() < 0.6 else "Rock_Small")
		var size := _rng.randf_range(0.8, 1.5) * (1.0 if kind != "Rock_Small" else 1.6)
		CastleBuilder.place(kind, _static_root, Vector3(x, ground_height(x, z) - 0.15 * size, z), _rng.randf() * TAU, size)
		_rock_spots.append(Vector3(x, z, size * (2.2 if kind == "Rock_Boulder_Large" else 1.0)))
		placed += 1
	# Slab outcrops on hilltops: tall flat faces to wall-run along (not where a dressing scene stands).
	for hill in hills:
		if ValleyDressing.covers(hill.x, hill.y):
			continue
		var count := 2 + _rng.randi() % 3
		for i in range(count):
			var angle := _rng.randf() * TAU
			var offset := Vector2(cos(angle), sin(angle)) * _rng.randf_range(0.0, hill.z * 0.6)
			var x := hill.x + offset.x
			var z := hill.y + offset.y
			var extents := Vector3(_rng.randf_range(3.0, 6.0), _rng.randf_range(2.5, 5.0), _rng.randf_range(1.0, 1.8))
			var body := StaticBody3D.new()
			var shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = extents
			shape.shape = box
			body.add_child(shape)
			var visual := MeshInstance3D.new()
			visual.mesh = CastleBuilder.kit_mesh("Rock_Outcrop")  # unit block, stretched to the collision box
			visual.scale = extents
			body.add_child(visual)
			_static_root.add_child(body)
			body.position = Vector3(x, ground_height(x, z) + extents.y * 0.35, z)
			_rock_spots.append(Vector3(x, z, extents.x * 0.5))
			body.rotation = Vector3(_rng.randf_range(-0.08, 0.08), _rng.randf() * TAU, _rng.randf_range(-0.08, 0.08))

## Autumn set from the concept sheet: built by `tools/blender/build_props.py`.
const SET_MODELS: String = "res://assets/environments/autumn_set.glb"
const LEAF_SHADER: String = """
shader_type spatial;
render_mode cull_disabled;
uniform float sway = 0.1;
varying vec3 tint;
void vertex() {
	// Canopies sway in the wind; the higher up the model, the more it moves.
	float lift = max(VERTEX.y - 1.5, 0.0);
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float t = TIME * 1.2 + origin.x * 0.13 + origin.z * 0.09;
	VERTEX.x += sin(t) * sway * lift * 0.12;
	VERTEX.z += cos(t * 0.83) * sway * lift * 0.09;
	tint = COLOR.rgb;
}
void fragment() {
	ALBEDO = tint;
	ROUGHNESS = 1.0;
}
void light() {
	// Same cel split as everything else: a lit tone and a cool shadow tone.
	float facing = dot(NORMAL, LIGHT) * 0.5 + 0.5;
	float lit = smoothstep(0.44, 0.52, facing);
	if (LIGHT_IS_DIRECTIONAL) {
		lit *= smoothstep(0.3, 0.6, ATTENUATION);
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * mix(vec3(0.45, 0.5, 0.62), vec3(1.0), lit);
	} else {
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * lit * ATTENUATION;
	}
}
"""

## Crown height of each leafy tree model (falling leaves start there).
const CROWN_HEIGHTS: Dictionary = {"Broadleaf_Red": 4.8, "Broadleaf_Red_Small": 3.0, "Tall_Golden": 6.0}

func _build_trees() -> void:
	var transforms: Dictionary = {}
	var colors: Dictionary = {}
	for key: String in ["Pine_Dark", "Broadleaf_Red", "Broadleaf_Red_Small", "Tall_Golden"]:
		transforms[key] = [] as Array[Transform3D]
		colors[key] = [] as Array[Color]
	var groves := FastNoiseLite.new()
	groves.seed = world_seed + 41
	groves.frequency = 0.045
	var placed := 0
	var attempts := 0
	while placed < tree_count and attempts < tree_count * 30:
		attempts += 1
		var angle := _rng.randf() * TAU
		var radius := lerpf(12.0, bowl_radius - 3.0, sqrt(_rng.randf()))
		var x := cos(angle) * radius
		var z := sin(angle) * radius
		if is_in_lake(x, z, 3.0) or _near_spawn(x, z, 9.0) or slope_at(x, z) > 0.45 or CastleBuilder.covers(x, z, 4.0) or ValleyDressing.covers(x, z, 2.5) or _on_rock(x, z, 2.0):
			continue
		var y := ground_height(x, z) - 0.1
		# Where a tree grows tells the story: the castle's corruption has turned the woods around it
		# blood red, fading with distance into dark pines on the cliffs and golden trees by the lake.
		var redness := 1.0 - smoothstep(18.0, 70.0, Vector2(x, z).distance_to(Vector2(0.0, CastleBuilder.FRONT_Z)))
		var grove := groves.get_noise_2d(x, z)
		var kind := ""
		if _rng.randf() < redness:
			kind = "Broadleaf_Red" if grove > -0.1 else "Broadleaf_Red_Small"
		elif radius > bowl_radius - 13.0 or y > 3.0:
			kind = "Pine_Dark"
		elif is_in_lake(x, z, 10.0):
			kind = "Tall_Golden"
		else:
			if grove < 0.0:
				continue
			kind = "Tall_Golden" if _rng.randf() < 0.6 else "Broadleaf_Red_Small"
		var conifer := kind == "Pine_Dark"
		var scale := _rng.randf_range(0.75, 1.2)
		var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(scale, scale * _rng.randf_range(0.9, 1.1), scale))
		(transforms[kind] as Array[Transform3D]).append(Transform3D(basis, Vector3(x, y, z)))
		var shade := _rng.randf_range(0.85, 1.12) * (0.42 if kind.begins_with("Broadleaf") else 1.0)  # deep crimson, not toy red (linear colour)
		(colors[kind] as Array[Color]).append(Color(shade, shade * _rng.randf_range(0.97, 1.05), shade * 0.95))
		var trunk_height := (4.0 if conifer else 3.4) * scale
		if not conifer:
			_leaf_spots.append(Vector3(x, y + float(CROWN_HEIGHTS[kind]) * scale, z))
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var capsule := CapsuleShape3D.new()
		capsule.radius = 0.4 * scale
		capsule.height = trunk_height
		shape.shape = capsule
		body.add_child(shape)
		_static_root.add_child(body)
		body.position = Vector3(x, y + trunk_height * 0.5, z)
		placed += 1
	for key: String in transforms.keys():
		if model(key) != null:
			_add_multimesh(model(key), transforms[key], colors[key], key + "s")

## The Blender-built environment models (trees, rocks, props) by object name, with game materials.
var _models: Dictionary = {}
var _shapes: Dictionary = {}

## A model from `SET_MODELS` by its Blender object name (null if missing).
func model(model_name: String) -> Mesh:
	if _models.is_empty():
		_load_models()
	return _models.get(model_name)

## A cached convex collision shape for a model.
func model_shape(model_name: String) -> Shape3D:
	if not _shapes.has(model_name):
		_shapes[model_name] = model(model_name).create_convex_shape()
	return _shapes[model_name]

func _load_models() -> void:
	var bark := ToonStyle.world(true, false, 0.06)
	var leaf_shader := Shader.new()
	leaf_shader.code = LEAF_SHADER
	var leaves := ShaderMaterial.new()
	leaves.shader = leaf_shader
	var solid := ToonStyle.world(true, false, 0.08)
	solid.next_pass = ToonStyle.outline(0.0016)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(1.0, 0.66, 0.3)
	var by_surface := {"Bark": bark, "Leaves": leaves, "Glow": glow}
	var scene := load(SET_MODELS) as PackedScene
	if scene == null:
		push_error("Missing environment models at %s" % SET_MODELS)
		return
	var root := scene.instantiate()
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		var mesh := instance.mesh.duplicate() as Mesh
		for surface in range(mesh.get_surface_count()):
			var source := mesh.surface_get_material(surface)
			var surface_name := String(source.resource_name) if source != null else ""
			mesh.surface_set_material(surface, by_surface.get(surface_name, solid))
		_models[String(instance.name)] = mesh
	root.free()

# --- Sky ------------------------------------------------------------------------------

## Puffy cel-shaded clouds circling slowly over the valley.
var _clouds: Node3D

func _build_clouds() -> void:
	_clouds = Node3D.new()
	_clouds.name = "Clouds"
	add_child(_clouds)
	var material := ToonStyle.world(false, false, 0.12, null, false, Color(0.72, 0.76, 0.92))
	material.set_shader_parameter("albedo", Color(1.0, 1.0, 1.0))
	material.set_shader_parameter("rim_amount", 0.4)
	material.set_shader_parameter("rim_width", 0.4)
	for index in range(16):
		var angle := TAU * index / 16.0 + _rng.randf_range(-0.15, 0.15)
		var distance := _rng.randf_range(140.0, 260.0)
		var cluster := Node3D.new()
		_clouds.add_child(cluster)
		cluster.position = Vector3(cos(angle) * distance, _rng.randf_range(58.0, 92.0), sin(angle) * distance)
		cluster.rotation.y = _rng.randf() * TAU
		var size := _rng.randf_range(0.8, 1.6)
		for puff_index in range(_rng.randi_range(4, 7)):
			var puff := MeshInstance3D.new()
			var mesh := SphereMesh.new()
			mesh.radius = _rng.randf_range(6.0, 11.0) * size
			mesh.height = mesh.radius * 1.4
			mesh.radial_segments = 14
			mesh.rings = 7
			mesh.material = material
			puff.mesh = mesh
			puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			puff.position = Vector3(_rng.randf_range(-14.0, 14.0) * size, _rng.randf_range(-1.0, 3.0), _rng.randf_range(-6.0, 6.0) * size)
			puff.scale = Vector3(1.4, 0.75, 1.0)
			cluster.add_child(puff)

func _process(delta: float) -> void:
	if _clouds != null:
		_clouds.rotate_y(delta * 0.006)

# --- Mountains --------------------------------------------------------------------------

## A ring of jagged low-poly peaks around the valley (rock bands, snowy tops), and a hazier,
## taller range further out for depth. Purely visual: nobody can get past the cliffs.
func _build_mountains() -> void:
	var ridges := FastNoiseLite.new()
	ridges.seed = world_seed + 41
	ridges.frequency = 0.011
	ridges.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	ridges.fractal_octaves = 4
	var snow_noise := FastNoiseLite.new()
	snow_noise.seed = world_seed + 43
	snow_noise.frequency = 0.03
	_add_mountain_ring("Mountains", ridges, snow_noise, [72.0, 82.0, 94.0, 108.0, 124.0, 142.0, 164.0, 190.0, 220.0], 160, 1.0, 0.0)
	_add_mountain_ring("FarMountains", ridges, snow_noise, [235.0, 265.0, 300.0, 340.0, 390.0], 120, 1.45, 0.6)

func _add_mountain_ring(node_name: String, ridges: FastNoiseLite, snow_noise: FastNoiseLite, radii: Array, segments: int,
		scale: float, haze: float) -> void:
	var points: Array[PackedVector3Array] = []
	for ring in range(radii.size()):
		var radius: float = radii[ring]
		var row := PackedVector3Array()
		for segment in range(segments):
			var angle := TAU * float(segment) / float(segments)
			var x := cos(angle) * radius
			var z := sin(angle) * radius
			# Peaks rise behind the castle, never through it.
			while CastleBuilder.covers(x, z, 6.0):
				x *= 1.05
				z *= 1.05
			var ridge := ridges.get_noise_2d(x / scale, z / scale) * 0.5 + 0.5
			var rise := smoothstep(74.0, 150.0, radius) if haze <= 0.0 else 1.0
			var peak := (16.0 + 46.0 * pow(ridge, 1.5)) * scale
			var height := lerpf(6.0, peak, rise) + _rng.randf_range(-1.5, 1.5) * scale
			# Jitter so the grid doesn't show.
			row.append(Vector3(x + _rng.randf_range(-2.0, 2.0) * scale, height, z + _rng.randf_range(-2.0, 2.0) * scale))
		points.append(row)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(0xFFFFFFFF)
	for ring in range(radii.size() - 1):
		for segment in range(segments):
			var next := (segment + 1) % segments
			var a := points[ring][segment]
			var b := points[ring][next]
			var c := points[ring + 1][segment]
			var d := points[ring + 1][next]
			for triangle in [[a, c, b], [b, c, d]]:
				var p0: Vector3 = triangle[0]
				var p1: Vector3 = triangle[1]
				var p2: Vector3 = triangle[2]
				var normal := (p1 - p0).cross(p2 - p0).normalized()
				if normal.y < 0.0:
					normal = -normal
				var height := (p0.y + p1.y + p2.y) / 3.0
				var center := (p0 + p1 + p2) / 3.0
				# Weights for the painted shader: r forest (darkened grass), g snow, b rock, a darkening.
				var trees := (1.0 - clampf((height - 10.0 * scale) / (14.0 * scale), 0.0, 1.0)) * clampf(normal.y * 1.4, 0.0, 1.0)
				var snow_line := (40.0 + snow_noise.get_noise_2d(center.x, center.z) * 8.0) * scale
				var snow := 1.0 if height > snow_line and normal.y > 0.35 else 0.0
				var strata := 0.12 * (0.5 + 0.5 * sin(height * 0.45))
				var color := Color(trees * (1.0 - snow), snow, (1.0 - trees) * (1.0 - snow), trees * 0.6 + strata * (1.0 - snow))
				tool.set_color(color)
				tool.add_vertex(p0)
				tool.set_color(color)
				tool.add_vertex(p1)
				tool.set_color(color)
				tool.add_vertex(p2)
	tool.generate_normals()
	var mesh := tool.commit()
	mesh.surface_set_material(0, _painted_ground(true, haze, 0.035 / scale))
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if haze > 0.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(instance)

func _add_multimesh(mesh: Mesh, transforms: Array[Transform3D], colors: Array[Color], node_name: String) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = not colors.is_empty()
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for i in range(transforms.size()):
		multimesh.set_instance_transform(i, transforms[i])
		if multimesh.use_colors:
			multimesh.set_instance_color(i, colors[i])
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multimesh
	add_child(instance)
	return instance

# --- Grass ------------------------------------------------------------------------------

func _build_grass() -> void:
	var blade := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.05, 0, 0), Vector3(0.05, 0, 0), Vector3(-0.025, 0.4, 0.02), Vector3(0.025, 0.4, 0.02), Vector3(0.0, 0.75, 0.06)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(0, 0.45), Vector2(1, 0.45), Vector2(0.5, 0)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 1, 3, 2, 2, 3, 4])
	blade.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
uniform vec3 base_color : source_color = vec3(0.16, 0.3, 0.1);
uniform vec3 tip_color : source_color = vec3(0.55, 0.68, 0.3);
void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float sway = sin(TIME * 1.7 + world.x * 0.35 + world.z * 0.25) * 0.5 + sin(TIME * 3.1 + world.x * 1.3) * 0.15;
	float bend = (1.0 - UV.y) * (1.0 - UV.y);
	VERTEX.x += sway * 0.18 * bend;
	VERTEX.z += sway * 0.08 * bend;
}
void fragment() {
	ALBEDO = mix(base_color, tip_color, 1.0 - UV.y) * COLOR.rgb;
	ROUGHNESS = 0.85;
	BACKLIGHT = vec3(0.25, 0.3, 0.1);
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	blade.surface_set_material(0, material)
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var attempts := 0
	while transforms.size() < grass_count and attempts < grass_count * 3:
		attempts += 1
		var x := _rng.randf_range(-bowl_radius, bowl_radius)
		var z := _rng.randf_range(-bowl_radius, bowl_radius)
		if Vector2(x, z).length() > bowl_radius - 4.0 or is_in_lake(x, z, 0.5) or slope_at(x, z) > 0.35 or CastleBuilder.covers(x, z, 0.5):
			continue
		var y := ground_height(x, z)
		if y > 4.5:
			continue
		var s := _rng.randf_range(0.45, 0.9)
		var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s * 1.3, s * _rng.randf_range(0.7, 1.2), s * 1.3))
		transforms.append(Transform3D(basis, Vector3(x, y - 0.02, z)))
		var tint := _rng.randf_range(0.8, 1.1)
		colors.append(Color(tint, tint * _rng.randf_range(0.95, 1.05), tint * 0.9))
	var grass := _add_multimesh(blade, transforms, colors, "Grass")
	grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	grass.visibility_range_end = 70.0

# --- Shrines, boundary, spawn helpers --------------------------------------------------

func _build_shrines() -> void:
	var spots := [
		["Fire", Color(1, 0.4, 0.1), Vector2(24.0, 22.0)],
		["Water", Color(0.2, 0.65, 1), Vector2(lake_center.x + lake_radii.x + 3.0, lake_center.y - 6.0)],
		["Earth", Color(0.55, 0.85, 0.3), Vector2(hills[0].x, hills[0].y)],
		["Air", Color(0.85, 0.95, 1), Vector2(-26.0, -34.0)],
	]
	var pedestal_material := StandardMaterial3D.new()
	pedestal_material.albedo_color = Color(0.5, 0.46, 0.42)
	pedestal_material.roughness = 0.9
	for spot in spots:
		var position: Vector2 = spot[2]
		var y := ground_height(position.x, position.y)
		var body := StaticBody3D.new()
		body.name = "%sShrine" % spot[0]
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.4, 1.6, 1.4)
		shape.shape = box
		body.add_child(shape)
		var pedestal := MeshInstance3D.new()
		var pedestal_mesh := BoxMesh.new()
		pedestal_mesh.size = box.size
		pedestal_mesh.material = pedestal_material
		pedestal.mesh = pedestal_mesh
		body.add_child(pedestal)
		var crystal := MeshInstance3D.new()
		var prism := PrismMesh.new()
		prism.size = Vector3(0.7, 1.4, 0.7)
		var glow := StandardMaterial3D.new()
		glow.albedo_color = spot[1]
		glow.emission_enabled = true
		glow.emission = spot[1]
		glow.emission_energy_multiplier = 3.0
		prism.material = glow
		crystal.mesh = prism
		crystal.position = Vector3(0, 1.6, 0)
		crystal.rotation.y = PI * 0.25
		body.add_child(crystal)
		var light := OmniLight3D.new()
		light.light_color = spot[1]
		light.light_energy = 2.0
		light.omni_range = 9.0
		light.position = Vector3(0, 2.2, 0)
		body.add_child(light)
		_static_root.add_child(body)
		body.position = Vector3(position.x, y + 0.6, position.y)

## Invisible ring of tall walls past the cliff line so nobody floats out of the valley.
func _build_boundary() -> void:
	var body := StaticBody3D.new()
	body.name = "Boundary"
	add_child(body)
	var segments := 32
	var radius := bowl_radius + 6.0
	for i in range(segments):
		var angle := TAU * (i + 0.5) / segments
		# The castle's own walls close the valley where it cuts into the north cliff.
		if sin(angle) < 0.0 and absf(cos(angle) * radius) < CastleBuilder.FOOTPRINT.end.x - 2.0:
			continue
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(TAU * radius / segments + 1.0, 60.0, 1.0)
		shape.shape = box
		shape.position = Vector3(cos(angle) * radius, 20.0, sin(angle) * radius)
		shape.rotation.y = -angle + PI * 0.5
		body.add_child(shape)
	# Short walls joining the ring's open ends to the castle's side walls.
	var open_angle := TAU * 6.0 / segments + PI
	var end := Vector2(absf(cos(open_angle)) * radius, sin(open_angle) * radius)
	var inner := CastleBuilder.HALL_HALF + CastleBuilder.WALL
	for side: float in [-1.0, 1.0]:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(end.x - inner + 1.0, 60.0, 1.0)
		shape.shape = box
		shape.position = Vector3(side * (inner + end.x) * 0.5, 20.0, end.y)
		body.add_child(shape)

func _near_spawn(x: float, z: float, distance: float) -> bool:
	for spawn in spawn_points():
		if Vector2(x - spawn.x, z - spawn.z).length() < distance:
			return true
	return false

## Player then rival spawn, standing on the ground.
func spawn_points() -> Array[Vector3]:
	var points: Array[Vector3] = []
	for z in [22.0, -22.0]:
		points.append(Vector3(0.0, 0.0, z))
	return points

func spawn_position(index: int) -> Vector3:
	var point := spawn_points()[index]
	if _heights.is_empty():
		return point + Vector3.UP * 2.0
	return Vector3(point.x, ground_height(point.x, point.z) + 0.1, point.z)

# --- Navigation -------------------------------------------------------------------------

func _bake_navigation() -> void:
	var nav_mesh := NavigationMesh.new()
	nav_mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav_mesh.geometry_collision_mask = 1
	nav_mesh.cell_size = 0.25
	nav_mesh.cell_height = 0.25
	nav_mesh.agent_radius = 0.5
	nav_mesh.agent_height = 2.0
	nav_mesh.agent_max_climb = 0.5
	nav_mesh.agent_max_slope = 40.0
	# Reaches back far enough to cover the castle hall.
	var back := -CastleBuilder.BACK_Z + 2.0
	nav_mesh.filter_baking_aabb = AABB(Vector3(-bowl_radius - 4.0, -5.0, -back), Vector3((bowl_radius + 4.0) * 2.0, 30.0, back + bowl_radius + 4.0))
	_nav_region.navigation_mesh = nav_mesh
	_nav_region.bake_finished.connect(func() -> void:
		add_to_group(&"navigation_ready")
		navigation_ready.emit(), CONNECT_ONE_SHOT)
	_nav_region.bake_navigation_mesh(true)
