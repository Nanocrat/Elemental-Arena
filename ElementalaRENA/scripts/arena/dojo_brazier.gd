class_name DojoBrazier
extends Node3D
## A Grand Dojo brazier (HAZARD_Brazier_## marker): a lit fire bowl that scorches any fighter who
## touches or stands on it: a damage tick, a short burn and a hop away from the flames. Fire benders
## take half. Same authority rules as LavaZone: damage only where damage resolves (offline / host),
## the hop by whoever drives that fighter's movement, so it is safe online.

const TICK: float = 0.4
const TICK_DAMAGE: float = 4.0
const BURN_SECONDS: float = 1.0
const HOP_SPEED: float = 5.0
const PUSH_SPEED: float = 6.0
## Fire zone around the bowl: horizontal radius from its centre and height band above its base.
const RADIUS: float = 1.15
const HEIGHT: float = 2.4
## Top of the bowl above the marker (greybox block height; the prop matches it).
const BOWL_TOP: float = 1.2

var _ticks: Dictionary = {}

func _ready() -> void:
	add_to_group(&"terrain_hazards")
	var flames := CPUParticles3D.new()
	flames.name = "Flames"
	flames.position = Vector3(0.0, BOWL_TOP, 0.0)
	flames.amount = 24
	flames.lifetime = 0.7
	flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	flames.emission_sphere_radius = 0.35
	flames.direction = Vector3.UP
	flames.spread = 12.0
	flames.initial_velocity_min = 1.4
	flames.initial_velocity_max = 2.8
	flames.gravity = Vector3(0.0, 1.5, 0.0)
	Vfx.style_glow_particles(flames, Color(1.0, 0.5, 0.15), 0.14)
	add_child(flames)
	flames.emitting = true
	var light := OmniLight3D.new()
	light.name = "Glow"
	light.position = Vector3(0.0, BOWL_TOP + 0.6, 0.0)
	light.light_color = Color(1.0, 0.62, 0.3)
	light.light_energy = 1.6
	light.omni_range = 7.0
	add_child(light)

## True when `point` (a fighter's feet) is in the fire zone.
func contains(point: Vector3) -> bool:
	var offset := point - global_position
	return Vector2(offset.x, offset.z).length() < RADIUS and offset.y > -0.3 and offset.y < HEIGHT

## For the AI ("terrain_hazards" contract, like LavaZone): true when a straight run between two
## points would pass through the flames, so it follows the navigation path around them instead.
func crosses(from: Vector3, to: Vector3) -> bool:
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	var centre := Vector2(global_position.x, global_position.z)
	var closest := Geometry2D.get_closest_point_to_segment(centre, a, b)
	return closest.distance_to(centre) < RADIUS + 0.4

func _physics_process(delta: float) -> void:
	for node in get_tree().get_nodes_in_group(&"fighters"):
		var body := node as CharacterMovement
		if body == null:
			continue
		if not contains(body.global_position):
			_ticks.erase(body.get_instance_id())
			continue
		var left: float = _ticks.get(body.get_instance_id(), 0.0) - delta
		if left > 0.0:
			_ticks[body.get_instance_id()] = left
			continue
		_ticks[body.get_instance_id()] = TICK
		_scorch(body)

func _scorch(body: CharacterMovement) -> void:
	var health := HealthComponent.find_on(body)
	if health == null or not health.is_alive():
		return
	if not HealthComponent.is_damage_blocked():
		var damage := TICK_DAMAGE
		var abilities := body.get_node_or_null("AbilityController") as AbilityController
		var element := abilities.get_element() if abilities != null else null
		if element != null and element.element_id == &"fire":
			damage *= 0.5
		DamageService.apply_damage(health, damage, null)
		StatusEffects.for_target(body).apply_burn(null, BURN_SECONDS, 2.0, 0.5)
	if not body.net_puppet:
		var away := body.global_position - global_position
		away.y = 0.0
		away = away.normalized() if away.length_squared() > 0.01 else Vector3.BACK
		body.velocity = Vector3(away.x * PUSH_SPEED, HOP_SPEED, away.z * PUSH_SPEED)
	Vfx.burst(body.global_position + Vector3.UP * 0.4, Color(1.0, 0.45, 0.1), 10, 4.0, 0.08, 0.45, -6.0, Vector3.UP, 50.0, false)
