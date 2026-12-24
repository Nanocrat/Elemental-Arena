extends Node3D
## How deep each fighter's soles go into a flat floor (or hover over it), measured on the skinned shoes themselves, clip by
## clip:  $GV --headless --path . --fixed-fps 60 res://tools/foot_check/foot_check.tscn -- --only=earth [--clips=ms_wait,gd_earth]

const DUEL_ARENA: PackedScene = preload("res://scenes/arenas/duel_arena.tscn")

var _shoes: Array = []   # per mesh: [vertices, bones, weights, binds as [bone, pose]]
var _lowest: float = INF
var _skeleton: Skeleton3D
var _body: CharacterMovement

func _ready() -> void:
	_run.call_deferred()

func _option(key: String, other: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--%s=" % key):
			return argument.get_slice("=", 1)
	return other

func _run() -> void:
	for id in _option("only", ",".join(MatchSettings.ELEMENT_IDS)).split(","):
		await _element(id)
	get_tree().quit()

func _element(id: String) -> void:
	MatchSettings.player_element = MatchSettings.ELEMENT_IDS.find(StringName(id))
	MatchSettings.start_new_match()
	var arena := DUEL_ARENA.instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	for frame in range(3):
		await get_tree().physics_frame
	_body = arena.get_node("Player") as CharacterMovement
	arena.get_node("AIFighter/AIFighterBrain").set_physics_process(false)
	_body.get_node("PlayerInput").set_process(false)
	_body.global_position = Vector3(0.0, 0.03, 2.0)
	arena.get_node("AIFighter").global_position = Vector3(0.0, 0.05, -6.0)
	var rig := _body.get_node("VisualRig") as PlayerAnimationController
	_skeleton = rig.get_model_skeleton()
	_gather(rig)
	rig._feet.modification_processed.connect(_measure)
	for frame in range(60):
		await get_tree().physics_frame
	var source := rig._source_player
	var clips := Array(_option("clips", "idle,ms_wait,ms_bow,ms_talk,ms_both,ms_point,ms_beckon,ms_nod,gd_%s,pr_%s,gd_hit,rebound,reel" % [id, id]).split(","))
	for clip: String in clips:
		var length := 1.5
		if clip != "idle":
			if not source.has_animation("bend/" + clip):
				continue
			length = minf(source.get_animation("bend/" + clip).length, 4.0)
			rig.play_action(StringName("bend/" + clip), 1.0, clip.begins_with("ms_") or clip in ["rebound", "reel"] or clip.begins_with("pr_"))
		var worst := INF
		var best := -INF
		var at := 0.0
		for frame in range(int(length * 60.0) - 6):
			await get_tree().process_frame
			if _lowest < worst:
				worst = _lowest
				at = frame / 60.0
			best = maxf(best, _lowest)
		print("%s %-10s lowest sole %.1f cm (at %.2f s), highest %.1f cm" % [id, clip, worst * 100.0, at, best * 100.0])
		rig.stop_actions()
		for frame in range(30):
			await get_tree().process_frame
	await _moves(id, arena.get_node("AIFighter") as CharacterMovement)
	arena.queue_free()
	_shoes.clear()
	await get_tree().process_frame

func _gather(rig: PlayerAnimationController) -> void:
	for mesh_node in rig._character_meshes:
		var skin := mesh_node.skin
		var foot: Dictionary = {}
		var binds: Array = []
		for bind in range(skin.get_bind_count()):
			var bone := skin.get_bind_bone(bind)
			if bone < 0:
				bone = _skeleton.find_bone(skin.get_bind_name(bind))
			binds.append([bone, skin.get_bind_pose(bind)])
			if String(_skeleton.get_bone_name(bone)) in ["foot_l", "foot_r", "ball_l", "ball_r"]:
				foot[bind] = true
		for surface in range(mesh_node.mesh.get_surface_count()):
			var arrays := mesh_node.mesh.surface_get_arrays(surface)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var each := bones.size() / maxi(points.size(), 1)
			for index in range(points.size()):
				var on_foot := 0.0
				var parts: Array = []
				for slot in range(each):
					var weight := weights[index * each + slot]
					if weight > 0.0:
						parts.append([bones[index * each + slot], weight])
						on_foot += weight if foot.has(bones[index * each + slot]) else 0.0
				if on_foot > 0.6:
					_shoes.append([points[index], parts, binds])

func _measure() -> void:
	var poses: Dictionary = {}
	_lowest = INF
	for vertex: Array in _shoes:
		var at := Vector3.ZERO
		for part: Array in vertex[1]:
			var bind: Array = vertex[2][part[0]]
			if not poses.has(bind[0]):
				poses[bind[0]] = _skeleton.get_bone_global_pose(bind[0])
			at += (poses[bind[0]] as Transform3D) * ((bind[1] as Transform3D) * (vertex[0] as Vector3)) * float(part[1])
		_lowest = minf(_lowest, (_skeleton.global_transform * at).y)

## The same while running about, being hit, landing and striking.
func _moves(id: String, rival: CharacterMovement) -> void:
	var abilities := _body.get_node("AbilityController") as AbilityController
	var combo := _body.get_node("BasicAttackComboController") as BasicAttackComboController
	var blow := load("res://resources/abilities/shadow/shadow_basic_attack_1.tres") as AbilityDefinition
	for what in ["walk", "back", "side", "hit", "light", "light", "light", "light", "heavy", "jump", "crouch"]:
		_body.global_position = Vector3(0.0, 0.03, 2.0)
		_body.aim_forward = Vector3.FORWARD
		for frame in range(30):
			await get_tree().process_frame
		var length := 90
		match what:
			"walk": _body.set_move_direction(Vector3.FORWARD)
			"back": _body.set_move_direction(Vector3.BACK)
			"side": _body.set_move_direction(Vector3.RIGHT)
			"hit": DamageService.apply_ability_hit(_body, 16.0, rival, Vector3.BACK, blow, Color.WHITE)
			"light": combo.request_attack()
			"heavy": combo.request_heavy(DuelMoveset.HEAVY)
			"jump": _body.jump()
		var worst := INF
		var at := 0
		var deep := 0
		for frame in range(length):
			await get_tree().process_frame
			var under := _lowest - _body.global_position.y
			if _body.is_grounded():
				deep += 1 if under < -0.02 else 0
				if under < worst:
					worst = under
					at = frame
		_body.set_move_direction(Vector3.ZERO)
		print("%s %-10s lowest sole %.1f cm (frame %d), %d of %d frames deeper than 2 cm" % [id, what, worst * 100.0, at, deep, length])
