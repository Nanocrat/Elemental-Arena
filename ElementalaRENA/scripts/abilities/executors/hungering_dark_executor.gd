class_name HungeringDarkExecutor
extends AbilityExecutor
## Hungering Dark (RMB): hold to charge. Shadow turns to face the aim like a charged shot and
## slows down while a shadow maw opens in front of him; an active Shadow Double turns the same
## way and opens its own maw. Enemy projectiles that reach a maw are swallowed and kept (held,
## hidden, harmless). On release (or when the hold runs out) every maw fires a slow shadow orb
## at the aim that drifts toward the nearest enemy and bursts: `spit_damage` around it, and every
## projectile its maw swallowed flies out again as Shadow's own, at the nearest enemy.

const HOLD_SPEED: float = 0.45

var _shadow: ShadowDefinition
var _movement: CharacterMovement
var _aim_provider: AimProvider
var _left: float = 0.0
## One entry per maw: {"maw": Node3D, "double": ShadowDoubleExecutor or null, "swallowed": Array}.
var _maws: Array[Dictionary] = []
var _fired: bool = false

func activate(aim: AimContext) -> bool:
	_shadow = definition as ShadowDefinition
	if _shadow == null or aim == null or user == null or not user.is_inside_tree():
		return false
	_left = _shadow.hold_seconds
	_movement = user as CharacterMovement
	_aim_provider = user.get_node_or_null("AimProvider") as AimProvider
	if _movement != null:
		_movement.speed_multiplier = HOLD_SPEED
	_maws.append({"maw": _build_maw(), "double": null, "swallowed": []})
	for node in get_tree().get_nodes_in_group(ShadowDoubleExecutor.GROUP):
		var double := node as ShadowDoubleExecutor
		if double != null and double.user == user and double.get_double() != null:
			_maws.append({"maw": _build_maw(), "double": double, "swallowed": []})
	Sound.play(&"wind_gust", user.global_position + Vector3.UP, -6.0, 0.2)
	return true

func release(aim: AimContext) -> void:
	if _shadow != null:
		_fire(aim)

## Where a maw sits: in front of the chest of `body` (Shadow or his Double).
static func maw_center_of(body: Node3D) -> Vector3:
	return body.global_position + Vector3.UP * 1.25 - body.global_basis.z * 1.3

## Shadow's own maw centre.
func maw_center() -> Vector3:
	return maw_center_of(user)

## Projectiles swallowed so far, over all maws.
func swallowed_count() -> int:
	var total := 0
	for entry in _maws:
		total += (entry["swallowed"] as Array).size()
	return total

func _aim_direction() -> Vector3:
	var direction := -user.global_basis.z
	if _aim_provider != null:
		direction = _aim_provider.get_aim_context().direction
	return Vector3(direction.x, 0.0, direction.z).normalized() if Vector2(direction.x, direction.z).length_squared() > 0.001 else -user.global_basis.z

func _physics_process(delta: float) -> void:
	if _shadow == null or _fired:
		return
	_left -= delta
	var facing := _aim_direction()
	if _movement != null:
		_movement.face_direction(facing, 0.15)
	for entry in _maws:
		var body := _body_of(entry)
		var maw := entry["maw"] as Node3D
		if body == null or not is_instance_valid(maw):
			continue
		var double := _double_of(entry)
		if double != null:
			double.set_facing_override(facing)
		var center := maw_center_of(body)
		maw.global_position = center
		maw.rotate_object_local(Vector3.FORWARD, delta * 4.0)
		_swallow_near(entry, center)
		for projectile in entry["swallowed"]:
			if is_instance_valid(projectile):
				(projectile as Node3D).global_position = center
	if _left <= 0.0:
		_fire(_aim_provider.get_aim_context() if _aim_provider != null else null)

## The Double behind a maw, or null when it is Shadow's own maw or the Double has vanished.
## (Checked before the cast: casting a freed Double is an error, which used to abort _fire every
## frame and spray orbs.)
func _double_of(entry: Dictionary) -> ShadowDoubleExecutor:
	var raw: Variant = entry["double"]
	if raw == null or not is_instance_valid(raw):
		return null
	return raw as ShadowDoubleExecutor

func _body_of(entry: Dictionary) -> Node3D:
	if entry["double"] == null:
		return user
	var double := _double_of(entry)
	return double.get_double() if double != null else null

func _swallow_near(entry: Dictionary, center: Vector3) -> void:
	var swallowed := entry["swallowed"] as Array
	for node in get_tree().get_nodes_in_group(ElementalProjectile.GROUP):
		var projectile := node as ElementalProjectile
		if projectile == null or projectile.is_queued_for_deletion() or projectile.get_owner_node() == user or swallowed.has(projectile):
			continue
		if _is_held_anywhere(projectile) or projectile.global_position.distance_to(center) > _shadow.maw_radius:
			continue
		if swallowed.size() >= _shadow.max_spit:
			ShadowFx.puff(projectile.global_position, 10)
			projectile.queue_free()   # a full maw still eats it, it just can't give it back
			continue
		projectile.set_meta(&"swallow_speed", maxf(projectile.velocity.length(), 12.0))
		projectile.set_meta(&"swallow_layer", projectile.collision_layer)
		projectile.collision_layer = 0
		projectile.hold()
		projectile.visible = false
		swallowed.append(projectile)
		ShadowFx.puff(projectile.global_position, 12)
		var maw := entry["maw"] as Node3D
		if is_instance_valid(maw):
			maw.scale = Vector3.ONE * (1.0 + 0.12 * mini(swallowed.size(), 5))

func _is_held_anywhere(projectile: ElementalProjectile) -> bool:
	for entry in _maws:
		if (entry["swallowed"] as Array).has(projectile):
			return true
	return false

## Every maw fires its orb toward the aim.
func _fire(aim: AimContext) -> void:
	# One shot only, even if something below fails: never fire again from the next frame.
	if _fired:
		return
	_fired = true
	var target_point := Vector3.INF
	if aim != null and aim.has_target_position:
		target_point = aim.target_position
	for entry in _maws:
		var body := _body_of(entry)
		var double := _double_of(entry)
		if double != null and is_instance_valid(double):
			double.set_facing_override(Vector3.ZERO)
		if body == null:
			_drop(entry)
			continue
		var spawn := maw_center_of(body)
		var direction := (target_point - spawn) if target_point != Vector3.INF else _aim_direction()
		direction = direction.normalized() if direction.length_squared() > 0.01 else -body.global_basis.z
		var orb := ShadowOrb.new()
		orb.setup(user, _shadow, direction, entry["swallowed"], 1.0 if double == null else _shadow.mirror_damage_scale)
		Vfx.scene_root().add_child(orb)
		orb.global_position = spawn
		Vfx.burst(spawn, _shadow.shadow_color, 14, 6.0, 0.08, 0.3, 0.0, direction, 30.0)
	Sound.play(&"nova", maw_center(), -6.0)
	_end()

## A maw whose body is gone lets its catch go, harmlessly.
func _drop(entry: Dictionary) -> void:
	for projectile in entry["swallowed"]:
		if is_instance_valid(projectile):
			(projectile as Node).queue_free()
	(entry["swallowed"] as Array).clear()

func _build_maw() -> Node3D:
	var maw := Node3D.new()
	maw.top_level = true
	user.add_child(maw)
	maw.global_position = maw_center()
	var core := SphereMesh.new()
	core.radius = 0.55
	core.height = 1.1
	core.radial_segments = 10
	core.rings = 6
	var core_material := StandardMaterial3D.new()
	core_material.albedo_color = Color(0.01, 0.0, 0.02, 0.9)
	core_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	core_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	core.material = core_material
	var core_node := MeshInstance3D.new()
	core_node.mesh = core
	core_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	maw.add_child(core_node)
	var rim := TorusMesh.new()
	rim.inner_radius = 0.58
	rim.outer_radius = 0.7
	rim.rings = 12
	rim.ring_segments = 4
	rim.material = Vfx.glow_material(Color(_shadow.shadow_color, 0.9), 2.0)
	var rim_node := MeshInstance3D.new()
	rim_node.mesh = rim
	rim_node.rotation.x = PI * 0.5
	rim_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	maw.add_child(rim_node)
	maw.scale = Vector3.ONE * 0.2
	maw.create_tween().tween_property(maw, "scale", Vector3.ONE, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return maw

func _end() -> void:
	if _movement != null:
		_movement.speed_multiplier = 1.0
	for entry in _maws:
		var maw := entry["maw"] as Node3D
		if is_instance_valid(maw):
			maw.queue_free()
	_maws.clear()
	_shadow = null
	finish()

func cancel() -> void:
	if _shadow != null:
		for entry in _maws:
			_drop(entry)
		_end()
	else:
		super.cancel()

## The released orb: drifts along `direction`, bends toward the nearest enemy, bursts on reaching
## one, on hitting a wall or when its time runs out.
class ShadowOrb extends Node3D:
	var _source: Node3D
	var _shadow: ShadowDefinition
	var _direction: Vector3
	var _carried: Array = []
	var _scale: float = 1.0
	var _age: float = 0.0
	var _done: bool = false
	## A freed object can compare equal to null, so remember whether there was a caster.
	var _had_source: bool = false

	func setup(source: Node3D, shadow: ShadowDefinition, direction: Vector3, carried: Array, damage_scale: float) -> void:
		_source = source
		_had_source = source != null
		_shadow = shadow
		_direction = direction
		_carried = carried.duplicate()
		_scale = damage_scale

	func _ready() -> void:
		var core := SphereMesh.new()
		core.radius = 0.32 + 0.05 * mini(_carried.size(), 4)
		core.height = core.radius * 2.0
		core.material = Vfx.glow_material(Color(0.06, 0.02, 0.1, 0.95), 0.6, false)
		var mesh := MeshInstance3D.new()
		mesh.mesh = core
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mesh)
		var rim := CPUParticles3D.new()
		rim.amount = 26
		rim.lifetime = 0.5
		rim.local_coords = false
		rim.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		rim.emission_sphere_radius = core.radius
		rim.direction = Vector3.ZERO
		rim.spread = 180.0
		rim.initial_velocity_min = 0.2
		rim.initial_velocity_max = 0.6
		rim.gravity = Vector3.ZERO
		Vfx.style_glow_particles(rim, _shadow.shadow_color, 0.05)
		add_child(rim)
		rim.emitting = true

	func _physics_process(delta: float) -> void:
		if _done:
			return
		if _had_source and not is_instance_valid(_source):
			# Its Shadow is gone (round over): the orb and what it carries just fade.
			for projectile in _carried:
				if is_instance_valid(projectile):
					(projectile as Node).queue_free()
			queue_free()
			return
		_age += delta
		var prey := _nearest_enemy(12.0)
		if prey != null:
			var to := (prey.global_position + Vector3.UP - global_position).normalized()
			_direction = _direction.slerp(to, clampf(delta * 2.5, 0.0, 1.0)).normalized()
		var step := _direction * _shadow.orb_speed * delta
		var space := get_world_3d().direct_space_state
		var ray := PhysicsRayQueryParameters3D.create(global_position, global_position + step)
		if is_instance_valid(_source):
			ray.exclude = CombatQuery.collect_rids(_source)
		var wall := space.intersect_ray(ray)
		global_position += step
		for projectile in _carried:
			if is_instance_valid(projectile):
				(projectile as Node3D).global_position = global_position
		var close := prey != null and prey.global_position.distance_to(global_position - Vector3.UP) <= _shadow.orb_burst_radius
		if close or _age >= _shadow.orb_seconds or (not wall.is_empty() and HealthComponent.find_on(wall.get("collider")) == null):
			_burst()

	## Damage around the orb, then every carried projectile flies out at the nearest enemy.
	func _burst() -> void:
		_done = true
		var source := _source if is_instance_valid(_source) else null
		for target in CombatQuery.targets_in_sphere(self, global_position, _shadow.orb_burst_radius, source):
			DamageService.apply_ability_hit(target, _shadow.spit_damage * _scale, source, (target.global_position - global_position).normalized(), _shadow, _shadow.shadow_color)
		var prey := _nearest_enemy(40.0)
		for projectile in _carried:
			if not is_instance_valid(projectile):
				continue
			var shot := projectile as ElementalProjectile
			if shot == null:
				continue
			shot.collision_layer = int(shot.get_meta(&"swallow_layer", shot.collision_layer))
			shot.visible = true
			var toward := (prey.global_position + Vector3.UP - global_position) if prey != null else _direction
			toward = toward.normalized() if toward.length_squared() > 0.01 else _direction
			toward = (toward + Vector3(randf_range(-0.08, 0.08), randf_range(-0.03, 0.05), randf_range(-0.08, 0.08))).normalized()
			shot.deflect(source, toward * float(shot.get_meta(&"swallow_speed", 20.0)), _scale)
		_carried.clear()
		ShadowFx.puff(global_position, 30)
		Vfx.ring(global_position - Vector3.UP, _shadow.orb_burst_radius * 1.2, _shadow.shadow_color, 0.3, 0.3)
		Sound.play(&"nova", global_position, -4.0)
		queue_free()

	func _nearest_enemy(within: float) -> Node3D:
		var best: Node3D
		var best_distance := within
		for node in get_tree().get_nodes_in_group(&"fighters"):
			var fighter := node as Node3D
			if fighter == null or fighter == _source:
				continue
			var health := HealthComponent.find_on(fighter)
			if health == null or not health.is_alive() or not DamageService.can_damage(_source, health):
				continue
			var distance := fighter.global_position.distance_to(global_position)
			if distance < best_distance:
				best_distance = distance
				best = fighter
		return best
