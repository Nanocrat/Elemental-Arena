class_name DamageService
extends RefCounted
## Shared entry point for damage resolution; ability effects call this service.

static func apply_damage(target: Node, amount: float, source: Node = null) -> bool:
	if target == null or amount <= 0.0 or HealthComponent.is_damage_blocked():
		return false
	var health := target as HealthComponent
	if health == null:
		health = target.get_node_or_null("HealthComponent") as HealthComponent
	if health == null:
		return false
	if not can_damage(source, health):
		return false
	var element := _element_of(health.get_parent())
	if element != null:
		amount *= element.damage_taken
	# Overcharge and similar trade-offs: take extra damage while active.
	var owner_node := health.get_parent()
	if owner_node != null and owner_node.has_meta(&"damage_taken_bonus"):
		amount *= float(owner_node.get_meta(&"damage_taken_bonus"))
	var was_alive := health.is_alive()
	health.apply_damage(amount, source)
	# Props (breakable racks, the dojo gong) take hits but charge no ultimate or gauges.
	if was_alive and not is_structure(health.get_parent()):
		_charge_ultimate(source, amount * AbilityController.ULTIMATE_PER_DAMAGE_DEALT)
		_charge_gauge(source, amount, true)
		_charge_gauge(health.get_parent(), amount, false)
		var giver := ElementPassive.of(source)
		if giver != null:
			giver.dealt(amount)
		_charge_ultimate(health.get_parent(), amount * AbilityController.ULTIMATE_PER_DAMAGE_TAKEN)
	return true

## Signature gauges that fill from damage (Shadow's Umbra dealt, Earth's Fortitude taken).
static func _charge_gauge(node: Node, amount: float, dealt: bool) -> void:
	var fighter := find_movement(node)
	var abilities := fighter.get_node_or_null("AbilityController") as AbilityController if fighter != null else null
	if abilities == null:
		return
	# Online the host applies all damage; a fighter owned by another peer keeps its gauge there.
	var sync := fighter.get_node_or_null("NetSync") as NetworkFighterSync
	if fighter.net_puppet and sync != null:
		sync.send_gauge_damage(amount, dealt)
		return
	if dealt:
		abilities.add_gauge_for_damage_dealt(amount)
	else:
		abilities.add_gauge_for_damage_taken(amount)

static func _charge_ultimate(node: Node, amount: float) -> void:
	var fighter := find_movement(node)
	var abilities := fighter.get_node_or_null("AbilityController") as AbilityController if fighter != null else null
	if abilities != null and abilities.get_ability(AbilityController.ULTIMATE_ID) != null:
		abilities.add_ultimate_charge(amount)

## Damage plus knockback, hitstun and hit feedback. push_direction is the horizontal shove.
static func apply_hit(target: Node, amount: float, source: Node, push_direction: Vector3,
		knockback: float = 0.0, knockup: float = 0.0, stun: float = 0.0,
		color: Color = Color.WHITE, feel: float = 1.0) -> bool:
	return resolve_hit(target, amount, source, push_direction, knockback, knockup, stun, color, feel, 0.0, 0.0)

## Same as apply_hit, reading knockback/knockup/stun/feel/knockdown from an ability definition.
## direct_freeze encases the target in ice (only for direct hits, not splash).
static func apply_ability_hit(target: Node, amount: float, source: Node, push_direction: Vector3,
		definition: AbilityDefinition, color: Color = Color.WHITE, feel_scale: float = 1.0, direct_freeze: float = 0.0) -> bool:
	if definition == null:
		return resolve_hit(target, amount, source, push_direction, 0.0, 0.0, 0.0, color, feel_scale, 0.0, direct_freeze)
	# Basic attacks deal damage, their element's on-hit statuses and a short stun (D95): no launch, knockdown or shove.
	var landed: bool
	_hit_flipbook = definition.hit_flipbook
	_hit_flipbook_scale = definition.hit_flipbook_scale
	pending_extra_static = definition.extra_static_stacks
	pending_move = definition
	if definition.basic_attack:
		var lift := _air_combo_lift(target, source, definition)
		# How much is up to the move (auto_knockback / auto_hitstun_seconds).
		landed = resolve_hit(target, amount, source, push_direction, maxf(definition.auto_knockback, 1.0 if lift != 0.0 else 0.0), lift, maxf(definition.auto_hitstun_seconds, 0.42 if lift != 0.0 else 0.0), color,
			definition.hit_feel * feel_scale, 0.0, 0.0)
	else:
		landed = resolve_hit(target, amount, source, push_direction, definition.knockback_force,
			definition.knockup_force * (LAUNCH_GAIN if definition.knockup_force >= LAUNCH_KNOCKUP else 1.0),
			definition.hitstun_seconds, color, definition.hit_feel * feel_scale, definition.knockdown_seconds, direct_freeze)
	_hit_flipbook = &""
	_hit_flipbook_scale = 1.0
	pending_extra_static = 0
	pending_move = null
	if landed and definition.sword_move and not is_structure(target):
		var smith := find_movement(source)
		var forge := smith.get_node_or_null("AbilityController") as AbilityController if smith != null else null
		if forge != null:
			forge.add_temper()
	if landed and definition.extra_static_stacks > 0:
		apply_static(target, source, definition.extra_static_stacks, true)
	if landed and definition.heat_on_hit != 0.0:
		var fighter := find_movement(source)
		var abilities := fighter.get_node_or_null("AbilityController") as AbilityController if fighter != null else null
		if abilities != null:
			if definition.heat_on_hit < 0.0:
				abilities.cool_heat(-definition.heat_on_hit)
			else:
				abilities.add_heat(definition.heat_on_hit)
	return landed

## A blow of a longer string (D88): it holds the target in place for the next one.
static func apply_link_hit(target: Node, amount: float, source: Node, push_direction: Vector3, definition: AbilityDefinition, stun: float) -> bool:
	pending_move = definition
	var landed := resolve_hit(target, amount, source, push_direction, 1.2, 0.0, stun, definition.hit_color, definition.hit_feel * 0.7, 0.0, 0.0)
	pending_move = null
	return landed

## Air combos (D88): a basic attack thrown in the air at someone who is up there too keeps them up.
const AIR_COMBO_LIFT: float = 6.0

## The last blow of an air string (TechniqueDefinition.spikes) drives them into the ground instead.
const AIR_SPIKE: float = -24.0

static func _air_combo_lift(target: Node, source: Node, move: AbilityDefinition) -> float:
	var body := find_movement(target)
	var hitter := find_movement(source)
	if body == null or hitter == null or hitter.is_grounded() or not body.is_launched():
		return 0.0
	return AIR_SPIKE if move is TechniqueDefinition and (move as TechniqueDefinition).spikes else AIR_COMBO_LIFT

## The move whose hit is being resolved (null for ticks, blasts and other hits without one).
static var pending_move: AbilityDefinition
## Balance the current hit takes, when its move says so (heavies); otherwise worked out from the damage.
static var pending_strain: float = 0.0
## Online: what goes to the host with the hit, and what came with the one it is replaying. Below 0: the
## hit can't be caught.
static var strain_sent: float = 0.0
static var strain_received: float = 0.0
## Online: the hit the host is replaying came from a basic attack (Duelist.wear_out).
static var light_received: bool = false
## The last hit resolved was caught or slipped, not missed: the swing is done with that target.
static var intercepted: bool = false

static func _strain_of(amount: float) -> float:
	if pending_strain > 0.0:
		return pending_strain
	if pending_move == null:
		return 0.0
	return clampf(amount * 1.1, 5.0, 13.0) if pending_move.basic_attack else minf(amount * 0.8, 20.0)

## The hit flipbook of the ability whose hit is being resolved right now (set around the
## synchronous resolve_hit call in apply_ability_hit; empty for every other hit).
static var _hit_flipbook: StringName = &""
static var _hit_flipbook_scale: float = 1.0
## Its extra Static stacks, set the same way: a client sends them along with the hit, since only
## the host can apply them (see Network.route_hit).
static var pending_extra_static: int = 0

## Frostbind payoff: extra damage the first time a frozen fighter is hit (plus a knockdown).
const SHATTER_BONUS_DAMAGE: float = 14.0
const SHATTER_KNOCKDOWN: float = 1.0
## Air's juggle bonus stops growing after this much airtime.
const JUGGLE_CAP_SECONDS: float = 2.0
## Damage an armoured (Fortitude) fighter still takes.
const ARMOR_DAMAGE_TAKEN: float = 0.8

## A hit that throws at least this high can be chased (Duelist.try_chase).
const LAUNCH_KNOCKUP: float = 7.0
## Every launch goes this much higher than its move says (D93): room for a fight up there.
const LAUNCH_GAIN: float = 1.25

const ROUTE_APPLY: int = 0
const ROUTE_SENT: int = 1
const ROUTE_DROP: int = 2

## Every direct hit goes through here. Online, the attacker's own machine decides whether a
## hit landed (so it feels instant for both players) and the host applies it (see Network.route_hit).
static func resolve_hit(target: Node, amount: float, source: Node, push_direction: Vector3,
		knockback: float, knockup: float, stun: float, color: Color, feel: float,
		knockdown: float, freeze: float) -> bool:
	intercepted = false
	if target == null:
		return false
	var downed := find_movement(target)
	if downed != null and downed.is_down_protected():
		return false
	var tree := Engine.get_main_loop() as SceneTree
	var network := tree.root.get_node_or_null(^"Network") if tree != null else null
	# True when the host replays a client's hit. Whatever the attacker's machine already worked into
	# the numbers (its own buffs, a shatter) must not be added again.
	var replaying := network != null and bool(network.get("applying_remote_hit"))
	if not replaying:
		# Self-buffs on the attacker (Fire's Kindle).
		var buffed := find_movement(source)
		if buffed != null:
			amount *= float(buffed.get_meta(&"damage_dealt_bonus", 1.0))
	var struck := HealthComponent.find_on(target)
	if struck != null and is_structure(struck.get_parent()):
		# A prop: plain damage only (no counters, guards, statuses or knockback), routed online like any hit.
		if network != null:
			var structure_route := int(network.call("route_hit", target, amount, source, push_direction,
				0.0, 0.0, 0.0, color, feel, 0.0, 0.0))
			if structure_route != ROUTE_APPLY:
				return structure_route == ROUTE_SENT
		return apply_damage(target, amount, source)
	# A catch turns the blow aside, a last-moment dodge slips it (Duelist, D88).
	var catchable := strain_received >= 0.0 if replaying else pending_move != null and pending_move.catchable and not pending_move is UltimateDefinition
	var duel := Duelist.of(target)
	var hitter := find_movement(source)
	var decides := hitter != null and (replaying or not hitter.net_puppet)
	if duel != null and decides and hitter != duel.fighter and can_damage(source, struck) and duel.intercepts(hitter, amount, catchable):
		intercepted = true
		return false
	var hitter_duel := Duelist.of(source) if decides and not replaying else null
	if hitter_duel != null and pending_move != null and hitter != find_movement(target):
		amount *= hitter_duel.take_still_gain()
	if not replaying and pending_move != null and can_damage(source, struck) and hitter != find_movement(target):
		var own := ElementPassive.of(source)
		if own != null:
			amount *= own.dealing(find_movement(target), pending_move)
	var strain := absf(strain_received) if replaying else _strain_of(amount)
	strain_sent = strain if catchable else -maxf(strain, 0.001)
	var light := light_received if replaying else pending_move != null and pending_move.basic_attack
	# Counter Surge: a fighter attacking someone mid-counter gets countered instead.
	var countering := find_movement(target)
	var attacker := find_movement(source)
	if countering != null and attacker != null and attacker != countering and countering.has_meta(&"counter"):
		var counter: Object = countering.get_meta(&"counter")
		if is_instance_valid(counter):
			counter.call("trigger", attacker)
			return false
	# A raised guard softens hits from the front: anyone's own (Duelist, D91), or a held shield.
	var on_guard := false
	var guarded_fighter := find_movement(target)
	if guarded_fighter != null and guarded_fighter.has_meta(&"guard"):
		var source_3d := find_movement(source) as Node3D
		if source_3d == null:
			source_3d = source as Node3D
		if source_3d != null and is_instance_valid(source_3d):
			var guard: Dictionary = guarded_fighter.get_meta(&"guard")
			var to_source := source_3d.global_position - guarded_fighter.global_position
			to_source.y = 0.0
			if to_source.length_squared() > 0.01 and to_source.normalized().dot(guard["forward"]) >= float(guard["cos"]):
				# A client leaves this to the host's replay of its hit, so it counts once.
				if guard.has("duel"):
					if duel != null and not HealthComponent.is_damage_blocked() and can_damage(source, struck):
						var heated := find_movement(source)
						var held := duel.take_on_guard(heated, strain, catchable, _goes_through_guards(heated))
						amount *= held.x
						strain = held.y
						knockback *= 0.35
						knockup = 0.0
						stun = 0.0
						knockdown = 0.0
						freeze = 0.0
						on_guard = true
				elif not HealthComponent.is_damage_blocked():
					var keep := 1.0 - float(guard["reduction"])
					amount *= keep
					knockback *= keep
					knockup *= keep
					stun *= keep
					knockdown = 0.0
					freeze = 0.0
				Vfx.burst(guarded_fighter.global_position + Vector3.UP * 1.1 + to_source.normalized() * 0.9, Color(0.85, 0.9, 1.0), 10, 4.0, 0.06, 0.3, -6.0, to_source.normalized(), 60.0)
	# Water's ice only freezes a Wet target (and dries it); a dry one is just chilled.
	# A client still sends the freeze: the host knows best who is Wet, and only it can chill.
	var sent_freeze := freeze
	freeze = _water_freeze(target, source, freeze, can_damage(source, HealthComponent.find_on(target)))
	# Air's juggle: the longer the enemy has been in the air, the harder it hits, and up they stay.
	# Not skipped on a replay: a client leaves the damage to the host (_airtime_of), so it counts once.
	var juggler := _element_of(source) if source != null else null
	var airborne := find_movement(target)
	if juggler != null and juggler.juggle_bonus > 0.0 and airborne != null and airborne.is_launched() and can_damage(source, HealthComponent.find_on(target)):
		amount *= 1.0 + minf(_airtime_of(airborne), JUGGLE_CAP_SECONDS) * juggler.juggle_bonus
		knockup = maxf(knockup, juggler.juggle_lift)
	# Earth's Fortitude armour: the hit still lands (a little softer) but can't move or stagger him.
	# Not skipped on a replay either: a client leaves it all to the host, so it counts once.
	var armored := find_movement(target)
	if armored != null and GameClock.now_msec() < int(armored.get_meta(&"armor_until", 0)) and can_damage(source, HealthComponent.find_on(target)):
		if not HealthComponent.is_damage_blocked():
			amount *= ARMOR_DAMAGE_TAKEN
			knockback = 0.0
			knockup = 0.0
			stun = 0.0
			knockdown = 0.0
		Vfx.burst(armored.global_position + Vector3.UP * 1.2, Color(0.85, 0.7, 0.45), 12, 6.0, 0.06, 0.25, -10.0, Vector3.UP, 120.0, true)
	# Earth's stone coat (or whatever else the victim's passive puts in the way), where the damage is applied.
	var coat := ElementPassive.of(target)
	if coat != null and not on_guard and hitter != null and not HealthComponent.is_damage_blocked() and can_damage(source, struck):
		var kept := coat.taking(amount, (stun > 0.0 and not light) or knockdown + freeze > 0.0 or knockback + knockup > 6.0, hitter)
		if kept < 1.0:
			amount *= kept
			knockback = 0.0
			knockup = 0.0
			stun = 0.0
			knockdown = 0.0
			freeze = 0.0
	# A long combo wears thin (Duelist.wear_out, D90), counted once, where the damage is applied.
	if duel != null and hitter != null and not HealthComponent.is_damage_blocked() and can_damage(source, struck):
		var left := duel.wear_out(amount, maxf(stun, knockdown) + freeze, light)
		if light and stun > 0.0 and left.y <= 0.0 and knockup == 0.0:
			knockback = 0.0   # a worn-out light is only damage: it doesn't stop them in their tracks either
		amount *= left.x
		stun *= left.y
		freeze *= left.y
		knockdown *= left.y
		knockup *= maxf(left.y, 0.35) if left.y < 1.0 else 1.0
	# Hitting a frozen fighter shatters the ice: bonus damage and a knockdown, once per freeze.
	# (A hit the host is replaying already includes the bonus; it just breaks the ice there.)
	var frozen_health := HealthComponent.find_on(target)
	if frozen_health != null and not on_guard and freeze <= 0.0 and can_damage(source, frozen_health):
		var status := frozen_health.get_parent().get_node_or_null("StatusEffects") as StatusEffects
		if status != null and status.frozen_left > 0.0:
			if replaying:
				status.shatter()
			elif status.try_shatter():
				var shatterer := _element_of(source)
				var bonus := SHATTER_BONUS_DAMAGE
				if shatterer != null and shatterer.shatter_bonus > 0.0:
					# Water's Shatter: more damage and a launch instead of a knockdown, Ice refilled.
					bonus = shatterer.shatter_bonus
					knockup = maxf(knockup, shatterer.shatter_launch)
					var water_body := find_movement(source)
					if water_body != null:
						water_body.refill_ice_rail()
				else:
					knockdown = maxf(knockdown, SHATTER_KNOCKDOWN)
				amount += bonus
				if tree != null:
					Vfx.damage_number((frozen_health.get_parent() as Node3D).global_position + Vector3.UP * 2.3, bonus, Color(0.7, 0.95, 1.0))
	if network != null:
		var route := int(network.call("route_hit", target, amount, source, push_direction, knockback, knockup, stun, color, feel, knockdown, sent_freeze if HealthComponent.is_damage_blocked() else freeze))
		if route == ROUTE_SENT:
			var sent_body := find_movement(target)
			if sent_body != null:
				sent_body.register_down_hit()
			if hitter_duel != null:
				hitter_duel.note_hit(pending_move, target, knockup >= LAUNCH_KNOCKUP)
			# The attacker's own machine shows its hit right away (the host applies the damage).
			play_hit_visuals(_victim_of(target), source, amount, feel, push_direction, true)
			return true
		if route == ROUTE_DROP:
			# A puppet's replayed hit: this machine never applies it, but still shows it (the
			# host shows it when the owner's report arrives, so it skips the replay).
			if bool(network.call("shows_dropped_hit", target, source)):
				play_hit_visuals(_victim_of(target), source, amount, feel, push_direction, false)
			return false
	if not apply_damage(target, amount, source):
		return false
	var body := find_movement(target)
	if body != null:
		body.register_down_hit()
	if hitter_duel != null:
		hitter_duel.note_hit(pending_move, target, knockup >= LAUNCH_KNOCKUP)
	if duel != null:
		duel.strain(strain)
	var target_3d := target as Node3D
	var target_element := _element_of(target)
	var keep := 1.0 - (target_element.knockback_resistance if target_element != null else 0.0)
	knockback *= keep
	knockup *= keep
	stun *= keep
	_apply_burn(target, source)
	_apply_wet(target, source)
	apply_static(target, source, 0)
	_apply_dread(target, source)
	if body != null and (knockback > 0.0 or knockup != 0.0):
		push_direction.y = 0.0
		var impulse := push_direction.normalized() * knockback if not push_direction.is_zero_approx() else Vector3.ZERO
		impulse.y = knockup
		body.apply_knockback(impulse, stun)
	if body != null and knockdown > 0.0:
		body.apply_knockdown(knockdown * keep)
	if freeze > 0.0:
		var health := HealthComponent.find_on(target)
		if health != null and health.is_alive():
			StatusEffects.for_target(health.get_parent()).apply_freeze(freeze)
	if target_3d != null:
		var hit_kit: ElementDefinition = _element_of(source) if source != null and is_instance_valid(source) else null
		var feel_node := tree.root.get_node_or_null(^"GameFeel") if tree != null else null
		if feel_node != null:
			feel_node.call("on_hit", target_3d.global_position, amount, color, feel,
					hit_kit.hit_shake_scale if hit_kit != null else 1.0)
			if feel > 0.0 and hit_kit == null:   # a hazard: fighters' blows draw their own (HitFx)
				Vfx.burst(target_3d.global_position + Vector3.UP, color, 10, 5.0, 0.07, 0.3, -4.0)
			if feel > 0.0:
				feel_node.call("report_hit_dealt", source, target_3d.global_position, amount)
		play_hit_visuals(target_3d, source, amount, feel, push_direction, true)
	return true

## A landed hit's visuals and sound, without any damage: the impact (HitFx), an ability's own hit
## flipbook, the ground mark and the element's impact sound; the white screen flash only when
## `local` (this machine's own hit or a hit on it). Used on the normal path and for online hits
## this machine doesn't apply (see route_hit).
static func play_hit_visuals(target_3d: Node3D, source: Node, amount: float, feel: float,
		push_direction: Vector3 = Vector3.ZERO, local: bool = true) -> void:
	if target_3d == null or not target_3d.is_inside_tree():
		return
	var tree := target_3d.get_tree()
	var hit_kit: ElementDefinition = _element_of(source) if source != null and is_instance_valid(source) else null
	var feel_node := tree.root.get_node_or_null(^"GameFeel")
	# An ability with its own hit flipbook (Lightning's autos) shows it on every landed hit.
	if _hit_flipbook != &"" and feel > 0.0:
		FlipbookFx.play(_hit_flipbook, target_3d.global_position + Vector3.UP * 1.0, clampf(1.0 + amount * 0.06, 1.0, 2.0) * _hit_flipbook_scale)
	if feel > 0.0:
		HitFeel.land(target_3d, source, amount, push_direction, pending_move)
	# Every landed hit plays its impact: the shared tier by strength plus the element's accent.
	if hit_kit != null and amount > 0.0 and feel > 0.0:
		HitFx.play(hit_kit.element_id, target_3d.global_position, amount, push_direction)
	if hit_kit != null and amount >= 6.0:
		if local and feel_node != null and feel > 0.0 and hit_kit.hit_flash > 0.0:
			feel_node.call("screen_flash", hit_kit.hit_flash * clampf(amount / 20.0, 0.35, 1.0) * minf(feel, 1.0))
		# Heavy hits leave the element's mark on the ground under the target (ElementFx MARK tier).
		if amount >= ElementFx.MARK_MIN_DAMAGE and feel > 0.0:
			var ground := CombatQuery.ground_below(target_3d, target_3d.global_position + Vector3.UP * 0.5, null, 0.0, 4.0)
			if not ground.is_empty():
				ElementFx.mark(hit_kit.element_id, ground.position as Vector3, clampf(0.9 + amount * 0.025, 1.0, 2.0))
		# Each element's own impact under the shared hit sound, so hits are recognisable by ear.
		Sound.play(ELEMENT_IMPACT_SOUNDS.get(hit_kit.element_id, &""), target_3d.global_position + Vector3.UP, -4.0)

## The fighter (health owner) a hit on `target` lands on, or `target` itself.
static func _victim_of(target: Node) -> Node3D:
	var health := HealthComponent.find_on(target)
	var victim := health.get_parent() as Node3D if health != null else null
	return victim if victim != null else target as Node3D

const ELEMENT_IMPACT_SOUNDS: Dictionary = {&"fire": &"fire_impact", &"water": &"water_impact", &"earth": &"rock_crack",
	&"air": &"air_impact", &"lightning": &"zap", &"shadow": &"shadow_impact", &"steel": &"metal_impact"}

## Water: every hit soaks the target (see ElementDefinition "Wet").
static func _apply_wet(target: Node, source: Node) -> void:
	var element := _element_of(source) if source != null else null
	if element == null or element.wet_seconds <= 0.0:
		return
	var health := HealthComponent.find_on(target)
	if health != null and health.is_alive():
		StatusEffects.for_target(health.get_parent()).apply_wet(element.wet_seconds)

## Water's freeze rule: returns the freeze to apply. A Wet target freezes (and dries); a dry
## one is chilled instead. Other elements' freezes are untouched.
static func _water_freeze(target: Node, source: Node, freeze: float, hostile: bool) -> float:
	if freeze <= 0.0 or not hostile:
		return freeze
	var element := _element_of(source) if source != null else null
	if element == null or not element.freeze_needs_wet:
		return freeze
	var health := HealthComponent.find_on(target)
	if health == null:
		return 0.0
	var status := StatusEffects.for_target(health.get_parent())
	if status.is_wet():
		status.dry()
		return freeze
	status.apply_slow(element.chill_slow, element.chill_seconds)
	return 0.0

## Seconds `body` has been in the air since its launch, for Air's juggle. A fighter another peer
## controls streams it; a client reads 0, because the host adds the bonus to its hit.
static func _airtime_of(body: CharacterMovement) -> float:
	if not body.net_puppet:
		return body.get_airtime()
	var sync := body.get_node_or_null("NetSync") as NetworkFighterSync
	return sync.get_airtime() if sync != null and not HealthComponent.is_damage_blocked() else 0.0

## Fire's Heat passive bonus: every hit sets the target alight briefly.
static func _apply_burn(target: Node, source: Node) -> void:
	if source == null:
		return
	var element := _element_of(source)
	if element == null or element.burn_seconds <= 0.0:
		return
	var health := HealthComponent.find_on(target)
	if health == null or not health.is_alive():
		return
	StatusEffects.for_target(health.get_parent()).apply_burn(source, element.burn_seconds, element.burn_tick_damage, element.burn_tick_interval)

## Lightning's Static: hits stack charge on the target until it discharges.
static func apply_static(target: Node, source: Node, extra: int, extra_only: bool = false) -> void:
	if source == null:
		return
	var element := _element_of(source)
	if element == null or element.static_per_hit <= 0:
		return
	var health := HealthComponent.find_on(target)
	if health == null or not health.is_alive():
		return
	var stacks := extra + (0 if extra_only else element.static_per_hit)
	if stacks > 0:
		StatusEffects.for_target(health.get_parent()).add_static(source, stacks, element)

## Shadow's Dread: hits stack Dread on the target (see StatusEffects.add_dread).
static func _apply_dread(target: Node, source: Node) -> void:
	var element := _element_of(find_movement(source)) if source != null else null
	if element == null or element.dread_per_hit <= 0:
		return
	# From the front his blows are only blows (UnseenPassive, D91).
	if element.passive_id == &"unseen" and not UnseenPassive.is_behind(find_movement(source), find_movement(target)):
		return
	var health := HealthComponent.find_on(target)
	if health != null and health.is_alive():
		StatusEffects.for_target(health.get_parent()).add_dread(element.dread_per_hit, element)

## Steel's blade while White-Hot.
static func _goes_through_guards(attacker: CharacterMovement) -> bool:
	var blade := ElementPassive.of(attacker) as WhiteHotPassive
	return blade != null and blade.is_hot()

static func _element_of(node: Node) -> ElementDefinition:
	if node == null:
		return null
	var abilities := node.get_node_or_null("AbilityController") as AbilityController
	return abilities.get_element() if abilities != null else null

## True for damageable props (group "structures": DojoBreakable racks, DojoGong), not fighters.
static func is_structure(node: Node) -> bool:
	return node != null and node.is_in_group(&"structures")

static func find_movement(node: Node) -> CharacterMovement:
	var current := node
	while current != null:
		if current is CharacterMovement:
			return current as CharacterMovement
		current = current.get_parent()
	return null

## False when source and target share a non-zero team (no friendly fire, no self-hits).
static func can_damage(source: Node, target_health: HealthComponent) -> bool:
	if target_health != null and is_untargetable(target_health.get_parent()):
		return false
	if source == null or target_health == null:
		return true
	var source_health := HealthComponent.find_on(source)
	if source_health == null:
		return true
	if source_health == target_health:
		return false
	return source_health.team_id == 0 or source_health.team_id != target_health.team_id

## True while a fighter can't be hit or targeted at all (Shadow Meld: sunk into the ground).
static func is_untargetable(node: Node) -> bool:
	return node != null and bool(node.get_meta(&"untargetable", false))
