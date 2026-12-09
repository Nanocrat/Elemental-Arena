class_name GraspingDarkExecutor
extends AbilityExecutor
## Grasping Dark: a dark circle marks the aimed ground, then shadow tendrils erupt there,
## hurting and rooting whoever is caught (rooted fighters can still attack and cast). They also
## rise from every shadow Shadow owns (his Double, Meld exit pools), so he can root from where
## his shadows stand. A target is hit at most once per cast.

var _shadow: ShadowDefinition
var _spots: Array[Vector3] = []
var _left: float = 0.0
var _markers: Array[Node3D] = []
var danger_center: Vector3
var danger_radius: float = 0.0

func activate(aim: AimContext) -> bool:
	_shadow = definition as ShadowDefinition
	if _shadow == null or aim == null or user == null or not user.is_inside_tree():
		return false
	var aimed := ShadowFx.ground_at_aim(user, aim, _shadow.placement_range)
	_spots = [aimed]
	for anchor in ShadowFx.anchors_of(user, get_tree()):
		if anchor.distance_to(aimed) > _shadow.strike_radius:
			_spots.append(anchor)
	_left = _shadow.delay_seconds
	for spot in _spots:
		_markers.append(Vfx.telegraph(spot, _shadow.strike_radius, _shadow.shadow_color))
	danger_center = aimed
	danger_radius = _shadow.strike_radius
	add_to_group(&"danger_zone")
	return true

## Where the tendrils will rise (the aimed spot first, then his shadows).
func eruption_spots() -> Array[Vector3]:
	return _spots

func _physics_process(delta: float) -> void:
	if _shadow == null:
		return
	_left -= delta
	if _left <= 0.0:
		_erupt()

func _erupt() -> void:
	_clear_markers()
	var source := user if is_instance_valid(user) else null
	var hit: Dictionary = {}
	for spot in _spots:
		for target in CombatQuery.targets_in_sphere(user, spot + Vector3.UP * 0.8, _shadow.strike_radius, source):
			if hit.has(target.get_instance_id()):
				continue
			hit[target.get_instance_id()] = true
			DamageService.apply_ability_hit(target, _shadow.strike_damage, source, Vector3.ZERO, _shadow, _shadow.shadow_color)
			# Not gated on the hit landing here: online, only the host applies statuses, and its copy of
			# a client's cast never "lands" a hit itself (the client reports it), so it roots directly.
			var health := HealthComponent.find_on(target)
			if health != null and health.is_alive() and DamageService.can_damage(source, health):
				StatusEffects.for_target(target).apply_root(_shadow.root_seconds)
		_tendrils(spot)
		Sound.play(&"rock_crack", spot, -2.0)
	_shadow = null
	finish()

func _clear_markers() -> void:
	for marker in _markers:
		if is_instance_valid(marker):
			marker.queue_free()
	_markers.clear()

## Thin dark spikes that shoot up, hold for the root, and sink back.
func _tendrils(at: Vector3) -> void:
	var root := Vfx.scene_root()
	if root == null:
		return
	for index in range(9):
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = randf_range(0.09, 0.16)
		cone.height = randf_range(1.3, 2.1)
		cone.radial_segments = 5
		cone.rings = 1
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(0.03, 0.015, 0.05)
		material.emission_enabled = true
		material.emission = _shadow.shadow_color
		material.emission_energy_multiplier = 0.4
		cone.material = material
		var spike := MeshInstance3D.new()
		spike.mesh = cone
		root.add_child(spike)
		var angle := TAU * index / 9.0 + randf() * 0.4
		var reach := _shadow.strike_radius * (0.25 + 0.6 * randf()) if index > 0 else 0.0
		var base := at + Vector3(cos(angle), 0.0, sin(angle)) * reach
		spike.global_position = base - Vector3.UP * cone.height * 0.5
		spike.rotation = Vector3(randf_range(-0.3, 0.3), randf() * TAU, randf_range(-0.3, 0.3))
		var tween := spike.create_tween()
		tween.tween_property(spike, "global_position", base + Vector3.UP * cone.height * 0.45, 0.09).set_ease(Tween.EASE_OUT)
		tween.tween_interval(_shadow.root_seconds * 0.8)
		tween.tween_property(spike, "global_position", base - Vector3.UP * cone.height * 0.6, 0.25)
		tween.tween_callback(spike.queue_free)
	ShadowFx.puff(at + Vector3.UP * 0.2, 24)
	Vfx.ring(at, _shadow.strike_radius * 1.2, _shadow.shadow_color, 0.3, 0.3)

func cancel() -> void:
	_clear_markers()
	super.cancel()
