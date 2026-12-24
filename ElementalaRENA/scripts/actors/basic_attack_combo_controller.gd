class_name BasicAttackComboController
extends Node
## Input and timing driver shared by element-specific basic attack definitions.

signal attack_started(combo_index: int, attack: AbilityDefinition)
signal attack_rejected(reason: StringName)
## A blow was dropped before it landed (online: the owner tells the puppets, which never decide it themselves).
signal wind_up_cut(ability_id: StringName)

@export var combo_definition: BasicAttackComboDefinition
@export var ability_controller_path: NodePath = NodePath("../AbilityController")
@export var aim_provider_path: NodePath = NodePath("../AimProvider")
## Disable on AI fighters so the player's mouse clicks don't trigger their combos.
@export var listen_for_player_input: bool = true

var ability_controller: AbilityController
var aim_provider: AimProvider
var _next_index: int = 0
var _active: bool = false
var _remaining: float = 0.0
var _time_since_last_attack: float = INF
var _buffered: bool = false
## A click that came too early to buffer keeps trying this long (seconds), so it isn't lost.
const PRESS_MEMORY: float = 0.42
## After a dodge cuts an attack short, the next one can start this soon: as the dodge ends.
const DODGE_RECOVERY: float = 0.3
var _press_left: float = 0.0
var _press_released: bool = false
var _movement: CharacterMovement
## Buffs (Overcharge) make attacks recover faster.
var speed_scale: float = 1.0

func _ready() -> void:
	ability_controller = get_node_or_null(ability_controller_path) as AbilityController
	aim_provider = get_node_or_null(aim_provider_path) as AimProvider
	# Cancel rules, for players and AI alike: a dodge cuts any part of an attack; another ability takes over from it.
	# What hasn't landed yet never does.
	_movement = get_parent() as CharacterMovement
	if _movement != null:
		_movement.dodged.connect(func(_style: StringName) -> void:
			cut_wind_up()
			_remaining = minf(_remaining, DODGE_RECOVERY)
			_since_dodge = 0.0
			_press_left = 0.0
			_buffered = false
			_holding = false
			_movement.end_swing())
	if ability_controller != null:
		ability_controller.ability_started.connect(func(ability: AbilityDefinition) -> void:
			if combo_definition != null and not combo_definition.all_attacks().has(ability):
				cut_wind_up())

func _unhandled_input(event: InputEvent) -> void:
	if listen_for_player_input and event.is_action_pressed("basic_attack"):
		if _pressed:
			return   # a trigger reports every small movement as another press
		_pressed = true
		_holding = true
		_held_for = 0.0
		if not request_attack():
			_press_left = PRESS_MEMORY
			_press_released = false
	elif listen_for_player_input and event.is_action_released("basic_attack"):
		_pressed = false
		release_attack()

## Letting go of the click fires a held air attack (Steel's Sky Cleave).
func release_attack() -> void:
	_press_released = true
	_holding = false
	var held := combo_definition.air_charge_attack if combo_definition != null else null
	if held != null and ability_controller != null and aim_provider != null:
		ability_controller.release_ability(held.ability_id, aim_provider.get_aim_context())

func _process(delta: float) -> void:
	advance_time(delta)
	if _holding:
		_held_for += delta
		if _held_for >= HOLD_TO_HEAVY and (request_heavy() or _held_for > HOLD_GIVE_UP):
			_holding = false
			_press_left = 0.0
	if _press_left > 0.0:
		_press_left -= delta
		if request_attack():
			_press_left = 0.0
			if _press_released:
				release_attack()

# --- Heavies, the Final Stroke and returned shots (D88) ----------------------------------

## Holding the attack button this long turns the blow into a heavy one.
const HOLD_TO_HEAVY: float = 0.19
## A hold that hasn't found its moment by now is just a long click.
const HOLD_GIVE_UP: float = 0.9
var _holding: bool = false
var _pressed: bool = false
var _held_for: float = 0.0
## Basic attacks started in the current string: the second one on turns a hold into the launcher.
var _string: int = 0
var _hold_off_left: float = 0.0

## No attacks for `seconds` (a catch's recovery); 0 frees the fighter at once.
func hold_off(seconds: float) -> void:
	_hold_off_left = seconds
	if seconds <= 0.0:
		_active = false
		_remaining = 0.0

## The heavy the current moment calls for: falling slam in the air, launcher in a string, else the crushing blow.
func heavy_for_now() -> StringName:
	var body := get_parent() as CharacterMovement
	if body != null and not body.is_grounded():
		return DuelMoveset.FALL
	return DuelMoveset.RISE if _string >= 2 else DuelMoveset.HEAVY

## Turns the attack into a heavy: a light blow still winding up makes way, a landed one is cut short.
func request_heavy(kind: StringName = &"") -> bool:
	if ability_controller == null or aim_provider == null or _hold_off_left > 0.0:
		return false
	if kind.is_empty():
		kind = heavy_for_now()
	var move := ability_controller.get_ability(kind) as DuelStrikeDefinition
	if move == null or _is_heavy_running() or not ability_controller.get_refusal(kind).is_empty():
		return false
	cut_wind_up()
	return _start_duel_move(move, aim_provider.get_aim_context())

func _is_heavy_running() -> bool:
	return DuelMoveset.IDS.any(func(id: StringName) -> bool: return ability_controller.is_active(id))

func _start_duel_move(move: AbilityDefinition, aim: AimContext) -> bool:
	if not ability_controller.begin_ability(move.ability_id, aim):
		return false
	_active = true
	_buffered = false
	_holding = false
	_remaining = 0.4
	if move is DuelStrikeDefinition:
		_remaining = (move as DuelStrikeDefinition).duration
	elif move is TechniqueDefinition:
		_remaining = (move as TechniqueDefinition).duration
	_time_since_last_attack = 0.0
	_next_index = 0
	_string = 0
	return true

## What a press does before it is a basic attack: finish a broken enemy, or throw a caught shot back.
func _try_duel_press() -> bool:
	var duel := Duelist.of(get_parent())
	if duel == null or ability_controller == null or aim_provider == null or _is_heavy_running():
		return false
	if duel.can_answer():
		var answer := ability_controller.get_ability(DuelMoveset.ANSWER)
		if ability_controller.get_refusal(DuelMoveset.ANSWER).is_empty():
			cut_wind_up()
			var whom := duel.take_answer()
			var there := AimContext.new(duel.fighter.global_position + Vector3.UP, (whom.global_position - duel.fighter.global_position).normalized())
			there.target_position = whom.global_position
			there.has_target_position = true
			there.hit_node = whom
			return _start_duel_move(answer, there)
	if duel.is_holding():
		var back := ability_controller.get_ability(DuelMoveset.RETURN)
		return back != null and _start_duel_move(back, aim_provider.get_aim_context())
	var finish := ability_controller.get_ability(DuelMoveset.FINISHER)
	var victim := duel.find_finishable() if finish != null else null
	if victim == null or not duel.fighter.is_grounded():
		return false
	cut_wind_up()
	var from := duel.fighter.global_position
	var aim := AimContext.new(from + Vector3.UP, (victim.global_position - from).normalized())
	aim.target_position = victim.global_position
	aim.has_target_position = true
	aim.hit_node = victim
	return _start_duel_move(finish, aim)

## A parried shot goes straight back (Duelist.on_caught); a click still does it if this moment refused.
func throw_back() -> void:
	var back := ability_controller.get_ability(DuelMoveset.RETURN) if ability_controller != null else null
	if back != null and aim_provider != null and not _is_heavy_running():
		_start_duel_move(back, aim_provider.get_aim_context())

## True while a basic attack has started but not landed or left the hand.
func is_winding_up() -> bool:
	if combo_definition == null or ability_controller == null:
		return false
	return combo_definition.all_attacks().any(func(attack: AbilityDefinition) -> bool:
		return attack != null and ability_controller.is_winding_up(attack.ability_id))

## Drops a blow that hasn't landed yet; the combo picks up from that same blow.
func cut_wind_up(stunned: bool = false) -> void:
	if combo_definition == null or ability_controller == null or (_movement != null and _movement.net_puppet):
		return
	for attack in combo_definition.all_attacks():
		if attack != null and ability_controller.is_winding_up(attack.ability_id):
			if stunned and attack is TechniqueDefinition and (attack as TechniqueDefinition).unbreakable:
				continue   # Steel's swings are slow, but nothing stops them
			ability_controller.cancel_ability(attack.ability_id)
			_next_index = maxi(combo_definition.attacks.find(attack), 0)
			ability_controller.cool_heat(attack.heat_cost)
			if _movement != null:
				_movement.end_swing()
			wind_up_cut.emit(attack.ability_id)

## A click this soon after a dodge starts is the dodge attack; a sprint this fast makes it the running one.
const DODGE_ATTACK_WINDOW: float = 0.7
const RUSH_SPEED: float = 8.0
var _since_dodge: float = INF

## The opener this moment calls for, or null for the string.
func opener_for_now() -> AbilityDefinition:
	if _movement == null or combo_definition == null:
		return null
	# A dodge along the ground, even one that hops (Air's).
	if combo_definition.dodge_attack != null and _since_dodge < DODGE_ATTACK_WINDOW and _movement.dash_style != &"air_dodge":
		return combo_definition.dodge_attack
	if is_air_fight():
		return combo_definition.air_string[_air_index % combo_definition.air_string.size()]
	if not _movement.is_grounded():
		return combo_definition.air_attack
	var pace := Vector2(_movement.velocity.x, _movement.velocity.z).length()
	if combo_definition.rush_attack != null and _movement.is_sprint_active() and pace > RUSH_SPEED and _next_index == 0:
		return combo_definition.rush_attack
	return null

## Where the air string is, and how near a launched enemy must be to fight them up there.
const AIR_REACH: float = 5.5
var _air_index: int = 0

## Off the ground, beside an enemy who has been launched.
func is_air_fight() -> bool:
	return combo_definition != null and not combo_definition.air_string.is_empty() and _movement != null and not _movement.is_grounded() and _air_target() != null

func _air_target() -> CharacterMovement:
	var nearest: CharacterMovement = null
	var least := AIR_REACH
	for node in _movement.get_tree().get_nodes_in_group(&"fighters"):
		var body := node as CharacterMovement
		if body == null or body == _movement or not body.is_launched() or body.is_grounded() or not DamageService.can_damage(_movement, HealthComponent.find_on(body)):
			continue
		var gap := body.global_position.distance_to(_movement.global_position)
		if gap < least:
			least = gap
			nearest = body
	return nearest

## Public to support deterministic timing checks and non-player input sources.
func advance_time(delta: float) -> void:
	if _time_since_last_attack < INF:
		_time_since_last_attack += delta
	_hold_off_left = maxf(_hold_off_left - delta, 0.0)
	_since_dodge += delta
	if _movement != null and _movement.is_grounded():
		_air_index = 0
	if _movement != null and not _movement.net_puppet and _movement.is_staggered() and (_active or _buffered):
		cut_wind_up(true)   # whoever lands first stops the other's blow (D95)
		_active = false
		_buffered = false
	if not _active:
		if _next_index > 0 and _time_since_last_attack > _combo_reset_time():
			_next_index = 0
		return
	_remaining -= delta
	if _remaining > 0.0:
		return
	_active = false
	if _buffered:
		_buffered = false
		_start_next_attack()

## Each accepted click starts at most one attack. A single late click can be buffered.
func request_attack() -> bool:
	if combo_definition == null or combo_definition.attacks.is_empty():
		attack_rejected.emit(&"missing_combo")
		return false
	if _hold_off_left > 0.0:
		return false
	if _try_duel_press():
		return true
	if _active:
		if _remaining <= combo_definition.input_buffer_seconds and not _buffered:
			_buffered = true
			return true
		return false
	if _next_index > 0 and _time_since_last_attack > _combo_reset_time():
		_next_index = 0
	var held := combo_definition.air_charge_attack if not is_air_fight() else null
	var body := get_parent() as CharacterMovement
	if held != null and body != null and ability_controller != null and aim_provider != null \
			and not body.is_on_floor():
		return ability_controller.begin_ability(held.ability_id, aim_provider.get_aim_context())
	return _start_next_attack()

func get_next_combo_index() -> int:
	return _next_index

func set_combo_definition(definition: BasicAttackComboDefinition) -> void:
	if combo_definition == definition:
		return
	combo_definition = definition
	_next_index = 0
	_time_since_last_attack = INF
	_buffered = false
	_press_left = 0.0

func is_attack_active() -> bool:
	return _active

func _start_next_attack() -> bool:
	if combo_definition == null or combo_definition.attacks.is_empty():
		return false
	if ability_controller == null or aim_provider == null:
		attack_rejected.emit(&"missing_combat_services")
		return false
	var current_element := ability_controller.get_element()
	if not combo_definition.element_id.is_empty() and (current_element == null or current_element.element_id != combo_definition.element_id):
		attack_rejected.emit(&"wrong_element")
		return false
	var index := clampi(_next_index, 0, combo_definition.attacks.size() - 1)
	var definition := combo_definition.attacks[index]
	var opener := opener_for_now()
	if opener != null:
		definition = opener
		_since_dodge = INF
	if definition == null:
		attack_rejected.emit(&"missing_attack")
		return false
	if ability_controller.is_melded():
		attack_rejected.emit(&"melded")
		return false
	# Soft aim assist (D45): nudge onto an enemy near the aim unless they're dodging.
	var aim := AutoAim.assist(get_parent() as Node3D, aim_provider.get_aim_context(), definition)
	var in_air := opener != null and combo_definition.air_string.has(opener)
	if in_air:
		var there := _air_target()
		aim = AimContext.new(_movement.global_position + Vector3.UP, (there.global_position - _movement.global_position).normalized())
		aim.target_position = there.global_position + Vector3.UP
		aim.has_target_position = true
		aim.hit_node = there
	if not _execute_attack(definition, aim):
		attack_rejected.emit(&"activation_failed")
		return false
	if in_air:
		_air_index = (_air_index + 1) % combo_definition.air_string.size()
		var duel := Duelist.of(_movement)
		if duel != null and aim.target_position.distance_to(_movement.global_position + Vector3.UP) > 1.9:
			duel.rush_to(aim.hit_node as CharacterMovement, 1.3)
	_active = true
	var seconds := (definition as TechniqueDefinition).duration if definition is TechniqueDefinition else combo_definition.duration_for(index)
	_remaining = seconds / maxf(speed_scale * _attack_slow_rate(), 0.1)
	# Whole-body swings face the target until they are over: turning to run mid-kick whips the leg round.
	var body := get_parent() as CharacterMovement
	if body != null and definition.cast_full_body:
		body.face_direction(aim.target_position - body.global_position if aim.has_target_position else aim.direction, _remaining + 0.05)
	_string = 1 if index == 0 and _time_since_last_attack > _combo_reset_time() else _string + 1
	_time_since_last_attack = 0.0
	# An opener stands in for the first blow; the string goes on from the second.
	if (opener == null or index == 0) and not in_air:
		_next_index = (index + 1) % combo_definition.attacks.size()
	attack_started.emit(index + 1, definition)
	return true

func _execute_attack(definition: AbilityDefinition, aim: AimContext) -> bool:
	return ability_controller.begin_ability(definition.ability_id, aim)

## Lightning's Static discharge slows the victim's basic attacks for a few seconds.
func _attack_slow_rate() -> float:
	var fighter := get_parent()
	if fighter != null and GameClock.now_msec() < int(fighter.get_meta(&"attack_slow_until", 0)):
		return StatusEffects.DISCHARGE_ATTACK_SLOW_RATE
	return 1.0

func _combo_reset_time() -> float:
	return combo_definition.combo_reset_seconds if combo_definition != null else 0.9
