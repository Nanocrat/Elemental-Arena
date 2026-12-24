class_name StoneWallExecutor
extends AbilityExecutor
## Raises a solid, wall-runnable stone wall at the aimed point. Older walls crumble past the limit.

static var _walls_by_user: Dictionary = {}

func activate(aim: AimContext) -> bool:
	var wall_definition := definition as StoneWallDefinition
	if wall_definition == null or aim == null or user == null:
		return false
	var point := aim.target_position if aim.has_target_position else aim.origin + aim.direction * wall_definition.max_range
	var offset := point - user.global_position
	offset.y = 0.0
	if offset.length() < 0.1:
		offset = -user.global_transform.basis.z
	var facing := offset.normalized()
	var distance := clampf(offset.length(), wall_definition.min_distance, wall_definition.max_range)
	var ground := CombatQuery.ground_below(user, user.global_position + facing * distance, null, 6.0, 30.0)
	if ground.is_empty():
		return false
	var wall := StoneWall.new()
	wall.name = StoneWall.stone_name("StoneWall", user)
	wall.configure(user, wall_definition, ground.position, facing)
	get_tree().current_scene.add_child(wall)
	_track(wall, wall_definition.max_walls)
	finish()
	return true

func _track(wall: Node3D, max_walls: int) -> void:
	var key := user.get_instance_id()
	var walls: Array = _walls_by_user.get(key, [])
	walls = walls.filter(func(existing: Variant) -> bool: return is_instance_valid(existing) and not (existing as StoneWall).is_crumbling())
	walls.append(wall)
	while max_walls > 0 and walls.size() > max_walls:
		(walls.pop_front() as StoneWall).crumble()
	_walls_by_user[key] = walls
