extends Node3D
## Headless checks: every element's Q/E/R lands on a live target, Air double jump + levitation,
## the Earth rock-throw combo, and the Stone Wall blocking projectiles.

const PLAYER_SCENE: PackedScene = preload("res://scenes/actors/player/player.tscn")
const AI_SCENE: PackedScene = preload("res://scenes/actors/enemies/ai_fighter.tscn")
const ELEMENT_NAMES: Array[String] = ["Fire", "Water", "Earth", "Air"]

var _failures: int = 0

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	await _test_air_movement()
	await _test_no_air_jump_for_fire()
	for element_index in range(4):
		for ability_id in [&"q", &"e", &"r"]:
			await _test_ability(element_index, ability_id)
	await _test_earth_combo()
	await _test_wall_blocks_projectiles()
	if _failures == 0:
		print("Elemental ability tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _make_world() -> Node3D:
	var world := Node3D.new()
	add_child(world)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80.0, 1.0, 80.0)
	shape.shape = box
	shape.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(shape)
	world.add_child(floor_body)
	return world

func _spawn_player(world: Node3D, element_index: int) -> CharacterMovement:
	var player := PLAYER_SCENE.instantiate() as CharacterMovement
	player.position = Vector3(0.0, 0.05, 0.0)
	world.add_child(player)
	(player.get_node("PlayerInput") as PlayerInput)._select_element(element_index)
	return player

func _spawn_target(world: Node3D, distance: float) -> CharacterMovement:
	var target := AI_SCENE.instantiate() as CharacterMovement
	target.position = Vector3(0.0, 0.05, -distance)
	world.add_child(target)
	(target.get_node("AIFighterBrain") as AIFighterBrain).active = false
	return target

func _aim_at(from: Node3D, target: Node3D) -> AimContext:
	var origin := from.global_position + Vector3.UP * 1.2
	var point := target.global_position + Vector3.UP * 1.0
	var aim := AimContext.new(origin, point - origin)
	aim.target_position = point
	aim.has_target_position = true
	return aim

func _settle() -> void:
	for _i in range(6):
		await get_tree().physics_frame

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

func _test_ability(element_index: int, ability_id: StringName) -> void:
	var distances := {&"q": 8.0, &"e": 5.0, &"r": 4.0}
	var distance: float = distances[ability_id]
	var world := _make_world()
	var player := _spawn_player(world, element_index)
	var abilities := player.get_node("AbilityController") as AbilityController
	var ability := abilities.get_ability(ability_id)
	if ability is AreaBurstDefinition and (ability as AreaBurstDefinition).leap_up > 0.0:
		distance = 6.0
	if ability is CycloneDefinition:
		distance = 6.0
	var target := _spawn_target(world, distance)
	var health := target.get_node("HealthComponent") as HealthComponent
	await _settle()
	var label := "%s %s (%s)" % [ELEMENT_NAMES[element_index], String(ability_id).to_upper(), ability.display_name if ability != null else "missing"]
	_check(ability != null, "%s exists" % label)
	if ability == null:
		await _cleanup()
		return
	var start_position := target.global_position
	_check(abilities.begin_ability(ability_id, _aim_at(player, target)), "%s activates" % label)
	_check(not abilities.begin_ability(ability_id, _aim_at(player, target)), "%s respects cooldown" % label)
	var elapsed := 0.0
	while elapsed < 4.0 and health.current_health >= health.maximum_health:
		await get_tree().physics_frame
		elapsed += get_physics_process_delta_time()
	await _wait(0.15)
	var damage := health.maximum_health - health.current_health
	var moved := target.global_position.distance_to(start_position)
	print("  %s: %.0f damage, target moved %.2fm" % [label, damage, moved])
	_check(damage > 0.0, "%s damages the target" % label)
	_check(is_equal_approx(player.get_node("HealthComponent").current_health, 200.0), "%s does not hurt its caster" % label)
	await _cleanup()

func _test_air_movement() -> void:
	var world := _make_world()
	var player := _spawn_player(world, 3)
	await _settle()
	_check(player.max_air_jumps == 1 and player.can_levitate, "Air grants one air jump and levitation")
	var air_jumps := [0]
	player.air_jump_started.connect(func() -> void: air_jumps[0] += 1)
	player.jump()
	await _wait(0.25)
	_check(not player.is_on_floor(), "player leaves the ground on jump")
	var height_before := player.global_position.y
	player.jump()
	await _wait(0.2)
	_check(air_jumps[0] == 1 and player.global_position.y > height_before, "second press performs a double jump")
	player.jump()
	await _wait(0.15)
	_check(air_jumps[0] == 1, "only one air jump is available")
	# Jump is still held: once falling, the player should levitate.
	var levitated := false
	var slow_fall := true
	for _i in range(120):
		await get_tree().physics_frame
		if player.is_levitating():
			levitated = true
			if player.velocity.y < -1.0:
				slow_fall = false
	_check(levitated, "holding jump while falling levitates")
	_check(slow_fall, "levitation slows the fall")
	await _wait(2.5)
	_check(not player.is_levitating(), "levitation runs out of energy")
	player.release_jump()
	var landed := false
	for _i in range(240):
		await get_tree().physics_frame
		if player.is_on_floor():
			landed = true
			break
	_check(landed, "player lands after levitating")
	await _settle()
	_check(player.get_levitate_fraction() > 0.0, "levitation energy regenerates on the ground")
	await _cleanup()

func _test_no_air_jump_for_fire() -> void:
	var world := _make_world()
	var player := _spawn_player(world, 0)
	await _settle()
	var air_jumps := [0]
	player.air_jump_started.connect(func() -> void: air_jumps[0] += 1)
	player.jump()
	await _wait(0.25)
	player.jump()
	await _wait(0.1)
	_check(air_jumps[0] == 0 and player.max_air_jumps == 0 and not player.can_levitate, "Fire has no double jump or levitation")
	await _cleanup()

func _test_earth_combo() -> void:
	var world := _make_world()
	var player := _spawn_player(world, 2)
	var target := _spawn_target(world, 8.0)
	var health := target.get_node("HealthComponent") as HealthComponent
	await _settle()
	var combo := player.get_node("BasicAttackComboController") as BasicAttackComboController
	_check(combo.combo_definition.attacks[0] is RockThrowDefinition, "Earth basic combo throws rocks")
	# Stand in for the camera: aim the combo straight at the target.
	var aimed := AIAimProvider.new()
	aimed.name = "TestAim"
	aimed.inaccuracy_degrees = 0.0
	aimed.aim_collision_owner_path = NodePath("..")
	player.add_child(aimed)
	aimed.target = target
	combo.aim_provider = aimed
	var hits := 0
	for _i in range(3):
		var before := health.current_health
		_check(combo.request_attack(), "rock throw %d starts" % (_i + 1))
		await _wait(combo.combo_definition.duration_for(_i) + 0.5)
		if health.current_health < before:
			hits += 1
	print("  Earth rock combo: %d/3 rocks hit, %.0f total damage" % [hits, health.maximum_health - health.current_health])
	_check(hits == 3, "all three rocks hit the target")
	await _cleanup()

func _test_wall_blocks_projectiles() -> void:
	var world := _make_world()
	var earth := _spawn_player(world, 2)
	var target := _spawn_target(world, 12.0)
	await _settle()
	var earth_abilities := earth.get_node("AbilityController") as AbilityController
	# Raise a wall halfway between the caster and the target.
	var wall_aim := AimContext.new(earth.global_position + Vector3.UP, Vector3.FORWARD)
	wall_aim.target_position = Vector3(0.0, 0.0, -6.0)
	wall_aim.has_target_position = true
	_check(earth_abilities.begin_ability(&"q", wall_aim), "Stone Wall raises")
	await _wait(0.5)
	var walls := get_children().filter(func(n: Node) -> bool: return n is StoneWall)
	_check(walls.size() == 1 and walls[0] is StaticBody3D, "a solid wall exists (and is wall-runnable)")
	# The rival fires a fireball back at the caster: the wall must absorb it.
	var brain := target.get_node("AIFighterBrain") as AIFighterBrain
	brain.select_element(AIFighterBrain.ElementChoice.FIRE)
	var caster_health := earth.get_node("HealthComponent") as HealthComponent
	var rival_abilities := target.get_node("AbilityController") as AbilityController
	_check(rival_abilities.begin_ability(&"q", _aim_at(target, earth)), "rival fires a fireball at the wall")
	await _wait(1.5)
	_check(is_equal_approx(caster_health.current_health, caster_health.maximum_health), "the wall blocks the fireball")
	await _cleanup()

## Abilities spawn effects (walls, hazards, cyclones) at the scene root, so clear everything between cases.
func _cleanup() -> void:
	for child in get_children():
		child.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame

func _check(condition: bool, description: String) -> void:
	if condition:
		print("  ok: %s" % description)
		return
	_failures += 1
	push_error("Elemental ability check failed: %s" % description)
