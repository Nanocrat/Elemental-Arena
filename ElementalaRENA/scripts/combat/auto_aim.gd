class_name AutoAim
extends RefCounted
## Soft aim assist for basic attacks (D45): an auto nudges toward an enemy close to where it was
## aimed, and projectile autos curve after that enemy (ElementalProjectile.home_on). A fighter
## who is dodging (dodge roll, dash, untargetable Fade/Meld) is never picked, and a projectile
## loses its lock for good once its target dodges, so a well-timed dodge still makes autos miss.

## How far off the aim an enemy may stand and still be picked.
const CONE_DEGREES: float = 25.0
## Extra reach past an auto's own range for the pick (so a target stepping back is still found).
const EXTRA_REACH: float = 1.5
## Ranged autos (D46), modelled on Halo / Destiny "bullet magnetism" and Witchfire's aim assist:
## a narrow cone around the aim, full strength to an effective range then fading to nothing,
## and the shot is bent only part of the way, so a sloppy aim or a moving target still misses.
const RANGED_CONE_DEGREES: float = 8.0
const RANGED_FULL_RANGE: float = 12.0
const PROJECTILE_REACH: float = 20.0
## Share of the angle to the target that the launch is bent by (at full strength).
const RANGED_BEND: float = 0.5

## Assist strength for a target `distance` away: 1 up to the effective range, fading to 0 at reach.
static func ranged_strength(distance: float) -> float:
	if distance <= RANGED_FULL_RANGE:
		return 1.0
	return clampf(1.0 - (distance - RANGED_FULL_RANGE) / (PROJECTILE_REACH - RANGED_FULL_RANGE), 0.0, 1.0)

## True while `body` is dodging: rolling/dashing or untargetable (Shadow's Fade and Meld).
static func is_dodging(body: Node) -> bool:
	if body == null or DamageService.is_untargetable(body):
		return true
	var movement := body as CharacterMovement
	return movement != null and movement.movement_mode == CharacterMovement.MovementMode.DASH

## The enemy nearest the horizontal `direction` from `user`, within `reach` and the cone; null if none.
static func find_target(user: Node3D, direction: Vector3, reach: float, cone_degrees: float = CONE_DEGREES) -> CharacterMovement:
	if user == null or not user.is_inside_tree():
		return null
	var flat := Vector3(direction.x, 0.0, direction.z)
	if flat.length_squared() < 0.0001:
		return null
	flat = flat.normalized()
	var best: CharacterMovement = null
	var best_angle := deg_to_rad(cone_degrees)
	for node in user.get_tree().get_nodes_in_group(&"fighters"):
		var body := node as CharacterMovement
		if body == null or body == user:
			continue
		var health := HealthComponent.find_on(body)
		if health == null or not health.is_alive() or not DamageService.can_damage(user, health) or is_dodging(body):
			continue
		var offset := body.global_position - user.global_position
		offset.y = 0.0
		var distance := offset.length()
		if distance > reach or distance < 0.05:
			continue
		var angle := flat.angle_to(offset / distance)
		if angle <= best_angle:
			best_angle = angle
			best = body
	return best

## A blow with the body: the enemy near the aim, else whoever stands right in front. Toe to toe, the spot under the
## crosshair can lie well to the side of an enemy the fighter is squarely facing, and the blow used to swing past them (D91).
const CLOSE_RANGE: float = 3.2
const CLOSE_CONE: float = 80.0

static func find_blow_target(user: Node3D, direction: Vector3, reach: float, cone_degrees: float) -> CharacterMovement:
	var found := find_target(user, direction, reach, cone_degrees)
	var movement := user as CharacterMovement
	if found != null or movement == null:
		return found
	var facing := movement.aim_forward if movement.aim_forward.length_squared() > 0.01 else -user.global_basis.z
	return find_target(user, facing, minf(reach, CLOSE_RANGE), CLOSE_CONE)

## How far an auto reaches, for the pick.
static func reach_of(definition: AbilityDefinition) -> float:
	if definition is EarthAttackDefinition:
		return (definition as EarthAttackDefinition).target_range
	if definition is MeleeAttackDefinition:
		return (definition as MeleeAttackDefinition).attack_range + EXTRA_REACH
	if definition is TechniqueDefinition:
		return (definition as TechniqueDefinition).reach + EXTRA_REACH
	if definition.projectile_scene != null:
		return PROJECTILE_REACH
	return 6.0

## The aim, nudged onto an enemy near it (chest height); the original aim when nobody is close.
static func assist(user: Node3D, aim: AimContext, definition: AbilityDefinition) -> AimContext:
	if user == null or aim == null or definition == null:
		return aim
	var direction := aim.direction
	if aim.has_target_position:
		direction = aim.target_position - user.global_position
	if definition.projectile_scene != null or definition is TechniqueDefinition and (definition as TechniqueDefinition).reach > 10.0:
		return _ranged_assist(user, aim, direction)
	var target := find_target(user, direction, reach_of(definition))
	if target == null:
		return aim
	var chest := target.global_position + Vector3.UP * 1.0
	var assisted := AimContext.new(aim.origin, (chest - aim.origin).normalized())
	assisted.target_position = chest
	assisted.has_target_position = true
	assisted.hit_node = target
	return assisted

## Ranged autos: bend the aim part of the way toward an enemy in the narrow cone (less with distance).
static func _ranged_assist(user: Node3D, aim: AimContext, direction: Vector3) -> AimContext:
	var target := find_target(user, direction, PROJECTILE_REACH, RANGED_CONE_DEGREES)
	if target == null:
		return aim
	var chest := target.global_position + Vector3.UP * 1.0
	var distance := aim.origin.distance_to(chest)
	var aimed := aim.direction
	if aim.has_target_position and aim.target_position.distance_to(aim.origin) > 0.5:
		aimed = (aim.target_position - aim.origin).normalized()
	var bent := aimed.slerp((chest - aim.origin).normalized(), RANGED_BEND * ranged_strength(distance))
	var assisted := AimContext.new(aim.origin, bent)
	assisted.target_position = aim.origin + bent * distance
	assisted.has_target_position = true
	assisted.hit_node = target
	return assisted
