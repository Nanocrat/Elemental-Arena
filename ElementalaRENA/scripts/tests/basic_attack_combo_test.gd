extends Node3D

const PLAYER_SCENE: PackedScene = preload("res://scenes/actors/player/player.tscn")

var _failures: int = 0
var _started_indices: Array[int] = []

func _ready() -> void:
	RetiredKits.use()
	_run_tests.call_deferred()

func _run_tests() -> void:
	var player := PLAYER_SCENE.instantiate() as Node3D
	add_child(player)
	await get_tree().process_frame
	var combo := player.get_node("BasicAttackComboController") as BasicAttackComboController
	combo.attack_started.connect(_on_attack_started)
	combo.set_process(false)  # time is advanced by hand below

	var left_click := InputEventMouseButton.new()
	left_click.button_index = MOUSE_BUTTON_LEFT
	left_click.pressed = true
	combo._unhandled_input(left_click)
	_check(combo.is_attack_active(), "left mouse click starts attack 1")
	var held_motion := InputEventMouseMotion.new()
	held_motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	combo._unhandled_input(held_motion)
	_check(_started_indices == [1], "holding the button does not trigger another attack")
	_check(not combo.request_attack(), "early click during recovery is rejected")
	_check(combo.get_next_combo_index() == 1, "first attack advances to attack 2")
	# Fire combo timings: 0.46 / 0.51 / 0.92 s (D22 cadence), 0.16 s input buffer.
	combo.advance_time(0.34)
	_check(combo.request_attack(), "click inside buffer window queues one attack")
	combo.advance_time(0.15)
	_check(combo.is_attack_active(), "buffered attack starts after recovery")
	_check(combo.get_next_combo_index() == 2, "second attack advances to attack 3")
	combo.advance_time(0.36)
	_check(combo.request_attack(), "third attack accepts a late buffered click")
	combo.advance_time(0.16)
	_check(combo.get_next_combo_index() == 0, "third attack resets combo index")
	# Attack 1's executor releases on its strike frame in real time; let it finish before attack 1 again.
	await get_tree().create_timer(0.4).timeout
	combo.advance_time(0.77)
	_check(combo.request_attack(), "third attack accepts a late buffered click")
	combo.advance_time(0.16)
	_check(_started_indices == [1, 2, 3, 1], "combo attacks occur in order and buffered click starts the next chain")

	await get_tree().create_timer(0.4).timeout
	combo.advance_time(1.0)
	_check(combo.request_attack(), "long wait permits a new combo")
	_check(_started_indices.back() == 1, "long wait resets progression to attack 1")
	_check(_failures == 0, "all basic attack combo checks pass")
	if _failures == 0:
		print("Basic attack combo checks passed: order, buffering, recovery lockout, third-hit reset, and timeout reset.")
	get_tree().quit(0 if _failures == 0 else 1)

func _on_attack_started(combo_index: int, _attack: AbilityDefinition) -> void:
	_started_indices.append(combo_index)

func _check(condition: bool, description: String) -> void:
	if condition:
		return
	_failures += 1
	push_error("Basic attack combo check failed: %s" % description)
