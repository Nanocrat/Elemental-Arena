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
	# Its outer line is the radius that shoves and reflects.
	VfxSpawner.play(VfxSpawner.load_recipe("air/barrier"), Transform3D.IDENTITY, _barrier.barrier_radius, _shield)
	_shield.scale = Vector3.ONE * 0.2
	_shield.create_tween().tween_property(_shield, "scale", Vector3.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_loop = Sound.loop(&"cyclone_loop", user, -4.0)
	return true

func _physics_process(delta: float) -> void:
	if _barrier == null:
		return
	_elapsed += delta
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
		tween.tween_property(shield, "scale", Vector3.ONE * 0.6, 0.15)
		tween.tween_callback(shield.queue_free)
		Vfx.ring(user.global_position, _barrier.barrier_radius, _barrier.barrier_color, 0.3, 0.25, &"air")
	_barrier = null
	finish()

func cancel() -> void:
	if _barrier != null:
		_end()
	else:
		super.cancel()
