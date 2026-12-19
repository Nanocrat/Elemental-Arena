class_name UltimateExecutor
extends AbilityExecutor
## Runs an element's ultimate (see UltimateDefinition.Style). Each one builds its own
## effect node in the scene so it keeps going even if the caster is knocked around.
## Every ultimate has a visible tell and an answer (D44); the effect classes below say which.

var _ult: UltimateDefinition

var _aim: AimContext
var _forward: Vector3
var _casting_left: float = 0.0
var _movement: CharacterMovement
var _warning: PlacementIndicator
var danger_center: Vector3
var danger_radius: float = 0.0
## Held ultimates (ult_hold_max > 0): aiming and charging until release.
var _holding: bool = false
var _hold_time: float = 0.0
## How charged the held ultimate was when it fired (ult_min_charge_scale..1).
var charge_scale: float = 1.0

func activate(aim: AimContext) -> bool:
	_ult = definition as UltimateDefinition
	if _ult == null or aim == null or user == null or not user.is_inside_tree():
		return false
	_aim = aim
	_forward = _flat_aim(aim)
	_movement = user as CharacterMovement
	_casting_left = _ult.cast_seconds
	_holding = _ult.ult_hold_max > 0.0
	if _holding:
		_casting_left = _ult.ult_hold_max
	if _movement != null:
		_movement.speed_multiplier = 0.5 if _holding else 0.0
		_movement.face_direction(_forward, _casting_left + 0.2)
	# Gathering power: glow, rising particles, and a warning where it will land.
	Vfx.flash_light(user.global_position + Vector3.UP * 1.2, _ult.ult_color, 4.0, 7.0, _ult.cast_seconds)
	Vfx.burst(user.global_position + Vector3.UP * 0.3, _ult.ult_color, 30, 3.0, 0.08, _ult.cast_seconds, 4.0, Vector3.UP, 30.0)
	Vfx.ring(user.global_position, 2.2, _ult.ult_color, _ult.cast_seconds, 0.25)
	_show_warning()
	add_to_group(&"danger_zone")
	if _casting_left <= 0.0:
		_release_ultimate()
	return true

func _physics_process(delta: float) -> void:
	if _ult == null or _casting_left <= 0.0:
		return
	var status := user.get_node_or_null("StatusEffects") as StatusEffects
	if (_movement != null and _movement.is_knocked_down()) or (status != null and status.frozen_left > 0.0):
		_interrupt()
		return
	if _holding:
		_update_hold(delta)
		return
	_casting_left -= delta
	if _casting_left <= 0.0:
		_release_ultimate()

## Held ultimate: follow the aim (the owner's crosshair; a puppet its synced facing; a bot its cast
## aim), keep the aim line on it, and fire on its own at ult_hold_max.
func _update_hold(delta: float) -> void:
	_hold_time += delta
	var provider := user.get_node_or_null("AimProvider") as AimProvider
	if _movement != null and _movement.net_puppet:
		var facing := -user.global_transform.basis.z
		_aim = AimContext.new(user.global_position + Vector3.UP * 1.3, Vector3(facing.x, 0.0, facing.z).normalized())
	elif provider != null and user.get_node_or_null("PlayerInput") != null:
		_aim = provider.get_aim_context()
	_forward = _flat_aim(_aim)
	if _movement != null:
		_movement.face_direction(_forward, 0.2)
	if _warning != null and is_instance_valid(_warning):
		_warning.place(user.global_position + _rod_direction(_aim) * _ult.ult_range, user.global_position)
	if randf() < 0.3:
		var hand := user.global_position + Vector3.UP * 1.5
		LightningArc.strike(hand, hand + Vector3(randf_range(-1, 1), randf_range(0.0, 1.0), randf_range(-1, 1)).normalized() * lerpf(0.4, 1.2, _hold_fraction()), _ult.ult_color, 0.06, 0.02)
	if _hold_time >= _ult.ult_hold_max:
		release(null)

func _hold_fraction() -> float:
	return clampf(_hold_time / maxf(_ult.ult_hold_max, 0.01), 0.0, 1.0)

## Letting go of a held ultimate fires it where it is aimed, scaled by the charge.
func release(aim: AimContext) -> void:
	if not _holding:
		return
	_holding = false
	if aim != null:
		_aim = aim
		_forward = _flat_aim(aim)
	charge_scale = lerpf(_ult.ult_min_charge_scale, 1.0, _hold_fraction())
	_release_ultimate()

func _show_warning() -> void:
	var target := _aim_ground(_aim, _forward, 12.0)
	match _ult.style:
		UltimateDefinition.Style.FAULT_LINE, UltimateDefinition.Style.LIGHTNING_ROD:
			danger_center = user.global_position + _forward * _ult.ult_range * 0.5
			danger_radius = _ult.ult_range * 0.5 if _ult.style == UltimateDefinition.Style.FAULT_LINE else 0.0
		UltimateDefinition.Style.CRUCIBLE, UltimateDefinition.Style.HIGH_TIDE, UltimateDefinition.Style.MASQUERADE:
			# Centred on the caster: the ring and the flood have their own tells once released.
			danger_center = user.global_position
			danger_radius = 0.0
		_:
			danger_center = target
			danger_radius = _ult.ult_radius
	if _ult.placement_range <= 0.0:
		return
	_warning = PlacementIndicator.new()
	_warning.setup(_ult, _ult.ult_color.lerp(Color(1.0, 0.2, 0.15), 0.35))
	get_tree().current_scene.add_child(_warning)
	_warning.place(target, user.global_position)

func _clear_warning() -> void:
	if _warning != null and is_instance_valid(_warning):
		_warning.queue_free()
	_warning = null
	if _movement != null:
		_movement.speed_multiplier = 1.0

func _interrupt() -> void:
	_casting_left = 0.0
	_clear_warning()
	var abilities := user.get_node_or_null("AbilityController") as AbilityController
	if abilities != null:
		abilities.add_ultimate_charge(AbilityController.ULTIMATE_MAX * 0.5)
	Vfx.burst(user.global_position + Vector3.UP, Color(0.6, 0.6, 0.65), 18, 4.0, 0.07, 0.4, -6.0, Vector3.UP, 120.0)
	finish()

func _release_ultimate() -> void:
	_casting_left = 0.0
	_clear_warning()
	var feel := get_tree().root.get_node_or_null(^"GameFeel")
	if feel != null:
		feel.call("fov_kick", 10.0, 0.5)
		feel.call("shake", 0.35, user.global_position)
	Vfx.flash_light(user.global_position + Vector3.UP * 1.2, _ult.ult_color, 6.0, 9.0, 0.5)
	Vfx.burst(user.global_position + Vector3.UP, _ult.ult_color, 36, 7.0, 0.09, 0.6, 0.0, Vector3.UP, 180.0)
	var release_clips := {UltimateDefinition.Style.CRUCIBLE: &"bend/earth_stomp", UltimateDefinition.Style.HIGH_TIDE: &"bend/double_push",
		UltimateDefinition.Style.FAULT_LINE: &"bend/earth_stomp", UltimateDefinition.Style.STORM: &"bend/spin_sweep",
		UltimateDefinition.Style.LIGHTNING_ROD: &"bend/thunder_clap", UltimateDefinition.Style.MASQUERADE: &"bend/ult_gather"}
	var rig := user.get_node_or_null("VisualRig") as PlayerAnimationController
	if rig != null and release_clips.has(_ult.style):
		rig.play_action(release_clips[_ult.style], 1.2, true)
	var ground := CombatQuery.ground_below(user, user.global_position + Vector3.UP, user, 2.0, 6.0, 0.3)
	var feet: Vector3 = ground.position if not ground.is_empty() else user.global_position
	match _ult.style:
		UltimateDefinition.Style.CRUCIBLE:
			var ring := CrucibleEffect.new()
			ring.setup(user, _ult)
			Vfx.scene_root().add_child(ring)
			ring.global_position = feet
		UltimateDefinition.Style.HIGH_TIDE:
			var flood := HighTideEffect.new()
			flood.setup(user, _ult)
			Vfx.scene_root().add_child(flood)
			flood.global_position = feet
		UltimateDefinition.Style.FAULT_LINE:
			_start_fault_line(_forward)
		UltimateDefinition.Style.STORM:
			_start_storm(_aim, _forward)
		UltimateDefinition.Style.LIGHTNING_ROD:
			var bolt := LightningRodBolt.new()
			bolt.setup(user, _ult, _rod_direction(_aim))
			bolt.charge_scale = charge_scale
			Vfx.scene_root().add_child(bolt)
			bolt.global_position = user.global_position + Vector3.UP * 1.3 + _forward * 0.8
		UltimateDefinition.Style.MASQUERADE:
			var masquerade := MasqueradeEffect.new()
			masquerade.setup(user, _ult, _masquerade_slot(_aim))
			Vfx.scene_root().add_child(masquerade)
	finish()

func cancel() -> void:
	if _casting_left > 0.0:
		_clear_warning()
	super.cancel()

func _flat_aim(aim: AimContext) -> Vector3:
	var direction := aim.direction
	if aim.has_target_position:
		direction = aim.target_position - user.global_position
	direction.y = 0.0
	if direction.length_squared() < 0.01:
		direction = -user.global_transform.basis.z
		direction.y = 0.0
	return direction.normalized()

## Ground point at the aim (clamped to range), or straight ahead.
func _aim_ground(aim: AimContext, forward: Vector3, fallback_distance: float) -> Vector3:
	var spot := user.global_position + forward * fallback_distance
	if aim.has_target_position:
		var offset := aim.target_position - user.global_position
		offset.y = 0.0
		spot = user.global_position + offset.limit_length(_ult.ult_range)
	var ground := CombatQuery.ground_below(user, spot + Vector3.UP * 2.0, user, 6.0, 30.0, 0.3)
	return ground.position if not ground.is_empty() else Vector3(spot.x, user.global_position.y, spot.z)

## Lightning Rod's bolt flies at the aimed point (chest height), a little upward at most.
func _rod_direction(aim: AimContext) -> Vector3:
	var origin := user.global_position + Vector3.UP * 1.3
	var direction := aim.direction
	if aim.has_target_position:
		direction = aim.target_position - origin
	if direction.length_squared() < 0.01:
		direction = _forward
	direction = direction.normalized()
	direction.y = clampf(direction.y, -0.35, 0.35)
	return direction.normalized()

## Which Masquerade slot the real Shadow takes. Derived from the replicated aim so every peer
## builds the same formation (coarse, so float noise in transit can't flip it).
func _masquerade_slot(aim: AimContext) -> int:
	var key := int(floorf(absf(aim.direction.x) * 10.0)) * 7 + int(floorf(absf(aim.direction.z) * 10.0)) * 3
	return key % (_ult.copy_count + 1)

# --- Earth: Fault Line ------------------------------------------------------------------

func _start_fault_line(forward: Vector3) -> void:
	var fault := FaultLineEffect.new()
	fault.setup(user, _ult, forward)
	Vfx.scene_root().add_child(fault)
	fault.global_position = user.global_position

# --- Air: Typhoon (was Eye of the Storm) --------------------------------------------------

## Typhoon's slam: +8 per hit Air lands on the caught enemy, up to +40 (24 from ticks + 30 base
## + 40 = 94, the top of the 25-35% band, only for a full juggle).
const TYPHOON_PER_HIT: float = 8.0
const TYPHOON_BONUS_CAP: float = 40.0

func _start_storm(aim: AimContext, forward: Vector3) -> void:
	var spot := _aim_ground(aim, forward, 10.0)
	var cyclone_definition := CycloneDefinition.new()
	cyclone_definition.travel_speed = 1.2
	cyclone_definition.cyclone_duration = _ult.ult_duration
	cyclone_definition.radius = _ult.ult_radius
	cyclone_definition.pull_strength = 15.0
	cyclone_definition.lift_speed = 3.2
	cyclone_definition.tick_interval = 0.25
	cyclone_definition.tick_damage = 1.5
	cyclone_definition.final_damage = _ult.ult_damage
	# Typhoon: the slam grows with every hit Air lands on the trapped enemy.
	cyclone_definition.final_per_hit = TYPHOON_PER_HIT
	cyclone_definition.final_bonus_cap = TYPHOON_BONUS_CAP
	cyclone_definition.final_knockback = 18.0
	cyclone_definition.cyclone_color = _ult.ult_color
	# D44 counterplay: it forms from the edges in (dash out), caught enemies can still act and break
	# free by hitting Air, Air flies inside and aims the slam.
	cyclone_definition.form_seconds = _ult.ult_windup
	cyclone_definition.hold_aloft = true
	var storm := Cyclone.new()
	storm.configure(user, cyclone_definition, forward)
	Vfx.scene_root().add_child(storm)
	storm.global_position = spot
	storm.add_child(StormFunnel.new(_ult.ult_radius, _ult.ult_color))
	Sound.play(&"wind_gust", spot + Vector3.UP * 2.0, 6.0)


## -------------------------------------------------------------------------------------
## Effect nodes. Each one damages with the caster as the source, so online the host decides
## the hits like any other attack; movement-only effects run on every peer for its own fighter.

## The fighters an effect may hit (alive, damageable by `source`), excluding the source.
static func enemies_of(tree: SceneTree, source: Node) -> Array[CharacterMovement]:
	var found: Array[CharacterMovement] = []
	for node in tree.get_nodes_in_group(&"fighters"):
		var body := node as CharacterMovement
		if body == null or body == source:
			continue
		var health := HealthComponent.find_on(body)
		if health == null or not health.is_alive() or not DamageService.can_damage(source, health):
			continue
		found.append(body)
	return found

static func _planar_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# --- Fire: Crucible ---------------------------------------------------------------------

## A ring of flame rises around the bender after a warning (dash out in time). Crossing the
## flames burns (ult_minor_damage) and throws you outward; inside, Fire's cooldowns run faster.
## The ring shrinks to ult_end_radius and erupts (ult_damage) on whoever is still in it.
class CrucibleEffect extends Node3D:
	const FLAMES: int = 26
	const WALL_HALF_WIDTH: float = 0.75
	const CROSS_COOLDOWN: float = 1.0
	var _source: Node3D
	var _ult: UltimateDefinition
	var _age: float = 0.0
	var _radius: float = 0.0
	var _flames: Array[Node3D] = []
	var _marker: Node3D
	var _burned_at: Dictionary = {}
	var _buffed: bool = false
	var _done: bool = false
	var danger_center: Vector3
	var danger_radius: float = 0.0
	var user: Node3D

	func setup(source: Node3D, ult: UltimateDefinition) -> void:
		_source = source
		_ult = ult
		user = source
		_radius = ult.ult_radius

	func _ready() -> void:
		add_to_group(&"danger_zone")
		danger_center = global_position
		danger_radius = _radius
		# The tell: the whole circle glows and sparks rise along its edge before the flames come up.
		_marker = Vfx.telegraph(global_position, _radius, _ult.ult_color)
		Vfx.ring(global_position, _radius, _ult.ult_color, _ult.ult_windup, 0.35)
		Sound.play(&"fire_burst", global_position + Vector3.UP, 6.0)
		for index in range(FLAMES):
			var holder := Node3D.new()
			add_child(holder)
			holder.visible = false
			_flames.append(holder)

	func _physics_process(delta: float) -> void:
		if _done:
			return
		_age += delta
		danger_center = global_position
		if _age < _ult.ult_windup:
			# Sparks along the rim while it gathers.
			if Engine.get_physics_frames() % 6 == 0:
				var angle := randf() * TAU
				Vfx.burst(global_position + Vector3(cos(angle), 0.2, sin(angle)) * _radius, _ult.ult_color, 4, 3.0, 0.07, 0.4, 2.0, Vector3.UP, 20.0)
			return
		if _flames[0].visible == false:
			_raise_flames()
		var t := clampf((_age - _ult.ult_windup) / _ult.ult_duration, 0.0, 1.0)
		_radius = lerpf(_ult.ult_radius, _ult.ult_end_radius, t)
		danger_radius = _radius
		_place_flames()
		_burn_crossers()
		_update_caster_buff()
		if t >= 1.0:
			_erupt()

	func _raise_flames() -> void:
		if is_instance_valid(_marker):
			_marker.queue_free()
		for holder in _flames:
			holder.visible = true
			FlipbookFx.play(&"flame_patch", Vector3.ZERO, 2.4, holder)
		Sound.play(&"nova", global_position, 4.0)
		var feel := get_tree().root.get_node_or_null(^"GameFeel")
		if feel != null:
			feel.call("shake", 0.5, global_position)

	func _place_flames() -> void:
		for index in range(_flames.size()):
			var angle := TAU * float(index) / float(_flames.size()) + _age * 0.25
			var spot := global_position + Vector3(cos(angle), 0.0, sin(angle)) * _radius
			var ground := CombatQuery.ground_below(self, spot + Vector3.UP * 2.0, null, 4.0, 8.0, 0.2) if index % 2 == 0 or _age < _ult.ult_windup + 0.1 else {}
			if not ground.is_empty():
				spot.y = (ground.position as Vector3).y
			else:
				spot.y = _flames[index].global_position.y if _flames[index].is_inside_tree() and _age > _ult.ult_windup + 0.1 else global_position.y
			_flames[index].global_position = spot

	## Anyone standing in the flames takes the crossing hit and is thrown outward (once a second).
	func _burn_crossers() -> void:
		var source := _source if is_instance_valid(_source) else null
		var now := _age
		for body in UltimateExecutor.enemies_of(get_tree(), source):
			var distance := UltimateExecutor._planar_distance(body.global_position, global_position)
			if absf(distance - _radius) > WALL_HALF_WIDTH or absf(body.global_position.y - global_position.y) > 3.0:
				continue
			var key := body.get_instance_id()
			if now - float(_burned_at.get(key, -10.0)) < CROSS_COOLDOWN:
				continue
			_burned_at[key] = now
			var outward := body.global_position - global_position
			outward.y = 0.0
			outward = outward.normalized() if outward.length() > 0.1 else Vector3.FORWARD
			DamageService.apply_hit(body, _ult.ult_minor_damage, source, outward, 9.0, 4.0, 0.3, _ult.ult_color, 1.1)
			Vfx.burst(body.global_position + Vector3.UP, _ult.ult_color, 14, 5.0, 0.1, 0.4, 2.0, Vector3.UP, 60.0)

	func _update_caster_buff() -> void:
		if not is_instance_valid(_source):
			return
		var inside := UltimateExecutor._planar_distance(_source.global_position, global_position) < _radius
		if inside != _buffed:
			_set_buff(inside)

	func _set_buff(on: bool) -> void:
		_buffed = on
		if not is_instance_valid(_source):
			return
		var abilities := _source.get_node_or_null("AbilityController") as AbilityController
		if abilities != null:
			abilities.cooldown_rate_bonus = _ult.ult_caster_buff if on else 1.0
		# Crucible also speeds up his basic attacks (playtest 2026-12-19).
		var combo := _source.get_node_or_null("BasicAttackComboController") as BasicAttackComboController
		if combo != null:
			combo.speed_scale = _ult.ult_attack_speed if on else 1.0

	func _erupt() -> void:
		_done = true
		_set_buff(false)
		danger_radius = 0.0
		var source := _source if is_instance_valid(_source) else null
		for body in UltimateExecutor.enemies_of(get_tree(), source):
			if UltimateExecutor._planar_distance(body.global_position, global_position) <= _radius + 0.4 \
					and absf(body.global_position.y - global_position.y) < 3.0:
				DamageService.apply_ability_hit(body, _ult.ult_damage, source, body.global_position - global_position, _ult, _ult.ult_color, 1.6)
		FlipbookFx.play(&"fire_explosion", global_position + Vector3.UP * (_radius * 0.9), _radius * 2.8)
		FlipbookFx.play(&"heat_vent_ring", global_position, _radius * 3.0)
		Vfx.flash_light(global_position + Vector3.UP * 2.0, _ult.ult_color, 14.0, 20.0, 0.6)
		Sound.play(&"nova", global_position, 6.0)
		var feel := get_tree().root.get_node_or_null(^"GameFeel")
		if feel != null:
			feel.call("shake", 0.7, global_position)
		for holder in _flames:
			holder.queue_free()
		_flames.clear()
		var tween := create_tween()
		tween.tween_interval(0.8)
		tween.tween_callback(queue_free)

	func _exit_tree() -> void:
		if _buffed:
			_set_buff(false)
		if is_instance_valid(_marker):
			_marker.queue_free()


# --- Water: High Tide -------------------------------------------------------------------

## The arena floods ankle-deep around the bender. Enemies in it wade (CharacterMovement's water
## slow), stay Wet and sink to the shins (visual); Water surfs on top, faster. For the last
## ult_windup seconds frost creeps over the water (the tell), then it freezes: every enemy still
## standing in it is frozen and hit (ult_damage). Airborne or up on high ground = safe.
class HighTideEffect extends Node3D:
	## Water depth above the floor where it was cast, and how far enemies' models sink.
	const DEPTH: float = 0.5
	const SINK: float = 0.32
	const SURF_LIFT: float = 0.45
	const RISE_SECONDS: float = 0.6
	const WET_EVERY: float = 0.5
	const SHADER: String = """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, specular_schlick_ggx;
uniform vec4 deep : source_color = vec4(0.05, 0.36, 0.66, 1.0);
uniform vec4 shallow : source_color = vec4(0.42, 0.78, 0.95, 1.0);
uniform vec4 ice : source_color = vec4(0.86, 0.95, 1.0, 1.0);
uniform float frost = 0.0;
uniform float opacity = 0.86;
void fragment() {
	vec2 p = UV - vec2(0.5);
	float r = length(p) * 2.0;
	// Soft round edge, banded toon ripples that drift outward.
	float edge = smoothstep(1.0, 0.9, r);
	// Thin broken ripple lines (angle-wobbled so they don't read as a target).
	float wobble = sin(atan(p.y, p.x) * 7.0 + TIME * 0.7) * 0.02 + sin(UV.x * 23.0 + UV.y * 17.0 + TIME) * 0.012;
	float ripple = sin((r + wobble) * 60.0 - TIME * 2.4) * 0.5 + 0.5;
	ripple = step(0.94, ripple) * step(0.35, fract(sin(floor(atan(p.y, p.x) * 6.0) * 91.7) * 43.1));
	vec3 water = mix(deep.rgb, shallow.rgb, 0.3 + ripple * 0.35);
	float crack = step(0.93, fract(sin(dot(floor(UV * 48.0), vec2(12.9898, 78.233))) * 43758.5453)) * frost;
	ALBEDO = mix(water, ice.rgb, frost) - crack * 0.25;
	ROUGHNESS = mix(0.15, 0.5, frost);
	ALPHA = edge * mix(opacity, 0.97, frost);
}
"""
	var _source: Node3D
	var _ult: UltimateDefinition
	var _age: float = 0.0
	var _surface_y: float = 0.0
	var _water: MeshInstance3D
	var _material: ShaderMaterial
	var _wet_left: float = 0.0
	var _wake: FlipbookFx
	var _caster_buffed: bool = false
	var _frosting: bool = false
	var _frozen: bool = false
	var danger_center: Vector3
	var danger_radius: float = 0.0
	var user: Node3D

	func setup(source: Node3D, ult: UltimateDefinition) -> void:
		_source = source
		_ult = ult
		user = source

	func _ready() -> void:
		add_to_group(&"danger_zone")
		danger_center = global_position
		_surface_y = global_position.y + DEPTH
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE * _ult.ult_radius * 2.0
		var shader := Shader.new()
		shader.code = SHADER
		_material = ShaderMaterial.new()
		_material.shader = shader
		_water = MeshInstance3D.new()
		_water.name = "Flood"
		_water.mesh = plane
		_water.material_override = _material
		_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_water)
		_water.position.y = -0.1
		_water.scale = Vector3(0.2, 1.0, 0.2)
		var tween := create_tween().set_parallel()
		tween.tween_property(_water, "position:y", DEPTH, RISE_SECONDS).set_ease(Tween.EASE_OUT)
		tween.tween_property(_water, "scale", Vector3.ONE, RISE_SECONDS).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		FlipbookFx.play(&"tidal_crash", global_position + Vector3.UP, 5.0)
		Vfx.burst(global_position + Vector3.UP * 0.5, _ult.ult_color, 60, 9.0, 0.12, 0.7, -12.0, Vector3.UP, 80.0)
		Sound.play(&"water_splash", global_position + Vector3.UP, 8.0)
		Sound.play(&"geyser", global_position, 2.0)
		GrassFire.extinguish_at(get_tree(), global_position, _ult.ult_radius)

	## True when `body` stands in the flood: inside the circle, its feet below the surface and not
	## far below it (the plane is flat, so terraces stay dry and pits aren't "drowned").
	func _in_water(body: Node3D) -> bool:
		if UltimateExecutor._planar_distance(body.global_position, global_position) > _ult.ult_radius * 0.95:
			return false
		var feet := body.global_position.y
		return feet < _surface_y - 0.2 and feet > _surface_y - 2.2

	func _physics_process(delta: float) -> void:
		if _frozen:
			return
		_age += delta
		var source := _source if is_instance_valid(_source) else null
		_wet_left -= delta
		var wet_now := _wet_left <= 0.0
		if wet_now:
			_wet_left = WET_EVERY
		for body in UltimateExecutor.enemies_of(get_tree(), source):
			if not _in_water(body):
				continue
			body.water_surface_y = _surface_y       # the movement's wading slow (as in the Harbour)
			body.set_visual_offset(-SINK)           # sunk to the shins
			if wet_now:
				StatusEffects.for_target(body).apply_wet(WET_EVERY + 0.6)
		_surf(source)
		if not _frosting and _age >= _ult.ult_duration - _ult.ult_windup:
			_start_frost()
		if _frosting and Engine.get_physics_frames() % 5 == 0:
			var angle := randf() * TAU
			var spot := global_position + Vector3(cos(angle), 0.0, sin(angle)) * randf_range(0.5, _ult.ult_radius * 0.9)
			spot.y = _surface_y
			FlipbookFx.play(&"frost_crust", spot, 1.6)
		if _age >= _ult.ult_duration:
			_freeze()

	## Water rides the flood: faster, standing on top of it with a wake.
	func _surf(source: Node3D) -> void:
		if source == null:
			return
		var body := source as CharacterMovement
		var on_water := body != null and _in_water(body)
		if on_water:
			body.set_visual_offset(SURF_LIFT)
		if on_water != _caster_buffed:
			_caster_buffed = on_water
			if body != null:
				body.buff_speed_multiplier = _ult.ult_caster_buff if on_water else 1.0
			if on_water and not is_instance_valid(_wake):
				_wake = FlipbookFx.play(&"surf_wake", Vector3(0.0, SURF_LIFT, 0.0), 2.2, source)
			elif not on_water and is_instance_valid(_wake):
				_wake.stop()

	func _start_frost() -> void:
		_frosting = true
		danger_center = global_position
		danger_radius = _ult.ult_radius     # the AI tries to get out (or up)
		create_tween().tween_method(func(value: float) -> void: _material.set_shader_parameter(&"frost", value), 0.0, 0.55, _ult.ult_windup)
		Sound.play(&"rock_crack", global_position, 2.0)
		for index in range(3):
			var tween := create_tween()
			tween.tween_interval(_ult.ult_windup * float(index) / 3.0)
			tween.tween_callback(func() -> void: Sound.play(&"rock_crack", global_position + Vector3.UP, -2.0 + index * 2.0, 0.2))

	func _freeze() -> void:
		_frozen = true
		danger_radius = 0.0
		var source := _source if is_instance_valid(_source) else null
		for body in UltimateExecutor.enemies_of(get_tree(), source):
			if not _in_water(body) or not body.is_grounded():
				continue
			StatusEffects.for_target(body).apply_wet(1.0)   # the freeze needs Wet (Water's rule)
			DamageService.apply_ability_hit(body, _ult.ult_damage, source, Vector3.ZERO, _ult, _ult.ult_color, 1.4, 1.8)
			FlipbookFx.play(&"ice_burst", body.global_position + Vector3.UP, 2.6)
		_release_caster()
		_material.set_shader_parameter(&"frost", 1.0)
		Sound.play(&"rock_crack", global_position, 6.0)
		Vfx.flash_light(global_position + Vector3.UP * 2.0, Color(0.8, 0.95, 1.0), 8.0, _ult.ult_radius * 1.5, 0.4)
		for index in range(10):
			var angle := TAU * float(index) / 10.0
			FlipbookFx.play(&"ice_burst", global_position + Vector3(cos(angle), 0.0, sin(angle)) * _ult.ult_radius * 0.6 + Vector3.UP * DEPTH, 2.2)
		var tween := create_tween()
		tween.tween_interval(0.9)
		tween.tween_property(_water, "position:y", -0.15, 0.6).set_ease(Tween.EASE_IN)
		tween.tween_callback(queue_free)

	func _release_caster() -> void:
		if _caster_buffed and is_instance_valid(_source) and _source is CharacterMovement:
			(_source as CharacterMovement).buff_speed_multiplier = 1.0
		_caster_buffed = false
		if is_instance_valid(_wake):
			_wake.stop()

	func _exit_tree() -> void:
		_release_caster()


# --- Earth: Fault Line ------------------------------------------------------------------

## Spires erupt one after another toward the aim (sidestep the line). They then stand for
## ult_duration as solid stone, so Earth can splat enemies into them (D44).
class FaultLineEffect extends Node3D:
	const SPACING: float = 1.5
	const START: float = 2.0
	const STEP_SECONDS: float = 0.035
	var _source: Node3D
	var _ult: UltimateDefinition
	var _direction: Vector3
	var _age: float = 0.0
	var _spawned: int = 0
	var _count: int = 0
	var _hit: Dictionary = {}
	var _rock: StandardMaterial3D

	func setup(source: Node3D, ult: UltimateDefinition, direction: Vector3) -> void:
		_source = source
		_ult = ult
		_direction = direction

	func _ready() -> void:
		_count = int((_ult.ult_range - START) / SPACING)
		_rock = Vfx.rock_material(_ult.ult_color)
		Sound.play(&"rock_crack", global_position, 6.0)
		var feel := get_tree().root.get_node_or_null(^"GameFeel")
		if feel != null:
			feel.call("shake", 0.6, global_position)

	func _physics_process(delta: float) -> void:
		_age += delta
		while _spawned < _count and _age >= _spawned * STEP_SECONDS:
			_spawn_spire(_spawned)
			_spawned += 1
		if _age > _count * STEP_SECONDS + _ult.ult_duration + 1.0:
			queue_free()

	func _spawn_spire(index: int) -> void:
		var right := _direction.cross(Vector3.UP).normalized()
		var wobble := sin(index * 1.7) * 0.5
		var spot := global_position + _direction * (START + index * SPACING) + right * wobble
		var ground := CombatQuery.ground_below(self, spot + Vector3.UP * 3.0, _source if is_instance_valid(_source) else null, 6.0, 20.0, 0.2)
		if ground.is_empty():
			return
		var base: Vector3 = ground.position
		var height := randf_range(3.0, 4.6) * (0.8 + 0.4 * sin(float(index) / float(maxi(_count, 1)) * PI))
		var radius := randf_range(0.8, 1.1)
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.05
		mesh.bottom_radius = radius
		mesh.height = height
		mesh.radial_segments = 6
		mesh.material = _rock
		# A solid body (static: tween-moved like Stone Wall) so knocked-back fighters splat on it.
		var spire := StaticBody3D.new()
		spire.name = "Spire%d" % index
		add_child(spire)
		var visual := MeshInstance3D.new()
		visual.mesh = mesh
		spire.add_child(visual)
		var shape := CollisionShape3D.new()
		var cylinder := CylinderShape3D.new()
		cylinder.radius = radius * 0.6
		cylinder.height = height * 0.85
		shape.shape = cylinder
		shape.position.y = -height * 0.07
		spire.add_child(shape)
		var tilt := Basis(right, randf_range(-0.25, 0.25)) * Basis(_direction, randf_range(-0.3, 0.3))
		spire.global_transform = Transform3D(tilt, base - Vector3.UP * height * 0.5)
		var risen := base + tilt.y * height * 0.42
		var tween := spire.create_tween()
		tween.tween_property(spire, "global_position", risen, 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_interval(_ult.ult_duration + randf_range(0.0, 0.3))
		tween.tween_property(spire, "global_position", base - Vector3.UP * height * 0.6, 0.5).set_ease(Tween.EASE_IN)
		tween.tween_callback(spire.queue_free)
		Vfx.burst(base + Vector3.UP * 0.3, Color(0.6, 0.52, 0.42), 10, 6.0, 0.12, 0.5, -14.0, Vector3.UP, 60.0, true)
		if index % 3 == 0:
			Sound.play(&"rock_crack", base, 0.0, 0.15)
		var source := _source if is_instance_valid(_source) else null
		for target in CombatQuery.targets_in_sphere(self, base + Vector3.UP, _ult.ult_radius, source):
			var key := target.get_instance_id()
			if _hit.has(key):
				continue
			_hit[key] = true
			DamageService.apply_ability_hit(target, _ult.ult_damage, source, _direction, _ult, _ult.ult_color, 1.5)


class StormFunnel extends Node3D:
	const SHADER: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
uniform vec4 tint : source_color = vec4(0.8, 0.9, 1.0, 1.0);
uniform float speed = 1.6;
uniform float opacity = 0.35;
void fragment() {
	// Diagonal bands that scroll around the funnel read as spinning wind.
	float band = sin((UV.x * 6.0 + UV.y * 2.5 - TIME * speed) * 6.2831);
	float streak = smoothstep(0.35, 1.0, band);
	float fade = smoothstep(0.0, 0.15, UV.y) * smoothstep(1.0, 0.75, UV.y);
	ALBEDO = mix(tint.rgb * 0.75, vec3(1.0), streak * 0.6);
	ALPHA = (0.06 + streak * opacity) * fade;
}
"""
	var _funnels: Array[MeshInstance3D] = []
	var _flash_left: float = 0.3

	func _init(radius: float, color: Color) -> void:
		var shader := Shader.new()
		shader.code = SHADER
		for index in range(3):
			var mesh := CylinderMesh.new()
			mesh.top_radius = radius * (1.3 - index * 0.25)
			mesh.bottom_radius = 0.7 + index * 0.35
			mesh.height = 13.0 - index * 2.5
			mesh.radial_segments = 24
			mesh.rings = 6
			mesh.cap_top = false
			mesh.cap_bottom = false
			var material := ShaderMaterial.new()
			material.shader = shader
			material.set_shader_parameter("tint", color.darkened(0.15 * index))
			material.set_shader_parameter("speed", 1.2 + index * 0.6)
			material.set_shader_parameter("opacity", 0.3 - index * 0.06)
			mesh.material = material
			var funnel := MeshInstance3D.new()
			funnel.mesh = mesh
			funnel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			funnel.position.y = mesh.height * 0.5
			add_child(funnel)
			_funnels.append(funnel)
		var debris := CPUParticles3D.new()
		debris.amount = 90
		debris.lifetime = 1.6
		debris.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		debris.emission_ring_axis = Vector3.UP
		debris.emission_ring_radius = radius
		debris.emission_ring_inner_radius = 1.0
		debris.emission_ring_height = 6.0
		debris.direction = Vector3.UP
		debris.spread = 20.0
		debris.initial_velocity_min = 3.0
		debris.initial_velocity_max = 7.0
		debris.orbit_velocity_min = 0.6
		debris.orbit_velocity_max = 1.0
		debris.gravity = Vector3.ZERO
		debris.position.y = 3.0
		Vfx.style_glow_particles(debris, Color(0.7, 0.8, 0.85), 0.09)
		add_child(debris)
		debris.emitting = true

	func _process(delta: float) -> void:
		for index in range(_funnels.size()):
			_funnels[index].rotate_y(delta * (2.0 + index * 1.2))
		_flash_left -= delta
		if _flash_left <= 0.0:
			_flash_left = randf_range(0.35, 0.8)
			Vfx.flash_light(global_position + Vector3(randf_range(-3, 3), randf_range(6, 11), randf_range(-3, 3)), Color(0.85, 0.9, 1.0), 9.0, 22.0, 0.12)


# --- Lightning: Lightning Rod -----------------------------------------------------------

## The marking bolt: fast but dodgeable, stopped by walls. A hit deals ult_minor_damage and
## turns the target into a lightning rod (LightningRodMark).
class LightningRodBolt extends Node3D:
	const SPEED: float = 38.0
	const HIT_RADIUS: float = 0.8
	var _source: Node3D
	var _ult: UltimateDefinition
	var _direction: Vector3
	var _travelled: float = 0.0
	var _bolt: FlipbookFx
	var charge_scale: float = 1.0

	func setup(source: Node3D, ult: UltimateDefinition, direction: Vector3) -> void:
		_source = source
		_ult = ult
		_direction = direction

	func _ready() -> void:
		_bolt = FlipbookFx.play(&"spark_bolt", Vector3.ZERO, 1.6, self)
		var light := OmniLight3D.new()
		light.light_color = _ult.ult_color
		light.light_energy = 3.0
		light.omni_range = 4.0
		add_child(light)
		Sound.play(&"zap", global_position, 4.0)

	func _physics_process(delta: float) -> void:
		var source := _source if is_instance_valid(_source) else null
		var step := _direction * SPEED * delta
		var exclusions: Array[RID] = []
		if source != null:
			exclusions = CombatQuery.collect_rids(source)
		var wall := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(global_position, global_position + step, 1, exclusions))
		if not wall.is_empty() and HealthComponent.find_on(wall.get("collider") as Node) == null:
			Vfx.burst(wall.position, _ult.ult_color, 12, 5.0, 0.07, 0.3, 0.0, Vector3.UP, 120.0)
			queue_free()
			return
		global_position += step
		_travelled += step.length()
		for body in UltimateExecutor.enemies_of(get_tree(), source):
			if body.global_position.distance_to(global_position - Vector3.UP * 0.9) <= HIT_RADIUS + 0.5:
				_mark(body, source)
				return
		if _travelled >= _ult.ult_range * 1.3:
			queue_free()

	func _mark(target: CharacterMovement, source: Node3D) -> void:
		DamageService.apply_hit(target, _ult.ult_minor_damage, source, _direction, 1.5, 0.0, 0.2, _ult.ult_color, 0.8)
		var mark := LightningRodMark.new()
		mark.setup(source, target, _ult)
		mark.charge_scale = charge_scale
		get_parent().add_child(mark)
		queue_free()


## A storm charge grows over the marked fighter for ult_duration, then strikes (ult_damage).
## Counterplay: hit the caster to send the charge back (half damage, once), or be under a roof
## or overhang when it strikes (the bolt hits the cover instead).
class LightningRodMark extends Node3D:
	const CLOUD_HEIGHT: float = 6.5
	const RETURN_MIN_SECONDS: float = 1.2
	var _caster: Node3D
	var _victim: Node3D
	var _target: Node3D
	var _ult: UltimateDefinition
	var _left: float = 0.0
	var _damage_scale: float = 1.0
	## How charged the held cast was (UltimateExecutor.charge_scale).
	var charge_scale: float = 1.0
	var _returned: bool = false
	var _cloud: Node3D
	var _marker: Node3D
	var _crackle_left: float = 0.0
	var _loop: AudioStreamPlayer3D

	func setup(caster: Node3D, target: Node3D, ult: UltimateDefinition) -> void:
		_caster = caster
		_victim = target
		_target = target
		_ult = ult
		_left = ult.ult_duration

	func _ready() -> void:
		name = "LightningRodMark"
		_cloud = Node3D.new()
		add_child(_cloud)
		FlipbookFx.play(&"storm_cloud", Vector3.ZERO, 6.0, _cloud)
		_cloud.scale = Vector3.ONE * 0.25
		_marker = Node3D.new()
		add_child(_marker)
		FlipbookFx.play(&"storm_marker", Vector3.ZERO, _ult.ult_radius * 2.2, _marker)
		_loop = Sound.loop(&"electric_loop", self, -4.0)
		Sound.play(&"thunder", _target.global_position, 0.0, 0.2)
		_follow(1.0)
		if is_instance_valid(_caster):
			var health := HealthComponent.find_on(_caster)
			if health != null:
				health.damaged.connect(_on_caster_damaged)

	## Who the charge is on right now (tests).
	func get_target() -> Node3D:
		return _target

	func _follow(weight: float) -> void:
		if not is_instance_valid(_target):
			return
		global_position = global_position.lerp(_target.global_position, weight)
		var t := 1.0 - _left / _ult.ult_duration
		_cloud.position = Vector3.UP * CLOUD_HEIGHT
		_cloud.scale = Vector3.ONE * lerpf(0.3, 1.0, clampf(t, 0.0, 1.0))
		_marker.position = Vector3.UP * 0.05

	func _physics_process(delta: float) -> void:
		var health := HealthComponent.find_on(_target) if is_instance_valid(_target) else null
		if health == null or not health.is_alive():
			_fizzle()
			return
		_left -= delta
		_follow(minf(delta * 20.0, 1.0))
		_crackle_left -= delta
		if _crackle_left <= 0.0:
			# Crackles faster as it gets close (the tell).
			_crackle_left = lerpf(0.5, 0.12, clampf(1.0 - _left / _ult.ult_duration, 0.0, 1.0))
			Vfx.burst(_target.global_position + Vector3.UP * 1.2, _ult.ult_color, 6, 3.0, 0.05, 0.25, 0.0, Vector3.UP, 180.0)
			Vfx.flash_light(global_position + Vector3.UP * CLOUD_HEIGHT, _ult.ult_color, 3.0, 8.0, 0.08)
		if _left <= 0.0:
			_strike()

	## Hit the caster while marked: the charge jumps back onto them at half strength (once).
	func _on_caster_damaged(_amount: float, from: Node) -> void:
		if _returned or _left <= 0.15 or not is_instance_valid(_victim) or not is_instance_valid(_caster):
			return
		var from_victim := from != null and (from == _victim or _victim.is_ancestor_of(from))
		# Online clients hear about damage without its source; in a duel it can only be the victim.
		if not from_victim and not (from == null and HealthComponent.is_damage_blocked()):
			return
		_returned = true
		_damage_scale = 0.5
		_left = maxf(_left, RETURN_MIN_SECONDS)
		var from_spot := _target.global_position + Vector3.UP * 1.2
		_target = _caster
		var to_spot := _target.global_position + Vector3.UP * 1.2
		var beam := FlipbookFx.play(&"zap_arc", (from_spot + to_spot) * 0.5, 0.8, null, to_spot - from_spot)
		if beam == null:
			Vfx.burst(to_spot, _ult.ult_color, 20, 6.0, 0.07, 0.3, 0.0, Vector3.UP, 180.0)
		Sound.play(&"zap", to_spot, 6.0)

	func _strike() -> void:
		var spot := _target.global_position
		var top := spot + Vector3.UP * (CLOUD_HEIGHT + 4.0)
		var exclusions := CombatQuery.collect_rids(_target)
		var cover := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 2.0, top, 1, exclusions))
		Sound.play(&"thunder", spot, 6.0)
		var feel := get_tree().root.get_node_or_null(^"GameFeel")
		if feel != null:
			feel.call("shake", 0.5, spot)
		if not cover.is_empty() and HealthComponent.find_on(cover.get("collider") as Node) == null:
			# Under cover: the bolt hits the roof.
			var roof: Vector3 = cover.position
			FlipbookFx.play(&"storm_strike", roof, (top.y - roof.y) / 0.75)
			Vfx.burst(roof, _ult.ult_color, 30, 8.0, 0.08, 0.4, -6.0, Vector3.DOWN, 120.0)
			Vfx.flash_light(roof, _ult.ult_color, 9.0, 12.0, 0.2)
		else:
			FlipbookFx.play(&"storm_strike", spot, (top.y - spot.y) / 0.75)
			Vfx.flash_light(spot + Vector3.UP * 2.0, _ult.ult_color, 12.0, 16.0, 0.25)
			# Returned to the caster: the hit is the victim's, so damage rules (teams) still apply.
			var source: Node3D = _caster if not _returned else _victim
			if is_instance_valid(source):
				DamageService.apply_ability_hit(_target, _ult.ult_damage * _damage_scale * charge_scale, source, Vector3.ZERO, _ult, _ult.ult_color, 1.6)
		_fizzle()

	func _fizzle() -> void:
		set_physics_process(false)
		if _loop != null:
			Sound.stop(_loop, 0.2)
		if is_instance_valid(_caster):
			var health := HealthComponent.find_on(_caster)
			if health != null and health.damaged.is_connected(_on_caster_damaged):
				health.damaged.disconnect(_on_caster_damaged)
		var tween := create_tween()
		tween.tween_property(_cloud, "scale", Vector3.ONE * 0.05, 0.3)
		tween.tween_callback(queue_free)


# --- Shadow: Masquerade -----------------------------------------------------------------

## Shadow splits into copy_count identical shades (MasqueradeShade, D45) that fight on their own
## at a fifth of his damage. Only the real Shadow casts a ground shadow (the honest tell). Shades
## pop when an enemy hits them (melee near, a projectile, a telegraphed area); hitting Shadow
## ends it at once. After ult_duration the shades crash into the enemy and an Eclipse spends
## their Dread: ult_damage at the Dread threshold, eclipse_weak_damage below it.
class MasqueradeEffect extends Node3D:
	const SPREAD: float = 2.6
	const COPY_TOUCH: float = 0.9
	## What a telegraphed area or a non-melee close cast takes off a shade.
	const ZONE_DAMAGE: float = 20.0
	const META: StringName = &"masquerade_copies"
	var _source: Node3D
	var _ult: UltimateDefinition
	var _slot: int = 0
	var _age: float = 0.0
	var _offsets: Array[Vector3] = []
	var _copies: Array[Node3D] = []
	var _enemy_abilities: Array[AbilityController] = []
	var _ended: bool = false
	## Danger zones that already hit a shade ("<shade id>:<zone id>"), so a lingering area hits once.
	var _zone_hits: Dictionary = {}

	func setup(source: Node3D, ult: UltimateDefinition, slot: int) -> void:
		_source = source
		_ult = ult
		_slot = slot

	func _ready() -> void:
		name = "Masquerade"
		if not is_instance_valid(_source):
			queue_free()
			return
		var turn := Basis(Vector3.UP, _source.global_rotation.y)
		var slots: Array[Vector3] = [Vector3.ZERO, Vector3(-SPREAD, 0.0, 0.6), Vector3(SPREAD, 0.0, 0.6), Vector3(0.0, 0.0, SPREAD), Vector3(-SPREAD, 0.0, -SPREAD), Vector3(SPREAD, 0.0, -SPREAD)]
		for index in range(mini(_ult.copy_count + 1, slots.size())):
			_offsets.append(turn * slots[index])
		_slot = clampi(_slot, 0, _offsets.size() - 1)
		ShadowFx.puff(_source.global_position + Vector3.UP, 80, 2.5, 1.2, 0.9)
		Sound.play(&"whoosh", _source.global_position, 4.0)
		# The real Shadow steps into his slot (only his own machine moves him; peers get the sync).
		var formation := _source.global_position
		var body := _source as CharacterMovement
		if body != null and not body.net_puppet:
			body.global_position = formation + _offsets[_slot]
		_build_copies(formation)
		_source.set_meta(META, _copies)
		var health := HealthComponent.find_on(_source)
		if health != null:
			health.damaged.connect(_on_shadow_damaged)
		for enemy in UltimateExecutor.enemies_of(get_tree(), _source):
			var abilities := enemy.get_node_or_null("AbilityController") as AbilityController
			if abilities != null:
				abilities.ability_started.connect(_on_enemy_ability.bind(enemy))
				_enemy_abilities.append(abilities)

	## Shades in the other slots, each with its own animated model, spread to surround the prey.
	func _build_copies(formation: Vector3) -> void:
		var index := 0
		for slot in range(_offsets.size()):
			if slot == _slot:
				continue
			var shade := MasqueradeShade.new()
			shade.name = "MasqueradeCopy%d" % slot
			shade.setup(_source, TAU * float(index) / float(maxi(_offsets.size() - 1, 1)) + 0.4, _ult.ult_color, _ult.copy_health)
			add_child(shade)
			shade.global_transform = Transform3D(_source.global_basis, formation + _offsets[slot])
			_copies.append(shade)
			index += 1

	## The shades still standing (tests, the AI).
	func get_copies() -> Array[Node3D]:
		return _copies

	func _physics_process(delta: float) -> void:
		if _ended:
			return
		_age += delta
		if not is_instance_valid(_source):
			_end(false)
			return
		for index in range(_copies.size() - 1, -1, -1):
			var copy := _copies[index]
			if not is_instance_valid(copy):
				_drop_copy(index)
				continue
			var touch := _touched(copy)
			if touch > 0.0:
				_damage_copy(index, touch)
		if _age >= _ult.ult_duration:
			_end(true)

	## Damage an enemy projectile or telegraphed area deals to `copy` this frame (0 = untouched).
	func _touched(copy: Node3D) -> float:
		for node in get_tree().get_nodes_in_group(ElementalProjectile.GROUP):
			var projectile := node as ElementalProjectile
			if projectile == null or projectile.get_owner_node() == _source:
				continue
			if projectile.global_position.distance_to(copy.global_position + Vector3.UP) <= COPY_TOUCH:
				projectile.queue_free()
				return maxf(projectile.get_damage(), 1.0)
		for node in get_tree().get_nodes_in_group(&"danger_zone"):
			var radius: float = node.get("danger_radius")
			if radius <= 0.0 or node.get("user") == _source:
				continue
			var key := "%d:%d" % [copy.get_instance_id(), node.get_instance_id()]
			if _zone_hits.has(key):
				continue
			var centre: Vector3 = node.get("danger_center")
			if UltimateExecutor._planar_distance(centre, copy.global_position) <= radius:
				_zone_hits[key] = true
				return ZONE_DAMAGE
		return 0.0

	## An enemy's swing or close cast that reaches a copy pops it.
	func _on_enemy_ability(ability: AbilityDefinition, caster: Node3D) -> void:
		if _ended or not is_instance_valid(caster):
			return
		var facing := -caster.global_basis.z
		facing.y = 0.0
		var melee := ability as MeleeAttackDefinition
		var reach := melee.attack_range + 0.6 if melee != null else 3.5
		for index in range(_copies.size() - 1, -1, -1):
			var copy := _copies[index]
			if not is_instance_valid(copy):
				continue
			var offset := copy.global_position - caster.global_position
			offset.y = 0.0
			if offset.length() > reach:
				continue
			if melee != null and offset.length() > 0.8 and offset.normalized().dot(facing.normalized()) < cos(deg_to_rad(melee.cone_half_angle_degrees + 20.0)):
				continue
			if melee == null and ability.projectile_scene != null:
				continue   # projectiles get their own touch check
			_damage_copy(index, melee.melee_damage if melee != null else ZONE_DAMAGE)

	## A hit wears down a shade; at zero it pops.
	func _damage_copy(index: int, amount: float) -> void:
		var shade := _copies[index] as MasqueradeShade
		if shade == null:
			_pop(index)
			return
		shade.health -= amount
		if shade.health <= 0.0:
			_pop(index)
		else:
			ShadowFx.puff(shade.global_position + Vector3.UP, 10)

	func _pop(index: int) -> void:
		var copy := _copies[index]
		if is_instance_valid(copy):
			ShadowFx.puff(copy.global_position + Vector3.UP, 30)
			Sound.play(&"whoosh", copy.global_position, 0.0)
			copy.queue_free()
		_drop_copy(index)

	func _drop_copy(index: int) -> void:
		_copies.remove_at(index)

	## Found out: any hit on the real Shadow ends the Masquerade (no Eclipse).
	func _on_shadow_damaged(_amount: float, _from: Node) -> void:
		if not _ended and _age > 0.05:
			_end(false)

	func _end(eclipse: bool) -> void:
		if _ended:
			return
		_ended = true
		_disconnect()
		var targets: Array[CharacterMovement] = []
		if is_instance_valid(_source):
			targets = UltimateExecutor.enemies_of(get_tree(), _source)
		for copy in _copies:
			if not is_instance_valid(copy):
				continue
			if eclipse and not targets.is_empty():
				# The copies rush the nearest enemy before the Eclipse bursts.
				var prey: Node3D = targets[0]
				copy.set_physics_process(false)
				var tween := copy.create_tween()
				tween.tween_property(copy, "global_position", prey.global_position, 0.22).set_ease(Tween.EASE_IN)
				tween.tween_callback(copy.queue_free)
			else:
				ShadowFx.puff(copy.global_position + Vector3.UP, 30)
				copy.queue_free()
		_copies.clear()
		if eclipse:
			var tween := create_tween()
			tween.tween_interval(0.22)
			tween.tween_callback(_eclipse)
			tween.tween_interval(0.3)
			tween.tween_callback(queue_free)
		else:
			if is_instance_valid(_source):
				ShadowFx.puff(_source.global_position + Vector3.UP, 40)
			queue_free()

	func _eclipse() -> void:
		var source := _source if is_instance_valid(_source) else null
		var element := (source.get_node("AbilityController") as AbilityController).get_element() if source != null and source.has_node("AbilityController") else null
		var threshold := element.dread_threshold if element != null else 4
		for target in UltimateExecutor.enemies_of(get_tree(), source):
			var stacks := StatusEffects.for_target(target).consume_dread()
			var damage := _ult.ult_damage if stacks >= threshold else _ult.eclipse_weak_damage
			var center := target.global_position + Vector3.UP
			DamageService.apply_ability_hit(target, damage, source, Vector3.ZERO, _ult, _ult.ult_color, 1.0 + (0.6 if stacks >= threshold else 0.0))
			ShadowFx.puff(center, 50)
			Vfx.ring(target.global_position, 3.0, _ult.ult_color, 0.4, 0.4)
			Vfx.flash_light(center, _ult.ult_color, 8.0, 8.0, 0.35)
			Sound.play(&"nova", center, 2.0)

	func _disconnect() -> void:
		if is_instance_valid(_source):
			if _source.has_meta(META):
				_source.remove_meta(META)
			var health := HealthComponent.find_on(_source)
			if health != null and health.damaged.is_connected(_on_shadow_damaged):
				health.damaged.disconnect(_on_shadow_damaged)
		for abilities in _enemy_abilities:
			if not is_instance_valid(abilities):
				continue
			for connection in abilities.ability_started.get_connections():
				if connection["callable"].get_object() == self:
					abilities.ability_started.disconnect(connection["callable"])
		_enemy_abilities.clear()

	func _exit_tree() -> void:
		if not _ended:
			_ended = true
			_disconnect()
