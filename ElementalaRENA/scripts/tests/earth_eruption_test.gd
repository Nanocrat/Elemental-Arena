extends Node3D

const EARTH_ATTACK_1: EarthAttackDefinition = preload("res://resources/abilities/earth/earth_basic_attack_1.tres")
const EARTH_ATTACK_2: EarthAttackDefinition = preload("res://resources/abilities/earth/earth_basic_attack_2.tres")
const EARTH_ATTACK_3: EarthAttackDefinition = preload("res://resources/abilities/earth/earth_basic_attack_3.tres")
const PLAYER_SCENE: PackedScene = preload("res://scenes/actors/player/player.tscn")

var _failures: int = 0
var _combo_stages: Array[int] = []

func _ready() -> void:
	RetiredKits.use()
	_run_tests.call_deferred()

func _run_tests() -> void:
	_add_ground(Vector3.ZERO, Vector3(30.0, 1.0, 30.0))
	_add_ground(Vector3(6.0, 2.0, -3.0), Vector3(4.0, 1.0, 4.0))
	var user := Node3D.new()
	user.name = "EarthTestUser"
	add_child(user)
	var user_health := HealthComponent.new()
	user_health.name = "HealthComponent"
	user.add_child(user_health)
	_add_self_collision(user)
	var center_target := _make_target("CenterTarget", Vector3(0.0, 0.0, -4.0))
	var wide_target := _make_target("WideTarget", Vector3(1.2, 0.0, -4.0))
	var large_target := _make_target("LargeTarget", Vector3(2.2, 0.0, -4.0))
	var blocked_target := _make_target("BlockedTarget", Vector3(0.0, 0.0, -6.0))
	_add_wall(Vector3(0.0, 1.2, -5.1))
	await get_tree().physics_frame

	var first := _start_attack(user, EARTH_ATTACK_1, Vector3(0.0, 1.0, -4.0))
	_check(first._rocks.size() == 1, "Rock Eruption creates one rock")
	var first_rock := first._rocks[0].node as Node3D
	var initial_rock_y := first_rock.global_position.y
	_check(initial_rock_y < 0.0, "rock begins below the ground surface")
	first._physics_process(EARTH_ATTACK_1.startup_seconds * 0.5)
	_check(first_rock.global_position.y > initial_rock_y, "rock rises during startup")
	_check(_health(center_target) == 100.0, "damage waits until the emergence window")
	first._physics_process(EARTH_ATTACK_1.startup_seconds * 0.6)
	first._physics_process(0.02)
	_check(is_equal_approx(_health(center_target), 80.4), "Rock Eruption applies its configured 19.6 damage once")
	_check(_health(wide_target) == 100.0, "Rock Eruption uses its narrow impact radius")
	first._physics_process(EARTH_ATTACK_1.damage_window_seconds + 0.02)
	_check(first.is_queued_for_deletion(), "Rock Eruption ends after its damage window")

	var second := _start_attack(user, EARTH_ATTACK_2, Vector3(0.0, 1.0, -4.0))
	_check(second._rocks.size() == 1, "Heavy Eruption creates one larger rock")
	second._physics_process(EARTH_ATTACK_2.startup_seconds + 0.01)
	_check(is_equal_approx(_health(wide_target), 76.2), "Heavy Eruption reaches the wider impact area and deals 23.8 damage")
	_check(_health(large_target) == 100.0, "Heavy Eruption remains inside its configured radius")
	wide_target.collision_layer = 0
	second._physics_process(EARTH_ATTACK_2.damage_window_seconds + 0.02)

	var third := _start_attack(user, EARTH_ATTACK_3, Vector3(0.0, 1.0, -4.0))
	_check(third._rocks.size() == 5, "Ground Shatter creates five rocks")
	third._physics_process(EARTH_ATTACK_3.startup_seconds + 0.01)
	_check(is_equal_approx(_health(large_target), 66.4), "Ground Shatter reaches the largest impact area and deals 33.6 damage")
	_check(_health(blocked_target) == 100.0, "Ground Shatter does not damage through the wall")
	third._physics_process(EARTH_ATTACK_3.damage_window_seconds + 0.02)

	var raised_ground_attack := _start_attack(user, EARTH_ATTACK_1, Vector3(6.0, 3.0, -3.0))
	_check(is_equal_approx(raised_ground_attack._impact_position.y, 2.0), "ground ray resolves the raised platform height")
	_add_slope(Vector3(-6.0, 1.5, -3.0))
	await get_tree().physics_frame
	var sloped_ground_attack := _start_attack(user, EARTH_ATTACK_1, Vector3(-6.0, 3.0, -3.0))
	_check(absf(sloped_ground_attack._ground_normal.x) > 0.1, "rock orientation follows a sloped ground normal")
	var close_attack := _start_attack(user, EARTH_ATTACK_3, Vector3(0.0, 1.0, -0.5))
	var close_rock := close_attack._rocks[0].node as Node3D
	var horizontal_distance := Vector2(close_rock.global_position.x - user.global_position.x, close_rock.global_position.z - user.global_position.z).length()
	_check(horizontal_distance >= EARTH_ATTACK_3.minimum_target_distance + 0.7, "nearby aim is moved outward to keep rocks clear of the player")
	close_attack._physics_process(EARTH_ATTACK_3.startup_seconds + 0.01)
	_check(user_health.current_health == 100.0, "Earth impact excludes the player from damage")

	var off_ground_user := Node3D.new()
	off_ground_user.position = Vector3(40.0, 0.0, 0.0)
	add_child(off_ground_user)
	var invalid_executor := EARTH_ATTACK_1.executor_scene.instantiate() as EarthEruptionExecutor
	off_ground_user.add_child(invalid_executor)
	invalid_executor.setup(off_ground_user, EARTH_ATTACK_1)
	var invalid_aim := _aim_at(off_ground_user, Vector3(40.0, 1.0, -3.0))
	var effect_count_before := _count_effect_roots()
	_check(not invalid_executor.activate(invalid_aim), "eruption rejects aim locations with no ground")
	_check(_count_effect_roots() == effect_count_before, "invalid ground creates no floating rock effect")
	invalid_executor.free()

	await _check_earth_combo()
	_check(_failures == 0, "all Earth eruption checks pass")
	if _failures == 0:
		print("Earth eruption checks passed: valid and raised ground, invalid-ground rejection, rock count/rise, damage, wall occlusion, and combo timing/order.")
	get_tree().quit(0 if _failures == 0 else 1)

func _start_attack(user: Node3D, attack: EarthAttackDefinition, target_point: Vector3) -> EarthEruptionExecutor:
	var executor := attack.executor_scene.instantiate() as EarthEruptionExecutor
	user.add_child(executor)
	executor.setup(user, attack)
	_check(executor.activate(_aim_at(user, target_point)), "%s activates on valid ground" % attack.display_name)
	return executor

func _aim_at(user: Node3D, target_point: Vector3) -> AimContext:
	var origin := user.global_position + Vector3.UP
	var aim := AimContext.new(origin, target_point - origin)
	aim.target_position = target_point
	aim.has_target_position = true
	return aim

func _make_target(target_name: String, position: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = target_name
	body.position = position
	body.collision_layer = 1
	body.collision_mask = 1
	add_child(body)
	var shape := SphereShape3D.new()
	shape.radius = 0.48
	var collision := CollisionShape3D.new()
	collision.position.y = 0.9
	collision.shape = shape
	body.add_child(collision)
	var health := HealthComponent.new()
	health.name = "HealthComponent"
	health.maximum_health = 100.0
	body.add_child(health)
	return body

func _add_ground(position: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = position
	body.collision_layer = 1
	add_child(body)
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.position.y = -size.y * 0.5
	collision.shape = shape
	body.add_child(collision)
	return body

func _add_wall(position: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = position
	body.collision_layer = 1
	add_child(body)
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.8, 2.4, 0.25)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)

func _add_slope(position: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = position
	body.rotation.z = deg_to_rad(20.0)
	body.collision_layer = 1
	add_child(body)
	var shape := BoxShape3D.new()
	shape.size = Vector3(4.0, 1.0, 4.0)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)

func _add_self_collision(user: Node3D) -> void:
	var body := StaticBody3D.new()
	body.position.y = 0.9
	body.collision_layer = 1
	user.add_child(body)
	var shape := SphereShape3D.new()
	shape.radius = 0.45
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)

func _health(target: StaticBody3D) -> float:
	return (target.get_node("HealthComponent") as HealthComponent).current_health

func _count_effect_roots() -> int:
	var count := 0
	for child in get_children():
		if child.name == "EarthEruptionEffect":
			count += 1
	return count

func _check_earth_combo() -> void:
	var player := PLAYER_SCENE.instantiate() as Node3D
	player.position = Vector3(-8.0, 0.05, 8.0)
	add_child(player)
	await get_tree().process_frame
	var player_input := player.get_node("PlayerInput") as PlayerInput
	player_input._select_element(2)
	var combo := player.get_node("BasicAttackComboController") as BasicAttackComboController
	combo.attack_started.connect(_on_combo_attack_started)
	_check(combo.request_attack(), "Earth combo stage 1 starts")
	_check(not combo.request_attack(), "Earth attacks do not overlap early in recovery")
	var first_duration := combo.combo_definition.duration_for(0)
	await get_tree().create_timer(first_duration - combo.combo_definition.input_buffer_seconds + 0.02).timeout
	_check(combo.request_attack(), "Earth accepts input inside the late buffer window")
	await get_tree().create_timer(combo.combo_definition.input_buffer_seconds + 0.04).timeout
	await get_tree().create_timer(combo.combo_definition.duration_for(1) + 0.03).timeout
	_check(combo.request_attack(), "Earth combo stage 3 starts after stage 2 recovery")
	await get_tree().create_timer(combo.combo_definition.duration_for(2) + 0.03).timeout
	_check(_combo_stages == [1, 2, 3], "Earth combo triggers all three attacks in order")
	_check(combo.get_next_combo_index() == 0, "Earth combo resets after Ground Shatter")

func _on_combo_attack_started(combo_index: int, _attack: AbilityDefinition) -> void:
	_combo_stages.append(combo_index)

func _check(condition: bool, description: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("Earth eruption check failed: %s" % description)
