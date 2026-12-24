extends Node3D
## Headless checks for ClothPhysics on the Fire in the game: only models with cloth bones get it, cloth trails
## movement and settles, survives a teleport, stays off the legs, and never moves the body's own bones.

const FIRE_NOW: String = "res://assets/characters/heroes/prototypes/fire_fighter_meshy.glb"
const SHADOW_NOW: String = "res://assets/characters/heroes/prototypes/shadow_fighter_meshy.glb"
const FIRE: String = "res://assets/characters/heroes/prototypes/fire_fighter_proto.glb"
const LIGHTNING_NOW: String = "res://assets/characters/heroes/prototypes/lightning_fighter_meshy.glb"
const TAIL: String = "cloth_scarf_cape0_end"
const LOCK: String = "cloth_hair_spire_end"

var _failures: int = 0
var _skeleton: Skeleton3D
var _poses: Dictionary = {}

func _ready() -> void:
	await _run()
	if _failures == 0:
		print("Cloth physics tests passed.")
	get_tree().quit(1 if _failures > 0 else 0)

func _run() -> void:
	var plain := (load(FIRE) as PackedScene).instantiate() as Node3D
	add_child(plain)
	_check(ClothPhysics.attach(plain.get_node("Armature/Skeleton3D") as Skeleton3D) == null, "a model without cloth bones gets no simulation")
	plain.queue_free()

	var lightning := (load(LIGHTNING_NOW) as PackedScene).instantiate() as Node3D
	var lightning_cloth := ClothPhysics.attach(lightning.get_node("Armature/Skeleton3D") as Skeleton3D)
	add_child(lightning)
	var lightning_ready := lightning_cloth != null and lightning_cloth.setting_count == 33
	for index in lightning_cloth.setting_count if lightning_cloth != null else 0:
		lightning_ready = lightning_ready and lightning_cloth.get_joint_count(index) >= 3
	_check(lightning_ready, "Lightning's skirts, sleeve, rope ends and hair all get chains")
	lightning.queue_free()

	# Shadow's hood sways a little in a run; it must never flap off his head.
	var shadow := (load(SHADOW_NOW) as PackedScene).instantiate() as Node3D
	_skeleton = shadow.get_node("Armature/Skeleton3D") as Skeleton3D
	ClothPhysics.attach(_skeleton)
	add_child(shadow)
	_skeleton.skeleton_updated.connect(_record)
	await _ticks(30)
	for tick in 40:
		shadow.position.z += 6.0 / 60.0
		await get_tree().physics_frame
	var sway := _bone("cloth_hood_back_end").distance_to(_rest("cloth_hood_back_end"))
	_check(sway > 0.005 and sway < 0.06, "Shadow's hood sways slightly in a run (%.3f m)" % sway)
	shadow.queue_free()

	# Attached before entering the scene, as make_animated_copy does.
	var model := (load(FIRE_NOW) as PackedScene).instantiate() as Node3D
	_skeleton = model.get_node("Armature/Skeleton3D") as Skeleton3D
	var cloth := ClothPhysics.attach(_skeleton)
	add_child(model)
	_check(cloth != null and cloth.setting_count > 0, "Fire gets a simulation")
	var chains_ready := cloth != null
	for index in cloth.setting_count:
		chains_ready = chains_ready and cloth.get_joint_count(index) >= 3
	_check(chains_ready, "every chain found its bones")
	_skeleton.skeleton_updated.connect(_record)
	await _ticks(90)
	var resting := _bone(TAIL)
	var hair_resting := _bone(LOCK)
	_check(resting.y < _rest(TAIL).y - 0.05 and resting.y > 0.1, "modelled in the wind, the cape hangs down at rest and clears the floor (%.2f m up)" % resting.y)

	for tick in 40:
		model.position.z += 10.0 / 60.0
		await get_tree().physics_frame
	var trail := resting.z - _bone(TAIL).z
	_check(trail > 0.15, "the cape trails behind a run (%.2f m)" % trail)
	var hair_trail := hair_resting.z - _bone(LOCK).z
	_check(hair_trail > 0.01, "so do his short locks, a little (%.3f m)" % hair_trail)
	await _ticks(120)
	_check(_bone(TAIL).distance_to(resting) < 0.05, "and settles back when he stops (%.3f m)" % _bone(TAIL).distance_to(resting))

	model.position.x += 40.0
	await _ticks(3)
	_check(_bone(TAIL).distance_to(_rest(TAIL)) < 0.35, "a teleport doesn't whip the cloth (%.2f m)" % _bone(TAIL).distance_to(_rest(TAIL)))

	# Swing the left thigh out sideways into the coat.
	var thigh := _skeleton.find_bone("thigh_l")
	_skeleton.set_bone_pose_rotation(thigh, _skeleton.get_bone_rest(thigh).basis.get_rotation_quaternion() * Quaternion(Vector3.BACK, deg_to_rad(-30.0)))
	await _ticks(60)
	var hip := _bone("thigh_l")
	var knee := _bone("calf_l")
	var nearest := INF
	for joint in ["cloth_coat_l26_2", "cloth_coat_l62_2", "cloth_coat_l98_2"]:
		var point := _bone(joint)
		nearest = minf(nearest, point.distance_to(Geometry3D.get_closest_point_to_segment(point, hip, knee)))
	_check(nearest > 0.12, "a raised leg pushes the coat out instead of passing through (%.3f m)" % nearest)

	var moved := false
	var finite := true
	for bone in _skeleton.get_bone_count():
		var pose := _poses[_skeleton.get_bone_name(bone)] as Vector3
		finite = finite and pose.is_finite()
		if not _skeleton.get_bone_name(bone).begins_with("cloth_"):
			moved = moved or not pose.is_equal_approx(_skeleton.get_bone_global_pose(bone).origin)
	_check(finite, "every bone stays finite")
	_check(not moved, "the simulation leaves the body's own bones alone")

## The simulated pose only exists while the skeleton updates; keep a copy.
func _record() -> void:
	for bone in _skeleton.get_bone_count():
		_poses[_skeleton.get_bone_name(bone)] = _skeleton.get_bone_global_pose(bone).origin

func _bone(bone_name: String) -> Vector3:
	return _poses[bone_name]

func _rest(bone_name: String) -> Vector3:
	return _skeleton.get_bone_global_rest(_skeleton.find_bone(bone_name)).origin

func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame

func _check(passed: bool, what: String) -> void:
	print(("  ok: " if passed else "  FAIL: ") + what)
	if not passed:
		_failures += 1
