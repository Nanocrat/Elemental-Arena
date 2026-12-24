class_name MeleeAbilityExecutor
extends AbilityExecutor
## Time-windowed swept melee query with per-attack damage de-duplication.

const ARC_VISUAL_LIFETIME: float = 0.28

var _attack: MeleeAttackDefinition
var _origin: Vector3
var _forward: Vector3
var _elapsed: float = 0.0
## When the hit window opens: on the clip's strike frame if measured (AbilityDefinition.impact_seconds).
var _startup: float = 0.0
var _hit_target_ids: Dictionary = {}
var _exclude_rids: Array[RID] = []
var _effect_root: Node3D

func activate(aim: AimContext) -> bool:
	if user == null or not (definition is MeleeAttackDefinition) or aim == null:
		return false
	_attack = definition as MeleeAttackDefinition
	var impact := _attack.impact_delay()
	_startup = maxf(impact - _attack.active_seconds * 0.25, 0.0) if impact >= 0.0 else _attack.startup_seconds
	_origin = user.global_position + Vector3.UP * _attack.strike_height
	_forward = _get_horizontal_aim_direction(aim)
	if _forward.is_zero_approx():
		_forward = -user.global_transform.basis.z
		_forward.y = 0.0
	_forward = _forward.normalized()
	_step_in(aim)
	begin_swing(_forward, _carry_room(aim))
	_collect_excluded_rids(user)
	if _attack.effect_style == MeleeAttackDefinition.EffectStyle.INK:
		InkTrail.follow(_skeleton_of(user), _attack.trail_bones, _startup + _attack.active_seconds + 0.08, _attack.effect_color)
	elif _attack.effect_style == MeleeAttackDefinition.EffectStyle.ARC:
		_spawn_melee_arc()
	return true

## How far the swing's footwork may carry the attacker: up to the stop distance from the aimed
## enemy, after whatever the step-in already closes (no enemy: no limit).
func _carry_room(aim: AimContext) -> float:
	var target := aim.hit_node as CharacterMovement   # an enemy, not whatever the aim ray hit
	if target == null:
		return INF
	var offset := target.global_position - user.global_position
	offset.y = 0.0
	var room := offset.length() - _stop_distance()
	if _step_left > 0.0:
		room -= STEP_IN_SPEED * STEP_IN_SECONDS
	return room

## The small step a melee auto takes toward the enemy AutoAim picked (D45): speed, longest
## duration, and how close it stops.
const STEP_IN_SPEED: float = 8.0
const STEP_IN_SECONDS: float = 0.22
const STEP_IN_STOP: float = 1.5

## How close a step stops: STEP_IN_STOP, or half the reach for heavy weapon swings (swing_travel), so
## a greatsword isn't swung from inside the enemy.
func _stop_distance() -> float:
	return maxf(STEP_IN_STOP, _attack.attack_range * 0.5) if _attack.swing_travel > 0.0 else STEP_IN_STOP
var _step_target: Node3D
var _step_left: float = 0.0

## Melee autos step in toward the enemy the aim assist locked onto (if they aren't already in
## the fighter's face), and turn to face them, so palms connect instead of whiffing short.
func _step_in(aim: AimContext) -> void:
	var movement := user as CharacterMovement
	var target := aim.hit_node as CharacterMovement   # an enemy, not whatever the aim ray hit
	if not _attack.basic_attack or movement == null or movement.net_puppet or target == null or not movement.is_on_floor():
		return
	var offset := target.global_position - user.global_position
	offset.y = 0.0
	if offset.length() < _stop_distance() or offset.length() > _attack.attack_range + AutoAim.EXTRA_REACH + 0.5:
		return
	_step_target = target
	_step_left = STEP_IN_SECONDS
	movement.face_direction(_forward, _attack.startup_seconds + _attack.active_seconds + 0.1)

## Keeps the step going (ground friction would stop a single push) until close or out of time.
func _update_step(delta: float) -> void:
	_step_left -= delta
	var movement := user as CharacterMovement
	if movement == null or not is_instance_valid(_step_target) or AutoAim.is_dodging(_step_target) or movement.is_staggered():
		_step_left = 0.0
		return
	var offset := _step_target.global_position - user.global_position
	offset.y = 0.0
	if offset.length() <= _stop_distance():
		_step_left = 0.0
		return
	var step := offset.normalized() * STEP_IN_SPEED
	movement.velocity.x = step.x
	movement.velocity.z = step.z

static func _skeleton_of(body: Node) -> Skeleton3D:
	var rig := body.get_node_or_null("VisualRig") if body != null else null
	var skeletons := rig.find_children("*", "Skeleton3D", true, false) if rig != null else []
	return skeletons[0] as Skeleton3D if not skeletons.is_empty() else null

func is_winding_up() -> bool:
	return _attack != null and _elapsed < _startup

func seconds_to_impact() -> float:
	return _startup - _elapsed if is_winding_up() else INF

func threat_range() -> float:
	return _attack.attack_range + 1.0 if _attack != null else 0.0

func cancel() -> void:
	if is_winding_up() and is_instance_valid(_effect_root):
		_effect_root.queue_free()
	super.cancel()

func _physics_process(delta: float) -> void:
	if _attack == null:
		return
	_elapsed += delta
	if _step_left > 0.0:
		_update_step(delta)
		# Hold the blow until the step brings them into reach (a lunge, not a whiff).
		if _step_left > 0.0 and is_instance_valid(_step_target) \
				and Vector2(_step_target.global_position.x - user.global_position.x, _step_target.global_position.z - user.global_position.z).length() > _attack.attack_range * 0.8:
			_elapsed = minf(_elapsed, _startup)
	var window_end := _startup + _attack.active_seconds
	if _elapsed >= _startup and _elapsed <= window_end:
		_sweep_hit_area()
	if _elapsed > window_end:
		finish()

func _get_horizontal_aim_direction(aim: AimContext) -> Vector3:
	var direction := aim.direction
	if aim.has_target_position:
		direction = aim.target_position - user.global_position
	direction.y = 0.0
	return direction.normalized()

func _sweep_hit_area() -> void:
	var angle_step_degrees := maxf(4.0, rad_to_deg(_attack.hit_radius / maxf(_attack.attack_range, 0.1)))
	var ray_count := maxi(1, ceili((_attack.cone_half_angle_degrees * 2.0) / angle_step_degrees))
	var radial_step := maxf(_attack.hit_radius * 1.5, 0.25)
	var radial_count := maxi(1, ceili(_attack.attack_range / radial_step))
	var space_state := user.get_world_3d().direct_space_state
	var sphere := SphereShape3D.new()
	sphere.radius = _attack.hit_radius
	for ray_index in range(ray_count + 1):
		var ratio := float(ray_index) / float(ray_count)
		var angle := deg_to_rad(lerpf(-_attack.cone_half_angle_degrees, _attack.cone_half_angle_degrees, ratio))
		var ray_direction := _forward.rotated(Vector3.UP, angle)
		for radial_index in range(radial_count + 1):
			var distance := minf(float(radial_index) * radial_step, _attack.attack_range)
			var query := PhysicsShapeQueryParameters3D.new()
			query.shape = sphere
			query.transform = Transform3D(Basis.IDENTITY, user.global_position + Vector3.UP * _attack.strike_height + ray_direction * distance)
			query.collision_mask = HealthComponent.HURTBOX_MASK   # only damageable bodies (was every layer incl. the level)
			query.collide_with_bodies = true
			query.collide_with_areas = true
			query.exclude = _exclude_rids
			for result in space_state.intersect_shape(query, 32):
				_damage_collider(result.get("collider") as Node)

func _damage_collider(collider: Node) -> void:
	var target := collider
	while target != null:
		var health := target as HealthComponent
		if health == null:
			health = target.get_node_or_null("HealthComponent") as HealthComponent
		if health != null:
			var target_id := health.get_instance_id()
			if _hit_target_ids.has(target_id):
				return
			var target_body := target as Node3D
			if target_body == null or not _target_is_in_arc(target_body):
				return
			if DamageService.apply_ability_hit(target, _attack.melee_damage, user, _forward, _attack, _attack.effect_color):
				_hit_target_ids[target_id] = true
				if _attack.effect_style == MeleeAttackDefinition.EffectStyle.INK:
					ShadowFx.ink_splash(target_body.global_position + Vector3.UP * _attack.strike_height, _forward, _attack.effect_color)
			elif DamageService.intercepted:
				_hit_target_ids[target_id] = true
			return
		target = target.get_parent()

func _target_is_in_arc(target: Node3D) -> bool:
	var offset := target.global_position - user.global_position
	offset.y = 0.0
	var distance := offset.length()
	if distance > _attack.attack_range or distance <= 0.001:
		return false
	var direction := offset / distance
	var minimum_dot := cos(deg_to_rad(_attack.cone_half_angle_degrees))
	return direction.dot(_forward) >= minimum_dot

func _collect_excluded_rids(node: Node) -> void:
	var collision_object := node as CollisionObject3D
	if collision_object != null:
		_exclude_rids.append(collision_object.get_rid())
	for child in node.get_children():
		_collect_excluded_rids(child)

func _spawn_melee_arc() -> void:
	_effect_root = Node3D.new()
	_effect_root.name = "MeleeArc"
	get_tree().current_scene.add_child(_effect_root)
	_effect_root.global_position = _origin
	_effect_root.look_at(_origin + _forward, Vector3.UP)
	var arc_mesh := ImmediateMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Additive and see-through so a whip passing the camera doesn't fill the screen.
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	material.distance_fade_min_distance = 0.6
	material.distance_fade_max_distance = 2.6
	material.albedo_color = Color(_attack.effect_color, _attack.effect_color.a * 0.7)
	material.emission_enabled = true
	material.emission = Color(_attack.effect_color.r, _attack.effect_color.g, _attack.effect_color.b, 1.0)
	material.emission_energy_multiplier = _attack.effect_intensity
	var steps := 20
	var spread := deg_to_rad(_attack.cone_half_angle_degrees)
	arc_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, material)
	for step in range(steps + 1):
		var ratio := float(step) / float(steps)
		var angle := lerpf(-spread, spread, ratio)
		var curve_lift := sin(ratio * PI) * _attack.arc_width * 0.8
		var outer_radius := _attack.attack_range
		var inner_radius := maxf(0.0, outer_radius - _attack.arc_width)
		arc_mesh.surface_add_vertex(Vector3(sin(angle) * outer_radius, curve_lift, -cos(angle) * outer_radius))
		arc_mesh.surface_add_vertex(Vector3(sin(angle) * inner_radius, curve_lift + _attack.arc_width, -cos(angle) * inner_radius))
	arc_mesh.surface_end()
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = arc_mesh
	_effect_root.add_child(mesh_instance)
	var tween := _effect_root.create_tween()
	tween.tween_interval(_startup + _attack.active_seconds)
	tween.tween_property(material, "albedo_color:a", 0.0, maxf(ARC_VISUAL_LIFETIME - _startup - _attack.active_seconds, 0.03))
	tween.tween_callback(_effect_root.queue_free)
