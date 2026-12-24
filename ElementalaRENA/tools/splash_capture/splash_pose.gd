extends RefCounted
## Poses a hero model for its splash art, straight on the visible skeleton (nothing here is in the game).
##
## Every direction and place is given as the picture shows it, with the fighter facing the camera:
## +X is the right of the picture (the fighter's left side), +Y up, +Z towards the viewer, in metres.
## A pose starts from what the skeleton holds when this is made (a frame of motion capture) and changes only
## what its dictionary names; every key is optional:
##   hips   {"move": Vector3, "turn": Vector3}   turn = degrees of yaw (+ faces picture right), lean forward, tip (+ to picture right)
##   spine  Vector3                              the same three, shared over the spine on top of the hips
##   look   {"at": Vector3, "tip": float}        where the face points, and the head's tip to the side
##   arm_l, arm_r  [upper arm, forearm, fingers, palm]   four directions; the elbow bends in the plane of the first two
##   hand_l, hand_r  a name in HANDS
##   leg_l, leg_r  {"ankle": Vector3, "knee": Vector3, "toes": Vector3} reaches for a place (knee = where it points), or
##                 {"thigh": Vector3, "calf": Vector3, "toes": Vector3} by direction; optional "ball": toe bend in degrees
##   wind   Vector3                              pull on hanging cloth and hair (models with ClothPhysics)

## Curl of each finger, in degrees per joint: thumb, index, middle, ring, pinky; and how far they fan out.
const HANDS: Dictionary = {
	"fist": [[38, 78, 82, 84, 86], 0.0],
	"open": [[4, 5, 6, 9, 12], 7.0],
	"palm": [[24, 3, 3, 5, 7], 1.0],
	"soft": [[10, 10, 20, 28, 34], 5.0],
	"claw": [[18, 36, 38, 40, 42], 11.0],
	"sword": [[48, 0, 0, 80, 82], 0.0],
	"grip": [[42, 62, 66, 68, 70], 0.0],
}
const FINGERS: Array[String] = ["thumb", "index", "middle", "ring", "pinky"]

var _skeleton: Skeleton3D
## The starting pose, per bone.
var _start: Array[Transform3D] = []

## `facing` turns the starting pose, in degrees (+ is picture right).
func _init(skeleton: Skeleton3D, facing: float) -> void:
	_skeleton = skeleton
	var pelvis := _global("pelvis")
	var turn := Basis(Vector3.UP, deg_to_rad(facing))
	_place("pelvis", Transform3D(turn * pelvis.basis, turn * pelvis.origin))
	for bone in range(skeleton.get_bone_count()):
		_start.append(skeleton.get_bone_pose(bone))

func apply(pose: Dictionary) -> void:
	for bone in range(_start.size()):
		_skeleton.set_bone_pose(bone, _start[bone])
	var hips: Dictionary = pose.get("hips", {})
	var pelvis := _global("pelvis")
	_place("pelvis", Transform3D(_turn(hips.get("turn", Vector3.ZERO)) * pelvis.basis, pelvis.origin + (hips.get("move", Vector3.ZERO) as Vector3)))
	var spine: Vector3 = pose.get("spine", Vector3.ZERO)
	for part in [["spine_01", 0.3], ["spine_02", 0.35], ["spine_03", 0.35]]:
		_rotate(part[0], _about_body(spine * float(part[1])))
	for side in ["l", "r"]:
		if pose.has("leg_" + side):
			_leg(side, pose["leg_" + side])
		if pose.has("arm_" + side):
			_arm(side, pose["arm_" + side])
		if pose.has("hand_" + side):
			_fingers(side, HANDS[pose["hand_" + side]])
	if pose.has("look"):
		_look(pose["look"]["at"], pose["look"].get("tip", 0.0))

## Yaw, lean and tip as a rotation: tip and lean happen in the turned body.
func _turn(degrees: Vector3) -> Basis:
	return Basis(Vector3.UP, deg_to_rad(degrees.x)) * Basis(Vector3.RIGHT, deg_to_rad(degrees.y)) * Basis(Vector3.BACK, deg_to_rad(-degrees.z))

## The same, about the axes of the body as the hips have turned it.
func _about_body(degrees: Vector3) -> Basis:
	var body := _global("pelvis").basis * _rest("pelvis").basis.inverse()
	return (body * _turn(degrees) * body.inverse()).orthonormalized()

func _look(at: Vector3, tip: float) -> void:
	var facing := at.normalized()
	var target := Basis.looking_at(facing, Vector3.UP, true) * Basis(Vector3.BACK, deg_to_rad(-tip))
	var neck := _global("neck_01") if _skeleton.find_bone("neck_01") >= 0 else Transform3D.IDENTITY
	var turned := target.get_rotation_quaternion()
	# The neck goes half of the way, so the head doesn't swivel on a stiff neck.
	var neck_rest := _rest("neck_01").basis
	var chest := (neck.basis * neck_rest.inverse()).orthonormalized().get_rotation_quaternion()
	_place("neck_01", Transform3D(Basis(chest.slerp(turned, 0.45)) * neck_rest, neck.origin))
	_place("Head", Transform3D(target * _rest("Head").basis, _global("Head").origin))

func _arm(side: String, parts: Array) -> void:
	var upper := (parts[0] as Vector3).normalized()
	var lower := (parts[1] as Vector3).normalized()
	var out := Vector3.RIGHT if side == "l" else Vector3.LEFT
	# The shoulder blade follows the arm part of the way.
	var chest := _global("spine_03").basis * _rest("spine_03").basis.inverse()
	var lift := Quaternion((chest * out).normalized(), upper)
	_rotate("clavicle_" + side, Basis(Quaternion.IDENTITY.slerp(lift, 0.22)))
	var hinge := upper.cross(lower)
	if hinge.length() < 0.05:
		hinge = upper.cross((parts[2] as Vector3).normalized())
	if hinge.length() < 0.05:
		hinge = chest * out.cross(Vector3.BACK)
	hinge = hinge.normalized()
	var rest_hinge := out.cross(Vector3.BACK)
	_aim("upperarm_" + side, upper, hinge, out, rest_hinge)
	# Fingers and palm; the forearm takes part of the hand's roll, as the two bones of a real one do.
	var fingers := (parts[2] as Vector3).normalized()
	var palm := (parts[3] as Vector3)
	palm = (palm - fingers * palm.dot(fingers)).normalized()
	var hand := _frame(fingers, palm) * _frame(out, Vector3.DOWN).inverse()
	var plain := _frame(lower, hinge) * _frame(out, rest_hinge).inverse()
	var bent := Quaternion(fingers, lower) if fingers.dot(lower) > -0.98 else Quaternion.IDENTITY
	var rolled := (Basis(bent) * hand).get_rotation_quaternion()
	_place("lowerarm_" + side, Transform3D(Basis(plain.get_rotation_quaternion().slerp(rolled, 0.6)) * _rest("lowerarm_" + side).basis, _global("lowerarm_" + side).origin))
	_place("hand_" + side, Transform3D(hand * _rest("hand_" + side).basis, _global("hand_" + side).origin))

func _fingers(side: String, shape: Array) -> void:
	var out := Vector3.RIGHT if side == "l" else Vector3.LEFT
	for index in range(5):
		var degrees := float(shape[0][index])
		var axis := out.cross(Vector3.DOWN)
		if index == 0:
			# The thumb folds across the palm.
			axis = (_rest("thumb_01_" + side).basis.y).cross((Vector3.FORWARD + Vector3.UP * 0.35).normalized()).normalized()
		var fan := (2.4 - index) * float(shape[1]) if index > 0 else 0.0
		for joint in range(1, 4):
			var bone := "%s_%02d_%s" % [FINGERS[index], joint, side]
			var parent := _skeleton.get_bone_name(_skeleton.get_bone_parent(_skeleton.find_bone(bone)))
			var carried := _global(parent).basis * _rest(parent).basis.inverse()
			var bend := Basis(axis, deg_to_rad(degrees))
			if joint == 1:
				bend = Basis(Vector3.UP, deg_to_rad(-fan if side == "l" else fan)) * bend
			_place(bone, Transform3D(carried * bend * _rest(bone).basis, _global(bone).origin))

func _leg(side: String, leg: Dictionary) -> void:
	var thigh: Vector3
	var calf: Vector3
	if leg.has("ankle"):
		var hip := _global("thigh_" + side).origin
		var upper := _rest("calf_" + side).origin.distance_to(_rest("thigh_" + side).origin)
		var lower := _rest("foot_" + side).origin.distance_to(_rest("calf_" + side).origin)
		var reach: Vector3 = leg["ankle"] - hip
		var far := reach.length()
		if far > (upper + lower) * 0.997:
			print("  leg_%s is %.2f m short" % [side, far - (upper + lower) * 0.997])
			far = (upper + lower) * 0.997
		var way := reach.normalized()
		var knee_way: Vector3 = leg["knee"]
		knee_way = (knee_way - way * knee_way.dot(way)).normalized()
		var along := (upper * upper - lower * lower + far * far) / (2.0 * far)
		var knee := way * along + knee_way * sqrt(maxf(upper * upper - along * along, 0.0))
		thigh = knee.normalized()
		calf = (way * far - knee).normalized()
	else:
		thigh = (leg["thigh"] as Vector3).normalized()
		calf = (leg["calf"] as Vector3).normalized()
	var hinge := thigh.cross(calf)
	if hinge.length() < 0.04:
		hinge = (leg.get("knee", Vector3.BACK) as Vector3).cross(thigh) * -1.0
	hinge = hinge.normalized()
	_aim("thigh_" + side, thigh, hinge, Vector3.DOWN, Vector3.RIGHT)
	_aim("calf_" + side, calf, hinge, Vector3.DOWN, Vector3.RIGHT)
	var toes := (leg["toes"] as Vector3).normalized()
	var up: Vector3 = leg.get("up", Vector3.UP)
	var foot := Basis.looking_at(toes, up, true)
	_place("foot_" + side, Transform3D(foot * _rest("foot_" + side).basis, _global("foot_" + side).origin))
	if leg.has("ball"):
		_rotate("ball_" + side, foot * Basis(Vector3.RIGHT, deg_to_rad(-float(leg["ball"]))) * foot.inverse())

## Points `bone` along `way` with its hinge on `hinge`; `rest_way` / `rest_hinge` are the two in the rest pose.
func _aim(bone: String, way: Vector3, hinge: Vector3, rest_way: Vector3, rest_hinge: Vector3) -> void:
	_place(bone, Transform3D(_frame(way, hinge) * _frame(rest_way, rest_hinge).inverse() * _rest(bone).basis, _global(bone).origin))

func _frame(way: Vector3, side: Vector3) -> Basis:
	var z := way.cross(side).normalized()
	return Basis(z.cross(way).normalized(), way, z)

func _rotate(bone: String, by: Basis) -> void:
	var now := _global(bone)
	_place(bone, Transform3D(by * now.basis, now.origin))

func _rest(bone: String) -> Transform3D:
	return _skeleton.get_bone_global_rest(_skeleton.find_bone(bone))

func _global(bone: String) -> Transform3D:
	return _skeleton.get_bone_global_pose(_skeleton.find_bone(bone))

## Bones turn; only the pelvis moves.
func _place(bone: String, to: Transform3D) -> void:
	var index := _skeleton.find_bone(bone)
	var parent := _skeleton.get_bone_parent(index)
	var local := (_skeleton.get_bone_global_pose(parent).affine_inverse() if parent >= 0 else Transform3D.IDENTITY) * to
	_skeleton.set_bone_pose_rotation(index, local.basis.get_rotation_quaternion())
	if bone == "pelvis":
		_skeleton.set_bone_pose_position(index, local.origin)
