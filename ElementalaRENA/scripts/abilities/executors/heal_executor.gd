class_name HealExecutor
extends AbilityExecutor
## Heals the caster over time inside a swirling water aura.

var _heal: HealDefinition
var _health: HealthComponent
var _elapsed: float = 0.0
var _ticks_done: int = 0
var _aura: Node3D

func activate(_aim: AimContext) -> bool:
	_heal = definition as HealDefinition
	_health = HealthComponent.find_on(user)
	if _heal == null or _health == null or not _health.is_alive():
		return false
	_aura = Node3D.new()
	user.add_child(_aura)
	var swirl := CPUParticles3D.new()
	swirl.amount = 50
	swirl.lifetime = 0.9
	swirl.local_coords = true
	swirl.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	swirl.emission_ring_axis = Vector3.UP
	swirl.emission_ring_radius = 0.7
	swirl.emission_ring_inner_radius = 0.5
	swirl.emission_ring_height = 0.1
	swirl.direction = Vector3.UP
	swirl.spread = 5.0
	swirl.initial_velocity_min = 1.5
	swirl.initial_velocity_max = 2.2
	swirl.gravity = Vector3.ZERO
	Vfx.style_glow_particles(swirl, _heal.heal_color, 0.07)
	_aura.add_child(swirl)
	swirl.emitting = true
	# Drawn water ribbons winding up the body over the particles, and a splash at the feet.
	FlipbookFx.play(&"heal_swirl", Vector3.UP * 1.0, 2.3, _aura)
	FlipbookFx.play(&"tidal_crash", user.global_position + Vector3.UP * 0.3, 2.0)
	Sound.play(&"water_splash", user.global_position + Vector3.UP, 0.0)
	# Any damage interrupts the heal (can't heal through a fight).
	_health.damaged.connect(_on_damaged, CONNECT_ONE_SHOT)
	return true

func _on_damaged(_amount: float, _source: Node) -> void:
	if _heal == null:
		return
	FlipbookFx.play(&"splash_hit", user.global_position + Vector3.UP, 1.8)
	_stop()

func _stop() -> void:
	if is_instance_valid(_aura):
		_aura.queue_free()
	if _health != null and _health.damaged.is_connected(_on_damaged):
		_health.damaged.disconnect(_on_damaged)
	_heal = null
	finish()

func _process(delta: float) -> void:
	if _heal == null:
		return
	_elapsed += delta
	if is_instance_valid(_aura):
		_aura.rotate_y(delta * 5.0)
	var due := mini(int(_elapsed / _heal.heal_duration * _heal.heal_ticks), _heal.heal_ticks)
	while _ticks_done < due:
		_ticks_done += 1
		if _health.is_alive():
			_health.heal(_heal.heal_total / _heal.heal_ticks)
			Vfx.damage_number(user.global_position + Vector3.UP * 2.0, _heal.heal_total / _heal.heal_ticks, Color(0.5, 1.0, 0.6))
	if _ticks_done >= _heal.heal_ticks or not _health.is_alive():
		_stop()
