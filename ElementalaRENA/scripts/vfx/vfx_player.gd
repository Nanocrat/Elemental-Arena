class_name VfxPlayer
extends Node3D
## Plays one VfxRecipe: builds its layers (library meshes, GPU particles, lights, decals) and
## animates their scale, erosion and spin over time, then frees itself. Looping recipes run until
## `stop()`. Spawned by VfxSpawner; freed with its parent when attached to a fighter.
##
## Shaders read `instance_erosion` (0 visible -> 1 gone), `age` (0..1 of the layer's life) and
## `intensity` per instance (shaders/vfx/vfx_common.gdshaderinc).

var recipe_id: StringName = &""
var _recipe: VfxRecipe
var _size: float = 1.0
var _intensity: float = 1.0
var _time: float = 0.0
var _duration: float = 0.5
## Plays faster (above 1) or slower; reset for every play.
var speed: float = 1.0:
	set(value):
		speed = value
		for node in _nodes:
			if node is GPUParticles3D:
				(node as GPUParticles3D).speed_scale = value
var _looping: bool = false
var _stopping: bool = false
var _stop_time: float = 0.0
var _stop_fade: float = 0.25
## One node per recipe layer (same order), and each one's unscaled base basis.
var _nodes: Array[Node] = []
var _base: Array[Basis] = []
var _emitted: Array[bool] = []
## One-shot effects go back to VfxSpawner's pool when they end instead of being freed.
var pooled: bool = false
## Effects draw on their own render layer, so scorch and ink decals never print onto them.
const RENDER_LAYER: int = 1 << 9

## Builds the layers. Called once by VfxSpawner right after the player enters the tree.
func setup(recipe: VfxRecipe, size: float) -> void:
	_recipe = recipe
	recipe_id = recipe.id
	_size = size
	_looping = recipe.loop
	_duration = maxf(recipe.duration(), 0.01)
	for layer in recipe.layers:
		var node := _build(layer)
		add_child(node)
		_nodes.append(node)
		_base.append(layer.offset.basis)
		_emitted.append(false)
	_begin()

## Starts the built effect over at `size` (a player taken from the pool).
func replay(size: float) -> void:
	_size = size
	_intensity = 1.0
	speed = 1.0
	_time = 0.0
	_stopping = false
	visible = true
	for index in range(_nodes.size()):
		_emitted[index] = false
		var particles := _nodes[index] as GPUParticles3D
		if particles != null:
			_size_particles(particles, _recipe.layers[index])
	_begin()

func _begin() -> void:
	set_process(true)
	for index in range(_nodes.size()):
		var mesh_node := _nodes[index] as MeshInstance3D
		if mesh_node != null:
			mesh_node.set_instance_shader_parameter(&"seed", randf())
			mesh_node.set_instance_shader_parameter(&"roll", randf() * TAU if _recipe.layers[index].random_roll else 0.0)
	_apply_size()
	_advance(0.0)

## Whether it runs until stopped.
func is_looping() -> bool:
	return _looping and not _stopping

## Whether this player was built from `recipe` (rebuilt recipes don't reuse old players).
func is_recipe(recipe: VfxRecipe) -> bool:
	return _recipe == recipe

## Fades a looping (or any) effect out over `fade_seconds` (erodes away), then frees it.
func stop(fade_seconds: float = 0.25) -> void:
	if _stopping:
		return
	_stopping = true
	_stop_time = _time
	_stop_fade = maxf(fade_seconds, 0.01)
	for node in _nodes:
		if node is GPUParticles3D:
			(node as GPUParticles3D).emitting = false

## Rescales the whole effect (e.g. a charging orb).
func set_size(size: float) -> void:
	_size = size
	_apply_size()

## The current per-instance intensity (set_intensity).
func get_intensity() -> float:
	return _intensity

## Brightness / strength multiplier read by the shaders (e.g. heat level).
func set_intensity(value: float) -> void:
	_intensity = value

## Points the effect's flow axis (-Z) along `direction`.
func set_direction(direction: Vector3) -> void:
	if direction.is_zero_approx() or not is_inside_tree():
		return
	var up := Vector3.UP if absf(direction.normalized().dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	look_at(global_position + direction, up)

## World-space size of the BODY layers (the part that must match the gameplay hitbox).
func body_extent() -> Vector3:
	var box := AABB()
	var found := false
	for index in range(_nodes.size()):
		var layer := _recipe.layers[index]
		var mesh_node := _nodes[index] as MeshInstance3D
		if layer.role != VfxLayer.Role.BODY or mesh_node == null or mesh_node.mesh == null:
			continue
		# Sized by the layer's scale, not its turn: a spinning shell is no bigger than a still one.
		var local := mesh_node.mesh.get_aabb()
		var half := local.size * 0.5 * mesh_node.global_transform.basis.get_scale() * Vector3(layer.drawn_fill.x, layer.drawn_fill.y, 1.0)
		if layer.faces_camera:
			half.z = half.x
		var center := mesh_node.global_transform * local.get_center()
		var world := AABB(center - half, half * 2.0)
		box = world if not found else box.merge(world)
		found = true
	return box.size if found else Vector3.ZERO

func _process(delta: float) -> void:
	_advance(delta * speed)

func _advance(delta: float) -> void:
	_time += delta
	var fade := clampf((_time - _stop_time) / _stop_fade, 0.0, 1.0) if _stopping else 0.0
	for index in range(_nodes.size()):
		_animate(index, fade)
	if fade >= 1.0 or (not _looping and _time >= _duration):
		if pooled:
			set_process(false)
			VfxSpawner.retire(self)
		else:
			queue_free()

func _animate(index: int, fade: float) -> void:
	var layer := _recipe.layers[index]
	var node := _nodes[index]
	var looping := _looping or layer.loop
	var local := _time - layer.start
	var life := maxf(layer.life, 0.001)
	if looping and local >= 0.0:
		local = fmod(local, life)
	var active := local >= 0.0 and (looping or local <= life)
	var t := clampf(local / life, 0.0, 1.0)
	match layer.kind:
		VfxLayer.Kind.MESH:
			var mesh_node := node as MeshInstance3D
			mesh_node.visible = active
			if not active:
				return
			var spin := Basis.from_euler(layer.spin_degrees_per_second * (PI / 180.0) * (_time - layer.start))
			mesh_node.basis = (_base[index] * spin) * (layer.scale_at(t) * _size)
			mesh_node.set_instance_shader_parameter(&"instance_erosion", maxf(layer.erosion_at(t), fade))
			mesh_node.set_instance_shader_parameter(&"age", t)
			mesh_node.set_instance_shader_parameter(&"intensity", _intensity)
		VfxLayer.Kind.PARTICLES:
			var particles := node as GPUParticles3D
			if local >= 0.0 and not _emitted[index] and not _stopping:
				if particles.one_shot:
					particles.restart()
				particles.emitting = true
				_emitted[index] = true
			particles.set_instance_shader_parameter(&"intensity", _intensity)
		VfxLayer.Kind.LIGHT:
			var light := node as OmniLight3D
			light.visible = active
			light.light_energy = layer.light_energy * layer.scale_at(t) * (1.0 - layer.erosion_at(t)) * (1.0 - fade) * _intensity
		VfxLayer.Kind.DECAL:
			var decal := node as Decal
			decal.visible = active
			decal.modulate.a = layer.decal_color.a * (1.0 - layer.erosion_at(t)) * (1.0 - fade)

func _apply_size() -> void:
	for index in range(_nodes.size()):
		var layer := _recipe.layers[index]
		var node := _nodes[index] as Node3D
		node.position = layer.offset.origin * _size
		match layer.kind:
			VfxLayer.Kind.PARTICLES:
				node.basis = _base[index] * _size if layer.local_coords else _base[index]
			VfxLayer.Kind.LIGHT:
				(node as OmniLight3D).omni_range = layer.light_range * _size
			VfxLayer.Kind.DECAL:
				var radius := layer.decal_radius * _size
				(node as Decal).size = Vector3(radius * 2.0, maxf(radius, 2.0), radius * 2.0)
			_:
				node.basis = _base[index] * _size

func _build(layer: VfxLayer) -> Node3D:
	match layer.kind:
		VfxLayer.Kind.PARTICLES:
			return _build_particles(layer)
		VfxLayer.Kind.LIGHT:
			var light := OmniLight3D.new()
			light.light_color = layer.light_color
			light.light_energy = layer.light_energy
			light.omni_range = layer.light_range
			light.shadow_enabled = false
			return light
		VfxLayer.Kind.DECAL:
			var decal := Decal.new()
			decal.texture_albedo = layer.decal_texture
			decal.modulate = layer.decal_color
			decal.cull_mask = 1
			return decal
		_:
			var mesh_node := MeshInstance3D.new()
			mesh_node.mesh = VfxSpawner.mesh(layer.mesh_name)
			mesh_node.material_override = layer.material
			mesh_node.layers = RENDER_LAYER
			mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			return mesh_node

func _build_particles(layer: VfxLayer) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.amount = maxi(layer.particle_amount, 1)
	particles.lifetime = maxf(layer.particle_lifetime, 0.01)
	particles.one_shot = not (_looping or layer.loop)
	particles.explosiveness = layer.explosiveness
	particles.local_coords = layer.local_coords
	particles.emitting = false
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_size_particles(particles, layer)
	var draw_name := layer.particle_draw_mesh if layer.particle_draw_mesh != &"" else layer.mesh_name
	if layer.trail:
		particles.trail_enabled = true
		particles.trail_lifetime = layer.trail_lifetime
		var ribbon := RibbonTrailMesh.new()
		ribbon.shape = RibbonTrailMesh.SHAPE_CROSS
		ribbon.size = 0.08
		particles.draw_pass_1 = ribbon
	else:
		particles.draw_pass_1 = VfxSpawner.mesh(draw_name)
	particles.material_override = layer.material
	particles.layers = RENDER_LAYER
	return particles

func _size_particles(particles: GPUParticles3D, layer: VfxLayer) -> void:
	particles.process_material = _scaled_process(layer.particle_process, _size if not layer.local_coords else 1.0)
	particles.visibility_aabb = AABB(Vector3.ONE * -12.0 * _size, Vector3.ONE * 24.0 * _size)

## Scaled process materials already made, by "<source id>:<size>" (sizes step by 5%), so replays
## of an effect never build a new one.
static var _scaled: Dictionary = {}

static func forget_scaled() -> void:
	_scaled.clear()

## A copy of `process` with distances and sizes multiplied by `size` (world-space particles don't
## inherit the node's scale).
static func _scaled_process(process: ParticleProcessMaterial, size: float) -> ParticleProcessMaterial:
	if process == null:
		return ParticleProcessMaterial.new()
	if is_equal_approx(size, 1.0):
		return process
	size = snappedf(size, 0.05) if size >= 0.1 else size
	var key := "%d:%.3f" % [process.get_instance_id(), size]
	if _scaled.has(key):
		return _scaled[key]
	var scaled := process.duplicate() as ParticleProcessMaterial
	_scaled[key] = scaled
	scaled.initial_velocity_min *= size
	scaled.initial_velocity_max *= size
	scaled.scale_min *= size
	scaled.scale_max *= size
	scaled.emission_sphere_radius *= size
	scaled.emission_box_extents *= size
	scaled.emission_ring_radius *= size
	scaled.emission_ring_inner_radius *= size
	scaled.emission_ring_height *= size
	return scaled
