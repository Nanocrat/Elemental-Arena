class_name WreckingSwingExecutor
extends AbilityExecutor
## Wrecking Swing (Steel E, 2026-12-19; replaces Reel). The payoff for swinging:
## - On a rope: Steel becomes a spinning steel ball for the rest of the swing and
##   `wreck_fling_seconds` after he lets go (at most `wreck_seconds`). Anyone he passes within
##   `wreck_radius` while moving at `wreck_min_speed` or faster takes `wreck_damage` (Momentum scales
##   it) and is knocked along his path. Each enemy is hit once per cast.
## - Off the rope: a short rolling dash along his movement (or aim) that hits the same way.

const SPIN_BLADES: int = 3
const SPIN_RADIUS: float = 0.85
const SPIN_RATE: float = 14.0

var _steel: SteelDefinition
var _movement: CharacterMovement
var _left: float = 0.0
var _after_rope: float = -1.0
var _dashing: bool = false
var _spin: float = 0.0
var _hit: Dictionary = {}
var _blades: Array[Node3D] = []
var _glow: OmniLight3D

func activate(aim: AimContext) -> bool:
	_steel = definition as SteelDefinition
	_movement = user as CharacterMovement
	if _steel == null or aim == null or _movement == null or not user.is_inside_tree():
		return false
	if _movement.is_roped():
		_left = _steel.wreck_seconds
	else:
		var forward := _movement.get_move_direction()
		if forward.is_zero_approx():
			forward = aim.direction
		forward.y = 0.0
		forward = forward.normalized() if not forward.is_zero_approx() else -user.global_transform.basis.z
		_movement.face_direction(forward, _steel.wreck_dash_seconds + 0.1)
		_movement.request_dash(forward, _steel.wreck_dash_speed, _steel.wreck_dash_seconds, _movement.base_speed)
		_movement.dash_style = &"roll"
		_dashing = true
		_left = _steel.wreck_dash_seconds + 0.15
	_build_ball()
	Sound.play(&"blade_ring", user.global_position + Vector3.UP, -2.0, 0.1)
	return true

func _physics_process(delta: float) -> void:
	if _steel == null:
		return
	if not is_instance_valid(user) or not user.is_inside_tree():
		_end()
		return
	_left -= delta
	if not _dashing:
		# The ball lasts while he swings, plus a short window for the fling.
		if _movement.is_roped():
			_after_rope = -1.0
		elif _after_rope < 0.0:
			_after_rope = _steel.wreck_fling_seconds
		else:
			_after_rope -= delta
			if _after_rope <= 0.0:
				_end()
				return
	if _left <= 0.0:
		_end()
		return
	_update_ball(delta)
	if _movement.velocity.length() >= _steel.wreck_min_speed:
		_strike()

## Hits every enemy in reach that this cast hasn't hit yet, shoving them along his velocity.
func _strike() -> void:
	var center := user.global_position + Vector3.UP
	var along := _movement.velocity
	along.y = 0.0
	for target in SteelMoves.enemies_near(user, center, _steel.wreck_radius):
		var id := target.get_instance_id()
		if _hit.has(id):
			continue
		_hit[id] = true
		var push := along if along.length_squared() > 0.01 else target.global_position - user.global_position
		DamageService.apply_hit(target, _steel.wreck_damage, user, push, _steel.wreck_force, 4.0, 0.4, _steel.steel_color, 1.3)
		Vfx.burst(target.global_position + Vector3.UP, _steel.steel_color, 16, 6.0, 0.06, 0.35, -6.0, push.normalized(), 50.0)
		Sound.play(&"metal_impact", target.global_position + Vector3.UP, 0.0, 0.1)

## The ball: a few blades spinning tight around him, lit from inside.
func _build_ball() -> void:
	var root := Vfx.scene_root()
	if root == null:
		return
	for index in range(SPIN_BLADES):
		var blade := SteelShard.make_prop("Shard")
		if blade == null:
			break
		blade.scale = Vector3.ONE * 1.6
		root.add_child(blade)
		_blades.append(blade)
	_glow = OmniLight3D.new()
	_glow.light_color = _steel.steel_color
	_glow.light_energy = 1.4
	_glow.omni_range = 3.0
	_glow.shadow_enabled = false
	root.add_child(_glow)
	_update_ball(0.0)

func _update_ball(delta: float) -> void:
	_spin += delta * SPIN_RATE
	var center := user.global_position + Vector3.UP
	var axis := _movement.velocity.cross(Vector3.UP)
	axis = axis.normalized() if axis.length_squared() > 0.01 else user.global_transform.basis.x
	for index in range(_blades.size()):
		var blade := _blades[index]
		if not is_instance_valid(blade):
			continue
		var angle := _spin + TAU * float(index) / float(_blades.size())
		# Rolls around the axis across his path, like a wheel going his way.
		var offset := Vector3.UP.rotated(axis, angle) * SPIN_RADIUS
		blade.global_position = center + offset
		var tangent := offset.cross(axis).normalized()
		if tangent.length_squared() > 0.01:
			blade.look_at(blade.global_position + tangent, offset.normalized())
	if is_instance_valid(_glow):
		_glow.global_position = center
	if randf() < 0.5:
		Vfx.burst(center, _steel.steel_color, 2, 1.5, 0.04, 0.25, 0.0, -_movement.velocity.normalized() if _movement.velocity.length_squared() > 0.01 else Vector3.UP, 30.0)

func _end() -> void:
	if _steel == null:
		return
	_steel = null
	for blade in _blades:
		if is_instance_valid(blade):
			Vfx.burst(blade.global_position, Color(0.62, 0.8, 1.0), 4, 2.5, 0.04, 0.2, 0.0, Vector3.UP, 180.0)
			blade.queue_free()
	_blades.clear()
	if is_instance_valid(_glow):
		_glow.queue_free()
	finish()

func cancel() -> void:
	if _steel != null:
		_end()
	else:
		super.cancel()
