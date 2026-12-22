class_name ArenaBuilder
extends Node3D
## Shared plumbing for the generated arenas (Cinder Caldera, Frostbound Harbour): a heightfield
## terrain with collision, toon materials, solid blocks and columns, particle emitters, an
## invisible boundary, and a background navigation bake. A subclass sets the size and seed,
## overrides height_at() and terrain_color(), and builds its own features.

signal navigation_ready

@export var world_seed: int = 11

## Terrain grid half size in metres (the grid spans -half_size..half_size, one vertex per metre).
var half_size: int = 48
var _noise := FastNoiseLite.new()
var _detail := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()
var _heights := PackedFloat32Array()
var _size: int = 0
var _nav_region: NavigationRegion3D
var _static_root: Node3D
var _boxes: Dictionary = {}

## Seeds the noise, samples the height field and creates the navigation region that every
## solid piece is parented under. Call first from the subclass's _ready().
func _begin(half: int) -> void:
	half_size = half
	_rng.seed = world_seed
	_noise.seed = world_seed
	_noise.frequency = 0.03
	_noise.fractal_octaves = 3
	_detail.seed = world_seed + 9
	_detail.frequency = 0.12
	_size = half_size * 2 + 1
	_heights.resize(_size * _size)
	for iz in range(_size):
		for ix in range(_size):
			_heights[iz * _size + ix] = height_at(ix - half_size, iz - half_size)
	_nav_region = NavigationRegion3D.new()
	_nav_region.name = "Navigation"
	add_child(_nav_region)
	_static_root = _nav_region

## Terrain height before sampling. Override.
func height_at(_x: float, _z: float) -> float:
	return 0.0

## Vertex colour of the terrain at a point. Override.
func terrain_color(_x: float, _z: float, _h: float) -> Color:
	return Color(0.5, 0.5, 0.5)

## Sampled height (matches collision).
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

# --- Terrain ----------------------------------------------------------------------------

func _build_terrain(shade_tint: Color, softness: float = 0.12) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz in range(_size):
		for ix in range(_size):
			var x := float(ix - half_size)
			var z := float(iz - half_size)
			var h := _heights[iz * _size + ix]
			tool.set_color(terrain_color(x, z, h))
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
	mesh.surface_set_material(0, ToonStyle.world(true, false, softness, _detail_texture(), false, shade_tint))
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

# --- Materials and blocks ---------------------------------------------------------------

func _detail_texture() -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.seed = world_seed + 5
	noise.frequency = 0.06
	noise.fractal_octaves = 4
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0.68, 0.68, 0.68))
	gradient.set_color(1, Color(1, 1, 1))
	var texture := NoiseTexture2D.new()
	texture.width = 256
	texture.height = 256
	texture.seamless = true
	texture.noise = noise
	texture.color_ramp = gradient
	return texture

func _toon(color: Color, texture: Texture2D, scale: float, outline_width: float, shade_tint: Color = Color(0.55, 0.38, 0.45)) -> ShaderMaterial:
	var material := ToonStyle.world(false, false, 0.08, texture, false, shade_tint)
	material.set_shader_parameter("albedo", color)
	if texture != null:
		material.set_shader_parameter("use_triplanar", true)
		material.set_shader_parameter("triplanar_scale", Vector3.ONE * scale)
	if outline_width > 0.0:
		material.next_pass = ToonStyle.outline(outline_width)
	return material

func _glow_material(color: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	return material

func _box_mesh(material: Material) -> BoxMesh:
	var key := material.get_instance_id()
	if not _boxes.has(key):
		var mesh := BoxMesh.new()
		mesh.size = Vector3.ONE
		mesh.material = material
		_boxes[key] = mesh
	return _boxes[key]

func _block(parent: Node3D, center: Vector3, size: Vector3, material: Material, turn: Vector3 = Vector3.ZERO, collide: bool = true) -> void:
	var visual := MeshInstance3D.new()
	visual.mesh = _box_mesh(material)
	visual.scale = size
	var node: Node3D = visual
	if collide:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		body.add_child(shape)
		body.add_child(visual)
		node = body
	parent.add_child(node)
	node.position = center
	node.rotation = turn

## A solid hexagonal basalt column standing on `base`.
func _column(parent: Node3D, base: Vector3, radius: float, height: float, material: Material, cap: Material = null) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius * 1.04
	mesh.height = height
	mesh.radial_segments = 6
	mesh.rings = 1
	mesh.material = material
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = radius
	cylinder.height = height
	shape.shape = cylinder
	body.add_child(shape)
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	body.add_child(visual)
	parent.add_child(body)
	body.position = base + Vector3(0.0, height * 0.5, 0.0)
	body.rotation.y = _rng.randf() * TAU
	if cap != null:
		var top := CylinderMesh.new()
		top.top_radius = radius * 0.96
		top.bottom_radius = radius * 0.96
		top.height = 0.08
		top.radial_segments = 6
		top.material = cap
		var lid := MeshInstance3D.new()
		lid.mesh = top
		body.add_child(lid)
		lid.position = Vector3(0.0, height * 0.5 + 0.03, 0.0)

# --- Particles --------------------------------------------------------------------------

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

## A simple particle emitter: additive glowing dots (embers) or soft alpha puffs (ash, smoke).
func _particles(amount: int, lifetime: float, extents: Vector3, velocity: Vector3, color: Color, size: float, glowing: bool) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.amount = amount
	particles.lifetime = lifetime
	particles.preprocess = lifetime
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = extents
	process.direction = velocity.normalized() if velocity.length() > 0.0 else Vector3.DOWN
	process.spread = 25.0
	process.initial_velocity_min = velocity.length() * 0.6
	process.initial_velocity_max = velocity.length() * 1.2
	process.gravity = Vector3.ZERO
	process.turbulence_enabled = true
	process.turbulence_noise_strength = 0.6
	process.turbulence_influence_min = 0.03
	process.turbulence_influence_max = 0.12
	process.scale_min = 0.6
	process.scale_max = 1.4
	var fade := Gradient.new()
	fade.set_color(0, Color(color, 0.0))
	fade.add_point(0.15, Color(color, color.a))
	fade.add_point(0.7, Color(color, color.a))
	fade.set_color(fade.get_point_count() - 1, Color(color, 0.0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	process.color_ramp = ramp
	particles.process_material = process
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if glowing:
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = _soft_dot()
	quad.material = material
	particles.draw_pass_1 = quad
	particles.visibility_aabb = AABB(-extents - Vector3(4, 4, 4) - Vector3(0, 0, 0), extents * 2.0 + Vector3(8, 8 + velocity.length() * lifetime, 8))
	return particles

# --- Boundary and navigation -----------------------------------------------------------

## Invisible ring of tall walls so nobody leaves the arena.
func _build_ring_boundary(radius: float, segments: int = 28) -> void:
	var body := StaticBody3D.new()
	body.name = "Boundary"
	add_child(body)
	for i in range(segments):
		var angle := TAU * (i + 0.5) / segments
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(TAU * radius / segments + 1.0, 60.0, 1.0)
		shape.shape = box
		shape.position = Vector3(cos(angle) * radius, 20.0, sin(angle) * radius)
		shape.rotation.y = -angle + PI * 0.5
		body.add_child(shape)

## Invisible walls around a rectangle (x/z bounds).
func _build_box_boundary(bounds: Rect2) -> void:
	var body := StaticBody3D.new()
	body.name = "Boundary"
	add_child(body)
	var centre := bounds.get_center()
	for side in range(4):
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		var along_x := side < 2
		box.size = Vector3(bounds.size.x + 2.0, 60.0, 1.0) if along_x else Vector3(1.0, 60.0, bounds.size.y + 2.0)
		shape.shape = box
		if along_x:
			shape.position = Vector3(centre.x, 20.0, bounds.position.y if side == 0 else bounds.end.y)
		else:
			shape.position = Vector3(bounds.position.x if side == 2 else bounds.end.x, 20.0, centre.y)
		body.add_child(shape)

## Navigation settings shared by every map: static colliders inside `area`, sized for a fighter.
func _nav_settings(area: AABB) -> NavigationMesh:
	var nav_mesh := NavigationMesh.new()
	nav_mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav_mesh.geometry_collision_mask = 1
	nav_mesh.cell_size = 0.25
	nav_mesh.cell_height = 0.25
	nav_mesh.agent_radius = 0.5
	nav_mesh.agent_height = 2.0
	nav_mesh.agent_max_climb = 0.5
	nav_mesh.agent_max_slope = 40.0
	nav_mesh.filter_baking_aabb = area
	return nav_mesh

## Bakes the navigation mesh from every static collider inside `area`, in the background.
func _bake_navigation(area: AABB) -> void:
	if not is_inside_tree():                                     # the menu swaps stages at once
		return
	_nav_region.navigation_mesh = _nav_settings(area)
	_nav_region.bake_finished.connect(func() -> void:
		add_to_group(&"navigation_ready")
		navigation_ready.emit(), CONNECT_ONE_SHOT)
	_nav_region.bake_navigation_mesh(true)
