class_name StrideWarp
extends SkeletonModifier3D
## Strafing and walking backwards from the forward run clips: turns the hips and legs to the way the
## fighter travels and winds the spine back, so the feet follow the ground while the chest and head keep
## facing the aim. Past sideways the legs run in reverse instead (`backwards`; the controller plays the walk
## backwards). Runs on the animation source rig, before PoseSmoother.

## Share of the turn taken by the hips; the thighs turn the rest, so the waist never twists too far.
const HIPS_SHARE: float = 0.62
## Turn (radians) past which the legs go backwards, and below which they go forwards again.
const BACKWARDS_ABOVE: float = 1.85
const FORWARDS_BELOW: float = 1.45
const HALFLIFE: float = 0.06
const SPINE: Array[StringName] = [&"spine_01", &"spine_02", &"spine_03"]
const THIGHS: Array[StringName] = [&"thigh_l", &"thigh_r"]

## True while the legs should be played in reverse.
var backwards: bool = false
var _target: float = 0.0
var _angle: float = 0.0

## The travel direction relative to where the body faces (radians, left positive); 0 = straight ahead.
func travel_towards(angle: float) -> void:
	if absf(angle) > BACKWARDS_ABOVE:
		backwards = true
	elif absf(angle) < FORWARDS_BELOW:
		backwards = false
	_target = angle - signf(angle) * PI if backwards else angle

func get_angle() -> float:
	return _angle

func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	_angle = lerpf(_angle, _target, 1.0 - exp2(-get_process_delta_time() / HALFLIFE))
	if absf(_angle) < 0.01:
		return
	var up := (skeleton.global_basis.inverse() * Vector3.UP).normalized()
	turn_bone(skeleton, skeleton.find_bone(&"pelvis"), Basis(up, _angle * HIPS_SHARE))
	for thigh in THIGHS:
		turn_bone(skeleton, skeleton.find_bone(thigh), Basis(up, _angle * (1.0 - HIPS_SHARE)))
	for bone in SPINE:
		turn_bone(skeleton, skeleton.find_bone(bone), Basis(up, -_angle * HIPS_SHARE / SPINE.size()))

## Turns a bone (and everything below it) by `turn`, given in skeleton space, about its own joint.
static func turn_bone(skeleton: Skeleton3D, bone: int, turn: Basis) -> void:
	if bone < 0:
		return
	var parent := skeleton.get_bone_parent(bone)
	var pose := turn * skeleton.get_bone_global_pose(bone).basis
	if parent >= 0:
		pose = skeleton.get_bone_global_pose(parent).basis.inverse() * pose
	skeleton.set_bone_pose_rotation(bone, pose.get_rotation_quaternion())

static func exp2(value: float) -> float:
	return pow(2.0, value)
