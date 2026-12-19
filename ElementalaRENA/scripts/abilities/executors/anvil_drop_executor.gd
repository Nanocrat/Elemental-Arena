class_name AnvilDropExecutor
extends AbilityExecutor
## Anvil Drop (Steel F, 2026-12-19; replaces Crash Down).
## - On the ground: a marker warns for `anvil_warn_seconds` at the aimed spot (within `anvil_range`),
##   then a steel anvil slams down there: `anvil_damage` in `anvil_radius` with knockdown.
## - In the air: Steel rides it down: he dives at `dive_speed`, the anvil comes down with him and the
##   slam adds `anvil_per_speed` x his speed at the cast (Momentum scales the hit again).
## Either way the anvil then stands `anvil_seconds` as solid cover and a Grapple anchor (level
## geometry on layer 1, so the Grapple's anchor rays find it), then sinks away.
## Art: the "Anvil" object of steel_props.glb; until it exists, the Greatsword planted point-down.

const MAX_DIVE_SECONDS: float = 1.5
const FALL_HEIGHT: float = 12.0
## Ahead of Steel when he rides it down, so the anvil lands beside him rather than on him.
const RIDE_AHEAD: float = 1.8
## The body appears a moment after the slam, once the knockback has moved fighters out of it.
const SOLID_DELAY: float = 0.15

## The marker / landing spot of the current drop (tests).
var landing_point: Vector3

var _steel: SteelDefinition
var _movement: CharacterMovement
var _riding: bool = false
var _speed: float = 0.0
var _forward: Vector3 = Vector3.FORWARD
var _left: float = 0.0
var _age: float = 0.0
var _marker: Node3D
var _anvil: Node3D

func activate(aim: AimContext) -> bool:
	_steel = definition as SteelDefinition
	_movement = user as CharacterMovement
	if _steel == null or aim == null or _movement == null or not user.is_inside_tree():
		return false
	_forward = Vector3(aim.direction.x, 0.0, aim.direction.z)
	_forward = _forward.normalized() if _forward.length_squared() > 0.0001 else -user.global_transform.basis.z
	if not _movement.is_on_floor():
		return _start_ride()
	var wanted := aim.target_position if aim.has_target_position else user.global_position + _forward * _steel.anvil_range * 0.5
	var offset := wanted - user.global_position
	offset.y = 0.0
	wanted = user.global_position + offset.limit_length(_steel.anvil_range) + Vector3.UP * (wanted.y - user.global_position.y)
	var ground := CombatQuery.ground_below(user, wanted, user, 3.0, 30.0)
	if ground.is_empty():
		return false
	landing_point = ground.position as Vector3
	_marker = Vfx.telegraph(landing_point, _steel.anvil_radius, _steel.steel_color)
	_anvil = _make_anvil()
	if _anvil != null:
		_anvil.global_position = landing_point + Vector3.UP * FALL_HEIGHT
		var tween := _anvil.create_tween()
		tween.tween_property(_anvil, "global_position", landing_point, _steel.anvil_warn_seconds).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	_left = _steel.anvil_warn_seconds
	Sound.play(&"wind_gust", landing_point + Vector3.UP * 3.0, -4.0, 0.1)
	return true

## In the air: dive down and forward; the anvil rides down beside him.
func _start_ride() -> bool:
	_riding = true
	_speed = _movement.velocity.length()
	if _movement.is_roped():
		_movement.release_rope(false)
	_movement.request_zip((_forward * 0.45 + Vector3.DOWN).normalized(), _steel.dive_speed, MAX_DIVE_SECONDS, _movement.base_speed)
	_left = MAX_DIVE_SECONDS + 0.1
	_anvil = _make_anvil()
	_follow_rider()
	Sound.play(&"wind_gust", user.global_position + Vector3.UP, -2.0, 0.1)
	return true

func _follow_rider() -> void:
	if is_instance_valid(_anvil):
		_anvil.global_position = user.global_position + _forward * RIDE_AHEAD + Vector3.UP * 0.4

func _physics_process(delta: float) -> void:
	if _steel == null:
		return
	if not is_instance_valid(user) or not user.is_inside_tree():
		_abort()
		return
	_left -= delta
	_age += delta
	if _riding:
		_follow_rider()
		if _age > 0.03 and _movement.is_on_floor():
			_movement.stop_zip()
			var ground := CombatQuery.ground_below(user, user.global_position + _forward * RIDE_AHEAD, user, 1.5, 6.0)
			landing_point = ground.position as Vector3 if not ground.is_empty() else user.global_position
			_slam(user.global_position, _steel.anvil_damage + _steel.anvil_per_speed * _speed)
		elif _left <= 0.0:
			_abort()
	elif _left <= 0.0:
		_slam(landing_point, _steel.anvil_damage)

func _slam(center: Vector3, damage: float) -> void:
	var steel := _steel
	_steel = null
	if is_instance_valid(_marker):
		_marker.queue_free()
	for target in SteelMoves.enemies_near(user, center + Vector3.UP * 0.6, steel.anvil_radius):
		DamageService.apply_ability_hit(target, damage, user, target.global_position - center, steel, steel.steel_color)
	Vfx.ring(center, steel.anvil_radius, steel.steel_color, 0.35, 0.45)
	Vfx.burst(center, steel.steel_color, int(24 + _speed), 8.0, 0.06, 0.4, -8.0, Vector3.UP, 70.0, true)
	Sound.play(&"metal_impact", center, 4.0, 0.05)
	var feel := get_tree().root.get_node_or_null(^"GameFeel")
	if feel != null:
		feel.call("shake", clampf(0.3 + _speed * 0.012, 0.3, 0.6), center)
	if is_instance_valid(_anvil):
		_anvil.global_position = landing_point
		_stand(_anvil, steel.anvil_seconds)
		_anvil = null
	finish()

## The anvil turns solid for `seconds`, then sinks into the ground and frees itself.
func _stand(anvil: Node3D, seconds: float) -> void:
	var tween := anvil.create_tween()
	tween.tween_interval(SOLID_DELAY)
	tween.tween_callback(_add_collision.bind(anvil))
	tween.tween_interval(maxf(seconds - SOLID_DELAY, 0.0))
	tween.tween_property(anvil, "global_position", landing_point + Vector3.DOWN * 2.6, 0.6).set_ease(Tween.EASE_IN)
	tween.tween_callback(anvil.queue_free)

static func _add_collision(anvil: Node3D) -> void:
	if not is_instance_valid(anvil) or not anvil.is_inside_tree():
		return
	var body := StaticBody3D.new()
	body.name = "Solid"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = anvil.get_meta(&"solid_size", Vector3(2.0, 1.3, 1.0))
	shape.shape = box
	shape.position = Vector3(0.0, box.size.y * 0.5, 0.0)
	body.add_child(shape)
	anvil.add_child(body)

## The anvil art, facing across his aim. Pivot at the base.
func _make_anvil() -> Node3D:
	var root := Vfx.scene_root()
	if root == null:
		return null
	var holder := Node3D.new()
	holder.name = "SteelAnvil"
	var art := SteelShard.make_prop("Anvil", false)
	if art != null:
		holder.set_meta(&"solid_size", Vector3(2.0, 1.3, 1.0))
	else:
		# Placeholder until the anvil model is approved: the greatsword, huge, planted point-down.
		art = SteelShard.make_prop("Greatsword")
		if art != null:
			art.scale = Vector3.ONE * 2.2
			art.rotation = Vector3(0.0, 0.0, PI)
			art.position = Vector3.UP * 3.2
		holder.set_meta(&"solid_size", Vector3(1.0, 3.2, 0.4))
	if art != null:
		holder.add_child(art)
	root.add_child(holder)
	# Long side across his aim, so it lands as a wall between him and the target.
	holder.look_at_from_position(Vector3.ZERO, _forward, Vector3.UP)
	return holder

func _abort() -> void:
	_steel = null
	if is_instance_valid(_marker):
		_marker.queue_free()
	if is_instance_valid(_anvil):
		_anvil.queue_free()
	finish()

func cancel() -> void:
	if _steel != null:
		_abort()
	else:
		super.cancel()
