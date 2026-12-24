class_name ValleyHazard
extends Node3D
## A patch of the Verdant Valley the AI should get out of (group "danger_zone", the contract telegraphed
## blasts use), and the one way the valley's own hazards hurt fighters.

## The most a flood, boulder or charged river takes: this share of the health a fighter has left, so
## the valley alone never ends a round.
const MAX_SHARE: float = 0.5

var danger_radius: float = 0.0
var user: Node = null
var danger_center: Vector3:
	get:
		return global_position

func _ready() -> void:
	add_to_group(&"danger_zone")

static func make(parent: Node3D, at: Vector3, radius: float) -> ValleyHazard:
	var zone := ValleyHazard.new()
	zone.danger_radius = radius
	parent.add_child(zone)
	zone.global_position = at
	return zone

## Hits one fighter. Does nothing on online clients: the host resolves the valley's hits for everyone.
static func strike(fighter: CharacterMovement, amount: float, source: Node, push: Vector3, knockback: float,
		knockup: float, stun: float, colour: Color, knockdown: float = 0.0) -> void:
	var health := HealthComponent.find_on(fighter)
	if health == null or not health.is_alive() or HealthComponent.is_damage_blocked():
		return
	DamageService.resolve_hit(fighter, minf(amount, health.current_health * MAX_SHARE), source, push,
		knockback, knockup, stun, colour, 0.8, knockdown, 0.0)

## The fighter's element id ("" for dummies).
static func element_of(fighter: CharacterMovement) -> StringName:
	var abilities := fighter.get_node_or_null("AbilityController") as AbilityController
	var element := abilities.get_element() if abilities != null else null
	return element.element_id if element != null else &""

## A burst of white water `size` metres high: thrown drops and a puff of mist.
static func splash(node: Node3D, at: Vector3, size: float) -> void:
	var spread := Vector3(size * 0.35, 0.1, size * 0.35)
	var drops := VerdantArt.emitter(int(26.0 * size), 0.95, spread, Vector3(0.0, sqrt(22.0 * size), 0.0), Color(0.93, 0.99, 1.0, 0.95), 0.17)
	(drops.process_material as ParticleProcessMaterial).gravity = Vector3(0.0, -13.0, 0.0)
	var mist := VerdantArt.emitter(int(7.0 * size), 0.8, spread, Vector3(0.0, size * 1.1, 0.0), Color(0.92, 0.98, 1.0, 0.5), size * 0.75)
	for puff: GPUParticles3D in [drops, mist]:
		puff.one_shot = true
		puff.explosiveness = 0.9
		puff.preprocess = 0.0
		node.add_child(puff)
		puff.top_level = true
		puff.global_position = at
		puff.emitting = true
		puff.finished.connect(puff.queue_free)

static func shake(node: Node, strength: float, at: Vector3) -> void:
	var feel := node.get_tree().root.get_node_or_null(^"GameFeel")
	if feel != null:
		feel.call("shake", strength, at)
