class_name ClothPhysics
extends SpringBoneSimulator3D
## Physics for a fighter's hanging cloth and hair: every bone chain named `cloth_<part>_..._0` to
## `cloth_<part>_..._end` (built in Blender, tools/blender/build_fire_v2.py) trails, swings and
## settles, and slides off capsules on the body and legs. Visual only: gameplay never reads it.

## Per part: stiffness (pull back to the modelled shape), drag (0 = swings on, 1 = no swing), gravity, radius.
const PARTS: Dictionary = {
	"coat": [3.2, 0.68, 2.2, 0.03],
	"scarf": [1.0, 0.5, 1.4, 0.02],
	"sash": [2.2, 0.6, 1.6, 0.015],
	"tail": [3.0, 0.45, 0.5, 0.03],
	"hair": [3.2, 0.45, 0.0, 0.0],
	"hood": [20.0, 0.4, 0.0, 0.0],
	"robe": [3.0, 0.6, 1.8, 0.11],   # skirts over wide trousers: further off the legs
	"cord": [2.0, 0.55, 2.0, 0.075],   # thick rope ends with tassels
}
## Body capsules cloth can't pass: bone, the bone its far end sits at, radius, how far along the bone
## it starts (thighs start low, or they puff the coat out at the hips).
const CAPSULES: Array = [
	["thigh_l", "calf_l", 0.125, 0.15], ["thigh_r", "calf_r", 0.125, 0.15],
	["calf_l", "foot_l", 0.095, 0.0], ["calf_r", "foot_r", 0.095, 0.0],
	["pelvis", "spine_01", 0.125, 0.0], ["spine_01", "spine_03", 0.115, 0.0], ["spine_03", "neck_01", 0.135, 0.0],
]
## Moving further than this in one physics frame is a teleport (respawn, blink), not a dash.
const TELEPORT_DISTANCE: float = 2.0

var _last_position: Vector3

## Adds the simulation to a model's skeleton; null (and nothing added) for models without cloth bones.
static func attach(skeleton: Skeleton3D) -> ClothPhysics:
	if _chain_ends(skeleton).is_empty():
		return null
	var cloth := ClothPhysics.new()
	cloth.name = "ClothPhysics"
	skeleton.add_child(cloth)
	return cloth

static func _chain_ends(skeleton: Skeleton3D) -> PackedStringArray:
	var ends: PackedStringArray = []
	for bone in skeleton.get_bone_count():
		var bone_name := skeleton.get_bone_name(bone)
		if bone_name.begins_with("cloth_") and bone_name.ends_with("_end"):
			ends.append(bone_name)
	return ends

## Set up here, not in attach(): outside the tree the simulator can't see its skeleton and silently
## drops every chain.
func _ready() -> void:
	_last_position = global_position
	var skeleton := get_skeleton()
	for capsule in CAPSULES:
		_add_capsule(skeleton, capsule[0], capsule[1], capsule[2], capsule[3])
	var ends := _chain_ends(skeleton)
	setting_count = ends.size()
	for index in ends.size():
		var tuning: Array = PARTS[ends[index].get_slice("_", 1)]
		set_root_bone_name(index, ends[index].trim_suffix("end") + "0")
		set_end_bone_name(index, ends[index])
		set_stiffness(index, tuning[0])
		set_drag(index, tuning[1])
		set_gravity(index, tuning[2])
		set_radius(index, tuning[3])
		set_enable_all_child_collisions(index, tuning[3] > 0.0)

func _add_capsule(skeleton: Skeleton3D, from: String, to: String, radius: float, begin: float) -> void:
	var start := skeleton.get_bone_global_rest(skeleton.find_bone(from))
	var along := start.affine_inverse() * skeleton.get_bone_global_rest(skeleton.find_bone(to)).origin
	var shape := SpringBoneCollisionCapsule3D.new()
	shape.radius = radius
	shape.height = along.length() * (1.0 - begin) + radius * 2.0
	shape.position_offset = along * (1.0 + begin) * 0.5
	shape.rotation_offset = Quaternion(Vector3.UP, along.normalized())
	add_child(shape)
	shape.bone_name = from   # after add_child: the name is looked up on the skeleton right away

## The skeleton updates once more after a scene change takes the fighter out; simulating then only prints errors.
func _enter_tree() -> void:
	active = true

func _exit_tree() -> void:
	active = false

func _physics_process(_delta: float) -> void:
	if global_position.distance_to(_last_position) > TELEPORT_DISTANCE:
		reset()
	_last_position = global_position
