class_name WaterWhipExecutor
extends AbilityExecutor
## Water's basic attacks: a whip of water grows out of the bender's hand(s) and
## cracks forward (CRACK), swings across in an arc (SWEEP) or crashes down overhead (SLAM).
## Phases: windup -> strike -> hold -> retract. Each target is hit at most once per swing.

const SEGMENTS: int = 18

var _whip: WaterWhipDefinition
var _time: float = 0.0
## Windup, stretched or shortened so the lash lands on the clip's strike frame when measured.
var _windup: float = 0.0
## Flat aim direction and the (slightly pitched) 3D aim used by CRACK.
var _forward: Vector3 = Vector3.FORWARD
var _aim_dir: Vector3 = Vector3.FORWARD
var _slam_point: Vector3
var _sides: Array[int] = []
var _visuals: Array[WaterWhipVisual] = []
var _hit: Dictionary = {}
var _struck: bool = false
var _drip_left: float = 0.0
var _exclusions: Array[RID] = []
var _last_tip: Vector3
## CRACK: the lash stops where it struck someone instead of passing through them.
var _stop_length: float = INF

func activate(aim: AimContext) -> bool:
	_whip = definition as WaterWhipDefinition
	if _whip == null or aim == null or user == null or not user.is_inside_tree():
		return false
	var impact := _whip.impact_delay()
	_windup = maxf(impact - _whip.strike_seconds * 0.75, 0.0) if impact >= 0.0 else _whip.windup_seconds
	_sides.clear()
	if _whip.hand == 0:
		_sides.append_array([1, -1])
	else:
		_sides.append(_whip.hand)
	var forward := -user.global_transform.basis.z
	var direction := aim.direction
	if aim.has_target_position:
		direction = aim.target_position - (user.global_position + Vector3.UP * 1.35)
	if direction.is_zero_approx():
		direction = forward
	direction = direction.normalized()
	_forward = Vector3(direction.x, 0.0, direction.z)
	if _forward.length_squared() < 0.01:
		_forward = Vector3(forward.x, 0.0, forward.z)
	_forward = _forward.normalized()
	_aim_dir = (_forward + Vector3.UP * clampf(direction.y, -0.35, 0.35)).normalized()
	_exclusions = CombatQuery.collect_rids(user)
	if _whip.style == WaterWhipDefinition.Style.SLAM:
		_slam_point = _find_slam_point(aim)
	var root := Vfx.scene_root()
	for _side in _sides:
		var visual := WaterWhipVisual.new(_whip.effect_color, _whip.whip_thickness)
		root.add_child(visual)
		_visuals.append(visual)
	_update(0.0)
	return true

func _physics_process(delta: float) -> void:
	advance(delta)

## Public so tests can step the swing deterministically.
func advance(delta: float) -> void:
	if _whip == null:
		return
	_time += delta
	_update(delta)
	if _whip != null and _time >= _total_time():
		_end()

func _total_time() -> float:
	return _windup + _whip.strike_seconds + _whip.hold_seconds + _whip.retract_seconds

# --- Shape ------------------------------------------------------------------------------

func _update(delta: float) -> void:
	var windup := clampf(_time / maxf(_windup, 0.001), 0.0, 1.0)
	var strike_start := _windup
	var strike := clampf((_time - strike_start) / _whip.strike_seconds, 0.0, 1.0)
	var retract_start := strike_start + _whip.strike_seconds + _whip.hold_seconds
	var retract := clampf((_time - retract_start) / _whip.retract_seconds, 0.0, 1.0)
	var in_strike := _time >= strike_start and strike < 1.0
	var striking_or_holding := _time >= strike_start and _time < retract_start
	for index in range(_sides.size()):
		var side := _sides[index]
		var shape: Array
		match _whip.style:
			WaterWhipDefinition.Style.CRACK:
				shape = _crack_shape(side, windup, strike, retract)
			WaterWhipDefinition.Style.SWEEP:
				shape = _sweep_shape(side, windup, strike, retract)
			_:
				shape = _slam_shape(side, windup, strike, retract)
		var points := _curve(shape[0], shape[1], shape[2], shape[3])
		_visuals[index].draw(points)
		_last_tip = points[points.size() - 1]
		if _whip.style != WaterWhipDefinition.Style.SLAM and (in_strike or (striking_or_holding and _whip.style == WaterWhipDefinition.Style.CRACK)):
			_hit_along(points, shape[4])
	if not _struck and strike >= 1.0 and _time >= strike_start:
		_struck = true
		_on_strike_complete()
	_drip_left -= delta
	if _drip_left <= 0.0 and _time >= strike_start and retract < 0.9:
		_drip_left = 0.05
		Vfx.burst(_last_tip, _whip.effect_color, 3, 2.0, 0.05, 0.35, -10.0, Vector3.DOWN, 70.0)

## Returns [hand, control_bend, tip, wave_amplitude, push_direction].
func _crack_shape(side: int, windup: float, strike: float, retract: float) -> Array:
	var hand := _hand(side, 0.0)
	var right := _right()
	if _time < _windup:
		# The water gathers and curls back over the shoulder.
		var curl := (Vector3.UP * 0.55 - _forward * 0.45 + right * side * 0.1) * windup
		return [hand, Vector3.UP * 0.1, hand + curl, 0.05, _aim_dir]
	var extend := 1.0 - pow(1.0 - strike, 3.0)
	var length := minf(_whip.attack_range * extend, _stop_length) * (1.0 - retract * retract)
	var tip := _clamp_to_walls(hand, hand + _aim_dir * maxf(length, 0.2))
	var slack := 1.0 - extend
	var bend := Vector3.UP * (0.35 * slack * _whip.attack_range * 0.3) + right * side * 0.25 * slack
	if strike >= 1.0:
		# Sags a little while it hangs, more as it's pulled back.
		bend = Vector3.DOWN * (0.18 + 0.5 * retract)
	return [hand, bend, tip, 0.35 * slack + 0.12 * retract, _aim_dir]

func _sweep_shape(side: int, windup: float, strike: float, retract: float) -> Array:
	var hand := _hand(side, 0.0)
	var half := deg_to_rad(_whip.sweep_degrees) * 0.5
	# The whip starts on its own hand's side and swings across to the other.
	var start := -side * half
	var finish := side * half
	var angle: float
	var length: float
	if _time < _windup:
		angle = start * 1.15
		length = _whip.attack_range * 0.45 * windup
	else:
		var eased := strike * strike * (3.0 - 2.0 * strike)
		angle = lerpf(start, finish, eased)
		length = _whip.attack_range * minf(1.0, 0.55 + strike * 1.3) * (1.0 - retract * retract)
	var direction := (_forward.rotated(Vector3.UP, angle) + Vector3.DOWN * 0.06).normalized()
	var swing := Vector3.UP.cross(direction).normalized() * side
	var tip := hand + direction * maxf(length, 0.2)
	# The far end trails behind the swing like a real whip.
	var lag := sin(PI * strike) if _time >= _windup and strike < 1.0 else 0.0
	var bend := -swing * length * 0.35 * lag + Vector3.DOWN * (0.25 * retract)
	return [hand, bend, tip, 0.18 * lag + 0.1 * retract, (swing + direction * 0.6).normalized()]

func _slam_shape(side: int, windup: float, strike: float, retract: float) -> Array:
	var raise := windup if strike <= 0.0 else 1.0 - strike
	var hand := _hand(side, raise)
	var body := user.global_position
	var overhead := body + Vector3.UP * 3.5 - _forward * 1.3
	if _time < _windup:
		var start := body + Vector3.UP * 1.9 + _forward * 0.3
		var eased := 1.0 - pow(1.0 - windup, 2.0)
		return [hand, -_forward * 0.4, start.lerp(overhead, eased), 0.08, _forward]
	if strike < 1.0:
		# Crash down along an arc around the shoulders, accelerating into the ground.
		var pivot := body + Vector3.UP * 1.6
		var swing := strike * strike
		var tip := pivot + (overhead - pivot).slerp(_slam_point - pivot, swing)
		var bend := Vector3.UP * 0.9 * (1.0 - swing) - _forward * 0.6 * sin(PI * swing)
		return [hand, bend, tip, 0.15, _forward]
	var lying := _slam_point.lerp(hand, retract * retract)
	return [hand, Vector3.UP * (0.35 + 0.5 * retract), lying, 0.08 + 0.1 * retract, _forward]

func _hand(side: int, raise: float) -> Vector3:
	return user.global_position + Vector3.UP * (1.35 + 0.75 * raise) + _right() * 0.3 * side \
		+ _forward * (0.3 - 0.35 * raise)

func _right() -> Vector3:
	return _forward.cross(Vector3.UP).normalized()

## Quadratic curve from hand to tip bowed by `bend`, plus a ripple that travels down it.
func _curve(hand: Vector3, bend: Vector3, tip: Vector3, wave: float) -> PackedVector3Array:
	var points := PackedVector3Array()
	var control := (hand + tip) * 0.5 + bend
	var span := tip - hand
	var across := span.cross(Vector3.UP)
	across = across.normalized() if across.length_squared() > 0.0001 else _right()
	var lift := across.cross(span).normalized() if span.length_squared() > 0.0001 else Vector3.UP
	var phase := _time * 26.0
	for index in range(SEGMENTS + 1):
		var s := float(index) / float(SEGMENTS)
		var inv := 1.0 - s
		var point := hand * inv * inv + control * 2.0 * inv * s + tip * s * s
		var envelope := 4.0 * s * inv
		point += (across * sin(s * TAU * 1.5 - phase) + lift * 0.5 * cos(s * TAU - phase)) * wave * envelope
		points.append(point)
	return points

func _clamp_to_walls(from: Vector3, to: Vector3) -> Vector3:
	var hit := user.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(from, to, 1, _exclusions))
	if hit.is_empty() or HealthComponent.find_on(hit.get("collider") as Node) != null:
		return to
	return hit.position

# --- Hits -------------------------------------------------------------------------------

func _hit_along(points: PackedVector3Array, push: Vector3) -> void:
	for index in range(5, points.size(), 2):
		for target in CombatQuery.targets_in_sphere(user, points[index], _whip.hit_radius, user, _whip.melee_collision_mask):
			_strike_target(target, push, points[index])

func _strike_target(target: Node3D, push: Vector3, where: Vector3) -> void:
	var key := target.get_instance_id()
	if _hit.has(key):
		return
	_hit[key] = true
	if DamageService.apply_ability_hit(target, _whip.melee_damage, user, push, _whip, _whip.hit_color):
		if _whip.style == WaterWhipDefinition.Style.CRACK:
			_stop_length = minf(_stop_length, _hand(_sides[0], 0.0).distance_to(where) + 0.25)
		Sound.play(&"water_impact", where, -2.0)
		Vfx.burst(where, _whip.effect_color, 14, 6.0, 0.07, 0.35, -12.0, -push, 70.0)

func _on_strike_complete() -> void:
	match _whip.style:
		WaterWhipDefinition.Style.CRACK:
			# The crack at full reach.
			Vfx.burst(_last_tip, _whip.effect_color, 16, 7.0, 0.06, 0.3, -10.0, _aim_dir, 60.0)
			Vfx.ring(_last_tip, 0.9, _whip.effect_color, 0.2, 0.3)
		WaterWhipDefinition.Style.SLAM:
			_slam_impact()

func _slam_impact() -> void:
	for target in CombatQuery.targets_in_sphere(user, _slam_point + Vector3.UP * 0.6, _whip.impact_radius, user, _whip.melee_collision_mask):
		var push := target.global_position - user.global_position
		_strike_target(target, push, target.global_position + Vector3.UP)
	Sound.play(&"water_splash", _slam_point, 2.0)
	Vfx.ring(_slam_point, _whip.impact_radius * 1.25, _whip.effect_color, 0.4)
	Vfx.burst(_slam_point + Vector3.UP * 0.2, _whip.effect_color, 42, 9.0, 0.1, 0.65, -16.0, Vector3.UP, 55.0)
	Vfx.column(_slam_point, 0.55, 1.6, _whip.effect_color, 0.4)
	var feel := get_tree().root.get_node_or_null(^"GameFeel")
	if feel != null:
		feel.call("shake", 0.3, _slam_point)

func _find_slam_point(aim: AimContext) -> Vector3:
	var reach := _whip.attack_range
	if aim.has_target_position:
		var to_target := aim.target_position - user.global_position
		to_target.y = 0.0
		reach = clampf(to_target.length(), 2.5, _whip.attack_range)
	var spot := user.global_position + _forward * reach
	var ground := CombatQuery.ground_below(user, spot + Vector3.UP * 1.0, user, 4.0, 8.0, 0.3)
	return ground.position if not ground.is_empty() else Vector3(spot.x, user.global_position.y, spot.z)

func _end() -> void:
	for visual in _visuals:
		if is_instance_valid(visual):
			visual.queue_free()
	_visuals.clear()
	_whip = null
	finish()

func cancel() -> void:
	if _whip != null:
		_end()
	else:
		super.cancel()
