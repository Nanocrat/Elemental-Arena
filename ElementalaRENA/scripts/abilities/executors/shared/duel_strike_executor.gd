class_name DuelStrikeExecutor
extends AbilityExecutor
## Runs a DuelStrikeDefinition: rushes the target, lands its blows on time and draws them. A stagger
## before the last blow breaks the move off (FINISHER excepted: nothing moves the target then either).

## A falling slam drops this fast after a short hover, and gives up after this long without ground.
const FALL_SPEED: float = 30.0
const HOVER_SECONDS: float = 0.16
const FALL_LIMIT: float = 1.6
## Targets this far off the aim are still picked to rush at.
const PICK_CONE: float = 40.0
## Blows before the last hold their target this long.
const LINK_STUN: float = 0.38

var _strike: DuelStrikeDefinition
var _movement: CharacterMovement
var _target: CharacterMovement
var _forward: Vector3 = Vector3.FORWARD
var _elapsed: float = 0.0
var _next_hit: int = 0
var _next_effect: int = 0
var _travelled: float = 0.0
## FALL: seconds since touching down (below 0 while still in the air).
var _landed: float = -1.0
var _falling: bool = false
## Fighters each blow has already hit.
var _struck: Dictionary = {}
var _effects: Array[Dictionary] = []

func activate(aim: AimContext) -> bool:
	_strike = definition as DuelStrikeDefinition
	_movement = user as CharacterMovement
	if _strike == null or _movement == null or aim == null:
		return false
	_forward = aim.target_position - user.global_position if aim.has_target_position else aim.direction
	_forward.y = 0.0
	_forward = _forward.normalized() if _forward.length_squared() > 0.001 else -user.global_basis.z
	_target = _pick_target(aim)
	if _target != null and _flat_to(_target).length_squared() > 0.01:
		_forward = _flat_to(_target).normalized()
	_effects = _strike.effects.duplicate()
	_effects.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.t) < float(b.t))
	_movement.face_direction(_forward, _strike.duration)
	if _strike.kind == DuelStrikeDefinition.Kind.FALL:
		if _movement.is_grounded():
			return false
		_movement.hang(HOVER_SECONDS)
		if not _movement.net_puppet:
			_movement.velocity = Vector3(_movement.velocity.x * 0.3, maxf(_movement.velocity.y, 2.0), _movement.velocity.z * 0.3)
	else:
		_movement.begin_swing(0.12, _strike.duration)
	if _strike.kind == DuelStrikeDefinition.Kind.HEAVY:
		DuelFx.warn(user, _strike.hit_times[_strike.hit_times.size() - 1])
	elif _strike.kind == DuelStrikeDefinition.Kind.FINISHER:
		_begin_finisher()
	if not _strike.trail_bones.is_empty():
		DuelFx.trail(user, _strike.trail_bones, _strike.duration, _strike.color, _strike.trail_width)
	Sound.play(_strike.swing_sound, user.global_position + Vector3.UP, -3.0, 0.08)
	return true

func _pick_target(aim: AimContext) -> CharacterMovement:
	if _strike.kind == DuelStrikeDefinition.Kind.FINISHER:
		var victim := aim.hit_node as CharacterMovement
		if victim == null and aim.has_target_position:
			for node in get_tree().get_nodes_in_group(&"fighters"):
				var body := node as CharacterMovement
				if body != null and body != user and body.global_position.distance_to(aim.target_position) < 2.0:
					victim = body
		return victim
	return AutoAim.find_blow_target(user, _forward, _strike.reach + _strike.lunge_distance + 1.5, PICK_CONE)

func _begin_finisher() -> void:
	var last := _strike.hit_times[_strike.hit_times.size() - 1]
	user.set_meta(&"armor_until", GameClock.now_msec() + int((last + 0.2) * 1000.0))
	var duel := Duelist.of(_target) if _target != null else null
	if duel != null and not _movement.net_puppet:
		duel.take_finisher(last + 0.15)
	var own := Duelist.of(user)
	if own != null:
		own.add_flow(Duelist.FLOW_FINISH)
	DuelFx.finisher_begins(user, _target, last)

func _flat_to(other: Node3D) -> Vector3:
	var offset := other.global_position - user.global_position
	offset.y = 0.0
	return offset

func is_winding_up() -> bool:
	return _strike != null and _next_hit == 0

func seconds_to_impact() -> float:
	if _strike == null or _next_hit >= _strike.hit_times.size():
		return INF
	if _strike.kind == DuelStrikeDefinition.Kind.FALL and _landed < 0.0:
		return 0.25 if _falling else INF
	return _strike.hit_times[_next_hit] - _clock()

func commits() -> bool:
	return _strike != null and _next_hit < _strike.hit_times.size()

func threat_range() -> float:
	return _strike.reach + _strike.radius + _strike.lunge_distance * 0.6

## Seconds the blows and effects are timed by.
func _clock() -> float:
	return _landed if _strike.kind == DuelStrikeDefinition.Kind.FALL else _elapsed

func _physics_process(delta: float) -> void:
	if _strike == null:
		return
	delta = paced(delta)
	_elapsed += delta
	if not _movement.net_puppet and _movement.is_staggered() and _strike.kind != DuelStrikeDefinition.Kind.FINISHER:
		_break_off()
		return
	if _strike.kind == DuelStrikeDefinition.Kind.FALL:
		_fall(delta)
		if _strike == null or _landed < 0.0:
			return
	else:
		_rush(delta)
	var clock := _clock()
	while _next_effect < _effects.size() and clock >= float(_effects[_next_effect].t):
		_draw_effect(_effects[_next_effect])
		_next_effect += 1
	while _next_hit < _strike.hit_times.size() and clock >= _strike.hit_times[_next_hit]:
		_land(_next_hit)
		_next_hit += 1
	if _next_hit >= _strike.hit_times.size() and _next_effect >= _effects.size():
		finish()

func _exit_tree() -> void:
	var rig := DuelFx.rig_of(user) if is_instance_valid(user) else null
	if rig != null and _falling and _landed < 0.0:
		rig.pause_pose(false)

func _break_off() -> void:
	var combo := user.get_node_or_null("BasicAttackComboController") as BasicAttackComboController
	if combo != null:
		combo.wind_up_cut.emit(definition.ability_id)
	_movement.end_swing()
	finish()

func _rush(delta: float) -> void:
	if _movement.net_puppet or _elapsed < _strike.lunge_from or _elapsed > _strike.lunge_until or _strike.lunge_distance <= 0.0:
		return
	var speed := _strike.lunge_distance / maxf(_strike.lunge_until - _strike.lunge_from, 0.05)
	if is_instance_valid(_target) and not AutoAim.is_dodging(_target):
		var offset := _flat_to(_target)
		if offset.length() <= _strike.stop_distance:
			_movement.velocity.x = 0.0
			_movement.velocity.z = 0.0
			return
		_forward = offset.normalized()
		_movement.face_direction(_forward, maxf(_strike.duration - _elapsed, 0.1))
	if _travelled >= _strike.lunge_distance:
		return
	_travelled += speed * delta
	_movement.velocity.x = _forward.x * speed
	_movement.velocity.z = _forward.z * speed

func _fall(delta: float) -> void:
	if _landed >= 0.0:
		_landed += delta
		return
	if _elapsed < HOVER_SECONDS:
		return
	var rig := DuelFx.rig_of(user)
	if not _falling and rig != null:
		rig.pause_pose(true)   # raised over the head until the ground is there
	_falling = true
	if _movement.is_grounded():
		_landed = 0.0
		if rig != null:
			rig.pause_pose(false)
		_movement.begin_swing(0.12, 0.35)
		return
	if _elapsed > FALL_LIMIT:
		finish()
		return
	if not _movement.net_puppet:
		var drift := Vector3.ZERO
		if is_instance_valid(_target):
			drift = _flat_to(_target)
			drift = drift.normalized() * minf(drift.length() * 6.0, 9.0) if drift.length() > _strike.radius * 0.5 else Vector3.ZERO
		_movement.velocity = Vector3(drift.x, -FALL_SPEED, drift.z)

func _land(index: int) -> void:
	var last := index == _strike.hit_times.size() - 1
	var victims := _victims()
	var any := false
	for victim in victims:
		var key := "%d:%d" % [index, victim.get_instance_id()]
		if _struck.has(key):
			continue
		_struck[key] = true
		var amount := (_strike.hit_damage[index] if index < _strike.hit_damage.size() else 0.0) * damage_scale
		var push := _forward if _strike.shape == DuelStrikeDefinition.Shape.FRONT else victim.global_position - user.global_position
		if last:
			DamageService.pending_strain = _strike.strain
			any = DamageService.apply_ability_hit(victim, amount, user, push, definition, _strike.color) or any
			DamageService.pending_strain = 0.0
		else:
			any = DamageService.apply_link_hit(victim, amount, user, push, definition, LINK_STUN) or any
	if last:
		Sound.play(_strike.strike_sound, user.global_position + _forward, 0.0, 0.06)
		if _strike.kind == DuelStrikeDefinition.Kind.FINISHER:
			DuelFx.finisher_lands(user, _target, _strike.color)
	if any:
		DuelFx.bite(user, 0.09 if last else 0.045, last)

func _victims() -> Array[Node3D]:
	var found: Array[Node3D] = []
	if _strike.kind == DuelStrikeDefinition.Kind.FINISHER:
		if is_instance_valid(_target):
			found.append(_target)
		return found
	var from := user.global_position + Vector3.UP
	if _strike.shape == DuelStrikeDefinition.Shape.AROUND:
		found.assign(CombatQuery.targets_in_sphere(user, from, _strike.radius, user))
		return found
	var steps := maxi(ceili(_strike.reach / maxf(_strike.radius, 0.3)), 1)
	for step in range(steps):
		var at := from + _forward * minf(_strike.radius * 0.7 + step * _strike.radius, _strike.reach)
		for victim in CombatQuery.targets_in_sphere(user, at, _strike.radius, user):
			if not found.has(victim):
				found.append(victim)
	return found

func _draw_effect(effect: Dictionary) -> void:
	DuelFx.draw(user, _forward, effect, user.global_position + _forward * float(effect.get("f", 0.0)) + Vector3.UP * float(effect.get("u", 0.0)))
