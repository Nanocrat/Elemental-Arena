class_name DreadMarkExecutor
extends AbilityExecutor
## Dread Mark: brands the enemy in front with a dark sigil. When it bursts it spends all of their
## Dread for damage per stack. Fails (no cooldown) when nobody is in range.

var _shadow: ShadowDefinition
var _target: Node3D
var _sigil: Node3D
var _left: float = 0.0

func activate(aim: AimContext) -> bool:
	_shadow = definition as ShadowDefinition
	if _shadow == null or aim == null or user == null or not user.is_inside_tree():
		return false
	_target = _pick_target(aim)
	if _target == null:
		return false
	_left = _shadow.mark_seconds
	_sigil = _build_sigil()
	Sound.play(&"shadow_cast", _target.global_position + Vector3.UP, -6.0, 0.4)
	return true

## The enemy closest to the aim line within range (the AI's aim is on its target already).
func _pick_target(aim: AimContext) -> Node3D:
	var best: Node3D
	var best_score := -INF
	var forward := aim.direction.normalized()
	for target in CombatQuery.targets_in_sphere(user, user.global_position, _shadow.mark_range, user):
		var health := HealthComponent.find_on(target)
		if health == null or not health.is_alive() or not DamageService.can_damage(user, health):
			continue
		var to := (target.global_position + Vector3.UP - aim.origin).normalized()
		var score := to.dot(forward)
		if score > 0.5 and score > best_score:
			best_score = score
			best = target
	return best

func _physics_process(delta: float) -> void:
	if _shadow == null:
		return
	if not is_instance_valid(_target):
		_end()
		return
	_left -= delta
	if is_instance_valid(_sigil):
		var pulse := 1.0 + 0.25 * sin(_left * 18.0) * (1.0 - _left / _shadow.mark_seconds)
		_sigil.scale = Vector3.ONE * pulse
	if _left <= 0.0:
		_burst()

func _burst() -> void:
	var source := user if is_instance_valid(user) else null
	var stacks := StatusEffects.for_target(_target).consume_dread()
	var damage := _shadow.base_damage + _shadow.damage_per_stack * stacks
	var center := _target.global_position + Vector3.UP
	DamageService.apply_ability_hit(_target, damage, source, Vector3.ZERO, _shadow, _shadow.shadow_color, 1.0 + stacks * 0.15)
	ShadowFx.puff(center, 20 + stacks * 8)
	Sound.play(&"shadow_burst", center, -4.0 + stacks)
	_end()

func _build_sigil() -> Node3D:
	var sigil := Node3D.new()
	_target.add_child(sigil)
	sigil.position = Vector3.UP * 2.6
	VfxSpawner.play(VfxSpawner.load_recipe("shadow/sigil"), Transform3D.IDENTITY, 1.0, sigil)
	return sigil

func _end() -> void:
	if is_instance_valid(_sigil):
		_sigil.queue_free()
	_shadow = null
	finish()

func cancel() -> void:
	if _shadow != null:
		_end()
	else:
		super.cancel()
