class_name LivingSpine
extends SkeletonModifier3D
## What the clips can't know: the head and chest turn to watch the opponent, and a blow bends the body the way it
## lands, on top of whatever is playing (so an attack in progress still shows the hits it takes).
## Runs on the animation source rig between PoseSmoother and the retarget.

## Share of the look taken by each bone, and of a blow's bend.
const LOOK: Dictionary = {&"spine_03": 0.2, &"neck_01": 0.3, &"Head": 0.5}
const BEND: Dictionary = {&"spine_01": 0.3, &"spine_02": 0.3, &"spine_03": 0.25, &"neck_01": 0.15}
## How far the head goes from straight ahead (radians); past GIVE_UP he looks ahead again.
const MAX_YAW: float = 1.1
const MAX_PITCH: float = 0.5
const GIVE_UP: float = 2.0
const LOOK_SHARPNESS: float = 7.0
## The bend springs back in about a third of a second.
const STIFFNESS: float = 240.0
const DAMPING: float = 20.0
const MAX_BEND: float = 0.42

## The node whose +Z is the way the body faces.
var facing: Node3D
var look_at_point: Vector3
## 0 = looks where the clip looks.
var look_weight: float = 0.0
var _yaw: float = 0.0
var _pitch: float = 0.0
## World-space rotation vector.
var _bend: Vector3 = Vector3.ZERO
var _bend_speed: Vector3 = Vector3.ZERO
var _bones: Dictionary = {}

## A blow travelling along `direction`; `strength` 0..1.
func flinch(direction: Vector3, strength: float) -> void:
	direction.y = 0.0
	if direction.is_zero_approx():
		return
	var axis := Vector3.UP.cross(direction.normalized())
	_bend_speed += (axis + Vector3.UP * randf_range(-0.5, 0.5)) * lerpf(5.0, 13.0, clampf(strength, 0.0, 1.0))
	_bend_speed = _bend_speed.limit_length(15.0)

func get_look_yaw() -> float:
	return _yaw

func get_bend() -> Vector3:
	return _bend

func _process(delta: float) -> void:
	var left := minf(delta, 0.1)
	while left > 0.0:
		var step := minf(left, 0.008)   # the same spring at any frame rate
		_bend_speed -= (_bend * STIFFNESS + _bend_speed * DAMPING) * step
		_bend = (_bend + _bend_speed * step).limit_length(MAX_BEND)
		left -= step

func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null or facing == null or not is_inside_tree():
		return
	if _bones.is_empty():
		for bone: StringName in LOOK.keys() + BEND.keys():
			_bones[bone] = skeleton.find_bone(bone)
	var to_skeleton := skeleton.global_basis.orthonormalized().inverse()
	if _bend.length_squared() > 0.00001:
		var axis := (to_skeleton * _bend).normalized()
		for bone: StringName in BEND:
			StrideWarp.turn_bone(skeleton, _bones[bone], Basis(axis, _bend.length() * float(BEND[bone])))
	_look(skeleton, to_skeleton)

func _look(skeleton: Skeleton3D, to_skeleton: Basis) -> void:
	var head: int = _bones[&"Head"]
	if head < 0:
		return
	var wanted := Vector2.ZERO
	var ahead := facing.global_basis.orthonormalized()
	if look_weight > 0.0:
		var to_target := ahead.inverse() * (look_at_point - skeleton.global_transform * skeleton.get_bone_global_pose(head).origin)
		var yaw := atan2(to_target.x, to_target.z)
		var pitch := atan2(to_target.y, Vector2(to_target.x, to_target.z).length())
		if absf(yaw) < GIVE_UP and to_target.length_squared() > 0.09:
			# Turn from where the clip already has the head, not on top of it.
			var turned := skeleton.get_bone_global_pose(head).basis * skeleton.get_bone_global_rest(head).basis.inverse()
			var gaze := ahead.inverse() * (skeleton.global_basis.orthonormalized() * (turned.orthonormalized() * (to_skeleton * ahead.z)))
			wanted.x = clampf(yaw, -MAX_YAW, MAX_YAW) - clampf(atan2(gaze.x, gaze.z), -MAX_YAW, MAX_YAW)
			wanted.y = clampf(pitch, -MAX_PITCH, MAX_PITCH) - clampf(asin(clampf(gaze.y, -1.0, 1.0)), -MAX_PITCH, MAX_PITCH)
			wanted *= look_weight
	var ease_in := 1.0 - exp(-LOOK_SHARPNESS * get_process_delta_time())
	_yaw = lerpf(_yaw, wanted.x, ease_in)
	_pitch = lerpf(_pitch, wanted.y, ease_in)
	if absf(_yaw) + absf(_pitch) < 0.005:
		return
	var up := to_skeleton * ahead.y
	var side := to_skeleton * ahead.x
	for bone: StringName in LOOK:
		var share: float = LOOK[bone]
		StrideWarp.turn_bone(skeleton, _bones[bone], Basis(up, _yaw * share) * Basis(side, -_pitch * share))
