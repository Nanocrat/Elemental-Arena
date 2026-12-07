class_name CalderaBuilder
extends ArenaBuilder
## Cinder Caldera: Fire's arena. A crater floor ringed by tall volcanic walls, split by a lava
## river that pours in down a gorge at one end and out at the other. Two basalt bridges and a
## line of stepping stones cross it. Hex basalt column clusters give cover, two ruined fire
## shrines flank the river, glowing cracks run through the rock, and embers, ash and smoke
## fill a dark red sky. Everything is generated here in the game's toon style.

const HALF: int = 48
const FLOOR_RADIUS: float = 30.0
const RIM_HEIGHT: float = 20.0
const LAVA_Y: float = -0.75
const CHANNEL_Y: float = -1.35
const RIVER_HALF: float = 2.6
const SPAWN_Z: float = 17.0
const BOUNDARY_RADIUS: float = 33.0
## Bridge x positions across the river, and the stepping stones' x.
const BRIDGES: Array[float] = [-14.0, 15.0]
const STONES_X: float = 0.5
## Fire shrines (x, z, yaw).
const SHRINES: Array[Vector3] = [Vector3(-20.0, -14.0, 0.5), Vector3(20.0, 14.0, -2.6)]

var _basalt: Material
var _ash: Material
var _obsidian: Material
var _bronze: Material
var _glow: Material
var _flame: Material

func _ready() -> void:
	_begin(HALF)
	_make_materials()
	_build_terrain(Color(0.5, 0.36, 0.42))
	_build_lava()
	_build_crossings()
	_build_columns()
	_build_shrines()
	_build_cracks()
	_build_atmosphere()
	_build_ring_boundary(BOUNDARY_RADIUS)
	var reach := BOUNDARY_RADIUS + 1.0
	_bake_navigation.call_deferred(AABB(Vector3(-reach, -5.0, -reach), Vector3(reach * 2.0, 30.0, reach * 2.0)))

# --- Shape ------------------------------------------------------------------------------

## Centre line of the lava river (z for a given x).
static func river_z(x: float) -> float:
	return 5.5 * sin(x * 0.075 + 0.6)

## How far the crater walls have risen at radius r (0 on the floor, 1 up the cliff).
static func _cliff(r: float) -> float:
	return smoothstep(FLOOR_RADIUS - 1.0, FLOOR_RADIUS + 9.0, r)

func height_at(x: float, z: float) -> float:
	var r := Vector2(x, z).length()
	var angle := atan2(z, x)
	var rim_noise := _noise.get_noise_2d(cos(angle) * 40.0, sin(angle) * 40.0)
	var cliff := smoothstep(FLOOR_RADIUS - 1.0 + rim_noise * 2.5, FLOOR_RADIUS + 9.0 + rim_noise * 2.5, r)
	var h := _noise.get_noise_2d(x, z) * 0.35 + _detail.get_noise_2d(x, z) * 0.08
	h += cliff * (RIM_HEIGHT + _noise.get_noise_2d(x * 2.3, z * 2.3) * 6.0)
	h += smoothstep(FLOOR_RADIUS + 9.0, HALF, r) * 6.0
	# The river channel, cut right through the crater walls as a gorge at each end.
	var d := absf(z - river_z(x))
	# Steep banks: too sheer to walk down, so the bridges are the only way across on foot.
	var channel := 1.0 - smoothstep(RIVER_HALF - 0.1, RIVER_HALF + 0.7, d)
	var bottom := CHANNEL_Y + _cliff(r) * RIM_HEIGHT * 0.75
	return lerpf(h, minf(h, bottom), channel)

## True when x/z is in or right beside the lava river.
static func near_river(x: float, z: float, margin: float) -> bool:
	return absf(z - river_z(x)) < RIVER_HALF + margin

func spawn_position(index: int) -> Vector3:
	var z := SPAWN_Z if index == 0 else -SPAWN_Z
	return Vector3(0.0, ground_height(0.0, z) + 0.1, z)

# --- Materials and blocks ---------------------------------------------------------------

func _make_materials() -> void:
	var detail := _detail_texture()
	_basalt = _toon(Color(0.22, 0.2, 0.21), detail, 0.4, 0.0016)
	_ash = _toon(Color(0.36, 0.34, 0.34), detail, 0.4, 0.0)
	_obsidian = _toon(Color(0.08, 0.07, 0.1), detail, 0.3, 0.0016)
	_bronze = _toon(Color(0.62, 0.38, 0.16), null, 1.0, 0.0016)
	_glow = _glow_material(Color(1.0, 0.42, 0.08), 2.6)
	_flame = _glow_material(Color(1.0, 0.6, 0.18), 3.0)

# --- Terrain ----------------------------------------------------------------------------

func terrain_color(x: float, z: float, _h: float) -> Color:
	var ash := Color(0.2, 0.18, 0.17)
	var basalt := Color(0.07, 0.06, 0.065)
	var scorched := Color(0.22, 0.08, 0.04)
	var cliff_rock := Color(0.14, 0.08, 0.06)
	var variation := _detail.get_noise_2d(x * 0.7, z * 0.7) * 0.5 + 0.5
	var color := basalt.lerp(ash, smoothstep(0.35, 0.75, _noise.get_noise_2d(x * 1.6, z * 1.6) * 0.5 + 0.5) * 0.8)
	color = color.lerp(color.darkened(0.3), 1.0 - variation)
	# Scorched red-brown rock on the lava banks.
	var bank := 1.0 - smoothstep(RIVER_HALF + 0.5, RIVER_HALF + 4.5, absf(z - river_z(x)))
	color = color.lerp(scorched, bank * 0.8)
	var steep := smoothstep(0.45, 0.9, slope_at(x, z))
	return color.lerp(cliff_rock.lerp(basalt, variation), steep)

# --- Lava -------------------------------------------------------------------------------

const LAVA_SHADER: String = """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D flow_noise : filter_linear_mipmap, repeat_enable;
uniform vec4 hot : source_color = vec4(1.0, 0.55, 0.12, 1.0);
uniform vec4 core : source_color = vec4(1.0, 0.85, 0.4, 1.0);
uniform vec4 crust : source_color = vec4(0.16, 0.05, 0.03, 1.0);
void fragment() {
	// UV.y runs along the river; COLOR.r is how steep it is (lavafalls run faster and hotter).
	float speed = mix(0.06, 0.5, COLOR.r);
	vec2 uv = vec2(UV.x * 0.6, UV.y * 0.09 - TIME * speed);
	float n = texture(flow_noise, uv).r;
	float n2 = texture(flow_noise, uv * 2.3 + vec2(0.37, TIME * 0.03)).r;
	float c = smoothstep(0.52, 0.68, n * 0.7 + n2 * 0.45) * (1.0 - COLOR.r * 0.7);
	float pulse = 0.85 + 0.15 * sin(TIME * 1.7 + UV.y * 0.4);
	vec3 molten = mix(hot.rgb, core.rgb, smoothstep(0.35, 0.1, n2)) * 2.2 * pulse;
	ALBEDO = mix(molten, crust.rgb, c);
}
"""

func _build_lava() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 96
	var half := RIVER_HALF + 0.9
	var rows: Array = []
	var travelled := 0.0
	var previous := Vector3.ZERO
	for i in range(steps + 1):
		var x := lerpf(-HALF, HALF, float(i) / steps)
		var z := river_z(x)
		var bottom := ground_height(x, z)
		var y := maxf(LAVA_Y, bottom + 0.6)
		var centre := Vector3(x, y, z)
		if i > 0:
			travelled += centre.distance_to(previous)
		previous = centre
		var steep := clampf((y - LAVA_Y) * 0.08 + slope_at(x, z) * 0.6, 0.0, 1.0)
		var row: Array = []
		for side: float in [-1.0, 1.0]:
			row.append([Vector3(x, y, z + side * half), Vector2(0.5 + side * 0.5, travelled), steep])
		rows.append(row)
	for i in range(steps):
		var a: Array = rows[i][0]
		var b: Array = rows[i][1]
		var c: Array = rows[i + 1][0]
		var d: Array = rows[i + 1][1]
		for vertex: Array in [a, c, b, b, c, d]:
			tool.set_color(Color(float(vertex[2]), 0, 0))
			tool.set_uv(vertex[1])
			tool.add_vertex(vertex[0])
	var shader := Shader.new()
	shader.code = LAVA_SHADER
	var material := ShaderMaterial.new()
	material.shader = shader
	var flow := NoiseTexture2D.new()
	flow.seamless = true
	flow.width = 256
	flow.height = 256
	var noise := FastNoiseLite.new()
	noise.seed = world_seed + 77
	noise.frequency = 0.03
	noise.fractal_octaves = 3
	flow.noise = noise
	material.set_shader_parameter("flow_noise", flow)
	var lava := MeshInstance3D.new()
	lava.name = "LavaRiver"
	lava.mesh = tool.commit()
	lava.material_override = material
	lava.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lava)
	# Glow from the river lights the banks and the fighters crossing it.
	var x := -30.0
	while x <= 30.0:
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.45, 0.15)
		light.light_energy = 2.6
		light.omni_range = 11.0
		light.light_volumetric_fog_energy = 1.5
		add_child(light)
		light.position = Vector3(x, LAVA_Y + 1.6, river_z(x))
		x += 10.0
	for end: float in [-1.0, 1.0]:  # the lavafalls
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.5, 0.2)
		light.light_energy = 4.0
		light.omni_range = 18.0
		add_child(light)
		var lx := end * 36.0
		light.position = Vector3(lx, ground_height(lx, river_z(lx)) + 3.0, river_z(lx))
	var zone := LavaZone.new()
	zone.name = "LavaZone"
	zone.river = river_z
	zone.half_width = RIVER_HALF
	zone.surface_y = LAVA_Y
	zone.reach = BOUNDARY_RADIUS + 1.0
	for bridge_x in BRIDGES:
		var axis := _bridge_axis(bridge_x)
		zone.bridges.append(Vector4(bridge_x, river_z(bridge_x), axis.x, axis.y))
	zone.bridge_half_length = RIVER_HALF + 2.5
	zone.bridge_half_width = 1.9
	add_child(zone)

## Direction a bridge's deck runs at x: straight across the river (along its normal).
static func _bridge_axis(x: float) -> Vector2:
	var tangent := Vector2(1.0, 0.075 * 5.5 * cos(x * 0.075 + 0.6)).normalized()
	return Vector2(-tangent.y, tangent.x)

func _build_crossings() -> void:
	for x in BRIDGES:
		var z := river_z(x)
		var axis := _bridge_axis(x)
		var yaw := atan2(axis.x, axis.y)
		var root := Node3D.new()
		root.name = "Bridge%d" % BRIDGES.find(x)
		_static_root.add_child(root)
		root.position = Vector3(x, 0.0, z)
		root.rotation.y = yaw
		var top := maxf(ground_height(x, z + 5.0), ground_height(x, z - 5.0)) + 0.05
		var length := RIVER_HALF * 2.0 + 5.0
		# Deck of fitted basalt slabs on two thick piers, with low walls.
		_block(root, Vector3(0, top - 0.3, 0), Vector3(3.6, 0.6, length), _basalt)
		for side: float in [-1.0, 1.0]:
			_block(root, Vector3(side * 1.65, top + 0.4, 0), Vector3(0.35, 0.8, length - 1.0), _obsidian)
			_block(root, Vector3(side * 1.65, top + 0.84, 0), Vector3(0.5, 0.1, length - 0.8), _bronze, Vector3.ZERO, false)
			_block(root, Vector3(0, (top - 0.6 + CHANNEL_Y) * 0.5, side * (RIVER_HALF + 0.4)), Vector3(3.2, top - 0.6 - CHANNEL_Y + 0.4, 1.2), _basalt)
		for k in range(5):
			_block(root, Vector3(0, top + 0.01, -length * 0.4 + k * length * 0.2), Vector3(3.3, 0.04, 0.12), _ash, Vector3.ZERO, false)
	# Stepping stones: hex columns standing up out of the lava.
	var stones := 4
	for i in range(stones):
		var t := (float(i) + 0.5) / stones
		var z := river_z(STONES_X) + lerpf(-RIVER_HALF - 0.2, RIVER_HALF + 0.2, t)
		var x := STONES_X + sin(i * 2.1) * 0.5
		_column(_static_root, Vector3(x, CHANNEL_Y - 0.2, z), 0.75, 0.2 - CHANNEL_Y + 0.25 + (i % 2) * 0.15, _basalt, _ash)

# --- Basalt columns ---------------------------------------------------------------------

func _clear_of_features(x: float, z: float, margin: float) -> bool:
	if near_river(x, z, 2.5 + margin):
		return false
	for shrine in SHRINES:
		if Vector2(x - shrine.x, z - shrine.y).length() < 7.0 + margin:
			return false
	for spawn_z: float in [SPAWN_Z, -SPAWN_Z]:
		if Vector2(x, z - spawn_z).length() < 6.0 + margin:
			return false
	return Vector2(x, z).length() < FLOOR_RADIUS - 2.0 - margin

func _build_columns() -> void:
	var clusters := 0
	var attempts := 0
	var centres: Array[Vector2] = []
	while clusters < 9 and attempts < 400:
		attempts += 1
		var angle := _rng.randf() * TAU
		var radius := _rng.randf_range(7.0, FLOOR_RADIUS - 4.0)
		var c := Vector2(cos(angle), sin(angle)) * radius
		if not _clear_of_features(c.x, c.y, 2.0):
			continue
		var crowded := false
		for other in centres:
			if other.distance_to(c) < 9.0:
				crowded = true
		if crowded:
			continue
		centres.append(c)
		clusters += 1
		var count := _rng.randi_range(4, 8)
		var tall := _rng.randf_range(2.5, 6.5)
		for k in range(count):
			var offset := Vector2(_rng.randf_range(-2.4, 2.4), _rng.randf_range(-2.4, 2.4)) * (0.4 if k == 0 else 1.0)
			var spot := c + offset
			var height := tall * (1.0 if k == 0 else _rng.randf_range(0.25, 0.85))
			var r := _rng.randf_range(0.6, 1.05)
			var ground := ground_height(spot.x, spot.y) - 0.3
			_column(_static_root, Vector3(spot.x, ground, spot.y), r, height + 0.3, _basalt, _ash)
	# A few toppled columns lying across the floor.
	for i in range(5):
		var angle := _rng.randf() * TAU
		var radius := _rng.randf_range(8.0, FLOOR_RADIUS - 5.0)
		var spot := Vector2(cos(angle), sin(angle)) * radius
		if not _clear_of_features(spot.x, spot.y, 1.5):
			continue
		var length := _rng.randf_range(3.0, 5.0)
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.7
		mesh.bottom_radius = 0.7
		mesh.height = length
		mesh.radial_segments = 6
		mesh.material = _basalt
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var cylinder := CylinderShape3D.new()
		cylinder.radius = 0.7
		cylinder.height = length
		shape.shape = cylinder
		body.add_child(shape)
		var visual := MeshInstance3D.new()
		visual.mesh = mesh
		body.add_child(visual)
		_static_root.add_child(body)
		body.position = Vector3(spot.x, ground_height(spot.x, spot.y) + 0.45, spot.y)
		body.rotation = Vector3(PI * 0.5, _rng.randf() * TAU, 0.0)

# --- Fire shrines -----------------------------------------------------------------------

func _build_shrines() -> void:
	for shrine in SHRINES:
		var root := Node3D.new()
		root.name = "FireShrine%d" % SHRINES.find(shrine)
		_static_root.add_child(root)
		var low := INF
		for offset: Vector2 in [Vector2.ZERO, Vector2(4, 0), Vector2(-4, 0), Vector2(0, 4), Vector2(0, -4)]:
			low = minf(low, ground_height(shrine.x + offset.x, shrine.y + offset.y))
		root.position = Vector3(shrine.x, low - 0.1, shrine.y)
		root.rotation.y = shrine.z
		# Stepped obsidian platform.
		_block(root, Vector3(0, 0.3, 0), Vector3(9.0, 0.6, 9.0), _obsidian)
		_block(root, Vector3(0, 0.75, 0), Vector3(6.5, 0.3, 6.5), _basalt)
		for side: float in [-1.0, 1.0]:  # bronze edge trim
			_block(root, Vector3(0, 0.92, side * 3.25), Vector3(6.6, 0.08, 0.14), _bronze, Vector3.ZERO, false)
			_block(root, Vector3(side * 3.25, 0.92, 0), Vector3(0.14, 0.08, 6.6), _bronze, Vector3.ZERO, false)
		# A fire bowl on a plinth in the middle.
		_block(root, Vector3(0, 1.5, 0), Vector3(1.2, 1.2, 1.2), _obsidian)
		_fire_bowl(root, Vector3(0, 2.1, 0), 1.0)
		# Four obelisks, one snapped, each with a flame at its top.
		var corners := [Vector2(-3.6, -3.6), Vector2(3.6, -3.6), Vector2(-3.6, 3.6), Vector2(3.6, 3.6)]
		for i in range(corners.size()):
			var corner: Vector2 = corners[i]
			var height := 2.6 if i == 2 else 5.5
			_block(root, Vector3(corner.x, 0.6 + height * 0.5, corner.y), Vector3(1.0, height, 1.0), _obsidian)
			_block(root, Vector3(corner.x, 0.6 + height + 0.1, corner.y), Vector3(1.3, 0.2, 1.3), _bronze, Vector3.ZERO, false)
			if i != 2:
				_fire_bowl(root, Vector3(corner.x, 0.6 + height + 0.2, corner.y), 0.55)
			else:  # the broken top lying beside it
				_block(root, Vector3(corner.x + 1.6, 0.9, corner.y + 0.6), Vector3(2.6, 0.9, 0.9), _obsidian, Vector3(0, 0.6, 0.1))
		# A low wall along the back for cover.
		_block(root, Vector3(0, 1.4, 4.0), Vector3(5.0, 1.6, 0.7), _obsidian)

func _fire_bowl(parent: Node3D, base: Vector3, scale: float) -> void:
	var bowl := CylinderMesh.new()
	bowl.top_radius = 0.6 * scale
	bowl.bottom_radius = 0.35 * scale
	bowl.height = 0.35 * scale
	bowl.radial_segments = 8
	bowl.material = _bronze
	var visual := MeshInstance3D.new()
	visual.mesh = bowl
	parent.add_child(visual)
	visual.position = base + Vector3(0, 0.17 * scale, 0)
	for k in range(3):
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = (0.3 - k * 0.06) * scale
		cone.height = (1.0 - k * 0.2) * scale
		cone.radial_segments = 6
		cone.material = _flame
		var tongue := MeshInstance3D.new()
		tongue.mesh = cone
		parent.add_child(tongue)
		tongue.position = base + Vector3((k - 1) * 0.17 * scale, (0.75 - k * 0.06) * scale, (k % 2) * 0.12 * scale)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.2)
	light.light_energy = 2.0 * scale + 0.6
	light.omni_range = 7.0 + 4.0 * scale
	parent.add_child(light)
	light.position = base + Vector3(0, 1.0 * scale, 0)
	var embers := _particles(36, 1.6, Vector3(0.3, 0.1, 0.3) * scale, Vector3(0, 2.5, 0), Color(1.0, 0.6, 0.2), 0.06, true)
	parent.add_child(embers)
	embers.position = base + Vector3(0, 0.6 * scale, 0)

# --- Glowing cracks ---------------------------------------------------------------------

func _build_cracks() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var made := 0
	var attempts := 0
	while made < 46 and attempts < 600:
		attempts += 1
		var angle := _rng.randf() * TAU
		var radius := sqrt(_rng.randf()) * (FLOOR_RADIUS - 2.0)
		var p := Vector2(cos(angle), sin(angle)) * radius
		# More cracks near the river, branching away from it.
		var to_river := absf(p.y - river_z(p.x))
		if to_river < RIVER_HALF + 0.8 or (to_river > 10.0 and _rng.randf() < 0.55):
			continue
		made += 1
		var heading := _rng.randf() * TAU
		var width := _rng.randf_range(0.08, 0.2)
		var segments := _rng.randi_range(3, 7)
		for s in range(segments):
			heading += _rng.randf_range(-0.7, 0.7)
			var length := _rng.randf_range(0.6, 1.6)
			var q := p + Vector2(cos(heading), sin(heading)) * length
			if near_river(q.x, q.y, 0.6):
				break
			var side := Vector2(-sin(heading), cos(heading)) * width * (1.0 - float(s) / segments * 0.6)
			var corners := [p - side, p + side, q + side * 0.6, q - side * 0.6]
			var verts: Array[Vector3] = []
			for corner: Vector2 in corners:
				verts.append(Vector3(corner.x, ground_height(corner.x, corner.y) + 0.035, corner.y))
			for index: int in [0, 1, 2, 0, 2, 3]:
				tool.set_normal(Vector3.UP)
				tool.add_vertex(verts[index])
			p = q
	var cracks := MeshInstance3D.new()
	cracks.name = "LavaCracks"
	cracks.mesh = tool.commit()
	cracks.material_override = _glow_material(Color(1.0, 0.35, 0.06), 2.2)
	cracks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cracks)

# --- Atmosphere -------------------------------------------------------------------------

func _build_atmosphere() -> void:
	# Embers rising off the lava along its whole length.
	var x := -28.0
	while x <= 28.0:
		var embers := _particles(40, 3.5, Vector3(3.5, 0.2, RIVER_HALF), Vector3(0, 1.6, 0), Color(1.0, 0.55, 0.15, 1.0), 0.09, true)
		embers.name = "Embers"
		add_child(embers)
		embers.position = Vector3(x, LAVA_Y + 0.2, river_z(x))
		x += 8.0
	# Ash drifting down over the whole crater.
	var ash := _particles(260, 14.0, Vector3(30, 2, 30), Vector3(0.4, -0.7, 0.2), Color(0.55, 0.52, 0.5, 0.8), 0.09, false)
	ash.name = "Ash"
	add_child(ash)
	ash.position = Vector3(0, 14, 0)
	# Smoke columns from vents high on the rim.
	for i in range(4):
		var angle := TAU * (i + 0.3) / 4.0
		var spot := Vector2(cos(angle), sin(angle)) * 38.0
		var smoke := _particles(30, 9.0, Vector3(2.0, 0.5, 2.0), Vector3(0.6, 3.0, 0.0), Color(0.12, 0.1, 0.1, 0.55), 6.0, false)
		smoke.name = "Smoke"
		add_child(smoke)
		smoke.position = Vector3(spot.x, ground_height(spot.x, spot.y) + 1.0, spot.y)
		var vent := _particles(20, 1.4, Vector3(1.0, 0.2, 1.0), Vector3(0, 3.0, 0), Color(1.0, 0.5, 0.15, 1.0), 0.15, true)
		add_child(vent)
		vent.position = smoke.position
