class_name KindleExecutor
extends AbilityExecutor
## Kindle (Fire C): a glow that builds for warmup_seconds (he can still move and fight), then the
## buff: no heat from anything he casts or lands (AbilityController.heat_free) and harder hits
## (the "damage_dealt_bonus" meta DamageService.resolve_hit reads on the attacker's machine).

var _kindle: KindleDefinition
var _warmup_left: float = 0.0
var _buff_left: float = 0.0
var _buffing: bool = false
var _light: OmniLight3D
var _ember_left: float = 0.0

func activate(_aim: AimContext) -> bool:
	_kindle = definition as KindleDefinition
	if _kindle == null or user == null:
		return false
	_warmup_left = _kindle.warmup_seconds
	_light = OmniLight3D.new()
	_light.light_color = _kindle.kindle_color
	_light.light_energy = 0.3
	_light.omni_range = 3.5
	_light.shadow_enabled = false
	user.add_child(_light)
	_light.position = Vector3.UP * 1.1
	Sound.play(&"nova", user.global_position, -10.0)
	return true

func _apply(on: bool) -> void:
	_buffing = on
	var abilities := user.get_node_or_null("AbilityController") as AbilityController
	if abilities != null:
		abilities.heat_free = on
	if on:
		user.set_meta(&"damage_dealt_bonus", _kindle.damage_bonus)
	elif user.has_meta(&"damage_dealt_bonus"):
		user.remove_meta(&"damage_dealt_bonus")

func is_buffing() -> bool:
	return _buffing

func _physics_process(delta: float) -> void:
	if _kindle == null or not is_instance_valid(user):
		return
	_ember_left -= delta
	if _warmup_left > 0.0:
		_warmup_left -= delta
		var built := 1.0 - clampf(_warmup_left / maxf(_kindle.warmup_seconds, 0.01), 0.0, 1.0)
		if is_instance_valid(_light):
			_light.light_energy = lerpf(0.3, 2.2, built)
		if _ember_left <= 0.0:
			_ember_left = lerpf(0.2, 0.06, built)
			Vfx.burst(user.global_position + Vector3.UP * 0.2, _kindle.kindle_color, 4 + int(built * 6), 2.5, 0.08, 0.5, 3.0, Vector3.UP, 35.0)
		if _warmup_left <= 0.0:
			_apply(true)
			_buff_left = _kindle.buff_seconds
			FlipbookFx.play(&"heat_vent_ring", user.global_position, 4.0)
			Sound.play(&"nova", user.global_position, -2.0)
		return
	_buff_left -= delta
	if _ember_left <= 0.0:
		_ember_left = 0.1
		Vfx.burst(user.global_position + Vector3.UP * randf_range(0.3, 1.6), _kindle.kindle_color, 5, 2.0, 0.09, 0.4, 4.0, Vector3.UP, 50.0)
	if _buff_left <= 0.0:
		_end()

func _end() -> void:
	_apply(false)
	if is_instance_valid(_light):
		_light.queue_free()
	_kindle = null
	finish()

func cancel() -> void:
	if _kindle != null:
		_end()
	else:
		super.cancel()
