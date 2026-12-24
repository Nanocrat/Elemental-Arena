class_name Duelist
extends Node
## What a fighter brings to a duel beyond abilities (D88), one per fighter, made by AbilityController:
## - Balance: wears down with every hit taken; at zero the fighter reels and can be finished (Final Stroke).
## - Guard (D91): held, it takes most of every blow from the front and pays for it with Balance.
## - Parry: the first instant of a guard. It turns a blow back on whoever threw it, and a shot flies back by itself.
## - Stillness: a dodge at the last moment; the attacker all but stands still in mid-blow, and the next press is the
##   element's own answer (D93).
## - Flow: up to three strokes from doing those things well; one casts an ability still on cooldown,
##   two break free of a combo.
## - Chase: Jump after launching someone dashes to wherever they are.
## The fighter's own machine keeps all of it; other machines read the streamed copy (pack / unpack).

signal catch_started
signal guard_changed(up: bool)
## A blow landed on this fighter's guard (on its own machine).
signal blocked(attacker: Node3D)
## `energy`: a shot was caught and is held; otherwise a blow was turned aside.
signal caught(attacker: Node3D, energy: bool)
signal balance_broken
signal balance_recovered
signal stillness_entered
signal flow_changed(strokes: float)
signal flow_spent(strokes: int)
signal broke_free
signal chased(target: Node3D)
## One of this fighter's moves landed (every blow of it).
signal landed(move: AbilityDefinition)
## A one-off moment other machines show too (NetworkFighterSync).
signal moment(kind: StringName)

const NODE_NAME: String = "Duelist"

const BALANCE_MAX: float = 100.0
const BALANCE_PAUSE: float = 1.6
const BALANCE_REGEN: float = 16.0
const BREAK_SECONDS: float = 1.9
## After reeling (or a Final Stroke) nothing touches Balance for this long.
const BREAK_IMMUNITY: float = 4.0

const CATCH_WINDOW: float = 0.26
## A catch that meets nothing leaves the fighter open this long after the window.
const CATCH_RECOVERY: float = 0.26
const CATCH_COOLDOWN: float = 2.0
## Letting go of the guard keeps it down this long, so tapping it over and over can't fish for a parry (D95).
## A parry that works clears it.
const GUARD_COOLDOWN: float = 2.0
const CATCH_STRAIN: float = 34.0
const CATCH_STAGGER: float = 0.55
## Attackers closer than this are thrown back by a catch; farther ones just get their shot returned.
const CATCH_MELEE_RANGE: float = 5.0
## Hits smaller than this (burns, streams, storms) can't be caught.
const CATCH_MIN_DAMAGE: float = 3.5

## Holding the key past the parry keeps a guard up: what is left of a blow from the front, by whether it could have been parried.
const GUARD_KEEP: float = 0.2
const GUARD_KEEP_HEAVY: float = 0.55
## Balance a blocked blow costs, times its usual strain (with a floor, so chip damage costs something too).
const GUARD_STRAIN: float = 1.5
const GUARD_STRAIN_HEAVY: float = 3.0
const GUARD_STRAIN_LEAST: float = 5.0
const GUARD_COS: float = 0.17   # 80 degrees to either side
const GUARD_WALK: float = 0.42
## Share of a parried blow its thrower gets back.
const REFLECT: float = 0.75
const REFLECT_MIN: float = 5.0
const REFLECT_MAX: float = 32.0

const HOLD_SECONDS: float = 2.0
const RETURN_GAIN: float = 1.3
const RETURN_MIN_DAMAGE: float = 10.0
const RETURN_MAX_DAMAGE: float = 46.0

const FLOW_MAX: float = 3.0
const FLOW_CATCH: float = 1.0
const FLOW_STILL: float = 1.0
const FLOW_FINISH: float = 1.0
## An ability cast straight out of one that landed, and being hurt (per point of damage).
const FLOW_LINK: float = 0.25
const FLOW_HURT: float = 0.008
## Landing a move that isn't among the last few landed.
const FLOW_VARIETY: float = 0.3
const VARIETY_MEMORY: int = 3
const BREAK_FREE_COST: int = 2
const BREAK_FREE_RADIUS: float = 3.6
## An ability this close to ready isn't worth a stroke: the press waits instead.
const OVERDRAW_MIN_COOLDOWN: float = 1.0

const STILL_SECONDS: float = 2.4
const STILL_GAIN: float = 1.4
## A dodge counts as last-moment if a blow would land within this long.
const STILL_WINDOW: float = 0.34
const STILL_EVADE: float = 0.24
## The attacker is held this long, and not again for a while: slipping every blow doesn't lock anyone up.
const STILLED_SECONDS: float = 1.15
const STILLED_AGAIN: float = 4.0
## The answer: how long it can be given, and from how far.
const ANSWER_SECONDS: float = 1.2
const ANSWER_RANGE: float = 15.0
const RUSH_SPEED: float = 46.0

const CHASE_WINDOW: float = 1.35
const CHASE_RANGE: float = 22.0
## The chased fighter goes on rising this fast (m/s, from-to) and floats this long.
const CHASE_LIFT: float = 3.0
const CHASE_LIFT_MAX: float = 9.0
const CHASE_FLOAT: float = 0.5

const FINISHER_RANGE: float = 4.6

var fighter: CharacterMovement
var abilities: AbilityController
var combo: BasicAttackComboController

var balance: float = BALANCE_MAX
var flow: float = 0.0
## The damage of the shot being held (0 = none).
var held_energy: float = 0.0
## Whose it was.
var held_from: Node3D

var _pause_left: float = 0.0
var _broken_left: float = 0.0
var _immune_left: float = 0.0
var _catch_left: float = 0.0
var _catch_cooldown: float = 0.0
var _held_left: float = 0.0
var _still_left: float = 0.0
var _evade_left: float = 0.0
var _chase_left: float = 0.0
var _chase_target: Node3D
## Counts down a dash to somebody; when it ends the fighter moves with them.
var _rush_left: float = 0.0
var _rush_target: CharacterMovement
var _answer_left: float = 0.0
var _answer_target: CharacterMovement
var _stilled_wait: float = 0.0
var _health_seen: float = 0.0
var _recent: Array[StringName] = []
var _guard_held: bool = false
var _guarding: bool = false
var _guard_age: float = 0.0
var _guard_wait: float = 0.0
## The guard or a parry went up since the key was last let go.
var _guard_used: bool = false
## Puppets: the last streamed copy (see pack).
var _streamed: int = 0

## The Duelist of `node`'s fighter, or null (props, dummies without abilities).
static func of(node: Node) -> Duelist:
	var body := DamageService.find_movement(node)
	return body.get_node_or_null(NODE_NAME) as Duelist if body != null else null

func _ready() -> void:
	fighter = get_parent() as CharacterMovement
	if fighter == null:
		return
	abilities = fighter.get_node_or_null("AbilityController") as AbilityController
	combo = fighter.get_node_or_null("BasicAttackComboController") as BasicAttackComboController
	fighter.dodged.connect(_on_dodged)
	fighter.landed.connect(func(_speed: float) -> void: _chase_left = 0.0)
	var health := HealthComponent.find_on(fighter)
	if health != null:
		health.depleted.connect(_reset)
		_health_seen = health.current_health
		health.health_changed.connect(func(current: float, _maximum: float) -> void:
			if current > 0.0 and current < _health_seen:
				add_flow((_health_seen - current) * FLOW_HURT)
			_health_seen = current)
	DuelFx._for_player(fighter, func() -> void: add_child(TimingCues.new()))
	if abilities != null:
		abilities.linked.connect(func(_move: AbilityDefinition) -> void: add_flow(FLOW_LINK))

func _reset() -> void:
	_guard_held = false
	_guard_used = false
	_guard_wait = 0.0
	_catch_cooldown = 0.0
	_lower_guard()
	held_energy = 0.0
	_catch_left = 0.0
	_still_left = 0.0
	_broken_left = 0.0
	_chase_left = 0.0
	_answer_left = 0.0
	_rush_left = 0.0

func _physics_process(delta: float) -> void:
	if fighter != null:
		_update_wear(delta)
	if fighter == null or fighter.net_puppet:
		return
	_update_guard(delta)
	_immune_left = maxf(_immune_left - delta, 0.0)
	_catch_left = maxf(_catch_left - delta, 0.0)
	_catch_cooldown = maxf(_catch_cooldown - delta, 0.0)
	_still_left = maxf(_still_left - delta, 0.0)
	_evade_left = maxf(_evade_left - delta, 0.0)
	_chase_left = maxf(_chase_left - delta, 0.0)
	_answer_left = maxf(_answer_left - delta, 0.0)
	_stilled_wait = maxf(_stilled_wait - delta, 0.0)
	_update_rush(delta)
	if _held_left > 0.0:
		_held_left -= delta
		if _held_left <= 0.0:
			held_energy = 0.0
	if _broken_left > 0.0:
		_broken_left -= delta
		if _broken_left <= 0.0:
			_recover()
	elif balance < BALANCE_MAX:
		_pause_left -= delta
		if _pause_left <= 0.0:
			balance = minf(balance + BALANCE_REGEN * delta, BALANCE_MAX)

# --- Balance ------------------------------------------------------------------------------

func balance_fraction() -> float:
	if fighter != null and fighter.net_puppet:
		return float(_streamed & 127) / 100.0
	return balance / BALANCE_MAX

func is_broken() -> bool:
	return _streamed & BIT_BROKEN != 0 if _is_puppet() else _broken_left > 0.0

## Takes `amount` of Balance (on this fighter's own machine; elsewhere it is sent there).
func strain(amount: float) -> void:
	if amount <= 0.0 or fighter == null:
		return
	if fighter.net_puppet:
		var sync := fighter.get_node_or_null("NetSync") as NetworkFighterSync
		if sync != null:
			sync.send_duel(&"strain", null, amount)
		return
	if _broken_left > 0.0 or _immune_left > 0.0:
		return
	var element := abilities.get_element() if abilities != null else null
	balance = maxf(balance - amount / (element.poise if element != null else 1.0), 0.0)
	_pause_left = BALANCE_PAUSE
	if balance <= 0.0:
		_break()

func _break() -> void:
	var health := HealthComponent.find_on(fighter)
	if health == null or not health.is_alive():
		return
	_broken_left = BREAK_SECONDS
	_catch_left = 0.0
	held_energy = 0.0
	_lower_guard()
	fighter.apply_knockback(Vector3.ZERO, BREAK_SECONDS)
	balance_broken.emit()
	_show(&"broken")

func _recover() -> void:
	_broken_left = 0.0
	balance = BALANCE_MAX
	_immune_left = BREAK_IMMUNITY
	balance_recovered.emit()

## The Final Stroke has started on this fighter: they stay put until it lands, then Balance is whole again.
func take_finisher(seconds: float) -> void:
	if fighter.net_puppet:
		var sync := fighter.get_node_or_null("NetSync") as NetworkFighterSync
		if sync != null:
			sync.send_duel(&"finisher", null, seconds)
		return
	_recover()
	_immune_left = BREAK_IMMUNITY + seconds
	fighter.velocity = Vector3(0.0, minf(fighter.velocity.y, 0.0), 0.0)
	fighter.apply_knockback(Vector3.ZERO, seconds)

## A broken enemy close enough to finish, nearest first.
func find_finishable() -> CharacterMovement:
	var best: CharacterMovement = null
	var nearest := FINISHER_RANGE
	for node in fighter.get_tree().get_nodes_in_group(&"fighters"):
		var body := node as CharacterMovement
		var health := HealthComponent.find_on(body) if body != null else null
		if body == null or body == fighter or health == null or not health.is_alive() or not DamageService.can_damage(fighter, health):
			continue
		var duel := Duelist.of(body)
		var gap := body.global_position.distance_to(fighter.global_position)
		if duel != null and duel.is_broken() and gap < nearest:
			nearest = gap
			best = body
	return best

# --- Guard --------------------------------------------------------------------------------

func is_guarding() -> bool:
	return _streamed & BIT_GUARDING != 0 if _is_puppet() else _guarding

## The guard key goes down: a parry if one is ready, and a guard for as long as it stays down.
func press_guard() -> bool:
	if fighter == null or fighter.net_puppet:
		return false
	_guard_held = true
	return press_catch() or _guard_wait <= 0.0 and _may_guard()

## The guard without trying for a parry (the AI, and the master in the lessons).
func raise_guard() -> void:
	_guard_held = true

func release_guard() -> void:
	_guard_held = false
	if _guard_used:
		_guard_used = false
		_guard_wait = GUARD_COOLDOWN
		_catch_cooldown = maxf(_catch_cooldown, GUARD_COOLDOWN)
	_lower_guard()

## Seconds until a guard that was asked for can go up again (0: it can, or nobody asks).
func guard_wait() -> float:
	return _guard_wait if _guard_held else 0.0

func _may_guard() -> bool:
	return abilities != null and abilities.enabled and not abilities.is_melded() and not is_broken() and not fighter.is_staggered() \
		and not fighter.is_frozen() and not fighter.is_input_locked() and not fighter.is_knocked_down() and not fighter.is_launched() \
		and fighter.movement_mode != CharacterMovement.MovementMode.DASH and is_inf(abilities.next_impact()) and (combo == null or not combo.is_attack_active())

func _update_guard(delta: float) -> void:
	_guard_wait = maxf(_guard_wait - delta, 0.0)
	var up := _guard_held and _catch_left <= 0.0 and _guard_wait <= 0.0 and _may_guard()
	if up and not _guarding:
		_guard_used = true
		_guarding = true
		_guard_age = 0.0
		if combo != null:
			combo.hold_off(0.0)
		guard_changed.emit(true)
		_show(&"guard")
	elif not up:
		_lower_guard()
	if not _guarding:
		return
	_guard_age += delta
	if _guard_age > 11.0:
		_guard_age = 0.0
		_show(&"guard")
	_pause_left = maxf(_pause_left, 0.35)   # Balance doesn't come back behind a guard
	fighter.begin_swing(GUARD_WALK, 0.1)
	var forward := fighter.aim_forward if fighter.aim_forward.length_squared() > 0.01 else -fighter.global_basis.z
	fighter.face_direction(forward, 0.12)
	fighter.set_meta(GuardExecutor.GUARD_META, {"forward": forward.normalized(), "cos": GUARD_COS, "duel": true})

func _lower_guard() -> void:
	if not _guarding:
		return
	_guarding = false
	fighter.end_swing()
	_drop_guard_meta()
	guard_changed.emit(false)
	_show(&"lower")

func _drop_guard_meta() -> void:
	if (fighter.get_meta(GuardExecutor.GUARD_META, {}) as Dictionary).has("duel"):
		fighter.remove_meta(GuardExecutor.GUARD_META)

## A blow met the guard, on the machine that applies it. Returns what is left of its damage (a share) and the
## Balance it costs. `piercing`: a white-hot blade goes through most of a guard.
func take_on_guard(attacker: Node3D, strain_of: float, catchable: bool, piercing: bool) -> Vector2:
	var passive := ElementPassive.of(fighter)
	var keep := GUARD_KEEP if catchable else GUARD_KEEP_HEAVY
	if piercing:
		keep = maxf(keep, 0.7)
	var cost := maxf(strain_of, GUARD_STRAIN_LEAST) * (GUARD_STRAIN if catchable else GUARD_STRAIN_HEAVY)
	if passive != null:
		cost *= passive.guard_cost()
	if fighter.net_puppet:
		var sync := fighter.get_node_or_null("NetSync") as NetworkFighterSync
		if sync != null:
			sync.send_duel(&"blocked", attacker, 0.0)
	else:
		on_blocked(attacker)
	return Vector2(keep, cost)

func on_blocked(attacker: Node3D) -> void:
	blocked.emit(attacker)
	_show(&"blocked")

# --- Parry --------------------------------------------------------------------------------

func is_catching() -> bool:
	return _streamed & BIT_CATCHING != 0 if _is_puppet() else _catch_left > 0.0

func is_holding() -> bool:
	return _streamed & BIT_HOLDING != 0 if _is_puppet() else held_energy > 0.0

func can_catch() -> bool:
	return _catch_cooldown <= 0.0 and abilities != null and abilities.enabled and not abilities.is_melded() and held_energy <= 0.0 \
		and not fighter.is_staggered() and not fighter.is_frozen() and not fighter.is_stilled() and not fighter.is_input_locked() and not fighter.is_knocked_down()

## Opens the parry window, or breaks out of a combo while being hit.
func press_catch() -> bool:
	if fighter == null or fighter.net_puppet:
		return false
	if fighter.is_staggered() and not is_broken():
		return break_free()
	if not can_catch():
		return false
	if combo != null:
		combo.cut_wind_up()
	_catch_left = CATCH_WINDOW
	_catch_cooldown = CATCH_COOLDOWN
	_guard_used = true
	fighter.begin_swing(0.25, CATCH_WINDOW + CATCH_RECOVERY)
	if fighter.aim_forward.length_squared() > 0.01:
		fighter.face_direction(fighter.aim_forward, CATCH_WINDOW + CATCH_RECOVERY)
	if combo != null:
		combo.hold_off(CATCH_WINDOW + CATCH_RECOVERY)
	catch_started.emit()
	_show(&"catch")
	return true

## DamageService asks before a hit lands, on the machine that decides it. True: the hit is gone.
func intercepts(attacker: CharacterMovement, amount: float, catchable: bool) -> bool:
	if is_evading():
		return true
	if not catchable or amount < CATCH_MIN_DAMAGE or not is_catching():
		return false
	var near := attacker.global_position.distance_to(fighter.global_position) <= CATCH_MELEE_RANGE
	_tell_owner(attacker, amount, not near)
	if near:
		_throw_back(attacker)
	return true

## What becomes of an enemy shot that reached this fighter (ElementalProjectile).
enum Meet { HIT, CAUGHT, SLIPPED }

func meet_shot(attacker: Node3D, damage: float, catchable: bool, decides: bool) -> Meet:
	if is_evading():
		return Meet.SLIPPED
	if not catchable or not is_catching():
		return Meet.HIT
	if decides:
		_tell_owner(attacker, damage, true)
	return Meet.CAUGHT

func _tell_owner(attacker: Node3D, amount: float, energy: bool) -> void:
	if fighter.net_puppet:
		var sync := fighter.get_node_or_null("NetSync") as NetworkFighterSync
		if sync != null:
			sync.send_duel(&"energy" if energy else &"caught", attacker, amount)
	else:
		on_caught(attacker, amount, energy)

## The parry worked, on the parrier's own machine: a blow comes back at once, a shot is thrown back at once.
func on_caught(attacker: Node3D, amount: float, energy: bool) -> void:
	_catch_left = 0.0 if energy else 0.12   # a flurry's next blow is still turned aside
	_catch_cooldown = 0.0
	_guard_wait = 0.0
	_guard_used = false
	fighter.end_swing()
	if combo != null:
		combo.hold_off(0.0)
	add_flow(FLOW_CATCH)
	balance = minf(balance + 20.0, BALANCE_MAX)
	if energy:
		held_energy = clampf(amount * RETURN_GAIN, RETURN_MIN_DAMAGE, RETURN_MAX_DAMAGE)
		held_from = attacker
		_held_left = HOLD_SECONDS
	else:
		_still_left = maxf(_still_left, 0.9)   # the answer hits harder
		var body := DamageService.find_movement(attacker)
		if body != null:
			_reflect.call_deferred(body, clampf(amount * REFLECT, REFLECT_MIN, REFLECT_MAX))
	caught.emit(attacker, energy)
	_show(&"hold" if energy else &"turned")
	if energy and combo != null:
		combo.throw_back.call_deferred()

func _reflect(body: CharacterMovement, amount: float) -> void:
	if is_instance_valid(body) and body.is_inside_tree():
		DamageService.apply_hit(body, amount, fighter, body.global_position - fighter.global_position, 0.0, 0.0, 0.0, DuelFx.element_color(fighter), 1.4)

## The attacker whose blow was turned aside: thrown off, and their Balance pays for it.
static func _throw_back(attacker: CharacterMovement) -> void:
	var duel := Duelist.of(attacker)
	if duel == null:
		return
	var back := attacker.global_basis.z
	attacker.apply_knockback(back * 4.5, CATCH_STAGGER)
	duel.strain(CATCH_STRAIN)
	duel._show(&"rebound")

## Uses up the held shot; returns the damage it goes back with.
func take_energy() -> float:
	var amount := held_energy
	held_energy = 0.0
	_held_left = 0.0
	return amount

# --- Stillness ----------------------------------------------------------------------------

func is_still() -> bool:
	return _still_left > 0.0

## Out of reach of anything for `seconds` (Walk the Circle, riding a Closed Circuit).
func evade(seconds: float) -> void:
	if fighter != null and not fighter.net_puppet:
		_evade_left = maxf(_evade_left, seconds)

func is_evading() -> bool:
	return _streamed & BIT_EVADING != 0 if _is_puppet() else _evade_left > 0.0

func _on_dodged(_style: StringName) -> void:
	if fighter.net_puppet:
		return
	_catch_left = 0.0
	var threat := _incoming()
	if threat == null:
		return
	_evade_left = STILL_EVADE
	_still_left = STILL_SECONDS
	add_flow(FLOW_STILL)
	_answer_left = ANSWER_SECONDS
	_answer_target = threat
	Duelist.hold_still(threat, fighter)
	stillness_entered.emit()
	_show(&"still")

## `body`'s time all but stops, on its own machine.
static func hold_still(body: CharacterMovement, by: Node3D) -> void:
	var theirs := Duelist.of(body)
	if theirs == null:
		return
	if body.net_puppet:
		var sync := body.get_node_or_null("NetSync") as NetworkFighterSync
		if sync != null:
			sync.send_duel(&"stilled", by, STILLED_SECONDS)
	else:
		theirs.be_stilled(STILLED_SECONDS)

func be_stilled(seconds: float) -> void:
	if _stilled_wait > 0.0 or is_broken() or fighter.is_staggered():
		return
	_stilled_wait = STILLED_AGAIN
	fighter.still(seconds)
	_show(&"stilled")

## A blow was slipped at the last moment and its thrower is still there to be answered.
func can_answer() -> bool:
	if _answer_left <= 0.0 or not is_instance_valid(_answer_target) or abilities == null or abilities.get_ability(DuelMoveset.ANSWER) == null:
		return false
	var health := HealthComponent.find_on(_answer_target)
	return health != null and health.is_alive() and not fighter.is_staggered() and not _answer_target.is_knocked_down() \
		and _answer_target.global_position.distance_to(fighter.global_position) <= ANSWER_RANGE

## Uses the answer up; returns whom it goes to, with the fighter already on the way there.
func take_answer() -> CharacterMovement:
	var body := _answer_target
	_answer_left = 0.0
	if fighter.global_position.distance_to(body.global_position) > 2.4:
		rush_to(body, 1.5)
	return body

## Whoever is about to land something on this fighter, or null.
func _incoming() -> CharacterMovement:
	var here := fighter.global_position
	for node in fighter.get_tree().get_nodes_in_group(&"fighters"):
		var body := node as CharacterMovement
		if body == null or body == fighter or not DamageService.can_damage(body, HealthComponent.find_on(fighter)):
			continue
		var gap := body.global_position.distance_to(here)
		var other := body.get_node_or_null("AbilityController") as AbilityController
		if other != null and other.blow_lands_within(STILL_WINDOW, gap):
			return body
	for node in fighter.get_tree().get_nodes_in_group(ElementalProjectile.GROUP):
		var shot := node as ElementalProjectile
		if shot == null or shot.velocity.length_squared() < 1.0:
			continue
		var from := DamageService.find_movement(shot.get_owner_node())
		if from == null or from == fighter or not DamageService.can_damage(from, HealthComponent.find_on(fighter)):
			continue
		var offset := here + Vector3.UP - shot.global_position
		var arrives := offset.dot(shot.velocity) / shot.velocity.length_squared()
		if arrives >= -0.02 and arrives <= STILL_WINDOW and (offset - shot.velocity * arrives).length() < 1.5:
			return from
	return null

## What the next blow is multiplied by; using it ends the Stillness.
func take_still_gain() -> float:
	if _still_left <= 0.0 or fighter.net_puppet:
		return 1.0
	_still_left = 0.0
	return STILL_GAIN

# --- Flow ---------------------------------------------------------------------------------

func flow_strokes() -> int:
	return _streamed >> FLOW_SHIFT & 3 if _is_puppet() else floori(flow + 0.001)

func add_flow(amount: float) -> void:
	if fighter == null or fighter.net_puppet:
		return
	flow = clampf(flow + amount, 0.0, FLOW_MAX)
	flow_changed.emit(flow)

func spend_flow(strokes: int) -> bool:
	if flow_strokes() < strokes or fighter.net_puppet:
		return false
	flow = maxf(flow - strokes, 0.0)
	flow_changed.emit(flow)
	flow_spent.emit(strokes)
	return true

func can_overdraw(remaining: float) -> bool:
	return remaining >= OVERDRAW_MIN_COOLDOWN and flow_strokes() >= 1

## Casting an ability that is still on cooldown costs a stroke.
func try_overdraw(remaining: float) -> bool:
	if not can_overdraw(remaining) or not spend_flow(1):
		return false
	_show(&"overdraw")
	return true

## Bursts out of a combo, throwing everyone near back.
func break_free() -> bool:
	if fighter.is_frozen() or is_broken() or fighter.is_knocked_down() or not spend_flow(BREAK_FREE_COST):
		return false
	fighter.shake_off()
	for target in CombatQuery.targets_in_sphere(fighter, fighter.global_position + Vector3.UP, BREAK_FREE_RADIUS, fighter):
		var body := DamageService.find_movement(target)
		if body != null:
			body.apply_knockback((body.global_position - fighter.global_position).normalized() * 11.0, 0.3)
	forget_combo()
	broke_free.emit()
	_show(&"free")
	return true

# --- Being comboed ------------------------------------------------------------------------

## Being hit while helpless makes every further blow count for less, so no string of abilities holds a fighter from full
## health to nothing: damage past COMBO_FREE_DAMAGE fades towards COMBO_LEAST, and after COMBO_HOLD seconds of stun in one
## combo nothing holds them any more. COMBO_RECOVER seconds on their own feet and it starts over.
const COMBO_FREE_DAMAGE: float = 25.0
const COMBO_FADE_DAMAGE: float = 95.0
const COMBO_LEAST: float = 0.3
const COMBO_HOLD: float = 1.7
const COMBO_RECOVER: float = 0.9
## Every new hold in one combo is worth less than the one before (D93): three abilities in a row hold nobody.
## Blows closer together than HOLD_APART are one hold.
const HOLD_WORTH: Array[float] = [1.0, 0.75, 0.45, 0.15, 0.0]
const HOLD_APART: float = 0.5
var _holds: int = 0
var _hold_gap: float = INF
var _combo_damage: float = 0.0
var _combo_stun: float = 0.0
## Seconds basic attacks have held them (D95). It wears the lights' own stun out after about one string, but
## counts only LIGHT_WEAR of itself against the abilities that follow, and is never one of the HOLD_WORTH holds.
const LIGHT_WEAR: float = 0.5
## A light worn down to less than this no longer stuns at all, or a flicker of it would still cut every cast.
const LIGHT_LEAST: float = 0.1
var _light_stun: float = 0.0
var _light_gap: float = INF
var _combo_free: float = 0.0

## What is left of a blow of `amount` that would hold them for `hold` seconds: x of its damage, y of its hold.
## `light`: a basic attack.
func wear_out(amount: float, hold: float, light: bool = false) -> Vector2:
	if hold <= 0.0 and not _helpless():
		return Vector2.ONE   # a light on somebody free to answer it
	var left := Vector2(clampf(1.0 - (_combo_damage - COMBO_FREE_DAMAGE) / COMBO_FADE_DAMAGE, COMBO_LEAST, 1.0), clampf(1.6 - (_combo_stun + _light_stun * (1.0 if light else LIGHT_WEAR)) / COMBO_HOLD * 1.6, 0.0, 1.0))
	if light and hold > 0.0:
		_combo_free = 0.0
		if hold * left.y < LIGHT_LEAST:
			left.y = 0.0
		_light_stun += minf(hold * left.y, _light_gap)   # stuns that overlap count once
		_light_gap = 0.0
	elif hold > 0.0:
		if _hold_gap > HOLD_APART:
			_holds += 1
		_hold_gap = 0.0
		left.y *= HOLD_WORTH[mini(_holds, HOLD_WORTH.size()) - 1]
	_combo_damage += amount * left.x
	if not light:
		_combo_stun += hold * left.y
	_combo_free = 0.0
	return left

## Out of the combo: the next one counts from the start, at full damage. Breaking free does it at once.
func forget_combo() -> void:
	_combo_damage = 0.0
	_combo_stun = 0.0
	_light_stun = 0.0
	_light_gap = INF
	_holds = 0

func _helpless() -> bool:
	return fighter.is_staggered() or fighter.is_launched() or fighter.is_knocked_down() or fighter.is_frozen()

func _update_wear(delta: float) -> void:
	_hold_gap += delta
	_light_gap += delta
	if _helpless():
		_combo_free = 0.0
		return
	_combo_free += delta
	if _combo_free > COMBO_RECOVER:
		forget_combo()

# --- Landing hits -------------------------------------------------------------------------

## This fighter's `move` landed on `victim` (on its own machine).
func note_hit(move: AbilityDefinition, victim: Node, launches: bool) -> void:
	if fighter == null or fighter.net_puppet or move == null:
		return
	landed.emit(move)
	var passive := ElementPassive.of(fighter)
	if passive != null:
		passive.struck(DamageService.find_movement(victim), move)
	if not _recent.has(move.ability_id):
		add_flow(FLOW_VARIETY if not move.basic_attack else FLOW_VARIETY * 0.4)
	_recent.push_back(move.ability_id)
	if _recent.size() > VARIETY_MEMORY:
		_recent.pop_front()
	var body := DamageService.find_movement(victim)
	if launches and body != null:
		_chase_target = body
		_chase_left = CHASE_WINDOW
	if move.basic_attack and not fighter.is_grounded():
		fighter.hang(0.42)
		if body != null and not (move is TechniqueDefinition and (move as TechniqueDefinition).spikes):
			_stay_together.call_deferred(body)

## After a blow in the air both hang there, level with each other, for the next one.
func _stay_together(body: CharacterMovement) -> void:
	if not is_instance_valid(body) or fighter.is_grounded() or not body.is_launched():
		return
	Duelist.body_floats(body, CHASE_LIFT)
	fighter.velocity = Vector3(body.velocity.x, clampf((body.global_position.y - fighter.global_position.y) * 4.0 + CHASE_LIFT, 0.5, 7.0), body.velocity.z)
	fighter.hang(CHASE_FLOAT)

## Keeps a launched fighter up for the one chasing them.
static func body_floats(body: CharacterMovement, most: float = CHASE_LIFT_MAX) -> void:
	if body.net_puppet:
		var sync := body.get_node_or_null("NetSync") as NetworkFighterSync
		if sync != null:
			sync.send_duel(&"float", null, most)
		return
	if body.is_grounded() or not body.is_launched():
		return
	body.velocity.y = clampf(body.velocity.y, CHASE_LIFT, maxf(most, CHASE_LIFT))
	body.hang(CHASE_FLOAT)

func can_chase() -> bool:
	return _chase_left > 0.0 and is_instance_valid(_chase_target) and not fighter.is_staggered() and not fighter.is_input_locked() \
		and _chase_target.global_position.distance_to(fighter.global_position) <= CHASE_RANGE

## Jump after launching someone: a dash straight to wherever they are.
func try_chase() -> bool:
	if fighter == null or fighter.net_puppet or not can_chase():
		return false
	_chase_left = 0.0
	var body := _chase_target as CharacterMovement
	body_floats(body)
	rush_to(body, 1.4)
	if combo != null:
		combo.hold_off(0.0)
	chased.emit(body)
	_show(&"chase")
	return true

## Dashes to `gap` metres beside `body`, meeting them where they will be.
func rush_to(body: CharacterMovement, gap: float) -> void:
	var beside := fighter.global_position - body.global_position
	beside.y = 0.0
	beside = (beside.normalized() if beside.length_squared() > 0.04 else fighter.global_basis.z) * gap
	var seconds := clampf((body.global_position + beside).distance_to(fighter.global_position) / RUSH_SPEED, 0.06, 0.45)
	var drift := body.velocity * seconds * body.get_pace()
	if body.is_grounded():
		drift.y = 0.0
	var path := body.global_position + beside + drift - fighter.global_position
	if path.length() < 0.3:
		return
	seconds = clampf(path.length() / RUSH_SPEED, 0.06, 0.45)
	fighter.face_direction(-beside, seconds + 0.5)
	fighter.request_zip(path, path.length() / seconds, seconds, 1.0)
	_rush_left = seconds
	_rush_target = body

## Arrived: no flying past, the fighter rises and falls with whoever they came for.
func _update_rush(delta: float) -> void:
	if _rush_left <= 0.0:
		return
	_rush_left -= delta
	if fighter.is_staggered():
		_rush_left = 0.0
		return
	if _rush_left > 0.0:
		return
	fighter.stop_zip()
	if is_instance_valid(_rush_target) and not _rush_target.is_grounded():
		fighter.velocity = Vector3(_rush_target.velocity.x, clampf(_rush_target.velocity.y, 0.5, CHASE_LIFT_MAX), _rush_target.velocity.z)
		fighter.hang(CHASE_FLOAT)
	else:
		fighter.velocity = Vector3.ZERO

# --- Online -------------------------------------------------------------------------------

const BIT_BROKEN: int = 1 << 7
const BIT_CATCHING: int = 1 << 8
const BIT_HOLDING: int = 1 << 9
const BIT_EVADING: int = 1 << 10
const FLOW_SHIFT: int = 11
const BIT_GUARDING: int = 1 << 13
const PASSIVE_SHIFT: int = 14

func _is_puppet() -> bool:
	return fighter != null and fighter.net_puppet

## Everything other machines need, in 22 bits.
func pack() -> int:
	var state := clampi(roundi(balance), 0, 100) | flow_strokes() << FLOW_SHIFT
	if _broken_left > 0.0:
		state |= BIT_BROKEN
	if _catch_left > 0.0:
		state |= BIT_CATCHING
	if held_energy > 0.0:
		state |= BIT_HOLDING
	if _evade_left > 0.0:
		state |= BIT_EVADING
	if _guarding:
		state |= BIT_GUARDING
	var passive := ElementPassive.of(fighter)
	return state | (passive.pack() & 255) << PASSIVE_SHIFT if passive != null else state

func unpack(state: int) -> void:
	_streamed = state
	var passive := ElementPassive.of(fighter)
	if passive != null:
		passive.unpack(state >> PASSIVE_SHIFT & 255)
	if state & BIT_GUARDING == 0:
		_drop_guard_meta()
		return
	var sync := fighter.get_node_or_null("NetSync") as NetworkFighterSync
	fighter.set_meta(GuardExecutor.GUARD_META, {"forward": sync.get_facing() if sync != null else -fighter.global_basis.z, "cos": GUARD_COS, "duel": true})

## Shows a moment here and tells the other machines.
func _show(kind: StringName) -> void:
	if fighter.net_puppet:
		return
	DuelFx.play(kind, fighter)
	moment.emit(kind)
