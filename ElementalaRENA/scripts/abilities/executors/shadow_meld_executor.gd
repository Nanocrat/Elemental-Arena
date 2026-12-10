class_name ShadowMeldExecutor
extends AbilityExecutor
## Shadow Meld (E): Shadow sinks into the ground as a dark puddle; walking into a wall, he clings
## to it and travels over it as a shadow (toward the wall climbs, away descends, sideways runs
## along it; where it ends he pops onto the top). While melded he can't be hit
## or targeted (no collision layer, `untargetable` meta), moves faster and can't attack or cast.
## The time comes from his Umbra gauge (empty = meld_min_seconds, full = meld_max_seconds; free
## during Nightfall). Press E again or run out to rise with an uppercut that launches whoever is
## close and leaves a small slowing pool (a shadow anchor for Grasping Dark). Surfacing from a
## wall springs him off it (the uppercut still hits around him, no pool). An active Shadow
## Double melds and rises with him.

## Speed of the spring off a wall when surfacing on it.
const WALL_SPRING_OUT: float = 7.0
const WALL_SPRING_UP: float = 6.0
## How long he takes to swing upright after coming out of a wall sideways.
const EMERGE_SECONDS: float = 0.35

const UPPERCUT_CLIP: StringName = &"mixamo/Uppercut"
## Delay from surfacing to the uppercut's hit (the clip's rising strike).
const UPPERCUT_HIT_DELAY: float = 0.14

var _shadow: ShadowDefinition
var _movement: CharacterMovement
var _rig: Node3D
var _puddle: Node3D
var _saved_layer: int = 0
var _seconds: float = 0.0
var _age: float = 0.0
var _melded: bool = false

func activate(_aim: AimContext) -> bool:
	_shadow = definition as ShadowDefinition
	_movement = user as CharacterMovement
	if _shadow == null or _movement == null or not user.is_inside_tree():
		return false
	var abilities := user.get_node_or_null("AbilityController") as AbilityController
	var fraction := 1.0
	if abilities != null and not bool(user.get_meta(&"nightfall_active", false)):
		fraction = abilities.spend_gauge()
	_seconds = lerpf(_shadow.meld_min_seconds, _shadow.meld_max_seconds, fraction)
	_sink()
	for double in get_tree().get_nodes_in_group(ShadowDoubleExecutor.GROUP):
		if double.get("user") == user:
			double.call("mirror_meld", true)
	return true

## Seconds this meld lasts (set from Umbra when cast).
func meld_seconds() -> float:
	return _seconds

func can_recast() -> bool:
	return _melded and _age > 0.2

func recast(_aim: AimContext) -> void:
	if can_recast():
		_surface()

func _physics_process(delta: float) -> void:
	if not _melded:
		return
	_age += delta
	if is_instance_valid(_puddle):
		var wall := _movement.get_cling_normal()
		var grow := _puddle.scale   # keep the sink-in tween's scale
		if wall != Vector3.ZERO:
			# Flat against the wall at chest height.
			_puddle.global_transform = Transform3D(_surface_basis(wall), user.global_position + Vector3.UP * 0.9 - wall * 0.42)
		else:
			_puddle.global_transform = Transform3D(Basis.IDENTITY, user.global_position + Vector3.UP * 0.05)
		_puddle.scale = grow
	if _age >= _seconds:
		_surface()

func _sink() -> void:
	_melded = true
	user.set_meta(&"shadow_melded", true)
	user.set_meta(&"untargetable", true)
	_saved_layer = _movement.collision_layer
	_movement.collision_layer = 0
	_movement.speed_multiplier = _shadow.meld_speed
	_movement.cling_enabled = true
	_rig = user.get_node_or_null("VisualRig") as Node3D
	if _rig != null:
		_rig.visible = false
	_puddle = _build_puddle()
	ShadowFx.puff(user.global_position + Vector3.UP * 0.6, 24)
	Vfx.ring(user.global_position, 1.4, _shadow.shadow_color, 0.3, 0.25)
	Sound.play(&"wind_gust", user.global_position + Vector3.UP, -6.0, 0.3)

## Rise: visible and hittable again, uppercut, exit pool.
func _surface() -> void:
	if not _melded:
		return
	var wall := _movement.get_cling_normal()
	_restore()
	if wall != Vector3.ZERO:
		_movement.velocity = wall * WALL_SPRING_OUT + Vector3.UP * WALL_SPRING_UP
		_emerge_from_wall(wall)
	var spot := user.global_position
	ShadowFx.puff(spot + Vector3.UP * 0.5, 30)
	Vfx.burst(spot + Vector3.UP * 0.4, _shadow.shadow_color, 26, 7.0, 0.08, 0.35, -4.0, Vector3.UP, 30.0)
	Sound.play(&"rock_crack", spot, -4.0, 0.2)
	var rig := _rig as PlayerAnimationController
	if rig != null:
		rig.play_action(UPPERCUT_CLIP, 1.4, true)
	if wall == Vector3.ZERO:
		ShadowFx.pool(spot, _shadow.exit_pool_radius, _shadow.exit_pool_seconds, _shadow.enemy_slow, user, _shadow.shadow_color)
	for double in get_tree().get_nodes_in_group(ShadowDoubleExecutor.GROUP):
		if double.get("user") == user:
			double.call("mirror_meld", false)
	await get_tree().create_timer(UPPERCUT_HIT_DELAY).timeout
	uppercut(user, user.global_position if wall != Vector3.ZERO and is_instance_valid(user) else spot, _shadow, 1.0)
	_shadow = null
	finish()

## The rising strike: launches everyone of `source`'s enemies within the uppercut radius of
## `spot`. The Shadow Double uses it too, at its mirror scale.
static func uppercut(source: Node3D, spot: Vector3, shadow: ShadowDefinition, damage_scale: float) -> void:
	if not is_instance_valid(source) or shadow == null:
		return
	for target in CombatQuery.targets_in_sphere(source, spot + Vector3.UP * 0.9, shadow.uppercut_radius, source):
		var push := target.global_position - spot
		push.y = 0.0
		DamageService.apply_ability_hit(target, shadow.uppercut_damage * damage_scale, source, push.normalized() if push.length_squared() > 0.01 else Vector3.ZERO,
			shadow, shadow.shadow_color, 1.2)
	Vfx.ring(spot, shadow.uppercut_radius, shadow.shadow_color, 0.35, 0.3)

func _restore() -> void:
	_melded = false
	if is_instance_valid(user):
		user.remove_meta(&"shadow_melded")
		user.remove_meta(&"untargetable")
		_movement.collision_layer = _saved_layer
		_movement.speed_multiplier = 1.0
		_movement.cling_enabled = false
		_movement.end_cling()
	if is_instance_valid(_rig):
		_rig.visible = true
	if is_instance_valid(_puddle):
		var tween := _puddle.create_tween()
		tween.tween_property(_puddle, "scale", Vector3(0.05, 1.0, 0.05), 0.2)
		tween.tween_callback(_puddle.queue_free)

## Coming out of the wall's hole: face away from the wall and start lying sideways, head first
## out of it (rig pitched -90°), then swing upright as he springs off.
func _emerge_from_wall(wall: Vector3) -> void:
	var out := Vector3(wall.x, 0.0, wall.z).normalized()
	if out == Vector3.ZERO:
		return
	user.rotation.y = atan2(-out.x, -out.z)   # fighters face -Z
	_movement.face_direction(out, EMERGE_SECONDS)
	if is_instance_valid(_rig):
		_rig.rotation.x = -PI * 0.5
		_rig.create_tween().tween_property(_rig, "rotation:x", 0.0, EMERGE_SECONDS).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## A basis whose Y axis is the wall's normal (the puddle disc lies flat on the wall).
static func _surface_basis(normal: Vector3) -> Basis:
	var side := normal.cross(Vector3.UP).normalized()
	return Basis(side, normal, side.cross(normal)).orthonormalized()

## The puddle he travels as: an ink disc with violet wisps rising off it.
func _build_puddle() -> Node3D:
	var puddle := Node3D.new()
	puddle.top_level = true
	user.add_child(puddle)
	puddle.global_position = user.global_position + Vector3.UP * 0.05
	var disc := CylinderMesh.new()
	disc.top_radius = 0.75
	disc.bottom_radius = 0.75
	disc.height = 0.02
	disc.radial_segments = 20
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(0.015, 0.005, 0.03, 0.85)
	disc.material = material
	var mesh := MeshInstance3D.new()
	mesh.mesh = disc
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	puddle.add_child(mesh)
	var wisps := CPUParticles3D.new()
	wisps.amount = 20
	wisps.lifetime = 0.7
	wisps.local_coords = false
	wisps.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	wisps.emission_ring_axis = Vector3.UP
	wisps.emission_ring_radius = 0.7
	wisps.emission_ring_inner_radius = 0.1
	wisps.emission_ring_height = 0.02
	wisps.direction = Vector3.UP
	wisps.spread = 12.0
	wisps.initial_velocity_min = 0.6
	wisps.initial_velocity_max = 1.4
	wisps.gravity = Vector3.ZERO
	Vfx.style_glow_particles(wisps, _shadow.shadow_color, 0.05)
	puddle.add_child(wisps)
	wisps.emitting = true
	puddle.scale = Vector3(0.2, 1.0, 0.2)
	puddle.create_tween().tween_property(puddle, "scale", Vector3.ONE, 0.15)
	return puddle

func cancel() -> void:
	if _melded:
		_restore()
	if _shadow != null:
		_shadow = null
		finish()
	else:
		super.cancel()

func _exit_tree() -> void:
	if _melded:
		_restore()
