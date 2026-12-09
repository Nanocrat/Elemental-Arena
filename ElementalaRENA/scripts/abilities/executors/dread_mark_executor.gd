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
	Sound.play(&"zap", _target.global_position + Vector3.UP, -6.0, 0.4)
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
		_sigil.rotate_y(delta * 3.0)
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
	ShadowFx.puff(center, 20)
	Vfx.burst(center, _shadow.shadow_color, 12 + stacks * 4, 7.0, 0.06, 0.35, 0.0, Vector3.UP, 180.0)
	Vfx.flash_light(center, _shadow.shadow_color, 3.0 + stacks, 5.0, 0.25)
	Sound.play(&"nova", center, -4.0 + stacks)
	_end()

func _build_sigil() -> Node3D:
	var sigil := Node3D.new()
	_target.add_child(sigil)
	sigil.position = Vector3.UP * 2.6
	var ring := TorusMesh.new()
	ring.inner_radius = 0.2
	ring.outer_radius = 0.26
	ring.rings = 16
	ring.ring_segments = 4
	var material := Vfx.glow_material(Color(_shadow.shadow_color, 1.0), 2.5, false)
	material.no_depth_test = true
	ring.material = material
	var ring_node := MeshInstance3D.new()
	ring_node.mesh = ring
	ring_node.rotation.x = PI * 0.5
	ring_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sigil.add_child(ring_node)
	var eye := SphereMesh.new()
	eye.radius = 0.08
	eye.height = 0.16
	var eye_material := StandardMaterial3D.new()
	eye_material.albedo_color = Color(0.02, 0.0, 0.04)
	eye_material.no_depth_test = true
	eye.material = eye_material
	var eye_node := MeshInstance3D.new()
	eye_node.mesh = eye
	eye_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sigil.add_child(eye_node)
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
