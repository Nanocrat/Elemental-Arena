class_name ShrapnelFanExecutor
extends AbilityExecutor
## Shrapnel Fan (Steel Q, D56): throws a fan of blades on the cast's strike frame. Each one that
## lands hurts (and Magnetizes); every blade plants where it stops, for Rail Ride, Recall,
## Blade Wave and Reforge to use.

var _steel: SteelDefinition
var _aim: AimContext
var _left: float = 0.0

func activate(aim: AimContext) -> bool:
	_steel = definition as SteelDefinition
	if _steel == null or aim == null or user == null or not user.is_inside_tree():
		return false
	_aim = aim
	_left = maxf(_steel.impact_delay(), 0.0)
	if _left <= 0.0:
		_throw()
	return true

func _physics_process(delta: float) -> void:
	if _aim == null:
		return
	_left -= delta
	if _left <= 0.0:
		_throw()

func _throw() -> void:
	var aim := _aim
	_aim = null
	if is_instance_valid(user) and user.is_inside_tree():
		var forward := aim.direction
		forward.y = clampf(forward.y, -0.25, 0.35)
		forward = forward.normalized()
		var spawn := user.global_position + Vector3.UP * _steel.projectile_spawn_height + Vector3(forward.x, 0.0, forward.z).normalized() * _steel.projectile_spawn_distance
		var count := maxi(_steel.blade_count, 1)
		for index in range(count):
			var t := 0.0 if count == 1 else float(index) / float(count - 1) - 0.5
			var direction := forward.rotated(Vector3.UP, deg_to_rad(_steel.fan_degrees) * t)
			SteelShard.throw(user, spawn, direction * _steel.projectile_speed, _steel.projectile_lifetime,
				_steel.projectile_damage, _steel, _steel.plant_seconds, _steel.steel_color)
		Sound.play(&"blade_ring", spawn, -6.0, 0.15)
	finish()
