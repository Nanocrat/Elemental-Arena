class_name LashExecutor
extends AbilityExecutor
## Water whip: extends fast, hooks the first enemy, yanks them in front of the caster, retracts.

enum Phase { EXTEND, RETRACT }

var _lash: LashDefinition
var _direction: Vector3
var _length: float = 0.0
var _phase: Phase = Phase.EXTEND
var _hooked: Node3D
var _hooked_body: CharacterMovement
var _pull_time: float = 0.0
var _whip: MeshInstance3D
var _tip: MeshInstance3D
var _exclusions: Array[RID] = []

func activate(aim: AimContext) -> bool:
	_lash = definition as LashDefinition
	if _lash == null or aim == null or user == null:
		return false
	var origin := _hand()
	var direction := (aim.target_position - origin) if aim.has_target_position else aim.direction
	if direction.is_zero_approx():
		direction = -user.global_transform.basis.z
	# Aim assist: an enemy this close gets hooked even if the crosshair is a bit off.
	var close := _nearest_enemy(origin)
	if close != null:
		direction = close.global_position + Vector3.UP * 1.0 - origin
		var movement := user as CharacterMovement
		if movement != null:
			movement.face_direction(Vector3(direction.x, 0.0, direction.z), 0.3)
	direction.y = clampf(direction.normalized().y, -0.3, 0.3)
	_direction = direction.normalized()
	_exclusions = CombatQuery.collect_rids(user)
	_build_visual()
	return true

const AUTO_AIM_RANGE: float = 5.5

func _nearest_enemy(origin: Vector3) -> Node3D:
	var best: Node3D
	var best_distance := INF
	for target in CombatQuery.targets_in_sphere(user, origin, AUTO_AIM_RANGE, user):
		if ShadowFx.is_faded(target):
			continue   # Shadow's Fade shakes off auto-aim
		var distance := origin.distance_squared_to(target.global_position)
		if distance < best_distance:
			best_distance = distance
			best = target
	return best

func _hand() -> Vector3:
	var right := user.global_transform.basis.x.normalized()
	return user.global_position + Vector3.UP * 1.3 - right * 0.25

func _physics_process(delta: float) -> void:
	if _lash == null:
		return
	var origin := _hand()
	if _phase == Phase.EXTEND:
		var previous := _length
		_length = minf(_length + _lash.extend_speed * delta, _lash.lash_range)
		var tip := origin + _direction * _length
		# Stop on walls.
		var wall := user.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(origin + _direction * previous, tip, 1, _exclusions))
		if not wall.is_empty() and HealthComponent.find_on(wall.get("collider") as Node) == null:
			_length = origin.distance_to(wall.position)
			_splash(wall.position)
			_phase = Phase.RETRACT
		else:
			var targets := CombatQuery.targets_in_sphere(user, tip, _lash.hook_radius, user)
			if not targets.is_empty():
				_hook(targets[0], origin)
				_phase = Phase.RETRACT
			elif _length >= _lash.lash_range:
				_phase = Phase.RETRACT
	else:
		var reeling := _reel(delta)
		_length = maxf(_length - _lash.extend_speed * 0.8 * delta, 0.0)
		if is_instance_valid(_hooked):
			var to_hooked := _hooked.global_position + Vector3.UP - origin
			_direction = to_hooked.normalized()
			_length = to_hooked.length() if reeling else minf(_length, to_hooked.length())
		if _length <= 0.3 or (not reeling and _hooked_body == null and is_instance_valid(_hooked) and _length <= _lash.pull_to_distance + 0.5):
			_end()
			return
	_update_visual(origin)

func _hook(target: Node3D, _origin: Vector3) -> void:
	if not DamageService.apply_hit(target, _lash.lash_damage, user, Vector3.ZERO, 0.0, 0.0, 0.0, _lash.lash_color, 1.2):
		return
	_hooked = target
	Sound.play(&"water_impact", target.global_position + Vector3.UP, 0.0)
	_hooked_body = DamageService.find_movement(target)
	_pull_time = 0.0
	_splash(target.global_position + Vector3.UP)
	if _hooked_body != null:
		_hooked_body.apply_knockback(Vector3.UP * _lash.pull_lift, _lash.pull_stun)

## Reels the hooked fighter in, then stops them dead in front of the caster.
func _reel(delta: float) -> bool:
	if _hooked_body == null or not is_instance_valid(_hooked_body):
		return false
	_pull_time += delta
	var toward := user.global_position - _hooked_body.global_position
	toward.y = 0.0
	if toward.length() <= _lash.pull_to_distance or _pull_time > 0.9:
		_hooked_body.apply_knockback(Vector3.ZERO, _lash.pull_stun)
		_hooked_body = null
		return false
	var speed := minf(_lash.reel_speed, (toward.length() - _lash.pull_to_distance) / maxf(delta, 0.001))
	_hooked_body.apply_knockback(toward.normalized() * speed, 0.25)
	return true

func _splash(position: Vector3) -> void:
	Vfx.burst(position, _lash.lash_color, 18, 6.0, 0.08, 0.4, -12.0, Vector3.UP, 120.0)

func _build_visual() -> void:
	var material := Vfx.glow_material(Color(_lash.lash_color, 0.85), 1.6)
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.07
	cylinder.bottom_radius = 0.13
	cylinder.height = 1.0
	cylinder.radial_segments = 8
	cylinder.material = material
	_whip = MeshInstance3D.new()
	_whip.mesh = cylinder
	_whip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_tree().current_scene.add_child(_whip)
	var sphere := SphereMesh.new()
	sphere.radius = 0.22
	sphere.height = 0.44
	sphere.material = material
	_tip = MeshInstance3D.new()
	_tip.mesh = sphere
	get_tree().current_scene.add_child(_tip)
	_update_visual(_hand())

func _update_visual(origin: Vector3) -> void:
	var length := maxf(_length, 0.05)
	var tip := origin + _direction * length
	var wobble := sin(Time.get_ticks_msec() * 0.03) * 0.04
	var up := _direction
	var side := up.cross(Vector3.UP if absf(up.y) < 0.95 else Vector3.FORWARD).normalized()
	var forward := side.cross(up).normalized()
	var basis := Basis(side * (1.0 + wobble), up * length, forward * (1.0 + wobble))
	if is_instance_valid(_whip):
		_whip.global_transform = Transform3D(basis, origin + _direction * length * 0.5)
	if is_instance_valid(_tip):
		_tip.global_position = tip

func _end() -> void:
	if is_instance_valid(_whip):
		_whip.queue_free()
	if is_instance_valid(_tip):
		_tip.queue_free()
	_lash = null
	finish()

func cancel() -> void:
	if _lash != null:
		_end()
	else:
		super.cancel()
