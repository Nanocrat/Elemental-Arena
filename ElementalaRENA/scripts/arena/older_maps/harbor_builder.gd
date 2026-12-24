class_name HarborBuilder
extends ArenaBuilder
## Frostbound Harbour: Water's arena. A frozen harbour at dusk. Open-water pools are cut into
## the ice: Water benders skate across them, everyone else wades slowly through. A raised stone
## quay runs along the north side with stairs, lamps, cargo and a lighthouse whose beam sweeps
## the ice; snowy warehouses stand behind it. Two ships lie frozen in the ice (climb aboard up
## the plank ramps), jagged pressure ridges give cover, and icebergs sit on the horizon under
## falling snow and an aurora. Everything is generated here in the game's toon style.

const HALF: int = 46
const SPAWN_Z: float = 17.0
## Fighting area (x, z bounds): the quay top is inside it, the warehouses behind are not.
const BOUNDS: Rect2 = Rect2(-30.0, -33.0, 60.0, 64.0)
const QUAY_FRONT: float = -26.0
const QUAY_BACK: float = -34.0
const QUAY_HEIGHT: float = 2.4
const STAIRS_X: Array[float] = [-12.0, 12.0]
const WATER_Y: float = -0.35
## Open-water pools: (centre x, centre z, radius x, radius z).
const POOLS: Array[Vector4] = [
	Vector4(-9.0, 3.0, 6.5, 3.5),
	Vector4(12.0, -5.0, 5.0, 4.0),
	Vector4(-17.0, -13.0, 4.5, 3.0),
	Vector4(17.0, 13.0, 4.0, 5.5),
]
## Frozen ships: (x, z, yaw, roll).
const SHIPS: Array[Vector4] = [Vector4(-19.5, 16.0, 0.35, 0.0), Vector4(22.0, -14.5, -0.5, 0.13)]

var _stone: Material
var _coping: Material
var _wood: Material
var _plank: Material
var _snow: Material
var _ice: Material
var _sail: Material
var _red: Material
var _window: Material
var _lantern: Material
var _beacon: Node3D

func _ready() -> void:
	_begin(HALF)
	_make_materials()
	_build_terrain(Color(0.52, 0.6, 0.82), 0.1)
	_build_sea()
	_build_pools()
	_build_quay()
	_build_town()
	_build_lighthouse()
	for ship in SHIPS:
		_build_ship(ship)
	_build_ridges()
	_build_atmosphere()
	_build_box_boundary(BOUNDS)
	_bake_navigation.call_deferred(AABB(Vector3(BOUNDS.position.x - 1.0, -5.0, BOUNDS.position.y - 1.0),
		Vector3(BOUNDS.size.x + 2.0, 30.0, BOUNDS.size.y + 2.0)))

func _process(delta: float) -> void:
	if _beacon != null:
		_beacon.rotation.y += delta * 0.6

# --- Shape ------------------------------------------------------------------------------

## How far x/z is inside a pool (below 1 = open water).
static func pool_distance(x: float, z: float) -> float:
	var best := INF
	for pool in POOLS:
		best = minf(best, Vector2((x - pool.x) / pool.z, (z - pool.y) / pool.w).length())
	return best

func height_at(x: float, z: float) -> float:
	var h := _noise.get_noise_2d(x * 2.0, z * 2.0) * 0.04
	# Snowy rock cliffs east and west, with drifts piled at their feet.
	var side := absf(x)
	h += smoothstep(29.0, 40.0, side) * (13.0 + _noise.get_noise_2d(x, z) * 5.0)
	h += smoothstep(22.0, 30.0, side) * (0.5 + 0.7 * (_detail.get_noise_2d(x * 0.5, z * 0.5) * 0.5 + 0.5))
	# Open water: a bowl under each pool, a metre and a bit deep.
	var d := pool_distance(x, z)
	if d < 1.3:
		var bed := WATER_Y - 1.2 * (1.0 - clampf(d, 0.0, 1.0) ** 2) - 0.1
		h = lerpf(minf(h, bed), h, smoothstep(1.0, 1.25, d))
	return h

func terrain_color(x: float, z: float, h: float) -> Color:
	var ice := Color(0.36, 0.55, 0.66)
	var ice_light := Color(0.52, 0.7, 0.8)
	var snow := Color(0.8, 0.85, 0.92)
	var rock := Color(0.17, 0.18, 0.22)
	var streak := _detail.get_noise_2d(x * 0.35 + z * 0.9, z * 0.2) * 0.5 + 0.5
	var color := ice.lerp(ice_light, smoothstep(0.3, 0.8, streak))
	# Snow dusting over the ice in patches, and fully on the drifts and cliff tops.
	var dusting := smoothstep(0.62, 0.85, _noise.get_noise_2d(x * 1.3, z * 1.3) * 0.5 + 0.5)
	color = color.lerp(snow, maxf(dusting * 0.45, smoothstep(0.15, 0.6, h)))
	# Dark, wet ice right at the pool edges.
	var d := pool_distance(x, z)
	color = color.lerp(Color(0.18, 0.3, 0.38), (1.0 - smoothstep(1.0, 1.25, d)) * 0.8)
	var steep := smoothstep(0.5, 0.9, slope_at(x, z))
	return color.lerp(rock, steep * (1.0 - smoothstep(0.25, 0.4, _noise.get_noise_2d(x, z * 2.0) * 0.5 + 0.5) * 0.4))

func spawn_position(index: int) -> Vector3:
	var z := SPAWN_Z if index == 0 else -SPAWN_Z
	return Vector3(0.0, ground_height(0.0, z) + 0.1, z)

# --- Materials --------------------------------------------------------------------------

func _make_materials() -> void:
	var detail := _detail_texture()
	var cold := Color(0.5, 0.56, 0.8)
	_stone = _toon(Color(0.46, 0.47, 0.52), detail, 0.3, 0.0016, cold)
	_coping = _toon(Color(0.66, 0.66, 0.7), detail, 0.4, 0.0016, cold)
	_wood = _toon(Color(0.3, 0.18, 0.11), detail, 0.5, 0.0016, cold)
	_plank = _toon(Color(0.5, 0.36, 0.24), detail, 0.6, 0.0, cold)
	_snow = _toon(Color(0.9, 0.93, 0.98), null, 1.0, 0.0, Color(0.6, 0.68, 0.9))
	_ice = _toon(Color(0.62, 0.84, 0.95), detail, 0.25, 0.0016, Color(0.45, 0.6, 0.9))
	_ice.set_shader_parameter("emission_color", Color(0.3, 0.55, 0.7))
	_ice.set_shader_parameter("emission_energy", 0.25)
	_ice.set_shader_parameter("rim_amount", 0.5)
	_sail = _toon(Color(0.86, 0.82, 0.72), null, 1.0, 0.0016, cold)
	_red = _toon(Color(0.62, 0.1, 0.09), null, 1.0, 0.0016, cold)
	_window = _glow_material(Color(1.0, 0.72, 0.35), 2.2)
	_lantern = _glow_material(Color(1.0, 0.8, 0.45), 3.0)

## A solid shape built from a primitive mesh (prisms for roofs and bows), with a convex collider.
func _solid(parent: Node3D, mesh: PrimitiveMesh, center: Vector3, turn: Vector3 = Vector3.ZERO, collide: bool = true) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	if collide:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = mesh.create_convex_shape()
		body.add_child(shape)
		body.add_child(visual)
		parent.add_child(body)
		body.position = center
		body.rotation = turn
	else:
		parent.add_child(visual)
		visual.position = center
		visual.rotation = turn
	return visual

func _prism(size: Vector3, material: Material) -> PrismMesh:
	var mesh := PrismMesh.new()
	mesh.size = size
	mesh.material = material
	return mesh

func _cylinder(radius: float, height: float, material: Material, sides: int = 10, top: float = -1.0) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius if top < 0.0 else top
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	mesh.material = material
	return mesh

func _lamp_light(parent: Node3D, at: Vector3, energy: float, reach: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.72, 0.42)
	light.light_energy = energy
	light.omni_range = reach
	light.light_volumetric_fog_energy = 1.2
	parent.add_child(light)
	light.position = at

# --- Sea and pools ----------------------------------------------------------------------

## The frozen sea beyond the terrain, out to the horizon, with icebergs on it.
func _build_sea() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(900, 900)
	var sea := MeshInstance3D.new()
	sea.name = "FrozenSea"
	sea.mesh = plane
	var material := _toon(Color(0.42, 0.6, 0.72), _detail_texture(), 0.05, 0.0, Color(0.5, 0.58, 0.85))
	sea.material_override = material
	add_child(sea)
	sea.position = Vector3(0, -0.12, 0)
	for i in range(14):
		var angle := lerpf(0.15, PI - 0.15, _rng.randf())
		var distance := _rng.randf_range(70.0, 220.0)
		var spot := Vector3(cos(angle) * distance, 0.0, sin(angle) * distance + 20.0)
		var size := Vector3(_rng.randf_range(10, 30), _rng.randf_range(6, 22), _rng.randf_range(10, 26))
		var berg := _prism(Vector3(size.x, size.y, size.z), _ice)
		berg.left_to_right = _rng.randf()
		var visual := _solid(self, berg, spot + Vector3(0, size.y * 0.5 - 1.0, 0), Vector3(0, _rng.randf() * TAU, 0), false)
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var cap := BoxMesh.new()
		cap.size = Vector3(size.x * 0.9, size.y * 0.35, size.z * 0.9)
		cap.material = _ice
		var base := MeshInstance3D.new()
		base.mesh = cap
		visual.add_child(base)
		base.position = Vector3(0, -size.y * 0.45, 0)

const POOL_SHADER: String = """
shader_type spatial;
render_mode cull_disabled;
uniform vec4 deep : source_color = vec4(0.03, 0.12, 0.18, 0.92);
uniform vec4 edge : source_color = vec4(0.4, 0.62, 0.72, 0.95);
uniform sampler2D ripple : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec2 center;
uniform vec2 radii;
varying vec3 world_pos;
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(world_pos.x * 0.8 + TIME * 1.1) * 0.015 + cos(world_pos.z * 0.7 + TIME * 0.9) * 0.015;
}
void fragment() {
	float d = length((world_pos.xz - center) / radii);
	if (d > 1.12) { discard; }
	vec2 uv = world_pos.xz * 0.1;
	vec3 n1 = texture(ripple, uv + vec2(TIME * 0.015, TIME * 0.01)).rgb;
	vec3 n2 = texture(ripple, uv * 1.8 - vec2(TIME * 0.012, -TIME * 0.017)).rgb;
	NORMAL_MAP = normalize(mix(n1, n2, 0.5));
	NORMAL_MAP_DEPTH = 0.5;
	float rim = smoothstep(0.82, 1.05, d);
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = mix(deep.rgb, edge.rgb, rim) + vec3(0.25, 0.35, 0.45) * fresnel * 0.4;
	ROUGHNESS = 0.08;
	SPECULAR = 0.8;
	ALPHA = mix(deep.a, edge.a, rim);
}
"""

func _build_pools() -> void:
	var shader := Shader.new()
	shader.code = POOL_SHADER
	var ripple := NoiseTexture2D.new()
	ripple.seamless = true
	ripple.as_normal_map = true
	ripple.bump_strength = 3.0
	var ripple_noise := FastNoiseLite.new()
	ripple_noise.frequency = 0.06
	ripple.noise = ripple_noise
	for i in range(POOLS.size()):
		var pool := POOLS[i]
		var plane := PlaneMesh.new()
		plane.size = Vector2(pool.z * 2.5, pool.w * 2.5)
		plane.subdivide_width = 10
		plane.subdivide_depth = 10
		var material := ShaderMaterial.new()
		material.shader = shader
		material.set_shader_parameter("ripple", ripple)
		material.set_shader_parameter("center", Vector2(pool.x, pool.y))
		material.set_shader_parameter("radii", Vector2(pool.z, pool.w))
		var water := MeshInstance3D.new()
		water.name = "Pool%d" % i
		water.mesh = plane
		water.material_override = material
		water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(water)
		water.position = Vector3(pool.x, WATER_Y, pool.y)
		# Water benders stand on a thin surface on its own layer; everyone else wades.
		var surface := StaticBody3D.new()
		surface.name = "PoolSurface%d" % i
		surface.collision_layer = ValleyBuilder.WATER_SURFACE_LAYER
		surface.collision_mask = 0
		add_child(surface)
		var polygon := PackedVector2Array()
		for k in range(24):
			var angle := TAU * k / 24.0
			polygon.append(Vector2(cos(angle) * pool.z * 1.02, sin(angle) * pool.w * 1.02))
		var shape := CollisionPolygon3D.new()
		shape.polygon = polygon
		shape.depth = 0.2
		shape.rotation.x = PI * 0.5
		surface.add_child(shape)
		surface.position = Vector3(pool.x, WATER_Y - 0.1, pool.y)
		var zone := WaterZone.new()
		zone.name = "PoolZone%d" % i
		zone.surface_height = WATER_Y
		zone.center = Vector2(pool.x, pool.y)
		zone.radii = Vector2(pool.z, pool.w)
		add_child(zone)
		# Broken ice chunks floating at the edge.
		for k in range(5):
			var angle := _rng.randf() * TAU
			var spot := Vector3(pool.x + cos(angle) * pool.z * 0.85, WATER_Y + 0.02, pool.y + sin(angle) * pool.w * 0.85)
			var slab := BoxMesh.new()
			slab.size = Vector3(_rng.randf_range(0.6, 1.4), 0.18, _rng.randf_range(0.5, 1.1))
			slab.material = _ice
			_solid(self, slab, spot, Vector3(0, _rng.randf() * TAU, 0), false)

# --- Quay and town ----------------------------------------------------------------------

func _build_quay() -> void:
	var root := Node3D.new()
	root.name = "Quay"
	_static_root.add_child(root)
	var depth := QUAY_FRONT - QUAY_BACK
	var mid_z := (QUAY_FRONT + QUAY_BACK) * 0.5
	var width := BOUNDS.size.x + 6.0
	_block(root, Vector3(0, QUAY_HEIGHT * 0.5 - 0.5, mid_z), Vector3(width, QUAY_HEIGHT + 1.0, depth), _stone)
	# Coping along the edge, open where the stairs arrive.
	var edges: Array[float] = [-width * 0.5]
	for stair_x in STAIRS_X:
		edges.append(stair_x - 2.0)
		edges.append(stair_x + 2.0)
	edges.append(width * 0.5)
	for k in range(0, edges.size(), 2):
		_block(root, Vector3((edges[k] + edges[k + 1]) * 0.5, QUAY_HEIGHT + 0.1, QUAY_FRONT - 0.3), Vector3(edges[k + 1] - edges[k], 0.25, 0.8), _coping)
	_block(root, Vector3(0, QUAY_HEIGHT + 0.02, mid_z - 0.5), Vector3(width, 0.06, depth - 1.0), _snow, Vector3.ZERO, false)
	# The ground the town stands on, behind the fighting area.
	_block(root, Vector3(0, QUAY_HEIGHT * 0.5 - 0.5, QUAY_BACK - 7.0), Vector3(width, QUAY_HEIGHT + 1.0, 14.0), _stone)
	# Stone stairs down to the ice.
	var steps := 6
	for x in STAIRS_X:
		for i in range(steps):
			var top := QUAY_HEIGHT * float(i + 1) / steps
			var front := QUAY_FRONT + 0.55 * (steps - i)
			_block(root, Vector3(x, top * 0.5, front - 0.275), Vector3(4.0, top, 0.55), _coping if i % 2 == 0 else _stone, Vector3.ZERO, false)
		# Steps are too tall to walk up as boxes, so feet ride a hidden slope over them.
		var run := 0.55 * steps
		var slope := atan2(QUAY_HEIGHT, run)
		var ramp := StaticBody3D.new()
		var ramp_shape := CollisionShape3D.new()
		var ramp_box := BoxShape3D.new()
		ramp_box.size = Vector3(4.0, 0.3, Vector2(run, QUAY_HEIGHT).length() + 0.2)
		ramp_shape.shape = ramp_box
		ramp.add_child(ramp_shape)
		root.add_child(ramp)
		ramp.position = Vector3(x, QUAY_HEIGHT * 0.5 - 0.15 / cos(slope), QUAY_FRONT + run * 0.5)
		ramp.rotation.x = slope
		for side: float in [-1.0, 1.0]:  # cheek walls
			_block(root, Vector3(x + side * 2.25, QUAY_HEIGHT * 0.45, QUAY_FRONT + 1.65), Vector3(0.5, QUAY_HEIGHT * 0.9, 3.3), _stone)
	# Bollards and lamp posts along the edge.
	var x := -27.0
	var index := 0
	while x <= 27.0:
		if absf(x - STAIRS_X[0]) > 3.0 and absf(x - STAIRS_X[1]) > 3.0:
			if index % 2 == 0:
				_solid(root, _cylinder(0.3, 0.7, _wood, 8, 0.24), Vector3(x, QUAY_HEIGHT + 0.35, QUAY_FRONT - 0.8))
			else:
				_solid(root, _cylinder(0.12, 3.4, _wood, 6), Vector3(x, QUAY_HEIGHT + 1.7, QUAY_FRONT - 0.9))
				var lantern := BoxMesh.new()
				lantern.size = Vector3(0.4, 0.5, 0.4)
				lantern.material = _lantern
				_solid(root, lantern, Vector3(x, QUAY_HEIGHT + 3.55, QUAY_FRONT - 0.9), Vector3.ZERO, false)
				_lamp_light(root, Vector3(x, QUAY_HEIGHT + 3.4, QUAY_FRONT - 1.4), 2.4, 10.0)
		x += 4.5
		index += 1
	# Cargo: crate stacks and barrels on the quay (cover up top).
	for spot: Vector2 in [Vector2(-22.0, -30.5), Vector2(-4.0, -31.0), Vector2(5.0, -29.5), Vector2(18.0, -31.0)]:
		var count := _rng.randi_range(2, 4)
		for k in range(count):
			var size := _rng.randf_range(0.9, 1.4)
			var stack := 1 if k < 2 else 2
			var offset := Vector3((k % 2) * 1.5 - 0.7, QUAY_HEIGHT + size * 0.5 + (stack - 1) * 1.2, 0.0)
			_block(root, Vector3(spot.x, 0, spot.y) + offset, Vector3(size, size, size), _plank, Vector3(0, _rng.randf_range(-0.3, 0.3), 0))
			_block(root, Vector3(spot.x, 0, spot.y) + offset + Vector3(0, size * 0.5 + 0.03, 0), Vector3(size * 0.95, 0.06, size * 0.95), _snow, Vector3.ZERO, false)
		for k in range(3):
			_solid(root, _cylinder(0.42, 1.1, _wood, 10), Vector3(spot.x + 2.4 + k * 0.9, QUAY_HEIGHT + 0.55, spot.y + 1.1))

func _build_town() -> void:
	var root := Node3D.new()
	root.name = "Town"
	_static_root.add_child(root)
	var x := -30.0
	var i := 0
	while x < 30.0:
		var width := _rng.randf_range(9.0, 13.0)
		var height := _rng.randf_range(5.5, 8.5)
		var depth := 9.0
		var cx := x + width * 0.5
		var cz := QUAY_BACK - depth * 0.5 - 0.5
		var wall := _stone if i % 2 == 0 else _wood
		_block(root, Vector3(cx, QUAY_HEIGHT + height * 0.5, cz), Vector3(width - 0.4, height, depth), wall)
		var roof := _prism(Vector3(width + 0.6, 3.2, depth + 0.8), _red if i % 3 == 1 else _stone)
		_solid(root, roof, Vector3(cx, QUAY_HEIGHT + height + 1.6, cz), Vector3.ZERO, false)
		var cap := _prism(Vector3(width + 0.7, 1.2, depth + 0.9), _snow)
		_solid(root, cap, Vector3(cx, QUAY_HEIGHT + height + 2.65, cz), Vector3.ZERO, false)
		# Warm windows and a big door facing the harbour.
		var windows := int(width / 3.0)
		for w in range(windows):
			var wx := cx - width * 0.5 + (w + 0.5) * width / windows
			_block(root, Vector3(wx, QUAY_HEIGHT + height * 0.68, cz + depth * 0.5 + 0.02), Vector3(0.9, 1.2, 0.08), _window, Vector3.ZERO, false)
		_block(root, Vector3(cx, QUAY_HEIGHT + 1.4, cz + depth * 0.5 + 0.03), Vector3(2.4, 2.8, 0.1), _wood, Vector3.ZERO, false)
		if i % 2 == 0:
			_lamp_light(root, Vector3(cx, QUAY_HEIGHT + height * 0.68, cz + depth * 0.5 + 1.2), 1.4, 7.0)
		x += width
		i += 1

func _build_lighthouse() -> void:
	var root := Node3D.new()
	root.name = "Lighthouse"
	_static_root.add_child(root)
	var base := Vector3(25.5, QUAY_HEIGHT, -30.5)
	var height := 15.0
	var bands := 5
	for b in range(bands):
		var band_height := height / bands
		var r0 := lerpf(2.4, 1.7, float(b) / bands)
		var r1 := lerpf(2.4, 1.7, float(b + 1) / bands)
		_solid(root, _cylinder(r0, band_height, _red if b % 2 == 0 else _coping, 14, r1), base + Vector3(0, band_height * (b + 0.5), 0))
	_solid(root, _cylinder(2.3, 0.4, _stone, 14), base + Vector3(0, height + 0.2, 0))
	_solid(root, _cylinder(1.3, 2.2, _lantern, 10), base + Vector3(0, height + 1.5, 0), Vector3.ZERO, false)
	_solid(root, _cylinder(1.6, 1.8, _red, 10, 0.0), base + Vector3(0, height + 3.5, 0), Vector3.ZERO, false)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.85, 0.55)
	glow.light_energy = 3.0
	glow.omni_range = 16.0
	root.add_child(glow)
	glow.position = base + Vector3(0, height + 1.5, 0)
	# The sweeping beam.
	_beacon = Node3D.new()
	_beacon.name = "Beacon"
	root.add_child(_beacon)
	_beacon.position = base + Vector3(0, height + 1.5, 0)
	var beam := SpotLight3D.new()
	beam.light_color = Color(1.0, 0.9, 0.65)
	beam.light_energy = 6.0
	beam.light_volumetric_fog_energy = 6.0
	beam.spot_range = 60.0
	beam.spot_angle = 9.0
	beam.shadow_enabled = false
	_beacon.add_child(beam)
	beam.rotation.x = -0.18

# --- Ships ------------------------------------------------------------------------------

func _build_ship(ship: Vector4) -> void:
	var root := Node3D.new()
	root.name = "Ship%d" % SHIPS.find(ship)
	_static_root.add_child(root)
	root.position = Vector3(ship.x, ground_height(ship.x, ship.y) - 0.7, ship.y)
	root.rotation = Vector3(0, ship.z, ship.w)
	var width := 4.6
	var mid := 8.0
	var hull_height := 3.0
	# Hull: a midship block with a pointed bow and a square stern, and a painted stripe.
	_block(root, Vector3(0, hull_height * 0.5, 0), Vector3(width, hull_height, mid), _wood)
	var bow := _prism(Vector3(width, 4.0, hull_height), _wood)
	_solid(root, bow, Vector3(0, hull_height * 0.5, -mid * 0.5 - 2.0), Vector3(-PI * 0.5, 0, 0))
	_block(root, Vector3(0, hull_height * 0.5 + 0.3, mid * 0.5 + 0.8), Vector3(width - 0.2, hull_height + 0.6, 1.6), _wood)
	for side: float in [-1.0, 1.0]:
		_block(root, Vector3(side * (width * 0.5 + 0.02), hull_height - 0.5, 0.4), Vector3(0.06, 0.3, mid + 1.6), _sail, Vector3.ZERO, false)
	# Deck, low rails and a raised stern cabin with lit windows.
	_block(root, Vector3(0, hull_height + 0.05, 0.2), Vector3(width - 0.3, 0.12, mid + 1.2), _plank, Vector3.ZERO, false)
	for side: float in [-1.0, 1.0]:
		var rail_x := side * (width * 0.5 - 0.1)
		if side > 0.0:  # a gap where the plank ramp comes aboard
			_block(root, Vector3(rail_x, hull_height + 0.45, -3.45), Vector3(0.2, 0.7, 2.1), _wood)
			_block(root, Vector3(rail_x, hull_height + 0.45, 2.15), Vector3(0.2, 0.7, 5.5), _wood)
		else:
			_block(root, Vector3(rail_x, hull_height + 0.45, 0.2), Vector3(0.2, 0.7, mid + 1.4), _wood)
	_block(root, Vector3(0, hull_height + 0.9, mid * 0.5 + 0.2), Vector3(width - 0.4, 1.8, 2.6), _wood)
	_block(root, Vector3(0, hull_height + 1.85, mid * 0.5 + 0.2), Vector3(width - 0.2, 0.12, 2.8), _snow, Vector3.ZERO, false)
	for wx: float in [-1.0, 0.0, 1.0]:
		_block(root, Vector3(wx * 1.2, hull_height + 1.0, mid * 0.5 + 1.52), Vector3(0.5, 0.5, 0.06), _window, Vector3.ZERO, false)
	_lamp_light(root, Vector3(0, hull_height + 1.2, mid * 0.5 + 2.4), 1.2, 6.0)
	# Mast, yard with a furled sail, bowsprit.
	_solid(root, _cylinder(0.2, 10.0, _wood, 8, 0.12), Vector3(0, hull_height + 5.0, -0.8))
	var yard := _cylinder(0.12, 6.0, _wood, 6)
	_solid(root, yard, Vector3(0, hull_height + 7.6, -0.8), Vector3(0, 0, PI * 0.5), false)
	_block(root, Vector3(0, hull_height + 7.25, -0.8), Vector3(5.6, 0.5, 0.45), _sail, Vector3.ZERO, false)
	_block(root, Vector3(0, hull_height + 7.55, -0.8), Vector3(5.4, 0.08, 0.5), _snow, Vector3.ZERO, false)
	var sprit := _cylinder(0.12, 4.0, _wood, 6, 0.06)
	_solid(root, sprit, Vector3(0, hull_height + 0.6, -mid * 0.5 - 4.6), Vector3(-1.15, 0, 0), false)
	# Plank ramp from the ice up onto the deck.
	# (The hull is sunk 0.7 m, so the ice is at local y 0.7.)
	var ramp_length := 6.0
	var rise := hull_height + 0.1 - 0.7
	var slope := asin(clampf(rise / ramp_length, 0.0, 0.95))
	_block(root, Vector3(width * 0.5 + ramp_length * cos(slope) * 0.5 - 0.2, 0.7 + rise * 0.5, -1.5), Vector3(ramp_length, 0.2, 1.4), _plank,
		Vector3(0, 0, -slope))
	# Ice heaved up around the hull.
	for k in range(7):
		var along := _rng.randf_range(-mid * 0.5 - 2.0, mid * 0.5 + 1.0)
		var side := -1.0 if k % 2 == 0 else 1.0
		var shard := BoxMesh.new()
		shard.size = Vector3(_rng.randf_range(0.8, 1.6), _rng.randf_range(0.8, 1.8), _rng.randf_range(0.6, 1.2))
		shard.material = _ice
		_solid(root, shard, Vector3(side * (width * 0.5 + 0.6), 0.6, along), Vector3(_rng.randf_range(-0.5, 0.5), _rng.randf() * TAU, side * 0.4), false)

# --- Ice ridges -------------------------------------------------------------------------

func _clear_of_features(x: float, z: float, margin: float) -> bool:
	if pool_distance(x, z) < 1.3 + margin * 0.2:
		return false
	for ship in SHIPS:
		if Vector2(x - ship.x, z - ship.y).length() < 9.0 + margin:
			return false
	for spawn_z: float in [SPAWN_Z, -SPAWN_Z]:
		if Vector2(x, z - spawn_z).length() < 6.0 + margin:
			return false
	return z > QUAY_FRONT + 5.0 + margin and absf(x) < 25.0 - margin and z < BOUNDS.end.y - 3.0

## Pressure ridges: clusters of tilted ice slabs thrust up through the surface.
func _build_ridges() -> void:
	var placed := 0
	var attempts := 0
	var centres: Array[Vector2] = []
	while placed < 8 and attempts < 400:
		attempts += 1
		var c := Vector2(_rng.randf_range(-24.0, 24.0), _rng.randf_range(QUAY_FRONT + 6.0, BOUNDS.end.y - 4.0))
		if not _clear_of_features(c.x, c.y, 2.0):
			continue
		var crowded := false
		for other in centres:
			if other.distance_to(c) < 8.0:
				crowded = true
		if crowded:
			continue
		centres.append(c)
		placed += 1
		var heading := _rng.randf() * TAU
		var count := _rng.randi_range(4, 7)
		for k in range(count):
			var along := (k - count * 0.5) * 1.1
			var spot := c + Vector2(cos(heading), sin(heading)) * along + Vector2(_rng.randf_range(-0.6, 0.6), _rng.randf_range(-0.6, 0.6))
			var height := _rng.randf_range(1.0, 3.4) * (1.0 - absf(along) / (count * 0.8))
			var size := Vector3(_rng.randf_range(1.2, 2.2), maxf(height, 0.6), _rng.randf_range(0.5, 1.0))
			var tilt := Vector3(_rng.randf_range(-0.35, 0.35), -heading + _rng.randf_range(-0.4, 0.4), _rng.randf_range(-0.3, 0.3))
			_block(_static_root, Vector3(spot.x, ground_height(spot.x, spot.y) + size.y * 0.4, spot.y), size, _ice, tilt, size.y > 1.0)
		# A snow drift banked against the ridge.
		var drift := SphereMesh.new()
		drift.radius = 1.0
		drift.height = 2.0
		drift.radial_segments = 8
		drift.rings = 4
		drift.material = _snow
		var mound := MeshInstance3D.new()
		mound.mesh = drift
		_static_root.add_child(mound)
		mound.position = Vector3(c.x, ground_height(c.x, c.y) - 0.1, c.y)
		mound.scale = Vector3(2.6, 0.45, 1.6)
		mound.rotation.y = -heading

# --- Atmosphere -------------------------------------------------------------------------

const AURORA_SHADER: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled;
uniform vec4 low : source_color = vec4(0.2, 1.0, 0.55, 1.0);
uniform vec4 high : source_color = vec4(0.55, 0.3, 1.0, 1.0);
void vertex() {
	VERTEX.y += sin(VERTEX.x * 0.02 + TIME * 0.25) * 6.0;
	VERTEX.z += sin(VERTEX.x * 0.013 - TIME * 0.18) * 10.0;
}
void fragment() {
	float curtain = 0.55 + 0.45 * sin(UV.x * 60.0 + TIME * 0.6) * sin(UV.x * 23.0 - TIME * 0.35);
	float fade = smoothstep(0.0, 0.25, UV.y) * (1.0 - smoothstep(0.55, 1.0, UV.y));
	float ends = smoothstep(0.0, 0.15, UV.x) * smoothstep(1.0, 0.85, UV.x);
	ALBEDO = mix(low.rgb, high.rgb, UV.y) * curtain * fade * ends * 0.7;
}
"""

func _build_atmosphere() -> void:
	# Snow falling over the whole harbour.
	var snow := _particles(500, 12.0, Vector3(34, 2, 34), Vector3(0.6, -1.4, 0.3), Color(1, 1, 1, 0.95), 0.12, false)
	snow.name = "Snowfall"
	add_child(snow)
	snow.position = Vector3(0, 16, 0)
	# Low mist drifting over the ice.
	var mist := _particles(40, 10.0, Vector3(26, 0.3, 26), Vector3(0.5, 0.05, 0.2), Color(0.85, 0.9, 1.0, 0.18), 7.0, false)
	mist.name = "IceMist"
	add_child(mist)
	mist.position = Vector3(0, 0.6, 2)
	# Aurora curtains in the northern sky.
	var shader := Shader.new()
	shader.code = AURORA_SHADER
	for i in range(3):
		var ribbon := PlaneMesh.new()
		ribbon.size = Vector2(260, 40)
		ribbon.subdivide_width = 64
		ribbon.orientation = PlaneMesh.FACE_Z
		var material := ShaderMaterial.new()
		material.shader = shader
		if i == 1:
			material.set_shader_parameter("low", Color(0.3, 0.9, 0.95))
			material.set_shader_parameter("high", Color(0.85, 0.35, 0.9))
		var aurora := MeshInstance3D.new()
		aurora.name = "Aurora%d" % i
		aurora.mesh = ribbon
		aurora.material_override = material
		aurora.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(aurora)
		aurora.position = Vector3(-20.0 + i * 25.0, 85.0 + i * 12.0, -170.0 - i * 30.0)
		aurora.rotation = Vector3(-0.35, 0.15 * (i - 1), 0.04 * (i - 1))
