class_name SteelGreatsword
extends Node3D
## Steel's greatsword (the "Greatsword" of steel_props.glb). Slung across his back; drawn for his
## basic attacks and the airborne Momentum Strike, sheathed again shortly after. Drawn, it follows
## both hands: the Mixamo swings are two-handed, so with both palms on the hilt the grip sits
## between them and the blade runs from the left hand out through the right.
## Driven only by `ability_started`, which also fires for online puppets, so every peer shows it.

var abilities: AbilityController
var rig: PlayerAnimationController

## How long the sword stays in hand after the last swing.
const HOLD_SECONDS: float = 1.6
## One-handed grip (right hand, bone space): blade out past the thumb, edge forward.
var hand_transform: Transform3D = Transform3D(Basis.from_euler(Vector3(0.0, 0.0, deg_to_rad(90.0))), Vector3(0.0, 0.08, 0.0))
## Across the back (spine_03 space: +X = his left, +Y = up, -Z = behind him): grip over the right
## shoulder, blade flat against the back, point down past the left hip.
var back_transform: Transform3D = _back_slung(Vector3(0.55, -0.83, 0.0), Vector3(-0.2, 0.25, -0.2))

## Palms closer than the first value: fully two-handed; farther than the second: one-handed.
const TWO_HANDS: Vector2 = Vector2(0.3, 0.5)

var _skeleton: Skeleton3D
var _back: BoneAttachment3D
var _bone_r: int = -1
var _bone_l: int = -1
var _sword: Node3D
var _held_left: float = 0.0

func _ready() -> void:
	if abilities != null:
		abilities.ability_started.connect(_on_ability_started)

func _process(delta: float) -> void:
	var is_steel := rig != null and rig.get_model_element() == &"steel"
	if not is_steel:
		if _sword != null and is_instance_valid(_sword):
			_sword.visible = false
		return
	_ensure_attachments()
	if _sword == null:
		return
	_sword.visible = true
	_held_left = maxf(_held_left - delta, 0.0)
	if (_held_left > 0.0) != is_drawn():
		_set_drawn(_held_left > 0.0)

func is_drawn() -> bool:
	return _sword != null and is_instance_valid(_sword) and _sword.get_parent() == self

## Drawn: a child of this node, placed from the hand bones every pose update (`_follow_hands`).
func _set_drawn(drawn: bool) -> void:
	_sword.reparent(self if drawn else _back, false)
	if drawn:
		_follow_hands()
	else:
		_sword.transform = back_transform

func _follow_hands() -> void:
	if not is_drawn() or _skeleton == null or not is_instance_valid(_skeleton):
		return
	var right := _skeleton.global_transform * _skeleton.get_bone_global_pose(_bone_r)
	var left := _skeleton.global_transform * _skeleton.get_bone_global_pose(_bone_l)
	var one_hand := right * hand_transform
	var right_palm := one_hand.origin
	var left_palm := left * hand_transform.origin
	var both := clampf((TWO_HANDS.y - right_palm.distance_to(left_palm)) / (TWO_HANDS.y - TWO_HANDS.x), 0.0, 1.0)
	var blade := one_hand.basis.y.normalized()
	var along := blade.slerp((right_palm - left_palm).normalized(), both)
	var turned := Basis(Quaternion(blade, along)) * one_hand.basis
	_sword.global_transform = Transform3D(turned, right_palm.lerp((right_palm + left_palm) * 0.5, both))

func _on_ability_started(ability: AbilityDefinition) -> void:
	if ability != null and (ability.basic_attack or ability.ability_id == &"steel_air_strike"):
		_held_left = HOLD_SECONDS
		if _sword != null and is_instance_valid(_sword) and not is_drawn():
			_set_drawn(true)

## The sword rides the bones of whichever model is showing (models swap on element change).
func _ensure_attachments() -> void:
	if _skeleton != null and is_instance_valid(_skeleton) and is_instance_valid(_sword):
		return
	_skeleton = null
	var skeletons := rig.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	var skeleton := skeletons[0] as Skeleton3D
	if skeleton.find_bone("hand_r") < 0 or skeleton.find_bone("hand_l") < 0 or skeleton.find_bone("spine_03") < 0:
		return
	_skeleton = skeleton
	_bone_r = skeleton.find_bone("hand_r")
	_bone_l = skeleton.find_bone("hand_l")
	_back = _attach(&"spine_03")
	skeleton.skeleton_updated.connect(_follow_hands)
	_sword = SteelShard.make_prop("Greatsword")
	if _sword == null:
		return
	_sword.name = "Greatsword"
	_back.add_child(_sword)
	_sword.transform = back_transform

static func _back_slung(blade: Vector3, grip: Vector3) -> Transform3D:
	var along := blade.normalized()
	var width := along.cross(Vector3.BACK).normalized()
	return Transform3D(Basis(width, along, width.cross(along)), grip)

func _attach(bone: StringName) -> BoneAttachment3D:
	var attachment := BoneAttachment3D.new()
	attachment.name = "Greatsword_" + bone
	attachment.bone_name = bone
	_skeleton.add_child(attachment)
	return attachment
