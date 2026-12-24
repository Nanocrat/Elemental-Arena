class_name PaperSunExecutor
extends SignatureExecutor
## Paper Sun (Fire C, D89, D93): a ball of fire tossed up beside him, with a ring closing on it. A blow struck as the ring
## touches sends it at the enemy, and it bounces back for another: bigger and quicker every time, and the last one bursts.
## Struck too early it flies wide; too late and it has burnt out. The user's own machine judges the press; the others
## hear of it as a recast.

enum State { TOSSED, FLYING, BACK }
## How a press was timed.
enum Timing { WIDE, GOOD, PERFECT }

const STRIKE_REACH: float = 3.4
const FLOAT_HEIGHT: float = 1.5
const BACK_SECONDS: float = 0.5
const TURN: float = 8.0
const SIZES: Array[float] = [0.7, 0.9, 1.15, 1.5]
## Seconds the ring takes to close, for each volley.
const RINGS: Array[float] = [1.0, 0.85, 0.7]
## How far from the touch a press may be.
const GOOD_WINDOW: float = 0.17
const PERFECT_WINDOW: float = 0.07
const PERFECT_GAIN: float = 1.25
## Presses this soon after the toss are leftovers of whatever came before it.
const DEAF_SECONDS: float = 0.3
const WIDE_ANGLE: float = 0.55

var state: State = State.TOSSED
var volleys: int = 0
## How the last press was timed.
var timing: Timing = Timing.GOOD
var _ball: Node3D
var _fire: VfxPlayer
var _ring: MeshInstance3D
## Seconds until the ring touches the ball (below 0: since).
var _closes: float = 0.0
var _blow_in: float = -1.0
var _velocity: Vector3
var _flown: float = 0.0
var _from: Vector3
var _back: float = 0.0
var _target: Node3D
var _abilities: AbilityController
## Ticks still to come before the ring touches; the touch itself has its own sound.
var _ticks: int = 0
const TICKS: Array[float] = [0.0, 0.25, 0.5]
## The AI's own error for this ring.
var _slip: float = 0.0

func activate(aim: AimContext) -> bool:
	if not ready_up(aim) or Vfx.scene_root() == null:
		return false
	_abilities = SteelMoves.controller_of(body)
	_ball = Node3D.new()
	Vfx.glide(_ball)
	Vfx.scene_root().add_child(_ball)
	_ball.global_position = body.global_position + _ahead() * 0.7 + Vector3.UP * 0.6
	_from = _ball.global_position
	_grow()
	_offer()
	if _abilities != null and not body.net_puppet:
		_abilities.ability_started.connect(_on_ability)
	return true

func ball_position() -> Vector3:
	return _ball.global_position if is_instance_valid(_ball) else Vector3.INF

## Seconds until the ring touches.
func closes_in() -> float:
	return _closes if state != State.FLYING else INF

## A blow struck now would send it off well.
func can_strike() -> bool:
	return is_instance_valid(_ball) and state != State.FLYING and _blow_in < 0.0 and absf(_closes) <= GOOD_WINDOW and _near()

func follow_up() -> StringName:
	return &"attack" if can_strike() and _closes <= _slip else &""

func _ahead() -> Vector3:
	return flat(-body.global_basis.z).normalized()

## Up beside his shoulder, clear of his own body and of the ground however big it has grown.
func _home() -> Vector3:
	var ahead := _ahead()
	return body.global_position + ahead * 1.35 + ahead.cross(Vector3.UP) * 0.55 + Vector3.UP * (FLOAT_HEIGHT + 0.45 * _size())

func _size() -> float:
	return SIZES[mini(volleys, SIZES.size() - 1)]

func _near() -> bool:
	return _ball.global_position.distance_to(body.global_position + Vector3.UP * 1.2) <= STRIKE_REACH

func _grow() -> void:
	if is_instance_valid(_fire):
		_fire.stop(0.1)
	_fire = VfxSpawner.play(VfxSpawner.load_recipe("fire/orb_charge_full" if volleys >= move.count - 1 else "fire/orb_charge"),
			Transform3D.IDENTITY, _size(), _ball)

## The ring starts to close.
func _offer() -> void:
	_closes = RINGS[mini(volleys, RINGS.size() - 1)]
	_slip = randf_range(-0.12, 0.16)
	_ticks = TICKS.size()
	DuelFx._for_player(body, func() -> void: _ring = TimingRing.make(_ball, _closes, GOOD_WINDOW, 0.62 * _size()))

## The ring by ear (D94): two ticks, then the note to strike on.
func _tick() -> void:
	if _ticks <= 0 or _blow_in >= 0.0 or _closes > TICKS[_ticks - 1]:
		return
	_ticks -= 1
	var cue: StringName = &"cue_now" if _ticks == 0 else &"cue_tick"
	DuelFx._for_player(body, func() -> void: TimingCues.sound(cue))

func _drop_ring() -> void:
	if is_instance_valid(_ring):
		_ring.queue_free()

## One of his blows: judged by when it was pressed, and the ball goes when it lands.
func _on_ability(ability: AbilityDefinition) -> void:
	if state == State.FLYING or _blow_in >= 0.0 or not _near() or not (ability.basic_attack or ability is DuelStrikeDefinition):
		return
	var off := absf(_closes)
	if off > GOOD_WINDOW and (volleys == 0 and age < DEAF_SECONDS or body.get_node_or_null("PlayerInput") == null):
		return   # the AI's other blows don't count against it
	timing = Timing.PERFECT if off <= PERFECT_WINDOW else (Timing.GOOD if off <= GOOD_WINDOW else Timing.WIDE)
	var delay := ability.impact_delay()
	if ability is DuelStrikeDefinition:
		delay = (ability as DuelStrikeDefinition).hit_times[0]
	_blow_in = clampf(delay, 0.04, 0.3) if delay >= 0.0 else 0.12
	_drop_ring()
	if ability.basic_attack:
		act(StringName("bend/vl_%d" % (1 + volleys % 2)))
	if timing == Timing.PERFECT:
		DuelFx._for_player(body, func() -> void: GameFeel.fov_kick(-4.0, 0.25))

## Another machine's player struck it: the same volley here, judged there.
func recast(aim: AimContext) -> void:
	timing = clampi(roundi(aim.target_position.x), 0, 2) as Timing
	_blow_in = -1.0
	_send()

func can_recast() -> bool:
	return false

func _physics_process(delta: float) -> void:
	if move == null:
		return
	if not is_instance_valid(body) or not is_instance_valid(_ball):
		_end()
		return
	age += delta
	if state != State.FLYING:
		_closes -= delta
		_tick()
	if _blow_in >= 0.0:
		_blow_in -= delta
		if _blow_in < 0.0 and state != State.FLYING:
			if _abilities != null:
				var told := AimContext.new(_ball.global_position, _ahead())
				told.target_position = Vector3(timing, 0.0, 0.0)
				_abilities.ability_recast.emit(move.ability_id, told)
			_send()
	match state:
		State.TOSSED:
			_ball.global_position = _ball.global_position.lerp(_home() + Vector3.UP * sin(age * 3.0) * 0.08, 1.0 - exp(-7.0 * delta))
		State.BACK:
			_back = minf(_back + delta / BACK_SECONDS, 1.0)
			_ball.global_position = _from.lerp(_home(), _back) + Vector3.UP * sin(_back * PI) * 1.6
			if _back >= 1.0:
				state = State.TOSSED
		State.FLYING:
			_fly(delta)
	# Nobody struck it: gone. Other machines wait a little longer for word of a late press.
	if move != null and state != State.FLYING and _blow_in < 0.0 and _closes < -GOOD_WINDOW - (0.5 if body.net_puppet else 0.05):
		_burn_out()

func _send() -> void:
	_drop_ring()
	volleys += 1
	state = State.FLYING
	_flown = 0.0
	_target = CombatQuery.nearest_visible_enemy(body, move.reach) if timing != Timing.WIDE else null
	var way := body.aim_forward if body.aim_forward.length_squared() > 0.01 else _ahead()
	if _target != null:
		way = _target.global_position + Vector3.UP - _ball.global_position
	if timing == Timing.WIDE:   # skied off the side of the fist
		way = (flat(way).normalized().rotated(Vector3.UP, -WIDE_ANGLE) + Vector3.UP * 0.35)
	_velocity = way.normalized() * move.speed * (1.0 + 0.15 * volleys) * (1.2 if timing == Timing.PERFECT else 1.0)
	if timing == Timing.WIDE:
		VfxSpawner.play_at("fire/pop", _ball.global_position, 0.7)
		Sound.play(&"whoosh", _ball.global_position, 0.0, 0.1)
		return
	_grow()
	VfxSpawner.play_at("fire/fist_burst_heavy", _ball.global_position, 1.0 + 0.3 * volleys, way)
	Sound.play(&"fire_orb", _ball.global_position, 0.0, 0.1)
	if timing == Timing.PERFECT:
		VfxSpawner.play_at("shared/heavy_glint", _ball.global_position, 1.4)
		Sound.play(&"parry_ring", _ball.global_position, -3.0, 0.0)

func _fly(delta: float) -> void:
	if is_instance_valid(_target) and not ShadowFx.is_faded(_target):
		var wanted := (_target.global_position + Vector3.UP - _ball.global_position).normalized()
		if wanted.dot(_velocity.normalized()) > 0.2:   # past them: it doesn't turn round
			_velocity = _velocity.normalized().slerp(wanted, minf(TURN * delta, 1.0)) * _velocity.length()
	var from := _ball.global_position
	var to := from + _velocity * delta
	_flown += from.distance_to(to)
	if timing == Timing.WIDE:
		_ball.global_position = to
		if _flown > 9.0:
			_burn_out()
		return
	var reach := 0.45 + 0.4 * _size()
	for target in enemies((from + to) * 0.5, reach + from.distance_to(to) * 0.5):
		_ball.global_position = target.global_position + Vector3.UP
		_meet(target)
		return
	var wall := SteelShard.world_ray(body, from, to, CombatQuery.collect_rids(body))
	if not wall.is_empty():
		_ball.global_position = wall.position + wall.normal * 0.4
		_bounce()
		return
	_ball.global_position = to
	if _flown > move.reach + 6.0:
		_burn_out()

func _meet(target: Node3D) -> void:
	var refused := refuses(target)
	var amount := (move.damage + move.damage_step * (volleys - 1)) * (PERFECT_GAIN if timing == Timing.PERFECT else 1.0)
	var landed := strike(target, amount, _velocity, 0.7 + 0.3 * volleys)
	if refused or (not landed and not body.net_puppet):
		_burn_out()
	else:
		_bounce()

func _bounce() -> void:
	var at := _ball.global_position
	if volleys >= move.count:
		for target in enemies(at, move.radius):
			if target.global_position.distance_to(at) > 1.4:   # whoever it struck has had theirs
				strike(target, move.follow_damage, target.global_position - at, 1.2)
		VfxSpawner.play_at("fire/orb_explosion", at, move.radius)
		Sound.play(&"nova", at, 1.0)
		_end()
		return
	VfxSpawner.play_at("fire/fireball_impact", at, 1.2 + 0.4 * volleys, -_velocity)
	Sound.play(&"fire_impact", at, -1.0, 0.1)
	state = State.BACK
	_from = at
	_back = 0.0
	_offer()

func _burn_out() -> void:
	VfxSpawner.play_at("fire/pop", _ball.global_position, 0.8)
	_end()

func _end() -> void:
	if move == null:
		return
	move = null
	_drop_ring()
	if is_instance_valid(_abilities) and _abilities.ability_started.is_connected(_on_ability):
		_abilities.ability_started.disconnect(_on_ability)
	if is_instance_valid(_fire):
		_fire.stop(0.1)
	if is_instance_valid(_ball):
		_ball.queue_free()
	finish()

func cancel() -> void:
	if move != null:
		_end()
	else:
		super.cancel()

func _exit_tree() -> void:
	if is_instance_valid(_ball):
		_ball.queue_free()
