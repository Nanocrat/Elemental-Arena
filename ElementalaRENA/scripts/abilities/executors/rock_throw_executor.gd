class_name RockThrowExecutor
extends ProjectileAbilityExecutor
## Rips a rock out of the ground beside the bender, holds it for a beat, then hurls it at the aim point.

var _rock: RockThrowDefinition
var _projectile: ElementalProjectile
var _aim: AimContext
var _start: Vector3
var _hold: Vector3
var _elapsed: float = 0.0
## Rise time: up to the clip's strike frame when measured, else the definition's rise_seconds.
var _rise: float = 0.12

func activate(aim: AimContext) -> bool:
	_rock = definition as RockThrowDefinition
	if _rock != null:
		var impact := _rock.impact_delay()
		_rise = maxf(impact, 0.05) if impact >= 0.0 else _rock.rise_seconds
	if _rock == null or user == null or aim == null or definition.projectile_scene == null:
		return false
	_projectile = create_projectile()
	if _projectile == null:
		return false
	_aim = aim
	var forward := horizontal_aim_direction(aim)
	var right := forward.cross(Vector3.UP).normalized()
	var base := user.global_position + forward * _rock.forward_offset + right * _rock.side_offset
	var ground := CombatQuery.ground_below(user, base, user, 1.5, 4.0)
	var ground_y: float = (ground.position as Vector3).y if not ground.is_empty() else user.global_position.y
	_start = Vector3(base.x, ground_y - 0.5, base.z)
	_hold = Vector3(base.x, user.global_position.y + _rock.hold_height, base.z)
	_projectile.hold()
	get_tree().current_scene.add_child(_projectile)
	_projectile.global_position = _start
	Sound.play(&"rock_crack", _start, -8.0 + 6.0 * definition.projectile_scale)
	Vfx.burst(Vector3(base.x, ground_y + 0.05, base.z), _rock.dust_color, int(8 * definition.projectile_scale), 4.0, 0.1 * definition.projectile_scale, 0.5, -12.0, Vector3.UP, 45.0, true)
	return true

func is_winding_up() -> bool:
	return _projectile != null

func _physics_process(delta: float) -> void:
	if _projectile == null:
		return
	if not is_instance_valid(_projectile):
		finish()
		return
	_elapsed += delta
	var t := clampf(_elapsed / _rise, 0.0, 1.0)
	var eased := 1.0 - pow(1.0 - t, 3.0)
	_projectile.global_position = _start.lerp(_hold, eased)
	_projectile.rotate_y(delta * 8.0)
	if t < 1.0:
		return
	_projectile.launch(launch_velocity(_hold, _aim))
	Sound.play(&"whoosh", _hold, -4.0 + 3.0 * definition.projectile_scale)
	if _rock.launch_shake > 0.0:
		var feel := get_tree().root.get_node_or_null(^"GameFeel")
		if feel != null:
			feel.call("shake", _rock.launch_shake, _hold)
	_projectile = null
	finish()

func cancel() -> void:
	if is_instance_valid(_projectile):
		_projectile.queue_free()
	super.cancel()
