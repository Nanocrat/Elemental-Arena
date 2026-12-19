class_name LaunchExecutor
extends AbilityExecutor
## Blasts the area at the caster's feet, then launches them (and leaves a pillar for Earth).

var _launch: LaunchDefinition
var _trail: CPUParticles3D
var _elapsed: float = 0.0

func activate(aim: AimContext) -> bool:
	_launch = definition as LaunchDefinition
	var movement := user as CharacterMovement
	if _launch == null or movement == null or aim == null:
		return false
	var forward := movement.get_move_direction()
	if forward.is_zero_approx():
		forward = aim.direction
	forward.y = 0.0
	forward = forward.normalized() if not forward.is_zero_approx() else -user.global_transform.basis.z
	var feet := user.global_position
	for target in CombatQuery.targets_in_sphere(user, feet + Vector3.UP * 0.8, _launch.takeoff_radius, user):
		DamageService.apply_ability_hit(target, _launch.takeoff_damage, user, target.global_position - feet, _launch, _launch.launch_color)
	movement.launch(forward * _launch.launch_forward + Vector3.UP * _launch.launch_up)
	movement.face_direction(forward, 0.5)
	_takeoff_effects(feet)
	if _launch.pillar_height > 0.0:
		_raise_pillar(feet)
	_trail = CPUParticles3D.new()
	_trail.amount = 60
	_trail.lifetime = 0.5
	_trail.local_coords = false
	_trail.direction = Vector3.DOWN
	_trail.spread = 25.0
	_trail.initial_velocity_min = 2.0
	_trail.initial_velocity_max = 4.0
	_trail.gravity = Vector3.ZERO
	Vfx.style_glow_particles(_trail, _launch.launch_color, 0.08)
	user.add_child(_trail)
	_trail.position = Vector3.UP * 0.3
	_trail.emitting = true
	return true

func _physics_process(delta: float) -> void:
	if _launch == null:
		return
	_elapsed += delta
	if _elapsed >= _launch.trail_seconds:
		if is_instance_valid(_trail):
			_trail.emitting = false
			get_tree().create_timer(0.6, false).timeout.connect(_trail.queue_free)
		_launch = null
		finish()

func _takeoff_effects(feet: Vector3) -> void:
	var color := _launch.launch_color
	Vfx.ring(feet, _launch.takeoff_radius * 1.3, color, 0.35)
	match _launch.launch_style:
		LaunchDefinition.LaunchStyle.FIRE:
			Vfx.burst(feet + Vector3.UP * 0.3, color, 40, 9.0, 0.12, 0.5, 2.0, Vector3.UP, 70.0)
			Vfx.flash_light(feet + Vector3.UP, color, 6.0, 6.0, 0.3)
			Sound.play(&"nova", feet, 0.0)
		LaunchDefinition.LaunchStyle.EARTH:
			Vfx.burst(feet + Vector3.UP * 0.2, color, 24, 7.0, 0.16, 0.7, -14.0, Vector3.UP, 60.0, true)
			Sound.play(&"wall_rise", feet, 2.0)
		LaunchDefinition.LaunchStyle.AIR:
			Vfx.column(feet, 1.1, 9.0, color, 0.8)
			Vfx.burst(feet + Vector3.UP * 0.5, color, 30, 14.0, 0.07, 0.5, 0.0, Vector3.UP, 20.0)
			Sound.play(&"wind_gust", feet, 3.0)
	var feel := get_tree().root.get_node_or_null(^"GameFeel")
	if feel != null:
		feel.call("shake", 0.3, feet)

## A stone column that rises under the caster and stays as terrain for a while. It stands on the
## ground below the caster (cast mid-air it used to hang in the air at their feet); none over a pit.
func _raise_pillar(feet: Vector3) -> void:
	var ground := CombatQuery.ground_below(user, feet, user, 0.5, 40.0)
	if ground.is_empty():
		return
	feet = ground.position as Vector3
	var height := _launch.pillar_height
	var body := StonePillar.new()
	body.setup(height)
	body.name = StoneWall.stone_name("StonePillar", user)
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = 0.75
	cylinder.height = height
	shape.shape = cylinder
	shape.position = Vector3(0, height * 0.5, 0)
	body.add_child(shape)
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.65
	mesh.bottom_radius = 0.85
	mesh.height = height
	mesh.radial_segments = 7
	mesh.material = Vfx.rock_material(_launch.launch_color)
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.position = Vector3(0, height * 0.5, 0)
	body.add_child(visual)
	get_tree().current_scene.add_child(body)
	body.global_position = feet - Vector3.UP * height
	var tween := body.create_tween()
	tween.tween_property(body, "global_position", feet - Vector3.UP * 0.05, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_callback(body.mark_risen)   # from now on Stone Command can move it
	# Breakable like Stone Wall: a fighter knocked into it smashes it (StoneWall.smash).
	body.add_to_group(StoneWall.BREAKABLE_GROUP)
	body.set_meta(&"stone_color", _launch.launch_color)
	body.set_meta(&"stone_source", user)
	if _launch.pillar_lifetime > 0.0:  # 0 = stands for the whole match, like the walls
		tween.tween_interval(_launch.pillar_lifetime)
		tween.tween_callback(body.sink)
