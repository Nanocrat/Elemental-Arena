class_name ValleyBuilder
extends Node3D
## Builds an enclosed valley at runtime from a seed: heightmap terrain ringed by cliffs, rocky hills,
## a shallow lake (Water benders can stand on it), trees, boulders, wind-blown grass, element shrines,
## and a navigation mesh for the AI. Everything collidable lives on layer 1 except the lake surface (layer 2).

signal navigation_ready

const WATER_SURFACE_LAYER: int = 2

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
## Grass blades are off for now; flip this to bring them back.
@export var grass_enabled: bool = false
@export var grass_count: int = 40000
@export var bake_navigation: bool = true

## (x, z, radius, height) rocky hills inside the bowl.
var hills: Array[Vector4] = [
	Vector4(30.0, 4.0, 11.0, 6.5),
	Vector4(14.0, -32.0, 8.0, 4.0),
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
	if grass_enabled:
		_build_grass()
	_build_shrines()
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
	return h

## Grass that can catch fire: inside the bowl, away from the lake shore, not rock or steep slopes.
func is_flammable(position: Vector3) -> bool:
	if _heights.is_empty():
		return false
	var x := position.x
	var z := position.z
	if Vector2(x, z).length() > bowl_radius - 4.0 or is_in_lake(x, z, 3.5):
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
	var grass_a := Color(0.27, 0.45, 0.17)
	var grass_b := Color(0.36, 0.52, 0.2)
	var dry := Color(0.5, 0.5, 0.26)
	var rock := Color(0.42, 0.39, 0.36)
	var sand := Color(0.55, 0.49, 0.36)
	var mud := Color(0.3, 0.27, 0.2)
	for iz in range(_size):
		for ix in range(_size):
			var x := float(ix - half_size)
			var z := float(iz - half_size)
			var h := _heights[iz * _size + ix]
			var slope := slope_at(x, z)
			var variation := _detail.get_noise_2d(x * 0.6, z * 0.6) * 0.5 + 0.5
			var color := grass_a.lerp(grass_b, variation)
			color = color.lerp(dry, smoothstep(0.55, 0.9, _noise.get_noise_2d(x * 2.0, z * 2.0) * 0.5 + 0.5) * 0.6)
			if is_in_lake(x, z, 3.5) and h < water_level + 0.6:
				color = sand.lerp(mud, smoothstep(water_level + 0.3, water_level - 0.6, h))
			var rockiness := smoothstep(0.38, 0.75, slope) + smoothstep(5.0, 9.0, h) * 0.8
			color = color.lerp(rock.lerp(rock.darkened(0.25), 1.0 - variation), clampf(rockiness, 0.0, 1.0))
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
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = _detail_texture()
	material.uv1_triplanar = true
	material.uv1_scale = Vector3(0.18, 0.18, 0.18)
	material.roughness = 0.95
	mesh.surface_set_material(0, material)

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

# --- Lake -------------------------------------------------------------------------------

func _build_lake() -> void:
	var size := Vector2(lake_radii.x * 2.9, lake_radii.y * 2.9)
	var plane := PlaneMesh.new()
	plane.size = size
	plane.subdivide_width = 24
	plane.subdivide_depth = 24
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode cull_disabled;
uniform vec4 shallow : source_color = vec4(0.25, 0.6, 0.62, 0.55);
uniform vec4 deep : source_color = vec4(0.06, 0.22, 0.32, 0.85);
uniform sampler2D ripple : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec2 center;
uniform vec2 radii;
varying vec3 world_pos;
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(world_pos.x * 0.6 + TIME * 1.3) * 0.03 + cos(world_pos.z * 0.5 + TIME * 1.1) * 0.03;
}
void fragment() {
	float d = length((world_pos.xz - center) / radii);
	if (d > 1.28) { discard; }
	float edge = smoothstep(1.28, 0.9, d);
	vec4 col = mix(shallow, deep, smoothstep(1.0, 0.2, d));
	vec2 uv = world_pos.xz * 0.08;
	vec3 n1 = texture(ripple, uv + vec2(TIME * 0.02, TIME * 0.013)).rgb;
	vec3 n2 = texture(ripple, uv * 1.7 - vec2(TIME * 0.017, -TIME * 0.021)).rgb;
	NORMAL_MAP = normalize(mix(n1, n2, 0.5));
	NORMAL_MAP_DEPTH = 0.6;
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = mix(col.rgb, vec3(0.75, 0.85, 0.95), fresnel * 0.5);
	ROUGHNESS = 0.06;
	METALLIC = 0.15;
	SPECULAR = 0.7;
	ALPHA = col.a * edge + fresnel * 0.2;
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	var ripple := NoiseTexture2D.new()
	ripple.seamless = true
	ripple.as_normal_map = true
	ripple.bump_strength = 4.0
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

func _build_rocks() -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.46, 0.43, 0.4)
	material.albedo_texture = _detail_texture()
	material.uv1_triplanar = true
	material.uv1_scale = Vector3(0.6, 0.6, 0.6)
	material.roughness = 0.92
	var boulder := SphereMesh.new()
	boulder.radius = 1.0
	boulder.height = 2.0
	boulder.radial_segments = 7
	boulder.rings = 4
	boulder.material = material
	var placed := 0
	var attempts := 0
	while placed < boulder_count and attempts < boulder_count * 20:
		attempts += 1
		var angle := _rng.randf() * TAU
		var radius := sqrt(_rng.randf()) * (bowl_radius - 4.0)
		var x := cos(angle) * radius
		var z := sin(angle) * radius
		if is_in_lake(x, z, 2.0) or _near_spawn(x, z, 7.0):
			continue
		var size := _rng.randf_range(0.7, 2.2)
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = size * 0.85
		shape.shape = sphere
		body.add_child(shape)
		var visual := MeshInstance3D.new()
		visual.mesh = boulder
		visual.scale = Vector3(size * _rng.randf_range(1.0, 1.4), size * _rng.randf_range(0.6, 0.9), size * _rng.randf_range(0.9, 1.3))
		visual.rotation.y = _rng.randf() * TAU
		body.add_child(visual)
		_static_root.add_child(body)
		body.position = Vector3(x, ground_height(x, z) + size * 0.25, z)
		placed += 1
	# Slab outcrops on hilltops: tall flat faces to wall-run along.
	var slab := BoxMesh.new()
	slab.material = material
	for hill in hills:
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
			visual.mesh = slab
			visual.scale = extents
			body.add_child(visual)
			_static_root.add_child(body)
			body.position = Vector3(x, ground_height(x, z) + extents.y * 0.35, z)
			body.rotation = Vector3(_rng.randf_range(-0.08, 0.08), _rng.randf() * TAU, _rng.randf_range(-0.08, 0.08))

func _build_trees() -> void:
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.16
	trunk_mesh.bottom_radius = 0.28
	trunk_mesh.height = 1.0
	trunk_mesh.radial_segments = 7
	var trunk_material := StandardMaterial3D.new()
	trunk_material.albedo_color = Color(0.33, 0.23, 0.15)
	trunk_material.roughness = 1.0
	trunk_mesh.material = trunk_material
	var leaf_mesh := CylinderMesh.new()
	leaf_mesh.top_radius = 0.0
	leaf_mesh.bottom_radius = 1.0
	leaf_mesh.height = 1.0
	leaf_mesh.radial_segments = 8
	var leaf_material := StandardMaterial3D.new()
	leaf_material.vertex_color_use_as_albedo = true
	leaf_material.roughness = 0.9
	leaf_mesh.material = leaf_material
	var round_mesh := SphereMesh.new()
	round_mesh.radius = 1.0
	round_mesh.height = 1.6
	round_mesh.radial_segments = 8
	round_mesh.rings = 5
	round_mesh.material = leaf_material

	var trunks: Array[Transform3D] = []
	var leaves: Array[Array] = []   # [transform, color, round]
	var placed := 0
	var attempts := 0
	while placed < tree_count and attempts < tree_count * 30:
		attempts += 1
		var angle := _rng.randf() * TAU
		var radius := lerpf(12.0, bowl_radius - 3.0, sqrt(_rng.randf()))
		var x := cos(angle) * radius
		var z := sin(angle) * radius
		if is_in_lake(x, z, 3.0) or _near_spawn(x, z, 9.0) or slope_at(x, z) > 0.45:
			continue
		var y := ground_height(x, z)
		var height := _rng.randf_range(3.0, 5.5)
		trunks.append(Transform3D(Basis().scaled(Vector3(1.0, height, 1.0)), Vector3(x, y + height * 0.5, z)))
		var conifer := _rng.randf() < 0.55
		var green := Color(0.16, 0.36, 0.17).lerp(Color(0.3, 0.5, 0.2), _rng.randf())
		if conifer:
			for tier in range(3):
				var width := lerpf(2.2, 1.0, tier / 2.0) * _rng.randf_range(0.85, 1.15)
				var t := Transform3D(Basis().scaled(Vector3(width, 2.2, width)), Vector3(x, y + height * 0.55 + tier * 1.2 + 1.1, z))
				leaves.append([t, green.darkened(tier * 0.05), false])
		else:
			for blob in range(3):
				var off := Vector3(_rng.randf_range(-0.8, 0.8), _rng.randf_range(0.0, 1.0), _rng.randf_range(-0.8, 0.8))
				var s := _rng.randf_range(1.2, 1.9)
				leaves.append([Transform3D(Basis().scaled(Vector3(s, s, s)), Vector3(x, y + height + 0.3, z) + off), green.lightened(0.05), true])
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var capsule := CapsuleShape3D.new()
		capsule.radius = 0.35
		capsule.height = height
		shape.shape = capsule
		body.add_child(shape)
		_static_root.add_child(body)
		body.position = Vector3(x, y + height * 0.5, z)
		placed += 1
	_add_multimesh(trunk_mesh, trunks, [], "Trunks")
	var cones: Array[Transform3D] = []
	var cone_colors: Array[Color] = []
	var rounds: Array[Transform3D] = []
	var round_colors: Array[Color] = []
	for entry in leaves:
		if entry[2]:
			rounds.append(entry[0])
			round_colors.append(entry[1])
		else:
			cones.append(entry[0])
			cone_colors.append(entry[1])
	_add_multimesh(leaf_mesh, cones, cone_colors, "ConiferLeaves")
	_add_multimesh(round_mesh, rounds, round_colors, "RoundLeaves")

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
		if Vector2(x, z).length() > bowl_radius - 4.0 or is_in_lake(x, z, 0.5) or slope_at(x, z) > 0.35:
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
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(TAU * radius / segments + 1.0, 60.0, 1.0)
		shape.shape = box
		shape.position = Vector3(cos(angle) * radius, 20.0, sin(angle) * radius)
		shape.rotation.y = -angle + PI * 0.5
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
	nav_mesh.filter_baking_aabb = AABB(Vector3(-bowl_radius - 4.0, -5.0, -bowl_radius - 4.0), Vector3((bowl_radius + 4.0) * 2.0, 30.0, (bowl_radius + 4.0) * 2.0))
	_nav_region.navigation_mesh = nav_mesh
	_nav_region.bake_finished.connect(func() -> void:
		add_to_group(&"navigation_ready")
		navigation_ready.emit(), CONNECT_ONE_SHOT)
	_nav_region.bake_navigation_mesh(true)
