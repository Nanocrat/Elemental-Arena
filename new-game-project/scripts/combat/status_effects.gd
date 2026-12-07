class_name StatusEffects
extends Node
## Per-fighter status effects (currently: burn). Created on demand as a child of the fighter.

var burning: bool = false
var _burn_left: float = 0.0
var _burn_tick_left: float = 0.0
var _burn_damage: float = 0.0
var _burn_interval: float = 0.25
var _burn_source: Node
var _flames: CPUParticles3D

static func for_target(target: Node) -> StatusEffects:
	var existing := target.get_node_or_null("StatusEffects") as StatusEffects
	if existing != null:
		return existing
	var created := StatusEffects.new()
	created.name = "StatusEffects"
	target.add_child(created)
	return created

## Sets the target alight (or refreshes the burn). Ticks deal plain damage, so they never re-apply burn.
func apply_burn(source: Node, seconds: float, tick_damage: float, interval: float) -> void:
	var fresh := not burning
	burning = true
	_burn_left = maxf(_burn_left, seconds)
	_burn_damage = tick_damage
	_burn_interval = maxf(interval, 0.05)
	_burn_source = source
	if fresh:
		_burn_tick_left = _burn_interval
		_set_flames(true)

func _process(delta: float) -> void:
	if not burning:
		return
	_burn_left -= delta
	_burn_tick_left -= delta
	var owner_body := get_parent() as Node3D
	if _burn_tick_left <= 0.0 and owner_body != null:
		_burn_tick_left += _burn_interval
		var source := _burn_source if is_instance_valid(_burn_source) else null
		if DamageService.apply_damage(owner_body, _burn_damage, source):
			Vfx.damage_number(owner_body.global_position + Vector3.UP * 1.7, _burn_damage, Color(1.0, 0.55, 0.2))
	var health := HealthComponent.find_on(owner_body)
	if _burn_left <= 0.0 or (health != null and not health.is_alive()):
		burning = false
		_set_flames(false)

func _set_flames(on: bool) -> void:
	var owner_body := get_parent() as Node3D
	if owner_body == null:
		return
	if _flames == null:
		_flames = CPUParticles3D.new()
		_flames.amount = 26
		_flames.lifetime = 0.45
		_flames.local_coords = false
		_flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_flames.emission_box_extents = Vector3(0.25, 0.7, 0.25)
		_flames.direction = Vector3.UP
		_flames.spread = 15.0
		_flames.initial_velocity_min = 1.0
		_flames.initial_velocity_max = 2.2
		_flames.gravity = Vector3(0.0, 2.0, 0.0)
		Vfx.style_glow_particles(_flames, Color(1.0, 0.4, 0.08), 0.07)
		owner_body.add_child(_flames)
		_flames.position = Vector3.UP * 0.9
	_flames.emitting = on
	if on:
		Sound.play(&"fire_burst", owner_body.global_position + Vector3.UP, -14.0, 0.2)
