class_name FootPlacement
extends SkeletonModifier3D
## Puts each foot on the ground under it: on stairs, slopes and rubble the hips sink to the lower foot and the
## other knee bends, instead of one foot hanging in the air or buried. A clip's foot never goes under the floor,
## and a standing fighter's feet rest on it (the retarget leaves some hovering 1-3 cm). Runs on the visible model's skeleton,
## before the cloth.

## Ground further than this above or below the body's own floor is another floor (a ledge): the foot stays put.
const REACH: float = 0.38
const SHARPNESS: float = 16.0
## A sole tilts with the ground up to this much (radians).
const MAX_TILT: float = 0.6

## True while the fighter stands or walks on something.
var on_ground: bool = false
## True while the fighter stands still, so both feet should touch the ground.
var standing: bool = false
var body: CharacterMovement
var _legs: Array[PackedInt32Array] = []
var _pelvis: int = -1
## Per foot: height of the ground above the body's floor, and which way it faces. Wanted, then shown.
var _wanted: Array[float] = [0.0, 0.0]
var _wanted_normal: Array[Vector3] = [Vector3.UP, Vector3.UP]
var _height: Array[float] = [0.0, 0.0]
var _normal: Array[Vector3] = [Vector3.UP, Vector3.UP]
var _drop: float = 0.0
## How far the two corrections of the clip itself are faded in (0..1).
var _firm: float = 0.0
var _settle: float = 0.0
## A foot this far (metres) above the floor was lifted on purpose.
const HOVER: float = 0.06

func get_heights() -> Array[float]:
	return _height

func _physics_process(_delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null or body == null or _legs.is_empty():
		return
	for side in 2:
		_wanted[side] = 0.0
		_wanted_normal[side] = Vector3.UP
		if not on_ground:
			continue
		var foot := skeleton.global_transform * skeleton.get_bone_global_pose(_legs[side][2]).origin
		var ground := CombatQuery.ground_below(body, Vector3(foot.x, body.global_position.y, foot.z), null, REACH, REACH)
		if not ground.is_empty():
			_wanted[side] = (ground.position as Vector3).y - body.global_position.y
			_wanted_normal[side] = ground.normal

func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null or not is_inside_tree():
		return
	if _legs.is_empty():
		_pelvis = skeleton.find_bone(&"pelvis")
		for side: String in ["l", "r"]:
			_legs.append(PackedInt32Array([skeleton.find_bone("thigh_" + side), skeleton.find_bone("calf_" + side), skeleton.find_bone("foot_" + side), skeleton.find_bone("ball_" + side)]))
	if _pelvis < 0 or -1 in _legs[0] or -1 in _legs[1]:
		return
	var ease_in := 1.0 - exp(-SHARPNESS * get_process_delta_time())
	for side in 2:
		_height[side] = lerpf(_height[side], _wanted[side], ease_in)
		_normal[side] = _normal[side].lerp(_wanted_normal[side], ease_in).normalized()
	_drop = lerpf(_drop, minf(minf(_wanted[0], _wanted[1]), 0.0), ease_in)
	_firm = lerpf(_firm, 1.0 if on_ground else 0.0, ease_in)
	_settle = lerpf(_settle, 1.0 if on_ground and standing else 0.0, ease_in)
	var scale_up := skeleton.global_basis.get_scale().y
	var lift: Array[float] = _height.duplicate()
	var hover: Array[float] = [0.0, 0.0]
	for side in 2:
		var ball := _legs[side][3]
		# Along the world's up: the body tilts when it stops, turns and swings.
		var above := (skeleton.global_basis * skeleton.get_bone_global_pose(ball).origin).y - skeleton.get_bone_global_rest(ball).origin.y * scale_up
		hover[side] = above * _firm if above < 0.0 else (above * _settle if above < HOVER else 0.0)
		lift[side] -= hover[side]
	var sink := _drop - maxf(minf(hover[0], hover[1]), 0.0)
	if absf(lift[0]) + absf(lift[1]) + absf(sink) < 0.004 and _normal[0].y + _normal[1].y > 1.9995:
		return
	var to_skeleton := skeleton.global_basis.orthonormalized().inverse()
	var up := to_skeleton * Vector3.UP / maxf(scale_up, 0.001)
	var feet: Array[Transform3D] = [skeleton.get_bone_global_pose(_legs[0][2]), skeleton.get_bone_global_pose(_legs[1][2])]
	var parent := skeleton.get_bone_parent(_pelvis)
	var hips := skeleton.get_bone_global_pose(_pelvis).origin + up * sink
	if parent >= 0:
		hips = skeleton.get_bone_global_pose(parent).affine_inverse() * hips
	skeleton.set_bone_pose_position(_pelvis, hips)
	for side in 2:
		reach(skeleton, _legs[side], feet[side].origin + up * lift[side])
		var tilt := Quaternion(Vector3.UP, _normal[side])
		var angle := tilt.get_angle()
		var sole := feet[side].basis
		if angle > 0.01:
			sole = Basis((to_skeleton * tilt.get_axis()).normalized(), minf(angle, MAX_TILT)) * sole
		set_basis_of(skeleton, _legs[side][2], sole)

## Two-bone reach: the ankle goes to `target`, the knee stays on its own side.
static func reach(skeleton: Skeleton3D, leg: PackedInt32Array, target: Vector3) -> void:
	var hip := skeleton.get_bone_global_pose(leg[0])
	var knee := skeleton.get_bone_global_pose(leg[1])
	var ankle := skeleton.get_bone_global_pose(leg[2]).origin
	var thigh := hip.origin.distance_to(knee.origin)
	var shin := knee.origin.distance_to(ankle)
	var along := (target - hip.origin).normalized()
	var length := clampf(hip.origin.distance_to(target), absf(thigh - shin) + 0.001, (thigh + shin) * 0.998)
	var out := (knee.origin - hip.origin).slide(along)
	if out.length_squared() < 0.0000001:
		return
	var cosine := clampf((thigh * thigh + length * length - shin * shin) / (2.0 * thigh * length), -1.0, 1.0)
	var new_knee := hip.origin + (along * cosine + out.normalized() * sqrt(1.0 - cosine * cosine)) * thigh
	var new_ankle := hip.origin + along * length
	set_basis_of(skeleton, leg[0], Basis(Quaternion((knee.origin - hip.origin).normalized(), (new_knee - hip.origin).normalized())) * hip.basis)
	set_basis_of(skeleton, leg[1], Basis(Quaternion((ankle - knee.origin).normalized(), (new_ankle - new_knee).normalized())) * knee.basis)

static func set_basis_of(skeleton: Skeleton3D, bone: int, wanted: Basis) -> void:
	var above := skeleton.get_bone_global_pose(skeleton.get_bone_parent(bone)).basis
	skeleton.set_bone_pose_rotation(bone, (above.inverse() * wanted).get_rotation_quaternion())
