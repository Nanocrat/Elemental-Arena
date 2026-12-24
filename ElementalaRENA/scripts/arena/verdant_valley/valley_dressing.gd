class_name ValleyDressing
extends Node3D
## Set dressing that makes the Valley feel lived in, plus some new terrain to fight around:
## - Ruins of the castle's old outer works scattered over the meadow (a broken arch, wall
##   stubs, a ring of pillars): solid cover and wall-run faces.
## - An arched stone bridge across the lake, so non-Water fighters can cross without wading.
## - A waterfall cascading down the west cliff into the lake, with mist at its foot.
## - Life: a flock of birds circling overhead, leaves drifting from the broadleaf trees and
##   pollen floating over the meadow.

## Ruin sites: (x, z, yaw, kind). Trees, rocks and bushes keep clear of these.
const RUINS: Array = [
	[14.0, 4.0, 0.4, &"arch"],
	[-12.0, -10.0, -0.3, &"wall"],
	[-4.0, 7.0, 0.0, &"circle"],
	[19.0, 31.0, 1.1, &"wall"],
	[-20.0, 30.0, 0.8, &"arch"],
]
const RUIN_RADIUS: float = 6.0
## Story scenes built from the autumn set: (x, z, clear radius). Trees and rocks keep clear of these.
const SCENES: Array = [
	[-16.0, -19.0, 6.5],  # the besiegers' abandoned supply camp before the castle
	[-17.5, 15.0, 4.5],   # a lakeside landing by the bridge
	[30.0, 4.0, 7.5],     # an ancient standing-stone circle around the Earth shrine
	[19.5, -38.0, 4.0],   # the garrison's stockpile against the castle's east wall
	[-6.5, -14.5, 3.0],   # a cache looted beside the ruined wall
	[27.0, 25.5, 3.0],    # oil barrels left as offerings at the Fire shrine
	[13.0, 27.0, 3.5],    # a waystation on the south road into the valley
	[-30.0, 23.0, 3.0],   # fishermen's barrels on the south-west shore
	[0.0, 44.0, 7.0],     # the giant guardian statue at the south end, watching the castle
]
## The bridge runs east-west across the lake at this z, between these x values.
const BRIDGE_Z: float = 8.0
const BRIDGE_X: Vector2 = Vector2(-47.0, -13.0)
const BRIDGE_WIDTH: float = 4.2
const WATERFALL_Z: float = -6.0

var _valley: ValleyBuilder
var _birds: MultiMesh
var _bird_data: Array[Vector4] = []  # orbit radius, speed, height, phase
var _time: float = 0.0

## True when x/z is on a ruin site or the bridge (keeps trees and rocks off them).
static func covers(x: float, z: float, margin: float = 0.0) -> bool:
	for ruin in RUINS:
		if Vector2(x - float(ruin[0]), z - float(ruin[1])).length() < RUIN_RADIUS + margin:
			return true
	for scene in SCENES:
		if Vector2(x - float(scene[0]), z - float(scene[1])).length() < float(scene[2]) + margin:
			return true
	return absf(z - BRIDGE_Z) < BRIDGE_WIDTH * 0.5 + margin and x > BRIDGE_X.x - margin and x < BRIDGE_X.y + margin

func build(valley: ValleyBuilder, static_root: Node3D, _detail: Texture2D, leaf_spots: PackedVector3Array) -> void:
	_valley = valley
	name = "Dressing"
	for ruin in RUINS:
		_build_ruin(static_root, Vector2(float(ruin[0]), float(ruin[1])), float(ruin[2]), ruin[3])
	_build_bridge(static_root)
	_build_scenes(static_root)
	_build_waterfall()
	_build_birds()
	_build_leaves(leaf_spots)
	_build_pollen()

func _process(delta: float) -> void:
	_time += delta
	if _birds == null:
		return
	for i in range(_bird_data.size()):
		var data := _bird_data[i]
		var angle := data.w + _time * data.y
		var at := Vector3(cos(angle) * data.x, data.z + sin(_time * 0.4 + data.w * 3.0) * 1.5, sin(angle) * data.x - 6.0)
		var tangent := Vector3(-sin(angle), 0.0, cos(angle)) * signf(data.y)
		var facing := Basis.looking_at(tangent, Vector3.UP).rotated(tangent.normalized(), -0.25 * signf(data.y))
		_birds.set_instance_transform(i, Transform3D(facing, at))

# --- Ruins ------------------------------------------------------------------------------

func _build_ruin(static_root: Node3D, spot: Vector2, yaw: float, kind: StringName) -> void:
	var root := Node3D.new()
	root.name = "RuinSite_%s_%d" % [kind, static_root.get_child_count()]
	static_root.add_child(root)
	# Sit on the lowest point under the site so nothing floats.
	var low := INF
	for offset: Vector2 in [Vector2.ZERO, Vector2(4, 0), Vector2(-4, 0), Vector2(0, 4), Vector2(0, -4)]:
		low = minf(low, _valley.ground_height(spot.x + offset.x, spot.y + offset.y))
	root.position = Vector3(spot.x, low - 0.15, spot.y)
	root.rotation.y = yaw
	match kind:
		&"arch":
			CastleBuilder.place("Ruin_Arch", root, Vector3.ZERO)
		&"wall":
			CastleBuilder.place("Ruin_Wall", root, Vector3.ZERO)
		_:
			_ruin_circle(root, spot)

## A cobbled round platform ringed by pillars of different heights, two of them toppled beside it.
func _ruin_circle(root: Node3D, spot: Vector2) -> void:
	CastleBuilder.place("Ruin_Dais", root, Vector3.ZERO)
	# Two solid cylinders, one per tier (0.3 m each), so fighters step up them and never sink in.
	var dais := StaticBody3D.new()
	dais.name = "DaisCollision"
	root.add_child(dais)
	for tier: Vector2 in [Vector2(5.3, 0.15), Vector2(5.0, 0.45)]:
		var shape := CylinderShape3D.new()
		shape.radius = tier.x
		shape.height = 0.3
		var collider := CollisionShape3D.new()
		collider.shape = shape
		collider.position.y = tier.y
		dais.add_child(collider)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(spot.x * 13.0 + spot.y * 7.0)
	var standing: Array[String] = ["Ruin_Pillar_Tall", "Ruin_Pillar_Broken", "Ruin_Pillar_Short"]
	for i in range(7):
		var angle := TAU * i / 7.0
		var at := Vector3(cos(angle) * 4.0, 0.6, sin(angle) * 4.0)
		if i == 2 or i == 5:
			# Lying along the platform's edge, inside the site's clear radius so trees keep off it.
			CastleBuilder.place("Ruin_Column_Fallen", root, Vector3(cos(angle), 0.0, sin(angle)) * 5.9, angle + PI * 0.5)
			continue
		CastleBuilder.place(standing[rng.randi() % standing.size()], root, at, -angle)

# --- Story scenes -----------------------------------------------------------------------

## Places one autumn-set model on the ground (solid unless `collide` is false); `tilt` tips it over.
func _prop(parent: Node3D, kind: String, x: float, z: float, yaw: float, scale: float = 1.0, collide: bool = true,
		tilt: Vector3 = Vector3.ZERO, lift: float = 0.0) -> Node3D:
	var at := Vector3(x, _valley.ground_height(x, z) - 0.05 + lift, z)
	if _valley.model(kind) == null:  # textured pieces (rocks, reeds, statue) live in the castle kit
		var piece := CastleBuilder.place(kind, parent, at, yaw, scale)
		piece.rotation = Vector3(tilt.x, yaw, tilt.z)
		return piece
	var node: Node3D = StaticBody3D.new() if collide else Node3D.new()
	if collide:
		var shape := CollisionShape3D.new()
		shape.shape = _valley.model_shape(kind)
		node.add_child(shape)
	var visual := MeshInstance3D.new()
	visual.mesh = _valley.model(kind)
	node.add_child(visual)
	node.name = kind
	parent.add_child(node)
	node.position = at
	node.rotation = Vector3(tilt.x, yaw, tilt.z)
	node.scale = Vector3.ONE * scale
	return node

## A lantern post; lit ones get a warm light at the lantern. Posts don't collide (players pass under the arm).
func _lantern(parent: Node3D, x: float, z: float, yaw: float, lit: bool = true) -> void:
	var post := _prop(parent, "Lantern_Post", x, z, yaw, 1.0, false)
	if lit:
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.62, 0.3)
		light.light_energy = 1.6
		light.omni_range = 7.0
		light.position = Vector3(1.0, 2.55, 0.0)
		post.add_child(light)

## World position `distance` along a ruin's long (local x) axis from its centre.
static func _along(ruin: Array, distance: float, side: float = 0.0) -> Vector2:
	var yaw := float(ruin[2])
	return Vector2(float(ruin[0]), float(ruin[1])) + Vector2(cos(yaw), -sin(yaw)) * distance + Vector2(sin(yaw), cos(yaw)) * side

## Small scenes that hint at the valley's history instead of scattering props at random:
## an army once laid siege to the castle and left its camp behind, a ferry landing served the lake,
## the ruined outer works were a colonnade, and Earth benders raised a stone circle on the hill.
func _build_scenes(static_root: Node3D) -> void:
	var root := Node3D.new()
	root.name = "Scenes"
	static_root.add_child(root)
	# Abandoned siege camp: a cart left mid-unload, stacked supplies, a barrel rolled away downhill.
	_prop(root, "Cart", -13.8, -17.2, 0.6, 1.0, true, Vector3(0, 0, 0.06))
	_prop(root, "Crate_Stack", -18.6, -20.6, 0.3)
	_prop(root, "Crate", -16.6, -22.8, 1.1)
	_prop(root, "Barrel", -15.4, -21.4, 0.0)
	_prop(root, "Barrel", -16.3, -21.0, 0.7, 0.95)
	_prop(root, "Barrel", -11.6, -20.6, 0.4, 1.0, true, Vector3(PI * 0.5, 0, 0), 0.45)
	_prop(root, "Crate_Broken", -19.4, -16.6, 2.0)
	_lantern(root, -20.6, -22.4, 0.5)
	# The castle road: gate lamps either side of the approach, one knocked flat.
	_lantern(root, -6.5, -24.5, PI)
	_prop(root, "Lantern_Post", 6.8, -23.2, 0.3, 1.0, false, Vector3(0, 0, -PI * 0.5), 0.12)
	# Lakeside landing: cargo waiting by the water, a broken crate washed up on the shore,
	# and lamps lighting the bridge for night crossings.
	_prop(root, "Crate", -16.6, 14.0, 0.2)
	_prop(root, "Barrel", -15.9, 15.9, 0.0)
	_prop(root, "Barrel", -17.0, 16.6, 1.3, 0.9)
	_prop(root, "Crate_Broken", -20.6, 15.6, 0.8, 1.0, true, Vector3(0.22, 0, 0.1), -0.15)
	_lantern(root, -11.8, BRIDGE_Z + 3.0, PI * 0.5)
	_lantern(root, -11.8, BRIDGE_Z - 3.0, PI * 0.5, false)
	# The ruined arches were once a colonnade: more snapped pillars continue their line,
	# with paving slabs between.
	for ruin in RUINS:
		if ruin[3] != &"arch":
			continue
		for distance: float in [-6.4, 6.6]:
			var spot := _along(ruin, distance)
			var column := "Ruin_Column" if distance > 0.0 else "Ruin_Column_Broken"
			CastleBuilder.place(column, root, Vector3(spot.x, _valley.ground_height(spot.x, spot.y) - 0.1, spot.y), float(ruin[2]) + distance)
		var paving := _along(ruin, 0.5, 3.4)
		_prop(root, "Stone_Slab", paving.x, paving.y, float(ruin[2]) + 0.15, 0.9)
	# Stone circle around the Earth shrine: seven stones facing in, one fallen.
	var circle := Vector2(float(SCENES[2][0]), float(SCENES[2][1]))
	for i in range(7):
		var angle := TAU * i / 7.0 + 0.3
		var spot := circle + Vector2(cos(angle), sin(angle)) * 5.6
		if i == 4:
			_prop(root, "Standing_Stone", spot.x, spot.y, -angle, 1.1, true, Vector3(PI * 0.5, 0, 0), 0.35)
			continue
		_prop(root, "Standing_Stone", spot.x, spot.y, -angle + PI * 0.5, 1.0 + 0.08 * (i % 3))
	_build_supplies(root)
	_build_statue(root)
	_build_reeds(root)

## A 17 m hooded guardian at the south end of the valley, sword planted, facing the castle across
## the meadow, so the main road runs from its feet to the castle gate.
func _build_statue(root: Node3D) -> void:
	var spot := Vector2(float(SCENES[8][0]), float(SCENES[8][1]))
	var low := INF
	for offset: Vector2 in [Vector2(-4, -4), Vector2(4, -4), Vector2(-4, 4), Vector2(4, 4), Vector2.ZERO]:
		low = minf(low, _valley.ground_height(spot.x + offset.x, spot.y + offset.y))
	CastleBuilder.place("Giant_Statue", root, Vector3(spot.x, low - 0.3, spot.y), PI)

## Clumps of reeds around the lake shore, left out where the bridge and landing meet the water.
func _build_reeds(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 91
	for i in range(26):
		var angle := TAU * i / 26.0 + rng.randf_range(-0.08, 0.08)
		var reach := rng.randf_range(1.02, 1.12)
		var x := _valley.lake_center.x + cos(angle) * _valley.lake_radii.x * reach
		var z := _valley.lake_center.y + sin(angle) * _valley.lake_radii.y * reach
		if covers(x, z, 1.5) or rng.randf() < 0.25:
			continue
		for k in range(rng.randi_range(1, 3)):
			_prop(root, "Reeds", x + rng.randf_range(-1.2, 1.2), z + rng.randf_range(-1.2, 1.2), rng.randf() * TAU, rng.randf_range(0.8, 1.2), false)

## Crates and barrels, each pile placed where someone had a reason to leave it.
func _build_supplies(root: Node3D) -> void:
	# Garrison stockpile: neat stacks against the castle wall, a barrel rack.
	_prop(root, "Crate_Stack", 18.8, -36.4, PI * 0.5)
	_prop(root, "Crate_Stack", 18.8, -39.6, PI * 0.5 + 0.1)
	_prop(root, "Crate", 20.6, -37.9, 0.3)
	for z: float in [-35.2, -36.2, -40.8]:
		_prop(root, "Barrel", 20.9, z, z)
	# Looted cache: crates smashed open, a barrel kicked over and rolled away.
	_prop(root, "Crate_Broken", -6.0, -13.6, 0.9)
	_prop(root, "Crate_Broken", -7.6, -15.2, 2.6)
	_prop(root, "Crate", -5.2, -15.6, 0.5, 1.0, true, Vector3(0.0, 0.0, 0.35), 0.1)
	_prop(root, "Barrel", -4.4, -12.8, 1.1, 1.0, true, Vector3(PI * 0.5, 0.0, 0.0), 0.45)
	# Fire shrine offerings: oil barrels in a neat row, one crate of tinder.
	for x: float in [26.0, 27.0, 28.0]:
		_prop(root, "Barrel", x, 26.4, x)
	_prop(root, "Crate", 27.2, 24.6, 0.2, 0.8)
	# Waystation on the south road: stacked goods under a lamp, a barrel to sit on.
	_prop(root, "Crate_Stack", 12.4, 28.0, 0.4)
	_prop(root, "Barrel", 14.2, 26.6, 0.0)
	_prop(root, "Crate", 13.8, 28.9, 1.2, 0.85)
	_lantern(root, 11.2, 25.6, -0.6)
	# Fishermen's barrels on the shore, one rolled onto its side.
	_prop(root, "Barrel", -30.6, 23.4, 0.0)
	_prop(root, "Barrel", -29.6, 23.8, 0.8, 0.9)
	_prop(root, "Crate", -29.9, 22.4, 0.6, 0.9)
	_prop(root, "Barrel", -31.5, 21.0, 0.4, 0.9, false, Vector3(PI * 0.5, 0.0, 0.3), 0.1)

# --- Bridge -----------------------------------------------------------------------------

## The gothic lake bridge from the castle kit (34 m, 2 m hump), set on the two shores and tilted
## to match them if one bank is higher.
func _build_bridge(static_root: Node3D) -> void:
	var root := Node3D.new()
	root.name = "LakeBridge"
	static_root.add_child(root)
	var ends := Vector2(_valley.ground_height(BRIDGE_X.x, BRIDGE_Z), _valley.ground_height(BRIDGE_X.y, BRIDGE_Z)) + Vector2(0.05, 0.05)
	var span := BRIDGE_X.y - BRIDGE_X.x
	var bridge := CastleBuilder.place("Lake_Bridge", root, Vector3((BRIDGE_X.x + BRIDGE_X.y) * 0.5, (ends.x + ends.y) * 0.5, BRIDGE_Z))
	bridge.rotation.z = atan2(ends.y - ends.x, span)

# --- Waterfall --------------------------------------------------------------------------

const WATERFALL_SHADER: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;
uniform vec4 deep : source_color = vec4(0.22, 0.5, 0.75, 1.0);
uniform vec4 foam : source_color = vec4(0.88, 0.95, 1.0, 1.0);
uniform sampler2D streaks : filter_linear_mipmap, repeat_enable;
void fragment() {
	// UV.y runs down the fall; COLOR.r is how steep it is there (steeper = whiter, faster).
	float speed = mix(0.35, 1.4, COLOR.r);
	float s = texture(streaks, vec2(UV.x * 1.5, UV.y * 0.08 - TIME * speed)).r;
	float s2 = texture(streaks, vec2(UV.x * 2.7 + 0.3, UV.y * 0.15 - TIME * speed * 1.6)).r;
	float white = smoothstep(0.45, 0.7, s * 0.6 + s2 * 0.5 + COLOR.r * 0.35);
	float edge = smoothstep(0.0, 0.12, UV.x) * smoothstep(1.0, 0.88, UV.x);
	ALBEDO = mix(deep.rgb, foam.rgb, white);
	ALPHA = mix(0.6, 0.95, white) * edge;
}
"""

func _build_waterfall() -> void:
	var start_x := -70.0
	var end_x := _valley.lake_center.x - _valley.lake_radii.x * sqrt(1.0 - pow((WATERFALL_Z - _valley.lake_center.y) / _valley.lake_radii.y, 2.0)) + 2.0
	var half_width := 2.4
	var steps := 60
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows: Array = []
	var travelled := 0.0
	var previous := Vector3.ZERO
	for i in range(steps + 1):
		var t := float(i) / steps
		var x := lerpf(start_x, end_x, t)
		var row: Array = []
		var centre := Vector3(x, maxf(_valley.ground_height(x, WATERFALL_Z), _valley.water_level) + 0.18, WATERFALL_Z)
		if i > 0:
			travelled += centre.distance_to(previous)
		previous = centre
		var steep := clampf(_valley.slope_at(x, WATERFALL_Z) * 1.2, 0.0, 1.0)
		for side: float in [-1.0, 1.0]:
			var z := WATERFALL_Z + side * half_width * (0.85 + 0.15 * sin(x * 0.7))
			var y := maxf(_valley.ground_height(x, z), _valley.water_level) + 0.18
			row.append([Vector3(x, y, z), Vector2(0.5 + side * 0.5, travelled), steep])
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
	var material := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = WATERFALL_SHADER
	material.shader = shader
	var streaks := NoiseTexture2D.new()
	streaks.seamless = true
	var noise := FastNoiseLite.new()
	noise.frequency = 0.035
	streaks.noise = noise
	streaks.width = 128
	streaks.height = 512
	material.set_shader_parameter("streaks", streaks)
	var fall := MeshInstance3D.new()
	fall.name = "Waterfall"
	fall.mesh = tool.commit()
	fall.material_override = material
	fall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fall)
	# Mist where it meets the lake, and spray where it pours off the steepest drop.
	var foot := Vector3(end_x - 3.0, _valley.water_level + 0.3, WATERFALL_Z)
	add_child(_mist(foot, 1.0))
	var steepest := start_x
	var best := 0.0
	for i in range(steps):
		var x := lerpf(start_x, end_x, float(i) / steps)
		var slope := _valley.slope_at(x, WATERFALL_Z)
		if slope > best:
			best = slope
			steepest = x
	var drop_x := steepest + 3.0
	add_child(_mist(Vector3(drop_x, _valley.ground_height(drop_x, WATERFALL_Z) + 0.5, WATERFALL_Z), 0.6))

func _mist(at: Vector3, strength: float) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.name = "Mist"
	particles.amount = int(40 * strength)
	particles.lifetime = 2.4
	particles.preprocess = 2.0
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(1.5, 0.3, 2.2)
	process.direction = Vector3(0, 1, 0)
	process.spread = 60.0
	process.initial_velocity_min = 0.6
	process.initial_velocity_max = 1.6
	process.gravity = Vector3(0, -0.4, 0)
	process.scale_min = 0.8
	process.scale_max = 1.8
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.0))
	fade.add_point(0.25, Color(1, 1, 1, 0.45))
	fade.set_color(fade.get_point_count() - 1, Color(1, 1, 1, 0.0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	process.color_ramp = ramp
	particles.process_material = process
	var puff := QuadMesh.new()
	puff.size = Vector2(1.6, 1.6)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = _soft_dot()
	puff.material = material
	particles.draw_pass_1 = puff
	particles.position = at
	particles.visibility_aabb = AABB(Vector3(-6, -2, -6), Vector3(12, 8, 12))
	return particles

func _soft_dot() -> GradientTexture2D:
	var dot := GradientTexture2D.new()
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.set_color(1, Color(1, 1, 1, 0))
	dot.gradient = gradient
	dot.width = 32
	dot.height = 32
	return dot

# --- Life -------------------------------------------------------------------------------

const BIRD_SHADER: String = """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec4 colour : source_color = vec4(0.12, 0.12, 0.16, 1.0);
void vertex() {
	// Wings flap: tips swing up and down, each bird on its own beat.
	float beat = sin(TIME * 7.0 + INSTANCE_CUSTOM.x * 6.283);
	VERTEX.y += abs(VERTEX.x) * beat * 0.7;
}
void fragment() {
	ALBEDO = colour.rgb;
}
"""

func _build_birds() -> void:
	var mesh := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	# A body sliver and two swept wings (the bird flies toward -Z).
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(0, 0, -0.35), Vector3(0.06, 0, 0.25), Vector3(-0.06, 0, 0.25),
		Vector3(0, 0, -0.1), Vector3(0.75, 0, 0.18), Vector3(0, 0, 0.12),
		Vector3(0, 0, -0.1), Vector3(0, 0, 0.12), Vector3(-0.75, 0, 0.18),
	])
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = BIRD_SHADER
	material.shader = shader
	mesh.surface_set_material(0, material)
	_birds = MultiMesh.new()
	_birds.transform_format = MultiMesh.TRANSFORM_3D
	_birds.use_custom_data = true
	_birds.mesh = mesh
	var count := 14
	_birds.instance_count = count
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	for i in range(count):
		var flock_b := i >= 9  # a second, smaller flock circling the other way
		var radius := rng.randf_range(16.0, 22.0) if not flock_b else rng.randf_range(30.0, 36.0)
		var speed := rng.randf_range(0.16, 0.2) * (-1.0 if flock_b else 1.0)
		var height := rng.randf_range(26.0, 32.0) if not flock_b else rng.randf_range(34.0, 40.0)
		_bird_data.append(Vector4(radius, speed, height, rng.randf_range(0.0, 0.9) + (2.5 if flock_b else 0.0)))
		_birds.set_instance_custom_data(i, Color(rng.randf(), 0, 0, 0))
	var instance := MultiMeshInstance3D.new()
	instance.name = "Birds"
	instance.multimesh = _birds
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.custom_aabb = AABB(Vector3(-60, 0, -60), Vector3(120, 60, 120))
	add_child(instance)
	_process(0.0)

func _build_leaves(spots: PackedVector3Array) -> void:
	if spots.is_empty():
		return
	var image := Image.create(spots.size(), 1, false, Image.FORMAT_RGBF)
	for i in range(spots.size()):
		image.set_pixel(i, 0, Color(spots[i].x, spots[i].y, spots[i].z))
	var particles := GPUParticles3D.new()
	particles.name = "FallingLeaves"
	particles.amount = mini(spots.size() * 3, 120)
	particles.lifetime = 9.0
	particles.preprocess = 9.0
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINTS
	process.emission_point_texture = ImageTexture.create_from_image(image)
	process.emission_point_count = spots.size()
	process.direction = Vector3(1, -0.2, 0.3)
	process.spread = 70.0
	process.initial_velocity_min = 0.3
	process.initial_velocity_max = 0.9
	process.gravity = Vector3(0.25, -0.55, 0.1)
	process.angular_velocity_min = -160.0
	process.angular_velocity_max = 160.0
	process.turbulence_enabled = true
	process.turbulence_noise_strength = 0.8
	process.turbulence_noise_scale = 3.0
	process.turbulence_influence_min = 0.05
	process.turbulence_influence_max = 0.15
	var tints := Gradient.new()
	tints.set_color(0, Color(0.72, 0.12, 0.12))
	tints.set_color(1, Color(0.92, 0.66, 0.22))
	var tint_ramp := GradientTexture1D.new()
	tint_ramp.gradient = tints
	process.color_initial_ramp = tint_ramp
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.add_point(0.08, Color(1, 1, 1, 1))
	fade.add_point(0.85, Color(1, 1, 1, 1))
	fade.set_color(fade.get_point_count() - 1, Color(1, 1, 1, 0))
	var fade_ramp := GradientTexture1D.new()
	fade_ramp.gradient = fade
	process.color_ramp = fade_ramp
	particles.process_material = process
	var leaf := QuadMesh.new()
	leaf.size = Vector2(0.16, 0.11)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.billboard_keep_scale = true
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	leaf.material = material
	particles.draw_pass_1 = leaf
	particles.visibility_aabb = AABB(Vector3(-70, -5, -70), Vector3(140, 30, 140))
	add_child(particles)

func _build_pollen() -> void:
	var particles := GPUParticles3D.new()
	particles.name = "Pollen"
	particles.amount = 180
	particles.lifetime = 12.0
	particles.preprocess = 12.0
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(34, 2.5, 34)
	process.direction = Vector3(1, 0.3, 0.2)
	process.spread = 180.0
	process.initial_velocity_min = 0.05
	process.initial_velocity_max = 0.25
	process.gravity = Vector3.ZERO
	process.turbulence_enabled = true
	process.turbulence_noise_strength = 0.4
	process.turbulence_influence_min = 0.02
	process.turbulence_influence_max = 0.06
	process.scale_min = 0.6
	process.scale_max = 1.3
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 0.96, 0.75, 0))
	fade.add_point(0.2, Color(1, 0.96, 0.75, 0.9))
	fade.add_point(0.8, Color(1, 0.96, 0.75, 0.9))
	fade.set_color(fade.get_point_count() - 1, Color(1, 0.96, 0.75, 0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	process.color_ramp = ramp
	particles.process_material = process
	var mote := QuadMesh.new()
	mote.size = Vector2(0.07, 0.07)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = _soft_dot()
	mote.material = material
	particles.draw_pass_1 = mote
	particles.position = Vector3(0, 2.8, 0)
	particles.visibility_aabb = AABB(Vector3(-40, -4, -40), Vector3(80, 12, 80))
	add_child(particles)
