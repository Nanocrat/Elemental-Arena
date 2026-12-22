extends Node3D
## Headless checks for remembered presses and the cancel rules: a press that comes a moment too early still goes
## off, a dodge cuts a blow that hasn't landed (and the combo picks up from it), other abilities let the blow land
## first, and escapes cut in at once.

const PLAYER_SCENE: PackedScene = preload("res://scenes/actors/player/player.tscn")
const RIVAL_SCENE: PackedScene = preload("res://scenes/actors/enemies/ai_fighter.tscn")
const FIRE: int = 0
const STEEL: int = 6

var _failures: int = 0
var _player: CharacterMovement
var _rival: CharacterMovement
var _input: PlayerInput
var _abilities: AbilityController
var _combo: BasicAttackComboController
var _started: Array[StringName] = []

func _ready() -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	body.position.y = -0.5
	MatchSettings.quick_cast = true
	_player = PLAYER_SCENE.instantiate() as CharacterMovement
	_player.position = Vector3(0, 0.05, 0)
	add_child(_player)
	_rival = RIVAL_SCENE.instantiate() as CharacterMovement
	_rival.position = Vector3(0, 0.05, -2.0)
	add_child(_rival)
	(_rival.get_node("AIFighterBrain") as AIFighterBrain).active = false
	_input = _player.get_node("PlayerInput") as PlayerInput
	_abilities = _player.get_node("AbilityController") as AbilityController
	_combo = _player.get_node("BasicAttackComboController") as BasicAttackComboController
	_abilities.ability_started.connect(func(ability: AbilityDefinition) -> void: _started.append(ability.ability_id))
	_run.call_deferred()

func _run() -> void:
	await _test_memory()
	await _test_cancels()
	await _test_edges()
	if _failures == 0:
		print("Responsiveness tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _test_memory() -> void:
	_input.select_element(FIRE)
	await _seconds(0.3)
	_abilities.set_cooldown(&"e", 0.1)
	_tap("ability_e")
	_check(not _started.has(&"e"), "an ability still on cooldown doesn't fire at once")
	await _seconds(0.2)
	_check(_started.has(&"e"), "but pressed 0.1 s early it goes off by itself")
	await _reset()
	_abilities.set_cooldown(&"e", 1.0)
	_tap("ability_e")
	await _seconds(1.2)
	_check(not _started.has(&"e"), "a press a full second early is not kept")
	await _reset()
	_player.apply_knockback(Vector3(2.0, 0.0, 0.0), 0.1)
	_check(_player.is_staggered(), "(staggered)")
	_tap("ability_f")
	await _seconds(0.2)
	_check(_started.has(&"f"), "a press during the last moment of a stagger goes off after it")
	await _reset()
	# Dodge a moment before it recharges.
	_player.dodge()
	await _seconds(_player.get_dodge_cooldown_total() - 0.08)
	var dodges := [0]
	_player.dodged.connect(func(_style: StringName) -> void: dodges[0] += 1)
	_tap("dodge")
	_check(dodges[0] == 0, "(dodge not back yet)")
	await _seconds(0.2)
	_check(dodges[0] == 1, "a dodge pressed just before it is back still happens")
	await _reset()

func _test_cancels() -> void:
	for element: int in [FIRE, STEEL]:
		var name := MatchSettings.ELEMENT_NAMES[element]
		_input.select_element(element)
		await _reset()
		var health := HealthComponent.find_on(_rival)
		var before := health.current_health
		_check(_combo.request_attack() and _combo.is_winding_up(), "%s: an attack starts with a wind-up" % name)
		_player.set_move_direction(Vector3.BACK)
		_player.dodge()
		_check(not _combo.is_winding_up(), "%s: a dodge cuts it" % name)
		_check(_combo.get_next_combo_index() == 0, "%s: and the combo picks up from the same blow" % name)
		_check(_player._swing_left <= 0.0 and _player._carry_left <= 0.0, "%s: no slow or step left over from it" % name)
		await _seconds(0.8)
		_check(is_equal_approx(health.current_health, before), "%s: the blow it cut never lands" % name)
		await _reset()
		# An ability pressed in the wind-up waits a moment for the blow, then goes off.
		_combo.request_attack()
		_tap("special_ability")
		var id := &"q"
		_check(not _started.has(id), "%s: an ability pressed in the wind-up lets the blow go first" % name)
		await _seconds(0.25)
		_check(_started.has(id), "%s: then follows within a quarter second" % name)
		await _reset()
		_combo.request_attack()
		_tap("ability_e")
		await _frames(1)
		_check(_started.has(&"e") and not _combo.is_winding_up(), "%s: an escape cuts in at once" % name)
		await _reset()

## Found in review: a click followed by a dodge, a cut on the very tick of the strike, a tap in the air.
func _test_edges() -> void:
	_input.select_element(FIRE)
	await _reset()
	_combo.request_attack()
	_combo.advance_time(0.35)
	_check(_combo.request_attack(), "(a second click is buffered)")
	var swings := [0]
	_combo.attack_started.connect(func(_index: int, _attack: AbilityDefinition) -> void: swings[0] += 1)
	_player.dodge()
	await _seconds(0.6)
	_check(swings[0] == 0, "a dodge drops the buffered click: no swing starts mid-roll")
	await _reset()
	_abilities.vent_heat()
	var heat := _abilities.heat
	_combo.request_attack()
	_player.dodge()
	_check(_abilities.heat <= heat + 0.5, "a fireball that never left costs no heat")
	await _reset()
	# The strike comes due in the tick right after the cut.
	_combo.request_attack()
	var shot := _abilities._active_executors[_combo.combo_definition.attacks[0].ability_id] as ProjectileAbilityExecutor
	shot._release_left = 0.0
	_player.dodge()
	await _frames(2)
	_check(get_tree().get_nodes_in_group(ElementalProjectile.GROUP).is_empty(), "a blow cut on its last tick stays cut")
	_input.select_element(STEEL)
	await _reset()
	_player.global_position.y = 4.0
	await _frames(2)
	_abilities.set_cooldown(&"steel_air_strike", 0.08)
	for pressed: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		_combo._unhandled_input(click)
	await _seconds(0.3)
	_check(_started.has(&"steel_air_strike"), "a tap in the air a moment early still strikes")
	await _seconds(0.5)
	_check(not _abilities._active_executors.has(&"steel_air_strike"), "and as a tap: it doesn't charge by itself")

func _reset() -> void:
	_player.set_move_direction(Vector3.ZERO)
	await _seconds(1.6)
	for id: StringName in [&"q", &"e", &"r", &"f", &"c", &"rmb"]:
		_abilities.cancel_ability(id)
		_abilities.set_cooldown(id, 0.0)
	_abilities.vent_heat()
	_player.velocity = Vector3.ZERO
	_player.global_position = Vector3(0, 0.05, 0)
	_rival.velocity = Vector3.ZERO
	_rival.global_position = Vector3(0, 0.05, -2.0)
	_player.rotation.y = 0.0
	_started.clear()
	await _frames(3)

func _tap(action: String) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		_input._unhandled_input(event)

func _frames(count: int) -> void:
	for frame in count:
		await get_tree().physics_frame
		await get_tree().process_frame

func _seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

func _check(condition: bool, label: String) -> void:
	if condition:
		print("ok   ", label)
	else:
		_failures += 1
		print("FAIL ", label)
