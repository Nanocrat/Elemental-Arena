class_name CharacterMovement
extends CharacterBody3D
## Physics and movement modes for a controllable third-person character.

signal wall_jump_started
signal jumped
signal air_jump_started
signal landed(fall_speed: float)
signal knocked_back(impulse: Vector3)
signal knocked_down
signal got_up
## Online: emitted on a remote player's fighter when a hit would push it; the owner applies it.
signal remote_hit(impulse: Vector3, stun: float, knockdown_seconds: float)
## Sent flying by a strong upward hit (juggle_count = how many hits kept them airborne).
signal launched(juggle_count: int)
## A launched fighter hit the ground hard and bounced.
signal ground_bounced(fall_speed: float)
## Knocked into a wall hard enough to be stunned against it.
signal wall_splatted(wall_normal: Vector3)
## Reversed direction at speed: a short skid before running the other way.
## Jumped out of a dodge: the dodge's speed goes into one long leap.
signal long_jumped
## Pulled themselves over the top of a low wall.
signal vaulted
signal skidded(old_direction: Vector3)
signal dodged(style: StringName)
## A dash (dodge, roll, dash ability) ran its course; the animation hands back to running.
signal dash_finished(style: StringName)

const NET_GROUNDED: int = 1
const NET_SKATING: int = 2
const NET_SPRINT: int = 4
const NET_LEVITATING: int = 8
const NET_STAGGERED: int = 16
const NET_KNOCKED_DOWN: int = 32
const NET_LYING: int = 64
const NET_GETTING_UP: int = 128
const NET_LAUNCHED: int = 256
const NET_WALL_SPLAT: int = 512
const NET_RAILING: int = 1024
const NET_TEMPERED: int = 2048
const NET_STILLED: int = 1 << 20
## Online: true on a fighter another peer controls. Its state is streamed in, not simulated.
var net_puppet: bool = false
var net_flags: int = NET_GROUNDED

enum MovementMode { NORMAL, DASH, ICE_SKATE, WALL_RUN, CLING }

@export var gravity_strength: float = 24.0
@export var falling_gravity_multiplier: float = 1.35
@export var ground_acceleration: float = 58.0
@export var ground_deceleration: float = 70.0
@export var air_acceleration: float = 9.0
@export var air_deceleration: float = 1.8
@export var base_speed: float = 6.5
@export var sprint_speed: float = 10.0
## Backing away from aim_forward while still facing it: slower than running, so a real escape means turning (sprint) or dodging.
@export var backpedal_speed: float = 4.2
## Building up from a jog to a sprint takes a moment (m/s per second); turning and stopping stay sharp.
@export var sprint_acceleration: float = 24.0
## The body never swings round faster than this (radians per second).
@export var max_turn_rate: float = 13.0
## Standing still, the body lets the aim turn this far (radians) before it steps round to face it, at this rate.
@export var stand_turn_angle: float = 1.3
@export var stand_turn_rate: float = 6.0
@export var jump_velocity: float = 12.0
@export var coyote_time: float = 0.12
@export var jump_buffer_time: float = 0.14
@export_range(0.0, 1.0, 0.05) var jump_release_multiplier: float = 0.45
@export var turn_speed: float = 17.0
@export var dash_speed: float = 16.0
@export var dash_duration: float = 0.22
## Seconds between dodges.
@export var dash_cooldown: float = 1.25
## Ground roll: a touch longer and smoother than the raw dash, timed with its animation.
@export var roll_speed: float = 15.0
@export var roll_duration: float = 0.34
@export_group("Wall Movement")
@export_range(0.3, 2.0, 0.05) var wall_detection_distance: float = 0.9
@export_range(0.3, 2.0, 0.05) var wall_run_wall_distance: float = 0.52
@export_range(1.0, 16.0, 0.1) var wall_run_speed: float = 8.0
@export_range(1.0, 12.0, 0.1) var wall_run_minimum_momentum: float = 3.0
@export_range(0.2, 4.0, 0.05) var wall_run_max_duration: float = 1.4
@export_range(0.0, 1.0, 0.01) var wall_run_gravity_multiplier: float = 0.15
@export_range(0.1, 20.0, 0.1) var wall_run_wall_correction: float = 8.0
@export_range(0.0, 1.0, 0.01) var wall_run_input_threshold: float = 0.3
@export_range(1.0, 20.0, 0.1) var wall_jump_upward_force: float = 10.0
@export_range(1.0, 20.0, 0.1) var wall_jump_outward_force: float = 7.0
@export_range(0.0, 1.0, 0.01) var wall_reattachment_delay: float = 0.3
## How long a wall kick keeps the fighter facing away from the wall (the stick may still point at it).
@export_range(0.0, 1.5, 0.05) var wall_kick_facing_seconds: float = 0.5

@export_group("Air Traits")
@export_range(1.0, 20.0, 0.1) var air_jump_velocity: float = 10.5
@export_range(0.1, 10.0, 0.1) var levitate_max_seconds: float = 2.5
@export_range(0.0, 5.0, 0.05) var levitate_fall_speed: float = 0.5
@export_range(0.1, 5.0, 0.05) var levitate_regen_per_second: float = 1.25
@export_range(1.0, 4.0, 0.05) var levitate_air_control: float = 2.2
@export_group("Ice Skating")
@export_range(1.0, 30.0, 0.5) var ice_skate_speed: float = 13.5
@export_range(1.0, 60.0, 0.5) var ice_skate_acceleration: float = 9.0
## How fast the skate direction can carve toward the stick (radians-ish per second).
@export_range(0.5, 20.0, 0.1) var ice_skate_turn_rate: float = 4.0
## Momentum bleed while gliding faster than normal speed on the ground.
@export_range(0.5, 30.0, 0.5) var ice_glide_deceleration: float = 4.0
@export_group("Hit Reaction")
@export_range(0.0, 40.0, 0.5) var stagger_ground_friction: float = 9.0
## Set from the active element (ElementDefinition.air_jumps / can_levitate).
var max_air_jumps: int = 0
## Set by each air jump: true when the stick pointed back (against aim_forward, the camera's
## forward), so the animation can flip backwards; `air_jump_forward` is that forward, flattened.
var last_air_jump_backward: bool = false
var air_jump_forward: Vector3 = Vector3.FORWARD
var air_jump_scale: float = 1.0
var jump_scale: float = 1.0
var can_levitate: bool = false
var can_ice_skate: bool = false
var can_ice_rail: bool = false
## Element traits (Air is floaty).
var gravity_scale: float = 1.0
## Steel's Temper is full (set by AbilityController, streamed so rivals see his blade glow).
var tempered: bool = false
var air_control: float = 1.0
@export_group("Ice Rail")
@export_range(0.5, 15.0, 0.25) var ice_rail_climb_speed: float = 6.0
var ice_rail_max_seconds: float = 4.0
## Ice rail energy: drains this many seconds per second while railing, refills slowly on the ground.
@export_range(0.5, 4.0, 0.05) var ice_rail_drain_rate: float = 1.6
@export_range(0.05, 2.0, 0.05) var ice_rail_regen_rate: float = 0.45
## Highest a fighter can rise above the ground beneath (jumps, launches, swings, rails).
@export var flight_ceiling: float = 14.0
## Skating on the ground also spends the ice gauge, at this fraction of the rail's drain rate.
@export_range(0.0, 1.0, 0.05) var ice_skate_drain_fraction: float = 0.25
var _railing: bool = false
var _rail_energy: float = 4.0
var _descend_held: bool = false
var _rail_time: float = 0.0
@export_group("Knockdown")
@export_range(0.1, 2.0, 0.05) var knockdown_getup_seconds: float = 0.8
var _knockdown_pending: bool = false
var _knockdown_wait: float = 0.0
var _knockdown_duration: float = 0.0
var _lying_left: float = 0.0
var _getup_left: float = 0.0
var _rail_track: IceTrack
var _rail_last_point: Vector3
signal ice_rail_started
signal ice_rail_ended
## Scales normal movement speed (e.g. slowed while channelling).
var speed_multiplier: float = 1.0
## Buffs (Overcharge) that speed up movement, kept apart from channelled-ability slowdowns.
var buff_speed_multiplier: float = 1.0

@export_group("Launches")
## Upward hit speed that turns a knockback into a launch (tumbling, no control).
@export var launch_threshold: float = 7.0
## Each extra hit while airborne lifts this much less (stops infinite juggles).
@export_range(0.3, 1.0, 0.05) var juggle_decay: float = 0.72
## Floaty hang at the top of a launch so attackers can follow up.
@export_range(0.1, 1.0, 0.05) var hang_gravity_scale: float = 0.35
@export var hang_seconds: float = 0.35
## Landing faster than this from a launch bounces and knocks down; slower lands on your feet.
@export var bounce_fall_speed: float = 11.0
@export var knockdown_immunity_seconds: float = 2.0
## Hits a downed fighter can take before the rest of the knockdown is invulnerable (anti-OTG spam,
## like fighting games' limited ground hits).
@export var knockdown_hit_limit: int = 3
## Dodge while down: wake-up roll out of a knockdown, on its own long cooldown.
@export var wakeup_roll_cooldown: float = 20.0
@export_group("Surface Cling")
## Shadow Meld on a wall: speed while travelling over the wall as a shadow.
@export_range(1.0, 12.0, 0.1) var cling_speed: float = 5.5
## Upward pop when the wall ends under him (clears the ledge onto the top).
@export_range(0.0, 12.0, 0.1) var cling_ledge_hop: float = 7.0

@export_group("Wall Splat")
## Horizontal knockback speed needed to be stunned against a wall.
@export var wall_splat_speed: float = 9.0
@export var wall_splat_stun: float = 0.9
@export_group("Shove")
## Grounded knockback at least this fast is a heavy shove: dig in and skid back, facing the hit.
@export var shove_speed: float = 9.0
@export_group("Skid")
@export var skid_seconds: float = 0.2
@export var skid_friction: float = 55.0
@export_group("")
var _launched: bool = false
var _launch_time: float = 0.0
var _juggle_count: int = 0
var _hang_left: float = 0.0
var _hang_used: bool = false
var _knockdown_immune_left: float = 0.0
var _down_hits: int = 0
var _wakeup_cooldown_left: float = 0.0
var _wall_splat_left: float = 0.0
var _skid_left: float = 0.0
var _shove_left: float = 0.0
var _skid_cooldown: float = 0.0
var _dash_exit_speed: float = -1.0
## Where the fighter is aiming (the player's camera, the AI's target). While moving they face it: sideways is a
## strafe, backwards a slower back run. Sprinting faces the way they run, whichever way that is. Dodges and air jumps are chosen relative to
## it too. ZERO = no aim: they simply turn to the way they move.
var aim_forward: Vector3 = Vector3.ZERO
## Temporary slow from statuses (quicksand): movement speed multiplier and how long it lasts.
var _slow_factor: float = 1.0
var _slow_left: float = 0.0
## Full-body strikes carry the fighter along with the clip's footwork (AbilityDefinition.swing_travel):
## a planar velocity added to normal ground/air movement, and how long it lasts.
var _carry_velocity: Vector3 = Vector3.ZERO
var _carry_left: float = 0.0
## Set every physics frame by a WaterZone the fighter is standing in (-INF when on land).
var water_surface_y: float = -INF
@export_group("Water")
@export_range(0.1, 1.0, 0.05) var wading_speed_multiplier: float = 0.6
## Ledges up to this high (kerbs, plinths, platform edges) are walked onto without jumping.
@export_range(0.0, 1.0, 0.05) var step_height: float = 0.5
const WATER_SURFACE_LAYER: int = 2
var _wading: bool = false
## How DASH mode should look: &"roll" plays the roll animation, &"run" keeps locomotion.
var dash_style: StringName = &"roll"

var movement_mode: MovementMode = MovementMode.NORMAL
var _air_jumps_left: int = 0
var _jump_fresh: bool = false
var _levitating: bool = false
var _skating: bool = false
var _levitate_energy: float = 2.5
var _stagger_left: float = 0.0
var _was_grounded: bool = true
var _last_vertical_speed: float = 0.0
var _requested_direction: Vector3 = Vector3.ZERO
var _sprint_active: bool = false
var _jump_held: bool = false
var _jump_buffer_left: float = 0.0
var _coyote_time_left: float = 0.0
var _dash_velocity: Vector3 = Vector3.ZERO
var _dash_time_left: float = 0.0
var _dash_cooldown_left: float = 0.0
## Dodges stored up (element trait); one comes back every dash_cooldown.
var dodge_charges_max: int = 1
## Element override for dash_cooldown (0 = use dash_cooldown).
var _element_dodge_cooldown: float = 0.0
var _dodge_charges: int = 1
var _skate_time_left: float = 0.0
var _wall_normal: Vector3 = Vector3.ZERO
## Shadow Meld sets this: walking into a wall then clings to it (MovementMode.CLING).
var cling_enabled: bool = false
var _cling_normal: Vector3 = Vector3.ZERO
var _wall_run_time_left: float = 0.0
var _wall_reattach_left: float = 0.0
## Last wall kicked off (no climbing one wall by kicking it repeatedly); cleared on landing.
var _last_kick_normal: Vector3 = Vector3.ZERO
var _input_locked: bool = false
var _facing_direction: Vector3 = Vector3.ZERO
var _facing_time_left: float = 0.0
## Stepping round on the spot to face the aim.
var _standing_turn: bool = false

## Seconds a used dodge takes to come back (element override or `dash_cooldown`).
func get_dodge_cooldown_total() -> float:
	return _element_dodge_cooldown if _element_dodge_cooldown > 0.0 else dash_cooldown

## Time until a dodge is available again (0 while a charge is left).
func get_dodge_cooldown_remaining() -> float:
	return _dash_cooldown_left if _dodge_charges <= 0 else 0.0

## How each element steps out of the way (D90): speed, seconds, speed kept afterwards; `hop` leaves the ground, `armor`
## shrugs off what lands meanwhile. No entry: the plain roll.
const DODGES: Dictionary = {
	&"fire": {"speed": 19.0, "secs": 0.25, "exit": 8.5},        # thrown along by a jet from the back foot
	&"water": {"speed": 12.5, "secs": 0.44, "exit": 9.5},       # a long low slide that keeps its pace
	&"earth": {"speed": 12.0, "secs": 0.33, "exit": 5.0, "armor": 0.3},   # a shoulder nothing stops
	&"air": {"speed": 13.5, "secs": 0.4, "exit": 7.5, "hop": 5.0},   # a turn in the air
	&"lightning": {"speed": 36.0, "secs": 0.13, "exit": 6.5},   # there, then here
	&"shadow": {"speed": 20.0, "secs": 0.24, "exit": 7.0},      # poured along the floor
	&"steel": {"speed": 15.0, "secs": 0.32, "exit": 6.5},       # a pivot round the blade
}
var _dodge_profile: Dictionary = {}

func get_dodge_seconds() -> float:
	return float(_dodge_profile.get("secs", roll_duration))

func apply_element_traits(element: ElementDefinition) -> void:
	_dodge_profile = DODGES.get(element.element_id, {}) if element != null else {}
	max_air_jumps = element.air_jumps if element != null else 0
	air_jump_scale = element.air_jump_scale if element != null else 1.0
	jump_scale = element.jump_scale if element != null else 1.0
	dodge_charges_max = element.dodge_charges if element != null else 1
	_element_dodge_cooldown = element.dodge_cooldown if element != null else 0.0
	_dodge_charges = clampi(_dodge_charges, 0, dodge_charges_max)
	if _dodge_charges < dodge_charges_max and _dash_cooldown_left <= 0.0:
		_dash_cooldown_left = get_dodge_cooldown_total()
	can_levitate = element.can_levitate if element != null else false
	can_ice_skate = element.can_ice_skate if element != null else false
	can_ice_rail = element.can_ice_rail if element != null else false
	gravity_scale = element.gravity_scale if element != null else 1.0
	tempered = false
	air_control = element.air_control if element != null else 1.0
	levitate_max_seconds = element.levitate_seconds if element != null else 2.5
	ice_rail_max_seconds = element.ice_rail_seconds if element != null else 4.0
	_levitate_energy = minf(_levitate_energy, levitate_max_seconds)
	if not can_ice_rail:
		_end_rail()
	if not can_ice_skate:
		_skating = false
	# Water benders collide with lake surfaces (layer 2) and can stand/skate on them.
	set_collision_mask_value(WATER_SURFACE_LAYER, can_ice_skate)
	_air_jumps_left = mini(_air_jumps_left, max_air_jumps) if not is_on_floor() else max_air_jumps
	if not can_levitate:
		_levitating = false

## Knockback/launch from a hit. Cancels dashes and levitation and briefly removes control.
func apply_knockback(impulse: Vector3, stun: float = 0.0) -> void:
	if net_puppet:
		remote_hit.emit(impulse, stun, 0.0)
		return
	_stilled_left = 0.0   # a blow sets time going again
	_carry_left = 0.0
	end_movement_ability()
	_end_rail()
	_levitating = false
	_skid_left = 0.0
	if _launched and not is_on_floor():
		# Juggled: every extra airborne hit lifts less.
		_juggle_count += 1
		var keep := pow(juggle_decay, _juggle_count)
		impulse = Vector3(impulse.x * keep, impulse.y * keep if impulse.y > 0.0 else impulse.y, impulse.z * keep)
	var planar_push := Vector2(impulse.x, impulse.z)
	var shoved := planar_push.length() >= shove_speed and impulse.y < launch_threshold * 0.6 and is_on_floor()
	if shoved:
		impulse.y = 0.0  # a shove skids you along the ground; it doesn't pop you up
	velocity.x = impulse.x
	velocity.z = impulse.z
	if impulse.y > 0.0 or impulse.y < -0.01:
		velocity.y = impulse.y
	_stagger_left = maxf(_stagger_left, stun)
	if shoved:
		# Heavy shove: turn to face where it came from and skid back on your heels.
		var from := Vector3(-impulse.x, 0.0, -impulse.z).normalized()
		_shove_left = maxf(stun, 0.35)
		face_direction(from, _shove_left)
		rotation.y = atan2(-from.x, -from.z)
	if impulse.y >= launch_threshold * (pow(juggle_decay, _juggle_count) if _launched else 1.0):
		if not _launched:
			_juggle_count = 0
		_launched = true
		_launch_time = 0.0
		_hang_used = false
		_hang_left = 0.0
		launched.emit(_juggle_count)
	knocked_back.emit(impulse)

## True while tumbling through the air after a launch.
func is_launched() -> bool:
	return net_flags & NET_LAUNCHED != 0 if net_puppet else _launched

func is_wall_splatted() -> bool:
	return net_flags & NET_WALL_SPLAT != 0 if net_puppet else _wall_splat_left > 0.0

func is_knockdown_immune() -> bool:
	return _knockdown_immune_left > 0.0

## Being shoved back across the ground by a heavy hit (works for online puppets too).
func is_shoved() -> bool:
	var planar := Vector2(velocity.x, velocity.z).length()
	if net_puppet:
		return net_flags & NET_STAGGERED != 0 and is_grounded() and planar > 4.0 and not is_launched() and not is_knocked_down()
	return _shove_left > 0.0 and is_on_floor() and planar > 2.5 and not _launched and not is_knocked_down() and _wall_splat_left <= 0.0

func is_skidding() -> bool:
	return _skid_left > 0.0

## Encased in ice (Frostbind): no jumping, dodging or recovering until it shatters or thaws.
func is_frozen() -> bool:
	var status := get_node_or_null("StatusEffects") as StatusEffects
	return status != null and status.frozen_left > 0.0

## Knocks the fighter off their feet: they fall, stay down `seconds` after landing, then get up.
func apply_knockdown(seconds: float) -> void:
	if seconds <= 0.0:
		return
	if net_puppet:
		remote_hit.emit(Vector3.ZERO, 0.0, seconds)
		return
	# Just got up: a short window where you can't be knocked down again.
	if _knockdown_immune_left > 0.0 and not is_knocked_down():
		return
	end_movement_ability()
	_end_rail()
	_levitating = false
	_knockdown_pending = true
	_knockdown_wait = 0.0
	_knockdown_duration = maxf(_knockdown_duration if is_knocked_down() else 0.0, seconds)
	_lying_left = 0.0
	_getup_left = 0.0
	_stagger_left = maxf(_stagger_left, 0.2)

## Counted by DamageService for every hit that lands while down (on any peer's copy).
func register_down_hit() -> void:
	if is_knocked_down():
		_down_hits += 1

## Downed and already hit knockdown_hit_limit times: further hits whiff until they're up.
func is_down_protected() -> bool:
	if not is_knocked_down():
		_down_hits = 0
		return false
	return _down_hits >= knockdown_hit_limit

func get_wakeup_cooldown() -> float:
	return _wakeup_cooldown_left

## Dodge pressed while down: roll straight out of the knockdown (long cooldown).
func _try_wakeup_roll() -> void:
	if _wakeup_cooldown_left > 0.0 or is_frozen() or not (is_lying_down() or is_getting_up()):
		return
	_knockdown_pending = false
	_lying_left = 0.0
	_getup_left = 0.0
	_knockdown_duration = 0.0
	_knockdown_immune_left = knockdown_immunity_seconds
	_stagger_left = 0.0
	_wakeup_cooldown_left = wakeup_roll_cooldown
	_dodge_charges = maxi(_dodge_charges, 1)
	Vfx.burst(global_position + Vector3.UP * 0.4, Color(0.9, 0.9, 1.0), 14, 4.0, 0.08, 0.35, -4.0, Vector3.UP, 100.0)
	dodge()

## True from the hit until the fighter is back on their feet.
func is_knocked_down() -> bool:
	if net_puppet:
		return net_flags & NET_KNOCKED_DOWN != 0
	return _knockdown_pending or _lying_left > 0.0 or _getup_left > 0.0

func is_lying_down() -> bool:
	if net_puppet:
		return net_flags & NET_LYING != 0
	return _lying_left > 0.0

func is_getting_up() -> bool:
	if net_puppet:
		return net_flags & NET_GETTING_UP != 0
	return _getup_left > 0.0 and _lying_left <= 0.0

func _update_knockdown(delta: float, grounded: bool) -> void:
	if not is_knocked_down():
		return
	if _knockdown_pending:
		_knockdown_wait += delta
		if grounded and _knockdown_wait > 0.15 and velocity.y <= 0.1:
			_knockdown_pending = false
			_lying_left = _knockdown_duration
			knocked_down.emit()
	elif _lying_left > 0.0:
		_lying_left -= delta
		if _lying_left <= 0.0:
			_getup_left = knockdown_getup_seconds
			got_up.emit()
	else:
		_getup_left = maxf(_getup_left - delta, 0.0)
		if _getup_left <= 0.0:
			_knockdown_duration = 0.0
			_knockdown_immune_left = knockdown_immunity_seconds
	# Downed fighters can't act until they're up (stagger also blocks abilities).
	if is_knocked_down():
		_stagger_left = maxf(_stagger_left, 0.05)

## Floats for `seconds`: gravity barely pulls (air follow-ups, D88).
func hang(seconds: float) -> void:
	if net_puppet:
		return
	_hang_left = maxf(_hang_left, seconds)
	velocity.y = maxf(velocity.y, 0.5)

## Stillness (D93): someone slipped this fighter's blow at the last instant, and for `seconds` they and the blow they are
## throwing all but stand still. Any hit ends it.
const STILLED_PACE: float = 0.08
var _stilled_left: float = 0.0

func still(seconds: float) -> void:
	if not net_puppet and not is_launched() and not is_knocked_down():
		_stilled_left = seconds
		_jump_buffer_left = 0.0

func is_stilled() -> bool:
	return net_flags & NET_STILLED != 0 if net_puppet else _stilled_left > 0.0

## How fast time runs for this fighter's body, clips and moves.
func get_pace() -> float:
	return STILLED_PACE if is_stilled() else 1.0

## Shakes off whatever a combo was doing: stagger, launch, slow and leash.
func shake_off() -> void:
	_stilled_left = 0.0
	_launched = false
	_juggle_count = 0
	_hang_left = 0.0
	_stagger_left = 0.0
	_shove_left = 0.0
	_wall_splat_left = 0.0
	_slow_left = 0.0
	_slow_factor = 1.0
	release_leash()
	release_hold()
	velocity = Vector3(0.0, maxf(velocity.y, 0.0) + (3.0 if not is_on_floor() else 0.0), 0.0)

## Directly sets velocity for self-propelled moves (leaps, slams).
func launch(new_velocity: Vector3) -> void:
	end_movement_ability()
	_end_rail()
	_levitating = false
	velocity = new_velocity

func refund_air_jump() -> void:
	_air_jumps_left = max_air_jumps

## Gives one dodge back at once (Air's Never Land).
func refund_dodge() -> void:
	_dodge_charges = mini(_dodge_charges + 1, dodge_charges_max)
	if _dodge_charges >= dodge_charges_max:
		_dash_cooldown_left = 0.0

## Slows movement (keeps the strongest slow until it runs out).
func apply_slow(factor: float, seconds: float) -> void:
	if net_puppet:
		return
	_slow_factor = minf(_slow_factor, factor) if _slow_left > 0.0 else factor
	_slow_left = maxf(_slow_left, seconds)

## A heavy swing's own slow, kept apart from slows others put on the fighter so cutting the swing ends only this.
var _swing_factor: float = 1.0
var _swing_left: float = 0.0

func begin_swing(factor: float, seconds: float) -> void:
	if net_puppet:
		return
	_swing_factor = factor
	_swing_left = seconds

func end_swing() -> void:
	if _swing_left <= 0.0:
		return
	_swing_left = 0.0
	_carry_left = 0.0

## Moves the fighter along `planar_velocity` for `seconds` on top of their own movement (a swing's
## step forward). Knockback cancels it.
func carry(planar_velocity: Vector3, seconds: float) -> void:
	if net_puppet:
		return
	_carry_velocity = Vector3(planar_velocity.x, 0.0, planar_velocity.z)
	_carry_left = seconds

## Online: show another player's dodge on their puppet (mode, style and the dodged signal),
## then hand back to running like a real dash ending.
func play_puppet_dash(style: StringName, duration: float) -> void:
	if not net_puppet:
		return
	movement_mode = MovementMode.DASH
	dash_style = style
	dodged.emit(style)
	await get_tree().create_timer(duration).timeout
	if movement_mode == MovementMode.DASH and dash_style == style:
		movement_mode = MovementMode.NORMAL
		dash_finished.emit(style)

func get_dodge_charges() -> int:
	return _dodge_charges

func is_slowed() -> bool:
	return _slow_left > 0.0

## Held in place but able to act (Grasping Dark).
func is_rooted() -> bool:
	return _slow_left > 0.0 and is_zero_approx(_slow_factor)

## Seconds of stun left (0 on a puppet: only its owner knows).
func get_stagger_left() -> float:
	return _stagger_left

func is_staggered() -> bool:
	if net_puppet:
		return net_flags & NET_STAGGERED != 0
	return _stagger_left > 0.0

## Dodge key held: dives while ice-railing.
func set_descend_held(held: bool) -> void:
	_descend_held = held and not _input_locked

func is_rail_skating() -> bool:
	return net_flags & NET_RAILING != 0 if net_puppet else _railing

## Online puppets don't run physics: lay (or finish) the rider's ice track from the streamed rail flag.
func update_puppet_track() -> void:
	if is_rail_skating():
		_lay_track()
	elif is_instance_valid(_rail_track):
		_rail_track.finish()
		_rail_track = null

func get_rail_fraction() -> float:
	return clampf(_rail_energy / maxf(ice_rail_max_seconds, 0.01), 0.0, 1.0)

func _end_rail() -> void:
	if not _railing:
		return
	_railing = false
	set_collision_mask_value(WATER_SURFACE_LAYER, can_ice_skate)
	if is_instance_valid(_rail_track):
		_rail_track.finish()
	_rail_track = null
	ice_rail_ended.emit()

## Lays track under the rider every ~0.5 m.
func _lay_track() -> void:
	if not is_inside_tree():
		return
	var feet := global_position - Vector3.UP * 0.02
	if _rail_track == null or not is_instance_valid(_rail_track):
		_rail_track = IceTrack.new()
		var root := get_tree().current_scene if get_tree().current_scene != null else get_tree().root
		root.add_child(_rail_track)
		_rail_track.add_point(feet)
		_rail_last_point = feet
		return
	if feet.distance_to(_rail_last_point) >= 0.5:
		_rail_track.add_point(feet)
		_rail_last_point = feet

func is_wading() -> bool:
	return _wading

## Visual-only height offset for the model (High Tide: waders sink to the shins, Water surfs on
## top). Callers refresh it every physics frame; it lapses on its own shortly after they stop.
var _visual_offset: float = 0.0
var _visual_offset_until: int = 0
const VISUAL_OFFSET_HOLD_MSEC: int = 150

func set_visual_offset(offset: float) -> void:
	_visual_offset = offset
	_visual_offset_until = GameClock.now_msec() + VISUAL_OFFSET_HOLD_MSEC

func get_visual_offset() -> float:
	return _visual_offset if GameClock.now_msec() < _visual_offset_until else 0.0

## Typhoon (D44): held aloft near `center` at `height`, but not staggered, so the fighter can
## still attack (and break free by hitting Air). Only the fighter's own machine applies it.
var _hold_left: float = 0.0
var _hold_center: Vector3 = Vector3.ZERO
var _hold_height: float = 0.0

func hold_aloft(center: Vector3, height: float, seconds: float) -> void:
	if net_puppet:
		return
	_hold_left = maxf(_hold_left, seconds)
	_hold_center = center
	_hold_height = height

func release_hold() -> void:
	_hold_left = 0.0

func is_held_aloft() -> bool:
	return _hold_left > 0.0

func _apply_hold(delta: float) -> void:
	_hold_left -= delta
	_launched = false
	_hang_left = 0.0
	var to_center := _hold_center - global_position
	to_center.y = 0.0
	# Input still steers a little; the vortex keeps pulling back towards its eye.
	velocity.x = velocity.x * 0.35 + to_center.x * 1.4
	velocity.z = velocity.z * 0.35 + to_center.z * 1.4
	velocity.y = clampf((_hold_height - global_position.y) * 3.0, -5.0, 5.0)

## Steel's Tether (D56): leashed to `anchor`, the fighter can't get further than `length` from it
## for `seconds` (moving outward is cancelled; being knocked outward snaps them back). Only the
## fighter's own machine applies it, like hold_aloft.
var _leash_left: float = 0.0
var _leash_anchor: Vector3 = Vector3.ZERO
var _leash_length: float = 0.0

func leash_to(anchor: Vector3, length: float, seconds: float) -> void:
	if net_puppet:
		return
	_leash_anchor = anchor
	_leash_length = length
	_leash_left = seconds

func release_leash() -> void:
	_leash_left = 0.0

func is_leashed() -> bool:
	return _leash_left > 0.0

func get_leash_anchor() -> Vector3:
	return _leash_anchor

func _apply_leash(delta: float) -> void:
	_leash_left -= delta
	var offset := global_position - _leash_anchor
	offset.y = 0.0
	var distance := offset.length()
	if distance <= _leash_length or distance < 0.01:
		return
	var outward := offset / distance
	var radial := velocity.dot(outward)
	if radial > 0.0:
		velocity -= outward * radial
	velocity -= outward * (distance - _leash_length) * 10.0

func is_skating() -> bool:
	return net_flags & NET_SKATING != 0 if net_puppet else _skating

## is_on_floor() for local fighters; the streamed flag for online puppets.
func is_grounded() -> bool:
	return net_flags & NET_GROUNDED != 0 if net_puppet else is_on_floor()

## Packs the state an online puppet needs to animate (see NET_* flags).
func get_net_flags() -> int:
	var flags := 0
	if is_on_floor():
		flags |= NET_GROUNDED
	if _skating:
		flags |= NET_SKATING
	if _sprint_active:
		flags |= NET_SPRINT
	if _levitating:
		flags |= NET_LEVITATING
	if _stagger_left > 0.0:
		flags |= NET_STAGGERED
	if is_knocked_down():
		flags |= NET_KNOCKED_DOWN
	if is_lying_down():
		flags |= NET_LYING
	if is_getting_up():
		flags |= NET_GETTING_UP
	if _launched:
		flags |= NET_LAUNCHED
	if _wall_splat_left > 0.0:
		flags |= NET_WALL_SPLAT
	if _railing:
		flags |= NET_RAILING
	if tempered:
		flags |= NET_TEMPERED
	if _stilled_left > 0.0:
		flags |= NET_STILLED
	return flags

## Sliding on ice momentum after letting go of sprint.
func is_gliding() -> bool:
	return can_ice_skate and not _skating and movement_mode == MovementMode.NORMAL and is_grounded() \
		and Vector2(velocity.x, velocity.z).length() > base_speed * 1.25

func is_levitating() -> bool:
	return net_flags & NET_LEVITATING != 0 if net_puppet else _levitating

func get_levitate_fraction() -> float:
	return clampf(_levitate_energy / maxf(levitate_max_seconds, 0.01), 0.0, 1.0)

func get_move_direction() -> Vector3:
	return _requested_direction

## Temporarily turns the character toward a direction (e.g. while attacking) regardless of movement.
func face_direction(direction: Vector3, duration: float) -> void:
	direction.y = 0.0
	if direction.is_zero_approx() or duration <= 0.0:
		return
	_facing_direction = direction.normalized()
	_facing_time_left = duration

## Locks all player/AI-driven movement (used for death, stuns, match end).
func set_input_locked(locked: bool) -> void:
	_input_locked = locked
	if locked:
		_requested_direction = Vector3.ZERO
		_sprint_active = false
		_jump_held = false
		_jump_buffer_left = 0.0
		end_movement_ability()

func is_input_locked() -> bool:
	return _input_locked

func set_move_direction(direction: Vector3) -> void:
	if _input_locked:
		direction = Vector3.ZERO
	direction.y = 0.0
	_requested_direction = direction.normalized()

func set_move_input(input_vector: Vector2) -> void:
	set_move_direction(Vector3(input_vector.x, 0.0, input_vector.y).rotated(Vector3.UP, rotation.y))

func set_sprint_active(active: bool) -> void:
	_sprint_active = active and not _input_locked

func is_sprint_active() -> bool:
	return net_flags & NET_SPRINT != 0 if net_puppet else _sprint_active

func jump() -> void:
	if _input_locked or is_frozen() or is_stilled():
		return
	if _stagger_left > jump_buffer_time:
		return   # stunned: only Break Free gets out of it (D95)
	_jump_held = true
	_jump_fresh = true
	_jump_buffer_left = jump_buffer_time

func release_jump() -> void:
	_jump_held = false
	_levitating = false
	if velocity.y > 0.0:
		velocity.y *= jump_release_multiplier

## Dodge. On the ground, any held direction rolls that way (facing the roll); with no
## direction it backsteps, still facing the aim. In the air it's an element air dodge
## (dodged emits "air_dodge"; the animation controller picks the element's version).
func dodge() -> void:
	if is_knocked_down():
		_try_wakeup_roll()
		return
	if is_frozen() or is_stilled():
		return
	if _railing:
		return  # Dodge (Alt) dives instead while ice-railing.
	if _stagger_left > 0.0:
		return   # stunned, launched or reeling: only Break Free gets out of it (D95)
	if _input_locked or _dodge_charges <= 0 or _wall_splat_left > 0.0:
		return
	var forward := aim_forward
	forward.y = 0.0
	if forward.length_squared() < 0.01:
		forward = -global_transform.basis.z
		forward.y = 0.0
	forward = forward.normalized()
	var direction := _requested_direction
	var held := not direction.is_zero_approx()
	if not held:
		direction = -forward
	_skid_left = 0.0
	var style := &"roll"
	if not is_on_floor():
		style = &"air_dodge"
		_facing_time_left = 0.0
		rotation.y = atan2(-direction.x, -direction.z)
		face_direction(direction, dash_duration + 0.1)
		request_dash(direction, dash_speed * 0.95, dash_duration * 1.15, base_speed * 0.6)
		velocity.y = maxf(velocity.y, 2.0)
	elif held:
		# Face the roll so the animation matches the direction of travel; come out of it
		# already running so it flows straight into movement.
		_facing_time_left = 0.0
		rotation.y = atan2(-direction.x, -direction.z)
		if _dodge_profile.is_empty():
			request_dash(direction, roll_speed, roll_duration, base_speed)
		else:
			style = &"step"
			request_dash(direction, _dodge_profile.speed, _dodge_profile.secs, _dodge_profile.exit)
			if _dodge_profile.has("hop"):
				velocity.y = _dodge_profile.hop
			if _dodge_profile.has("armor"):
				set_meta(&"armor_until", GameClock.now_msec() + int(float(_dodge_profile.armor) * 1000.0))
	else:
		style = &"backstep"
		face_direction(forward, dash_duration + 0.15)
		rotation.y = atan2(-forward.x, -forward.z)
		request_dash(direction, dash_speed * 0.8, dash_duration * 0.9, 0.0)
	if movement_mode == MovementMode.DASH:
		dash_style = style
		_dodge_charges -= 1
		if _dash_cooldown_left <= 0.0:
			_dash_cooldown_left = get_dodge_cooldown_total()
		dodged.emit(style)

## exit_speed: planar speed kept when the dash ends (-1 = keep base speed); stops the
## post-dash slide.
func request_dash(direction: Vector3, speed: float, duration: float, exit_speed: float = -1.0) -> void:
	_dash_exit_speed = exit_speed if exit_speed >= 0.0 else base_speed
	dash_style = &"run" if dash_style == &"" else dash_style
	direction.y = 0.0
	if duration <= 0.0 or speed <= 0.0 or direction.is_zero_approx():
		end_movement_ability()
		return
	if movement_mode == MovementMode.WALL_RUN:
		_wall_reattach_left = wall_reattachment_delay
	_dash_velocity = direction.normalized() * speed
	_dash_time_left = duration
	_skate_time_left = 0.0
	_wall_run_time_left = 0.0
	_wall_normal = Vector3.ZERO
	movement_mode = MovementMode.DASH

## A dash along a full 3D direction (Steel flying to his thrown sword, Anvil Drop's dive): the
## fighter flies straight there, gravity off, for `duration`.
var _zip_vertical: float = 0.0
var _zipping: bool = false

func request_zip(direction: Vector3, speed: float, duration: float, exit_speed: float = -1.0) -> void:
	if direction.is_zero_approx():
		return
	direction = direction.normalized()
	var flat := Vector3(direction.x, 0.0, direction.z)
	var planar_speed := speed * flat.length()
	if flat.length_squared() < 0.0001:
		flat = -global_transform.basis.z   # straight up or down: no planar travel
		planar_speed = 0.001
	request_dash(flat, planar_speed, duration, exit_speed)
	if movement_mode == MovementMode.DASH:
		_zipping = true
		_zip_vertical = direction.y * speed
		dash_style = &"zip"

## Ends a zip early (arrived): back to normal movement at the zip's exit speed, no slide.
func stop_zip() -> void:
	if not is_zipping():
		return
	end_movement_ability()
	var planar := Vector2(velocity.x, velocity.z)
	if planar.length() > _dash_exit_speed:
		planar = planar.normalized() * _dash_exit_speed
		velocity.x = planar.x
		velocity.z = planar.y
	velocity.y = minf(velocity.y, 0.0)

func is_zipping() -> bool:
	return _zipping and movement_mode == MovementMode.DASH

func begin_ice_skate(duration: float) -> void:
	if duration <= 0.0:
		end_movement_ability()
		return
	_skate_time_left = duration
	_dash_time_left = 0.0
	_wall_run_time_left = 0.0
	_wall_normal = Vector3.ZERO
	movement_mode = MovementMode.ICE_SKATE

func end_movement_ability() -> void:
	_zipping = false
	movement_mode = MovementMode.NORMAL
	_dash_time_left = 0.0
	_skate_time_left = 0.0
	_wall_run_time_left = 0.0
	_wall_normal = Vector3.ZERO

func _ready() -> void:
	Vfx.glide(self)   # what's attached to the body; the model glides by itself (PlayerAnimationController)

func _physics_process(delta: float) -> void:
	var pace := get_pace()
	_stilled_left = maxf(_stilled_left - delta, 0.0)
	delta *= pace
	if _dash_cooldown_left > 0.0:
		_dash_cooldown_left -= delta
		if _dash_cooldown_left <= 0.0:
			_dash_cooldown_left = 0.0
			_dodge_charges = mini(_dodge_charges + 1, dodge_charges_max)
			if _dodge_charges < dodge_charges_max:
				_dash_cooldown_left = get_dodge_cooldown_total()
	_wall_reattach_left = maxf(_wall_reattach_left - delta, 0.0)
	_stagger_left = maxf(_stagger_left - delta, 0.0)
	_slow_left = maxf(_slow_left - delta, 0.0)
	_swing_left = maxf(_swing_left - delta, 0.0)
	_carry_left = maxf(_carry_left - delta, 0.0)
	_knockdown_immune_left = maxf(_knockdown_immune_left - delta, 0.0)
	_wakeup_cooldown_left = maxf(_wakeup_cooldown_left - delta, 0.0)
	_skid_cooldown = maxf(_skid_cooldown - delta, 0.0)
	_shove_left = maxf(_shove_left - delta, 0.0)
	if _wall_splat_left > 0.0:
		_wall_splat_left = maxf(_wall_splat_left - delta, 0.0)
		_stagger_left = maxf(_stagger_left, 0.05)
	if _launched:
		_launch_time += delta
		_stagger_left = maxf(_stagger_left, 0.1)
	if _slow_left <= 0.0:
		_slow_factor = 1.0
	_update_knockdown(delta, is_on_floor())
	_wading = global_position.y < water_surface_y - 0.25
	water_surface_y = -INF
	var grounded := is_on_floor()
	if grounded:
		_hang_left = 0.0 if not _launched else _hang_left
		_last_kick_normal = Vector3.ZERO
		_vaulted = false
		_coyote_time_left = coyote_time
		_air_jumps_left = max_air_jumps
		_levitating = false
		_levitate_energy = minf(_levitate_energy + levitate_regen_per_second * delta, levitate_max_seconds)
		if _skating and can_ice_rail and not _railing:
			_rail_energy = maxf(_rail_energy - ice_rail_drain_rate * ice_skate_drain_fraction * delta, 0.0)
		elif not _railing:
			_rail_energy = minf(_rail_energy + ice_rail_regen_rate * delta, ice_rail_max_seconds)
		if not _was_grounded:
			var fall := maxf(-_last_vertical_speed, 0.0)
			if _launched:
				_land_from_launch(fall)
				grounded = is_on_floor()
			landed.emit(fall)
	else:
		_coyote_time_left = maxf(_coyote_time_left - delta, 0.0)
	_was_grounded = grounded

	_facing_time_left = maxf(_facing_time_left - delta, 0.0)
	var facing_target := _facing_direction if _facing_time_left > 0.0 else _requested_direction
	if _facing_time_left <= 0.0 and _faces_aim():
		facing_target = Vector3(aim_forward.x, 0.0, aim_forward.z)
	if facing_target.length_squared() > 0.001 and _stagger_left <= 0.0:
		var facing_angle := atan2(-facing_target.x, -facing_target.z)
		var turn_rate := turn_speed * 2.0 if _facing_time_left > 0.0 else turn_speed
		var turn := angle_difference(rotation.y, facing_angle) * minf(turn_rate * delta, 1.0)
		var limit := max_turn_rate * delta * (2.0 if _facing_time_left > 0.0 else 1.0)
		rotation.y += clampf(turn, -limit, limit)
	_turn_on_the_spot(delta, grounded and facing_target.length_squared() <= 0.001)

	# Shadow Meld: cling to walls walked into; let go where the wall ends.
	if movement_mode == MovementMode.CLING:
		if not cling_enabled:
			end_cling()
		elif not _refresh_cling(grounded):
			end_cling()
			velocity = Vector3.UP * cling_ledge_hop - _cling_normal * 3.0
	elif cling_enabled and movement_mode == MovementMode.NORMAL and _requested_direction.length_squared() > 0.01:
		_try_start_cling()
	# Dash and skating take priority. Wall runs only start in normal airborne movement.
	if movement_mode == MovementMode.WALL_RUN:
		if grounded or not _refresh_wall_run(delta):
			_detach_from_wall(true)
	elif movement_mode == MovementMode.NORMAL and not grounded and _wall_reattach_left <= 0.0 and not _railing:
		_try_start_wall_run()

	_update_ice_rail(delta, grounded)
	var wall_jumped := false
	if _jump_buffer_left > 0.0 and movement_mode == MovementMode.WALL_RUN:
		_perform_wall_jump()
		wall_jumped = true
	elif _jump_buffer_left > 0.0 and (grounded or _coyote_time_left > 0.0) and not _railing and not is_knocked_down() and _stagger_left <= 0.0:
		var long := movement_mode == MovementMode.DASH and dash_style in [&"step", &"roll"] and not _requested_direction.is_zero_approx()
		if movement_mode != MovementMode.NORMAL:
			end_movement_ability()
		velocity.y = jump_velocity * jump_scale * (LONG_JUMP_RISE if long else 1.0)
		if long:
			velocity.x = _requested_direction.x * LONG_JUMP_SPEED
			velocity.z = _requested_direction.z * LONG_JUMP_SPEED
			_long_jumping = true
			long_jumped.emit()
		if not _jump_held:
			velocity.y *= jump_release_multiplier
		_coyote_time_left = 0.0
		_jump_buffer_left = 0.0
		jumped.emit()
	elif not grounded and _try_vault():
		pass
	elif _jump_fresh and not grounded and movement_mode == MovementMode.NORMAL and _stagger_left <= 0.0 \
			and not _launched and _try_wall_kick():
		wall_jumped = true
	elif _jump_fresh and _air_jumps_left > 0 and _stagger_left <= 0.0 \
			and (movement_mode == MovementMode.NORMAL or movement_mode == MovementMode.DASH):
		_perform_air_jump()
	elif _jump_buffer_left > 0.0:
		_jump_buffer_left = maxf(_jump_buffer_left - delta, 0.0)
	_jump_fresh = false

	# Hold jump while falling to levitate (element trait).
	_levitating = can_levitate and _jump_held and not grounded and not _input_locked \
		and movement_mode == MovementMode.NORMAL and _stagger_left <= 0.0 \
		and velocity.y <= 0.5 and _levitate_energy > 0.0

	if _railing:
		# Rail riding: Jump climbs, Dodge dives, neither holds the height.
		var climb := (1.0 if _jump_held else 0.0) - (1.0 if _descend_held else 0.0)
		velocity.y = move_toward(velocity.y, climb * ice_rail_climb_speed, 40.0 * delta)
	elif movement_mode == MovementMode.WALL_RUN:
		velocity.y = maxf(velocity.y - gravity_strength * wall_run_gravity_multiplier * delta, -2.0)
	elif movement_mode == MovementMode.CLING:
		pass   # _apply_cling sets the whole velocity
	elif _levitating:
		velocity.y = move_toward(velocity.y, -levitate_fall_speed, 45.0 * delta)
		_levitate_energy = maxf(_levitate_energy - delta, 0.0)
	elif not grounded:
		var gravity_multiplier := falling_gravity_multiplier if velocity.y < 0.0 else 1.0
		# Hang at the top of a launch for a moment.
		if _launched and not _hang_used and velocity.y < 1.5:
			_hang_used = true
			_hang_left = hang_seconds
		if _hang_left > 0.0:
			_hang_left -= delta
			gravity_multiplier = hang_gravity_scale
		if gravity_scale < 1.0:
			gravity_multiplier = minf(gravity_multiplier, 1.1)  # floaty fighters don't plummet
		velocity.y -= gravity_strength * gravity_multiplier * gravity_scale * delta
	elif velocity.y < 0.0:
		velocity.y = 0.0

	var acceleration := ground_acceleration if grounded else air_acceleration * air_control
	if _levitating:
		acceleration *= levitate_air_control
	if _stagger_left > 0.0 and movement_mode == MovementMode.NORMAL:
		var friction := stagger_ground_friction if grounded else 1.0
		if _lying_left > 0.0 or _getup_left > 0.0:
			friction = 40.0  # a downed fighter skids to a stop instead of sliding along the ground
		velocity.x = move_toward(velocity.x, 0.0, friction * delta)
		velocity.z = move_toward(velocity.z, 0.0, friction * delta)
	elif movement_mode == MovementMode.DASH and _dash_time_left > 0.0:
		velocity.x = _dash_velocity.x
		velocity.z = _dash_velocity.z
		if _zipping:
			velocity.y = _zip_vertical
		_dash_time_left -= delta
		if _dash_time_left <= 0.0:
			var finished_style := dash_style
			end_movement_ability()
			dash_finished.emit(finished_style)
			# Come out of the dash at a normal pace instead of sliding on at dash speed.
			var planar := Vector2(velocity.x, velocity.z)
			if planar.length() > _dash_exit_speed:
				planar = planar.normalized() * _dash_exit_speed
				velocity.x = planar.x
				velocity.z = planar.y
	elif movement_mode == MovementMode.ICE_SKATE and _skate_time_left > 0.0:
		var skate_target := _requested_direction * base_speed * 1.6
		velocity.x = move_toward(velocity.x, skate_target.x, acceleration * 0.45 * delta)
		velocity.z = move_toward(velocity.z, skate_target.z, acceleration * 0.45 * delta)
		_skate_time_left -= delta
		if _skate_time_left <= 0.0:
			end_movement_ability()
	elif movement_mode == MovementMode.WALL_RUN and not wall_jumped:
		_apply_wall_run_movement(delta)
	elif movement_mode == MovementMode.CLING:
		_apply_cling(delta)
	else:
		var has_move_input := _requested_direction.length_squared() > 0.001
		_update_skid(delta, grounded, has_move_input)
		_skating = can_ice_skate and (grounded or _railing) and _sprint_active and has_move_input and not _input_locked \
			and (_railing or not can_ice_rail or _rail_energy > 0.0)
		if _skating:
			_apply_ice_skate(delta)
		else:
			var target_speed := sprint_speed if _sprint_active else base_speed
			if grounded and not _sprint_active:
				target_speed = lerpf(target_speed, backpedal_speed, _backwardness())
			target_speed *= speed_multiplier * buff_speed_multiplier * minf(_slow_factor, _swing_factor if _swing_left > 0.0 else 1.0)
			if _skid_left > 0.0:
				target_speed = 0.0
			if _wading:
				target_speed *= wading_speed_multiplier
			var target_velocity := _requested_direction * target_speed
			var deceleration := ground_deceleration if grounded else air_deceleration
			var rate := acceleration if has_move_input else deceleration
			if _carry_left > 0.0 and _skid_left <= 0.0:
				target_velocity += _carry_velocity
				rate = acceleration
			if _long_jumping:   # it keeps its speed while you hold on the same way
				_long_jumping = not grounded or velocity.y > 0.5
				if has_move_input and planar_speed_of(velocity) > target_speed and velocity.dot(_requested_direction) > 0.0:
					rate = air_deceleration
			# Ice benders keep their momentum: bleed speed slowly instead of stopping dead.
			var planar_speed := Vector2(velocity.x, velocity.z).length()
			if can_ice_skate and grounded and planar_speed > target_speed + 0.5:
				rate = ice_glide_deceleration
				if has_move_input:
					_carve_toward(_requested_direction, delta)
			elif grounded and _sprint_active and has_move_input and _carry_left <= 0.0 and planar_speed >= base_speed \
					and planar_speed < target_speed and Vector3(velocity.x, 0.0, velocity.z).dot(_requested_direction) > planar_speed * 0.9:
				rate = sprint_acceleration
			velocity.x = move_toward(velocity.x, target_velocity.x, rate * delta)
			velocity.z = move_toward(velocity.z, target_velocity.z, rate * delta)
	if _hold_left > 0.0:
		_apply_hold(delta)
	if _leash_left > 0.0:
		_apply_leash(delta)
	# Altitude cap (playtest 2026-12-19): nothing climbs more than flight_ceiling above the ground below.
	if velocity.y > 0.0 and not grounded and _ground_distance(flight_ceiling) >= flight_ceiling:
		velocity.y = 0.0
	_last_vertical_speed = velocity.y
	var planar_before := Vector2(velocity.x, velocity.z)
	_step_up(delta)
	if pace < 1.0:   # the body crawls, but keeps the speed it will have again
		var kept := velocity
		velocity *= pace
		move_and_slide()
		velocity = kept if not is_on_floor() else Vector3(kept.x, 0.0, kept.z)
	else:
		move_and_slide()
	_check_wall_splat(planar_before)
	_slide_off_heads()
	if _railing:
		_lay_track()

## Standing with the aim well off to one side: step round until facing it.
func _turn_on_the_spot(delta: float, standing: bool) -> void:
	if not standing or _stagger_left > 0.0 or _input_locked or movement_mode != MovementMode.NORMAL or is_knocked_down() \
			or _railing or Vector2(aim_forward.x, aim_forward.z).length_squared() < 0.01:
		_standing_turn = false
		return
	var off := angle_difference(rotation.y, atan2(-aim_forward.x, -aim_forward.z))
	_standing_turn = absf(off) > (0.03 if _standing_turn else stand_turn_angle)
	if _standing_turn:
		rotation.y += clampf(off, -stand_turn_rate * delta, stand_turn_rate * delta)

## Walking into a low ledge lifts the fighter onto it: blocked straight ahead by a face too steep to walk, free
## when raised by up to `step_height`, and there is level ground to stand on just past the edge.
func _step_up(delta: float) -> void:
	# Only while walking under control: knocked-back fighters must still slam into walls (wall splat).
	if step_height <= 0.0 or net_puppet or not is_on_floor() or velocity.y > 0.1 or _launched or _stagger_left > 0.0 or _shove_left > 0.0:
		return
	var motion := Vector3(velocity.x, 0.0, velocity.z) * delta
	if motion.length_squared() < 0.000001:
		return
	var blocked := KinematicCollision3D.new()
	if not test_move(global_transform, motion, blocked) or blocked.get_normal().y > cos(floor_max_angle):  # walkable slopes need no help
		return
	var lift := Vector3.UP * step_height
	if test_move(global_transform, lift):
		return
	var raised := global_transform.translated(lift)
	if test_move(raised, motion):
		return
	# Probe a little past the edge: the capsule's round bottom on the very corner reads as a slope.
	var reach := motion.normalized() * maxf(motion.length(), 0.35)
	if test_move(raised, reach):
		return
	var landing := KinematicCollision3D.new()
	if not test_move(raised.translated(reach), -lift, landing) or landing.get_normal().y < 0.7:
		return
	var rise := step_height - landing.get_travel().length()
	if rise > 0.02:
		global_position.y += rise + 0.01
		_stepped_up += rise + 0.01

var _stepped_up: float = 0.0

## Metres climbed onto ledges since last asked (the model eases up them; ramps need no easing).
func take_step_up() -> float:
	var climbed := _stepped_up
	_stepped_up = 0.0
	return climbed

## A launched fighter lands: a hard landing bounces and knocks down, a soft one lands on its feet.
func _land_from_launch(fall_speed: float) -> void:
	_launched = false
	_hang_left = 0.0
	var juggles := _juggle_count
	_juggle_count = 0
	if fall_speed >= bounce_fall_speed and not is_knocked_down():
		velocity.y = minf(fall_speed * 0.32, 6.0)
		velocity.x *= 0.5
		velocity.z *= 0.5
		ground_bounced.emit(fall_speed)
		apply_knockdown(0.5 + 0.1 * juggles)
	else:
		_stagger_left = maxf(_stagger_left, 0.2)

## Landing on another fighter's head: slip off instead of standing (and riding) on them.
func _slide_off_heads() -> void:
	for index in range(get_slide_collision_count()):
		var collision := get_slide_collision(index)
		if collision.get_normal().y < 0.5:
			continue
		var other := collision.get_collider() as CharacterMovement
		if other == null or other == self:
			continue
		var away := global_position - other.global_position
		away.y = 0.0
		if away.length_squared() < 0.0004:
			away = -global_transform.basis.z
		away = away.normalized()
		velocity.x = away.x * 5.0
		velocity.z = away.z * 5.0
		velocity.y = maxf(velocity.y, 2.5)
		global_position += away * 0.05
		return

## Hard knockback into a wall: stop dead against it, stunned.
func _check_wall_splat(planar_before: Vector2) -> void:
	if _stagger_left <= 0.0 or _wall_splat_left > 0.0 or planar_before.length() < wall_splat_speed:
		return
	if movement_mode != MovementMode.NORMAL:
		return
	for index in range(get_slide_collision_count()):
		var collision := get_slide_collision(index)
		var normal := collision.get_normal()
		if absf(normal.y) > 0.5:
			continue
		var collider := collision.get_collider() as Node
		if collider != null and (collider is CharacterBody3D or HealthComponent.find_on(collider) != null):
			continue
		if Vector2(normal.x, normal.z).normalized().dot(planar_before.normalized()) > -0.4:
			continue
		_wall_splat_left = wall_splat_stun
		_launched = false
		_hang_left = 0.0
		_stagger_left = maxf(_stagger_left, wall_splat_stun)
		velocity = Vector3(normal.x * 0.8, minf(velocity.y, 0.0), normal.z * 0.8)
		face_direction(Vector3(normal.x, 0.0, normal.z), wall_splat_stun)
		rotation.y = atan2(-normal.x, -normal.z)
		wall_splatted.emit(normal)
		if collider != null and collider.is_in_group(StoneWall.BREAKABLE_GROUP):
			StoneWall.smash(collider as Node3D, self)
		return

## Reversing direction at speed plants the feet for a moment before running the other way.
func _update_skid(delta: float, grounded: bool, has_input: bool) -> void:
	if _skid_left > 0.0:
		_skid_left -= delta
		velocity.x = move_toward(velocity.x, 0.0, skid_friction * delta)
		velocity.z = move_toward(velocity.z, 0.0, skid_friction * delta)
		return
	if not grounded or not has_input or _skid_cooldown > 0.0 or can_ice_skate and _sprint_active:
		return
	if _faces_aim():
		return   # strafing or stepping back: the body doesn't turn round, so there's nothing to plant for
	var planar := Vector3(velocity.x, 0.0, velocity.z)
	if planar.length() < base_speed * 0.85:
		return
	if planar.normalized().dot(_requested_direction) > -0.45:
		return
	_skid_left = skid_seconds
	_skid_cooldown = 0.45
	face_direction(planar.normalized(), skid_seconds)
	skidded.emit(planar.normalized())

## How far the held direction points behind the aim: 0 forwards and sideways, 1 straight and diagonally back.
func _backwardness() -> float:
	var aim := Vector3(aim_forward.x, 0.0, aim_forward.z)
	if aim.length_squared() < 0.01 or _requested_direction.length_squared() < 0.001:
		return 0.0
	return clampf(inverse_lerp(-0.2, -0.6, _requested_direction.dot(aim.normalized())), 0.0, 1.0)

## Facing the aim while moving (strafing, backing away) instead of turning to the way they run, as a sprint does.
func _faces_aim() -> bool:
	if Vector2(aim_forward.x, aim_forward.z).length_squared() < 0.01 or _requested_direction.length_squared() < 0.001:
		return false
	if movement_mode != MovementMode.NORMAL or _railing or _skating:
		return false
	return not _sprint_active

## Skating carves: the velocity turns gradually toward the stick while speed builds up.
func _apply_ice_skate(delta: float) -> void:
	var planar := Vector3(velocity.x, 0.0, velocity.z)
	var speed := planar.length()
	if speed < 1.0:
		planar = _requested_direction * maxf(speed, 1.0)
		speed = planar.length()
	_carve_toward(_requested_direction, delta)
	planar = Vector3(velocity.x, 0.0, velocity.z)
	var direction := planar.normalized() if planar.length() > 0.01 else _requested_direction
	speed = move_toward(speed, ice_skate_speed * speed_multiplier, ice_skate_acceleration * delta)
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed

func _carve_toward(wanted: Vector3, delta: float) -> void:
	var planar := Vector3(velocity.x, 0.0, velocity.z)
	var speed := planar.length()
	if speed < 0.5 or wanted.is_zero_approx():
		velocity.x = wanted.x * maxf(speed, 1.0)
		velocity.z = wanted.z * maxf(speed, 1.0)
		return
	var current := planar / speed
	var angle := current.signed_angle_to(wanted, Vector3.UP)
	var step := clampf(angle, -ice_skate_turn_rate * delta, ice_skate_turn_rate * delta)
	var turned := current.rotated(Vector3.UP, step)
	velocity.x = turned.x * speed
	velocity.z = turned.z * speed

## Starts/maintains/ends the Water bender's ice rail.
func _update_ice_rail(delta: float, grounded: bool) -> void:
	if not can_ice_rail:
		return
	var skating_now := can_ice_skate and _sprint_active and _requested_direction.length_squared() > 0.001 and not _input_locked
	if not _railing:
		# Jump while skating on the ground starts climbing a rail instead of a normal jump.
		if _jump_fresh and grounded and skating_now and _rail_energy > 0.4 and _stagger_left <= 0.0 \
				and movement_mode == MovementMode.NORMAL:
			_railing = true
			_rail_time = 0.0
			# Ride through our own fresh track; it becomes solid again when the ride ends.
			set_collision_mask_value(WATER_SURFACE_LAYER, false)
			_jump_fresh = false
			_jump_buffer_left = 0.0
			ice_rail_started.emit()
		return
	_rail_energy = maxf(_rail_energy - ice_rail_drain_rate * delta, 0.0)
	_rail_time += delta
	# Back on real ground (diving down, or just levelled out at ground height): normal skating resumes.
	var touched_ground := not _jump_held and velocity.y <= 0.05 and _rail_time > 0.3 and _ground_distance() < 0.2
	if not skating_now or _rail_energy <= 0.0 or _stagger_left > 0.0 or movement_mode != MovementMode.NORMAL or touched_ground:
		_end_rail()

## Distance to real ground (layer 1) below the feet, ignoring ice tracks; INF past `reach`.
func _ground_distance(reach: float = 3.0) -> float:
	var world := get_world_3d()
	if world == null:
		return INF
	var origin := global_position + Vector3.UP * 0.1
	var query := PhysicsRayQueryParameters3D.create(origin, origin + Vector3.DOWN * reach, 1, [get_rid()])
	var hit := world.direct_space_state.intersect_ray(query)
	return INF if hit.is_empty() else origin.distance_to(hit.position) - 0.1

func _perform_air_jump() -> void:
	_air_jumps_left -= 1
	if movement_mode == MovementMode.DASH:
		end_movement_ability()
	velocity.y = air_jump_velocity * air_jump_scale
	# Redirect momentum toward the stick so the double jump can change course.
	if _requested_direction.length_squared() > 0.001:
		var planar_speed := maxf(Vector2(velocity.x, velocity.z).length(), base_speed)
		velocity.x = _requested_direction.x * planar_speed
		velocity.z = _requested_direction.z * planar_speed
	_jump_buffer_left = 0.0
	var forward := aim_forward
	forward.y = 0.0
	if forward.length_squared() < 0.01:
		forward = -global_transform.basis.z
		forward.y = 0.0
	air_jump_forward = forward.normalized() if forward.length_squared() > 0.0001 else Vector3.FORWARD
	last_air_jump_backward = _requested_direction.length_squared() > 0.001 			and _requested_direction.normalized().dot(air_jump_forward) < -0.5
	air_jump_started.emit()

func _try_start_wall_run() -> void:
	if _requested_direction.length_squared() < 0.001:
		return
	var planar_velocity := Vector3(velocity.x, 0.0, velocity.z)
	if planar_velocity.length() < wall_run_minimum_momentum:
		return
	var wall_hit := _find_side_wall()
	if wall_hit.is_empty():
		return
	var normal: Vector3 = wall_hit.normal
	var along_wall := _requested_direction.slide(normal)
	if along_wall.length() < wall_run_input_threshold:
		return
	_wall_normal = normal
	if aim_forward != Vector3.ZERO:
		rotation.y = atan2(-along_wall.x, -along_wall.z)   # strafed onto it: turn to run along it
	_wall_run_time_left = wall_run_max_duration
	_air_jumps_left = max_air_jumps
	movement_mode = MovementMode.WALL_RUN

func _find_side_wall() -> Dictionary:
	# Sides of the way they travel (a strafing fighter's body faces the aim instead).
	var forward := _requested_direction if _requested_direction.length_squared() > 0.01 else -global_transform.basis.z.normalized()
	var side := forward.cross(Vector3.UP).normalized()
	# Straight out to each side, plus 45 degrees ahead so a wall met at an angle still catches.
	var best: Dictionary = {}
	for direction in [-side, side, (forward - side).normalized(), (forward + side).normalized()]:
		var hit := _raycast_wall(direction, wall_detection_distance)
		if not hit.is_empty() and (best.is_empty() or float(hit.distance) < float(best.distance)):
			best = hit
	return best

func get_wall_run_normal() -> Vector3:
	return _wall_normal

## Set by the latest wall jump (read by the animation rig on wall_jump_started): whether it
## left a wall run (else it was a wall kick), and the wall's normal at that moment.
var last_wall_jump_from_run: bool = false
var last_wall_jump_normal: Vector3 = Vector3.ZERO

## A jump out of a dodge: low and long.
const LONG_JUMP_SPEED: float = 12.5
const LONG_JUMP_RISE: float = 0.82
var _long_jumping: bool = false
const VAULT_LIFT: float = 7.6
var _vaulted: bool = false

static func planar_speed_of(speed: Vector3) -> float:
	return Vector2(speed.x, speed.z).length()

## Moving in the air into a wall whose top is between the waist and just overhead: over it, once per jump.
func _try_vault() -> bool:
	if _vaulted or net_puppet or movement_mode != MovementMode.NORMAL or _launched or _stagger_left > 0.0 or velocity.y > 3.5 \
			or _railing or cling_enabled or _requested_direction.length_squared() < 0.01:
		return false
	var hit := _raycast_wall(_requested_direction, wall_detection_distance * 0.8)
	if hit.is_empty() or _requested_direction.dot(-(hit.normal as Vector3)) < 0.75:
		return false
	var space := get_world_3d().direct_space_state
	var over := global_position + Vector3.UP * 2.05
	var ahead := _requested_direction * (wall_detection_distance + 0.5)
	if not space.intersect_ray(PhysicsRayQueryParameters3D.create(over, over + ahead, collision_mask, [get_rid()])).is_empty():
		return false
	var edge := over + _requested_direction * (float(hit.distance) + 0.25)   # just past its face: thin walls count too
	var top := space.intersect_ray(PhysicsRayQueryParameters3D.create(edge, edge + Vector3.DOWN * 1.6, 1, [get_rid()]))
	if top.is_empty() or (top.normal as Vector3).y < 0.75:
		return false
	_vaulted = true
	velocity = Vector3(_requested_direction.x * 3.0, VAULT_LIFT, _requested_direction.z * 3.0)
	vaulted.emit()
	return true

## Jump pressed in the air next to any wall (facing it included): kick off it, up and away.
func _try_wall_kick() -> bool:
	var forward := -global_transform.basis.z.normalized()
	var reach := _requested_direction if _requested_direction.length_squared() > 0.01 else forward
	var hit := _raycast_wall(reach.normalized(), wall_detection_distance + 0.2)
	if hit.is_empty():
		hit = _find_side_wall()
	if hit.is_empty():
		return false
	var normal: Vector3 = hit.normal
	normal.y = 0.0
	normal = normal.normalized()
	if _last_kick_normal != Vector3.ZERO and normal.dot(_last_kick_normal) > 0.7:
		return false
	_last_kick_normal = normal
	_wall_normal = normal
	_perform_wall_jump()
	# Turn away from the wall so the next wall (or the fight) is ahead, and keep facing that way
	# for the push-off even while the stick still points at the wall.
	rotation.y = atan2(-normal.x, -normal.z)
	face_direction(normal, wall_kick_facing_seconds)
	return true

# --- Surface cling (Shadow Meld on walls) --------------------------------------------

## Seconds since this fighter was launched (0 when not launched). Air's juggle reads it.
func get_airtime() -> float:
	return _launch_time if _launched else 0.0

## Water's Shatter refills the Ice gauge.
func refill_ice_rail() -> void:
	_rail_energy = ice_rail_max_seconds

func is_clinging() -> bool:
	return movement_mode == MovementMode.CLING

## The wall's outward normal while clinging (ZERO otherwise).
func get_cling_normal() -> Vector3:
	return _cling_normal if is_clinging() else Vector3.ZERO

## Stop clinging where he is (no hop). Safe to call when not clinging.
func end_cling() -> void:
	if movement_mode == MovementMode.CLING:
		movement_mode = MovementMode.NORMAL
	_cling_normal = Vector3.ZERO

func _try_start_cling() -> void:
	var into := Vector3(_requested_direction.x, 0.0, _requested_direction.z).normalized()
	var hit := _raycast_wall(into, wall_detection_distance * 0.8)
	if hit.is_empty() or into.dot(-(hit.normal as Vector3)) < 0.5:
		return
	end_movement_ability()
	movement_mode = MovementMode.CLING
	_cling_normal = (hit.normal as Vector3)
	velocity = Vector3.ZERO

## Keeps the wall under him; false once it ends (top or edge) or he walks off it on the ground.
func _refresh_cling(grounded: bool) -> bool:
	var into := -_cling_normal
	if grounded and _requested_direction.dot(into) < -0.3:
		return false
	var hit := _raycast_wall(into, wall_detection_distance + 0.4)
	if hit.is_empty() or (hit.normal as Vector3).dot(_cling_normal) < 0.6:
		return false
	_cling_normal = _cling_normal.slerp(hit.normal, 0.3).normalized()
	return true

## Toward the wall climbs, away descends, sideways travels along it; he presses into it.
func _apply_cling(delta: float) -> void:
	var into := -_cling_normal
	var climb := _requested_direction.dot(into)
	var lateral := _requested_direction - into * climb
	lateral.y = 0.0
	var target := (lateral + Vector3.UP * climb) * cling_speed * speed_multiplier
	velocity = velocity.move_toward(target, 40.0 * delta)
	velocity -= _cling_normal * velocity.dot(_cling_normal)   # no drifting off the surface
	velocity += into * 1.5   # keep contact

func _raycast_wall(direction: Vector3, distance: float) -> Dictionary:
	var world := get_world_3d()
	if world == null:
		return {}
	var origin := global_position + Vector3.UP * 0.9
	var query := PhysicsRayQueryParameters3D.create(origin, origin + direction * distance, collision_mask, [get_rid()])
	query.collide_with_areas = false
	var hit := world.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return {}
	var normal: Vector3 = hit.normal
	# Reject floors, ceilings, steep ledges, and non-static actors as run surfaces.
	if absf(normal.y) > 0.35 or not (hit.collider is StaticBody3D):
		return {}
	hit["distance"] = origin.distance_to(hit.position)
	return hit

func _refresh_wall_run(_delta: float) -> bool:
	if _requested_direction.length_squared() < 0.001:
		return false
	if _requested_direction.dot(_wall_normal) > 0.45:
		return false
	var along_wall := _requested_direction.slide(_wall_normal)
	if along_wall.length() < wall_run_input_threshold:
		return false
	var hit := _raycast_wall(-_wall_normal, wall_detection_distance + 0.25)
	if hit.is_empty():
		return false
	var hit_normal: Vector3 = hit.normal
	# Detach at sharp corners rather than snapping to a different wall normal.
	if hit_normal.dot(_wall_normal) < 0.65:
		return false
	_wall_normal = _wall_normal.slerp(hit_normal, 0.2).normalized()
	return true

func _apply_wall_run_movement(delta: float) -> void:
	var tangent := _requested_direction.slide(_wall_normal).normalized()
	if tangent.is_zero_approx():
		_detach_from_wall(true)
		return
	var planar_velocity := Vector3(velocity.x, 0.0, velocity.z)
	var current_tangent_speed := planar_velocity.dot(tangent)
	var target_speed := maxf(wall_run_speed, current_tangent_speed)
	var next_planar_velocity := tangent * move_toward(current_tangent_speed, target_speed, air_acceleration * delta)
	var wall_hit := _raycast_wall(-_wall_normal, wall_detection_distance + 0.25)
	if not wall_hit.is_empty():
		var distance_error: float = wall_hit.distance - wall_run_wall_distance
		var correction := clampf(distance_error * wall_run_wall_correction, -2.0, 2.0)
		next_planar_velocity -= _wall_normal * correction
	velocity.x = next_planar_velocity.x
	velocity.z = next_planar_velocity.z
	_wall_run_time_left -= delta
	if _wall_run_time_left <= 0.0:
		_detach_from_wall(true)

func _perform_wall_jump() -> void:
	last_wall_jump_from_run = movement_mode == MovementMode.WALL_RUN
	last_wall_jump_normal = _wall_normal
	var tangent_momentum := Vector3(velocity.x, 0.0, velocity.z).slide(_wall_normal)
	velocity.x = tangent_momentum.x + _wall_normal.x * wall_jump_outward_force
	velocity.z = tangent_momentum.z + _wall_normal.z * wall_jump_outward_force
	velocity.y = wall_jump_upward_force
	_jump_buffer_left = 0.0
	_coyote_time_left = 0.0
	_detach_from_wall(true)
	wall_jump_started.emit()

func _detach_from_wall(apply_reattach_delay: bool) -> void:
	if movement_mode == MovementMode.WALL_RUN:
		movement_mode = MovementMode.NORMAL
	_wall_normal = Vector3.ZERO
	_wall_run_time_left = 0.0
	if apply_reattach_delay:
		_wall_reattach_left = wall_reattachment_delay
