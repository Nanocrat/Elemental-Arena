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
		_markers.append(VfxSpawner.play(VfxSpawner.load_recipe("shadow/grasp_warn"), Transform3D(Basis(), spot), _shadow.strike_radius, Vfx.scene_root()))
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
		Sound.play(&"shadow_grasp", spot, -2.0)
	_shadow = null
	finish()

func _clear_markers() -> void:
	for marker in _markers:
		if is_instance_valid(marker):
			marker.queue_free()
	_markers.clear()

## Whips of ink lash up inside the strike circle, hold through the root, and drain away.
func _tendrils(at: Vector3) -> void:
	VfxSpawner.play_at("shadow/grasp", at, _shadow.strike_radius)

func cancel() -> void:
	_clear_markers()
	super.cancel()
