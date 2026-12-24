extends Node
## Measures the strike frame of every basic-attack cast clip: the moment a hand or foot reaches
## furthest forward of the pelvis. Prints "ability clip bone strike_s" per attack
## (clip seconds at speed 1). Run: $GV --headless --path . res://tools/strike_frames/measure_strike_frames.tscn
## "-- --clips=mixamo/A,bend/b" measures those clips instead (reach, height and lowest point of each limb).
## With "-- --write" it stores the result in each ability's impact_seconds.

const DUEL_ARENA: PackedScene = preload("res://scenes/arenas/duel_arena.tscn")
const ELEMENTS: Array[String] = ["fire", "water", "earth", "air", "lightning", "shadow"]
const BONES: Array[StringName] = [&"hand_l", &"hand_r", &"foot_l", &"foot_r"]
const STEP: float = 1.0 / 120.0
## Only the first part of a clip counts (the follow-through can reach further than the hit).
const SEARCH_FRACTION: float = 0.75

func _ready() -> void:
	var write := OS.get_cmdline_user_args().has("--write")
	MatchSettings.start_new_match()
	var arena := DUEL_ARENA.instantiate()
	add_child(arena)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var rig := arena.get_node("Player").find_child("*AnimationController*", true, false)
	if rig == null:
		rig = _find_rig(arena.get_node("Player"))
	var source_player: AnimationPlayer = rig.get("_source_player")
	var skeleton: Skeleton3D = rig.get("_source_skeleton")
	var tree: AnimationTree = rig.get("_animation_tree")
	if tree != null:
		tree.active = false
	rig.set_process(false)
	rig.set_physics_process(false)
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--clips="):
			for clip in argument.get_slice("=", 1).split(","):
				_chart(source_player, skeleton, StringName(clip))
			get_tree().quit(0)
			return
	for element in ELEMENTS:
		var combo := load("res://resources/abilities/{0}/{0}_basic_combo.tres".format([element])) as BasicAttackComboDefinition
		for attack in combo.attacks:
			var result := _measure(source_player, skeleton, attack.cast_animation)
			print("%-20s %-26s %-7s %.3f  (clip %.2f s)" % [attack.ability_id, attack.cast_animation, result[1], result[0], result[2]])
			if write and result[0] > 0.0:
				attack.impact_seconds = snappedf(result[0], 0.01)
				ResourceSaver.save(attack, attack.resource_path)
	get_tree().quit(0)

func _find_rig(node: Node) -> Node:
	for child in node.get_children():
		if child.get("_source_player") != null:
			return child
		var found := _find_rig(child)
		if found != null:
			return found
	return null

## Every limb's furthest reach ahead of the pelvis through the clip, in steps of a twentieth.
func _chart(player: AnimationPlayer, skeleton: Skeleton3D, clip: StringName) -> void:
	if not player.has_animation(clip):
		print(clip, " MISSING")
		return
	var length := player.get_animation(clip).length
	print("%s  %.2f s" % [clip, length])
	player.play(clip, 0.0, 1.0)
	var pelvis := skeleton.find_bone("pelvis")
	for step in range(ceili(length / 0.05) + 1):
		player.seek(minf(step * 0.05, length), true)
		var line := "  %.2f" % (step * 0.05)
		for bone in BONES:
			var offset := skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin - skeleton.get_bone_global_pose(pelvis).origin
			line += "  %s %5.2f/%5.2f" % [bone, offset.z, offset.y]
		print(line)

## [strike seconds, bone, clip length]
func _measure(player: AnimationPlayer, skeleton: Skeleton3D, clip: StringName) -> Array:
	if not player.has_animation(clip):
		return [-1.0, "missing", 0.0]
	var animation := player.get_animation(clip)
	var pelvis := skeleton.find_bone("pelvis")
	var best_time := -1.0
	var best_reach := -1.0
	var best_bone := ""
	player.play(clip, 0.0, 1.0)
	var t := 0.0
	while t <= animation.length * SEARCH_FRACTION:
		player.seek(t, true)
		var hips := skeleton.get_bone_global_pose(pelvis).origin
		for bone_name in BONES:
			var bone := skeleton.find_bone(bone_name)
			if bone < 0:
				continue
			var offset := skeleton.get_bone_global_pose(bone).origin - hips
			# Forward reach (the rig faces +Z), so wind-ups and swings behind the body don't count.
			var reach := offset.z
			if reach > best_reach:
				best_reach = reach
				best_time = t
				best_bone = bone_name
		t += STEP
	player.stop()
	return [best_time, best_bone, animation.length]
