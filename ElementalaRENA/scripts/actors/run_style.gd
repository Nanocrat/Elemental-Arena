class_name RunStyle
extends SkeletonModifier3D
## Makes each fighter run their own way on the shared jog and sprint clips: how far they lean, how they carry
## their arms, how much they bounce and how long their steps are. Runs on the animation source rig between
## StrideWarp and PoseSmoother; `weight` is 0 whenever they aren't running.

## lean: degrees forward. swing: size of the arm swing (1 = the clip's). bounce: rise and fall of the hips
## (1 = the clip's). stride: step length (1 = the clip's; the controller plays shorter steps faster, so feet
## still hold the ground). Small differences only: arms held away from the body or streaming behind it looked stiff.
const STYLES: Dictionary = {
	&"fire": {"lean": 6.0, "swing": 1.12, "bounce": 0.65, "stride": 0.97},
	&"water": {"lean": 3.5, "swing": 0.95, "bounce": 0.5, "stride": 0.98},
	&"earth": {"lean": 7.0, "swing": 1.05, "bounce": 0.85, "stride": 0.95},
	&"air": {"lean": 4.0, "swing": 1.0, "bounce": 0.6, "stride": 1.0},
	&"lightning": {"lean": 10.0, "swing": 1.15, "bounce": 0.5, "stride": 0.9},
	&"shadow": {"lean": 12.0, "swing": 1.0, "bounce": 0.4, "stride": 0.94},
	&"steel": {"lean": 5.0, "swing": 1.0, "bounce": 0.7, "stride": 0.97},
}
const PLAIN: Dictionary = {"lean": 0.0, "swing": 1.0, "bounce": 1.0, "stride": 1.0}
const SPINE: Array[StringName] = [&"spine_01", &"spine_02", &"spine_03"]
const ARMS: Array[StringName] = [&"upperarm_l", &"upperarm_r"]
## Share of the lean the neck gives back, so the eyes stay on the enemy.
const HEAD_UP: float = 0.7
const SHARPNESS: float = 12.0

## The node whose +Z is the way the body faces.
var facing: Node3D
var style: Dictionary = PLAIN
## The clips' average upper-arm rotations and hip height: what `swing` and `bounce` scale around.
var arm_rest: Dictionary = {}
var hips_rest: float = 0.0
## Eased: how much of the style shows (0..1), the same for the arms (busy arms keep their clip), and the lean
## (less when strafing, a little the other way when backing off).
var weight: float = 0.0
var arms: float = 0.0
var lean: float = 0.0
## Shorter (step) and lower (lift) steps for strafes and backing away, as shares of the running ones.
var step: float = 1.0
var lift: float = 1.0
var _step: float = 1.0
var _lift: float = 1.0
var _weight: float = 0.0
var _arms: float = 0.0
var _lean: float = 0.0

## Step length right now, as a share of the clip's.
func get_stride() -> float:
	return lerpf(1.0, float(style.stride) * _step, _weight)

func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null or facing == null or not is_inside_tree():
		return
	var ease_in := 1.0 - exp(-SHARPNESS * get_process_delta_time())
	_weight = lerpf(_weight, weight, ease_in)
	_arms = lerpf(_arms, arms, ease_in)
	_lean = lerpf(_lean, lean, ease_in)
	_step = lerpf(_step, step, ease_in)
	_lift = lerpf(_lift, lift, ease_in)
	if _weight < 0.01:
		return
	var to_skeleton := skeleton.global_basis.orthonormalized().inverse() * facing.global_basis.orthonormalized()
	_steps(skeleton, to_skeleton.y)
	var tip := deg_to_rad(float(style.lean)) * _lean * _weight
	for bone in SPINE:
		StrideWarp.turn_bone(skeleton, skeleton.find_bone(bone), Basis(to_skeleton.x, tip / SPINE.size()))
	StrideWarp.turn_bone(skeleton, skeleton.find_bone(&"neck_01"), Basis(to_skeleton.x, -tip * HEAD_UP))
	var amount := _arms * _weight
	for index in ARMS.size():
		var arm := skeleton.find_bone(ARMS[index])
		if arm_rest.has(ARMS[index]):
			var swung := (arm_rest[ARMS[index]] as Quaternion).slerp(skeleton.get_bone_pose_rotation(arm), lerpf(1.0, float(style.swing), amount))
			skeleton.set_bone_pose_rotation(arm, swung.normalized())

## Longer or shorter steps and more or less bounce: the hips move, then each leg reaches for its new spot.
func _steps(skeleton: Skeleton3D, up: Vector3) -> void:
	var pelvis := skeleton.find_bone(&"pelvis")
	var centre := skeleton.get_bone_global_pose(pelvis).origin
	var feet: Array[Transform3D] = []
	for foot: StringName in [&"foot_l", &"foot_r"]:
		feet.append(skeleton.get_bone_global_pose(skeleton.find_bone(foot)))
	var parent := skeleton.get_bone_parent(pelvis)
	var hips := centre + up * (centre.dot(up) - hips_rest) * (float(style.bounce) - 1.0) * _weight
	skeleton.set_bone_pose_position(pelvis, skeleton.get_bone_global_pose(parent).affine_inverse() * hips if parent >= 0 else hips)
	for index in 2:
		var suffix: String = ["l", "r"][index]
		var leg := PackedInt32Array([skeleton.find_bone("thigh_" + suffix), skeleton.find_bone("calf_" + suffix), skeleton.find_bone("foot_" + suffix)])
		var apart := (feet[index].origin - centre).slide(up)
		var raised := maxf(feet[index].origin.dot(up) - skeleton.get_bone_global_rest(leg[2]).origin.dot(up), 0.0)
		FootPlacement.reach(skeleton, leg, feet[index].origin + apart * (get_stride() - 1.0) + up * raised * (_lift - 1.0) * _weight)
		FootPlacement.set_basis_of(skeleton, leg[2], feet[index].basis)
