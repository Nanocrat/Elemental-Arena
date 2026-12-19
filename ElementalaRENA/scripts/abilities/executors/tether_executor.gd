class_name TetherExecutor
extends AbilityExecutor
## Tether (Steel C, D56 rework 2026-12-17): fires a cable at the enemy nearest the aim. It flies at
## `cable_speed` toward where they stood; if they're still within `latch_radius` when it arrives,
## they're tied to the nearest wall or pillar (within `anchor_search`, else a stake in the ground)
## for `tether_seconds`: they can't get further from the anchor than they were
## (CharacterMovement.leash_to). Steel passing through the cable fast (`clothesline_speed`) yanks
## them into the anchor (a wall splat when it's a wall).
## Fails (no cooldown) with no enemy in front. The leash is applied by each fighter's own machine.

const STAKE_LENGTH: float = 3.0
const CLOTHESLINE_REACH: float = 1.0
const CLOTHESLINE_COOLDOWN: float = 0.8

var _steel: SteelDefinition
var _target: Node3D
var _tip: Vector3
var _aim_point: Vector3
var _flying: bool = true
var _anchor: Vector3
var _left: float = 0.0
var _clothesline_ready: float = 0.0
var _cable: MeshInstance3D
var _stake: Node3D

func activate(aim: AimContext) -> bool:
	_steel = definition as SteelDefinition
	if _steel == null or aim == null or user == null or not user.is_inside_tree():
		return false
	_target = SteelMoves.pick_enemy(user, aim, _steel.reach, 0.6)
	if _target == null:
		return false
	_tip = user.global_position + Vector3.UP * 1.3
	_aim_point = _target.global_position + Vector3.UP
	_cable = _make_cable()
	Sound.play(&"blade_ring", _tip, -4.0, 0.1)
	return true

func _physics_process(delta: float) -> void:
	if _steel == null:
		return
	if not is_instance_valid(_target) or not is_instance_valid(user):
		_end()
		return
	if _flying:
		_fly(delta)
	else:
		_hold(delta)

func _fly(delta: float) -> void:
	var to := _aim_point - _tip
	var step := _steel.cable_speed * delta
	var hand := user.global_position + Vector3.UP * 1.3
	if to.length() > step:
		_tip += to.normalized() * step
		_set_cable(hand, _tip)
		return
	_tip = _aim_point
	var chest := _target.global_position + Vector3.UP
	if chest.distance_to(_tip) > _steel.latch_radius:
		Vfx.burst(_tip, _steel.steel_color, 8, 2.5, 0.04, 0.25, 0.0, Vector3.UP, 180.0)
		_end()   # dodged
		return
	_latch()

func _latch() -> void:
	_flying = false
	var found := _find_anchor()
	var target_body := _target as CharacterMovement
	var length := STAKE_LENGTH
	if found.is_empty():
		_anchor = _target.global_position
	else:
		_anchor = found.position as Vector3
		var flat := _target.global_position - _anchor
		flat.y = 0.0
		length = clampf(flat.length(), 1.5, _steel.tether_max_length)
	if target_body != null:
		target_body.leash_to(_anchor, length, _steel.tether_seconds)
	_left = _steel.tether_seconds
	DamageService.apply_ability_hit(_target, _steel.tether_damage, user, Vector3.ZERO, _steel, _steel.steel_color)
	_stake = SteelShard.make_prop("Shard")
	if _stake != null:
		Vfx.scene_root().add_child(_stake)
		_stake.scale = Vector3.ONE * 1.6
		_stake.global_position = _anchor
	Sound.play(&"metal_impact", _anchor + Vector3.UP, -2.0, 0.1)

## The nearest wall or pillar around the enemy (horizontal rays from chest height); {} when none.
func _find_anchor() -> Dictionary:
	var chest := _target.global_position + Vector3.UP
	var exclude := CombatQuery.collect_rids(_target)
	exclude.append_array(CombatQuery.collect_rids(user))
	var best: Dictionary = {}
	var best_distance := INF
	for index in range(12):
		var direction := Vector3.FORWARD.rotated(Vector3.UP, TAU * index / 12.0)
		var hit := SteelShard.world_ray(_target, chest, chest + direction * _steel.anchor_search, exclude)
		if hit.is_empty():
			continue
		var distance := chest.distance_to(hit.position as Vector3)
		if distance < best_distance:
			best_distance = distance
			best = hit
	return best

func _hold(delta: float) -> void:
	_left -= delta
	_clothesline_ready -= delta
	var chest := _target.global_position + Vector3.UP
	var anchor_point := _anchor + Vector3.UP * (1.0 if _stake == null else 0.2)
	_set_cable(anchor_point, chest)
	if is_instance_valid(_stake):
		var along := (chest - anchor_point).normalized()
		_stake.look_at(_stake.global_position - along, Vector3.UP if absf(along.y) < 0.98 else Vector3.FORWARD)
	var steel_body := user as CharacterMovement
	if steel_body != null and _clothesline_ready <= 0.0 and steel_body.velocity.length() >= _steel.clothesline_speed:
		var me := user.global_position + Vector3.UP
		var closest := Geometry3D.get_closest_point_to_segment(me, anchor_point, chest)
		if me.distance_to(closest) < CLOTHESLINE_REACH:
			_clothesline_ready = CLOTHESLINE_COOLDOWN
			var toward := _anchor - _target.global_position
			DamageService.apply_hit(_target, _steel.clothesline_damage, user, toward, _steel.clothesline_force, 3.0, 0.6,
				_steel.steel_color, 1.6)
			Vfx.burst(closest, _steel.steel_color, 18, 6.0, 0.05, 0.3, 0.0, Vector3.UP, 180.0)
			Sound.play(&"metal_impact", closest, 0.0, 0.1)
	if _left <= 0.0:
		_end()

func _make_cable() -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.025
	mesh.bottom_radius = 0.025
	mesh.height = 1.0
	mesh.radial_segments = 6
	mesh.rings = 1
	mesh.material = Vfx.glow_material(Color(_steel.steel_color, 0.95), 2.0, false)
	var cable := MeshInstance3D.new()
	cable.mesh = mesh
	cable.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Vfx.scene_root().add_child(cable)
	return cable

func _set_cable(from: Vector3, to: Vector3) -> void:
	if not is_instance_valid(_cable):
		return
	_cable.scale = Vector3.ONE
	SteelMoves.orient_between(_cable, from, to)
	_cable.scale = Vector3(1.0, maxf(from.distance_to(to), 0.01), 1.0)

func _end() -> void:
	if _steel == null:
		return
	_steel = null
	if not _flying and is_instance_valid(_target):
		var target_body := _target as CharacterMovement
		if target_body != null:
			target_body.release_leash()
	if is_instance_valid(_cable):
		_cable.queue_free()
	if is_instance_valid(_stake):
		_stake.queue_free()
	finish()

func cancel() -> void:
	if _steel != null:
		_end()
	else:
		super.cancel()
