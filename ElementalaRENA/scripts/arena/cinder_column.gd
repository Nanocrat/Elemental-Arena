class_name CinderColumn
extends Node3D
## A basalt column anyone can topple. Struck, it rocks (the warning) and falls away from the striker, crushing
## what it lands on. Beside the lava it comes to rest against the terrace: a bridge, until it burns through. A
## new one rises later. Lightning makes its ore spark.
## The host picks the direction and resolves the hits; every peer topples the same column.

enum Stage { STANDING, ROCKING, FALLING, DOWN, GONE, RISING }

const RADIUS: float = 1.1
const HEIGHT: float = 9.0
const ROCK_SECONDS: float = 0.6
const FALL_SECONDS: float = 0.9
const DOWN_SECONDS: float = 12.0
const GONE_SECONDS: float = 16.0
const RISE_SECONDS: float = 1.6
const DAMAGE: float = 20.0
## The fallen column digs in this deep, so its top can be reached with a hop.
const SINK: float = 0.7
## Bumps lower than this don't hold it up.
const BUMP: float = 0.3
const MAX_REST: float = 0.7
const CHARGE_SECONDS: float = 3.0
const CHARGE_TICK: float = 0.6
const CHARGE_DAMAGE: float = 4.0
const CHARGE_REACH: float = 3.4
const DUST: Color = Color(0.5, 0.47, 0.52)
const SPARK: Color = Color(0.6, 0.8, 1.0)

var stage: Stage = Stage.STANDING

var _clock: float = 0.0
var _way: Vector3 = Vector3.RIGHT
## Angle above level at which it comes to rest (on a terrace edge, a rock), found by the host.
var _rest: float = 0.0
var _striker: CharacterMovement
var _visual := Node3D.new()
var _body: StaticBody3D
var _layer: int = 0
var _body_home: Transform3D
var _zones: Array[ValleyHazard] = []
var _look: ShaderMaterial
var _charge_left: float = 0.0
var _charge_tick: float = 0.0
var _charger: CharacterMovement

## `at` is the middle of its foot, `block` the collision block and `look` what is seen.
func setup(at: Vector3, block: MeshInstance3D, look: MeshInstance3D) -> void:
	global_position = at
	_body = block.find_children("*", "StaticBody3D", true, false)[0] as StaticBody3D
	_body.reparent(self)
	_layer = _body.collision_layer
	_body_home = _body.transform
	add_child(_visual)
	Vfx.glide(_visual)
	look.reparent(_visual)
	if look != block:
		_look = look.get_surface_override_material(0).duplicate() as ShaderMaterial
		look.set_surface_override_material(0, _look)
	add_to_group(&"structures")
	var health := HealthComponent.new()
	health.name = "HealthComponent"
	health.maximum_health = 1000.0
	add_child(health)
	health.damaged.connect(func(_amount: float, source: Node) -> void:
		health.reset_to_full.call_deferred()
		topple(DamageService.find_movement(source)))

## Topples it away from `striker` (host or offline only).
func topple(striker: CharacterMovement) -> void:
	if stage != Stage.STANDING or not multiplayer.is_server():
		return
	var way := global_position - striker.global_position if striker != null else Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))
	way.y = 0.0
	way = way.normalized() if way.length() > 0.1 else Vector3.RIGHT
	_topple.rpc(way, _find_rest(way), striker.get_path() if striker != null else NodePath())

func _find_rest(way: Vector3) -> float:
	var rest := 0.0
	var space := get_world_3d().direct_space_state
	for step in range(2, 18):
		var out := HEIGHT * step / 17.0
		var from := global_position + way * (RADIUS + out)
		var query := PhysicsRayQueryParameters3D.create(from + Vector3.UP * 6.0, from + Vector3.DOWN * 0.2, 1, [_body.get_rid()])
		for node in get_tree().get_nodes_in_group(&"fighters"):
			if node is CollisionObject3D:
				query.exclude += [(node as CollisionObject3D).get_rid()]
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			rest = maxf(rest, atan2((hit.position as Vector3).y - global_position.y - BUMP, out))
	return minf(rest, MAX_REST)

@rpc("authority", "call_local", "reliable")
func _topple(way: Vector3, rest: float, striker: NodePath) -> void:
	stage = Stage.ROCKING
	_clock = 0.0
	_way = way
	_rest = rest
	_striker = get_node_or_null(striker) as CharacterMovement if not striker.is_empty() else null
	for t: float in [0.2, 0.55, 0.9]:
		var zone := ValleyHazard.make(self, _foot().lerp(_tip(), t), RADIUS + 0.9)
		zone.user = _striker
		_zones.append(zone)
	Sound.play(&"stone_slide", global_position, 3.0)
	Vfx.burst(global_position + way, DUST, 22, 4.0, 0.2, 0.9, -3.0, Vector3.UP, 85.0)

## The two ends of the column's middle line once it lies down.
func _foot() -> Vector3:
	return global_position + _way * RADIUS + Vector3.UP * (RADIUS - SINK)

func _tip() -> Vector3:
	return _foot() + (_way * cos(_rest) + Vector3.UP * sin(_rest)) * HEIGHT

## Tipped over its edge by `angle`, `sunk` metres into the ground.
func _tilted(angle: float, sunk: float = 0.0) -> Transform3D:
	var edge := _way * RADIUS
	return Transform3D(Basis.IDENTITY, edge + Vector3.DOWN * sunk) * Transform3D(Basis(Vector3.UP.cross(_way).normalized(), angle), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -edge)

func _physics_process(delta: float) -> void:
	_clock += delta
	match stage:
		Stage.ROCKING:
			_visual.transform = _tilted(absf(sin(_clock * 14.0)) * 0.025 + _clock * 0.03)
			if _clock >= ROCK_SECONDS:
				stage = Stage.FALLING
				_clock = 0.0
				_body.collision_layer = 0
				Sound.play(&"rock_crack", global_position, 4.0)
		Stage.FALLING:
			var t := minf(_clock / FALL_SECONDS, 1.0)
			_visual.transform = _tilted(lerpf(0.02, PI * 0.5 - _rest, t * t * t), SINK * t * t * t)
			if t >= 1.0:
				_land()
		Stage.DOWN:
			if _clock >= DOWN_SECONDS:
				_crumble()
		Stage.GONE:
			if _clock >= GONE_SECONDS and multiplayer.is_server():
				_clock -= 0.5
				if _is_clear():
					_regrow.rpc()
		Stage.RISING:
			var t := minf(_clock / RISE_SECONDS, 1.0)
			_visual.position = Vector3.DOWN * HEIGHT * (1.0 - t) * (1.0 - t)
			if t >= 1.0:
				stage = Stage.STANDING
				_visual.transform = Transform3D.IDENTITY
				_body.transform = _body_home
				_body.collision_layer = _layer
	if _charge_left > 0.0:
		_spark(delta)

func _land() -> void:
	stage = Stage.DOWN
	_clock = 0.0
	for zone in _zones:
		zone.queue_free()
	_zones.clear()
	_body.transform = _visual.transform * _body_home
	_body.collision_layer = _layer
	Sound.play(&"boulder_impact", _foot().lerp(_tip(), 0.6), 5.0)
	ValleyHazard.shake(self, 0.6, _foot().lerp(_tip(), 0.5))
	for t: float in [0.15, 0.5, 0.85]:
		var at := _foot().lerp(_tip(), t)
		Vfx.burst(at, DUST, 26, 6.0, 0.25, 0.9, -5.0, Vector3.UP, 85.0)
	for node in get_tree().get_nodes_in_group(&"fighters"):
		var fighter := node as CharacterMovement
		if fighter == null:
			continue
		var middle := fighter.global_position + Vector3.UP * 0.9
		var on := Geometry3D.get_closest_point_to_segment(middle, _foot(), _tip())
		if on.distance_to(middle) > RADIUS + 0.7:
			continue
		var side := _way.cross(Vector3.UP)
		if side.dot(middle - on) < 0.0:
			side = -side
		var health := HealthComponent.find_on(fighter)
		if fighter != _striker and health != null and DamageService.can_damage(_striker, health):
			ValleyHazard.strike(fighter, DAMAGE, self, side, 5.0, 2.0, 0.5, DUST, 1.2)
		if not fighter.net_puppet:                              # out from under it, to the nearer side
			fighter.global_position += side * maxf(RADIUS + 0.7 - side.dot(middle - on), 0.0)

func _crumble() -> void:
	stage = Stage.GONE
	_clock = 0.0
	_visual.visible = false
	_body.collision_layer = 0
	for t: float in [0.1, 0.4, 0.7, 1.0]:
		var at := _foot().lerp(_tip(), t)
		Vfx.burst(at, Color(0.34, 0.31, 0.38), 24, 6.0, 0.24, 0.9, -14.0, Vector3.UP, 120.0, true)
	Sound.play(&"rock_crack", _foot().lerp(_tip(), 0.5), 3.0)

func _is_clear() -> bool:
	for node in get_tree().get_nodes_in_group(&"fighters"):
		var offset := (node as Node3D).global_position - global_position
		if Vector2(offset.x, offset.z).length() < RADIUS + 1.2:
			return false
	return true

@rpc("authority", "call_local", "reliable")
func _regrow() -> void:
	stage = Stage.RISING
	_clock = 0.0
	_visual.transform = Transform3D(Basis.IDENTITY, Vector3.DOWN * HEIGHT)
	_visual.reset_physics_interpolation()
	_visual.visible = true
	Sound.play(&"earth_rumble", global_position, 0.0)
	Vfx.burst(global_position, DUST, 26, 4.0, 0.25, 1.0, -4.0, Vector3.UP, 85.0)

# --- Sparking ore ------------------------------------------------------------------------

@rpc("authority", "call_local", "reliable")
func charge(charger: NodePath) -> void:
	_charger = get_node_or_null(charger) as CharacterMovement
	_charge_left = CHARGE_SECONDS
	_charge_tick = 0.2
	Vfx.flash_light(global_position + Vector3.UP * 3.0, SPARK, 5.0, 10.0, 0.4)
	Sound.play(&"thunder", global_position, -4.0, 0.1)

func is_charged() -> bool:
	return _charge_left > 0.0

func _spark(delta: float) -> void:
	_charge_left -= delta
	_charge_tick -= delta
	if _look != null:
		_look.set_shader_parameter("charge", clampf(_charge_left * 2.0, 0.0, 1.0))
	if _charge_tick > 0.0 or stage == Stage.GONE:
		return
	_charge_tick = CHARGE_TICK
	var from := _foot() if stage == Stage.DOWN else global_position
	var to := _tip() if stage == Stage.DOWN else global_position + Vector3.UP * HEIGHT
	Vfx.burst(from.lerp(to, randf_range(0.1, 0.6)), SPARK, 14, 5.0, 0.06, 0.25, 0.0, Vector3.UP, 180.0, false, &"lightning")
	Sound.play(&"zap", global_position, -6.0, 0.2)
	for node in get_tree().get_nodes_in_group(&"fighters"):
		var fighter := node as CharacterMovement
		if fighter == null or fighter == _charger or not DamageService.can_damage(_charger, HealthComponent.find_on(fighter)):
			continue
		var middle := fighter.global_position + Vector3.UP * 0.9
		if Geometry3D.get_closest_point_to_segment(middle, from, to).distance_to(middle) > CHARGE_REACH:
			continue
		Vfx.burst(middle, SPARK, 14, 5.0, 0.06, 0.25, 0.0, Vector3.UP, 180.0, false, &"lightning")
		ValleyHazard.strike(fighter, CHARGE_DAMAGE, self, Vector3.ZERO, 0.0, 0.0, 0.2, SPARK)
