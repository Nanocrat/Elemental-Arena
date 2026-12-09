class_name DuskBladesExecutor
extends ProjectileAbilityExecutor
## Dusk Blades: a fan of shadow crescents (each hit adds Dread through the element).
## Shadow Double and Hungering Dark fire the same fan through fire_fan().

func activate(aim: AimContext) -> bool:
	if user == null or definition == null or aim == null or definition.projectile_scene == null:
		return false
	var spawn := default_spawn_position(aim)
	var shadow := definition as ShadowDefinition
	fire_fan(user, definition, spawn, launch_velocity(spawn, aim), definition.projectile_damage,
		shadow.blade_count if shadow != null else 1, shadow.fan_degrees if shadow != null else 0.0)
	finish()
	return true

## Fires `count` projectiles from `spawn`, fanned `spread_degrees` around `velocity`. They belong
## to `owner_node`, so they never hit him.
static func fire_fan(owner_node: Node3D, ability: AbilityDefinition, spawn: Vector3, velocity: Vector3, damage: float,
		count: int, spread_degrees: float) -> void:
	if owner_node == null or ability == null or ability.projectile_scene == null or not owner_node.is_inside_tree():
		return
	for index in range(maxi(count, 1)):
		var t := 0.0 if count <= 1 else float(index) / float(count - 1) - 0.5
		var projectile := ability.projectile_scene.instantiate() as ElementalProjectile
		if projectile == null:
			return
		projectile.configure(owner_node, damage, ability.projectile_lifetime, Vector3.ZERO, ability.projectile_gravity, ability.impact_color)
		projectile.configure_reaction(ability)
		projectile.scale = Vector3.ONE * ability.projectile_scale
		owner_node.get_tree().current_scene.add_child(projectile)
		projectile.global_position = spawn
		projectile.velocity = velocity.rotated(Vector3.UP, deg_to_rad(spread_degrees * t))
