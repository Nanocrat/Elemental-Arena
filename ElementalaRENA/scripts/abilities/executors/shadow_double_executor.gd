class_name ShadowDoubleExecutor
extends AbilityExecutor
## Shadow Double: summons a shadow of the bender at the aimed spot. It copies his pose every frame
## (so it plays the same animation) and mirrors his attacks from where it stands at reduced
## damage, facing the nearest enemy: palm strikes, Dusk Blades, Shadow Meld (it sinks and rises
## with its own uppercut), Hungering Dark (it opens its own maw, facing his aim) and Grasping
## Dark (tendrils also rise under it: it is a shadow anchor). Press again to sink into the
## ground and rise where the double is; it bursts into blinding mist at once. It also bursts when it runs out, when an enemy steps up to it, when
## an enemy projectile touches it, when an enemy melee swing reaches it, when an enemy casts close
## to it, or when an enemy's telegraphed area covers it. (No HealthComponent: every peer sees the
## same casts, so the burst stays in sync online without routing hits to a non-fighter.)

## Every active double's executor is in this group (Meld and Hungering Dark find theirs here).
const GROUP: StringName = &"shadow_doubles"
const PROJECTILE_TOUCH: float = 0.9
## An enemy casting a non-melee move this close to the double catches it in the blast.
const CAST_REACH: float = 3.5

var _shadow: ShadowDefinition
var _double: Node3D
var _source_skeleton: Skeleton3D
var _copy_skeleton: Skeleton3D
var _age: float = 0.0
var _abilities: AbilityController
var _enemy_abilities: Array[AbilityController] = []
## While set (Hungering Dark held), the double faces this way instead of the nearest enemy.
var _facing_override: Vector3 = Vector3.ZERO
var _melded: bool = false

func activate(aim: AimContext) -> bool:
	_shadow = definition as ShadowDefinition
	if _shadow == null or aim == null or user == null or not user.is_inside_tree():
		return false
	var spot := ShadowFx.ground_at_aim(user, aim, _shadow.placement_range)
	_double = _build_double(spot)
	if _double == null:
		return false
	_abilities = user.get_node_or_null("AbilityController") as AbilityController
	if _abilities != null:
		_abilities.ability_started.connect(_mirror)
	for node in get_tree().get_nodes_in_group(&"fighters"):
		var enemy := node as Node3D
		var enemy_abilities := enemy.get_node_or_null("AbilityController") as AbilityController if enemy != null and enemy != user else null
		if enemy_abilities != null:
			enemy_abilities.ability_started.connect(_on_enemy_ability.bind(enemy))
			_enemy_abilities.append(enemy_abilities)
	add_to_group(GROUP)
	_double.set_meta(&"anchor_owner", user)
	_double.add_to_group(ShadowFx.ANCHOR_GROUP)
	ShadowFx.puff(spot + Vector3.UP * 0.2, 30)
	Vfx.ring(spot, 1.6, _shadow.shadow_color, 0.4, 0.25)
	Sound.play(&"wind_gust", spot + Vector3.UP, -8.0, 0.3)
	return true

## The double's node (null once it has burst).
func get_double() -> Node3D:
	return _double if is_instance_valid(_double) else null

## Hungering Dark: face `direction` while it's held (ZERO = back to facing the nearest enemy).
func set_facing_override(direction: Vector3) -> void:
	_facing_override = Vector3(direction.x, 0.0, direction.z).normalized() if direction.length_squared() > 0.001 else Vector3.ZERO

## Shadow Meld: sink with him (hidden, can't be touched), then rise with a mirrored uppercut.
func mirror_meld(sinking: bool) -> void:
	if not is_instance_valid(_double) or _shadow == null:
		return
	_melded = sinking
	ShadowFx.puff(_double.global_position + Vector3.UP * 0.5, 20)
	_double.visible = not sinking
	if not sinking:
		var meld := _abilities.get_ability(&"e") as ShadowDefinition if _abilities != null else null
		ShadowMeldExecutor.uppercut(user, _double.global_position, meld if meld != null else _shadow, _shadow.mirror_damage_scale)

func can_recast() -> bool:
	return _shadow != null and _age > 0.15

## Sink into the ground here, rise at the double, and burst it into mist.
func recast(_aim: AimContext) -> void:
	if not can_recast() or not is_instance_valid(_double):
		return
	var spot := _double.global_position
	ShadowFx.puff(user.global_position + Vector3.UP * 0.3, 26)
	user.global_position = spot + Vector3.UP * 0.05
	var body := user as CharacterBody3D
	if body != null:
		body.velocity = Vector3.ZERO
	ShadowFx.fade(user, 0.35)
	_burst()

func _physics_process(delta: float) -> void:
	if _shadow == null:
		return
	_age += delta
	if not is_instance_valid(_double):
		_end()
		return
	_copy_pose()
	var prey := _nearest_enemy(30.0)
	if _facing_override != Vector3.ZERO:
		_double.global_basis = Basis.looking_at(_facing_override, Vector3.UP)   # fighters face -Z
	elif prey != null:
		var to := prey.global_position - _double.global_position
		to.y = 0.0
		if to.length_squared() > 0.01:
			_double.global_basis = Basis.looking_at(to.normalized(), Vector3.UP)
	if _age >= _shadow.double_seconds or (_age >= _shadow.arm_seconds and not _melded and _touched(prey)):
		_burst()

## An enemy's swing or close cast catches the (armed) double.
func _on_enemy_ability(ability: AbilityDefinition, caster: Node3D) -> void:
	if _shadow == null or _age < _shadow.arm_seconds or _melded or not is_instance_valid(_double) or not is_instance_valid(caster):
		return
	var offset := _double.global_position - caster.global_position
	offset.y = 0.0
	var melee := ability as MeleeAttackDefinition
	if melee != null:
		var facing := -caster.global_basis.z
		facing.y = 0.0
		if offset.length() <= melee.attack_range + 0.6 and (offset.length() < 0.8 or offset.normalized().dot(facing.normalized()) >= cos(deg_to_rad(melee.cone_half_angle_degrees + 20.0))):
			_burst()
	elif offset.length() <= CAST_REACH and ability.projectile_scene == null:
		_burst()   # projectiles get their own touch check

func _touched(prey: Node3D) -> bool:
	if prey != null and prey.global_position.distance_to(_double.global_position) <= _shadow.trigger_radius:
		return true
	# Telegraphed enemy areas (blasts, ultimates) covering the double.
	for node in get_tree().get_nodes_in_group(&"danger_zone"):
		var radius: float = node.get("danger_radius")
		if radius <= 0.0 or node.get("user") == user:
			continue
		var centre: Vector3 = node.get("danger_center")
		if Vector2(centre.x - _double.global_position.x, centre.z - _double.global_position.z).length() <= radius:
			return true
	for node in get_tree().get_nodes_in_group(ElementalProjectile.GROUP):
		var projectile := node as ElementalProjectile
		if projectile == null or projectile.get_owner_node() == user:
			continue
		if projectile.global_position.distance_to(_double.global_position + Vector3.UP) <= PROJECTILE_TOUCH:
			projectile.queue_free()
			return true
	return false

func _copy_pose() -> void:
	if not is_instance_valid(_source_skeleton) or not is_instance_valid(_copy_skeleton):
		return
	for bone in range(mini(_source_skeleton.get_bone_count(), _copy_skeleton.get_bone_count())):
		_copy_skeleton.set_bone_pose_position(bone, _source_skeleton.get_bone_pose_position(bone))
		_copy_skeleton.set_bone_pose_rotation(bone, _source_skeleton.get_bone_pose_rotation(bone))
		_copy_skeleton.set_bone_pose_scale(bone, _source_skeleton.get_bone_pose_scale(bone))

## Repeats the bender's attacks from the double, toward the nearest enemy: melee swings and Dusk
## Blades' fan. (Meld, Hungering Dark and Grasping Dark mirror
## through their own executors; Dread Mark and Nightfall act on the enemy and aren't copied.)
func _mirror(ability: AbilityDefinition) -> void:
	if _shadow == null or _melded or not is_instance_valid(_double) or ability == null or ability == _shadow:
		return
	var prey := _nearest_enemy(40.0)
	var origin := _double.global_position
	var forward := -_double.global_basis.z
	if prey != null:
		forward = prey.global_position - origin
		forward.y = 0.0
		forward = forward.normalized()
	var source := user if is_instance_valid(user) else null
	if ability is MeleeAttackDefinition:
		var melee := ability as MeleeAttackDefinition
		for target in CombatQuery.targets_in_sphere(_double, origin + Vector3.UP + forward * melee.attack_range * 0.5, melee.attack_range * 0.65, source):
			var offset := target.global_position - origin
			offset.y = 0.0
			if offset.length() <= melee.attack_range + 0.4 and offset.normalized().dot(forward) >= cos(deg_to_rad(melee.cone_half_angle_degrees + 15.0)):
				DamageService.apply_ability_hit(target, melee.melee_damage * _shadow.mirror_damage_scale, source, forward, melee, melee.effect_color, 0.7)
		if melee.effect_style == MeleeAttackDefinition.EffectStyle.INK:
			InkTrail.follow(_copy_skeleton, melee.trail_bones, melee.startup_seconds + melee.active_seconds + 0.08, melee.effect_color)
		else:
			Vfx.burst(origin + Vector3.UP * melee.strike_height + forward * 0.9, _shadow.shadow_color, 10, 5.0, 0.07, 0.25, 0.0, forward, 35.0)
	elif ability is ShadowDefinition and ability.projectile_scene != null and ability.executor_scene != null \
			and ability.executor_scene.resource_path.get_file().begins_with("dusk_blades"):
		var blades := ability as ShadowDefinition
		var spawn := origin + Vector3.UP * blades.projectile_spawn_height + forward * blades.projectile_spawn_distance
		var aim_point := prey.global_position + Vector3.UP if prey != null else spawn + forward * 20.0
		DuskBladesExecutor.fire_fan(user, blades, spawn, (aim_point - spawn).normalized() * blades.projectile_speed,
			blades.projectile_damage * _shadow.mirror_damage_scale, blades.blade_count, blades.fan_degrees)

func _nearest_enemy(within: float) -> Node3D:
	var best: Node3D
	var best_distance := within
	for node in get_tree().get_nodes_in_group(&"fighters"):
		var fighter := node as Node3D
		if fighter == null or fighter == user:
			continue
		var health := HealthComponent.find_on(fighter)
		if health == null or not health.is_alive() or not DamageService.can_damage(user, health):
			continue
		var distance := fighter.global_position.distance_to(_double.global_position)
		if distance < best_distance:
			best_distance = distance
			best = fighter
	return best

## A copy of the bender's skinned model in shadow material, posed like him every frame.
func _build_double(spot: Vector3) -> Node3D:
	var rig := user.get_node_or_null("VisualRig")
	var skeletons := rig.find_children("*", "Skeleton3D", true, false) if rig != null else []
	if skeletons.is_empty():
		return null
	_source_skeleton = skeletons[0] as Skeleton3D
	var holder := Node3D.new()
	holder.name = "ShadowDouble"
	get_tree().current_scene.add_child(holder)
	holder.global_transform = Transform3D(user.global_basis, spot)
	_copy_skeleton = _source_skeleton.duplicate(0) as Skeleton3D
	holder.add_child(_copy_skeleton)
	_copy_skeleton.transform = user.global_transform.affine_inverse() * _source_skeleton.global_transform
	var material := ShadowFx.shadow_material()
	for node in _copy_skeleton.find_children("*", "", true, false):
		var mesh := node as GeometryInstance3D
		if mesh != null:
			mesh.material_override = material
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mesh.transparency = 0.0
		elif not (node is Skeleton3D or node is Node3D):
			node.queue_free()
	var smoke := CPUParticles3D.new()
	smoke.amount = 24
	smoke.lifetime = 0.9
	smoke.local_coords = false
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 0.35
	smoke.direction = Vector3.UP
	smoke.spread = 25.0
	smoke.initial_velocity_min = 0.4
	smoke.initial_velocity_max = 1.0
	smoke.gravity = Vector3.ZERO
	Vfx.style_glow_particles(smoke, _shadow.shadow_color, 0.05)
	holder.add_child(smoke)
	smoke.position = Vector3.UP * 0.9
	smoke.emitting = true
	return holder

func _burst() -> void:
	if _shadow == null:
		return
	var spot := _double.global_position if is_instance_valid(_double) else user.global_position
	ShadowFx.mist(spot, _shadow.mist_radius, _shadow.mist_seconds, _shadow.blind_seconds, user if is_instance_valid(user) else null)
	_end()

func _end() -> void:
	remove_from_group(GROUP)
	if _abilities != null and _abilities.ability_started.is_connected(_mirror):
		_abilities.ability_started.disconnect(_mirror)
	for enemy_abilities in _enemy_abilities:
		if is_instance_valid(enemy_abilities):
			for connection in enemy_abilities.ability_started.get_connections():
				if connection["callable"].get_object() == self:
					enemy_abilities.ability_started.disconnect(connection["callable"])
	_enemy_abilities.clear()
	if is_instance_valid(_double):
		_double.queue_free()
	_shadow = null
	finish()

func cancel() -> void:
	if _shadow != null:
		_end()
	else:
		super.cancel()
