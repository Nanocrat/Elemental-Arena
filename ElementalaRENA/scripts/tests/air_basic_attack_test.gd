extends Node3D

const PLAYER_SCENE: PackedScene = preload("res://scenes/actors/player/player.tscn")
const AIR_COMBO: BasicAttackComboDefinition = preload("res://resources/abilities/air/air_basic_combo.tres")
const AIR_ATTACK_1: AbilityDefinition = preload("res://resources/abilities/air/air_basic_attack_1.tres")
const AIR_ATTACK_2: AbilityDefinition = preload("res://resources/abilities/air/air_basic_attack_2.tres")
const AIR_ATTACK_3: AbilityDefinition = preload("res://resources/abilities/air/air_basic_attack_3.tres")

var _failures: int = 0
var _started_indices: Array[int] = []

func _ready() -> void:
	RetiredKits.use()
	_run_tests.call_deferred()

func _run_tests() -> void:
	_add_ground(Vector3.ZERO, Vector3(30.0, 1.0, 30.0))
	var player := PLAYER_SCENE.instantiate() as Node3D
	player.position = Vector3(0.0, 0.05, 0.0)
	add_child(player)
	await get_tree().process_frame

	var player_input := player.get_node("PlayerInput") as PlayerInput
	var combo := player.get_node("BasicAttackComboController") as BasicAttackComboController
	var ability_controller := player.get_node("AbilityController") as AbilityController
	combo.attack_started.connect(_on_attack_started)

	# 1. Verify element selection for Air
	player_input._select_element(3)
	_check(ability_controller.get_element() != null and ability_controller.get_element().element_id == &"air", "selecting Air sets active element to air")
	_check(combo.combo_definition != null and combo.combo_definition.element_id == &"air", "selecting Air assigns air_basic_combo to combo controller")
	_check(combo.combo_definition.attacks.size() == 3, "air basic combo contains exactly three attacks")
	_check(combo.combo_definition.attacks[0] == AIR_ATTACK_1, "first attack is air_basic_attack_1")
	_check(combo.combo_definition.attacks[1] == AIR_ATTACK_2, "second attack is air_basic_attack_2")
	_check(combo.combo_definition.attacks[2] == AIR_ATTACK_3, "third attack is air_basic_attack_3")

	# 2. Verify projectile properties and tuning
	_check(AIR_ATTACK_1.projectile_damage == 5.0, "air attack 1 has 5 damage")
	_check(AIR_ATTACK_2.projectile_damage == 5.5, "air attack 2 has 5.5 damage")
	_check(AIR_ATTACK_3.projectile_damage == 7.5, "air attack 3 has 7.5 damage")
	_check(AIR_ATTACK_1.projectile_speed == 48.0, "air attack 1 has fast 48 speed")
	_check(AIR_ATTACK_2.projectile_speed == 45.0, "air attack 2 has 45 speed")
	_check(AIR_ATTACK_3.projectile_speed == 42.0, "air attack 3 has 42 speed")

	# 3. Verify single-click execution, recovery lockout, and late buffering
	_check(combo.request_attack(), "air combo attack 1 starts on single click")
	_check(_started_indices == [1], "exactly one attack started")
	_check(not combo.request_attack(), "early click in recovery is rejected")
	_check(combo.get_next_combo_index() == 1, "next combo index advanced to 1")

	var dur_1 := combo.combo_definition.duration_for(0)
	var buf_window := combo.combo_definition.input_buffer_seconds
	await get_tree().create_timer(dur_1 - buf_window + 0.02).timeout
	_check(combo.request_attack(), "click inside late buffer window is accepted")
	await get_tree().create_timer(buf_window + 0.04).timeout
	_check(_started_indices == [1, 2], "buffered attack 2 starts after stage 1 recovery")
	_check(combo.get_next_combo_index() == 2, "next combo index advanced to 2")

	var dur_2 := combo.combo_definition.duration_for(1)
	await get_tree().create_timer(dur_2 - buf_window + 0.02).timeout
	_check(combo.request_attack(), "stage 3 click inside late buffer window is accepted")
	await get_tree().create_timer(buf_window + 0.04).timeout
	_check(_started_indices == [1, 2, 3], "buffered stage 3 finisher starts after stage 2 recovery")
	_check(combo.get_next_combo_index() == 0, "combo index resets to 0 after stage 3 finisher")

	var dur_3 := combo.combo_definition.duration_for(2)
	await get_tree().create_timer(dur_3 + 0.05).timeout

	# 4. Verify timeout reset
	combo.advance_time(combo.combo_definition.combo_reset_seconds + 0.1)
	_check(combo.get_next_combo_index() == 0, "combo resets to stage 1 after timeout")

	# 5. Verify element switching resets combo progression
	_check(combo.request_attack(), "start air combo stage 1")
	_check(combo.get_next_combo_index() == 1, "combo index advanced to 1")
	player_input._select_element(0) # Switch to Fire
	_check(combo.combo_definition.element_id == &"fire", "switched to fire")
	_check(combo.get_next_combo_index() == 0, "switching to fire resets combo index to 0")
	player_input._select_element(3) # Switch back to Air
	_check(combo.combo_definition.element_id == &"air", "switched back to air")
	_check(combo.get_next_combo_index() == 0, "switching back to air resets combo index to 0")

	# 6. Verify projectile damage pipeline against a target
	await get_tree().create_timer(0.5).timeout  # earlier attacks release on their strike frames in real time
	var target := _make_target("AirTarget", Vector3(0.0, 0.0, -4.0))
	await get_tree().physics_frame

	# Direct aim at target
	var aim := AimContext.new(player.global_position + Vector3.UP * 1.25, Vector3(0.0, 0.0, -1.0))
	aim.target_position = target.global_position + Vector3.UP * 1.0
	aim.has_target_position = true

	# Test attack 1 damage
	_execute_attack(player, AIR_ATTACK_1, aim)
	for frame in range(50):  # the kick releases on its strike frame (impact_seconds), then flies
		await get_tree().physics_frame
	_check(is_equal_approx(_health(target), 95.0), "Air attack 1 deals 5 damage (100 -> 95 HP)")

	# Test attack 2 damage
	_execute_attack(player, AIR_ATTACK_2, aim)
	for frame in range(50):  # the kick releases on its strike frame (impact_seconds), then flies
		await get_tree().physics_frame
	_check(is_equal_approx(_health(target), 89.5), "Air attack 2 deals 5.5 damage (95 -> 89.5 HP)")

	# Test attack 3 damage
	_execute_attack(player, AIR_ATTACK_3, aim)
	for frame in range(50):  # the kick releases on its strike frame (impact_seconds), then flies
		await get_tree().physics_frame
	_check(is_equal_approx(_health(target), 82.0), "Air attack 3 deals 7.5 damage (89.5 -> 82 HP)")

	_check(_failures == 0, "all Air basic attack combo checks pass")
	if _failures == 0:
		print("Air basic attack combo checks passed: element selection, 3-stage sequencing, buffering, element switch reset, projectile tuning, and damage pipeline.")
	get_tree().quit(0 if _failures == 0 else 1)

func _add_ground(pos: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 1
	add_child(body)
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.position.y = -size.y * 0.5
	collision.shape = shape
	body.add_child(collision)
	return body

func _execute_attack(player: Node3D, attack: AbilityDefinition, aim: AimContext) -> void:
	var ability_controller := player.get_node("AbilityController") as AbilityController
	ability_controller.begin_ability(attack.ability_id, aim)

func _make_target(target_name: String, position: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = target_name
	body.position = position
	body.collision_layer = 1
	body.collision_mask = 1
	add_child(body)
	var shape := SphereShape3D.new()
	shape.radius = 0.5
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

func _on_attack_started(combo_index: int, _attack: AbilityDefinition) -> void:
	_started_indices.append(combo_index)

func _check(condition: bool, description: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("Air basic attack combo check failed: %s" % description)
