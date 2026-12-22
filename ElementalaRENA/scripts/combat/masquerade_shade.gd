class_name MasqueradeShade
extends Node3D
## One of Masquerade's copies (D45): looks exactly like Shadow (no ground shadow, the tell),
## runs at the nearest enemy on its own, surrounds them and throws Shadow's palm / elbow / kick
## string at DAMAGE_SCALE of his damage (no stun; the hits still add Dread for the Eclipse).
## MasqueradeEffect owns it: hits wear down its own health (OverheadBars draws it), at zero it
## pops; at the end it crashes in.

const DAMAGE_SCALE: float = 0.2
const RUN_SPEED: float = 6.2
const STRIKE_RANGE: float = 2.3
const STRIKE_CONE_DEGREES: float = 70.0
const STRIKE_EVERY: float = 1.0
const STRIKE_DELAY: float = 0.18
const STRIKE_LOCK: float = 0.5

var _shadow: Node3D
var _attacks: Array[MeleeAttackDefinition] = []
var _color: Color = Color(0.55, 0.22, 0.9)
var _angle: float = 0.0
var _player: AnimationPlayer
var _idle: StringName = &"Idle"
var _clip: StringName = &""
var _strike_left: float = 0.3
var _locked_left: float = 0.0
var _pending_strike: float = -1.0
var _next_attack: int = 0
var _prey: Node3D
var max_health: float = 40.0
var health: float = 40.0

## `angle` spreads the shades around their prey so they surround it instead of stacking.
func setup(shadow: Node3D, angle: float, color: Color, hit_points: float = 40.0) -> void:
	_shadow = shadow
	max_health = hit_points
	health = hit_points
	_angle = angle
	_color = color
	var combo := shadow.get_node_or_null("BasicAttackComboController") as BasicAttackComboController
	if combo != null and combo.combo_definition != null:
		for attack in combo.combo_definition.attacks:
			if attack is MeleeAttackDefinition:
				_attacks.append(attack as MeleeAttackDefinition)

func _ready() -> void:
	add_to_group(&"masquerade_shades")
	Vfx.glide(self)   # as smooth as the real Shadow, or his copies would give themselves away
	var rig := _shadow.get_node_or_null("VisualRig") as PlayerAnimationController if is_instance_valid(_shadow) else null
	var parts: Array = rig.make_animated_copy() if rig != null else []
	if parts.is_empty():
		return
	add_child(parts[0] as Node3D)
	_player = parts[1] as AnimationPlayer
	_idle = rig.get_idle_clip()
	_play(_idle)
	_strike_left = randf_range(0.2, 0.6)

func _play(clip: StringName, blend: float = 0.15) -> void:
	if _player == null or clip == _clip or not _player.has_animation(clip):
		return
	_clip = clip
	_player.play(clip, blend)

func _physics_process(delta: float) -> void:
	if not is_instance_valid(_shadow):
		return
	_strike_left -= delta
	_locked_left = maxf(_locked_left - delta, 0.0)
	_prey = _nearest_enemy()
	if _pending_strike >= 0.0:
		_pending_strike -= delta
		if _pending_strike < 0.0:
			_strike()
	if _prey == null:
		_play(_idle)
		_snap_to_ground()
		return
	var to_prey := _prey.global_position - global_position
	to_prey.y = 0.0
	var distance := to_prey.length()
	if distance > 0.05:
		_face(to_prey / distance, delta)
	if _locked_left > 0.0:
		_snap_to_ground()
		return
	if distance <= STRIKE_RANGE and _strike_left <= 0.0 and not _attacks.is_empty():
		_begin_strike()
		_snap_to_ground()
		return
	# Run to a spot around the prey (each shade its own side), then hover there.
	var side := Vector3(cos(_angle), 0.0, sin(_angle)) * 1.6
	var goal := _prey.global_position + side
	var to_goal := goal - global_position
	to_goal.y = 0.0
	if to_goal.length() > 0.4:
		global_position += to_goal.normalized() * minf(RUN_SPEED * delta, to_goal.length())
		_play(&"Jog_Fwd")
		_face(to_goal.normalized(), delta)
	else:
		_play(_idle)
	_snap_to_ground()

func _begin_strike() -> void:
	var attack := _attacks[_next_attack % _attacks.size()]
	_next_attack += 1
	_strike_left = STRIKE_EVERY
	_locked_left = STRIKE_LOCK
	_pending_strike = STRIKE_DELAY
	_clip = &""
	_play(attack.cast_animation, 0.05)
	set_meta(&"strike_attack", attack)

func _strike() -> void:
	var attack := get_meta(&"strike_attack", null) as MeleeAttackDefinition
	if attack == null or not is_instance_valid(_shadow):
		return
	var forward := -global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	for body in UltimateExecutor.enemies_of(get_tree(), _shadow):
		var offset := body.global_position - global_position
		offset.y = 0.0
		if offset.length() > STRIKE_RANGE + 0.4 or absf(body.global_position.y - global_position.y) > 2.0:
			continue
		if offset.length() > 0.6 and forward.angle_to(offset.normalized()) > deg_to_rad(STRIKE_CONE_DEGREES):
			continue
		# A weak echo of his blow: little shove, no stun, still Shadow's hit (Dread).
		DamageService.apply_hit(body, attack.melee_damage * DAMAGE_SCALE, _shadow, forward, 1.5, 0.0, 0.0, _color, 0.4)
	VfxSpawner.play_at("shadow/splash", global_position + Vector3.UP * 1.1 + forward * 0.9, 0.7, forward)

func _face(direction: Vector3, delta: float) -> void:
	var yaw := atan2(-direction.x, -direction.z)
	rotation.y = lerp_angle(rotation.y, yaw, minf(delta * 12.0, 1.0))

func _snap_to_ground() -> void:
	var ground := CombatQuery.ground_below(self, global_position + Vector3.UP * 1.5, _shadow, 2.5, 6.0, 0.2)
	if not ground.is_empty():
		global_position.y = lerpf(global_position.y, (ground.position as Vector3).y, 0.5)

func _nearest_enemy() -> Node3D:
	var best: Node3D = null
	var best_distance := INF
	for body in UltimateExecutor.enemies_of(get_tree(), _shadow):
		var distance := body.global_position.distance_to(global_position)
		if distance < best_distance:
			best_distance = distance
			best = body
	return best

## The Shadow this shade copies.
func get_shadow() -> Node3D:
	return _shadow

## Health the overhead bar shows: the real Shadow's, worn down by the hits this shade took,
## so a fresh shade's bar matches his.
func get_bar_fraction() -> float:
	var real := HealthComponent.find_on(_shadow) if is_instance_valid(_shadow) else null
	var base := real.current_health / maxf(real.maximum_health, 1.0) if real != null else 1.0
	return clampf(base * health / maxf(max_health, 1.0), 0.0, 1.0)
