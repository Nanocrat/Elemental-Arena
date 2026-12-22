class_name PoseSmoother
extends SkeletonModifier3D
## Inertialization for the animation source rig: when the pose is cut (a new clip, an abort, a state
## change, a sudden turn) the body carries on from where it was, at the speed it was moving, and
## eases into the new clip. Clips can therefore be switched with no crossfade at any moment.
## Sits before the RetargetModifier3D, so every fighter model gets the smoothed pose. It also
## keeps the feet from sinking into the floor (`floor_active`).

## Seconds in which half of a cut's difference is gone.
const DEFAULT_HALFLIFE: float = 0.05
## The whole body swings round no quicker than this (a limb is light, a turn is not).
const TURN_HALFLIFE: float = 0.065
## Frames after request() in which a jump in the pose counts as the cut (the tree switches a frame late).
const ARMED_FRAMES: int = 4
## A joint turning this much more than in the frame before is a cut (radians, while armed).
const CUT_RADIANS: float = 0.07
const CUT_METRES: float = 0.015
## A joint lurching this much in one frame is smoothed even when nothing asked for it: no real move does
## that, but a fade between two far-apart poses flips over to the other side.
const LURCH_RADIANS: float = 1.0
## The same for the whole body turning.
const TURN_RADIANS: float = 0.35
## Speed carried over a cut even when the pose barely differs (radians or metres per second).
const MIN_CARRIED_SPEED: float = 2.0
const FLOOR_BONES: Array[StringName] = [&"ball_l", &"ball_r"]
## Lowest the ball joint may go: its height above the sole in the rest pose.
const FLOOR_HEIGHT: float = 0.012
## Elbows and hands stay this far from the line through the spine: a blend takes the short way, which can be
## through the body. Clips that hold the arms closer (folded arms) only keep the smaller distance.
const BODY_RADIUS: float = 0.18
const FOLDED_RADIUS: float = 0.13
## How quickly that correction may change (radians per second): it switches sides when an arm crosses the spine.
const CLEAR_SPEED: float = 14.0
const ARMS: Array[Array] = [[&"upperarm_l", &"lowerarm_l"], [&"lowerarm_l", &"hand_l"], [&"upperarm_r", &"lowerarm_r"], [&"lowerarm_r", &"hand_r"]]

## True while the fighter stands on the ground (set by PlayerAnimationController).
var floor_active: bool = false

var _halflife: float = DEFAULT_HALFLIFE
var _armed: int = 0
var _pelvis: int = -1
var _floor_indices: Array[int] = []
var _last_tick: int = -1
var _has_history: bool = false
## Per bone: the incoming pose last frame, how fast it turned, and what was shown.
var _input: Array[Quaternion] = []
var _step: PackedFloat32Array = []
var _step_before: PackedFloat32Array = []
var _shown: Array[Quaternion] = []
var _speed: PackedVector3Array = []
## Per bone: the remaining difference to the incoming pose, and its speed.
var _offset: PackedVector3Array = []
var _offset_speed: PackedVector3Array = []
var _input_hips: Vector3
var _hips_step: float = 0.0
var _shown_hips: Vector3
var _hips_speed: Vector3
var _hips_offset: Vector3
var _hips_offset_speed: Vector3
var _lift: float = 0.0
## Per joint of ARMS: how far the clip itself keeps it from the spine, within the two radii above.
var _room: Array[float] = [0.0, 0.0, 0.0, 0.0]
## And the turn that keeps it clear.
var _clearing: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
## The cut was seen last frame; this frame shows how fast the new clip moves.
var _cut_seen: bool = false
var _easing: bool = false

## The next pose jump (within a few frames) is a cut to smooth over, half gone after `halflife`.
func request(halflife: float = DEFAULT_HALFLIFE) -> void:
	_armed = ARMED_FRAMES
	_halflife = clampf(halflife, 0.015, 0.12)

func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	var count := skeleton.get_bone_count()
	if _input.size() != count:
		_set_up(skeleton, count)
	_measure_room(skeleton)
	var delta := get_process_delta_time()
	var tick := Engine.get_process_frames()
	if tick == _last_tick or delta <= 0.0:   # a second update in the same frame shows the same pose
		_apply(skeleton)
		_keep_arms_out(skeleton, 0.0)
		_keep_above_floor(skeleton, 0.0)
		return
	_last_tick = tick
	# The hips are tracked in world rotation, so the body snapping round is a cut like any other.
	var facing := skeleton.global_basis.get_rotation_quaternion()
	var pose: Array[Quaternion] = []
	pose.resize(count)
	var jump := 0.0
	var turn := 0.0
	for bone in range(count):
		var rotation_now := skeleton.get_bone_pose_rotation(bone)
		if bone == _pelvis:
			rotation_now = facing * skeleton.get_bone_global_pose(bone).basis.get_rotation_quaternion()
		pose[bone] = rotation_now
		if _has_history:
			var step := _input[bone].angle_to(rotation_now)
			jump = maxf(jump, step - _step[bone])
			if bone == _pelvis:
				turn = step - _step[bone]
			_step[bone] = step
	# Two cuts on consecutive frames (a kick ends, then the legs go back to the run): the second one would
	# pass for the new clip's speed. The step is compared with the one before the first cut.
	var again := false
	if _cut_seen:
		for bone in range(count):
			again = again or _step[bone] - _step_before[bone] > LURCH_RADIANS
	var hips := skeleton.get_bone_pose_position(_pelvis)
	var hips_step := hips.distance_to(_input_hips)
	var cut := _has_history and ((_armed > 0 and (jump > CUT_RADIANS or hips_step - _hips_step > CUT_METRES)) or jump > LURCH_RADIANS or turn > TURN_RADIANS or again)
	_armed = maxi(_armed - 1, 0)
	if not _has_history:
		_shown = pose.duplicate()
		_shown_hips = hips
		_has_history = true
	elif cut:
		# Carry on with last frame's motion; the new clip's own speed is only known next frame.
		_cut_seen = true
		_easing = true
		for bone in range(count):
			_shown[bone] = _turned(_shown[bone], _speed[bone] * delta)
		_shown_hips += _hips_speed * delta
	elif _easing:
		_ease(pose, hips, delta, count)
	else:
		for bone in range(count):
			_speed[bone] = _between(_shown[bone], pose[bone]) / delta
			_shown[bone] = pose[bone]
		_hips_speed = (hips - _shown_hips) / delta
		_shown_hips = hips
	_step_before = _step.duplicate()
	for bone in range(count):
		_input[bone] = pose[bone]
	_input_hips = hips
	_hips_step = hips_step
	_apply(skeleton)
	_keep_arms_out(skeleton, delta)
	_keep_above_floor(skeleton, delta)

## Critically damped decay of the difference to the incoming pose.
func _ease(pose: Array[Quaternion], hips: Vector3, delta: float, count: int) -> void:
	var limb_damping := 2.0 * log(2.0) / _halflife
	var damping := limb_damping
	var decay := exp(-damping * delta)
	var largest := 0.0
	for bone in range(count):
		damping = 2.0 * log(2.0) / maxf(_halflife, TURN_HALFLIFE) if bone == _pelvis else limb_damping
		decay = exp(-damping * delta)
		if _cut_seen:
			_offset[bone] = _between(pose[bone], _shown[bone])
			_offset_speed[bone] = (_speed[bone] - _between(_input[bone], pose[bone]) / delta).limit_length(
					maxf(_offset[bone].length() * damping, MIN_CARRIED_SPEED))   # no more than settles without overshooting
		var pull := _offset_speed[bone] + _offset[bone] * damping
		_offset[bone] = (_offset[bone] + pull * delta) * decay
		_offset_speed[bone] = (_offset_speed[bone] - pull * damping * delta) * decay
		largest = maxf(largest, _offset[bone].length())
		var shown := _turned(pose[bone], _offset[bone])
		_speed[bone] = _between(_shown[bone], shown) / delta
		_shown[bone] = shown
	damping = limb_damping
	decay = exp(-damping * delta)
	if _cut_seen:
		_hips_offset = _shown_hips - hips
		_hips_offset_speed = _hips_speed - (hips - _input_hips) / delta
	var hips_pull := _hips_offset_speed + _hips_offset * damping
	_hips_offset = (_hips_offset + hips_pull * delta) * decay
	_hips_offset_speed = (_hips_offset_speed - hips_pull * damping * delta) * decay
	_hips_speed = (hips + _hips_offset - _shown_hips) / delta
	_shown_hips = hips + _hips_offset
	_cut_seen = false
	_easing = largest > 0.002 or _hips_offset.length() > 0.0005

func _apply(skeleton: Skeleton3D) -> void:
	if not _easing:
		return
	for bone in range(_shown.size()):
		if bone != _pelvis:
			skeleton.set_bone_pose_rotation(bone, _shown[bone])
	var parent := skeleton.get_bone_parent(_pelvis)
	var above := skeleton.global_basis.get_rotation_quaternion()
	if parent >= 0:
		above *= skeleton.get_bone_global_pose(parent).basis.get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(_pelvis, (above.inverse() * _shown[_pelvis]).normalized())
	skeleton.set_bone_pose_position(_pelvis, _shown_hips)

func _measure_room(skeleton: Skeleton3D) -> void:
	var low := skeleton.get_bone_global_pose(_pelvis).origin
	var high := skeleton.get_bone_global_pose(skeleton.find_bone(&"spine_03")).origin
	for index in range(ARMS.size()):
		var at := skeleton.get_bone_global_pose(skeleton.find_bone(ARMS[index][1])).origin
		_room[index] = clampf(at.distance_to(Geometry3D.get_closest_point_to_segment(at, low, high)), FOLDED_RADIUS, BODY_RADIUS)

## Swings an arm out and round the front of the chest (round the side when it is behind him) until it is clear
## of the torso: the shoulder moves the elbow, then the elbow moves the hand.
func _keep_arms_out(skeleton: Skeleton3D, delta: float) -> void:
	var chest := skeleton.find_bone(&"spine_03")
	var low := skeleton.get_bone_global_pose(_pelvis).origin
	var high := skeleton.get_bone_global_pose(chest).origin
	var front := skeleton.get_bone_global_pose(chest).basis * skeleton.get_bone_global_rest(chest).basis.inverse() * Vector3.BACK
	for index in range(ARMS.size()):
		var hinge := skeleton.find_bone(ARMS[index][0])
		var joint := skeleton.find_bone(ARMS[index][1])
		var from := skeleton.get_bone_global_pose(hinge).origin
		var before := skeleton.get_bone_pose_rotation(hinge)
		var outward := (high - low).cross(front).normalized() * (1.0 if index < 2 else -1.0)   # the left arm is on +X
		for step in range(6):
			var at := skeleton.get_bone_global_pose(joint).origin
			var out := at - Geometry3D.get_closest_point_to_segment(at, low, high)
			var depth := _room[index] - out.length()
			if depth < 0.001:
				break
			var reach := (at - from).normalized()
			var way := (out.normalized() + (front if out.dot(front) >= 0.0 else outward)).slide(reach).normalized()
			var push := depth / maxf(way.dot(out.normalized()), 0.4)
			StrideWarp.turn_bone(skeleton, hinge, Basis(Quaternion(reach, (at + way * push - from).normalized())))
		var wanted := _between(before, skeleton.get_bone_pose_rotation(hinge))
		_clearing[index] += (wanted - _clearing[index]).limit_length(CLEAR_SPEED * delta)
		skeleton.set_bone_pose_rotation(hinge, _turned(before, _clearing[index]))

## Lifts the hips by however far the lower foot is under the floor.
func _keep_above_floor(skeleton: Skeleton3D, delta: float) -> void:
	var lowest := INF
	for bone in _floor_indices:
		lowest = minf(lowest, skeleton.get_bone_global_pose(bone).origin.y)
	var wanted := maxf(FLOOR_HEIGHT - lowest, 0.0) if floor_active else 0.0
	# Up at once (a foot must not dip in), down gently.
	_lift = wanted if wanted > _lift else lerpf(_lift, wanted, 1.0 - exp(-18.0 * delta))
	if _lift < 0.0005:
		return
	var parent := skeleton.get_bone_parent(_pelvis)
	var up := Vector3.UP * _lift
	if parent >= 0:
		up = skeleton.get_bone_global_pose(parent).basis.inverse() * up
	skeleton.set_bone_pose_position(_pelvis, skeleton.get_bone_pose_position(_pelvis) + up)

func _set_up(skeleton: Skeleton3D, count: int) -> void:
	_pelvis = skeleton.find_bone(&"pelvis")
	_floor_indices.clear()
	for bone_name in FLOOR_BONES:
		_floor_indices.append(skeleton.find_bone(bone_name))
	_input.resize(count)
	_shown.resize(count)
	_step.resize(count)
	_step_before.resize(count)
	_speed.resize(count)
	_offset.resize(count)
	_offset_speed.resize(count)

## Rotation vector (axis * radians, the short way round) turning `from` into `to`.
static func _between(from: Quaternion, to: Quaternion) -> Vector3:
	var turn := to * from.inverse()
	if turn.w < 0.0:
		turn = -turn
	var sine := Vector3(turn.x, turn.y, turn.z)
	var length := sine.length()
	return sine * 2.0 if length < 0.00001 else sine * (2.0 * atan2(length, turn.w) / length)

static func _turned(from: Quaternion, by: Vector3) -> Quaternion:
	var angle := by.length()
	return from if angle < 0.00001 else (Quaternion(by / angle, angle) * from).normalized()
