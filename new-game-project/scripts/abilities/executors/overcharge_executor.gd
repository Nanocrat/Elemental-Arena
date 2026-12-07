class_name OverchargeExecutor
extends AbilityExecutor
## Overcharge: crackle with power for a few seconds: faster movement, attacks and cooldowns,
## but every hit taken stings a little more.

var _bolt: LightningDefinition
var _left: float = 0.0
var _aura: CPUParticles3D
var _light: OmniLight3D
var _loop: AudioStreamPlayer3D
var _arc_left: float = 0.0

func activate(_aim: AimContext) -> bool:
	_bolt = definition as LightningDefinition
	if _bolt == null or user == null:
		return false
	_left = _bolt.buff_seconds
	_apply(true)
	_aura = CPUParticles3D.new()
	_aura.amount = 40
	_aura.lifetime = 0.35
	_aura.local_coords = false
	_aura.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_aura.emission_box_extents = Vector3(0.35, 0.9, 0.35)
	_aura.spread = 180.0
	_aura.initial_velocity_min = 1.0
	_aura.initial_velocity_max = 2.5
	_aura.gravity = Vector3(0, 2, 0)
	Vfx.style_glow_particles(_aura, _bolt.bolt_color, 0.04)
	user.add_child(_aura)
	_aura.position = Vector3.UP * 0.9
	_aura.emitting = true
	_light = OmniLight3D.new()
	_light.light_color = _bolt.bolt_color
	_light.light_energy = 1.5
	_light.omni_range = 3.5
	user.add_child(_light)
	_light.position = Vector3.UP * 1.2
	_loop = Sound.loop(&"electric_loop", user, -8.0)
	Sound.play(&"thunder", user.global_position, -4.0)
	Vfx.ring(user.global_position, 2.5, _bolt.bolt_color, 0.3, 0.3)
	return true

func _apply(on: bool) -> void:
	var movement := user as CharacterMovement
	if movement != null:
		movement.buff_speed_multiplier = _bolt.buff_move_speed if on else 1.0
	var abilities := user.get_node_or_null("AbilityController") as AbilityController
	if abilities != null:
		abilities.cooldown_rate_bonus = _bolt.buff_cooldown_rate if on else 1.0
	var combo := user.get_node_or_null("BasicAttackComboController") as BasicAttackComboController
	if combo != null:
		combo.speed_scale = 1.3 if on else 1.0
	if on:
		user.set_meta(&"damage_taken_bonus", _bolt.buff_damage_taken)
	elif user.has_meta(&"damage_taken_bonus"):
		user.remove_meta(&"damage_taken_bonus")

func _physics_process(delta: float) -> void:
	if _bolt == null:
		return
	_left -= delta
	_arc_left -= delta
	if _arc_left <= 0.0:
		_arc_left = randf_range(0.08, 0.2)
		var center := user.global_position + Vector3.UP * randf_range(0.4, 1.6)
		LightningArc.strike(center, center + Vector3(randf_range(-1, 1), randf_range(-0.5, 0.5), randf_range(-1, 1)).normalized() * 0.7, _bolt.bolt_color, 0.08, 0.02)
	if _left <= 0.0:
		_end()

func _end() -> void:
	_apply(false)
	if is_instance_valid(_aura):
		_aura.queue_free()
	if is_instance_valid(_light):
		_light.queue_free()
	Sound.stop(_loop, 0.2)
	_bolt = null
	finish()

func cancel() -> void:
	if _bolt != null:
		_end()
	else:
		super.cancel()
