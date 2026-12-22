class_name GreatswordGripIK
extends SkeletonModifier3D
## Puts Steel's left fist on the greatsword's grip (D63 polish). The sword is rigid in his right
## fist along the hilt line measured on Mixamo's X Bot; retargeting the pack onto Steel's
## proportions leaves his left fist 15-18 cm off that line. Two-bone IK on the left arm moves the
## fist back onto the grip, keeping the clip's elbow direction and the hand's own rotation. The
## fist keeps the clip's slide along the grip, clamped to the grip below the right fist.
## Added by SteelGreatsword as a child of the visible model's skeleton; `influence` fades it in
## and out with the draw and the sheath.

var sword: SteelGreatsword
## Where the left fist's centre may sit along the blade axis (sword space, metres from the grip's
## middle): the grip runs from -0.15 to +0.15 and the right fist takes the top.
const ALONG: Vector2 = Vector2(-0.12, -0.035)

var _bones: PackedInt32Array = PackedInt32Array()
var _fingers: PackedInt32Array = PackedInt32Array()
## How firmly the hand holds on while the arm has room to reach across him (0..1).
var _hold: float = 1.0
const LET_GO_SECONDS: float = 0.1

func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null or sword == null or influence <= 0.0:
		return
	if _bones.is_empty():
		for bone_name in ["upperarm_l", "lowerarm_l", "hand_l", "hand_r"]:
			_bones.append(skeleton.find_bone(bone_name))
		for finger in ["index", "middle", "ring", "pinky"]:
			for joint in ["01", "03"]:
				_fingers.append(skeleton.find_bone("%s_%s_l" % [finger, joint]))
	if -1 in _bones or -1 in _fingers:
		return
	var upper := skeleton.get_bone_global_pose(_bones[0])
	var lower := skeleton.get_bone_global_pose(_bones[1])
	var hand := skeleton.get_bone_global_pose(_bones[2])
	# Sword in skeleton space, from the right hand (as SteelGreatsword places it).
	var blade := skeleton.get_bone_global_pose(_bones[3]) * sword.hand_transform
	var fist := Vector3.ZERO
	for bone in _fingers:
		fist += skeleton.get_bone_global_pose(bone).origin
	fist /= float(_fingers.size())
	var on_blade := blade.affine_inverse() * fist
	var target_fist := blade * Vector3(0.0, clampf(on_blade.y, ALONG.x, ALONG.y), 0.0)
	var target := hand.origin + (target_fist - fist)   # wrist target: move the whole hand
	# A hilt so far across that a straight arm would cut through him: the hand lets go until it comes back.
	var spine := [skeleton.get_bone_global_pose(skeleton.find_bone(&"pelvis")).origin, skeleton.get_bone_global_pose(skeleton.find_bone(&"spine_03")).origin]
	var crossing := Geometry3D.get_closest_points_between_segments(upper.origin, target, spine[0], spine[1])
	var clear := crossing[0].distance_to(crossing[1]) > PoseSmoother.FOLDED_RADIUS
	_hold = move_toward(_hold, 1.0 if clear else 0.0, get_process_delta_time() / LET_GO_SECONDS)
	target = hand.origin.lerp(target, influence * _hold)
	var shoulder := upper.origin
	var elbow := lower.origin
	var wrist := hand.origin
	var l1 := shoulder.distance_to(elbow)
	var l2 := elbow.distance_to(wrist)
	var to_target := target - shoulder
	var reach := clampf(to_target.length(), absf(l1 - l2) + 0.001, l1 + l2 - 0.001)
	var u := to_target.normalized()
	# Bend in the clip's own plane: the elbow keeps its side of the shoulder-target line.
	var side := (elbow - shoulder) - u * (elbow - shoulder).dot(u)
	if side.length_squared() < 0.000001:
		return
	side = side.normalized()
	var cos_a := clampf((l1 * l1 + reach * reach - l2 * l2) / (2.0 * l1 * reach), -1.0, 1.0)
	var bent := sqrt(1.0 - cos_a * cos_a) * l1
	side = _clear_of_body(skeleton, shoulder + u * cos_a * l1, side, u, bent)
	var new_elbow := shoulder + u * cos_a * l1 + side * bent
	var new_wrist := shoulder + u * reach
	var turn_upper := Quaternion((elbow - shoulder).normalized(), (new_elbow - shoulder).normalized())
	var upper_basis := Basis(turn_upper) * upper.basis
	var turn_lower := Quaternion((turn_upper * (wrist - elbow)).normalized(), (new_wrist - new_elbow).normalized())
	var lower_basis := Basis(turn_lower) * Basis(turn_upper) * lower.basis
	var parent_basis := skeleton.get_bone_global_pose(skeleton.get_bone_parent(_bones[0])).basis
	skeleton.set_bone_pose_rotation(_bones[0], Quaternion((parent_basis.inverse() * upper_basis).orthonormalized()))
	skeleton.set_bone_pose_rotation(_bones[1], Quaternion((upper_basis.inverse() * lower_basis).orthonormalized()))
	# The hand keeps its animated world rotation (the clip's grip on the hilt).
	skeleton.set_bone_pose_rotation(_bones[2], Quaternion((lower_basis.inverse() * hand.basis).orthonormalized()))

## Crossing swings put the elbow inside the chest: it swings round the arm's own line, the shorter way, until it
## is as far from the spine as PoseSmoother keeps arms.
func _clear_of_body(skeleton: Skeleton3D, middle: Vector3, side: Vector3, axis: Vector3, bent: float) -> Vector3:
	var low := skeleton.get_bone_global_pose(skeleton.find_bone(&"pelvis")).origin
	var high := skeleton.get_bone_global_pose(skeleton.find_bone(&"spine_03")).origin
	var best := side
	var most := 0.0
	for step in range(13):
		for way: float in [1.0, -1.0]:
			var turned := side.rotated(axis, way * deg_to_rad(step * 7.5))
			var elbow := middle + turned * bent
			var room := elbow.distance_to(Geometry3D.get_closest_point_to_segment(elbow, low, high))
			if room > most:
				most = room
				best = turned
			if room >= PoseSmoother.BODY_RADIUS:
				return turned
	return best
