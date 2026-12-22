class_name ColosseumElements
extends ArenaElements
## How the Hollow Colosseum answers the elements, on top of what a direct hit does to a brazier
## (ColosseumBrazier): Earth's heavy moves raise the nearest sunken block, Air's gusts throw a brazier,
## Water puts out coals on the floor beside the cast and Fire lights them again. Steel's moves never
## touch a bowl by themselves, so a sword thrown at one brings it down here instead.

const RAISE_REACH: float = 14.0
const GUST_REACH: float = 11.0
## How close to a bowl's centre a thrown sword must be aimed.
const BLADE_REACH: float = 2.2
const COALS_REACH: float = 5.5

var braziers: Array[ColosseumBrazier] = []
var moving_floor: ColosseumFloor

func react(fighter: CharacterMovement, ability: AbilityDefinition, aim: AimContext) -> void:
	if ability == null or ability.basic_attack:
		return
	var move := move_name(ability)
	if move in QUAKE:
		moving_floor.raise_near(aim.target_position if aim.has_target_position else fighter.global_position, RAISE_REACH)
	elif move in WIND:
		var nearest: ColosseumBrazier = null
		var reach := GUST_REACH
		for brazier in braziers:
			var offset := brazier.global_position - fighter.global_position
			offset.y = 0.0
			if brazier.stage == ColosseumBrazier.Stage.HANGING and offset.length() < reach and (offset.length() < 2.0 or offset.dot(aim.direction) > 0.0):
				reach = offset.length()
				nearest = brazier
		if nearest != null:
			nearest.loosen(fighter, aim.direction)
	elif ability is SteelDefinition and move == "steel_sword_throw" and aim.has_target_position:
		for brazier in braziers:
			if aim.target_position.distance_to(brazier.global_position) < BLADE_REACH:
				var steel := ability as SteelDefinition
				var flight := steel.impact_delay() + fighter.global_position.distance_to(brazier.global_position) / steel.sword_speed
				get_tree().create_timer(flight).timeout.connect(func() -> void:
					if is_instance_valid(brazier) and is_instance_valid(fighter):
						brazier.loosen(fighter))
	var element := ValleyHazard.element_of(fighter)
	if element in [&"water", &"fire"]:
		for brazier in braziers:
			var near := brazier.landing.distance_to(fighter.global_position) < COALS_REACH
			if near or (aim.has_target_position and brazier.landing.distance_to(aim.target_position) < COALS_REACH):
				if element == &"water":
					brazier.douse()
				else:
					brazier.relight()
