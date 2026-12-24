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

## Physics layer of the stairs as they are drawn: fighters walk up a slope hidden in them, but their feet go on the steps.
const STEPS_LAYER: int = 1 << 12
## How fast the body settles after being held up out of the floor.
const LET_DOWN: float = 14.0

## True while the fighter stands or walks on something.
var on_ground: bool = false
## False while the body is meant to be under the surface (wading).
var solid_floor: bool = true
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
## Height in the world of the ground under each foot, whatever the fighter is doing (-INF: none near).
var _ground: Array[float] = [-INF, -INF]
## Where the body is drawn (it moves between the physics ticks), set every frame.
var body_height: float = INF
## Metres the whole body is held up so that no foot goes into the floor (thrown, shoved, getting up).
var _held_up: float = 0.0
## How far the two corrections of the clip itself are faded in (0..1).
var _firm: float = 0.0
var _settle: float = 0.0
## A foot this far (metres) above the floor was lifted on purpose.
const HOVER: float = 0.06

## Where a shoe touches the ground, per foot: the outline of its sole, each point as [bone, place on it, weight, bone, ...].
var _soles: Array[Array] = [[], []]
## The same for every model seen so far: reading a mesh is slow.
static var _known_soles: Dictionary = {}
## Skin this close (metres) above the lowest point of a shoe is its sole.
const SOLE: float = 0.02
const OUTLINE: int = 10
## A shoe rests this far (metres) over the floor, so its edge never flickers into it.
const RIDE: float = 0.004

## Reads the soles off the shoes themselves: boots differ in length, width and how thick they are underfoot.
func _find_soles(skeleton: Skeleton3D) -> void:
	var meshes := skeleton.find_children("*", "MeshInstance3D", true, false).filter(func(node: Node) -> bool: return (node as MeshInstance3D).skin != null and (node as MeshInstance3D).mesh != null)
	var key: String = ",".join(meshes.map(func(node: Node) -> String: return str((node as MeshInstance3D).mesh.get_rid().get_id())))
	if not _known_soles.has(key):
		_known_soles[key] = _read_soles(skeleton, meshes)
	_soles = _known_soles[key]

func _read_soles(skeleton: Skeleton3D, meshes: Array) -> Array[Array]:
	var skin_of: Array[Array] = [[], []]   # per foot: [place in the rest pose, its parts]
	for mesh_node: MeshInstance3D in meshes:
		var binds: Array[Transform3D] = []
		var bones_of: PackedInt32Array = []
		var side_of: PackedInt32Array = []
		for bind in mesh_node.skin.get_bind_count():
			var bone := mesh_node.skin.get_bind_bone(bind)
			if bone < 0:
				bone = skeleton.find_bone(mesh_node.skin.get_bind_name(bind))
			bones_of.append(bone)
			binds.append(mesh_node.skin.get_bind_pose(bind))
			side_of.append(0 if bone in [_legs[0][2], _legs[0][3]] else (1 if bone in [_legs[1][2], _legs[1][3]] else -1))
		for surface in mesh_node.mesh.get_surface_count():
			var arrays := mesh_node.mesh.surface_get_arrays(surface)
			if arrays[Mesh.ARRAY_BONES] == null or arrays[Mesh.ARRAY_WEIGHTS] == null:
				continue
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var each := bones.size() / maxi(points.size(), 1)
			for index in points.size():
				var side := side_of[bones[index * each]]
				if side < 0 or weights[index * each] < 0.4:
					continue
				var parts: Array = []
				var at := Vector3.ZERO
				for slot in each:
					var weight := weights[index * each + slot]
					if weight > 0.01:
						var bind := bones[index * each + slot]
						var place := binds[bind] * points[index]
						parts.append_array([bones_of[bind], place, weight])
						at += skeleton.get_bone_global_rest(bones_of[bind]) * place * weight
				skin_of[side].append([at, parts])
	var soles: Array[Array] = [[], []]
	for side in 2:
		var low := INF
		for point: Array in skin_of[side]:
			low = minf(low, point[0].y)
		var under := skin_of[side].filter(func(point: Array) -> bool: return point[0].y < low + SOLE / maxf(skeleton.global_basis.get_scale().y, 0.001))
		for turn in OUTLINE if not under.is_empty() else 0:
			var way := Vector3.BACK.rotated(Vector3.UP, TAU * turn / OUTLINE) + Vector3.DOWN * 0.5
			var best: Array = under[0]
			for point: Array in under:
				if (point[0] as Vector3).dot(way) > (best[0] as Vector3).dot(way):
					best = point
			if not soles[side].has(best[1]):
				soles[side].append(best[1])
	return soles

## Height of the lowest part of a shoe above the model's own ground.
func _lowest(skeleton: Skeleton3D, side: int) -> float:
	var least := INF
	for touch: Array in _soles[side]:
		var at := Vector3.ZERO
		for part in range(0, touch.size(), 3):
			at += skeleton.get_bone_global_pose(touch[part]) * (touch[part + 1] as Vector3) * float(touch[part + 2])
		least = minf(least, (skeleton.global_basis * at).y)
	return least - RIDE if least < INF else 0.0

func get_heights() -> Array[float]:
	return _height

func _physics_process(_delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null or body == null or _legs.is_empty():
		return
	for side in 2:
		_wanted[side] = 0.0
		_wanted_normal[side] = Vector3.UP
		_ground[side] = -INF
		var foot := skeleton.global_transform * skeleton.get_bone_global_pose(_legs[side][2]).origin
		var ground := CombatQuery.ground_below(body, Vector3(foot.x, body.global_position.y, foot.z), null, REACH, REACH)
		if ground.is_empty():
			continue
		var height := (ground.position as Vector3).y
		var normal: Vector3 = ground.normal
		if normal.y < 0.999:
			var ball := skeleton.global_transform * skeleton.get_bone_global_pose(_legs[side][3]).origin
			var step := maxf(_step_at(foot), _step_at(ball))
			if step > -INF:
				height = step
				normal = Vector3.UP
		_ground[side] = height
		if on_ground:
			_wanted[side] = height - body.global_position.y
			_wanted_normal[side] = normal

## Height of the drawn step at `at`, or -INF where there are no stairs.
func _step_at(at: Vector3) -> float:
	var from := Vector3(at.x, body.global_position.y + REACH, at.z)
	var hit := body.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * REACH * 2.0, STEPS_LAYER))
	return (hit.position as Vector3).y if not hit.is_empty() and (hit.normal as Vector3).y > 0.7 else -INF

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
	if _soles[0].is_empty():
		_find_soles(skeleton)
		if _soles[0].is_empty():
			return
	var ease_in := 1.0 - exp(-SHARPNESS * get_process_delta_time())
	for side in 2:
		_height[side] = lerpf(_height[side], _wanted[side], ease_in)
		_normal[side] = _normal[side].lerp(_wanted_normal[side], ease_in).normalized()
	_drop = lerpf(_drop, minf(minf(_wanted[0], _wanted[1]), 0.0), ease_in)
	_firm = 1.0 if on_ground else lerpf(_firm, 0.0, ease_in)   # at once: a landing foot stops at the floor
	_settle = lerpf(_settle, 1.0 if on_ground and standing else 0.0, ease_in)
	var lift: Array[float] = _height.duplicate()
	var hover: Array[float] = [0.0, 0.0]
	# How far the model is drawn under (or over) the body: it eases up steps.
	var offset := skeleton.global_position.y - body_height if body_height < INF else 0.0
	for side in 2:
		var under := _lowest(skeleton, side) + offset
		hover[side] = under * _firm if under < 0.0 else (under * _settle if under < HOVER else 0.0)
		lift[side] -= hover[side]
	var sink := _drop - maxf(minf(hover[0], hover[1]), 0.0)
	if absf(lift[0]) + absf(lift[1]) + absf(sink) >= 0.001 or _normal[0].y + _normal[1].y <= 1.9995:
		_place(skeleton, lift, sink)
	_hold_up(skeleton)

## Hips by `sink` and each foot by its `lift` (metres up).
func _place(skeleton: Skeleton3D, lift: Array[float], sink: float) -> void:
	var to_skeleton := skeleton.global_basis.orthonormalized().inverse()
	var up := to_skeleton * Vector3.UP / maxf(skeleton.global_basis.get_scale().y, 0.001)
	var feet: Array[Transform3D] = [skeleton.get_bone_global_pose(_legs[0][2]), skeleton.get_bone_global_pose(_legs[1][2])]
	_move_hips(skeleton, up * sink)
	for side in 2:
		reach(skeleton, _legs[side], feet[side].origin + up * lift[side])
		var tilt := Quaternion(Vector3.UP, _normal[side])
		var angle := tilt.get_angle()
		var sole := feet[side].basis
		if angle > 0.01:
			sole = Basis((to_skeleton * tilt.get_axis()).normalized(), minf(angle, MAX_TILT)) * sole
		set_basis_of(skeleton, _legs[side][2], sole)

func _move_hips(skeleton: Skeleton3D, by: Vector3) -> void:
	var parent := skeleton.get_bone_parent(_pelvis)
	var hips := skeleton.get_bone_global_pose(_pelvis).origin + by
	if parent >= 0:
		hips = skeleton.get_bone_global_pose(parent).affine_inverse() * hips
	skeleton.set_bone_pose_position(_pelvis, hips)

## Whatever the clip, nobody's feet go through the floor: thrown, shoved or getting up, the whole body rides on the
## lower foot. Up at once, down gently.
func _hold_up(skeleton: Skeleton3D) -> void:
	var deepest := 0.0
	if solid_floor:
		for side in 2:
			if _ground[side] > -INF:
				deepest = maxf(deepest, _ground[side] - skeleton.global_position.y - _lowest(skeleton, side))
	_held_up = maxf(minf(deepest, REACH), _held_up * exp(-LET_DOWN * get_process_delta_time()))
	if on_ground:
		_held_up = minf(_held_up, maxf(deepest, 0.0))
	if _held_up > 0.002:
		_move_hips(skeleton, skeleton.global_basis.orthonormalized().inverse() * Vector3.UP * _held_up / maxf(skeleton.global_basis.get_scale().y, 0.001))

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
