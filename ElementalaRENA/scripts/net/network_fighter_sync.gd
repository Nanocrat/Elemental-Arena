class_name NetworkFighterSync
extends Node
## Online glue for one fighter. Lives as "NetSync" under the fighter, whose multiplayer
## authority is the peer that controls it.
## - The owner streams position/facing/velocity/flags and mirrors every cast and release.
## - Other peers run the fighter as a puppet: no physics, smoothed toward the stream, and
##   casts replayed so every screen shows the same moves.
## - The host resolves damage: it sends health to everyone and forwards knockback to the owner.

const SEND_INTERVAL: float = 1.0 / 30.0
## Puppets snap instead of smoothing when they fall this far behind (teleports, respawns).
const SNAP_DISTANCE: float = 6.0
const ELEMENT_IDS: Array[StringName] = MatchSettings.ELEMENT_IDS

var fighter: CharacterMovement
var abilities: AbilityController
var health: HealthComponent
var player_input: PlayerInput

var _send_left: float = 0.0
var _charge_send_left: float = 0.0
var _charge_sent: float = -1.0
var _target_position: Vector3
var _target_yaw: float = 0.0
var _target_velocity: Vector3
var _has_state: bool = false
## Seconds since the last state packet; puppets extrapolate only a short way past it.
var _state_age: float = 0.0
const MAX_EXTRAPOLATION: float = 0.1
## The most one peer's message may do to a fighter: about twice the strongest move in the game
## (push 24 m/s, Riptide Lash's reel; stun, freeze and knockdown 1.4 s).
const MAX_PUSH: float = 48.0
const MAX_LOCK_SECONDS: float = 3.0
const MAX_FEEL: float = 3.0
const MAX_EXTRA_STATIC: int = 4
## The most Balance one message may take (twice the hardest heavy).
const MAX_STRAIN: float = 90.0
## Hits still count this long after their attacker fell: trades, and zones or ultimates it left
## behind (the longest lasts 6 s), just as the host's own do.
const FALLEN_HIT_GRACE_MSEC: int = 6500
## Beyond these a client's casts and hits are logged (not refused), see Network.note_suspicious.
const HIT_RATE_LIMIT: int = 40
const COOLDOWN_SLACK_SECONDS: float = 1.5
const CHARGE_SLACK: float = 5.0
## Extra bits in the streamed flags, above CharacterMovement's NET_* ones: Fortitude armour, six bits
## of time since the launch in 0.05 s steps, and a raised guard with its direction in 256 steps (the
## body turns slower than the guard). Zero, so no extra bytes, unless launched or guarding.
const NET_ARMORED: int = 4096
const AIRTIME_SHIFT: int = 13
const AIRTIME_MASK: int = 63
const AIRTIME_STEP: float = 0.05
const NET_GUARDING: int = 1 << 19
const GUARD_YAW_SHIFT: int = 20
const GUARD_YAW_MASK: int = 255
## A puppet's armour outlasts its last packet by this much, so a lost packet doesn't drop it.
const ARMOR_HOLD_MSEC: int = 250

## Client: the host says `attacker` (null = nobody) dealt this fighter `amount` damage.
signal damage_credited(amount: float, attacker: CharacterMovement)

## Host: who dealt the damage being sent out (0 = nobody).
var _damage_source_peer: int = 0
## Host: when this fighter fell (GameClock ms).
var _fell_msec: int = 0
## Host: this second's hit reports from the owner.
var _hit_window_msec: int = 0
var _hits_in_window: int = 0
## Counts for tests and debugging.
var states_received: int = 0
var casts_received: int = 0
var hits_received: int = 0
var hits_reported: int = 0

func _ready() -> void:
	process_physics_priority = -1   # move the puppet before its model notes where it is this tick
	fighter = get_parent() as CharacterMovement
	abilities = fighter.get_node_or_null("AbilityController") as AbilityController
	health = HealthComponent.find_on(fighter)
	player_input = fighter.get_node_or_null("PlayerInput") as PlayerInput
	_target_position = fighter.global_position
	_target_yaw = fighter.rotation.y
	if is_multiplayer_authority():
		if abilities != null:
			abilities.ability_cast.connect(_on_local_cast)
			abilities.ability_released.connect(_on_local_release)
			abilities.ability_recast.connect(func(ability_id: StringName, aim: AimContext) -> void:
				_recast.rpc(ability_id, aim.origin, aim.direction, aim.target_position, aim.has_target_position))
		if player_input != null:
			player_input.element_changed.connect(_on_local_element_changed)
		fighter.dodged.connect(func(style: StringName) -> void: _move_event.rpc(&"dodge", style))
		var combo := fighter.get_node_or_null("BasicAttackComboController") as BasicAttackComboController
		if combo != null:
			combo.wind_up_cut.connect(func(ability_id: StringName) -> void: _move_event.rpc(&"cut", ability_id))
		fighter.skidded.connect(func(direction: Vector3) -> void: _move_event.rpc(&"skid", &"", direction))
		_watch_duel.call_deferred()
	else:
		fighter.net_puppet = true
		fighter.set_physics_process(false)
		fighter.remote_hit.connect(_on_puppet_hit)
	if multiplayer.is_server() and health != null:
		health.damaged.connect(_on_server_damaged)
		health.health_changed.connect(_on_server_health_changed)
		health.depleted.connect(func() -> void: _fell_msec = GameClock.now_msec())

func _physics_process(delta: float) -> void:
	if multiplayer.is_server() and abilities != null:
		# The host owns everyone's ultimate meter.
		_charge_send_left -= delta
		# Reaching full (or empty) always goes out, even under the 0.5 step: otherwise a client could
		# be left on 99.x while the host's meter sat at 100.
		var charge := abilities.ultimate_charge
		var at_end := (charge >= AbilityController.ULTIMATE_MAX or charge <= 0.0) and charge != _charge_sent
		if _charge_send_left <= 0.0 and (absf(charge - _charge_sent) >= 0.5 or at_end):
			_charge_send_left = 0.2
			_charge_sent = abilities.ultimate_charge
			_charge.rpc(_charge_sent)
	if is_multiplayer_authority():
		_send_left -= delta
		if _send_left <= 0.0:
			_send_left = SEND_INTERVAL
			# Heat rides along so the other player sees Fire's heat aura (-1 = overheated).
			var heat := 0.0
			if abilities != null and abilities.uses_heat():
				heat = -1.0 if abilities.is_overheated() else abilities.get_heat_fraction()
			var duel := Duelist.of(fighter)
			_state.rpc(fighter.global_position, fighter.rotation.y, fighter.velocity, _pack_flags(), heat, duel.pack() if duel != null else 0)
		return
	if not _has_state:
		return
	# Predict a little past the last packet (capped, so the target never runs ahead and then
	# snaps back when the next packet lands, which made remote fighters shake), then ease toward it.
	_state_age += delta
	var predicted := _target_position + _target_velocity * minf(_state_age, MAX_EXTRAPOLATION)
	var gap := fighter.global_position.distance_to(predicted)
	if gap > SNAP_DISTANCE:
		fighter.global_position = predicted
	else:
		fighter.global_position = fighter.global_position.lerp(predicted, minf(delta * 20.0, 1.0))
	fighter.rotation.y = lerp_angle(fighter.rotation.y, _target_yaw, minf(delta * 16.0, 1.0))
	fighter.velocity = _target_velocity
	fighter.update_puppet_track()

# --- Owner -> everyone ------------------------------------------------------------------

## The fighter's flags plus what the host needs to weigh a hit on it: armour, guard, time in the air.
func _pack_flags() -> int:
	var flags := fighter.get_net_flags()
	if abilities != null and abilities.is_armored():
		flags |= NET_ARMORED
	if fighter.has_meta(GuardExecutor.GUARD_META):
		var forward: Vector3 = (fighter.get_meta(GuardExecutor.GUARD_META) as Dictionary)["forward"]
		var turn := atan2(-forward.x, -forward.z) / TAU
		flags |= NET_GUARDING | (roundi(turn * (GUARD_YAW_MASK + 1)) & GUARD_YAW_MASK) << GUARD_YAW_SHIFT
	return flags | clampi(int(fighter.get_airtime() / AIRTIME_STEP), 0, AIRTIME_MASK) << AIRTIME_SHIFT

## Puppet: the way its owner's guard points while one is up, else the way the body faces.
func get_facing() -> Vector3:
	if fighter.net_flags & NET_GUARDING == 0:
		return -fighter.global_basis.z
	var yaw := float(fighter.net_flags >> GUARD_YAW_SHIFT & GUARD_YAW_MASK) / (GUARD_YAW_MASK + 1) * TAU
	return Vector3(-sin(yaw), 0.0, -cos(yaw))

## Puppet: seconds since its owner was launched (0 when it isn't), like CharacterMovement.get_airtime.
func get_airtime() -> float:
	if not fighter.is_launched():
		return 0.0
	return float(fighter.net_flags >> AIRTIME_SHIFT & AIRTIME_MASK) * AIRTIME_STEP + minf(_state_age, MAX_EXTRAPOLATION)

@rpc("authority", "call_remote", "unreliable_ordered")
func _state(position: Vector3, yaw: float, velocity: Vector3, flags: int, heat: float = 0.0, duel_state: int = 0) -> void:
	if not position.is_finite() or not velocity.is_finite() or not is_finite(yaw + heat):
		return
	if abilities != null and abilities.uses_heat():
		abilities.set_remote_heat(heat)
	var duel := Duelist.of(fighter)
	if duel != null:
		duel.unpack(duel_state)
	_target_position = position
	_target_yaw = yaw
	_target_velocity = velocity
	fighter.net_flags = flags
	if flags & NET_ARMORED != 0:
		fighter.set_meta(&"armor_until", GameClock.now_msec() + ARMOR_HOLD_MSEC)
	elif fighter.has_meta(&"armor_until"):
		fighter.remove_meta(&"armor_until")
	_has_state = true
	_state_age = 0.0
	states_received += 1

func _on_local_cast(ability_id: StringName, aim: AimContext) -> void:
	_cast.rpc(ability_id, aim.origin, aim.direction, aim.target_position, aim.has_target_position)

func _on_local_release(ability_id: StringName, aim: AimContext) -> void:
	_release.rpc(ability_id, aim.origin, aim.direction, aim.target_position, aim.has_target_position)

func _on_local_element_changed(element: ElementDefinition) -> void:
	if element != null:
		_element.rpc(ELEMENT_IDS.find(element.element_id))

@rpc("authority", "call_remote", "reliable")
func _cast(ability_id: StringName, origin: Vector3, direction: Vector3, target: Vector3, has_target: bool) -> void:
	if not _is_aim_finite(origin, direction, target):
		return
	casts_received += 1
	if abilities != null:
		if multiplayer.is_server():
			_check_cast(ability_id)
		abilities.begin_remote_ability(ability_id, _aim(origin, direction, target, has_target))

## Host: logs a replayed cast that doesn't fit this machine's own bookkeeping. It still plays: lag
## and lost packets make honest casts look early.
func _check_cast(ability_id: StringName) -> void:
	var network := get_tree().root.get_node(^"Network")
	var cooldown := abilities.get_cooldown_remaining(ability_id)
	if cooldown > COOLDOWN_SLACK_SECONDS:
		network.call("note_suspicious", get_multiplayer_authority(), "cast on cooldown", "%s, %.1f s left" % [ability_id, cooldown])
	if AbilityController.is_ultimate(ability_id) and abilities.ultimate_charge < AbilityController.ULTIMATE_MAX - CHARGE_SLACK:
		network.call("note_suspicious", get_multiplayer_authority(), "ultimate without charge", "%.0f%%" % abilities.ultimate_charge)

@rpc("authority", "call_remote", "reliable")
func _recast(ability_id: StringName, origin: Vector3, direction: Vector3, target: Vector3, has_target: bool) -> void:
	if abilities != null and _is_aim_finite(origin, direction, target):
		abilities.recast_remote(ability_id, _aim(origin, direction, target, has_target))

@rpc("authority", "call_remote", "reliable")
func _release(ability_id: StringName, origin: Vector3, direction: Vector3, target: Vector3, has_target: bool) -> void:
	if abilities != null and _is_aim_finite(origin, direction, target):
		abilities.release_ability(ability_id, _aim(origin, direction, target, has_target))

## Owner -> others: one-off movement moments the puppet animates (rolls, air dodges, skids).
@rpc("authority", "call_remote", "reliable")
func _move_event(kind: StringName, style: StringName, direction: Vector3 = Vector3.ZERO) -> void:
	match kind:
		&"dodge":
			var duration := fighter.roll_duration if style == &"roll" else (fighter.get_dodge_seconds() if style == &"step" else fighter.dash_duration)
			fighter.play_puppet_dash(style, duration)
		&"cut":
			if abilities != null and abilities.is_winding_up(style):
				abilities.cancel_ability(style)
		&"skid":
			fighter.skidded.emit(direction)

@rpc("authority", "call_remote", "reliable")
func _element(index: int) -> void:
	if player_input != null and index >= 0:
		player_input.select_element(index)

static func _is_aim_finite(origin: Vector3, direction: Vector3, target: Vector3) -> bool:
	return origin.is_finite() and direction.is_finite() and target.is_finite()

func _aim(origin: Vector3, direction: Vector3, target: Vector3, has_target: bool) -> AimContext:
	var aim := AimContext.new(origin, direction)
	aim.target_position = target
	aim.has_target_position = has_target
	return aim

# --- Host -> everyone (damage results) --------------------------------------------------

## `damaged` comes right before `health_changed`: remember who did it for the message.
func _on_server_damaged(_amount: float, source: Node) -> void:
	var attacker := DamageService.find_movement(source)
	_damage_source_peer = attacker.get_multiplayer_authority() if attacker != null else 0

func _on_server_health_changed(current: float, _maximum: float) -> void:
	_health.rpc(current, _damage_source_peer)
	_damage_source_peer = 0

@rpc("any_peer", "call_remote", "reliable")
func _health(value: float, source_peer: int) -> void:
	if multiplayer.get_remote_sender_id() != 1 or health == null:
		return
	var before := health.current_health
	if value < before:
		# Before the health itself, so a knockout is credited too. The health signals keep a null
		# source on clients: effects that count hits rely on it.
		damage_credited.emit(before - value, fighter.get_parent().get_node_or_null("Fighter_%d" % source_peer) as CharacterMovement)
	health.set_networked_health(value)
	if value < before:
		var feel := get_tree().root.get_node_or_null(^"GameFeel")
		if feel != null:
			feel.call("on_hit", fighter.global_position, before - value, Color.WHITE, 0.6)

## Client: this fighter landed a hit; ask the host to apply it.
func report_hit(victim: Node3D, amount: float, push: Vector3, knockback: float, knockup: float, stun: float,
		color: Color, feel: float, knockdown: float, freeze: float, extra_static: int = 0, light: bool = false) -> void:
	_report_hit.rpc_id(1, victim.get_path(), amount, push, knockback, knockup, stun, color, feel, knockdown, freeze, extra_static, DamageService.strain_sent, light)
	_count_for_typhoon(victim)

## Client: Typhoon's slam grows with its caster's hits on whoever it holds. It counts them by the
## victim's `damaged` source, which clients never get, so a hit sent to the host is counted here
## (the storm's own ticks and slam excepted).
func _count_for_typhoon(victim: Node3D) -> void:
	for node in Vfx.scene_root().get_children():
		var storm := node as Cyclone
		var id := victim.get_instance_id()
		if storm != null and storm._source == fighter and not storm._ticking and storm._hits.has(id):
			storm._hits[id] = int(storm._hits[id]) + 1

@rpc("authority", "call_remote", "reliable")
func _report_hit(victim_path: NodePath, amount: float, push: Vector3, knockback: float, knockup: float, stun: float,
		color: Color, feel: float, knockdown: float, freeze: float, extra_static: int, strain: float, light: bool = false) -> void:
	if not multiplayer.is_server() or not _may_hit():
		return
	var victim := get_node_or_null(victim_path) as Node3D
	if victim == null or victim == fighter:
		return
	# Sanity checks: real numbers, nothing absurd, and the victim was within reach of the attacker.
	if not push.is_finite() or not is_finite(amount + knockback + knockup + stun + feel + knockdown + freeze + strain):
		return
	if victim.global_position.distance_to(fighter.global_position) > 60.0:
		return
	amount = clampf(amount, 0.0, 150.0)
	knockback = clampf(knockback, 0.0, MAX_PUSH)
	knockup = clampf(knockup, -MAX_PUSH, MAX_PUSH)
	stun = clampf(stun, 0.0, MAX_LOCK_SECONDS)
	knockdown = clampf(knockdown, 0.0, MAX_LOCK_SECONDS)
	freeze = clampf(freeze, 0.0, MAX_LOCK_SECONDS)
	feel = clampf(feel, 0.0, MAX_FEEL)
	hits_reported += 1
	_check_hit_rate()
	var network := get_tree().root.get_node(^"Network")
	DamageService.strain_received = clampf(strain, -MAX_STRAIN, MAX_STRAIN)
	DamageService.light_received = light
	network.set("applying_remote_hit", true)
	var landed := DamageService.resolve_hit(victim, amount, fighter, push, knockback, knockup, stun, color, feel, knockdown, freeze)
	network.set("applying_remote_hit", false)
	if landed and extra_static > 0:
		DamageService.apply_static(victim, fighter, mini(extra_static, MAX_EXTRA_STATIC), true)

## Host: whether this fighter's hits count now: a round is running, and it stands or only just fell.
func _may_hit() -> bool:
	var duel := fighter.get_parent() as OnlineDuel
	if duel != null and duel.match_node != null and duel.match_node.state != ArenaMatch.State.FIGHTING:
		return false
	return health == null or health.is_alive() or GameClock.now_msec() - _fell_msec <= FALLEN_HIT_GRACE_MSEC

## Host: logs (once a second at most) an owner reporting more hits than any move makes.
func _check_hit_rate() -> void:
	var now := Time.get_ticks_msec()
	if now - _hit_window_msec >= 1000:
		_hit_window_msec = now
		_hits_in_window = 0
	_hits_in_window += 1
	if _hits_in_window == HIT_RATE_LIMIT + 1:
		get_tree().root.get_node(^"Network").call("note_suspicious", get_multiplayer_authority(), "hit rate", "over %d hits in a second" % HIT_RATE_LIMIT)

## Host: this fighter (owned by another peer) dealt or took damage that fills a signature
## gauge (Shadow's Umbra, Earth's Fortitude); its owner keeps the real gauge.
func send_gauge_damage(amount: float, dealt: bool) -> void:
	_gauge_damage.rpc_id(get_multiplayer_authority(), amount, dealt)

@rpc("any_peer", "call_remote", "reliable")
func _gauge_damage(amount: float, dealt: bool) -> void:
	if multiplayer.get_remote_sender_id() != 1 or abilities == null:
		return
	if dealt:
		abilities.add_gauge_for_damage_dealt(amount)
	else:
		abilities.add_gauge_for_damage_taken(amount)

## Someone hit this (puppet) fighter during Counter Surge: its owner performs the counter.
func request_counter(attacker: Node3D) -> void:
	_counter.rpc_id(get_multiplayer_authority(), attacker.get_path())

@rpc("any_peer", "call_remote", "reliable")
func _counter(attacker_path: NodePath) -> void:
	if not is_multiplayer_authority():
		return
	var attacker := get_node_or_null(attacker_path) as Node3D
	if attacker != null and fighter.has_meta(&"counter"):
		var counter: Object = fighter.get_meta(&"counter")
		if is_instance_valid(counter):
			counter.call("perform", attacker)

# --- Duel moments (Duelist, D88) ----------------------------------------------------------

func _watch_duel() -> void:
	var duel := Duelist.of(fighter)
	if duel != null:
		duel.moment.connect(func(kind: StringName) -> void: _duel_moment.rpc(kind))

## Owner -> others: something to show on this puppet.
@rpc("authority", "call_remote", "reliable")
func _duel_moment(kind: StringName) -> void:
	if kind == &"free" and Duelist.of(fighter) != null:
		Duelist.of(fighter).forget_combo()   # the host works out the damage
	DuelFx.play(kind, fighter)

## Something on this machine changed a fighter someone else controls: a caught blow or shot, Balance
## lost, a Final Stroke begun. Its owner keeps the truth.
func send_duel(kind: StringName, attacker: Node3D, amount: float) -> void:
	_duel.rpc_id(get_multiplayer_authority(), kind, attacker.get_path() if attacker != null else NodePath(""), amount)

@rpc("any_peer", "call_remote", "reliable")
func _duel(kind: StringName, attacker_path: NodePath, amount: float) -> void:
	var duel := Duelist.of(fighter)
	if not is_multiplayer_authority() or duel == null or not is_finite(amount):
		return
	match kind:
		&"strain":
			duel.strain(clampf(amount, 0.0, MAX_STRAIN))
		&"float":
			Duelist.body_floats(duel.fighter, clampf(amount, 0.0, Duelist.CHASE_LIFT_MAX))
		&"stilled":
			duel.be_stilled(clampf(amount, 0.0, Duelist.STILLED_SECONDS))
		&"finisher":
			if duel.is_broken():
				duel.take_finisher(clampf(amount, 0.0, MAX_LOCK_SECONDS))
		&"plate":
			var plates := ElementPassive.of(fighter) as PlatesPassive
			if plates != null:
				plates._lose_one()
		&"blocked":
			duel.on_blocked(get_node_or_null(attacker_path) as Node3D)
		&"caught", &"energy":
			duel.on_caught(get_node_or_null(attacker_path) as Node3D, clampf(amount, 0.0, 150.0), kind == &"energy")

## Host: tell everyone a status (burn, freeze) landed on this fighter.
func broadcast_status(kind: StringName, seconds: float) -> void:
	_status.rpc(kind, seconds)

@rpc("any_peer", "call_remote", "reliable")
func _status(kind: StringName, seconds: float) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	StatusEffects.for_target(fighter).apply_networked(kind, seconds)

## Reliable: at most 5 a second, and a dropped "full" packet would leave the client's meter short.
@rpc("any_peer", "call_remote", "reliable")
func _charge(value: float) -> void:
	if multiplayer.get_remote_sender_id() == 1 and abilities != null:
		abilities.set_ultimate_charge(value)

## Something on this machine pushed a fighter someone else controls (a hit, a pull, a wave):
## its owner applies the push, since they drive its movement.
func _on_puppet_hit(impulse: Vector3, stun: float, knockdown_seconds: float) -> void:
	_hit.rpc_id(get_multiplayer_authority(), impulse, stun, knockdown_seconds)

@rpc("any_peer", "call_remote", "reliable")
func _hit(impulse: Vector3, stun: float, knockdown_seconds: float) -> void:
	if not is_multiplayer_authority() or not impulse.is_finite() or not is_finite(stun + knockdown_seconds):
		return
	# Any peer may push (they hit each other directly), but never harder than the game's moves do.
	impulse = impulse.limit_length(MAX_PUSH)
	stun = minf(stun, MAX_LOCK_SECONDS)
	knockdown_seconds = minf(knockdown_seconds, MAX_LOCK_SECONDS)
	hits_received += 1
	if not impulse.is_zero_approx() or stun > 0.0:
		fighter.apply_knockback(impulse, stun)
	if knockdown_seconds > 0.0:
		fighter.apply_knockdown(knockdown_seconds)
