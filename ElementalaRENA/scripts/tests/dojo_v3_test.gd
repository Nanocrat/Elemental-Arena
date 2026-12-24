extends "res://scripts/tests/dojo_test.gd"
## Headless checks for the Grand Dojo v3: everything dojo_test checks, on the v3 scene, plus its own life.
## Parts run on their own, side by side: `-- --part=central`, `--part=full`, `--part=life`; without one, all three.

const DOJO_V3: PackedScene = preload("res://scenes/arenas/duel_dojo_v3.tscn")

## Parts that ran to their end: a script error would otherwise cut one short and still look like a pass.
var _ended: int = 0

func _run() -> void:
	var part := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			part = arg.trim_prefix("--part=")
	_check(part in ["", "central", "full", "life"], "known part '%s'" % part)
	MatchSettings.start_new_match()
	if part in ["", "central"]:
		await _central_checks()
		_ended += 1 if get_node_or_null(^"DuelDojo") == null else 0
	if part in ["", "full"]:
		await _full_checks()
		await get_tree().process_frame
		_ended += 1 if get_node_or_null(^"DuelDojo") == null else 0
	if part in ["", "life"]:
		await _life_checks()
	_check(_ended == (3 if part == "" else 1), "every part ran to its end")
	if _failures == 0:
		print("Dojo v3 tests passed%s." % (" (%s)" % part if part != "" else ""))
	get_tree().quit(0 if _failures == 0 else 1)

func _spawn_arena(area: DojoBuilder.PlayArea) -> Node3D:
	var arena := DOJO_V3.instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	(arena.get_node("DojoEnvironment/Dojo") as DojoBuilder).play_area = area
	add_child(arena)
	(arena.get_node("AIFighter/AIFighterBrain") as AIFighterBrain).active = false
	arena.get_node("Player/PlayerInput").set_process(false)
	return arena

## Triangles and bounds of every decoration that collides.
func _solids(root: Node) -> Array[String]:
	var found: Array[String] = []
	for node in root.find_children("ART_DecoSolid*", "MeshInstance3D", true, false):
		var mesh := (node as MeshInstance3D).mesh
		var box := mesh.get_aabb()
		found.append("%s %d %s %s" % [node.name, mesh.get_faces().size() / 3, box.position.snapped(Vector3.ONE * 0.01), box.size.snapped(Vector3.ONE * 0.01)])
	found.sort()
	return found

func _life_checks() -> void:
	var arena := _spawn_arena(DojoBuilder.PlayArea.FULL)
	var dojo := arena.get_node("DojoEnvironment/Dojo") as DojoV3Builder
	var player := arena.get_node("Player") as CharacterMovement
	var ai := arena.get_node("AIFighter") as CharacterMovement
	ai.global_position = Vector3(0.0, 0.1, 10.0)
	var life := dojo.life
	var live := (load("res://assets/environments/grand_dojo_v2/dojo_art.glb") as PackedScene).instantiate()
	var live_garden := (load("res://assets/environments/grand_dojo_v2/dojo_garden.glb") as PackedScene).instantiate()
	var wanted := _solids(live) + _solids(live_garden)
	wanted.sort()
	var got := _solids(dojo.art)
	print("  Solid decoration: %s" % [got])
	_check(got == wanted and got.size() == 2, "solid decoration is exactly the live map's: %s" % [wanted])
	live.free()
	live_garden.free()

	# The sun travels, always from the window side, and stand_still() holds it.
	var sun := arena.get_node("DojoEnvironment/Sun") as DojoV3Sun
	for hour: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
		sun.set_hour(hour)
		var way := sun.global_basis.z
		var landing := 21.0 - way.x / way.y * 12.4
		_check(way.x > 0.0 and way.z > 0.0 and landing > -8.0 and landing < 14.0, "at hour %.2f the high windows light the fighting floor (x %.1f)" % [hour, landing])
	var before := sun.global_basis.z
	await get_tree().create_timer(1.0).timeout
	_check(sun.global_basis.z.distance_to(before) > 0.00001, "the sun moves")
	dojo.stand_still(0.3)
	before = sun.global_basis.z
	await get_tree().create_timer(0.5).timeout
	_check(sun.global_basis.z == before and is_equal_approx(sun.hour, 0.3), "stand_still() holds the sun")

	# Birds: nobody near, they stay; a fighter arriving puts them up; they come down again somewhere quiet.
	_check(life.birds.size() == DojoV3Life.HALL_BIRDS + DojoV3Life.GARDEN_BIRDS, "birds in the hall and the garden")
	var probe := StaticBody3D.new()                              # the drawn meshes as something a ray can hit, on a layer of its own
	probe.collision_layer = 1 << 19
	probe.collision_mask = 0
	for node in dojo.art.find_children("ART_*", "MeshInstance3D", true, false):
		var solid := node as MeshInstance3D
		if String(solid.name).contains("_Far_") or String(solid.name).contains("Leaves"):
			continue
		var shape := CollisionShape3D.new()
		shape.shape = solid.mesh.create_trimesh_shape()
		probe.add_child(shape)
	add_child(probe)
	await get_tree().physics_frame
	await get_tree().physics_frame
	for at: Vector3 in life.garden_perches + life.hall_perches:
		var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.45, at + Vector3.DOWN * 1.5, 1 << 19)
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		var gap := at.y - (hit.position as Vector3).y if not hit.is_empty() else INF
		_check(absf(gap) < 0.08, "a bird at %s stands on something (gap %.2f m)" % [at, gap])
	probe.queue_free()
	var bird := life.birds[-1]
	player.global_position = Vector3(bird.perch.x + 2.0, 0.5, bird.perch.z)
	player.velocity = Vector3.ZERO
	var waited := 0.0
	while bird.mode == ValleyPercher.Mode.PERCHED and waited < 2.0:
		await get_tree().create_timer(0.1).timeout
		waited += 0.1
	_check(bird.mode == ValleyPercher.Mode.FLYING, "a garden bird flies from a fighter")
	player.global_position = Vector3(0.0, 0.1, -10.0)
	var outside := 0
	waited = 0.0
	while bird.mode != ValleyPercher.Mode.PERCHED and waited < 60.0:
		await get_tree().create_timer(0.1).timeout
		waited += 0.1
		for other in life.birds:
			var room := other.air.grow(4.5)
			outside += 1 if other.mode == ValleyPercher.Mode.FLYING and not Rect2(room.position.x, room.position.z, room.size.x, room.size.z).has_point(Vector2(other.global_position.x, other.global_position.z)) else 0
	print("  The bird was back on a perch after %.1f s; %d samples outside its air" % [waited, outside])
	_check(bird.mode == ValleyPercher.Mode.PERCHED, "it settles again")

	# Koi keep to the pond and dart from a wader.
	var koi := life.koi
	var wader := DojoV3Builder.POND_CENTRE
	player.global_position = Vector3(wader.x, -1.75, wader.y)
	player.velocity = Vector3.ZERO
	await get_tree().create_timer(1.6).timeout
	var near := 0
	var afraid := 0
	for fish in koi.shoal:
		near += 1 if fish.at.distance_to(wader) < 1.5 else 0
		afraid += 1 if fish.fright > 0.0 else 0
		_check(((fish.at - DojoV3Builder.POND_CENTRE) / DojoV3Builder.POND_RADII).length() <= 1.0, "a koi is in the pond")
	print("  Koi with a wader: %d near, %d afraid" % [near, afraid])
	_check(afraid > 0 and near <= 2, "koi dart from a wading fighter")

	# The bamboo tips and comes to rest again; every new sound exists.
	var bamboo := dojo.art.piece("MOVE_Shishi")
	life._bamboo_clock = 0.0
	await get_tree().create_timer(0.8).timeout
	_check(bamboo.rotation.x > 0.3, "the bamboo pours")
	await get_tree().create_timer(1.6).timeout
	_check(is_equal_approx(bamboo.rotation.x, DojoV3Life.RESTING), "the bamboo falls back")
	for sound: String in ["dojo_knock_1", "dojo_pour_1", "dojo_chime_1", "dojo_creak_1", "dojo_wind_loop", "dojo_trickle_loop"]:
		_check(ResourceLoader.exists("res://assets/audio/generated/%s.wav" % sound), "sound %s" % sound)
	for spot: String in ["FX_Incense", "FX_Shishi", "FX_Chime_1", "FX_Chime_2"]:
		_check(dojo.art.spot(spot) != Vector3.INF, "marker %s" % spot)

	# Feet find the steps as drawn (FootPlacement); nothing else runs into them.
	var from := Vector3(0.27, 1.6, -21.37)
	var space := dojo.get_world_3d().direct_space_state
	var step := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 3.0, FootPlacement.STEPS_LAYER))
	var slope := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 3.0, 1))
	_check(not step.is_empty() and (step.normal as Vector3).y > 0.99 and not slope.is_empty() and (slope.normal as Vector3).y < 0.95, "the dais stairs have their steps, on the slope fighters walk")

	# What all this costs in scripts per frame.
	var started := Time.get_ticks_usec()
	for _i in range(200):
		life._process(0.0)
		koi._process(0.0)
		sun._process(0.0)
		dojo.art._process(0.0)
		for each in life.birds:
			each._process(0.0)
	print("  Scripts: %.0f us per frame" % ((Time.get_ticks_usec() - started) / 200.0))

	# Hazards read as before: an ability frightens the birds, and the map survives leaving the tree (menus do that).
	life.startle(life.birds[0].global_position, 3.0)
	await get_tree().create_timer(0.4).timeout
	_check(life.birds[0].mode != ValleyPercher.Mode.PERCHED or life.birds[0]._clock < 0.5, "an alarm puts a bird up")
	remove_child(arena)
	await get_tree().process_frame
	add_child(arena)
	await get_tree().create_timer(0.3).timeout
	_check(is_instance_valid(life) and life.is_inside_tree(), "the map can leave the tree and come back")
	arena.queue_free()
	await get_tree().process_frame
	_ended += 1
