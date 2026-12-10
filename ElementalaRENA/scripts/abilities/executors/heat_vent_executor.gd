class_name HeatVentExecutor
extends AbilityExecutor
## Heat Vent (Fire's F): dumps all of his Heat in a ring of flame around him. Damage and
## knockback scale with how hot he was (explosion_damage at full Heat, a third of it when cold),
## every hit burns, and he is left cool. It also vents an overheat early: Heat as a weapon, or
## Heat as an escape.

## Fraction of explosion_damage dealt with no Heat at all.
const COLD_FRACTION: float = 0.33

## How full Heat was when the last vent went off (tests read it).
var vented: float = 0.0

func activate(_aim: AimContext) -> bool:
	if user == null or not user.is_inside_tree():
		return false
	var abilities := user.get_node_or_null("AbilityController") as AbilityController
	if abilities == null or not abilities.uses_heat():
		return false
	vented = abilities.get_heat_fraction()
	abilities.vent_heat()
	var power := lerpf(COLD_FRACTION, 1.0, vented)
	var center := user.global_position
	for target in CombatQuery.targets_in_sphere(user, center + Vector3.UP, definition.explosion_radius, user):
		var push := target.global_position - center
		DamageService.apply_hit(target, definition.explosion_damage * power, user, push, definition.knockback_force * power,
			definition.knockup_force, definition.hitstun_seconds, definition.hit_color, 1.0 + vented)
	_effects(center, power)
	finish()
	return true

func _effects(center: Vector3, power: float) -> void:
	var color := definition.hit_color
	Vfx.ring(center, definition.explosion_radius * 1.25, color, 0.35, 0.35)
	Vfx.ring(center, definition.explosion_radius * 0.7, Color(1.0, 0.85, 0.4), 0.25, 0.25)
	Vfx.burst(center + Vector3.UP * 0.6, color, int(30 + 40 * power), 9.0 * power + 3.0, 0.12, 0.55, -6.0, Vector3.UP, 180.0, true)
	Vfx.flash_light(center + Vector3.UP, color, 4.0 + 6.0 * power, definition.explosion_radius * 2.5, 0.3)
	Sound.play(&"nova", center + Vector3.UP, -6.0 + 8.0 * power)
	var feel := get_tree().root.get_node_or_null(^"GameFeel")
	if feel != null and power > 0.6:
		feel.call("shake", 0.25 * power, center)
