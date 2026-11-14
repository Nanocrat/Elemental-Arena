extends Node3D

const WATER_ATTACK_1: MeleeAttackDefinition = preload("res://resources/abilities/water_basic_attack_1.tres")
const WATER_ATTACK_2: MeleeAttackDefinition = preload("res://resources/abilities/water_basic_attack_2.tres")
const WATER_ATTACK_3: MeleeAttackDefinition = preload("res://resources/abilities/water_basic_attack_3.tres")
const PLAYER_SCENE: PackedScene = preload("res://scenes/actors/player/player.tscn")

var _failures: int = 0
var _started_indices: Array[int] = []

func _ready() -> void:
	_run_tests.call_deferred()

func _run_tests() -> void:
	var user := Node3D.new()
	user.name = "MeleeTestUser"
	add_child(user)
	var center_target := _make_target("CenterTarget", Vector3(0.0, 0.0, -2.5))
	var side_target := _make_target("SideTarget", Vector3(1.7, 0.0, -2.1))
	var rear_target := _make_target("RearTarget", Vector3(0.0, 0.0, 1.2))
	var far_target := _make_target("FarTarget", Vector3(0.0, 0.0, -3.6))
	await get_tree().physics_frame

	var first_executor := _start_attack(user, WATER_ATTACK_1)
	first_executor._physics_process(WATER_ATTACK_1.startup_seconds * 0.5)
	_check(_health(center_target) == 100.0, "Water Whip does not hit before its active window")
	first_executor._physics_process(WATER_ATTACK_1.startup_seconds * 0.5 + 0.001)
	first_executor._sweep_hit_area()
	first_executor._sweep_hit_area()
	_check(_health(center_target) == 82.0, "Water Whip damages the forward target once")
	_check(_health(side_target) == 100.0, "narrow Water Whip misses targets outside its angle")
	_check(_health(rear_target) == 100.0, "Water Whip never hits behind the player")
	_check(_health(far_target) == 100.0, "Water Whip respects its configured range")
	first_executor._physics_process(WATER_ATTACK_1.active_seconds + 0.01)
	_check(first_executor.is_queued_for_deletion(), "Water Whip executor finishes after its active window")

	var second_executor := _start_attack(user, WATER_ATTACK_2)
	second_executor._physics_process(WATER_ATTACK_2.startup_seconds + 0.01)
	second_executor._sweep_hit_area()
	_check(_health(side_target) == 77.0, "Sweeping Slash reaches a lateral target in its wider angle")
	second_executor._physics_process(WATER_ATTACK_2.active_seconds + 0.01)

	var third_executor := _start_attack(user, WATER_ATTACK_3)
	third_executor._physics_process(WATER_ATTACK_3.startup_seconds + 0.01)
	third_executor._sweep_hit_area()
	_check(_health(far_target) == 64.0, "Heavy Water Lash reaches farther and deals its configured damage")
	third_executor._physics_process(WATER_ATTACK_3.active_seconds + 0.01)

	await _check_water_combo_sequence()
	_check(_failures == 0, "all Water melee combo checks pass")
	if _failures == 0:
		print("Water melee checks passed: active window, range, width, rear exclusion, per-attack damage cap, and combo order.")
	get_tree().quit(0 if _failures == 0 else 1)

func _start_attack(user: Node3D, attack: MeleeAttackDefinition) -> MeleeAbilityExecutor:
	var executor := attack.executor_scene.instantiate() as MeleeAbilityExecutor
	user.add_child(executor)
	executor.setup(user, attack)
	var aim := AimContext.new(user.global_position + Vector3.UP, Vector3.FORWARD)
	_check(executor.activate(aim), "%s activates" % attack.display_name)
	return executor

func _make_target(target_name: String, position: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = target_name
	body.position = position
	body.collision_layer = 1
	body.collision_mask = 1
	add_child(body)
	var shape := SphereShape3D.new()
	shape.radius = 0.28
	var collision := CollisionShape3D.new()
	collision.position.y = 1.0
	collision.shape = shape
	body.add_child(collision)
	var health := HealthComponent.new()
	health.name = "HealthComponent"
	health.maximum_health = 100.0
	body.add_child(health)
	return body

func _health(target: StaticBody3D) -> float:
	return (target.get_node("HealthComponent") as HealthComponent).current_health

func _check_water_combo_sequence() -> void:
	var player := PLAYER_SCENE.instantiate() as Node3D
	add_child(player)
	await get_tree().process_frame
	var player_input := player.get_node("PlayerInput") as PlayerInput
	player_input._select_element(1)
	var combo := player.get_node("BasicAttackComboController") as BasicAttackComboController
	combo.attack_started.connect(_on_attack_started)
	_check(combo.request_attack(), "Water combo stage 1 starts")
	_check(not combo.request_attack(), "Water cannot overlap attacks early in recovery")
	var first_duration := combo.combo_definition.duration_for(0)
	var buffer_window := combo.combo_definition.input_buffer_seconds
	await get_tree().create_timer(first_duration - buffer_window + 0.02).timeout
	_check(combo.request_attack(), "Water accepts input inside its late buffer window")
	await get_tree().create_timer(buffer_window + 0.04).timeout
	await get_tree().create_timer(combo.combo_definition.duration_for(1) + 0.03).timeout
	_check(combo.request_attack(), "Water combo stage 3 starts after stage 2 recovery")
	await get_tree().create_timer(combo.combo_definition.duration_for(2) + 0.03).timeout
	_check(_started_indices == [1, 2, 3], "Water combo triggers all three attacks in order")
	_check(combo.get_next_combo_index() == 0, "Water combo resets after Heavy Water Lash")

func _on_attack_started(combo_index: int, _attack: AbilityDefinition) -> void:
	_started_indices.append(combo_index)

func _check(condition: bool, description: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("Water melee check failed: %s" % description)
