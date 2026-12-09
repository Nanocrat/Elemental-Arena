class_name ShadowFx
extends RefCounted
## Shared Shadow visuals and helpers: the Fade trait, the double's shadow material and the
## blinding mist (Shadow Double's burst).

const VIOLET: Color = Color(0.5, 0.2, 0.9)
const INK: Color = Color(0.03, 0.015, 0.05)

const FADE_WISPS: StringName = &"FadeWisps"

static var _fade_material: StandardMaterial3D

## Fade: for `seconds` the fighter becomes a dim ink silhouette with a violet rim, trailing
## smoke; homing moves ignore him. Every mesh shares one material that writes depth first, so
## only the outermost surface shows (the body never shows through the clothes). Fading again
## while faded just extends it.
static func fade(body: Node3D, seconds: float) -> void:
	if body == null or not body.is_inside_tree():
		return
	var until := GameClock.now_msec() + int(seconds * 1000.0)
	var was_faded := is_faded(body) and body.has_meta(&"fade_overrides")
	body.set_meta(&"faded_until", maxi(until, int(body.get_meta(&"faded_until", 0))))
	puff(body.global_position + Vector3.UP, 18)
	if was_faded:
		return
	var rig := body.get_node_or_null("VisualRig")
	var overrides: Dictionary = {}
	if rig != null:
		for node in rig.find_children("*", "GeometryInstance3D", true, false):
			var mesh := node as GeometryInstance3D
			overrides[mesh] = mesh.material_override
			mesh.material_override = fade_material()
	body.set_meta(&"fade_overrides", overrides)
	var wisps := _fade_wisps()
	wisps.name = FADE_WISPS
	body.add_child(wisps)
	wisps.position = Vector3.UP * 0.9
	wisps.emitting = true
	_end_fade_later(body)

## Polls until the (possibly extended) Fade runs out, then restores the fighter's materials.
static func _end_fade_later(body: Node3D) -> void:
	var left := (int(body.get_meta(&"faded_until", 0)) - GameClock.now_msec()) / 1000.0
	var body_ref: WeakRef = weakref(body)   # the fighter may be freed (round over) before this fires
	body.get_tree().create_timer(maxf(left, 0.05)).timeout.connect(func() -> void:
		var faded := body_ref.get_ref() as Node3D
		if faded == null or not faded.is_inside_tree():
			return
		if is_faded(faded):
			_end_fade_later(faded)
		else:
			end_fade(faded))

## Ends the Fade now: original materials back, a closing puff, the smoke trail stops.
static func end_fade(body: Node3D) -> void:
	if body == null or not body.has_meta(&"fade_overrides"):
		return
	var overrides: Dictionary = body.get_meta(&"fade_overrides")
	for mesh in overrides:
		if is_instance_valid(mesh):
			(mesh as GeometryInstance3D).material_override = overrides[mesh]
	body.remove_meta(&"fade_overrides")
	body.set_meta(&"faded_until", 0)
	var wisps := body.get_node_or_null(NodePath(FADE_WISPS)) as CPUParticles3D
	if wisps != null:
		wisps.name = &"FadeWispsEnding"
		wisps.emitting = false
		body.get_tree().create_timer(wisps.lifetime).timeout.connect(wisps.queue_free)
	if body.is_inside_tree():
		puff(body.global_position + Vector3.UP, 12)

## Faded or Melded: homing moves and AI aim lose him.
static func is_faded(body: Node) -> bool:
	return body != null and (GameClock.now_msec() < int(body.get_meta(&"faded_until", 0)) or DamageService.is_untargetable(body))

## Ground point under the aim, clamped to `max_range` from `from` (placed Shadow moves).
static func ground_at_aim(from: Node3D, aim: AimContext, max_range: float) -> Vector3:
	var spot := from.global_position
	if aim.has_target_position:
		var offset := aim.target_position - from.global_position
		offset.y = 0.0
		spot += offset.limit_length(max_range)
	else:
		var flat := Vector3(aim.direction.x, 0.0, aim.direction.z)
		spot += flat.normalized() * minf(6.0, max_range) if flat.length_squared() > 0.01 else Vector3.ZERO
	var ground := CombatQuery.ground_below(from, spot + Vector3.UP * 2.0, from, 6.0, 30.0, 0.2)
	return ground.position if not ground.is_empty() else Vector3(spot.x, from.global_position.y, spot.z)

## The Fade look: near-black ink, mostly see-through, with a violet rim light.
static func fade_material() -> StandardMaterial3D:
	if _fade_material == null:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(0.02, 0.01, 0.045, 0.38)
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
		material.emission_enabled = true
		material.emission = VIOLET
		material.emission_energy_multiplier = 0.25
		material.rim_enabled = true
		material.rim = 1.0
		material.rim_tint = 0.8
		_fade_material = material
	return _fade_material

## Dark smoke that streams off a faded fighter (world space, so it trails behind him).
static func _fade_wisps() -> CPUParticles3D:
	var smoke := CPUParticles3D.new()
	smoke.amount = 26
	smoke.lifetime = 0.8
	smoke.local_coords = false
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	smoke.emission_box_extents = Vector3(0.3, 0.8, 0.3)
	smoke.direction = Vector3.UP
	smoke.spread = 25.0
	smoke.initial_velocity_min = 0.3
	smoke.initial_velocity_max = 0.9
	smoke.gravity = Vector3(0.0, 0.6, 0.0)
	smoke.damping_min = 1.0
	smoke.damping_max = 2.0
	smoke.scale_amount_min = 0.5
	smoke.scale_amount_max = 1.0
	smoke.mesh = smoke_mesh(0.55)
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.12, 0.04, 0.2, 0.75))
	ramp.set_color(1, Color(0.02, 0.01, 0.03, 0.0))
	smoke.color_ramp = ramp
	return smoke

static var _soft_texture: Texture2D

## A soft round dot (white centre fading out) for smoke puffs.
static func soft_texture() -> Texture2D:
	if _soft_texture == null:
		var gradient := Gradient.new()
		gradient.set_color(0, Color(1, 1, 1, 1))
		gradient.set_color(1, Color(1, 1, 1, 0))
		gradient.add_point(0.45, Color(1, 1, 1, 0.75))
		var texture := GradientTexture2D.new()
		texture.gradient = gradient
		texture.fill = GradientTexture2D.FILL_RADIAL
		texture.fill_from = Vector2(0.5, 0.5)
		texture.fill_to = Vector2(1.0, 0.5)
		texture.width = 64
		texture.height = 64
		_soft_texture = texture
	return _soft_texture

## Billboarded soft quads tinted by the particles' colour ramp (dark smoke).
static func smoke_mesh(size: float) -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = soft_texture()
	quad.material = material
	return quad

## A one-shot puff of black smoke.
static func puff(position: Vector3, amount: int = 16, spread: float = 0.6, size: float = 0.7, lifetime: float = 0.7, rise: float = 1.0) -> void:
	var root := Vfx.scene_root()
	if root == null:
		return
	var smoke := CPUParticles3D.new()
	smoke.one_shot = true
	smoke.explosiveness = 0.9
	smoke.amount = amount
	smoke.lifetime = lifetime
	smoke.local_coords = false
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = spread
	smoke.direction = Vector3.UP
	smoke.spread = 180.0
	smoke.initial_velocity_min = 0.3
	smoke.initial_velocity_max = 1.6
	smoke.gravity = Vector3(0.0, rise, 0.0)
	smoke.damping_min = 1.5
	smoke.damping_max = 2.5
	smoke.scale_amount_min = 0.7
	smoke.scale_amount_max = 1.4
	smoke.mesh = smoke_mesh(size)
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.05, 0.02, 0.08, 0.9))
	ramp.set_color(1, Color(0.02, 0.01, 0.03, 0.0))
	smoke.color_ramp = ramp
	root.add_child(smoke)
	smoke.global_position = position
	smoke.emitting = true
	smoke.finished.connect(smoke.queue_free)

## Near-black, slightly see-through body with a violet glow (the Shadow Double).
static func shadow_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.015, 0.008, 0.03, 0.88)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.emission_enabled = true
	material.emission = VIOLET
	material.emission_energy_multiplier = 0.08
	material.rim_enabled = true
	material.rim = 0.6
	material.rim_tint = 0.5
	return material

## Blinds every enemy of `source` within `radius` of `center`.
static func blind_around(world_node: Node3D, center: Vector3, radius: float, seconds: float, source: Node3D) -> void:
	for target in CombatQuery.targets_in_sphere(world_node, center + Vector3.UP, radius, source):
		var health := HealthComponent.find_on(target)
		if health != null and health.is_alive() and DamageService.can_damage(source, health):
			StatusEffects.for_target(target).apply_blind(seconds)

## A burst of black mist: blinds enemies caught in it, then lingers as a smoke screen that keeps
## anyone standing inside blind.
static func mist(center: Vector3, radius: float, seconds: float, blind_seconds: float, source: Node3D) -> void:
	var root := Vfx.scene_root()
	if root == null:
		return
	var cloud := MistCloud.new()
	cloud.setup(radius, seconds, blind_seconds, source)
	root.add_child(cloud)
	cloud.global_position = center
	puff(center + Vector3.UP, 40, radius * 0.4, 1.2, 0.9)
	Vfx.ring(center, radius * 1.2, VIOLET, 0.35, 0.3)
	Sound.play(&"wind_gust", center + Vector3.UP, 0.0, 0.3)

class MistCloud extends Node3D:
	var _radius: float
	var _seconds: float
	var _blind: float
	var _source: Node3D
	## A freed object can compare equal to null, so remember whether there was a source at all.
	var _had_source: bool = false
	var _age: float = 0.0
	var _tick: float = 0.0
	var _smoke: CPUParticles3D

	func setup(radius: float, seconds: float, blind_seconds: float, source: Node3D) -> void:
		_radius = radius
		_seconds = seconds
		_blind = blind_seconds
		_source = source
		_had_source = source != null

	func _ready() -> void:
		_smoke = CPUParticles3D.new()
		_smoke.amount = 90
		_smoke.lifetime = 1.6
		_smoke.local_coords = false
		_smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		_smoke.emission_sphere_radius = _radius * 0.75
		_smoke.direction = Vector3.UP
		_smoke.spread = 180.0
		_smoke.initial_velocity_min = 0.2
		_smoke.initial_velocity_max = 0.8
		_smoke.gravity = Vector3(0.0, 0.3, 0.0)
		_smoke.scale_amount_min = 2.2
		_smoke.scale_amount_max = 3.6
		_smoke.mesh = ShadowFx.smoke_mesh(0.9)
		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.04, 0.02, 0.07, 0.0))
		ramp.set_color(1, Color(0.02, 0.01, 0.03, 0.0))
		ramp.add_point(0.2, Color(0.05, 0.02, 0.08, 0.85))
		ramp.add_point(0.75, Color(0.03, 0.01, 0.05, 0.7))
		_smoke.color_ramp = ramp
		add_child(_smoke)
		_smoke.position = Vector3.UP * 1.0
		_smoke.emitting = true
		ShadowFx.blind_around(self, global_position, _radius, _blind, _valid_source())

	func _valid_source() -> Node3D:
		return _source if is_instance_valid(_source) else null

	func _physics_process(delta: float) -> void:
		# A cloud whose Shadow is gone (round over) mustn't go on blinding everyone.
		if _had_source and not is_instance_valid(_source):
			queue_free()
			return
		_age += delta
		_tick -= delta
		if _age < _seconds and _tick <= 0.0:
			_tick = 0.2
			ShadowFx.blind_around(self, global_position, _radius * 0.85, 0.5, _valid_source())
		if _age >= _seconds and _smoke.emitting:
			_smoke.emitting = false
		if _age >= _seconds + _smoke.lifetime:
			queue_free()

## Shadows Shadow's tendrils can rise from (the Double, Meld exit pools): group members carry
## meta "anchor_owner" = the Shadow fighter.
const ANCHOR_GROUP: StringName = &"shadow_anchors"

## Shadow anchors owned by `owner`, as ground positions.
static func anchors_of(owner: Node, tree: SceneTree) -> Array[Vector3]:
	var spots: Array[Vector3] = []
	for node in tree.get_nodes_in_group(ANCHOR_GROUP):
		var anchor := node as Node3D
		if anchor != null and anchor.is_inside_tree() and anchor.get_meta(&"anchor_owner", null) == owner:
			spots.append(anchor.global_position)
	return spots

## A small pool of darkness: slows enemies of `source` standing in it and counts as a shadow
## anchor for Grasping Dark. Fades out after `seconds`.
static func pool(center: Vector3, radius: float, seconds: float, slow: float, source: Node3D, color: Color) -> Node3D:
	var root := Vfx.scene_root()
	if root == null:
		return null
	var node := ShadowPool.new()
	node.setup(radius, seconds, slow, source, color)
	root.add_child(node)
	node.global_position = center + Vector3.UP * 0.04
	return node

class ShadowPool extends Node3D:
	var _radius: float
	var _seconds: float
	var _slow: float
	var _source: Node3D
	var _color: Color
	var _age: float = 0.0
	var _tick: float = 0.0
	var _closing: bool = false

	func setup(radius: float, seconds: float, slow: float, source: Node3D, color: Color) -> void:
		_radius = radius
		_seconds = seconds
		_slow = slow
		_source = source
		_color = color
		set_meta(&"anchor_owner", source)
		add_to_group(ANCHOR_GROUP)

	func _ready() -> void:
		var disc := CylinderMesh.new()
		disc.top_radius = _radius
		disc.bottom_radius = _radius
		disc.height = 0.03
		disc.radial_segments = 28
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color = Color(0.02, 0.01, 0.04, 0.0)
		disc.material = material
		var mesh := MeshInstance3D.new()
		mesh.mesh = disc
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mesh)
		create_tween().tween_property(material, "albedo_color:a", 0.8, 0.2)
		var wisps := CPUParticles3D.new()
		wisps.amount = 18
		wisps.lifetime = 1.0
		wisps.local_coords = false
		wisps.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		wisps.emission_ring_axis = Vector3.UP
		wisps.emission_ring_radius = _radius * 0.9
		wisps.emission_ring_inner_radius = 0.2
		wisps.emission_ring_height = 0.05
		wisps.direction = Vector3.UP
		wisps.spread = 10.0
		wisps.initial_velocity_min = 0.5
		wisps.initial_velocity_max = 1.2
		wisps.gravity = Vector3.ZERO
		Vfx.style_glow_particles(wisps, _color, 0.06)
		add_child(wisps)
		wisps.emitting = true

	func _physics_process(delta: float) -> void:
		_age += delta
		_tick -= delta
		var source := _source if is_instance_valid(_source) else null
		if _tick <= 0.0 and not _closing:
			_tick = 0.2
			for target in CombatQuery.targets_in_sphere(self, global_position + Vector3.UP, _radius, source):
				var health := HealthComponent.find_on(target)
				if health != null and DamageService.can_damage(source, health):
					StatusEffects.for_target(target).apply_slow(_slow, 0.35)
		if _age >= _seconds and not _closing:
			_closing = true
			remove_from_group(ANCHOR_GROUP)
			var tween := create_tween()
			tween.tween_property(self, "scale", Vector3(0.05, 1.0, 0.05), 0.3)
			tween.tween_callback(queue_free)

## Where a Shadow strike lands: heavy ink droplets thrown along the blow that fall and fade, a
## puff of dark smoke and a quick violet flash at the contact point.
static func ink_splash(position: Vector3, direction: Vector3, color: Color) -> void:
	var root := Vfx.scene_root()
	if root == null:
		return
	var drops := CPUParticles3D.new()
	drops.one_shot = true
	drops.explosiveness = 0.95
	drops.amount = 22
	drops.lifetime = 0.55
	drops.local_coords = false
	drops.direction = (direction + Vector3.UP * 0.35).normalized()
	drops.spread = 38.0
	drops.initial_velocity_min = 3.0
	drops.initial_velocity_max = 7.5
	drops.gravity = Vector3(0.0, -14.0, 0.0)
	drops.scale_amount_min = 0.35
	drops.scale_amount_max = 1.0
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(1.0, 0.2))
	drops.scale_amount_curve = curve
	drops.mesh = smoke_mesh(0.16)
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.03, 0.01, 0.06, 1.0))
	ramp.set_color(1, Color(0.02, 0.0, 0.04, 0.0))
	ramp.add_point(0.15, Color(color.r * 0.5, color.g * 0.3, color.b * 0.6, 1.0))
	drops.color_ramp = ramp
	root.add_child(drops)
	drops.global_position = position
	drops.emitting = true
	drops.finished.connect(drops.queue_free)
	puff(position, 8, 0.2, 0.5, 0.45, 0.4)
	Vfx.flash_light(position, color, 3.0, 3.0, 0.12)
