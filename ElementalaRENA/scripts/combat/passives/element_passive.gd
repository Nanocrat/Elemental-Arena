class_name ElementPassive
extends Node
## One element's passive (D91): a rule of its own that runs through the whole fight. AbilityController puts one on the
## fighter for ElementDefinition.passive_id. DamageService asks `dealing` on the attacker's machine and `taking` / `dealt`
## where the damage is applied (online: the host), so whatever those need is streamed with the Duelist's state (pack).

const NODE_NAME: String = "Passive"
const KINDS: Dictionary = {&"rekindle": "rekindle_passive", &"tides": "tides_passive", &"plates": "plates_passive",
	&"never_land": "never_land_passive", &"never_twice": "never_twice_passive", &"unseen": "unseen_passive", &"white_hot": "white_hot_passive"}

var fighter: CharacterMovement
var abilities: AbilityController
var health: HealthComponent

static func of(node: Node) -> ElementPassive:
	var body := DamageService.find_movement(node) if node != null and is_instance_valid(node) else null
	return body.get_node_or_null(NODE_NAME) as ElementPassive if body != null else null

## Gives `body` the passive `id` instead of the one it has.
static func give(body: CharacterMovement, id: StringName) -> void:
	var old := body.get_node_or_null(NODE_NAME)
	if old != null:
		old.name = "OldPassive"
		old.queue_free()
	if not KINDS.has(id):
		return
	var passive := (load("res://scripts/combat/passives/%s.gd" % KINDS[id]) as GDScript).new() as ElementPassive
	passive.name = NODE_NAME
	body.add_child(passive)

func _ready() -> void:
	fighter = get_parent() as CharacterMovement
	abilities = fighter.get_node_or_null("AbilityController") as AbilityController
	health = HealthComponent.find_on(fighter)
	if health != null:
		health.depleted.connect(reset)
	begin()

func is_remote() -> bool:
	return fighter.net_puppet

# --- What each passive fills in ----------------------------------------------------------

func begin() -> void:
	pass

func reset() -> void:
	pass

## Multiplies a blow of this fighter's, on their own machine, as it lands.
func dealing(_victim: CharacterMovement, _move: AbilityDefinition) -> float:
	return 1.0

## One of this fighter's moves landed (every blow of it), on their own machine.
func struck(_victim: CharacterMovement, _move: AbilityDefinition) -> void:
	pass

## Damage this fighter did, where it is applied.
func dealt(_amount: float) -> void:
	pass

## The share of a hit that gets through, where it is applied. Below 1 it doesn't move or stagger either.
func taking(_amount: float, _heavy: bool, _attacker: CharacterMovement) -> float:
	return 1.0

## Multiplies what a blocked blow costs in Balance.
func guard_cost() -> float:
	return 1.0

func cooldown_rate() -> float:
	return 1.0

## How much farther melee blows reach.
func reach() -> float:
	return 1.0

## A move that uses the passive's store (TechniqueDefinition.uses_gauge, the `vent` beat) takes it: the power it adds.
func spend(_move: AbilityDefinition) -> float:
	return 0.0

## A heavy stone move wants armour (AbilityDefinition.gauge_armor).
func brace() -> void:
	pass

## For the HUD: [words, how full 0-1, colour, number of parts, note at the far end].
func gauge() -> Array:
	return []

## Eight bits for the other machines.
func pack() -> int:
	return 0

func unpack(_state: int) -> void:
	pass

func say(sound: StringName, volume: float = 0.0) -> void:
	Sound.play(sound, fighter.global_position + Vector3.UP, volume, 0.05)
