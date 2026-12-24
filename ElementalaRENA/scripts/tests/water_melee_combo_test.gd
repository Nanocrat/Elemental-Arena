extends Node3D

const WATER_ATTACK_1: WaterWhipDefinition = preload("res://resources/abilities/water/water_basic_attack_1.tres")
const WATER_ATTACK_2: WaterWhipDefinition = preload("res://resources/abilities/water/water_basic_attack_2.tres")
const WATER_ATTACK_3: WaterWhipDefinition = preload("res://resources/abilities/water/water_basic_attack_3.tres")
const PLAYER_SCENE: PackedScene = preload("res://scenes/actors/player/player.tscn")
const STEP: float = 1.0 / 60.0

var _failures: int = 0
var _started_indices: Array[int] = []

func _ready() -> void:
	RetiredKits.use()
	_run_tests.call_deferred()

func _run_tests() -> void:
	var user := Node3D.new()
	user.name = "WhipTestUser"
	add_child(user)
	var reach_target := _make_target("ReachTarget", Vector3(0.0, 0.0, -5.0))
	var side_target := _make_target("SideTarget", Vector3(3.5, 0.0, -2.0))
	var rear_target := _make_target("RearTarget", Vector3(0.0, 0.0, 1.5))
	var far_target := _make_target("FarTarget", Vector3(0.0, 0.0, -8.6))
	await get_tree().physics_frame

	# 1: Whip Crack lashes straight out and reaches well past old melee range.
	var crack := _start_attack(user, WATER_ATTACK_1)
	_advance(crack, WATER_ATTACK_1.windup_seconds * 0.8)
	_check(_health(reach_target) == 100.0, "Whip Crack does not hit while the water is still gathering")
	_advance(crack, WATER_ATTACK_1.strike_seconds + WATER_ATTACK_1.hold_seconds)
	_check(_health(reach_target) == 100.0 - WATER_ATTACK_1.melee_damage, "Whip Crack hits a target 5 m away exactly once")
	_check(_health(side_target) == 100.0, "Whip Crack is a narrow lash and misses targets off to the side")
	_check(_health(rear_target) == 100.0, "Whip Crack never hits behind the bender")
	_check(_health(far_target) == 100.0, "Whip Crack stops at its length")
	_advance(crack, WATER_ATTACK_1.retract_seconds + 0.05)
	_check(crack.is_queued_for_deletion(), "Whip Crack finishes once the whip is pulled back")

	# 2: Backhand Sweep swings across the front and catches a target off to the side.
	_reset(side_target)
	_reset(reach_target)
	var sweep := _start_attack(user, WATER_ATTACK_2)
	_advance(sweep, WATER_ATTACK_2.windup_seconds + WATER_ATTACK_2.strike_seconds + 0.02)
	_check(_health(side_target) == 100.0 - WATER_ATTACK_2.melee_damage, "Backhand Sweep catches a target 60 degrees off to the side")
	_check(_health(rear_target) == 100.0, "Backhand Sweep doesn't reach behind the bender")
	_advance(sweep, 1.0)

	# 3: Tidal Crash slams down in front and splashes everything near the impact.
	var slam_target := _make_target("SlamTarget", Vector3(0.6, 0.0, -6.6))
	await get_tree().physics_frame
	var slam := _start_attack(user, WATER_ATTACK_3)
	_advance(slam, float(slam.get("_windup")) + WATER_ATTACK_3.strike_seconds * 0.5)  # windup is synced to the clip's strike frame
	_check(_health(slam_target) == 100.0, "Tidal Crash doesn't hurt before the whip lands")
	_advance(slam, WATER_ATTACK_3.strike_seconds * 0.5 + 0.02)
	_check(_health(slam_target) == 100.0 - WATER_ATTACK_3.melee_damage, "Tidal Crash damages a target near where it lands")
	_advance(slam, 1.0)
	_check(slam.is_queued_for_deletion(), "Tidal Crash finishes")

	await _check_water_combo_sequence()
	var water_missing: Array[String] = []
	for name: StringName in [&"whip_spray", &"splash_hit", &"tidal_crash"]:
		if int(FlipbookFx.play_counts.get(name, 0)) == 0:
			water_missing.append(String(name))
	_check(water_missing.is_empty(), "the whips throw drawn spray and splash on hits (missing: %s)" % ", ".join(water_missing))
	_check(_failures == 0, "all Water whip combo checks pass")
	if _failures == 0:
		print("Water whip checks passed: wind-up, reach, narrow crack, sweeping arc, slam splash, single hits, and combo order.")
	get_tree().quit(0 if _failures == 0 else 1)

func _start_attack(user: Node3D, attack: WaterWhipDefinition) -> WaterWhipExecutor:
	var executor := attack.executor_scene.instantiate() as WaterWhipExecutor
	user.add_child(executor)
	executor.set_physics_process(false)
	executor.setup(user, attack)
	var aim := AimContext.new(user.global_position + Vector3.UP, Vector3.FORWARD)
	_check(executor.activate(aim), "%s activates" % attack.display_name)
	return executor

func _advance(executor: WaterWhipExecutor, seconds: float) -> void:
	var left := seconds
	while left > 0.0 and not executor.is_queued_for_deletion():
		executor.advance(minf(STEP, left))
		left -= STEP

func _reset(target: StaticBody3D) -> void:
	var health := target.get_node("HealthComponent") as HealthComponent
	health.current_health = health.maximum_health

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
	_check(combo.get_next_combo_index() == 0, "Water combo resets after Tidal Crash")

func _on_attack_started(combo_index: int, _attack: AbilityDefinition) -> void:
	_started_indices.append(combo_index)

func _check(condition: bool, description: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("Water melee check failed: %s" % description)
