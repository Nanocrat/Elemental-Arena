class_name AIAimProvider
extends AimProvider
## Aims from the fighter's chest at the current target's chest, with tunable inaccuracy.

@export var aim_height: float = 1.2
@export var target_aim_height: float = 1.0
## Cone half-angle of random aim error, in degrees.
@export_range(0.0, 20.0, 0.5) var inaccuracy_degrees: float = 6.0

## How much of the target's movement to lead (0 = aim where they are, 1 = where they'll be when a
## typical projectile arrives). Set per difficulty.
@export_range(0.0, 1.0, 0.05) var lead_factor: float = 0.6
## Projectile speed assumed for leading (m/s); most autos fly 30-50.
const LEAD_SPEED: float = 38.0

var target: Node3D

func get_aim_context(_screen_position: Vector2 = Vector2(-1.0, -1.0)) -> AimContext:
	var owner_node := get_node_or_null(aim_collision_owner_path) as Node3D
	var base := owner_node if owner_node != null else self
	var origin := base.global_position + Vector3.UP * aim_height
	if target == null or not is_instance_valid(target):
		return AimContext.new(origin, -base.global_transform.basis.z)
	var target_point := target.global_position + Vector3.UP * target_aim_height
	var distance := origin.distance_to(target_point)
	var mover := target as CharacterBody3D
	if mover != null and lead_factor > 0.0:
		var flat := Vector3(mover.velocity.x, 0.0, mover.velocity.z)
		target_point += flat * (distance / LEAD_SPEED) * lead_factor
	# Shadow's Fade: a half-invisible target is much harder to aim at.
	var error_degrees := inaccuracy_degrees * (3.0 if ShadowFx.is_faded(target) else 1.0)
	if error_degrees > 0.0 and distance > 0.01:
		var error_radius := tan(deg_to_rad(minf(error_degrees, 40.0))) * distance
		var offset := Vector3(randf_range(-1.0, 1.0), randf_range(-0.5, 0.5), randf_range(-1.0, 1.0))
		target_point += offset.limit_length(1.0) * error_radius
	var context := AimContext.new(origin, target_point - origin)
	context.target_position = target_point
	context.has_target_position = true
	context.hit_node = target
	return context
