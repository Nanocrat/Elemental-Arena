class_name AbilityController
extends Node
## Character capability API; player input and AI call this same interface.

signal ability_started(ability: AbilityDefinition)
signal ability_finished(ability: AbilityDefinition)
signal ability_rejected(ability: AbilityDefinition, reason: StringName)
signal heat_changed(heat: float, maximum: float, is_overheated: bool)
signal overheated
signal loadout_changed(element: ElementDefinition)
## Emitted with the aim of every successful cast and release (online play mirrors these).
signal ability_cast(ability_id: StringName, aim: AimContext)
signal ability_released(ability_id: StringName, aim: AimContext)
signal ultimate_charge_changed(charge: float, maximum: float)
## Pressed again while still active (e.g. detonating Ball Lightning); mirrored online.
signal ability_recast(ability_id: StringName, aim: AimContext)
signal ultimate_cast(ability: AbilityDefinition)
## An ability came straight out of a move that had just landed (the player's timing, not luck: see `fumble`).
signal linked(ability: AbilityDefinition)
## The next ability was pressed long before this one was done.
signal fumbled
## The stance changed (Steel's Forged Blade: &"sword"; empty = base kit). Slots now resolve to
## that form's variants, so the HUD refreshes its icons.
signal form_changed(form: StringName)

const ULTIMATE_ID: StringName = &"x"
## The ultimate thrown from the air is a move of its own (TechniqueDefinition.aerial, D93).
const AIR_ULTIMATE_ID: StringName = &"x_air"

static func is_ultimate(ability_id: StringName) -> bool:
	return ability_id == ULTIMATE_ID or ability_id == AIR_ULTIMATE_ID

## Meter gained per point of damage dealt / taken, and per second of fighting.
## Roster Design Philosophy (D22): about one ultimate per fighter, late in a 60-90 s round;
## landing more hits still gets it sooner. Calibrated with the pacing simulation: in a ~70 s
## round each fighter deals and takes ~150-280, so the meter fills around 55-65 s.
const ULTIMATE_PER_DAMAGE_DEALT: float = 0.2
const ULTIMATE_PER_DAMAGE_TAKEN: float = 0.15
const ULTIMATE_PER_SECOND: float = 0.5
const ULTIMATE_MAX: float = 100.0
var ultimate_charge: float = 0.0
## Temporary buffs (Overcharge) multiply how fast cooldowns recover.
var cooldown_rate_bonus: float = 1.0
## Charges left for multi-charge abilities (missing = full).
var _charges: Dictionary = {}

@export var loadout: AbilityLoadout:
	set(value):
		loadout = value
		if not form.is_empty():
			form = &""
			form_changed.emit(form)
		_apply_element_traits()
		loadout_changed.emit(get_element())
@export var user_path: NodePath = NodePath("..")

const ATTACK_FACING_SECONDS: float = 0.4

var _user: Node3D
## Remaining cooldown per ability slot, in "base" seconds; heat makes it drain faster.
var _cooldown_left: Dictionary = {}
var heat: float = 0.0
## Fire's Kindle buff: nothing he casts or lands adds heat while this is on.
var heat_free: bool = false
## The fighter's signature gauge (ElementDefinition "Signature Gauge"), 0-GAUGE_MAX.
const GAUGE_MAX: float = 100.0
var gauge: float = 0.0
var _temper_left: float = 0.0
var _overheat_left: float = 0.0
var _heat_idle: float = 0.0
## False during countdowns / after a knockout: every ability is rejected.
var enabled: bool = true
var _active_executors: Dictionary = {}
var _activating_ids: Dictionary = {}
var _finished_during_activation: Dictionary = {}
var _remote_cast: bool = false
## Active stance (see AbilityDefinition.form); empty = the base kit.
var form: StringName = &""
## Game time (GameClock ms) before which a dodge does not Fade.
var _next_fade_msec: int = 0

func _ready() -> void:
	_user = get_node_or_null(user_path) as Node3D
	var movement := _user as CharacterMovement
	if movement != null:
		movement.dodged.connect(_on_dodged)
		_duelist = Duelist.new()
		_duelist.name = Duelist.NODE_NAME
		movement.add_child.call_deferred(_duelist)
	_apply_element_traits()

var _duelist: Duelist

## Whether one of this fighter's blows reaches something `gap` away within `seconds`.
func blow_lands_within(seconds: float, gap: float) -> bool:
	for executor: AbilityExecutor in _active_executors.values():
		var left := executor.seconds_to_impact()
		if left >= 0.0 and left <= seconds and gap <= executor.threat_range():
			return true
	return false

## The blows of this fighter that reach something `gap` away within `seconds`, each [its id, seconds left, the move].
func coming_blows(seconds: float, gap: float) -> Array:
	var blows: Array = []
	for executor: AbilityExecutor in _active_executors.values():
		if not is_instance_valid(executor) or executor.definition == null:
			continue
		var left := executor.seconds_to_impact()
		if left >= 0.0 and left <= seconds and gap <= executor.threat_range():
			blows.append([executor.get_instance_id(), left, executor.definition])
	return blows

## One of the moves still running has landed.
func has_connected() -> bool:
	return _active_executors.values().any(func(executor: AbilityExecutor) -> bool: return is_instance_valid(executor) and executor.has_connected())

## Shadow's Fade: a dodge leaves the bender half-invisible for a moment, at most once per
## `fade_cooldown`; the dodges in between are plain dodges.
func _on_dodged(_style: StringName) -> void:
	var element := get_element()
	if element == null or element.fade_seconds <= 0.0 or not is_fade_ready():
		return
	_next_fade_msec = GameClock.now_msec() + int(element.fade_cooldown * 1000.0)
	ShadowFx.fade(_user, element.fade_seconds)

## True when the next dodge will Fade (always false for elements without Fade).
func is_fade_ready() -> bool:
	var element := get_element()
	return element != null and element.fade_seconds > 0.0 and GameClock.now_msec() >= _next_fade_msec

## Seconds until a dodge can Fade again.
func get_fade_cooldown_remaining() -> float:
	return maxf(float(_next_fade_msec - GameClock.now_msec()) / 1000.0, 0.0)

func _apply_element_traits() -> void:
	if not is_inside_tree():
		return
	var movement := get_node_or_null(user_path) as CharacterMovement
	if movement != null:
		movement.apply_element_traits(get_element())
		var element := get_element()
		ElementPassive.give.call_deferred(movement, element.passive_id if element != null else &"")

func _process(delta: float) -> void:
	# Online clients receive their meter from the host instead of filling it themselves.
	if enabled and get_ability(ULTIMATE_ID) != null and not HealthComponent.is_damage_blocked():
		add_ultimate_charge(ULTIMATE_PER_SECOND * delta)
	# Night-blind (Shadow's Dread) freezes cooldowns while it lasts.
	var rate := 0.0 if StatusEffects.cooldowns_paused(_user) else get_cooldown_rate()
	for ability_id in _cooldown_left.keys():
		var left: float = _cooldown_left[ability_id] - delta * rate
		if left <= 0.0:
			_cooldown_left.erase(ability_id)
			_recharge(ability_id)
		else:
			_cooldown_left[ability_id] = left
	_update_heat(delta)
	_update_gauge(delta)

## True while Shadow Meld has him sunk into the ground.
func is_melded() -> bool:
	return _user != null and bool(_user.get_meta(&"shadow_melded", false))

# --- Signature gauge (Shadow's Umbra, Earth's Fortitude, Lightning's Charge) -----------

## Horizontal speed above which a MOVING gauge fills.
const GAUGE_MOVING_SPEED: float = 3.0

func uses_gauge() -> bool:
	var element := get_element()
	return element != null and element.gauge_source != ElementDefinition.GaugeSource.NONE and element.gauge_rate > 0.0

func get_gauge_name() -> String:
	var element := get_element()
	return element.gauge_name if element != null else ""

func get_gauge_fraction() -> float:
	return clampf(gauge / GAUGE_MAX, 0.0, 1.0)

func add_gauge(amount: float) -> void:
	if uses_gauge():
		gauge = clampf(gauge + amount, 0.0, GAUGE_MAX)

## DamageService calls these for every point of damage this fighter deals or takes.
func add_gauge_for_damage_dealt(amount: float) -> void:
	if uses_gauge() and get_element().gauge_source == ElementDefinition.GaugeSource.DAMAGE_DEALT:
		add_gauge(amount * get_element().gauge_rate)

func add_gauge_for_damage_taken(amount: float) -> void:
	if uses_gauge() and get_element().gauge_source == ElementDefinition.GaugeSource.DAMAGE_TAKEN:
		add_gauge(amount * get_element().gauge_rate)

## Empties the gauge and returns how full it was (0-1).
func spend_gauge() -> float:
	var fraction := get_gauge_fraction()
	gauge = 0.0
	return fraction

## Fortitude armour (Earth): a heavy move cast with enough of the gauge spends it for
## super-armour (DamageService: hits still hurt, a little less, but can't stagger or move him).
const ARMOR_COST: float = 50.0
const ARMOR_SECONDS: float = 1.0

func _try_armor(definition: AbilityDefinition) -> void:
	var passive := ElementPassive.of(_user)
	if passive != null and definition.gauge_armor:
		passive.brace()
	if not definition.gauge_armor or not uses_gauge() or gauge < ARMOR_COST or _user == null:
		return
	if get_element().gauge_source != ElementDefinition.GaugeSource.DAMAGE_TAKEN:
		return
	gauge -= ARMOR_COST
	_user.set_meta(&"armor_until", GameClock.now_msec() + int(ARMOR_SECONDS * 1000.0))
	var color := Color(0.78, 0.6, 0.36)
	Vfx.burst(_user.global_position + Vector3.UP * 1.0, color, 26, 5.0, 0.09, 0.45, -10.0, Vector3.UP, 180.0, true)
	Vfx.ring(_user.global_position, 1.6, color, 0.3, 0.3)
	Sound.play(&"rock_crack", _user.global_position + Vector3.UP, -6.0, 0.2)

## True while Fortitude armour holds.
func is_armored() -> bool:
	return _user != null and GameClock.now_msec() < int(_user.get_meta(&"armor_until", 0))

## Steel's Temper: a sword hit landed (DamageService, on the attacker's own machine).
func add_temper() -> void:
	if uses_gauge() and get_element().gauge_source == ElementDefinition.GaugeSource.TEMPER:
		add_gauge(GAUGE_MAX / float(maxi(get_element().temper_hits, 1)))
		_temper_left = get_element().temper_seconds

## True while Temper is full (streamed for online puppets, so everyone sees the blade glow).
func is_tempered() -> bool:
	if not uses_gauge() or get_element().gauge_source != ElementDefinition.GaugeSource.TEMPER:
		return false
	var body := _user as CharacterMovement
	if body != null and body.net_puppet:
		return body.net_flags & CharacterMovement.NET_TEMPERED != 0
	return gauge >= GAUGE_MAX - 0.01

## Whether Steel's blade glows: a full Temper, or White-Hot (WhiteHotPassive).
func is_blade_hot() -> bool:
	var hot := ElementPassive.of(_user) as WhiteHotPassive
	return hot.is_hot() if hot != null else is_tempered()

func _update_gauge(delta: float) -> void:
	if not uses_gauge():
		return
	if get_element().gauge_source == ElementDefinition.GaugeSource.TEMPER:
		if _temper_left > 0.0:
			_temper_left -= delta
			if _temper_left <= 0.0:
				gauge = 0.0
		var body := _user as CharacterMovement
		if body != null:
			body.tempered = gauge >= GAUGE_MAX - 0.01
		return
	if get_element().gauge_source != ElementDefinition.GaugeSource.MOVING:
		return
	var movement := _user as CharacterMovement
	if movement != null and Vector2(movement.velocity.x, movement.velocity.z).length() > GAUGE_MOVING_SPEED:
		add_gauge(get_element().gauge_rate * delta)

# --- Heat (elements with uses_heat) -------------------------------------------------

func uses_heat() -> bool:
	var element := get_element()
	return element != null and element.uses_heat

func get_heat_fraction() -> float:
	var element := get_element()
	var maximum := element.heat_max if element != null else 100.0
	return clampf(heat / maxf(maximum, 1.0), 0.0, 1.0)

func is_overheated() -> bool:
	return _overheat_left > 0.0

## Cooldowns recover faster the hotter a heat element runs, or as the passive says (Rekindle).
func get_cooldown_rate() -> float:
	if not uses_heat() or is_overheated():
		var passive := ElementPassive.of(_user)
		return cooldown_rate_bonus * (passive.cooldown_rate() if passive != null else 1.0)
	return (1.0 + get_element().heat_cooldown_bonus * get_heat_fraction()) * cooldown_rate_bonus

func add_heat(amount: float) -> void:
	if amount <= 0.0 or not uses_heat() or is_overheated() or heat_free:
		return
	var element := get_element()
	heat = minf(heat + amount, element.heat_max)
	_heat_idle = 0.0
	if heat >= element.heat_max:
		_trigger_overheat()
	heat_changed.emit(heat, element.heat_max, is_overheated())

## Online: mirror another player's heat on their puppet (negative = overheated).
func set_remote_heat(fraction: float) -> void:
	if not uses_heat():
		return
	var element := get_element()
	if fraction < 0.0:
		heat = element.heat_max
		_overheat_left = maxf(_overheat_left, 0.2)
	else:
		heat = clampf(fraction, 0.0, 1.0) * element.heat_max
		_overheat_left = 0.0

## Vents heat (Fire's autos cool you a little each time they land).
## Heat Vent: empties Heat completely, ending an overheat early.
func vent_heat() -> void:
	if not uses_heat():
		return
	heat = 0.0
	_overheat_left = 0.0
	heat_changed.emit(heat, get_element().heat_max, false)

func cool_heat(amount: float) -> void:
	if amount <= 0.0 or not uses_heat() or is_overheated() or heat <= 0.0:
		return
	var element := get_element()
	heat = maxf(heat - amount, 0.0)
	heat_changed.emit(heat, element.heat_max, is_overheated())

func _update_heat(delta: float) -> void:
	if heat <= 0.0 and _overheat_left <= 0.0:
		return
	var element := get_element()
	var maximum := element.heat_max if element != null and element.uses_heat else 100.0
	if _overheat_left > 0.0:
		var duration := element.overheat_seconds if element != null and element.uses_heat else 1.0
		_overheat_left = maxf(_overheat_left - delta, 0.0)
		heat = maximum * (_overheat_left / maxf(duration, 0.01))
	elif not uses_heat():
		heat = maxf(heat - maximum * delta, 0.0)
	else:
		_heat_idle += delta
		if _heat_idle >= element.heat_decay_delay:
			heat = maxf(heat - element.heat_decay_per_second * delta, 0.0)
	heat_changed.emit(heat, maximum, is_overheated())

func _trigger_overheat() -> void:
	var element := get_element()
	_overheat_left = element.overheat_seconds
	if _user != null:
		Sound.play(&"overheat", _user.global_position + Vector3.UP, 3.0)
	for ability_id in _active_executors.keys():
		cancel_ability(ability_id)
	overheated.emit()
	if _user == null:
		return
	# Venting: scorches the bender and blasts anyone close.
	var center := _user.global_position
	var color := Color(1.0, 0.35, 0.05)
	var own_health := HealthComponent.find_on(_user)
	if own_health != null:
		own_health.apply_damage(element.overheat_self_damage, _user)
	var movement := _user as CharacterMovement
	if movement != null:
		movement.apply_knockback(Vector3.UP * 4.0, element.overheat_stun_seconds)
	for target in CombatQuery.targets_in_sphere(_user, center + Vector3.UP, element.overheat_blast_radius, _user):
		DamageService.apply_hit(target, element.overheat_blast_damage, _user, target.global_position - center, 12.0, 5.0, 0.4, color, 1.2)
	# The venting blast, drawn exactly as wide as it hits.
	VfxSpawner.play_at("%s/overheat" % element.element_id, center, element.overheat_blast_radius)
	Vfx.flash_light(center + Vector3.UP, color, 8.0, 9.0, 0.4)
	var feel := get_tree().root.get_node_or_null(^"GameFeel")
	if feel != null:
		feel.call("shake", 0.5, center)

func get_element() -> ElementDefinition:
	return loadout.element if loadout != null else null

func get_abilities() -> Array[AbilityDefinition]:
	return loadout.get_abilities() if loadout != null else []

## Why `ability_id` can't be cast right now (its ability_rejected reason), or empty when a press would work.
func get_refusal(ability_id: StringName) -> StringName:
	var definition := _find_ability(ability_id)
	if definition == null or definition.executor_scene == null or _user == null:
		return &"unavailable"
	if not enabled:
		return &"locked"
	var user_health := HealthComponent.find_on(_user)
	if user_health != null and not user_health.is_alive():
		return &"dead"
	# Shadow Meld: sunk into the ground he can't act, only press Meld again to surface.
	if is_melded() and not _active_executors.has(ability_id):
		return &"melded"
	var user_movement := _user as CharacterMovement
	if user_movement != null and (user_movement.is_staggered() or user_movement.is_frozen() or user_movement.is_stilled()) and not user_movement.net_puppet:
		return &"staggered"
	if _active_executors.has(ability_id):
		if user_movement != null and user_movement.is_frozen():
			return &"staggered"
		# Some abilities do something when pressed again while active (detonate, etc.).
		return &"" if can_recast(ability_id) else &"already_active"
	if _overheat_left > 0.0 and uses_heat() and not definition.allowed_while_overheated:
		return &"overheated"
	if definition.max_charges > 1:
		if get_charges(ability_id) <= 0:
			return &"cooldown"
	elif float(_cooldown_left.get(_slot_key(ability_id), 0.0)) > 0.0:
		return &"cooldown"
	if is_ultimate(ability_id) and not _remote_cast and not is_ultimate_ready():
		return &"charging"
	if not definition.urgent and is_committed():
		return &"committed"
	return &""

## One move at a time (D93): until an ability has landed, or run its course, the fighter is in it. A blow that lands opens
## the way to the next at once; one that misses leaves them standing there. Escapes (`urgent`) always work.
func is_committed() -> bool:
	if _remote_cast or (_user as CharacterMovement) != null and (_user as CharacterMovement).net_puppet:
		return false
	for executor: AbilityExecutor in _active_executors.values():
		if is_instance_valid(executor) and executor.commits():
			return true
	return false

## The next ability was pressed so early that the moment to link it is gone: this move runs its full course.
func fumble() -> void:
	var fresh := false
	for executor: AbilityExecutor in _active_executors.values():
		if is_instance_valid(executor) and executor.commits() and not executor.has_fumbled():
			executor.fumble()
			fresh = true
	if fresh:
		fumbled.emit()

## The move a press of `ability_id` would start right now: the ultimate has another form in the air.
func version_for_now(ability_id: StringName) -> StringName:
	var technique := _find_ability(ability_id) as TechniqueDefinition
	var body := _user as CharacterMovement
	return technique.aerial.ability_id if technique != null and technique.aerial != null and body != null and not body.is_grounded() else ability_id

## A stroke of Flow casts an ability that is still on cooldown (Duelist). Only for whoever may spend it:
## `overdraws` is on for the player; the AI turns it on when it means to.
var overdraws: bool = false

## Pressing this ability now would spend a stroke of Flow (the HUD says so).
func would_overdraw(ability_id: StringName) -> bool:
	if not overdraws or _duelist == null or is_ultimate(ability_id) or get_refusal(ability_id) != &"cooldown":
		return false
	return _duelist.can_overdraw(get_cooldown_remaining(ability_id))

func _overdraw(ability_id: StringName) -> bool:
	if not overdraws or _duelist == null or is_ultimate(ability_id) or DuelMoveset.IDS.has(ability_id):
		return false
	var definition := _find_ability(ability_id)
	if definition == null or definition.basic_attack or not _duelist.try_overdraw(get_cooldown_remaining(ability_id)):
		return false
	if definition.max_charges > 1:
		_charges[ability_id] = 1
	else:
		_cooldown_left.erase(_slot_key(ability_id))
	return true

func begin_ability(ability_id: StringName, aim: AimContext) -> bool:
	if not _remote_cast:
		ability_id = version_for_now(ability_id)
	var definition := _find_ability(ability_id)
	var refusal := get_refusal(ability_id)
	if refusal == &"cooldown" and _overdraw(ability_id):
		refusal = &""
	if not refusal.is_empty():
		ability_rejected.emit(definition, refusal)
		return false
	if _active_executors.has(ability_id):
		(_active_executors[ability_id] as AbilityExecutor).call("recast", aim)
		ability_recast.emit(ability_id, aim)
		return true
	var links := not definition.basic_attack and not is_ultimate(ability_id) and _active_executors.values().any(
			func(executor: AbilityExecutor) -> bool: return is_instance_valid(executor) and executor.has_connected())
	var instance := definition.executor_scene.instantiate()
	if instance == null:
		push_error("Ability '%s' executor scene failed to instantiate." % ability_id)
		ability_rejected.emit(definition, &"invalid_executor")
		return false
	var executor := instance as AbilityExecutor
	if executor == null:
		var root_type := instance.get_class()
		var scene_path := definition.executor_scene.resource_path
		push_error("Ability '%s' executor scene '%s' has root type '%s'; expected AbilityExecutor." % [ability_id, scene_path, root_type])
		instance.free()
		ability_rejected.emit(definition, &"invalid_executor")
		return false
	_user.add_child(executor)
	executor.setup(_user, definition)
	executor.completed.connect(_on_executor_completed.bind(ability_id, executor))
	_active_executors[ability_id] = executor
	_activating_ids[ability_id] = true
	var tempered := is_tempered() and not definition.sword_move and not is_ultimate(ability_id)
	if tempered:
		executor.damage_scale = 1.0 + get_element().temper_bonus
	var activated := executor.activate(aim)
	_activating_ids.erase(ability_id)
	if not activated:
		_finished_during_activation.erase(ability_id)
		_active_executors.erase(ability_id)
		_stop_movement_if_needed(definition)
		executor.cancel()
		ability_rejected.emit(definition, &"activation_failed")
		return false
	if tempered:
		spend_gauge()
		_temper_left = 0.0
		Vfx.burst(_user.global_position + Vector3.UP, ElementFx.FLARE_COLORS[get_element().element_id], 20, 5.0, 0.07, 0.35, 0.0, Vector3.UP, 180.0)
	if definition.max_charges > 1:
		_charges[ability_id] = get_charges(ability_id) - 1
		if not _cooldown_left.has(ability_id) and definition.cooldown_seconds > 0.0:
			_cooldown_left[ability_id] = definition.cooldown_seconds
	elif definition.cooldown_seconds > 0.0:
		_cooldown_left[_slot_key(ability_id)] = definition.cooldown_seconds
	_face_aim(aim)
	Sound.play(definition.cast_sound, _user.global_position + Vector3.UP, definition.cast_sound_volume_db)
	add_heat(definition.heat_cost)
	if links:
		linked.emit(definition)
	if is_ultimate(ability_id):
		set_ultimate_charge(0.0)
		ultimate_cast.emit(definition)
	_play_cast_fx(ability_id, definition)
	_try_armor(definition)
	ability_started.emit(definition)
	ability_cast.emit(ability_id, aim)
	if _finished_during_activation.has(ability_id):
		_finished_during_activation.erase(ability_id)
		ability_finished.emit(definition)
	return true

## The shared ElementFx tiers for a started ability (bespoke visuals come from its executor):
## the ultimate moment, or a cast flare plus, for slow moves, a wind-up glow until the hit lands.
## Abilities without their own cast sound get the element's. Basic attacks get none of this.
func _play_cast_fx(ability_id: StringName, definition: AbilityDefinition) -> void:
	var element := get_element()
	if element == null or definition.basic_attack or definition is DuelStrikeDefinition or not _user.is_inside_tree():
		return
	if is_ultimate(ability_id):
		ElementFx.ultimate(element.element_id, _user)
		return
	ElementFx.cast(element.element_id, _user)
	if definition.impact_seconds > 0.0:
		ElementFx.windup(element.element_id, _user, definition.impact_delay())
	if definition.cast_sound.is_empty():
		Sound.play(ELEMENT_CAST_SOUNDS.get(element.element_id, &""), _user.global_position + Vector3.UP, -8.0)

const ELEMENT_CAST_SOUNDS: Dictionary = {&"fire": &"fire_burst", &"water": &"water_splash", &"earth": &"stone_slide",
	&"air": &"wind_gust", &"lightning": &"zap", &"shadow": &"shadow_whoosh", &"steel": &"blade_ring"}

## Charges ready to use (for single-charge abilities: 1 when ready, else 0).
func get_charges(ability_id: StringName) -> int:
	var definition := _find_ability(ability_id)
	if definition == null:
		return 0
	if definition.max_charges <= 1:
		return 0 if _cooldown_left.has(ability_id) else 1
	return int(_charges.get(ability_id, definition.max_charges))

## Seconds until the next charge is back (multi-charge abilities), else the cooldown.
func get_recharge_remaining(ability_id: StringName) -> float:
	return float(_cooldown_left.get(_slot_key(ability_id), 0.0)) / get_cooldown_rate()

func _recharge(ability_id: StringName) -> void:
	var definition := _find_ability(ability_id)
	if definition == null or definition.max_charges <= 1:
		return
	var charges := mini(get_charges(ability_id) + 1, definition.max_charges)
	_charges[ability_id] = charges
	if charges < definition.max_charges:
		_cooldown_left[ability_id] = definition.cooldown_seconds

## Online: replay a recast another peer already did.
func recast_remote(ability_id: StringName, aim: AimContext) -> void:
	var active := _active_executors.get(ability_id) as AbilityExecutor
	if active != null and active.has_method("recast"):
		active.call("recast", aim)

## Seconds until the ability can be used again (0 when ready or unknown).
## True while `ability_id` is out and pressing it again recasts it (Crow Feathers' step,
## Ball Lightning's detonate); the HUD makes that slot glow.
func can_recast(ability_id: StringName) -> bool:
	var active := _active_executors.get(ability_id) as AbilityExecutor
	return is_instance_valid(active) and active.has_method("recast") and bool(active.call("can_recast"))

## True while `ability_id` is out and answers a second press (now or in a moment).
func has_recast(ability_id: StringName) -> bool:
	var active := _active_executors.get(ability_id) as AbilityExecutor
	return is_instance_valid(active) and active.has_method("recast")

## What a signature move that is out wants next (SignatureExecutor.follow_up), as [ability id, what], or empty: for the AI.
func signature_follow_up() -> Array:
	for ability_id: StringName in _active_executors:
		var executor := _active_executors[ability_id] as SignatureExecutor
		if is_instance_valid(executor):
			var wanted := executor.follow_up()
			if not wanted.is_empty():
				return [ability_id, wanted]
	return []

## Seconds until this fighter's next blow lands (INF: none on its way).
func next_impact() -> float:
	var soonest := INF
	for executor: AbilityExecutor in _active_executors.values():
		var left := executor.seconds_to_impact()
		if left >= 0.0:
			soonest = minf(soonest, left)
	return soonest

## True while `ability_id` is running.
func is_active(ability_id: StringName) -> bool:
	return _active_executors.has(ability_id)

func get_cooldown_remaining(ability_id: StringName) -> float:
	var definition := _find_ability(ability_id)
	if definition != null and definition.max_charges > 1 and get_charges(ability_id) > 0:
		return 0.0
	return float(_cooldown_left.get(_slot_key(ability_id), 0.0)) / get_cooldown_rate()

## Starts (or replaces) the cooldown of the slot's current version (Forged Blade starts its own
## when the stance ends rather than when it is drawn).
func set_cooldown(ability_id: StringName, seconds: float) -> void:
	if seconds > 0.0:
		_cooldown_left[_slot_key(ability_id)] = seconds
	else:
		_cooldown_left.erase(_slot_key(ability_id))

## Enters a stance (&"sword") or returns to the base kit (&""). Slots resolve to that form's
## variants from now on; executors already running keep going.
func set_form(value: StringName) -> void:
	if value == form:
		return
	form = value
	form_changed.emit(form)

## Cooldown key of a slot: form variants keep their own cooldowns ("q@sword").
func _slot_key(ability_id: StringName) -> StringName:
	var definition := _find_ability(ability_id)
	if definition == null or definition.form.is_empty():
		return ability_id
	return StringName("%s@%s" % [ability_id, definition.form])

func reset_cooldowns() -> void:
	_cooldown_left.clear()
	_charges.clear()
	var passive := ElementPassive.of(_user)
	if passive != null:
		passive.reset()

func get_ability(ability_id: StringName) -> AbilityDefinition:
	return _find_ability(ability_id)

func release_ability(ability_id: StringName, aim: AimContext) -> void:
	var executor := _active_executors.get(ability_id) as AbilityExecutor
	if executor == null:
		return
	executor.release(aim)
	ability_released.emit(ability_id, aim)

## Online: replays a cast another peer already validated, so local cooldowns, heat and
## round locks on this copy of their fighter can't drop it.
func begin_remote_ability(ability_id: StringName, aim: AimContext) -> bool:
	_cooldown_left.erase(ability_id)
	_charges.erase(ability_id)
	_overheat_left = 0.0
	if _active_executors.has(ability_id):
		cancel_ability(ability_id)
	var was_enabled := enabled
	enabled = true
	_remote_cast = true
	var started := begin_ability(ability_id, aim)
	_remote_cast = false
	enabled = was_enabled
	return started

# --- Ultimate ---------------------------------------------------------------------------

func is_ultimate_ready() -> bool:
	return ultimate_charge >= ULTIMATE_MAX and get_ability(ULTIMATE_ID) != null

func get_ultimate_fraction() -> float:
	return clampf(ultimate_charge / ULTIMATE_MAX, 0.0, 1.0)

func add_ultimate_charge(amount: float) -> void:
	if amount > 0.0 and ultimate_charge < ULTIMATE_MAX:
		set_ultimate_charge(ultimate_charge + amount)

func set_ultimate_charge(value: float) -> void:
	value = clampf(value, 0.0, ULTIMATE_MAX)
	# Exact compare: is_equal_approx's tolerance (~0.001 at 100) swallowed the last top-up when the
	# meter sat a hair under full, leaving it stuck at 99% for good.
	if value == ultimate_charge:
		return
	ultimate_charge = value
	ultimate_charge_changed.emit(ultimate_charge, ULTIMATE_MAX)

## True while `ability_id` has started but its blow hasn't landed or left the hand yet.
func is_winding_up(ability_id: StringName) -> bool:
	var active := _active_executors.get(ability_id) as AbilityExecutor
	return is_instance_valid(active) and active.is_winding_up()

## The move this fighter is holding to charge up, or null (for the HUD's warnings).
func get_charging_ability() -> AbilityDefinition:
	for executor: AbilityExecutor in _active_executors.values():
		if executor.is_charging():
			return executor.definition
	return null

func cancel_ability(ability_id: StringName) -> void:
	var executor := _active_executors.get(ability_id) as AbilityExecutor
	if executor == null:
		return
	_active_executors.erase(ability_id)
	_stop_movement_if_needed(executor.definition)
	executor.cancel()

func _on_executor_completed(ability_id: StringName, executor: AbilityExecutor) -> void:
	if _active_executors.get(ability_id) == executor:
		_active_executors.erase(ability_id)
		_stop_movement_if_needed(executor.definition)
		if _activating_ids.has(ability_id):
			_finished_during_activation[ability_id] = true
		else:
			ability_finished.emit(executor.definition)

func _face_aim(aim: AimContext) -> void:
	var movement := _user as CharacterMovement
	if movement == null or aim == null:
		return
	var direction := aim.target_position - _user.global_position if aim.has_target_position else aim.direction
	movement.face_direction(direction, ATTACK_FACING_SECONDS)

func _stop_movement_if_needed(definition: AbilityDefinition) -> void:
	if definition == null or definition.behavior_type != AbilityDefinition.BehaviorType.MOVEMENT or _user == null:
		return
	var movement := _user as CharacterMovement
	if movement == null:
		movement = _user.get_node_or_null("CharacterMovement") as CharacterMovement
	if movement != null:
		movement.end_movement_ability()

## The slot's version for the active form, else its base version.
func _find_ability(ability_id: StringName) -> AbilityDefinition:
	var base: AbilityDefinition
	for ability in get_abilities():
		if ability.ability_id != ability_id:
			continue
		if ability.form == form:
			return ability
		if ability.form.is_empty():
			base = ability
	if base == null and loadout != null and loadout.element != null and loadout.element.duel_moves != null:
		return loadout.element.duel_moves.find(ability_id)
	return base
