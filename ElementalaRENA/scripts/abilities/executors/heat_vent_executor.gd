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
## Seconds until the blast lands.
var _blast_left: float = 0.0

func activate(_aim: AimContext) -> bool:
	if user == null or not user.is_inside_tree():
		return false
	var abilities := user.get_node_or_null("AbilityController") as AbilityController
	if abilities == null or not abilities.uses_heat():
		return false
	# The Heat leaves him at once (venting an overheat is instant); the blast lands with the
	# pose's release (impact_seconds on bend/ult_gather).
	vented = abilities.get_heat_fraction()
	abilities.vent_heat()
	_blast_left = maxf(definition.impact_delay(), 0.0)
	if _blast_left <= 0.0:
		_blast()
	return true

func _physics_process(delta: float) -> void:
	if _blast_left <= 0.0:
		return
	_blast_left -= delta
	if _blast_left <= 0.0:
		_blast()

func _blast() -> void:
	_blast_left = 0.0
	if not is_instance_valid(user) or not user.is_inside_tree():
		finish()
		return
	var power := lerpf(COLD_FRACTION, 1.0, vented)
	var center := user.global_position
	for target in CombatQuery.targets_in_sphere(user, center + Vector3.UP, definition.explosion_radius, user):
		var push := target.global_position - center
		DamageService.apply_hit(target, definition.explosion_damage * power, user, push, definition.knockback_force * power,
			definition.knockup_force, definition.hitstun_seconds, definition.hit_color, 1.0 + vented)
	_effects(center, power)
	finish()

## The flame ring is always exactly the blast (explosion_radius); Heat only makes it brighter,
## with more embers and soot.
func _effects(center: Vector3, power: float) -> void:
	var player := VfxSpawner.play_at("fire/heat_vent", center, definition.explosion_radius)
	if player != null:
		player.set_intensity(lerpf(0.6, 1.25, power))
	Sound.play(&"fire_vent", center + Vector3.UP, -6.0 + 8.0 * power)
	var feel := get_tree().root.get_node_or_null(^"GameFeel")
	if feel != null and power > 0.6:
		feel.call("shake", 0.25 * power, center)
