extends "res://tools/foot_check/foot_check.gd"
## Master Oru's soles against the dojo floor you see, all through a lesson that is really played (lesson_test drives it):
## $GV --headless --path . --fixed-fps 60 res://tools/foot_check/lesson_feet.tscn -- --part=0 [--element=2]
## Windowed with --shots=<folder>: a close look at his feet every second or so, too.

var _seen: Dictionary = {}
var _rig: PlayerAnimationController
var _look: Camera3D
var _clock: int = 0
var _taken: int = 0

func _run() -> void:
	var play := (load("res://scenes/tests/lesson_test.tscn") as PackedScene).instantiate()
	add_child(play)
	while play.path == null or play.path.master == null:
		await get_tree().process_frame
	for frame in range(30):
		await get_tree().physics_frame
	_body = play.path.master
	_rig = _body.get_node("VisualRig") as PlayerAnimationController
	_skeleton = _rig.get_model_skeleton()
	_gather(_rig)
	_rig._feet.modification_processed.connect(_measure)
	if _option("shots", "") != "":
		_look = Camera3D.new()
		_look.fov = 30.0
		add_child(_look)
	while is_inside_tree():
		await get_tree().process_frame
		if is_inside_tree() and is_instance_valid(_body):
			_note()

func _note() -> void:
	_clock += 1
	if _look != null:
		_look.global_position = _body.global_position + Vector3(1.5, 0.55, 1.5)
		_look.look_at(_body.global_position + Vector3.UP * 0.25)
		_look.make_current()
		for layer in get_tree().root.find_children("*", "CanvasLayer", true, false):
			(layer as CanvasLayer).visible = false
		if _clock % 45 == 0 and _taken < 24:
			_taken += 1
			get_viewport().get_texture().get_image().save_png(_option("shots", "").path_join("feet_%02d.png" % _taken))
	var under := INF
	for at: Vector3 in _low_at:
		under = minf(under, (at.y - _floor(Vector3(at.x, _body.global_position.y, at.z))) * 100.0)
	if is_inf(under):
		return
	var clips: Array = []
	for slot in ["Action", "FullAction"]:
		if _rig._animation_tree.get("parameters/%s/active" % slot):
			clips.append(slot + ":" + String((_rig._full_clip if slot == "FullAction" else _rig._action_clip).animation))
	var state := "%s placed=%s down=%s launched=%s shoved=%s %s" % [_rig._playback.get_current_node(), _rig._feet.on_ground, _body.is_knocked_down(), _body.is_launched(), _body.is_shoved(), clips]
	if not _seen.has(state):
		_seen[state] = [INF, -INF, 0, 0, INF]
	var row: Array = _seen[state]
	row[0] = minf(row[0], under)
	row[1] = maxf(row[1], under)
	row[2] += 1
	row[3] += 1 if under < -2.0 else 0
	row[4] = minf(row[4], (_body.global_position.y - _floor(_body.global_position)) * 100.0)

func _exit_tree() -> void:
	for state: String in _seen:
		var row: Array = _seen[state]
		print("SOLE %.1f..%.1f cm, %d of %d frames deeper than 2; body lowest %.1f | %s" % [row[0], row[1], row[3], row[2], row[4], state])

var _low_at: Array[Vector3] = [Vector3(0.0, INF, 0.0), Vector3(0.0, INF, 0.0)]

## The lowest point of each shoe.
func _measure() -> void:
	var poses: Dictionary = {}
	_low_at = [Vector3(0.0, INF, 0.0), Vector3(0.0, INF, 0.0)]
	for vertex: Array in _shoes:
		var at := Vector3.ZERO
		var side := 0
		for part: Array in vertex[1]:
			var bind: Array = vertex[2][part[0]]
			if not poses.has(bind[0]):
				poses[bind[0]] = _skeleton.global_transform * _skeleton.get_bone_global_pose(bind[0])
			if String(_skeleton.get_bone_name(bind[0])).ends_with("_r"):
				side = 1
			at += (poses[bind[0]] as Transform3D) * ((bind[1] as Transform3D) * (vertex[0] as Vector3)) * float(part[1])
		if at.y < _low_at[side].y:
			_low_at[side] = at

var _cells: Dictionary = {}

## The visible floor (or step) at `at`, near its height, from the map's own meshes (gathered once).
func _floor(at: Vector3) -> float:
	if _cells.is_empty():
		for node in get_child(0).find_children("*", "MeshInstance3D", true, false):
			var mesh := node as MeshInstance3D
			if mesh.mesh == null or not mesh.is_visible_in_tree() or mesh.find_parent("Art") == null:
				continue
			var faces := mesh.mesh.get_faces()
			for index in range(0, faces.size(), 3):
				var a := mesh.global_transform * faces[index]
				if a.y > 5.0 or a.y < -1.0 or absf(a.x) > 32.0 or absf(a.z) > 32.0:
					continue
				var b := mesh.global_transform * faces[index + 1]
				var c := mesh.global_transform * faces[index + 2]
				if absf((b - a).cross(c - a).normalized().y) < 0.7:
					continue
				for x in range(floori(minf(a.x, minf(b.x, c.x))), floori(maxf(a.x, maxf(b.x, c.x))) + 1):
					for z in range(floori(minf(a.z, minf(b.z, c.z))), floori(maxf(a.z, maxf(b.z, c.z))) + 1):
						if not _cells.has(Vector2i(x, z)):
							_cells[Vector2i(x, z)] = []
						_cells[Vector2i(x, z)].append([a, b, c])
	var best := -INF
	for face: Array in _cells.get(Vector2i(floori(at.x), floori(at.z)), []):
		var hit: Variant = Geometry3D.segment_intersects_triangle(at + Vector3.UP * 0.3, at + Vector3.DOWN * 6.0, face[0], face[1], face[2])
		if hit != null:
			best = maxf(best, (hit as Vector3).y)
	return best if best > -INF else at.y
