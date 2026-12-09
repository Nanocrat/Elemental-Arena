class_name BallLightningExecutor
extends AbilityExecutor
## Ball Lightning: a crackling orb drifts toward the aim, passing through walls and slowly
## homing on the nearest enemy, arcing into anyone close to it (each zap adds Static).
## Press the key again (recast) to detonate it early; it bursts on its own when it fades.

var _bolt: LightningDefinition
var _orb: Node3D
var _core: MeshInstance3D
var _direction: Vector3
var _age: float = 0.0
var _zap_left: float = 0.2
var _loop: AudioStreamPlayer3D
var _prey: Node3D
var _retarget_left: float = 0.0
var danger_center: Vector3
var danger_radius: float = 0.0

func activate(aim: AimContext) -> bool:
	_bolt = definition as LightningDefinition
	if _bolt == null or aim == null or user == null:
		return false
	var origin := user.global_position + Vector3.UP * 1.3 - user.global_transform.basis.z * 0.8
	_direction = aim.direction
	if aim.has_target_position and aim.target_position.distance_to(origin) > 1.0:
		_direction = aim.target_position - origin
	_direction.y = clampf(_direction.normalized().y, -0.25, 0.25)
	_direction = _direction.normalized()
	_build_orb(origin)
	add_to_group(&"danger_zone")
	danger_radius = _bolt.zap_radius
	_loop = Sound.loop(&"electric_loop", _orb, 0.0)
	return true

func can_recast() -> bool:
	return _bolt != null and _age > 0.15

func recast(_aim: AimContext) -> void:
	if can_recast():
		_detonate()

func _physics_process(delta: float) -> void:
	if _bolt == null:
		return
	_age += delta
	# Drifts straight through walls and terrain, slowly curving toward the nearest enemy.
	_retarget_left -= delta
	if _retarget_left <= 0.0:
		_retarget_left = 0.25
		_prey = _nearest_enemy()
	if is_instance_valid(_prey):
		var wanted := (_prey.global_position + Vector3.UP * 1.0 - _orb.global_position).normalized()
		_direction = _direction.slerp(wanted, clampf(HOMING_RATE * delta, 0.0, 1.0)).normalized()
	_orb.global_position += _direction * _bolt.orb_speed * delta
	_core.scale = Vector3.ONE * (1.0 + randf_range(-0.12, 0.12))
	if randf() < 0.5:
		var center := _orb.global_position
		LightningArc.strike(center, center + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized() * randf_range(0.4, 0.9), _bolt.bolt_color, 0.06, 0.02)
	danger_center = _orb.global_position
	_zap_left -= delta
	if _zap_left <= 0.0:
		_zap_left = _bolt.zap_interval
		_zap()
	if _age >= _bolt.orb_lifetime:
		_detonate()

## How quickly the orb turns toward its prey (fraction per second); low, so it can be outrun.
const HOMING_RATE: float = 1.4
const HOMING_RANGE: float = 30.0

func _nearest_enemy() -> Node3D:
	var source := user if is_instance_valid(user) else null
	var best: Node3D
	var best_distance := INF
	for target in CombatQuery.targets_in_sphere(_orb, _orb.global_position, HOMING_RANGE, source):
		if ShadowFx.is_faded(target):
			continue   # Shadow's Fade shakes off homing
		var distance := _orb.global_position.distance_squared_to(target.global_position)
		if distance < best_distance:
			best_distance = distance
			best = target
	return best

func _zap() -> void:
	var source := user if is_instance_valid(user) else null
	for target in CombatQuery.targets_in_sphere(_orb, _orb.global_position, _bolt.zap_radius, source):
		LightningArc.strike(_orb.global_position, target.global_position + Vector3.UP, _bolt.bolt_color, 0.15, 0.04)
		# Plain zaps: a little damage and a Static stack, no push.
		DamageService.apply_hit(target, _bolt.zap_damage, source, Vector3.ZERO, 0.0, 0.0, 0.05, _bolt.bolt_color, 0.4)
		Sound.play(&"zap", target.global_position, -8.0)

func _detonate() -> void:
	if _bolt == null:
		return
	var center := _orb.global_position
	var source := user if is_instance_valid(user) else null
	for target in CombatQuery.targets_in_sphere(_orb, center, _bolt.burst_radius, source):
		LightningArc.strike(center, target.global_position + Vector3.UP, Color.WHITE, 0.25, 0.06)
		DamageService.apply_ability_hit(target, _bolt.burst_damage, source, target.global_position - center, _bolt, _bolt.bolt_color, 1.2)
	for index in range(8):
		var direction := Vector3(randf_range(-1, 1), randf_range(-0.5, 1), randf_range(-1, 1)).normalized()
		LightningArc.strike(center, center + direction * _bolt.burst_radius * randf_range(0.6, 1.0), _bolt.bolt_color, 0.22, 0.05)
	Vfx.ring(center - Vector3.UP * 1.0, _bolt.burst_radius * 1.3, _bolt.bolt_color, 0.3, 0.35)
	Vfx.burst(center, _bolt.bolt_color.lightened(0.3), 40, 9.0, 0.06, 0.35, 0.0, Vector3.UP, 180.0)
	Vfx.flash_light(center, _bolt.bolt_color, 8.0, 10.0, 0.2)
	Sound.play(&"thunder", center, 0.0)
	_end()

func _build_orb(origin: Vector3) -> void:
	_orb = Node3D.new()
	_orb.top_level = true
	get_tree().current_scene.add_child(_orb)
	_orb.global_position = origin
	var core_mesh := SphereMesh.new()
	core_mesh.radius = 0.32
	core_mesh.height = 0.64
	core_mesh.material = Vfx.glow_material(Color(0.95, 0.92, 1.0, 1.0), 4.0, false)
	_core = MeshInstance3D.new()
	_core.mesh = core_mesh
	_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_orb.add_child(_core)
	var halo_mesh := SphereMesh.new()
	halo_mesh.radius = 0.6
	halo_mesh.height = 1.2
	var halo_material := Vfx.glow_material(Color(_bolt.bolt_color, 0.35), 2.0)
	halo_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	halo_mesh.material = halo_material
	var halo := MeshInstance3D.new()
	halo.mesh = halo_mesh
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_orb.add_child(halo)
	var light := OmniLight3D.new()
	light.light_color = _bolt.bolt_color
	light.light_energy = 2.5
	light.omni_range = 5.0
	_orb.add_child(light)
	Vfx.burst(origin, _bolt.bolt_color, 16, 5.0, 0.05, 0.3, 0.0, _direction, 40.0)

func _end() -> void:
	Sound.stop(_loop, 0.05)
	if is_instance_valid(_orb):
		_orb.queue_free()
	_bolt = null
	finish()

func cancel() -> void:
	if _bolt != null:
		_end()
	else:
		super.cancel()
