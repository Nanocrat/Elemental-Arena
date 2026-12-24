extends Node3D
## Where a map's visible floor stands above (feet sink) or below (feet hover) the floor fighters walk on, near the middle:
## $GV --headless --path . res://tools/foot_check/floor_check.tscn -- --map=4 [--reach=8]

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var map := 4
	var reach := 8.0
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--map="):
			map = int(argument.get_slice("=", 1))
		if argument.begins_with("--reach="):
			reach = float(argument.get_slice("=", 1))
	MatchSettings.map_index = map
	MatchSettings.start_new_match()
	var arena := (load(MatchSettings.MAP_SCENES[map]) as PackedScene).instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	for frame in range(30):
		await get_tree().physics_frame
	var player := arena.get_node("Player") as CharacterMovement
	var rival := arena.get_node("AIFighter") as CharacterMovement
	var middle := (player.global_position + rival.global_position) * 0.5
	var step := reach / 12.0
	var cells: Dictionary = {}   # grid point -> triangles over it, each [a, b, c, mesh name]
	for node in arena.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh == null or not mesh.is_visible_in_tree() or player.is_ancestor_of(mesh) or rival.is_ancestor_of(mesh):
			continue
		var box := mesh.global_transform * mesh.get_aabb()
		if box.position.x > middle.x + reach or box.end.x < middle.x - reach or box.position.z > middle.z + reach or box.end.z < middle.z - reach or box.position.y > middle.y + 1.0:
			continue
		var faces := mesh.mesh.get_faces()
		for index in range(0, faces.size(), 3):
			var a := mesh.global_transform * faces[index]
			var b := mesh.global_transform * faces[index + 1]
			var c := mesh.global_transform * faces[index + 2]
			if minf(minf(a.y, b.y), c.y) > middle.y + 1.0 or maxf(maxf(a.y, b.y), c.y) < middle.y - 2.0:
				continue
			for x in range(maxi(ceili((minf(minf(a.x, b.x), c.x) - middle.x) / step - 0.1), -12), mini(floori((maxf(maxf(a.x, b.x), c.x) - middle.x) / step), 12) + 1):
				for z in range(maxi(ceili((minf(minf(a.z, b.z), c.z) - middle.z) / step - 0.1), -12), mini(floori((maxf(maxf(a.z, b.z), c.z) - middle.z) / step), 12) + 1):
					if not cells.has(Vector2i(x, z)):
						cells[Vector2i(x, z)] = []
					cells[Vector2i(x, z)].append([a, b, c, String(mesh.name)])
	var over: Dictionary = {}
	var gaps: Dictionary = {}
	var count := 0
	for x in range(-12, 13):
		for z in range(-12, 13):
			var at := middle + Vector3(x * step + 0.03, 0.0, z * step + 0.03)
			var ground := CombatQuery.ground_below(player, at + Vector3.UP * 0.6, rival, 0.0, 4.0)
			if ground.is_empty():
				continue
			var floor_y := (ground.position as Vector3).y
			var best := -INF
			var who := ""
			for face: Array in cells.get(Vector2i(x, z), []):
				var hit: Variant = Geometry3D.segment_intersects_triangle(Vector3(at.x, floor_y + 0.3, at.z), Vector3(at.x, floor_y - 0.3, at.z), face[0], face[1], face[2])
				if hit != null and (hit as Vector3).y > best:
					best = (hit as Vector3).y
					who = face[3]
			count += 1
			var gap := roundi((best - floor_y) * 100.0) if best > -INF else -99
			gaps[gap] = int(gaps.get(gap, 0)) + 1
			if gap >= 2:
				over["%s %+d cm" % [who, gap]] = int(over.get("%s %+d cm" % [who, gap], 0)) + 1
	print("map %d: %d points, visible floor minus walked floor (cm: points) %s" % [map, count, gaps])
	print("  above: ", over)
	get_tree().quit()
