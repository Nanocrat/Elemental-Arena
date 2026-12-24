class_name TechniqueExecutor
extends SignatureExecutor
## Plays a TechniqueDefinition: its beats on time, on every machine. The fighter's own machine moves the body and decides
## what lands; the others show the same beats.

enum Phase { MAIN, HELD, RELEASED, WAITING, AGAIN }

const DROP_LIMIT: float = 1.4

var tech: TechniqueDefinition
var phase: Phase = Phase.MAIN
var danger_center: Vector3
var danger_radius: float = 0.0
var power: float = 1.0
var _aim: AimContext
var _forward: Vector3 = Vector3.FORWARD
var _spot: Vector3
var _target: CharacterMovement
var _mark: Node3D
var _mark_at: Vector3
var _shot_at: Vector3
var _shots: Array[TechniqueShot] = []
var _queue: Array[Dictionary] = []
var _next: int = 0
var _clock: float = 0.0
var _length: float = 0.6
var _struck_once: bool = false
var _blows: Dictionary = {}
var _lunge: Dictionary = {}
var _lunged: float = 0.0
var _touch: Dictionary = {}
var _touch_left: float = 0.0
var _touched: Dictionary = {}
var _dropping: bool = false
var _drop_age: float = 0.0
var _warning: Node3D
var _undo: Array[Callable] = []
var _absorbed: float = 0.0
var _mirror_left: float = 0.0

func activate(aim: AimContext) -> bool:
	tech = definition as TechniqueDefinition
	if not ready_up(aim) or tech == null:
		return false
	_take_aim(aim)
	add_to_group(&"danger_zone")
	if tech.uses_gauge:
		_spend_gauge()
	if AbilityController.is_ultimate(tech.ability_id):
		VfxSpawner.play_at("%s/ultimate" % DuelFx.element_id(body), body.global_position, 1.0)
		GameFeel.ultimate_screen(DuelFx.element_id(body), tech.duration + 0.4)
	if tech.hold_max > 0.0:
		phase = Phase.HELD
		_play(tech.beats, tech.hold_max)
		body.speed_multiplier = tech.hold_speed
		_undo.append(func() -> void: body.speed_multiplier = 1.0)
		return true
	if tech.ability_id == DuelMoveset.ANSWER:
		# The answer waits for the dash that brings it there (Duelist.take_answer).
		(func() -> void: _clock = -clampf(body.global_position.distance_to(aim.target_position) / Duelist.RUSH_SPEED - 0.05, 0.0, 0.35)).call_deferred()
	var airborne := not body.is_grounded() and not tech.air_beats.is_empty()
	_play(tech.air_beats if airborne else tech.beats, tech.duration)
	if airborne and tech.air_animation != &"":
		act.call_deferred(tech.air_animation, tech.cast_animation_speed)
	_brace(tech.duration)
	return true

var _charged: float = 1.0

func _spend_gauge() -> void:
	var passive := ElementPassive.of(body)
	if passive != null:
		_charged = 1.0 + passive.spend(tech)
		return
	var abilities := body.get_node_or_null("AbilityController") as AbilityController
	if abilities == null or not abilities.uses_gauge():
		return
	if abilities.get_element().gauge_source == ElementDefinition.GaugeSource.MOVING:
		_charged = 1.0 + abilities.spend_gauge()
	elif abilities.get_gauge_fraction() >= 0.99:
		abilities.spend_gauge()
		ShadowFx.fade(body, 2.0)

func _brace(seconds: float) -> void:
	body.begin_swing(tech.steady, seconds)
	body.face_direction(_forward, seconds)
	if not tech.trail_bones.is_empty():
		DuelFx.trail(body, tech.trail_bones, seconds, tech.tint, tech.trail_width)

func _take_aim(aim: AimContext) -> void:
	_aim = aim
	var way := aim.target_position - body.global_position if aim.has_target_position else aim.direction
	way = flat(way)
	_forward = way.normalized() if way.length_squared() > 0.01 else flat(-body.global_basis.z).normalized()
	var picked := aim.hit_node as CharacterMovement
	if picked == null or picked == body:
		picked = AutoAim.find_blow_target(body, _forward, maxf(tech.reach, 4.0), tech.pick_cone) if tech.basic_attack \
			else AutoAim.find_target(body, _forward, maxf(tech.reach, 4.0), tech.pick_cone)
	_target = picked
	if _target != null and flat(_target.global_position - body.global_position).length_squared() > 0.05:
		_forward = flat(_target.global_position - body.global_position).normalized()
	var wanted := aim.target_position if aim.has_target_position else body.global_position + _forward * tech.spot_range * 0.7
	if _target != null and not aim.has_target_position:
		wanted = _target.global_position
	var away := flat(wanted - body.global_position)
	var spot := body.global_position + away.limit_length(tech.spot_range)
	spot.y = wanted.y if away.length() <= tech.spot_range else body.global_position.y
	_spot = ground(spot + Vector3.UP * 0.4)

## Starts a timeline.
func _play(timeline: Array[Dictionary], seconds: float) -> void:
	_queue.clear()
	for beat in timeline:
		for index in range(int(beat.get("rep", 1))):
			var copy := beat.duplicate()
			copy.t = float(beat.get("t", 0.0)) + index * float(beat.get("gap", 0.1))
			for key: String in ["f", "x", "u", "s", "r", "yaw", "dmg", "size", "h"]:
				if beat.has(key + "_step"):
					copy[key] = float(beat.get(key, 0.0)) + index * float(beat[key + "_step"])
			_queue.append(copy)
	_queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.t) < float(b.t))
	_next = 0
	_clock = 0.0
	_length = seconds

# --- What others ask --------------------------------------------------------------------

func is_charging() -> bool:
	return phase == Phase.HELD

func is_winding_up() -> bool:
	return tech != null and not _struck_once and phase in [Phase.MAIN, Phase.RELEASED] and _next_blow() >= 0

func _next_blow() -> int:
	for index in range(_next, _queue.size()):
		if _queue[index].do in ["hit", "shot"]:
			return index
	return -1

func seconds_to_impact() -> float:
	var index := _next_blow()
	if index < 0 or _queue[index].do != "hit" or phase in [Phase.HELD, Phase.WAITING]:
		return INF
	return float(_queue[index].t) - _clock

## Buffs and steps without a blow are over this soon.
const COMMIT_LEAST: float = 0.3
## A shot that has left the hand holds the thrower this much longer.
const THROWN: float = 0.12
var _hover_left: float = 0.0
var _connected: bool = false
var _fumbled: bool = false

func commits() -> bool:
	if tech == null or tech.basic_attack or phase == Phase.WAITING:
		return false
	if phase == Phase.HELD or AbilityController.is_ultimate(tech.ability_id) or _next_blow() >= 0:
		return true
	if _clock >= _length:
		return false
	if _fumbled:
		return true
	if _connected:
		return false
	var last := {}
	for beat in _queue:
		if beat.do in ["hit", "shot", "zone", "beam"]:
			last = beat
	if last.is_empty():
		return _clock < COMMIT_LEAST
	return last.do == "hit" or _clock < float(last.t) + THROWN

func has_connected() -> bool:
	return _connected and not _fumbled

func has_fumbled() -> bool:
	return _fumbled

func fumble() -> void:
	_fumbled = true

func threat_range() -> float:
	var index := _next_blow()
	if index < 0:
		return 0.0
	return float(_queue[index].get("reach", 0.0)) + float(_queue[index].get("r", 1.0)) + 1.0

func can_recast() -> bool:
	if tech == null or tech.again.is_empty() or phase not in [Phase.MAIN, Phase.WAITING] or age < tech.again_from or age > tech.again_until:
		return false
	if tech.again_needs_shot and _live_shots().is_empty():
		return false
	return not tech.again_needs_mark or is_instance_valid(_mark)

func follow_up() -> StringName:
	if not can_recast():
		return &""
	if tech.again_needs_shot and _target != null:
		return &"recast" if randf() < 0.3 else &""
	return &"recast" if not enemies(body.global_position, maxf(tech.reach, 5.0)).is_empty() else &""

func recast(aim: AimContext) -> void:
	_take_aim(aim)
	phase = Phase.AGAIN
	_struck_once = false
	_connected = false
	_fumbled = false
	_play(tech.again, tech.again_duration)
	_brace(tech.again_duration)
	act(tech.follow_animation, tech.follow_animation_speed)
	Sound.play(tech.cast_sound, body.global_position + Vector3.UP, tech.cast_sound_volume_db)

func release(aim: AimContext) -> void:
	if phase != Phase.HELD or tech == null:
		return
	var fraction := clampf(age / maxf(tech.hold_max, 0.05), 0.0, 1.0)
	power = lerpf(tech.min_power, 1.0, fraction)
	if fraction >= 0.95:
		power = 1.0
	power *= _charged
	_undo_all()
	phase = Phase.RELEASED
	if aim != null:
		_take_aim(aim)
	_play(tech.release_beats, tech.release_duration)
	_brace(tech.release_duration)
	act(tech.release_animation, tech.follow_animation_speed)

# --- Time -------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if tech == null:
		return
	if not is_instance_valid(body) or not body.is_inside_tree():
		finish()
		return
	delta = paced(delta)
	age += delta
	if not body.net_puppet and body.is_staggered() and not tech.unbreakable and phase != Phase.WAITING:
		_break_off()
		return
	if phase == Phase.HELD:
		_hold()
		if tech == null:
			return
	_update_touch(delta)
	_update_mirror(delta)
	if _hover_left > 0.0:
		_hover_left -= delta
		if not body.net_puppet and not _dropping:   # stays where it rose to
			body.hang(0.05)
			body.velocity = body.velocity.lerp(Vector3.UP * 0.4, 1.0 - exp(-7.0 * delta))
	if _dropping:
		_fall(delta)
		return
	_clock += delta
	_update_lunge(delta)
	while tech != null and not _dropping and _next < _queue.size() and _clock >= float(_queue[_next].t):
		_next += 1
		_do(_queue[_next - 1])
	if tech == null or _next < _queue.size() or _clock < _length:
		return
	if phase == Phase.HELD:
		release(_live_aim())
	elif phase in [Phase.MAIN, Phase.WAITING] and not tech.again.is_empty() and age < tech.again_until \
			and not (tech.again_needs_shot and _live_shots().is_empty()):
		if phase == Phase.MAIN:
			phase = Phase.WAITING
			danger_radius = 0.0
	else:
		finish()

func _live_aim() -> AimContext:
	var provider := body.get_node_or_null("AimProvider") as AimProvider
	if provider == null or body.net_puppet:
		return AimContext.new(body.global_position + Vector3.UP * 1.3, flat(-body.global_basis.z).normalized())
	return provider.get_aim_context()

func _hold() -> void:
	var aim := _live_aim()
	var way := flat(aim.target_position - body.global_position if aim.has_target_position else aim.direction)
	if way.length_squared() > 0.01:
		_forward = way.normalized()
		body.face_direction(_forward, 0.2)

func _break_off() -> void:
	var combo := body.get_node_or_null("BasicAttackComboController") as BasicAttackComboController
	if combo != null and is_winding_up():
		combo.wind_up_cut.emit(definition.ability_id)
	body.end_swing()
	finish()

func finish() -> void:
	if tech == null and _is_complete:
		return
	_undo_all()
	if is_instance_valid(_warning):
		_warning.queue_free()
	if _dropping and is_instance_valid(body):
		var rig := DuelFx.rig_of(body)
		if rig != null:
			rig.pause_pose(false)
	tech = null
	super.finish()

func _exit_tree() -> void:
	_undo_all()

func _undo_all() -> void:
	var list := _undo.duplicate()
	_undo.clear()
	if is_instance_valid(body):
		for step: Callable in list:
			step.call()

# --- Beats ------------------------------------------------------------------------------

func _live_shots() -> Array[TechniqueShot]:
	var live: Array[TechniqueShot] = []
	for shot: Variant in _shots:
		if is_instance_valid(shot) and not (shot as TechniqueShot).is_queued_for_deletion():
			live.append(shot)
	_shots = live
	return live

func at(beat: Dictionary) -> Vector3:
	var base := body.global_position
	match String(beat.get("from", "me")):
		"spot": base = _spot
		"target": base = _target.global_position if is_instance_valid(_target) else _spot
		"mark": base = _mark.global_position if is_instance_valid(_mark) else _mark_at
		"shot":
			var live := _live_shots()
			base = live[live.size() - 1].global_position if not live.is_empty() else _shot_at
	var side := _forward.cross(Vector3.UP)
	var place := base + _forward * float(beat.get("f", 0.0)) + side * float(beat.get("x", 0.0))
	if bool(beat.get("floor", false)):
		place = ground(place + Vector3.UP)
	return place + Vector3.UP * float(beat.get("u", 0.0))

## The move's definition with this beat's own reaction numbers.
func blow(beat: Dictionary) -> AbilityDefinition:
	var key := "%s|%s|%s|%s|%s|%s|%s" % [beat.get("kb"), beat.get("ku"), beat.get("stun"), beat.get("kd"), beat.get("freeze"), beat.get("feel"), beat.get("id")]
	if not _blows.has(key):
		var copy := definition.duplicate() as AbilityDefinition
		copy.knockback_force = float(beat.get("kb", definition.knockback_force))
		copy.knockup_force = float(beat.get("ku", definition.knockup_force))
		copy.hitstun_seconds = float(beat.get("stun", definition.hitstun_seconds))
		copy.knockdown_seconds = float(beat.get("kd", definition.knockdown_seconds))
		copy.freeze_seconds = float(beat.get("freeze", 0.0))
		copy.hit_feel = float(beat.get("feel", definition.hit_feel))
		_blows[key] = copy
	return _blows[key]

func _do(beat: Dictionary) -> void:
	if bool(beat.get("full", false)) and power < _charged - 0.01:
		return
	match String(beat.do):
		"hit": _hit(beat)
		"shot": _throw(beat)
		"zone": TechniqueZone.open(self, beat, at(beat), power)
		"dash": _dash(beat)
		"lunge":
			_lunge = beat
			_lunged = 0.0
		"leap":
			body.refund_air_jump()
			if not body.net_puppet:
				var way := _way(String(beat.get("dir", "aim")))
				body.launch(way * float(beat.get("ahead", 0.0)) + Vector3.UP * float(beat.get("up", 9.0)))
		"hang": body.hang(float(beat.get("secs", 0.3)))
		"hover": _hover_left = float(beat.secs)
		"drop":
			_dropping = true
			_drop_age = 0.0
			_lunge = beat
			var rig := DuelFx.rig_of(body)
			if rig != null:
				rig.pause_pose(true)
		"blink": _blink(beat)
		"prop":
			var prop := TechniqueProps.perform(StringName(beat.mesh), at(beat), float(beat.get("size", 1.0)) * (power if tech.hold_max > 0.0 else 1.0), _forward.rotated(Vector3.UP, deg_to_rad(float(beat.get("yaw", 0.0)))), beat)
			if prop != null and beat.has("clear"):
				_props.append(prop)
		"fx": DuelFx.draw(body, _forward.rotated(Vector3.UP, deg_to_rad(float(beat.get("yaw", 0.0)))), beat, at(beat))
		"ring": Vfx.ring(at(beat), float(beat.get("r", 2.0)), tech.tint, float(beat.get("secs", 0.35)), 0.25, DuelFx.element_id(body))
		"warn": _warn(beat)
		"sound": Sound.play(StringName(beat.id), at(beat) + Vector3.UP, float(beat.get("db", 0.0)), 0.06)
		"shake": GameFeel.shake(float(beat.get("s", 0.3)), at(beat))
		"clip": act(StringName(beat.id), float(beat.get("speed", 1.0)))
		"arc": LightningArc.strike(at(beat), at(beat.get("to", {"f": 2.0, "u": 1.0})), tech.tint, float(beat.get("secs", 0.15)), float(beat.get("w", 0.05)))
		"beam": _beam(beat)
		"wear": _wear(beat)
		"clear":
			for prop: Variant in _props:
				if is_instance_valid(prop):
					(prop as Node3D).queue_free()
			_props.clear()
		"decoy": TechniqueProps.decoy(body, float(beat.secs))
		"vent":
			var abilities := body.get_node_or_null("AbilityController") as AbilityController
			var embers := ElementPassive.of(body)
			if embers != null:
				power *= 1.0 + embers.spend(tech)
			elif abilities != null:
				power *= 1.0 + 0.5 * abilities.get_heat_fraction()
				abilities.vent_heat()
		"grow":
			var sword := body.find_children("*", "SteelGreatsword", true, false)
			if not sword.is_empty():
				(sword[0] as SteelGreatsword).grow(float(beat.by), float(beat.secs))
		"armor": body.set_meta(&"armor_until", GameClock.now_msec() + int(float(beat.secs) * 1000.0))
		"fade": ShadowFx.fade(body, float(beat.secs))
		"hide": _hide(float(beat.secs))
		"shell": _shell(beat)
		"mirror": _mirror_left = float(beat.secs)
		"buff": TechniqueBuff.give(body, beat, tech.tint)
		"heal":
			var health := HealthComponent.find_on(body)
			if health != null:
				health.heal(float(beat.hp))
		"recall":
			for shot in _live_shots():
				shot.recall()
		"burst":
			for shot in _live_shots():
				shot.burst_now()
		"stamp": DuelFx.stamp(body, String(beat.id), tech.tint.darkened(0.45), 1.2)
		"last": GameFeel.ultimate_moment(at(beat), tech.tint)

var _props: Array = []

## A prop carried on the body: it opens, stays `secs` and folds away.
func _wear(beat: Dictionary) -> void:
	var rig := body.get_node_or_null("VisualRig") as Node3D
	if rig == null:
		return
	var prop := TechniqueProps.make(StringName(beat.mesh), float(beat.get("size", 1.0)))
	rig.add_child(prop)
	# The rig faces +Z when the fighter faces -Z, or not: placed by the body's own axes.
	prop.global_transform = Transform3D(body.global_basis.orthonormalized(), body.global_position + _forward * float(beat.get("f", 0.0))
			+ _forward.cross(Vector3.UP) * float(beat.get("x", 0.0)) + Vector3.UP * float(beat.get("u", 1.0)))
	prop.rotate_object_local(Vector3.RIGHT, deg_to_rad(float(beat.get("tilt", 0.0))))
	prop.rotate_object_local(Vector3.BACK, deg_to_rad(float(beat.get("roll", 0.0))))
	var full := prop.scale
	prop.scale = full * 0.05
	var tween := prop.create_tween()
	tween.tween_property(prop, "scale", full, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(float(beat.get("secs", 1.0)))
	tween.tween_property(prop, "scale", full * 0.05, 0.18)
	tween.tween_callback(prop.queue_free)
	_props.append(prop)

func _beam(beat: Dictionary) -> void:
	_struck_once = true
	var origin := VfxSockets.position_of(body, &"hand_r")
	var way := (_aim.target_position - origin).normalized() if _aim.has_target_position and _aim.target_position.distance_to(origin) > 1.0 else _aim.direction
	if is_instance_valid(_target) and not AutoAim.is_dodging(_target):
		way = (_target.global_position + Vector3.UP - origin).normalized()
	var end := origin + way * float(beat.get("len", 40.0))
	var wall := SteelShard.world_ray(body, origin, end, CombatQuery.collect_rids(body))
	if not wall.is_empty():
		end = wall.position
	var hit: Dictionary = {}
	var props: Dictionary = {}
	for step in range(ceili(origin.distance_to(end) / 0.6)):
		touch_map(body, origin + way * step * 0.6, 0.5, float(beat.get("dmg", 5.0)) * damage_scale * power, blow(beat), way, props)
		for victim in enemies(origin + way * step * 0.6, 0.6):
			if not hit.has(victim):
				hit[victim] = true
				land(victim, beat, origin)
	var strip := FlipbookFx.play(&"rail_beam", (origin + end) * 0.5, 0.35 + 0.35 * power, null, end - origin)
	if strip != null:
		strip.life = 0.28
	FlipbookFx.play(&"rail_muzzle", origin, 1.6, null, way * 1.6)
	FlipbookFx.play(&"spark_snap", end, 1.6)
	Vfx.flash_light(origin, tech.tint, 6.0, 8.0, 0.15)

func _way(dir: String) -> Vector3:
	match dir:
		"back": return -_forward
		"move":
			var held := flat(body.get_move_direction())
			return held.normalized() if held.length_squared() > 0.01 else _forward
	return _forward

## What a blow does to the map: knocks props about (columns, logs, braziers, racks: group "structures"), Fire's abilities light
## grass and Water's put it out. `seen` keeps one swing or shot from striking the same prop twice.
static func touch_map(user: Node3D, center: Vector3, radius: float, amount: float, move: AbilityDefinition, push: Vector3, seen: Dictionary) -> void:
	for target in CombatQuery.targets_in_sphere(user, center, radius, user):
		if DamageService.is_structure(target) and not seen.has(target.get_instance_id()):
			seen[target.get_instance_id()] = true
			DamageService.apply_ability_hit(target, maxf(amount, 1.0), user, push, move, move.hit_color)
	if move == null or move.basic_attack:
		return
	match DuelFx.element_id(user):
		&"fire": GrassFire.ignite_at(user.get_tree(), center, user)
		&"water": GrassFire.extinguish_at(user.get_tree(), center, maxf(radius, 1.5))

func _hit(beat: Dictionary) -> void:
	_struck_once = true
	var from := at(beat)
	var radius := float(beat.get("r", 1.2)) * (lerpf(0.8, 1.0, power) if tech.hold_max > 0.0 else 1.0)
	var reach := float(beat.get("reach", 0.0))
	var passive := ElementPassive.of(body)
	if passive != null:
		reach *= passive.reach()
	var found: Array[Node3D] = []
	if beat.get("from") == "mark" and is_instance_valid(_mark) and reach <= 0.0 and radius < 0.1:
		found.append(_mark)
	elif beat.has("cone"):   # a swing as wide as `cone` degrees and as long as `reach`
		for victim in enemies(from + Vector3.UP, reach):
			if flat(victim.global_position - from).angle_to(_forward) <= deg_to_rad(float(beat.cone) * 0.5):
				found.append(victim)
	elif reach <= 0.0:
		found = enemies(from + Vector3.UP, radius)
	else:
		var way := _forward.rotated(Vector3.UP, deg_to_rad(float(beat.get("yaw", 0.0))))
		for step in range(maxi(ceili(reach / maxf(radius, 0.3)), 1)):
			for victim in enemies(from + Vector3.UP + way * minf(radius * 0.6 + step * radius, reach), radius):
				if not found.has(victim):
					found.append(victim)
	var props: Dictionary = {}
	var stretch := maxf(reach, 0.0)
	for step in range(1 + ceili(stretch / maxf(radius, 0.5))):
		touch_map(body, from + Vector3.UP + _forward * minf(step * radius, stretch), radius, float(beat.get("dmg", 5.0)) * damage_scale * power, blow(beat), _forward, props)
	var any := false
	for victim in found:
		if tech == null:
			return   # the last blow ended the round, and this move with it
		if beat.has("ground") and (victim as CharacterMovement) != null and not (victim as CharacterMovement).is_grounded():
			continue   # a wave along the floor: jump over it
		if beat.has("hollow") and flat(victim.global_position - from).length() < float(beat.hollow):
			continue
		any = land(victim, beat, from) or any
	if tech == null:
		return
	if any:
		DuelFx.bite(body, float(beat.get("bite", 0.07)), not tech.basic_attack and not beat.has("link") and not beat.has("quiet"))
		Sound.play(StringName(beat.get("sound", "")), from + _forward + Vector3.UP, -2.0, 0.08)
	if tech.basic_attack:
		danger_radius = 0.0

## One blow on one enemy, with everything the beat says it does.
func land(victim: Node3D, beat: Dictionary, from: Vector3) -> bool:
	var amount := float(beat.get("dmg", 5.0)) * damage_scale * power
	var out := victim.global_position - from if float(beat.get("reach", 0.0)) <= 0.0 else _forward
	if flat(out).length_squared() < 0.01:
		out = _forward
	if bool(beat.get("pull", false)):
		out = body.global_position - victim.global_position if beat.get("from", "me") == "me" else from - victim.global_position
		# Never dragged past the middle.
		beat = beat.duplicate()
		beat.kb = minf(float(beat.get("kb", 0.0)), maxf(flat(out).length() - 1.1, 0.0) * 2.4)
	var refused := refuses(victim)
	var landed := false
	var move_now := blow(beat)
	if beat.has("link") and not tech.basic_attack:
		landed = DamageService.apply_link_hit(victim, amount, body, out, move_now, float(beat.link))
	else:
		DamageService.pending_strain = float(beat.get("strain", 0.0))
		landed = DamageService.apply_ability_hit(victim, amount, body, out, move_now, tech.hit_color, 1.0, move_now.freeze_seconds)
		DamageService.pending_strain = 0.0
	_connected = _connected or landed
	if landed or body.net_puppet and not refused:
		afflict(victim, beat, body.net_puppet)
		_mark = victim
		_mark_at = victim.global_position
	return landed

## Slows, roots and soaks. Every machine says so; only the host's word counts.
static func afflict(victim: Node3D, beat: Dictionary, _puppet: bool) -> void:
	var health := HealthComponent.find_on(victim)
	if health == null or not health.is_alive():
		return
	var status := StatusEffects.for_target(health.get_parent())
	if beat.has("slow"):
		status.apply_slow(float(beat.slow), float(beat.get("slow_secs", 1.2)))
	if beat.has("root"):
		status.apply_root(float(beat.root))
	if beat.has("wet"):
		status.apply_wet(4.0)
	if beat.has("blind"):
		status.apply_blind(float(beat.blind))

func shot_struck(shot: TechniqueShot, victim: Node3D) -> void:
	_mark = victim
	_mark_at = victim.global_position
	var landed := DamageService.apply_ability_hit(victim, shot.get_damage() * damage_scale, body, -shot.velocity if bool(shot.data.get("pull", false)) else shot.velocity,
			blow(shot.data), definition.hit_color, 1.0, blow(shot.data).freeze_seconds)
	if landed or body.net_puppet:
		afflict(victim, shot.data, body.net_puppet)

func _throw(beat: Dictionary) -> void:
	_struck_once = true
	var root := Vfx.scene_root()
	if root == null:
		return
	var count := int(beat.get("count", 1))
	var spread := float(beat.get("spread", 0.0))
	var from := VfxSockets.position_of(body, StringName(beat.socket)) if beat.has("socket") else at(beat) + Vector3.UP * (0.0 if beat.has("u") else 1.25)
	var goal := _aim.target_position if _aim.has_target_position else _aim.origin + _aim.direction * 40.0
	if beat.get("to") == "spot":
		goal = _spot + Vector3.UP * 0.2
	elif is_instance_valid(_target) and not AutoAim.is_dodging(_target):
		goal = _target.global_position + Vector3.UP
	var straight := (goal - from).normalized() if goal.distance_to(from) > 0.4 else _forward
	if beat.get("dir") == "down":
		straight = Vector3.DOWN
	elif bool(beat.get("level", false)):
		straight = flat(straight).normalized()
	for index in range(count):
		var turn := float(beat.get("yaw", 0.0)) + (spread * (float(index) / (count - 1) - 0.5) if count > 1 else 0.0)
		var way := straight.rotated(Vector3.UP, deg_to_rad(turn))
		if beat.has("up"):
			way = way.rotated(way.cross(Vector3.UP).normalized(), deg_to_rad(float(beat.up)))
		var shot := TechniqueShot.new()
		shot.setup(self, beat, power)
		root.add_child(shot)
		shot.global_position = from + way * float(beat.get("lead", 0.3)) + (_forward.cross(Vector3.UP) * float(beat.get("row", 0.0)) * (index - (count - 1) * 0.5))
		shot.velocity = way * float(beat.get("speed", 26.0))
		if beat.has("home") and is_instance_valid(_target):
			shot.home_on(_target, float(beat.home))
		_shots.append(shot)
		_shot_at = shot.global_position
	Sound.play(StringName(beat.get("sound", "")), from, -4.0, 0.1)

func _dash(beat: Dictionary) -> void:
	var seconds := float(beat.get("secs", 0.2))
	var way := _way(String(beat.get("dir", "aim")))
	var distance := float(beat.get("dist", 5.0)) * (power if phase == Phase.RELEASED else 1.0)
	if beat.get("dir") == "target" and is_instance_valid(_target):
		var gap := flat(_target.global_position - body.global_position)
		way = gap.normalized()
		distance = clampf(gap.length() - float(beat.get("stop", 1.4)), 0.5, distance)
	elif beat.get("dir") == "spot":
		var gap := flat(_spot - body.global_position)
		distance = minf(gap.length(), distance)
		way = gap.normalized() if gap.length() > 0.3 else way
	if not body.net_puppet:
		if beat.has("rise"):
			body.request_zip(way * distance + Vector3.UP * float(beat.rise), Vector2(distance, float(beat.rise)).length() / seconds, seconds, float(beat.get("exit", 6.0)))
			body.dash_style = &"tech"
		else:
			body.dash_style = &"tech"
			body.request_dash(way, distance / seconds, seconds, float(beat.get("exit", 5.0)))
		body.face_direction(-way if beat.get("dir") == "back" else way, seconds + 0.1)
	if beat.has("touch"):
		_touch = beat.touch
		_touch_left = seconds + 0.05
		_touched.clear()

func _update_touch(delta: float) -> void:
	if _touch_left <= 0.0:
		return
	_touch_left -= delta
	for victim in enemies(body.global_position + Vector3.UP, float(_touch.get("r", 1.3))):
		if _touched.has(victim.get_instance_id()):
			continue
		_touched[victim.get_instance_id()] = true
		land(victim, _touch, body.global_position)

func _update_lunge(delta: float) -> void:
	if _lunge.is_empty() or _lunge.do != "lunge":
		return
	if _clock > float(_lunge.get("until", 0.2)) or _lunged >= float(_lunge.get("dist", 2.0)):
		_lunge = {}
		return
	if body.net_puppet:
		return
	var speed := float(_lunge.get("dist", 2.0)) / maxf(float(_lunge.get("until", 0.2)) - float(_lunge.t), 0.05)
	if is_instance_valid(_target) and not AutoAim.is_dodging(_target):
		var gap := flat(_target.global_position - body.global_position)
		if gap.length() <= float(_lunge.get("stop", 1.35)):
			body.velocity.x = 0.0
			body.velocity.z = 0.0
			return
		if gap.length() < float(_lunge.get("dist", 2.0)) + 3.0:
			_forward = gap.normalized()
			body.face_direction(_forward, maxf(_length - _clock, 0.1))
	_lunged += speed * delta
	body.velocity.x = _forward.x * speed
	body.velocity.z = _forward.z * speed

func _fall(delta: float) -> void:
	_drop_age += delta
	if body.is_grounded() or _drop_age > DROP_LIMIT:
		_dropping = false
		_lunge = {}
		var rig := DuelFx.rig_of(body)
		if rig != null:
			rig.pause_pose(false)
		return
	if body.net_puppet:
		return
	var drift := Vector3.ZERO
	var goal := _spot if String(_lunge.get("to", "")) == "spot" else (_target.global_position if is_instance_valid(_target) else body.global_position)
	var gap := flat(goal - body.global_position)
	if gap.length() > 0.5:
		drift = gap.normalized() * minf(gap.length() * 7.0, float(_lunge.get("drift", 14.0)))
	body.velocity = Vector3(drift.x, -float(_lunge.get("speed", 32.0)), drift.z)

func _blink(beat: Dictionary) -> void:
	var goal := body.global_position + _way("move") * float(beat.get("dist", 6.0))
	var look := _forward
	match String(beat.get("to", "move")):
		"behind":
			var who: Node3D = _mark if is_instance_valid(_mark) else (_target as Node3D if is_instance_valid(_target) else null)
			if who == null:
				return
			var out := flat(who.global_position - body.global_position).normalized().rotated(Vector3.UP, deg_to_rad(float(beat.get("yaw", 0.0))))
			goal = who.global_position + out * float(beat.get("dist", 1.5))
			look = flat(who.global_position - goal).normalized()
		"spot": goal = _spot + Vector3.UP * 0.1
		"shot": goal = at({"from": "shot"}) - Vector3.UP * 0.6
	VfxSpawner.play_at("%s/pop" % DuelFx.element_id(body), body.global_position + Vector3.UP, 1.2)
	if not body.net_puppet:
		# As far as the body really fits.
		var hop := goal - body.global_position
		body.global_position += Vector3.UP * 0.3
		body.move_and_collide(Vector3(hop.x, maxf(hop.y, 0.0), hop.z))
		var floor_at := CombatQuery.ground_below(body, body.global_position, body, 1.0, 3.0)
		if not floor_at.is_empty() and body.global_position.y - floor_at.position.y < 1.2:
			body.global_position.y = floor_at.position.y + 0.05
		body.velocity = Vector3.ZERO
		body.rotation.y = atan2(-look.x, -look.z)
		body.reset_physics_interpolation()
	_forward = look
	body.face_direction(look, 0.4)
	VfxSpawner.play_at("%s/pop" % DuelFx.element_id(body), body.global_position + Vector3.UP, 1.4)

func _hide(seconds: float) -> void:
	var rig := DuelFx.rig_of(body)
	body.set_meta(&"untargetable", true)
	if rig != null:
		rig.visible = false
	var show := func() -> void:
		if is_instance_valid(body):
			body.remove_meta(&"untargetable")
			if rig != null:
				rig.visible = true
	_undo.append(show)
	get_tree().create_timer(seconds, false, true).timeout.connect(func() -> void:
		if is_instance_valid(self) and _undo.has(show):
			_undo.erase(show)
			show.call())

## Stone round the body: takes `cut` of every blow, and remembers how much it ate for the second press.
func _shell(beat: Dictionary) -> void:
	body.set_meta(&"guard", {"forward": Vector3.FORWARD, "cos": -1.1, "reduction": float(beat.get("cut", 0.6))})
	body.set_meta(&"armor_until", GameClock.now_msec() + int(float(beat.secs) * 1000.0))
	var health := HealthComponent.find_on(body)
	var count := func(amount: float, _source: Node) -> void:
		_absorbed += amount
		power = 1.0 + minf(_absorbed / 30.0, 1.0)
	health.damaged.connect(count)
	_undo.append(func() -> void:
		body.remove_meta(&"guard")
		body.set_meta(&"armor_until", 0)
		if is_instance_valid(health) and health.damaged.is_connected(count):
			health.damaged.disconnect(count))
	get_tree().create_timer(float(beat.secs), false, true).timeout.connect(func() -> void:
		if is_instance_valid(self):
			_undo_all())

func _update_mirror(delta: float) -> void:
	if _mirror_left <= 0.0:
		return
	_mirror_left -= delta
	for node in get_tree().get_nodes_in_group(ElementalProjectile.GROUP):
		var shot := node as ElementalProjectile
		if shot == null or shot.get_owner_node() == body or shot.get_owner_node() == null \
				or not DamageService.can_damage(shot.get_owner_node(), HealthComponent.find_on(body)):
			continue
		var gap := shot.global_position - body.global_position - Vector3.UP
		if gap.length() < 2.4 and flat(gap).normalized().dot(_forward) > 0.2:
			var back := (shot.get_owner_node().global_position + Vector3.UP - shot.global_position).normalized()
			shot.deflect(body, back * maxf(shot.velocity.length(), 18.0) * 1.2, 1.25)
			VfxSpawner.play_at("ice/pop", shot.global_position, 1.0)
			Sound.play(&"blade_ring", shot.global_position, -2.0, 0.05)

func _warn(beat: Dictionary) -> void:
	danger_center = at(beat)
	danger_radius = float(beat.get("r", 3.0))
	var mark := Vfx.telegraph(danger_center, danger_radius, tech.tint, DuelFx.element_id(body))
	if mark == null:
		return
	# Two tweens: a lambda using this executor on the mark's own tween would outlive it and crash the engine.
	mark.create_tween().tween_callback(mark.queue_free).set_delay(float(beat.get("secs", 0.6)))
	create_tween().tween_callback(func() -> void: danger_radius = 0.0).set_delay(float(beat.get("secs", 0.6)))
