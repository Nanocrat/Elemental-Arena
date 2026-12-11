class_name ElementalHazard
extends Node3D
## Lingering ground effect (e.g. a burning patch) that damages enemies standing in it.

var _source: Node3D
var _radius: float = 1.0
var _tick_damage: float = 4.0
var _tick_interval: float = 0.3
var _duration: float = 2.0
var _color: Color = Color.ORANGE
var _age: float = 0.0
var _tick_left: float = 0.0
var _particles: CPUParticles3D
## Fire hazards draw dancing flames (FlipbookFx flame_patch) instead of particles.
var _flames: FlipbookFx
## Fire hazards set grass alight (spreading grass fire).
var ignites_grass: bool = false

func configure(source: Node3D, radius: float, tick_damage: float, tick_interval: float, duration: float, color: Color) -> void:
	_source = source
	_radius = radius
	_tick_damage = tick_damage
	_tick_interval = maxf(tick_interval, 0.05)
	_duration = duration
	_color = color

func _ready() -> void:
	add_to_group(&"hazards")
	if ignites_grass:
		_flames = FlipbookFx.play(&"flame_patch", Vector3.ZERO, _radius * 2.4, self)
		GrassFire.ignite_at(get_tree(), global_position, _source if is_instance_valid(_source) else null)
		Sound.play(&"fire_burst", global_position, -16.0, 0.2)
		return
	_particles = CPUParticles3D.new()
	_particles.amount = 14
	_particles.lifetime = 0.55
	_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_particles.emission_sphere_radius = _radius * 0.6
	_particles.direction = Vector3.UP
	_particles.spread = 15.0
	_particles.initial_velocity_min = 1.2
	_particles.initial_velocity_max = 2.6
	_particles.gravity = Vector3(0.0, 1.5, 0.0)
	_particles.amount = 22
	Vfx.style_glow_particles(_particles, _color, 0.09)
	add_child(_particles)
	_particles.emitting = true
	if ignites_grass:
		GrassFire.ignite_at(get_tree(), global_position, _source if is_instance_valid(_source) else null)
	Sound.play(&"fire_burst", global_position, -16.0, 0.2)

func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= _duration or not is_instance_valid(_source):
		if is_instance_valid(_particles):
			_particles.emitting = false
		if is_instance_valid(_flames):
			_flames.stop()
		set_physics_process(false)
		get_tree().create_timer(0.6, false).timeout.connect(queue_free)
		return
	_tick_left -= delta
	if _tick_left > 0.0:
		return
	_tick_left = _tick_interval
	var source := _source if is_instance_valid(_source) else null
	for target in CombatQuery.targets_in_sphere(self, global_position + Vector3.UP * 0.6, _radius, source):
		DamageService.apply_hit(target, _tick_damage, source, Vector3.ZERO, 0.0, 0.0, 0.0, _color, 0.0)
