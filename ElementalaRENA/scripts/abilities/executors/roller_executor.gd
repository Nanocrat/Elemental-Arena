class_name RollerExecutor
extends AbilityExecutor
## Rolls a boulder along the ground in the aim direction; each fighter it touches is hit once.

var _roller: RollerDefinition
var _boulder: Node3D
var _direction: Vector3
var _elapsed: float = 0.0
var _hit_ids: Dictionary = {}

func activate(aim: AimContext) -> bool:
	_roller = definition as RollerDefinition
	if _roller == null or aim == null or user == null:
		return false
	_direction = aim.target_position - user.global_position if aim.has_target_position else aim.direction
	_direction.y = 0.0
	_direction = _direction.normalized() if not _direction.is_zero_approx() else -user.global_transform.basis.z
	var start := user.global_position + _direction * 1.6
	var ground := CombatQuery.ground_below(user, start, user, 2.0, 6.0)
	if ground.is_empty():
		return false
	_boulder = Node3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = _roller.boulder_radius
	mesh.height = _roller.boulder_radius * 2.0
	mesh.radial_segments = 8
	mesh.rings = 5
	mesh.material = Vfx.rock_material(_roller.stone_color)
	var visual := MeshInstance3D.new()
	visual.name = "Rock"
	visual.mesh = mesh
	visual.scale = Vector3(1.0, 0.92, 1.05)
	_boulder.add_child(visual)
	get_tree().current_scene.add_child(_boulder)
	_boulder.global_position = (ground.position as Vector3) + Vector3.UP * _roller.boulder_radius
	Vfx.burst(_boulder.global_position, _roller.stone_color, 16, 5.0, 0.14, 0.6, -12.0, Vector3.UP, 60.0, true)
	Sound.play(&"earth_rumble", _boulder.global_position, 0.0)
	return true

func _physics_process(delta: float) -> void:
	if _roller == null:
		return
	_elapsed += delta
	if not is_instance_valid(_boulder):
		_stop()
		return
	var step := _direction * _roller.roll_speed * delta
	var space := _boulder.get_world_3d().direct_space_state
	var exclusions := CombatQuery.collect_rids(user)
	var wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(_boulder.global_position, _boulder.global_position + _direction * (_roller.boulder_radius + step.length()), 1, exclusions))
	if (not wall.is_empty() and HealthComponent.find_on(wall.get("collider") as Node) == null) or _elapsed >= _roller.roll_duration:
		_shatter()
		return
	var next := _boulder.global_position + step
	var ground := CombatQuery.ground_below(user, next, user, 2.0, 6.0)
	if not ground.is_empty():
		next.y = (ground.position as Vector3).y + _roller.boulder_radius
	_boulder.global_position = next
	var rock := _boulder.get_node("Rock") as Node3D
	rock.rotate(_direction.cross(Vector3.DOWN).normalized(), step.length() / _roller.boulder_radius)
	if int(_elapsed * 10.0) % 2 == 0:
		Vfx.burst(next - Vector3.UP * _roller.boulder_radius * 0.8, _roller.stone_color.lightened(0.3), 3, 2.0, 0.08, 0.4, -6.0, Vector3.UP, 60.0, true)
	for target in CombatQuery.targets_in_sphere(user, next, _roller.boulder_radius + 0.35, user):
		var id := target.get_instance_id()
		if _hit_ids.has(id):
			continue
		_hit_ids[id] = true
		var push := _direction + (target.global_position - next).slide(_direction).normalized() * 0.5
		DamageService.apply_ability_hit(target, _roller.roll_damage, user, push, _roller, _roller.stone_color.lightened(0.3))
		Sound.play(&"rock_crack", next, 2.0)

func _shatter() -> void:
	if is_instance_valid(_boulder):
		Vfx.burst(_boulder.global_position, _roller.stone_color, 30, 7.0, 0.18, 0.8, -14.0, Vector3.UP, 80.0, true)
		Sound.play(&"rock_crack", _boulder.global_position, 2.0)
		_boulder.queue_free()
	_stop()

func _stop() -> void:
	_roller = null
	finish()

func cancel() -> void:
	if is_instance_valid(_boulder):
		_boulder.queue_free()
	super.cancel()
