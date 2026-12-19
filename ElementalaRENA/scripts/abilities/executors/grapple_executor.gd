class_name GrappleExecutor
extends AbilityExecutor
## Grapple (Steel RMB, D56, swing rework 2026-12-17), Spider-Man style:
## - Hold to swing, let go to fling (CharacterMovement.release_rope carries the speed on). A press
##   shorter than `tap_seconds` zips to exactly where the crosshair points instead (any surface, any
##   height, within reach; with nothing in reach, `reach` metres along the aim). Pressed on the
##   ground, the rope only attaches once the press outlasts a tap, so a tap never hops him up first.
## - The anchor picks itself: rays fan out above and ahead of where he aims and the best high hit
##   wins (walls, pillars, terrace edges, blades stuck in walls); with nothing in reach a magnetic
##   spike hangs in the air `spike_ahead` / `spike_height` away, so he can swing anywhere.
## - An enemy close to the aim line is hooked instead: Steel is pulled to them (a small hit).
## - A lasso wind-up first (`lasso_seconds`, playtest 2026-12-19): the hook flies only after it, using
##   the aim of the press; a release during the wind-up still counts as a tap. One charge, 5 s cooldown.

const PITCHES: Array[float] = [70.0, 55.0, 40.0, 25.0]
const YAWS: Array[float] = [0.0, -18.0, 18.0, -36.0, 36.0]
## An anchor must sit at least this high above the hand and this far away.
const MIN_HEIGHT: float = 1.5
const MIN_DISTANCE: float = 4.0

var _steel: SteelDefinition
var _movement: CharacterMovement
var _rope: MeshInstance3D
var _hook: Node3D
var _anchor: Vector3
var _left: float = 0.0
var _held: float = 0.0
## Where the crosshair pointed at the press (the tap's zip target); _has_tap_point false = nothing.
var _tap_point: Vector3
var _has_tap_point: bool = false
## Pressed on the ground: the rope attaches only once the press outlasts `tap_seconds`.
var _rope_pending: bool = false
var _spike: bool = false
## The press's aim, thrown once the lasso wind-up ends; null after the throw.
var _pending_aim: AimContext
var _released_early: bool = false
var _spin_left: float = 0.0

func activate(aim: AimContext) -> bool:
	_steel = definition as SteelDefinition
	_movement = user as CharacterMovement
	if _steel == null or aim == null or _movement == null or not user.is_inside_tree():
		return false
	_pending_aim = aim
	_left = _steel.lasso_seconds + _steel.rope_seconds + _steel.tap_seconds + 0.2
	Sound.play(&"whoosh", user.global_position + Vector3.UP, -6.0, 0.1)
	return true

## The lasso is out: hook an enemy, or find the anchor (tap zip or swing as before).
func _throw(aim: AimContext) -> void:
	_pending_aim = null
	var hand := user.global_position + Vector3.UP * CharacterMovement.ROPE_HAND_HEIGHT
	var enemy := _enemy_on_line(aim)
	if enemy != null:
		_hook_enemy(enemy, hand)
		return
	var exclude := CombatQuery.collect_rids(user)
	var far_end := aim.origin + aim.direction.normalized() * (_steel.reach + aim.origin.distance_to(hand))
	var aimed := SteelShard.world_ray(user, aim.origin, far_end, exclude)
	if not aimed.is_empty() and (aimed.position as Vector3).distance_to(hand) <= _steel.reach:
		_tap_point = aimed.position as Vector3
	else:
		# Nothing within reach under the crosshair: the tap still goes that way, as far as reach allows.
		_tap_point = hand + (far_end - hand).limit_length(_steel.reach)
	_has_tap_point = true
	var found := _find_anchor(aim, hand)
	if found.is_empty():
		_spike = true
		_anchor = hand + _flat_forward(aim) * _steel.spike_ahead + Vector3.UP * _steel.spike_height
	else:
		_anchor = found.position as Vector3
	if _released_early:
		_disconnect()
		_zip_to(_tap_point, 1.2)
		_end()
		return
	if _movement.is_on_floor():
		# From the ground the rope waits until the press is clearly a hold: attaching hops him up
		# toward the anchor, which used to throw every tap upward before the zip started.
		_rope_pending = true
	else:
		_attach()

## Hangs Steel on the rope at `_anchor` (the swing proper).
func _attach() -> void:
	_rope_pending = false
	_movement.attach_rope(_anchor, _steel.rope_seconds)
	if not _movement.net_puppet:
		_movement.rope_ended.connect(_on_rope_ended)
	_build_rope(_spike)
	Sound.play(&"blade_ring", _anchor, -4.0, 0.1)
	Vfx.burst(_anchor, _steel.steel_color, 10, 3.0, 0.04, 0.25, 0.0, Vector3.DOWN, 60.0)

func _flat_forward(aim: AimContext) -> Vector3:
	var flat := Vector3(aim.direction.x, 0.0, aim.direction.z)
	if flat.length_squared() < 0.0001:
		flat = -user.global_transform.basis.z
		flat.y = 0.0
	return flat.normalized()

## The best anchor above and ahead: high, forward, close to where he aims. {} when none.
func _find_anchor(aim: AimContext, hand: Vector3) -> Dictionary:
	var flat := _flat_forward(aim)
	var exclude := CombatQuery.collect_rids(user)
	var best: Dictionary = {}
	var best_score := -INF
	var candidates: Array[Vector3] = []
	# Where he actually aims counts too (aiming high at a ledge picks that ledge).
	if aim.direction.y > 0.1:
		candidates.append(aim.direction.normalized())
	for pitch in PITCHES:
		for yaw in YAWS:
			var p := deg_to_rad(pitch)
			candidates.append((flat.rotated(Vector3.UP, deg_to_rad(yaw)) * cos(p) + Vector3.UP * sin(p)).normalized())
	for index in range(candidates.size()):
		var direction := candidates[index]
		var hit := SteelShard.world_ray(user, hand, hand + direction * _steel.reach, exclude)
		if hit.is_empty():
			continue
		var point := hit.position as Vector3
		var height := point.y - hand.y
		var distance := hand.distance_to(point)
		if height < MIN_HEIGHT or distance < MIN_DISTANCE:
			continue
		var score := height * 0.4 + (point - hand).dot(flat) * 0.6 + (2.0 if index == 0 and aim.direction.y > 0.1 else 0.0)
		if score > best_score:
			best_score = score
			best = hit
	# Blades stuck high in walls are anchors too.
	for blade in SteelShard.planted_for(user):
		var point := blade.global_position
		var height := point.y - hand.y
		var distance := hand.distance_to(point)
		if height < MIN_HEIGHT or distance < MIN_DISTANCE or distance > _steel.reach:
			continue
		var score := height * 0.4 + (point - hand).dot(flat) * 0.6 + 1.0
		if score > best_score:
			best_score = score
			best = {"position": point}
	return best

## An enemy close to the aim line within reach (the AI aims straight at its target).
func _enemy_on_line(aim: AimContext) -> Node3D:
	var best: Node3D
	var best_dot := cos(deg_to_rad(6.0))
	var forward := aim.direction.normalized()
	for target in SteelMoves.enemies_near(user, user.global_position, _steel.reach):
		var to := (target.global_position + Vector3.UP - aim.origin).normalized()
		var dot := to.dot(forward)
		if dot > best_dot:
			best_dot = dot
			best = target
	return best

func _hook_enemy(enemy: Node3D, hand: Vector3) -> bool:
	var chest := enemy.global_position + Vector3.UP
	SteelMoves.streak(hand, chest, _steel.steel_color, 0.3)
	Sound.play(&"metal_impact", chest, -4.0, 0.1)
	DamageService.apply_ability_hit(enemy, _steel.hook_damage, user, Vector3.ZERO, _steel, _steel.steel_color)
	_zip_to(chest, 1.6)
	finish()
	return true

## A straight zip toward `point`, stopping `short` of it.
func _zip_to(point: Vector3, short: float) -> void:
	var to := point - (user.global_position + Vector3.UP)
	var travel := maxf(to.length() - short, 0.0)
	if travel > 0.3:
		var seconds := travel / _steel.travel_speed
		_movement.face_direction(Vector3(to.x, 0.0, to.z), seconds + 0.15)
		_movement.request_zip(to, _steel.travel_speed, seconds, _movement.base_speed * 1.5)

## Let go of the key: a quick tap zips to the crosshair point, a hold flings him off the swing.
func release(_aim: AimContext) -> void:
	if _steel == null:
		return
	if _pending_aim != null:
		_released_early = true
	elif _held - _steel.lasso_seconds < _steel.tap_seconds:
		var target := _tap_point if _has_tap_point else _anchor
		_disconnect()
		_movement.release_rope(false)
		_zip_to(target, 1.2)
		_end()
	elif _rope_pending:
		_end()
	elif _movement.is_roped():
		_movement.release_rope(true)
	else:
		_end()

func can_recast() -> bool:
	return false

func _on_rope_ended() -> void:
	if _movement.is_roped():
		return
	Sound.play(&"wind_gust", user.global_position + Vector3.UP, -8.0, 0.15)
	_end()

func _physics_process(delta: float) -> void:
	if _steel == null:
		return
	_held += delta
	_left -= delta
	if _left <= 0.0 or not is_instance_valid(user):
		_end()
		return
	if _pending_aim != null:
		_spin_left -= delta
		if _spin_left <= 0.0:
			# The spinning lasso: a ring of sparks circling over his hand.
			_spin_left = 0.07
			var angle := _held * 18.0
			var spot := user.global_position + Vector3(cos(angle) * 0.6, CharacterMovement.ROPE_HAND_HEIGHT + 0.5, sin(angle) * 0.6)
			Vfx.burst(spot, _steel.steel_color, 3, 1.0, 0.05, 0.18, 0.0)
		if _held >= _steel.lasso_seconds:
			_throw(_pending_aim)
		return
	if _rope_pending:
		if _held - _steel.lasso_seconds >= _steel.tap_seconds:
			_attach()
		return
	_update_rope()

func _build_rope(spike: bool) -> void:
	var root := Vfx.scene_root()
	if root == null:
		return
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.022
	mesh.bottom_radius = 0.022
	mesh.height = 1.0
	mesh.radial_segments = 6
	mesh.rings = 1
	mesh.material = Vfx.glow_material(Color(_steel.steel_color, 0.9), 1.6, false)
	_rope = MeshInstance3D.new()
	_rope.mesh = mesh
	_rope.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(_rope)
	_hook = SteelShard.make_prop("Shard")
	if _hook != null:
		root.add_child(_hook)
		_hook.global_position = _anchor
		if spike:
			# The hanging magnetic spike: bigger, glowing, point down.
			_hook.scale = Vector3.ONE * 2.2
			var glow := OmniLight3D.new()
			glow.light_color = _steel.steel_color
			glow.light_energy = 1.5
			glow.omni_range = 3.0
			glow.shadow_enabled = false
			_hook.add_child(glow)
	_update_rope()

func _update_rope() -> void:
	if not is_instance_valid(_rope):
		return
	var hand := user.global_position + Vector3.UP * CharacterMovement.ROPE_HAND_HEIGHT
	var length := hand.distance_to(_anchor)
	_rope.scale = Vector3.ONE
	SteelMoves.orient_between(_rope, hand, _anchor)
	_rope.scale = Vector3(1.0, length, 1.0)
	if is_instance_valid(_hook) and length > 0.1:
		var along := (_anchor - hand).normalized()
		_hook.look_at(_anchor + along, Vector3.UP if absf(along.y) < 0.98 else Vector3.FORWARD)

func _disconnect() -> void:
	if is_instance_valid(_movement) and _movement.rope_ended.is_connected(_on_rope_ended):
		_movement.rope_ended.disconnect(_on_rope_ended)

func _end() -> void:
	if _steel == null:
		return
	_steel = null
	_disconnect()
	if is_instance_valid(_movement):
		_movement.release_rope(false)
	if is_instance_valid(_rope):
		_rope.queue_free()
	if is_instance_valid(_hook):
		_hook.queue_free()
	finish()

func cancel() -> void:
	if _steel != null:
		_end()
	else:
		super.cancel()
