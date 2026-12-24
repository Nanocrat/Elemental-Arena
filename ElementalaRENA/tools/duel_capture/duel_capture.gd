extends Node3D
## Contact sheets of the duel moves (D88): one picture per element, a row per move, a column per moment.
## Run windowed:  $GV --path . res://tools/duel_capture/duel_capture.tscn -- --only=fire,water --out=<folder>
## [--moves=duel_heavy,duel_rise,duel_fall,duel_finisher,air,answer,x_air,catch,guard,hold,chase,sig] [--columns=8] [--behind]
## Movement (D90): step, step_side, long_jump, vault.
## Kit moves (D90): any ability id (light_1 to light_4, light_rush, light_dodge, light_air, q, e, r, f, c, rmb, x). Held ones are
## held and let go, second presses are pressed. [--gap=5] distance to the enemy, [--back=1.5] camera distance.

const DUEL_ARENA: PackedScene = preload("res://scenes/arenas/duel_arena.tscn")
const CELL := Vector2i(400, 300)

var _columns: int = 8
var _behind: bool = false

func _ready() -> void:
	_run.call_deferred()

func _option(name_of: String, fallback: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--%s=" % name_of):
			return argument.get_slice("=", 1)
	return fallback

func _run() -> void:
	get_window().size = Vector2i(1200, 900)
	var out := _option("out", "user://duel")
	_columns = int(_option("columns", "8"))
	_behind = OS.get_cmdline_user_args().has("--behind")
	var moves := _option("moves", "duel_heavy,duel_rise,duel_fall,duel_finisher").split(",")
	for id in _option("only", ",".join(MatchSettings.ELEMENT_IDS)).split(","):
		await _element(id, moves, out)
	get_tree().quit()

func _element(id: String, moves: PackedStringArray, out: String) -> void:
	MatchSettings.player_element = MatchSettings.ELEMENT_IDS.find(StringName(id))
	MatchSettings.rival_element = 1 if id != "water" else 0
	MatchSettings.start_new_match()
	var arena := DUEL_ARENA.instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var player := arena.get_node("Player") as CharacterMovement
	var rival := arena.get_node("AIFighter") as CharacterMovement
	var brain := rival.get_node("AIFighterBrain") as AIFighterBrain
	brain.active = false
	brain.set_physics_process(false)
	rival.set_move_direction(Vector3.ZERO)
	player.get_node("PlayerInput").set_process(false)
	for layer in arena.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	var camera := Camera3D.new()
	camera.fov = float(_option("fov", "42"))
	add_child(camera)
	var sheet := Image.create(CELL.x * _columns, CELL.y * moves.size(), false, Image.FORMAT_RGB8)
	for row in range(moves.size()):
		await _move(player, rival, StringName(moves[row]), camera, sheet, row)
	sheet.save_png(out.path_join("%s.png" % id))
	print("SAVED ", id)
	camera.queue_free()
	arena.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

func _move(player: CharacterMovement, rival: CharacterMovement, move: StringName, camera: Camera3D, sheet: Image, row: int) -> void:
	var abilities := player.get_node("AbilityController") as AbilityController
	HealthComponent.find_on(rival).reset_to_full()
	await get_tree().create_timer(1.6).timeout
	player.shake_off()
	rival.shake_off()
	var tech := abilities.get_ability(move) as TechniqueDefinition
	if String(move).begins_with("light_"):
		move = StringName("%s_%s" % [abilities.get_element().element_id, move])
		tech = abilities.get_ability(move) as TechniqueDefinition
	var gap := float(_option("gap", "3.0"))
	player.velocity = Vector3.ZERO
	rival.velocity = Vector3.ZERO
	player.global_position = Vector3(0.0, 3.4 if move == &"x_air" else 2.6 if move == DuelMoveset.FALL else (1.5 if String(move).ends_with("light_air") else 0.05), gap * 0.5)
	rival.global_position = Vector3(0.0, 0.05, -gap * 0.5)
	player.face_direction(Vector3.FORWARD, 0.4)
	rival.face_direction(Vector3.BACK, 0.4)
	camera.global_position = Vector3(2.6, 2.4, 6.2) if _behind else Vector3(6.6, 2.0, 0.6)
	camera.global_position *= Vector3(float(_option("back", "1.0")), lerpf(1.0, float(_option("back", "1.0")), 0.6), float(_option("back", "1.0")))
	camera.look_at(Vector3(0.0, 1.25, -0.6))
	camera.make_current()
	abilities.reset_cooldowns()
	abilities.heat = 0.0
	abilities.set_ultimate_charge(100.0)
	await get_tree().create_timer(0.05 if (move == &"x_air" or move == DuelMoveset.FALL or String(move).ends_with("light_air")) else 0.5).timeout
	var aim := AimContext.new(player.global_position + Vector3.UP * 1.3, Vector3.FORWARD)
	aim.target_position = rival.global_position + Vector3.UP
	aim.has_target_position = true
	aim.hit_node = rival
	var duel := Duelist.of(player)
	var length := 1.3
	match move:
		&"catch":
			duel._catch_cooldown = 0.0
			duel.press_catch()
			await get_tree().create_timer(0.1).timeout
			DamageService.apply_ability_hit(player, 10.0, rival, Vector3.BACK, load("res://resources/abilities/shadow/shadow_basic_attack_1.tres"), Color.WHITE)
			length = 0.8
		&"guard":   # raised, then a blow on it at half a second
			duel.raise_guard()
			get_tree().create_timer(0.5).timeout.connect(func() -> void:
				DamageService.apply_ability_hit(player, 10.0, rival, Vector3.BACK, load("res://resources/abilities/shadow/shadow_basic_attack_1.tres"), Color.WHITE))
			get_tree().create_timer(1.15).timeout.connect(duel.release_guard)
			length = 1.2
		&"hold":
			duel._catch_left = 0.2
			duel.on_caught(rival, 12.0, true)
			get_tree().create_timer(0.5).timeout.connect(func() -> void: abilities.begin_ability(DuelMoveset.RETURN, aim))
			length = 1.2
		&"broken":
			Duelist.of(rival)._immune_left = 0.0
			Duelist.of(rival).strain(500.0)
			length = 1.9
		&"chase":
			abilities.begin_ability(DuelMoveset.RISE, aim)
			get_tree().create_timer(0.55).timeout.connect(func() -> void: duel.try_chase())
			length = 1.5
			get_tree().create_timer(0.95).timeout.connect(func() -> void: (player.get_node("BasicAttackComboController") as BasicAttackComboController).request_heavy())
			camera.look_at(Vector3(0.0, 2.2, -0.6))
		&"air":   # launch, dash up, the string of three (D93)
			abilities.begin_ability(DuelMoveset.RISE, aim)
			var combo := player.get_node("BasicAttackComboController") as BasicAttackComboController
			get_tree().create_timer(0.55).timeout.connect(func() -> void: duel.try_chase())
			for blow in range(3):
				get_tree().create_timer(0.8 + 0.4 * blow).timeout.connect(func() -> void: combo.request_attack())
			length = 2.2
			camera.look_at(Vector3(0.0, 2.6, -0.6))
		&"answer":   # a heavy slipped at the last moment, then answered
			(rival.get_node("AbilityController") as AbilityController).begin_ability(DuelMoveset.HEAVY, AimContext.new(rival.global_position + Vector3.UP, Vector3.BACK))
			var theirs := rival.get_node("AbilityController") as AbilityController
			for frame in range(90):
				if theirs.blow_lands_within(0.2, 1.5):
					break
				await get_tree().physics_frame
			player.set_move_direction(Vector3.LEFT)
			player.dodge()
			player.set_move_direction(Vector3.ZERO)
			get_tree().create_timer(0.55).timeout.connect(func() -> void: (player.get_node("BasicAttackComboController") as BasicAttackComboController).request_attack())
			length = 2.0
		&"step", &"step_side", &"long_jump", &"vault":
			length = _travel(move, player)
		&"sig":
			_signature(player, rival, aim)
			length = 2.4
		_ when tech != null:
			length = _technique(tech, player, abilities, aim)
		_:
			var strike := abilities.get_ability(move) as DuelStrikeDefinition
			if move == DuelMoveset.FINISHER:
				Duelist.of(rival)._immune_left = 0.0
				Duelist.of(rival).strain(500.0)
				await get_tree().create_timer(0.25).timeout
			abilities.begin_ability(move, aim)
			if strike != null:
				length = strike.hit_times[strike.hit_times.size() - 1] + (0.75 if move == DuelMoveset.FALL else 0.45)
	var began := Engine.get_physics_frames()   # game time: a slow machine films the same moments
	for column in range(_columns):
		var due := length * (column + 0.5) / _columns
		while (Engine.get_physics_frames() - began) / float(Engine.physics_ticks_per_second) < due:
			await get_tree().process_frame
		if move in [&"air", &"answer"]:   # keep both of them in the picture
			var between := (player.global_position + rival.global_position) * 0.5 + Vector3.UP
			camera.global_position = between + Vector3(5.2, 0.6, 1.0)
			camera.look_at(between)
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		image.convert(Image.FORMAT_RGB8)
		image.resize(CELL.x, CELL.y, Image.INTERPOLATE_BILINEAR)
		sheet.blit_rect(image, Rect2i(Vector2i.ZERO, CELL), Vector2i(column * CELL.x, row * CELL.y))

## Starts a kit move, lets go of it, presses it again; says how long to film.
func _technique(tech: TechniqueDefinition, player: CharacterMovement, abilities: AbilityController, aim: AimContext) -> float:
	var length := tech.duration + 0.35
	if tech.basic_attack:
		var whose := abilities.get_ability(tech.ability_id)
		abilities.begin_ability(whose.ability_id, aim)
		return tech.duration
	if tech.ability_id == &"e":
		player.set_move_direction(Vector3.FORWARD)
		get_tree().create_timer(0.1).timeout.connect(func() -> void: player.set_move_direction(Vector3.ZERO))
	abilities.begin_ability(&"x" if tech.ability_id == &"x_air" else tech.ability_id, aim)
	if tech.hold_max > 0.0:
		get_tree().create_timer(tech.hold_max * 0.97).timeout.connect(func() -> void: abilities.release_ability(tech.ability_id, aim))
		length = tech.hold_max + tech.release_duration + 0.3
	if not tech.again.is_empty():
		var at := maxf(tech.again_from + 0.12, tech.duration * 0.92 if tech.again_until > tech.duration + 0.3 else 0.0)
		get_tree().create_timer(at).timeout.connect(func() -> void: abilities.begin_ability(tech.ability_id, aim))
		length = at + tech.again_duration + 0.35
	return length

## Movement (D90): the element's step, a jump out of it, and over a wall.
func _travel(move: StringName, player: CharacterMovement) -> float:
	var side := move == &"step_side"
	player.set_move_direction(Vector3.RIGHT if side else Vector3.FORWARD)
	if move == &"vault":
		var wall := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(3.0, 4.2, 0.8)
		shape.shape = box
		wall.add_child(shape)
		var look := MeshInstance3D.new()
		look.mesh = BoxMesh.new()
		(look.mesh as BoxMesh).size = box.size
		wall.add_child(look)
		player.get_parent().add_child(wall)
		wall.global_position = player.global_position + Vector3(0.0, 2.05, -1.6)
		player.jump()
		get_tree().create_timer(1.6).timeout.connect(wall.queue_free)
	else:
		player.dodge()
		if move == &"long_jump":
			get_tree().create_timer(0.1).timeout.connect(player.jump)
	get_tree().create_timer(0.9).timeout.connect(func() -> void: player.set_move_direction(Vector3.ZERO))
	return {&"long_jump": 1.0, &"vault": 1.4}.get(move, 0.6)

## The element's signature move (D89) and its follow-up.
func _signature(player: CharacterMovement, rival: CharacterMovement, aim: AimContext) -> void:
	var abilities := player.get_node("AbilityController") as AbilityController
	var id: StringName = &""
	for ability in abilities.get_abilities():
		if ability is SignatureDefinition and not ability is TechniqueDefinition:
			id = ability.ability_id
	abilities.begin_ability(id, aim)
	var element := abilities.get_element().element_id
	if element == &"fire":
		for hit in range(3):
			await get_tree().create_timer(0.55).timeout
			(player.get_node("BasicAttackComboController") as BasicAttackComboController).request_attack()
		return
	if element == &"lightning":
		for corner: Vector3 in [Vector3(1.9, 0.05, -1.5), Vector3(0.0, 0.05, -3.4), Vector3(-1.9, 0.05, -1.5)]:
			while player.global_position.distance_to(corner) > 0.3:
				player.global_position = player.global_position.move_toward(corner, 0.17)
				await get_tree().physics_frame
	elif element == &"shadow":
		await get_tree().create_timer(0.6).timeout
		rival.set_move_direction(Vector3(1.0, 0.0, -0.6))
		await get_tree().create_timer(0.7).timeout
		rival.set_move_direction(Vector3.ZERO)
	else:
		await get_tree().create_timer(0.2 if element == &"earth" else 1.2).timeout
	if element != &"air":
		abilities.begin_ability(id, aim)
