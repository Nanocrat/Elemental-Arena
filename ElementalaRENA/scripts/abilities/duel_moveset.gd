class_name DuelMoveset
extends Resource
## An element's versions of the shared duel moves (D88), looked up by ability id like any other ability
## (AbilityController), so input, AI and online replays use the same calls.

const HEAVY: StringName = &"duel_heavy"
const RISE: StringName = &"duel_rise"
const FALL: StringName = &"duel_fall"
const FINISHER: StringName = &"duel_finisher"
const RETURN: StringName = &"duel_return"
const ANSWER: StringName = &"duel_answer"
const IDS: Array[StringName] = [HEAVY, RISE, FALL, FINISHER, RETURN, ANSWER]

@export var heavy: DuelStrikeDefinition
@export var rise: DuelStrikeDefinition
## Empty for Steel, who holds Sky Cleave in the air instead.
@export var fall: DuelStrikeDefinition
@export var finisher: DuelStrikeDefinition
## The caught blow or shot, thrown back.
@export var give_back: AbilityDefinition
## The attack after a last-moment dodge, on an enemy held in Stillness (D93).
@export var answer: TechniqueDefinition

func find(ability_id: StringName) -> AbilityDefinition:
	match ability_id:
		HEAVY: return heavy
		RISE: return rise
		FALL: return fall
		FINISHER: return finisher
		RETURN: return give_back
		ANSWER: return answer
	return null
