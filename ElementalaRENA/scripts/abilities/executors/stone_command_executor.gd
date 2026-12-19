class_name StoneCommandExecutor
extends AbilityExecutor
## Stone Command: takes hold of the caster's Stone Wall or Pillar Leap pillar (MovableStone) nearest the aim. Releasing C before
## `hold_threshold` shoves it away; holding past it drags it back toward the caster until C is
## released or it arrives. A moving wall that meets a fighter crashes into them (damage and
## knockback, the wall shatters); meeting another wall or solid level geometry shatters it too.

enum Mode { GRIP, PUSH, PULL }

var _command: StoneCommandDefinition
var _wall: MovableStone
var _mode: Mode = Mode.GRIP
var _held: float = 0.0
var _released: bool = false
var _travelled: float = 0.0
var _direction: Vector3 = Vector3.ZERO

func activate(aim: AimContext) -> bool:
	_command = definition as StoneCommandDefinition
	if _command == null or user == null or aim == null:
		return false
	_wall = find_wall(user, aim.direction, _command)
	if _wall == null:
		return false
	# Grip flash: the wall shudders so it's clear which one answered.
	var color := _wall.get_stone_color()
	Vfx.burst(_wall.global_position + Vector3.UP * 0.3, color, 14, 4.0, 0.14, 0.5, -10.0, Vector3.UP, 80.0, true)
	Sound.play(&"earth_rumble", _wall.global_position, -4.0)
	return true

func release(_aim: AimContext) -> void:
	_released = true
	if _mode == Mode.GRIP:
		_start(Mode.PUSH)
	elif _mode == Mode.PULL:
		finish()

func cancel() -> void:
	_wall = null
	super.cancel()

func _physics_process(delta: float) -> void:
	if _command == null:
		return
	if _wall == null or not is_instance_valid(_wall) or _wall.is_crumbling() or not is_instance_valid(user):
		finish()
		return
	match _mode:
		Mode.GRIP:
			_held += delta
			if _held >= _command.hold_threshold:
				_start(Mode.PULL)
		Mode.PUSH:
			_slide(_command.push_speed * delta)
			if is_instance_valid(_wall) and _travelled >= _command.push_distance:
				_settle()
		Mode.PULL:
			var to_user := user.global_position - _wall.global_position
			to_user.y = 0.0
			if to_user.length() <= _command.pull_stop_distance:
				_settle()
				return
			_direction = to_user.normalized()
			_slide(minf(_command.pull_speed * delta, to_user.length() - _command.pull_stop_distance))

func _start(mode: Mode) -> void:
	_mode = mode
	var away := _wall.global_position - user.global_position
	away.y = 0.0
	if away.length_squared() < 0.01:
		away = -user.global_transform.basis.z
	_direction = away.normalized() * (1.0 if mode == Mode.PUSH else -1.0)
	var rig := user.get_node_or_null("VisualRig") as PlayerAnimationController
	if rig != null:
		rig.play_action(&"bend/double_push" if mode == Mode.PUSH else &"bend/ground_pull", 1.4, false)
	Sound.play(&"stone_slide", _wall.global_position + Vector3.UP, 2.0)

## Moves the wall `step` metres along _direction on the ground, crashing on contact.
func _slide(step: float) -> void:
	if step <= 0.0:
		return
	var blocker := _blocked_by_level(step)
	var target := _wall.global_position + _direction * step
	var ground := CombatQuery.ground_below(_wall, target, _wall, 2.0, 6.0)
	if not blocker.is_empty() or ground.is_empty():
		_crash(null, blocker.get("collider") as Node3D)
		return
	_wall.move_to(ground.position)
	_travelled += step
	if int(_travelled * 2.0) != int((_travelled - step) * 2.0):
		Vfx.burst(_wall.global_position, _wall.get_stone_color(), 6, 3.0, 0.12, 0.45, -10.0, Vector3.UP, 70.0, true)
	var victim := _fighter_in_path()
	if victim != null:
		_crash(victim, null)
		return
	var other := _stone_in_path()
	if other != null:
		_crash(null, other)

func _fighter_in_path() -> Node3D:
	var source := user if is_instance_valid(user) else null
	for point in _wall.footprint_points():
		for target in CombatQuery.targets_in_sphere(_wall, point, _wall.get_thickness() * 0.5 + 0.5, source):
			return target
	return null

## Another wall or pillar the moving wall has run into.
func _stone_in_path() -> Node3D:
	var reach := _wall.get_thickness() + 0.4
	for node in get_tree().get_nodes_in_group(StoneWall.BREAKABLE_GROUP):
		var stone := node as Node3D
		if stone == null or stone == _wall or stone.is_queued_for_deletion():
			continue
		var stone_points: Array[Vector3] = [stone.global_position + Vector3.UP]
		if stone is StoneWall:
			stone_points = (stone as StoneWall).footprint_points()
		for mine in _wall.footprint_points():
			for theirs in stone_points:
				var gap := theirs - mine
				gap.y = 0.0
				if gap.length() < reach and gap.dot(_direction) > -0.2:
					return stone
	return null

## Solid level geometry (not fighters, not stone) straight ahead at chest height.
func _blocked_by_level(step: float) -> Dictionary:
	var space := _wall.get_world_3d().direct_space_state
	var exclude := CombatQuery.collect_rids(_wall)
	if is_instance_valid(user):
		exclude.append_array(CombatQuery.collect_rids(user))
	for point in [_wall.footprint_points()[0], _wall.footprint_points()[2], _wall.footprint_points()[4]]:
		var from: Vector3 = point + Vector3.UP * 0.4
		var query := PhysicsRayQueryParameters3D.create(from, from + _direction * (_wall.get_thickness() * 0.5 + step + 0.1))
		query.exclude = exclude
		query.collision_mask = 1
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			continue
		var collider := hit.get("collider") as Node
		if HealthComponent.find_on(collider) != null:
			continue  # fighters and props are handled as crash victims
		return hit
	return {}

## The wall shatters against a fighter (who takes the hit) or another stone (which shatters too).
func _crash(victim: Node3D, other: Node3D) -> void:
	var wall := _wall
	_wall = null
	var color := wall.get_stone_color()
	if victim != null:
		DamageService.apply_ability_hit(victim, _command.crash_damage, user, _direction, _command, color.lightened(0.3), 1.3)
	if other != null and other.is_in_group(StoneWall.BREAKABLE_GROUP):
		StoneWall.smash(other, null)
	StoneWall.smash(wall, null)
	finish()

## Stops moving and stays standing where it is.
func _settle() -> void:
	if is_instance_valid(_wall):
		Vfx.burst(_wall.global_position, _wall.get_stone_color(), 12, 4.0, 0.14, 0.5, -10.0, Vector3.UP, 80.0, true)
		Sound.play(&"rock_crack", _wall.global_position + Vector3.UP, -6.0)
	_wall = null
	finish()

## The caster's own movable wall or pillar that best matches the aim: inside the aim cone and in range,
## nearest first; if none is in the cone, the nearest in range.
static func find_wall(caster: Node3D, aim_direction: Vector3, command: StoneCommandDefinition) -> MovableStone:
	var flat_aim := Vector3(aim_direction.x, 0.0, aim_direction.z)
	flat_aim = flat_aim.normalized() if flat_aim.length_squared() > 0.0001 else -caster.global_transform.basis.z
	var best: MovableStone = null
	var best_score := INF
	for node in caster.get_tree().get_nodes_in_group(StoneWall.BREAKABLE_GROUP):
		var wall := node as MovableStone
		if wall == null or wall.get_source() != caster or not wall.is_movable():
			continue
		var offset := wall.global_position - caster.global_position
		offset.y = 0.0
		var distance := offset.length()
		if distance > command.command_range:
			continue
		var in_cone := distance < 0.5 or offset.normalized().dot(flat_aim) >= command.aim_cone
		var score := distance + (0.0 if in_cone else 1000.0)
		if score < best_score:
			best_score = score
			best = wall
	return best
