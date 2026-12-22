class_name Vfx
extends RefCounted
## Effect helpers shared by abilities: each picks the painted recipe of the element its colour
## belongs to (tools/vfx/recipes_elements.gd). Every effect frees itself.

static func scene_root() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	return tree.current_scene if tree.current_scene != null else tree.root

## The colours abilities pass to these helpers, and the element that draws them. Dust and rock
## greys are earth; plain whites are air. Exact ability colours are listed so near ones never mix.
const ANCHORS: Dictionary = {
	&"fire": [Color(1.0, 0.45, 0.1), Color(1.0, 0.25, 0.04), Color(1.0, 0.6, 0.25)],
	&"water": [Color(0.2, 0.72, 1.0), Color(0.3, 0.75, 1.0), Color(0.12, 0.62, 1.0), Color(0.35, 0.7, 1.0), Color(0.6, 0.8, 0.95), Color(0.6, 0.85, 1.0)],
	&"ice": [Color(0.6, 0.88, 1.0), Color(0.7, 0.92, 1.0), Color(0.72, 0.9, 1.0), Color(0.8, 0.95, 1.0)],
	&"earth": [Color(0.45, 0.37, 0.28), Color(0.3, 0.24, 0.17), Color(0.6, 0.5, 0.38), Color(0.55, 0.5, 0.45), Color(0.8, 0.72, 0.6), Color(0.55, 0.6, 0.65)],
	&"air": [Color(0.85, 0.97, 1.0), Color(0.82, 0.95, 1.0), Color(0.78, 0.9, 1.0), Color(1.0, 1.0, 1.0)],
	&"lightning": [Color(0.7, 0.62, 1.0), Color(0.8, 0.78, 1.0), Color(0.7, 0.85, 1.0)],
	&"shadow": [Color(0.55, 0.22, 0.9), Color(0.35, 0.15, 0.5), Color(0.12, 0.05, 0.18)],
	&"steel": [Color(0.62, 0.8, 1.0), Color(0.85, 0.9, 1.0)],
}
static var _element_of: Dictionary = {}

## The painted family (resources/vfx/<element>/) that draws effects of this colour.
static func element_for(color: Color) -> StringName:
	var key := Color(color.r, color.g, color.b)
	if _element_of.has(key):
		return _element_of[key]
	var best: StringName = &"air"
	var best_gap := INF
	for element: StringName in ANCHORS:
		for anchor: Color in ANCHORS[element]:
			var gap := Vector3(key.r - anchor.r, key.g - anchor.g, key.b - anchor.b).length_squared()
			if gap < best_gap:
				best_gap = gap
				best = element
	_element_of[key] = best
	return best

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

## Gives a CPUParticles3D the drawn slivers of `color`'s element (embers, drops, chips, wind lines),
## lying along their flight and burning away over their life. `size` is about half a sliver's width.
static func style_glow_particles(particles: CPUParticles3D, color: Color, size: float) -> void:
	particles.mesh = VfxSpawner.mesh(&"Quad_Card")
	particles.material_override = load("res://resources/vfx/materials/el_%s_spark.tres" % element_for(color)) as Material
	particles.layers = VfxPlayer.RENDER_LAYER
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.particle_flag_align_y = true
	particles.scale_amount_min *= size * 3.0
	particles.scale_amount_max *= size * 5.5
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	gradient.colors = PackedColorArray([Color.WHITE, Color.WHITE, Color(1.0, 1.0, 1.0, 0.0)])
	particles.color_ramp = gradient

## The toon rock material for `color`.
static func rock_material(color: Color) -> Material:
	return StoneArt.material(color)

## For things moved in _physics_process (60 times a second): drawn in between, so they glide on faster screens.
static func glide(node: Node) -> void:
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON

## A burst of `color`'s element, thrown along `direction` (narrow `spread`) or every way. Its reach
## follows `speed` and `lifetime`; a handful of particles is only a flick. `element` overrides the
## one read from the colour.
static func burst(position: Vector3, color: Color, amount: int = 16, speed: float = 4.0, _size: float = 0.12,
		lifetime: float = 0.45, _gravity: float = -6.0, direction: Vector3 = Vector3.UP, spread: float = 180.0,
		_shaded: bool = false, element: StringName = &"") -> void:
	var family := element if element != &"" else element_for(color)
	var kind := "pop"
	if amount <= 5:
		kind = "flick"
	elif spread <= 80.0:
		kind = "spray"
	VfxSpawner.play_at("%s/%s" % [family, kind], position, clampf(speed * lifetime * 0.42, 0.35, 2.6),
		direction if kind == "spray" else Vector3.ZERO)

## A flat shockwave running out to exactly `radius`.
static func ring(position: Vector3, radius: float, color: Color, duration: float = 0.35, _thickness: float = 0.25,
		element: StringName = &"") -> void:
	var player := VfxSpawner.play_at("%s/ring" % (element if element != &"" else element_for(color)), position + Vector3.UP * 0.08, radius)
	if player != null:
		player.speed = clampf(0.4 / maxf(duration, 0.05), 0.5, 1.5)

## Ground marker shown before a delayed attack lands: its edge is the attack's edge. Caller frees
## the returned node.
static func telegraph(position: Vector3, radius: float, color: Color, element: StringName = &"") -> Node3D:
	var root := scene_root()
	if root == null:
		return null
	# A tint projected onto the terrain (follows slopes and steps), under the drawn edge.
	var node := GroundDecal.make(PlacementIndicator._texture(PlacementIndicator.SHAPE_CIRCLE), Vector2.ONE * radius * 2.0, Color(color.r, color.g, color.b, 0.35), 0.8)
	root.add_child(node)
	node.global_position = position
	VfxSpawner.play(VfxSpawner.load_recipe("%s/warn" % (element if element != &"" else element_for(color))), Transform3D.IDENTITY, radius, node)
	return node

## A pillar of `color`'s element, `radius` wide and `height` tall.
static func column(position: Vector3, radius: float, height: float, color: Color, duration: float = 0.6, element: StringName = &"") -> void:
	var recipe := VfxSpawner.load_recipe("%s/column" % (element if element != &"" else element_for(color)))
	var player := VfxSpawner.play(recipe, Transform3D(Basis.from_scale(Vector3(radius, height, radius)), position))
	if player != null:
		player.speed = recipe.duration() / maxf(duration, 0.05)

## Rock spikes that punch out of the ground inside `radius` and sink back.
static func rock_spikes(position: Vector3, radius: float, count: int, color: Color, spike_height: float = 1.4, hold: float = 0.6) -> void:
	var root := scene_root()
	if root == null:
		return
	for index in range(count):
		var angle := TAU * float(index) / float(count) + randf_range(-0.2, 0.2)
		var distance := radius * randf_range(0.55, 0.92)
		var height := spike_height * randf_range(0.7, 1.25)
		var spike := Node3D.new()
		spike.add_child(StoneArt.spire(minf(0.34 * height, 0.5), height, color.darkened(0.12 * float(index % 3))))
		root.add_child(spike)
		var base := position + Vector3(cos(angle), 0.0, sin(angle)) * distance
		var tilt_axis := Vector3(-sin(angle), 0.0, cos(angle))
		spike.global_transform = Transform3D(Basis(tilt_axis, -randf_range(0.2, 0.45)) * Basis(Vector3.UP, randf() * TAU), base - Vector3.UP * height * 1.1)
		var tween := spike.create_tween()
		tween.tween_property(spike, "global_position:y", base.y - height * 0.12, 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_interval(hold + randf_range(0.0, 0.2))
		tween.tween_property(spike, "global_position:y", base.y - height * 1.1, 0.35).set_ease(Tween.EASE_IN)
		tween.tween_callback(spike.queue_free)

static func flash_light(position: Vector3, color: Color, energy: float = 4.0, light_range: float = 6.0, duration: float = 0.25) -> void:
	var root := scene_root()
	if root == null:
		return
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy * (GameFeel.REDUCED_FLASH if MatchSettings.reduce_flashes else 1.0)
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
