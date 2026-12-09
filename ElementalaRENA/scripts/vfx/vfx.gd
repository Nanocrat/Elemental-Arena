class_name Vfx
extends RefCounted
## Small procedural effect helpers shared by abilities. Every effect frees itself.

static func scene_root() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	return tree.current_scene if tree.current_scene != null else tree.root

static func glow_material(color: Color, energy: float = 1.5, transparent: bool = true) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = Color(color.r, color.g, color.b)
	material.emission_energy_multiplier = energy
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if transparent:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		# Fade out right in front of the camera so effects sweeping past the lens don't fill the screen.
		material.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		material.distance_fade_min_distance = 0.4
		material.distance_fade_max_distance = 1.8
	return material

## Additive, vertex-coloured material for glowing particles (fire, water spray, wind).
static func particle_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material

## Hot core -> element colour -> transparent, so particles glow and fade instead of popping.
static func glow_ramp(color: Color) -> Gradient:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(color.lightened(0.3), 1.0))
	gradient.set_color(1, Color(color.darkened(0.4), 0.0))
	gradient.add_point(0.35, Color(color, 0.85))
	return gradient

## Gives a CPUParticles3D small glowing spheres that shrink and fade over their lifetime.
static func style_glow_particles(particles: CPUParticles3D, color: Color, size: float) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = size
	mesh.height = size * 2.0
	mesh.radial_segments = 6
	mesh.rings = 3
	mesh.material = particle_material()
	particles.mesh = mesh
	particles.color_ramp = glow_ramp(color)
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.6))
	curve.add_point(Vector2(0.25, 1.0))
	curve.add_point(Vector2(1.0, 0.2))
	particles.scale_amount_curve = curve

static func rock_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.95
	return material

## One-shot particle burst.
static func burst(position: Vector3, color: Color, amount: int = 16, speed: float = 4.0, size: float = 0.12,
		lifetime: float = 0.45, gravity: float = -6.0, direction: Vector3 = Vector3.UP, spread: float = 180.0,
		shaded: bool = false) -> void:
	var root := scene_root()
	if root == null:
		return
	var particles := CPUParticles3D.new()
	particles.amount = maxi(amount, 1)
	particles.lifetime = lifetime
	particles.one_shot = true
	particles.explosiveness = 0.95
	particles.direction = direction
	particles.spread = spread
	particles.initial_velocity_min = speed * 0.45
	particles.initial_velocity_max = speed
	particles.gravity = Vector3(0.0, gravity, 0.0)
	particles.scale_amount_min = 0.5
	particles.scale_amount_max = 1.0
	if shaded:
		var curve := Curve.new()
		curve.add_point(Vector2(0.0, 1.0))
		curve.add_point(Vector2(1.0, 0.0))
		particles.scale_amount_curve = curve
		var box := BoxMesh.new()
		box.size = Vector3.ONE * size * 1.6
		box.material = rock_material(color)
		particles.mesh = box
		particles.angular_velocity_min = -360.0
		particles.angular_velocity_max = 360.0
	else:
		style_glow_particles(particles, color, size)
	root.add_child(particles)
	particles.global_position = position
	particles.emitting = true
	_free_after(particles, lifetime + 0.2)

## Expanding flat shockwave ring.
static func ring(position: Vector3, radius: float, color: Color, duration: float = 0.35, thickness: float = 0.25) -> void:
	var root := scene_root()
	if root == null:
		return
	var mesh := TorusMesh.new()
	mesh.inner_radius = 1.0 - thickness * 0.5
	mesh.outer_radius = 1.0
	mesh.rings = 32
	mesh.ring_segments = 6
	var material := glow_material(Color(color, 0.8), 2.5)
	# Additive so overlapping shockwaves glow instead of painting the screen flat.
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)
	node.global_position = position + Vector3.UP * 0.08
	node.scale = Vector3(0.2, 0.6, 0.2)
	var tween := node.create_tween().set_parallel(true)
	tween.tween_property(node, "scale", Vector3(radius, 0.3, radius), duration).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tween.tween_property(material, "albedo_color:a", 0.0, duration).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(node.queue_free)

## Pulsing ground marker shown before a delayed attack lands. Caller frees the returned node.
static func telegraph(position: Vector3, radius: float, color: Color) -> Node3D:
	var root := scene_root()
	if root == null:
		return null
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.04
	var material := glow_material(Color(color.r, color.g, color.b, 0.35), 1.2)
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)
	node.global_position = position + Vector3.UP * 0.05
	var tween := node.create_tween().set_loops()
	tween.tween_property(material, "albedo_color:a", 0.6, 0.12)
	tween.tween_property(material, "albedo_color:a", 0.25, 0.12)
	return node

## Rising, fading column (geysers, pillars of flame).
static func column(position: Vector3, radius: float, height: float, color: Color, duration: float = 0.6) -> void:
	var root := scene_root()
	if root == null:
		return
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius * 0.7
	mesh.bottom_radius = radius
	mesh.height = 1.0
	mesh.radial_segments = 16
	var material := glow_material(Color(color, 0.6), 1.8)
	# Translucent and additive so a column landing on the camera doesn't white out the view.
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)
	node.global_position = position
	node.scale = Vector3(0.6, 0.05, 0.6)
	var tween := node.create_tween()
	tween.set_parallel(true)
	tween.tween_property(node, "scale", Vector3(1.0, height, 1.0), duration * 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(node, "global_position:y", position.y + height * 0.5, duration * 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.chain().tween_property(material, "albedo_color:a", 0.0, duration * 0.7)
	tween.parallel().tween_property(node, "scale:x", 1.4, duration * 0.7)
	tween.parallel().tween_property(node, "scale:z", 1.4, duration * 0.7)
	tween.chain().tween_callback(node.queue_free)

## Ring of rock spikes that punch out of the ground and sink back.
static func rock_spikes(position: Vector3, radius: float, count: int, color: Color, spike_height: float = 1.4, hold: float = 0.6) -> void:
	var root := scene_root()
	if root == null:
		return
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.02
	mesh.bottom_radius = 0.38
	mesh.height = 1.0
	mesh.radial_segments = 5
	mesh.material = rock_material(color)
	for index in range(count):
		var angle := TAU * float(index) / float(count) + randf_range(-0.2, 0.2)
		var distance := radius * randf_range(0.55, 1.0)
		var spike := MeshInstance3D.new()
		spike.mesh = mesh
		root.add_child(spike)
		var height := spike_height * randf_range(0.7, 1.25)
		var base := position + Vector3(cos(angle), 0.0, sin(angle)) * distance
		var tilt_axis := Vector3(-sin(angle), 0.0, cos(angle))
		spike.global_transform = Transform3D(Basis(tilt_axis, randf_range(0.25, 0.5)), base - Vector3.UP * height)
		spike.scale = Vector3(1.0, height, 1.0)
		var tween := spike.create_tween()
		tween.tween_property(spike, "global_position:y", base.y + height * 0.3, 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_interval(hold + randf_range(0.0, 0.2))
		tween.tween_property(spike, "global_position:y", base.y - height * 0.6, 0.35).set_ease(Tween.EASE_IN)
		tween.tween_callback(spike.queue_free)

static func flash_light(position: Vector3, color: Color, energy: float = 4.0, light_range: float = 6.0, duration: float = 0.25) -> void:
	var root := scene_root()
	if root == null:
		return
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = light_range
	root.add_child(light)
	light.global_position = position
	var tween := light.create_tween()
	tween.tween_property(light, "light_energy", 0.0, duration)
	tween.tween_callback(light.queue_free)

static func damage_number(position: Vector3, amount: float, color: Color) -> void:
	var root := scene_root()
	if root == null:
		return
	var label := Label3D.new()
	label.text = str(roundi(amount))
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = true
	label.pixel_size = 0.0009
	label.font_size = 40 + mini(roundi(amount), 40)
	label.outline_size = 12
	label.modulate = color
	label.outline_modulate = Color(0, 0, 0, 0.9)
	root.add_child(label)
	label.global_position = position + Vector3(randf_range(-0.3, 0.3), 0.0, randf_range(-0.3, 0.3))
	label.scale = Vector3.ONE * 0.4
	var tween := label.create_tween()
	tween.tween_property(label, "scale", Vector3.ONE * 1.15, 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "scale", Vector3.ONE, 0.06)
	tween.parallel().tween_property(label, "global_position:y", label.global_position.y + 0.9, 0.7).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, 0.2)
	tween.tween_callback(label.queue_free)

static func _free_after(node: Node, seconds: float) -> void:
	var tree := node.get_tree()
	if tree == null:
		return
	# Bound-method connections are dropped automatically if the node is freed first.
	tree.create_timer(seconds, false).timeout.connect(node.queue_free)
