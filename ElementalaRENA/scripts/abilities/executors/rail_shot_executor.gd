class_name RailShotExecutor
extends AbilityExecutor
## Rail Shot: hold to gather a crackling charge in the hand, release to fire an instant,
## piercing beam. Damage and push scale with the charge; a full charge shoves.

var _bolt: LightningDefinition
var _movement: CharacterMovement
var _aim_provider: AimProvider
var _elapsed: float = 0.0
var _spark: MeshInstance3D
var _loop: AudioStreamPlayer3D
var _fired: bool = false

## Rail Shot spends all of Lightning's Charge: damage x (1 + charge x this).
const RAIL_CHARGE_BONUS: float = 1.0
## Charge fraction the last shot spent (tests and effects read it).
var last_charge_spent: float = 0.0

func activate(_aim: AimContext) -> bool:
	_bolt = definition as LightningDefinition
	if _bolt == null or user == null:
		return false
	_movement = user as CharacterMovement
	_aim_provider = user.get_node_or_null("AimProvider") as AimProvider
	if _movement != null:
		_movement.speed_multiplier = 0.6
	var mesh := SphereMesh.new()
	mesh.radius = 0.12
	mesh.height = 0.24
	mesh.material = Vfx.glow_material(Color(_bolt.bolt_color.lightened(0.4), 1.0), 4.0, false)
	_spark = MeshInstance3D.new()
	_spark.mesh = mesh
	user.add_child(_spark)
	_spark.position = Vector3(0.3, 1.3, -0.55)
	_loop = Sound.loop(&"electric_loop", user, -6.0)
	return true

func charge() -> float:
	return clampf(_elapsed / maxf(_bolt.charge_seconds, 0.01), 0.0, 1.0) if _bolt != null else 0.0

func _physics_process(delta: float) -> void:
	if _bolt == null or _fired:
		return
	_elapsed += delta
	var amount := charge()
	_spark.scale = Vector3.ONE * lerpf(0.6, 1.6, amount) * (1.0 + randf_range(-0.15, 0.15))
	if randf() < 0.35:
		var from := _spark.global_position
		LightningArc.strike(from, from + Vector3(randf_range(-1, 1), randf_range(-0.5, 1), randf_range(-1, 1)).normalized() * lerpf(0.3, 0.8, amount), _bolt.bolt_color, 0.06, 0.02)
	if _aim_provider != null and _movement != null:
		var direction := _aim_provider.get_aim_context().direction
		_movement.face_direction(Vector3(direction.x, 0.0, direction.z), 0.15)
	if _elapsed >= _bolt.max_hold_seconds:
		release(_aim_provider.get_aim_context() if _aim_provider != null else null)

func release(aim: AimContext) -> void:
	if _bolt == null or _fired:
		return
	_fired = true
	var amount := charge()
	var origin := _spark.global_position
	var direction := -user.global_transform.basis.z
	if aim != null:
		direction = aim.direction
		if aim.has_target_position and aim.target_position.distance_to(origin) > 1.0:
			direction = (aim.target_position - origin).normalized()
	var end := origin + direction * _bolt.beam_range
	# The beam stops at walls and terrain, but passes through fighters.
	var wall := user.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(origin, end, 1, CombatQuery.collect_rids(user)))
	var exclusions := CombatQuery.collect_rids(user)
	while not wall.is_empty() and HealthComponent.find_on(wall.get("collider") as Node) != null:
		exclusions.append((wall.get("collider") as CollisionObject3D).get_rid())
		wall = user.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(origin, end, 1, exclusions))
	if not wall.is_empty():
		end = wall.position
	var damage := lerpf(_bolt.min_damage, _bolt.max_damage, amount)
	# Lightning's Charge (built by running) is spent here: up to double damage.
	var abilities := user.get_node_or_null("AbilityController") as AbilityController
	var charge := abilities.spend_gauge() if abilities != null and abilities.uses_gauge() and abilities.get_element().gauge_source == ElementDefinition.GaugeSource.MOVING else 0.0
	damage *= 1.0 + charge * RAIL_CHARGE_BONUS
	last_charge_spent = charge
	var reaction := _bolt.duplicate() as LightningDefinition
	reaction.knockback_force = lerpf(_bolt.min_knockback, _bolt.max_knockback, amount)
	reaction.extra_static_stacks = 2 if amount >= 1.0 else 1
	var hit: Dictionary = {}
	var length := origin.distance_to(end)
	var step := 0.6
	var travelled := 0.0
	while travelled <= length:
		for target in CombatQuery.targets_in_sphere(user, origin + direction * travelled, 0.6, user):
			if hit.has(target.get_instance_id()):
				continue
			hit[target.get_instance_id()] = true
			DamageService.apply_ability_hit(target, damage, user, direction, reaction, _bolt.bolt_color, lerpf(0.8, 1.6, amount))
		travelled += step
	# A thick bright beam with a few side forks.
	LightningArc.strike(origin, end, _bolt.bolt_color, lerpf(0.18, 0.32, amount), lerpf(0.05, 0.14, amount))
	LightningArc.strike(origin, end, Color.WHITE, 0.12 + 0.1 * charge, lerpf(0.02, 0.05, amount) + 0.06 * charge)
	if charge > 0.2:
		LightningArc.strike(origin + Vector3.UP * 0.2, end, _bolt.bolt_color.lightened(0.4), 0.25, 0.08 * charge)
	Vfx.burst(end, _bolt.bolt_color, 20, 8.0, 0.05, 0.3, 0.0, -direction, 60.0)
	Vfx.flash_light(origin, _bolt.bolt_color, 6.0, 8.0, 0.15)
	Sound.play(&"thunder" if amount >= 1.0 else &"zap", origin, lerpf(-2.0, 4.0, amount))
	var rig := user.get_node_or_null("VisualRig") as PlayerAnimationController
	if rig != null:
		rig.play_action(&"bend/palm_strike_r", 1.8)
	var feel := get_tree().root.get_node_or_null(^"GameFeel")
	if feel != null and amount >= 1.0:
		feel.call("shake", 0.3, origin)
	_end()

func _end() -> void:
	if _movement != null:
		_movement.speed_multiplier = 1.0
	if is_instance_valid(_spark):
		_spark.queue_free()
	Sound.stop(_loop, 0.05)
	_bolt = null
	finish()

func cancel() -> void:
	if _bolt != null:
		_end()
	else:
		super.cancel()
