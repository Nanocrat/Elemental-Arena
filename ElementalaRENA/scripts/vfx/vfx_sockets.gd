class_name VfxSockets
extends RefCounted
## Maps logical effect sockets (hand_l, hand_r, foot_l, foot_r, chest, weapon_tip) to a fighter's
## rig, so effects come from the bone that performs the move. The lookup is by name per rig, so it
## survives fighters moving to new rigs (D68). A BoneAttachment3D is made once per socket and
## cached (named VfxSocket_<socket>); rigs without the bone fall back to a fixed offset.

## Fallback offsets in the fighter's local space (forward is -Z).
const FALLBACK: Dictionary = {
	&"hand_r": Vector3(0.3, 1.35, -0.3), &"hand_l": Vector3(-0.3, 1.35, -0.3),
	&"foot_r": Vector3(0.15, 0.3, -0.3), &"foot_l": Vector3(-0.15, 0.3, -0.3),
	&"chest": Vector3(0.0, 1.3, -0.2), &"weapon_tip": Vector3(0.3, 1.35, -1.2),
}
## Bone names tried per socket, first match wins (case-insensitive contains for the last resort).
const BONES: Dictionary = {
	&"hand_r": ["hand_r", "hand.R", "RightHand"], &"hand_l": ["hand_l", "hand.L", "LeftHand"],
	&"foot_r": ["foot_r", "foot.R", "RightFoot"], &"foot_l": ["foot_l", "foot.L", "LeftFoot"],
	&"chest": ["chest", "spine_03", "spine_02", "Spine2", "spine.003", "spine"],
}

## The node for `socket` on `fighter` (made on first use), or null when `fighter` is null.
static func resolve(fighter: Node3D, socket: StringName) -> Node3D:
	if fighter == null or not is_instance_valid(fighter):
		return null
	var node_name := "VfxSocket_" + String(socket)
	var cached := fighter.find_child(node_name, true, false) as Node3D
	if cached != null:
		return cached
	if socket == &"weapon_tip":
		var sword := fighter.find_child("Greatsword", true, false) as Node3D
		if sword != null:
			var tip := Node3D.new()
			tip.name = node_name
			tip.position = Vector3(0.0, SteelGreatsword.TRAIL_TIP, 0.0)
			sword.add_child(tip)
			return tip
		socket = &"hand_r"
	var skeleton := _skeleton(fighter)
	if skeleton != null:
		var bone := _bone_for(skeleton, socket)
		if bone != "":
			var attachment := BoneAttachment3D.new()
			attachment.name = node_name
			attachment.bone_name = bone
			skeleton.add_child(attachment)
			return attachment
	var fallback := Node3D.new()
	fallback.name = node_name
	fallback.position = FALLBACK.get(socket, Vector3(0.0, 1.2, 0.0))
	fighter.add_child(fallback)
	return fallback

## World position of `socket` right now, read from the bone's current pose (a bone attachment made
## this frame hasn't followed its bone yet).
static func position_of(fighter: Node3D, socket: StringName) -> Vector3:
	var node := resolve(fighter, socket)
	var attachment := node as BoneAttachment3D
	if attachment != null:
		var skeleton := attachment.get_parent() as Skeleton3D
		var bone := skeleton.find_bone(attachment.bone_name) if skeleton != null else -1
		if bone >= 0:
			return (skeleton.global_transform * skeleton.get_bone_global_pose(bone)).origin
	return node.global_position if node != null else Vector3.ZERO

static func _skeleton(fighter: Node3D) -> Skeleton3D:
	var rig := fighter.get_node_or_null("VisualRig")
	var search: Node = rig if rig != null else fighter
	var found := search.find_children("*", "Skeleton3D", true, false)
	return found[0] as Skeleton3D if not found.is_empty() else null

static func _bone_for(skeleton: Skeleton3D, socket: StringName) -> String:
	for candidate: String in BONES.get(socket, []):
		if skeleton.find_bone(candidate) >= 0:
			return candidate
	return ""
