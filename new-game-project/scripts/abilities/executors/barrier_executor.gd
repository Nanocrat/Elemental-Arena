class_name BarrierExecutor
extends AbilityExecutor
## Spinning wind shield: shoves nearby enemies out and sends enemy projectiles back.

var _barrier: BarrierDefinition
var _shield: Node3D
var _elapsed: float = 0.0
var _tick_left: float = 0.0
var _loop: AudioStreamPlayer3D

func activate(_aim: AimContext) -> bool:
	_barrier = definition as BarrierDefinition
	if _barrier == null or user == null:
		return false
	_shield = Node3D.new()
	user.add_child(_shield)
	_shield.position = Vector3.UP * 1.0
	var sphere := SphereMesh.new()
	sphere.radius = _barrier.barrier_radius * 0.8
	sphere.height = _barrier.barrier_radius * 1.6
	sphere.radial_segments = 24
	sphere.rings = 12
	var material := Vfx.glow_material(Color(_barrier.barrier_color, 0.12), 0.8)
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.cull_mode = BaseMaterial3D.CULL_BACK
	sphere.material = material
	var bubble := MeshInstance3D.new()
	bubble.mesh = sphere
	bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shield.add_child(bubble)
	for index in range(3):
		var ring_mesh := TorusMesh.new()
		ring_mesh.inner_radius = _barrier.barrier_radius * 0.78
		ring_mesh.outer_radius = _barrier.barrier_radius * 0.85
		ring_mesh.rings = 32
		ring_mesh.ring_segments = 4
		ring_mesh.material = Vfx.glow_material(Color(_barrier.barrier_color, 0.45), 1.6)
		var ring := MeshInstance3D.new()
		ring.mesh = ring_mesh
		ring.rotation = Vector3(index * 1.0, index * 0.7, index * 0.4)
		_shield.add_child(ring)
	_shield.scale = Vector3.ONE * 0.2
	_shield.create_tween().tween_property(_shield, "scale", Vector3.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_loop = Sound.loop(&"cyclone_loop", user, -4.0)
	return true

func _physics_process(delta: float) -> void:
	if _barrier == null:
		return
	_elapsed += delta
	if is_instance_valid(_shield):
		_shield.rotate_y(delta * 7.0)
		for child in _shield.get_children():
			(child as Node3D).rotate_x(delta * 3.0)
	_reflect_projectiles()
	if _elapsed >= _barrier.barrier_duration:
		_end()
		return
	_tick_left -= delta
	if _tick_left > 0.0:
		return
	_tick_left = _barrier.tick_interval
	var centre := user.global_position + Vector3.UP
	for target in CombatQuery.targets_in_sphere(user, centre, _barrier.barrier_radius, user):
		DamageService.apply_hit(target, _barrier.push_damage, user, target.global_position - user.global_position,
			_barrier.push_force, 3.0, 0.3, _barrier.barrier_color, 0.3)

func _reflect_projectiles() -> void:
	var centre := user.global_position + Vector3.UP
	for node in get_tree().get_nodes_in_group(ElementalProjectile.GROUP):
		var projectile := node as ElementalProjectile
		if projectile == null or projectile.get_owner_node() == user:
			continue
		if projectile.global_position.distance_to(centre) > _barrier.barrier_radius:
			continue
		var back_to := projectile.get_owner_node()
		var direction := (projectile.global_position - centre).normalized()
		if is_instance_valid(back_to):
			direction = ((back_to as Node3D).global_position + Vector3.UP - projectile.global_position).normalized()
		projectile.deflect(user, direction * maxf(projectile.velocity.length(), 20.0) * 1.2, 1.2)
		Sound.play(&"whoosh", projectile.global_position, 2.0)

func _end() -> void:
	Sound.stop(_loop, 0.2)
	if is_instance_valid(_shield):
		var shield := _shield
		var tween := shield.create_tween()
		tween.tween_property(shield, "scale", Vector3.ONE * 1.4, 0.15)
		tween.tween_callback(shield.queue_free)
		Vfx.ring(user.global_position, _barrier.barrier_radius * 1.6, _barrier.barrier_color, 0.3)
	_barrier = null
	finish()

func cancel() -> void:
	if _barrier != null:
		_end()
	else:
		super.cancel()
