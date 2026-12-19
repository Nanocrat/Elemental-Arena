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
## Counts for tests and debugging.
var states_received: int = 0
var casts_received: int = 0
var hits_received: int = 0
var hits_reported: int = 0

func _ready() -> void:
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
		fighter.skidded.connect(func(direction: Vector3) -> void: _move_event.rpc(&"skid", &"", direction))
	else:
		fighter.net_puppet = true
		fighter.set_physics_process(false)
		fighter.remote_hit.connect(_on_puppet_hit)
	if multiplayer.is_server() and health != null:
		health.health_changed.connect(_on_server_health_changed)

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
			_state.rpc(fighter.global_position, fighter.rotation.y, fighter.velocity, fighter.get_net_flags(), heat)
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

@rpc("authority", "call_remote", "unreliable_ordered")
func _state(position: Vector3, yaw: float, velocity: Vector3, flags: int, heat: float = 0.0) -> void:
	if abilities != null and abilities.uses_heat():
		abilities.set_remote_heat(heat)
	_target_position = position
	_target_yaw = yaw
	_target_velocity = velocity
	fighter.net_flags = flags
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
	casts_received += 1
	if abilities != null:
		abilities.begin_remote_ability(ability_id, _aim(origin, direction, target, has_target))

@rpc("authority", "call_remote", "reliable")
func _recast(ability_id: StringName, origin: Vector3, direction: Vector3, target: Vector3, has_target: bool) -> void:
	if abilities != null:
		abilities.recast_remote(ability_id, _aim(origin, direction, target, has_target))

@rpc("authority", "call_remote", "reliable")
func _release(ability_id: StringName, origin: Vector3, direction: Vector3, target: Vector3, has_target: bool) -> void:
	if abilities != null:
		abilities.release_ability(ability_id, _aim(origin, direction, target, has_target))

## Owner -> others: one-off movement moments the puppet animates (rolls, air dodges, skids).
@rpc("authority", "call_remote", "reliable")
func _move_event(kind: StringName, style: StringName, direction: Vector3 = Vector3.ZERO) -> void:
	match kind:
		&"dodge":
			var duration := fighter.roll_duration if style == &"roll" else fighter.dash_duration
			fighter.play_puppet_dash(style, duration)
		&"skid":
			fighter.skidded.emit(direction)

@rpc("authority", "call_remote", "reliable")
func _element(index: int) -> void:
	if player_input != null and index >= 0:
		player_input.select_element(index)

func _aim(origin: Vector3, direction: Vector3, target: Vector3, has_target: bool) -> AimContext:
	var aim := AimContext.new(origin, direction)
	aim.target_position = target
	aim.has_target_position = has_target
	return aim

# --- Host -> everyone (damage results) --------------------------------------------------

func _on_server_health_changed(current: float, _maximum: float) -> void:
	_health.rpc(current)

@rpc("any_peer", "call_remote", "reliable")
func _health(value: float) -> void:
	if multiplayer.get_remote_sender_id() != 1 or health == null:
		return
	var before := health.current_health
	health.set_networked_health(value)
	if value < before:
		var feel := get_tree().root.get_node_or_null(^"GameFeel")
		if feel != null:
			feel.call("on_hit", fighter.global_position, before - value, Color.WHITE, 0.6)

## Client: this fighter landed a hit; ask the host to apply it.
func report_hit(victim: Node3D, amount: float, push: Vector3, knockback: float, knockup: float, stun: float,
		color: Color, feel: float, knockdown: float, freeze: float) -> void:
	_report_hit.rpc_id(1, victim.get_path(), amount, push, knockback, knockup, stun, color, feel, knockdown, freeze)

@rpc("authority", "call_remote", "reliable")
func _report_hit(victim_path: NodePath, amount: float, push: Vector3, knockback: float, knockup: float, stun: float,
		color: Color, feel: float, knockdown: float, freeze: float) -> void:
	if not multiplayer.is_server():
		return
	var victim := get_node_or_null(victim_path) as Node3D
	if victim == null or victim == fighter:
		return
	# Light sanity checks: nothing absurd, and the victim was within reach of the attacker.
	amount = clampf(amount, 0.0, 150.0)
	if victim.global_position.distance_to(fighter.global_position) > 60.0:
		return
	hits_reported += 1
	var network := get_tree().root.get_node(^"Network")
	network.set("applying_remote_hit", true)
	DamageService.resolve_hit(victim, amount, fighter, push, knockback, knockup, stun, color, feel, knockdown, freeze)
	network.set("applying_remote_hit", false)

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
	if not is_multiplayer_authority():
		return
	hits_received += 1
	if not impulse.is_zero_approx() or stun > 0.0:
		fighter.apply_knockback(impulse, stun)
	if knockdown_seconds > 0.0:
		fighter.apply_knockdown(knockdown_seconds)
