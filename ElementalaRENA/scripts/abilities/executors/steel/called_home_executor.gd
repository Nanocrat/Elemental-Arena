class_name CalledHomeExecutor
extends SignatureExecutor
## Called Home (Steel C, D89): blades fall point-down in a line ahead of him and stand there. Pressed again, every blade he
## has in the ground (Shrapnel Fan's too) tears loose and comes home to his hand, through whoever is in between.

const DROP_HEIGHT: float = 7.0
const DROP_SPEED: float = 36.0
const FIRST: float = 2.6
const GAP: float = 0.07
const RECALL_GAP: float = 0.035

var _way: Vector3
var _origin: Vector3
var _wait: float = 0.0
var _dropped: int = 0
var _coming: Array[SteelShard] = []
var _calling: bool = false

func activate(aim: AimContext) -> bool:
	if not ready_up(aim):
		return false
	_way = flat(aim.target_position - body.global_position if aim.has_target_position else aim.direction).normalized()
	if _way.is_zero_approx():
		_way = flat(-body.global_basis.z).normalized()
	_origin = body.global_position
	_wait = maxf(move.impact_delay(), 0.0)
	return true

func is_winding_up() -> bool:
	return _dropped == 0

func can_recast() -> bool:
	return move != null and not _calling and _dropped >= move.count and not SteelShard.planted_for(body).is_empty()

func follow_up() -> StringName:
	if not can_recast():
		return &""
	var hand := body.global_position + Vector3.UP
	for shard in SteelShard.planted_for(body):
		var to := shard.global_position - hand
		for target in enemies(hand + to * 0.5, to.length() * 0.5 + 0.5):
			var at := target.global_position + Vector3.UP
			if at.distance_to(Geometry3D.get_closest_point_to_segment(at, hand, shard.global_position)) < 0.8:
				return &"recast"
	return &""

func recast(_aim: AimContext) -> void:
	if not can_recast():
		return
	_calling = true
	_wait = 0.12
	_coming = SteelShard.planted_for(body)
	_coming.reverse()   # the far ones start last to leave, so they arrive as one long rattle
	act(move.follow_animation, move.follow_animation_speed, false)
	Sound.play(&"blade_ring", body.global_position + Vector3.UP, 0.0, 0.1)

func _physics_process(delta: float) -> void:
	if move == null:
		return
	age += delta
	_wait -= delta
	if _calling:
		while _wait <= 0.0 and not _coming.is_empty():
			_wait += RECALL_GAP
			var shard: Variant = _coming.pop_front()
			if is_instance_valid(shard) and (shard as SteelShard).state == SteelShard.State.PLANTED:
				(shard as SteelShard).recall(move.follow_damage * damage_scale, move)
				SteelMoves.streak((shard as SteelShard).global_position, body.global_position + Vector3.UP, move.tint, 0.2)
		if _coming.is_empty():
			_end()
		return
	while _wait <= 0.0 and _dropped < move.count:
		_wait += GAP
		_drop(_dropped)
		_dropped += 1
	if age >= move.seconds + 1.0:
		_end()

func _drop(index: int) -> void:
	var spot := _origin + _way * (FIRST + index * move.reach / maxf(move.count - 1, 1.0))
	var above := spot + Vector3.UP * DROP_HEIGHT - _way * 1.2
	# Under a roof they fall from just below it.
	var roof := SteelShard.world_ray(body, spot + Vector3.UP * 1.5, above, CombatQuery.collect_rids(body))
	if not roof.is_empty():
		above = roof.position - Vector3.UP * 0.3
	SteelShard.throw(body, above, (spot - above).normalized() * DROP_SPEED, 1.0, move.damage * damage_scale, move, move.seconds, move.tint)
	SteelMoves.streak(above, spot, move.tint, 0.22)

func _end() -> void:
	move = null
	finish()

func cancel() -> void:
	if move != null:
		_end()
	else:
		super.cancel()
