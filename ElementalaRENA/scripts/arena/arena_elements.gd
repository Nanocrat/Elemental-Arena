class_name ArenaElements
extends Node3D
## Base for maps that answer the elements: the host watches every fighter's casts and calls `react`, which
## sends out what the map does so all screens agree. The lists name the abilities that count, by their file
## name in resources/abilities/.

const FROST: Array[String] = ["water_frost_field", "water_frostbind", "water_ice_snipe"]
const SHOCK: Array[String] = ["lightning_ball", "lightning_chain", "lightning_rail_shot", "lightning_rod", "lightning_thunderclap"]
const WIND: Array[String] = ["air_gale_burst", "air_cyclone", "air_vacuum", "air_eye_of_the_storm"]
const QUAKE: Array[String] = ["earth_seismic_slam", "earth_ground_shatter", "earth_fault_line", "earth_landslide"]
## How far along the aim a cast can still touch the map.
const AIM_REACH: float = 16.0

var _known: Dictionary = {}
var _look_again: float = 0.0

func _physics_process(delta: float) -> void:
	_look_again -= delta
	if _look_again <= 0.0:
		_look_again = 0.5
		_meet_fighters()

func _meet_fighters() -> void:
	if not multiplayer.is_server():
		return
	for node in get_tree().get_nodes_in_group(&"fighters"):
		var fighter := node as CharacterMovement
		if fighter == null or _known.has(fighter.get_instance_id()):
			continue
		var abilities := fighter.get_node_or_null("AbilityController") as AbilityController
		if abilities != null:
			_known[fighter.get_instance_id()] = true
			abilities.ability_cast.connect(func(ability_id: StringName, aim: AimContext) -> void:
				var ability := abilities.get_ability(ability_id)
				if ability != null:
					react(fighter, ability, aim))

## The ability's file name, as the lists above have it.
static func move_name(ability: AbilityDefinition) -> String:
	return ability.resource_path.get_file().get_basename()

## What the map does about one cast (host or offline).
func react(_fighter: CharacterMovement, _ability: AbilityDefinition, _aim: AimContext) -> void:
	pass

## The aim along the ground (zero when aiming straight up or down).
static func flat_aim(aim: AimContext) -> Vector3:
	var flat := Vector3(aim.direction.x, 0.0, aim.direction.z)
	return flat.normalized() if flat.length_squared() > 0.01 else Vector3.ZERO

## How far along the ground a cast goes: to its target point if it has one.
static func aim_reach(fighter: CharacterMovement, aim: AimContext) -> float:
	if not aim.has_target_position:
		return AIM_REACH
	return minf(AIM_REACH, Vector2(aim.target_position.x - fighter.global_position.x, aim.target_position.z - fighter.global_position.z).length())

## The first point along a cast where `touches` (point -> bool) is true, INF if none.
static func first_spot(fighter: CharacterMovement, aim: AimContext, touches: Callable) -> Vector3:
	var flat := flat_aim(aim)
	var reach := aim_reach(fighter, aim)
	var metres := 0.0
	while metres <= reach:
		var at := fighter.global_position + flat * metres
		if touches.call(at):
			return at
		metres += 1.0
	return Vector3.INF
