class_name ClosedCircuitExecutor
extends SignatureExecutor
## Closed Circuit (Lightning F, D89): two fingers to the floor, and from there every step he takes lays live wire. Pressed
## again he rides it back to where it began, burning whoever stands on it. An enemy inside the loop when it closes takes
## the whole charge instead.

const SPACING: float = 0.35
const MAX_POINTS: int = 160
const RIDE_SPEED: float = 90.0
const MAX_RIDE: float = 0.3

var _points := PackedVector3Array()
var _wire: GroundStroke
var _gap: GroundStroke
var _post: VfxPlayer
var _riding: bool = false
var _ride: PackedVector3Array
var _ride_length: float = 0.0
var _ridden: float = 0.0
var _ride_speed: float = RIDE_SPEED
var _rig: Node3D

func activate(aim: AimContext) -> bool:
	if not ready_up(aim) or not body.is_grounded():
		return false
	_points.append(ground(body.global_position) + Vector3.UP * 0.06)
	_wire = GroundStroke.make(&"lightning", 0.34)
	_gap = GroundStroke.make(&"lightning", 0.12)
	_post = VfxSpawner.play(VfxSpawner.load_recipe("lightning/stack"), Transform3D(Basis(), _points[0] + Vector3.UP * 0.4), 1.6)
	VfxSpawner.play_at("lightning/ring", _points[0], 1.0)
	return _wire != null

func can_recast() -> bool:
	return move != null and not _riding and age > 0.35 and _points.size() > 3

## Enemies inside the loop the wire makes with the line back to its start.
func enclosed() -> Array[Node3D]:
	var inside: Array[Node3D] = []
	if _points.size() < 6:
		return inside
	var loop := PackedVector2Array()
	for point in _points:
		loop.append(Vector2(point.x, point.z))
	for target in enemies(body.global_position, move.reach):
		if Geometry2D.is_point_in_polygon(Vector2(target.global_position.x, target.global_position.z), loop):
			inside.append(target)
	return inside

func _on_wire() -> Array[Node3D]:
	var touching: Array[Node3D] = []
	for target in enemies(body.global_position, move.reach):
		var at := target.global_position
		for index in range(_points.size()):
			if flat(_points[index] - at).length() <= move.radius and absf(_points[index].y - at.y) < 2.0:
				touching.append(target)
				break
	return touching

func follow_up() -> StringName:
	return &"recast" if can_recast() and (not enclosed().is_empty() or not _on_wire().is_empty()) else &""

func recast(_aim: AimContext) -> void:
	if not can_recast() or body.is_staggered() or body.is_frozen():
		return
	var inside := enclosed()
	for target in _on_wire():
		if not inside.has(target):
			LightningArc.strike(target.global_position, target.global_position + Vector3.UP * 1.6, move.tint, 0.25, 0.08)
			strike(target, move.damage, target.global_position - body.global_position)
	for target in inside:
		var at := target.global_position
		for index in range(6):
			LightningArc.strike(_points[(_points.size() - 1) * index / 5], at + Vector3.UP, move.tint, 0.3, 0.07)
		VfxSpawner.play_at("lightning/storm_strike", at, 1.6)
		VfxSpawner.play_at("lightning/thunderclap_ground", at, 2.4)
		Sound.play(&"thunder", at, 2.0)
		strike(target, move.follow_damage, Vector3.ZERO, 1.8)
	_ride = _points.duplicate()
	_ride.reverse()
	for index in range(_ride.size() - 1):
		_ride_length += _ride[index].distance_to(_ride[index + 1])
	_ride_speed = maxf(RIDE_SPEED, _ride_length / MAX_RIDE)
	_riding = true
	_rig = body.get_node_or_null("VisualRig") as Node3D
	if _rig != null:
		_rig.visible = false
	var duel := Duelist.of(body)
	if duel != null:
		duel.evade(MAX_RIDE + 0.05)
	FlipbookFx.play(&"blink_strike", body.global_position, 2.4)
	Sound.play(&"lightning_blink", body.global_position, 2.0)

func _physics_process(delta: float) -> void:
	if move == null:
		return
	age += delta
	if _riding:
		_ride_on(delta)
		return
	if age >= move.seconds:
		_end()
		return
	var here := ground(body.global_position) + Vector3.UP * 0.06
	if here.distance_to(_points[_points.size() - 1]) >= SPACING and _points.size() < MAX_POINTS:
		_points.append(here)
	var live := 1.0 if enclosed().is_empty() else 0.75 + 0.25 * sin(age * 30.0)
	_wire.draw(_points, minf(live, (move.seconds - age) * 2.0), 0.34 if live == 1.0 else 0.6)
	_gap.draw(PackedVector3Array([here, (here + _points[0]) * 0.5, _points[0]]), 0.35)

func _ride_on(delta: float) -> void:
	_ridden += _ride_speed * delta
	var left := _ridden
	var at := _ride[_ride.size() - 1]
	for index in range(_ride.size() - 1):
		var length := _ride[index].distance_to(_ride[index + 1])
		if left <= length:
			at = _ride[index].lerp(_ride[index + 1], left / maxf(length, 0.001))
			break
		left -= length
	if not body.net_puppet:
		LightningArc.strike(body.global_position + Vector3.UP, at + Vector3.UP, move.tint, 0.14, 0.07)
		body.global_position = at
		body.velocity = Vector3.ZERO
	if _ridden >= _ride_length:
		_arrive()

func _arrive() -> void:
	var at := _points[0]
	_show_rig()
	act(move.follow_animation, move.follow_animation_speed)
	FlipbookFx.play(&"blink_arrive", at + Vector3.UP, 2.2)
	Vfx.flash_light(at + Vector3.UP, move.tint, 4.0, 5.0, 0.15)
	Sound.play(&"zap", at, 2.0)
	_end()

func _show_rig() -> void:
	if is_instance_valid(_rig):
		_rig.visible = true
	_rig = null

func _end() -> void:
	move = null
	_show_rig()
	if is_instance_valid(_wire):
		_wire.dry(_points, 0.4)
	if is_instance_valid(_gap):
		_gap.queue_free()
	if is_instance_valid(_post):
		_post.stop(0.2)
	finish()

func cancel() -> void:
	if move != null:
		_end()
	else:
		super.cancel()

func _exit_tree() -> void:
	_show_rig()
	if is_instance_valid(_post):
		_post.stop(0.1)
	if move != null:
		if is_instance_valid(_wire):
			_wire.queue_free()
		if is_instance_valid(_gap):
			_gap.queue_free()
