class_name UltimateExecutor
extends AbilityExecutor
## Runs an element's ultimate (see UltimateDefinition.Style). Each one builds its own
## effect node in the scene so it keeps going even if the caster is knocked around.

var _ult: UltimateDefinition

var _aim: AimContext
var _forward: Vector3
var _casting_left: float = 0.0
var _movement: CharacterMovement
var _warning: PlacementIndicator
var danger_center: Vector3
var danger_radius: float = 0.0

func activate(aim: AimContext) -> bool:
	_ult = definition as UltimateDefinition
	if _ult == null or aim == null or user == null or not user.is_inside_tree():
		return false
	_aim = aim
	_forward = _flat_aim(aim)
	_movement = user as CharacterMovement
	_casting_left = _ult.cast_seconds
	if _movement != null:
		_movement.speed_multiplier = 0.0
		_movement.face_direction(_forward, _ult.cast_seconds + 0.2)
	# Gathering power: glow, rising particles, and a warning where it will land.
	Vfx.flash_light(user.global_position + Vector3.UP * 1.2, _ult.ult_color, 4.0, 7.0, _ult.cast_seconds)
	Vfx.burst(user.global_position + Vector3.UP * 0.3, _ult.ult_color, 30, 3.0, 0.08, _ult.cast_seconds, 4.0, Vector3.UP, 30.0)
	Vfx.ring(user.global_position, 2.2, _ult.ult_color, _ult.cast_seconds, 0.25)
	_show_warning()
	add_to_group(&"danger_zone")
	if _casting_left <= 0.0:
		_release_ultimate()
	return true

func _physics_process(delta: float) -> void:
	if _ult == null or _casting_left <= 0.0:
		return
	var status := user.get_node_or_null("StatusEffects") as StatusEffects
	if (_movement != null and _movement.is_knocked_down()) or (status != null and status.frozen_left > 0.0):
		_interrupt()
		return
	_casting_left -= delta
	if _casting_left <= 0.0:
		_release_ultimate()

func _show_warning() -> void:
	var target := _aim_ground(_aim, _forward, 12.0)
	match _ult.style:
		UltimateDefinition.Style.TIDAL_WAVE, UltimateDefinition.Style.FAULT_LINE:
			danger_center = user.global_position + _forward * _ult.ult_range * 0.5
			danger_radius = _ult.ult_range * 0.5
		_:
			danger_center = target
			danger_radius = _ult.ult_radius
	if _ult.placement_range <= 0.0:
		return
	_warning = PlacementIndicator.new()
	_warning.setup(_ult, _ult.ult_color.lerp(Color(1.0, 0.2, 0.15), 0.35))
	get_tree().current_scene.add_child(_warning)
	_warning.place(target, user.global_position)

func _clear_warning() -> void:
	if _warning != null and is_instance_valid(_warning):
		_warning.queue_free()
	_warning = null
	if _movement != null:
		_movement.speed_multiplier = 1.0

func _interrupt() -> void:
	_casting_left = 0.0
	_clear_warning()
	var abilities := user.get_node_or_null("AbilityController") as AbilityController
	if abilities != null:
		abilities.add_ultimate_charge(AbilityController.ULTIMATE_MAX * 0.5)
	Vfx.burst(user.global_position + Vector3.UP, Color(0.6, 0.6, 0.65), 18, 4.0, 0.07, 0.4, -6.0, Vector3.UP, 120.0)
	finish()

func _release_ultimate() -> void:
	_casting_left = 0.0
	_clear_warning()
	var feel := get_tree().root.get_node_or_null(^"GameFeel")
	if feel != null:
		feel.call("fov_kick", 10.0, 0.5)
		feel.call("shake", 0.35, user.global_position)
	Vfx.flash_light(user.global_position + Vector3.UP * 1.2, _ult.ult_color, 6.0, 9.0, 0.5)
	Vfx.burst(user.global_position + Vector3.UP, _ult.ult_color, 36, 7.0, 0.09, 0.6, 0.0, Vector3.UP, 180.0)
	# The release move (Sunfall's cast animation already covers its whole wind-up).
	var release_clips := {UltimateDefinition.Style.THUNDERSTORM: &"bend/thunder_clap", UltimateDefinition.Style.TIDAL_WAVE: &"bend/double_push",
		UltimateDefinition.Style.FAULT_LINE: &"bend/earth_stomp", UltimateDefinition.Style.STORM: &"bend/spin_sweep",
		UltimateDefinition.Style.NIGHTFALL: &"bend/ult_gather"}
	var rig := user.get_node_or_null("VisualRig") as PlayerAnimationController
	if rig != null and release_clips.has(_ult.style):
		rig.play_action(release_clips[_ult.style], 1.2, true)
	match _ult.style:
		UltimateDefinition.Style.SUNFALL:
			_start_sunfall(_aim, _forward)
		UltimateDefinition.Style.TIDAL_WAVE:
			_start_wave(_forward)
		UltimateDefinition.Style.FAULT_LINE:
			_start_fault_line(_forward)
		UltimateDefinition.Style.STORM:
			_start_storm(_aim, _forward)
		UltimateDefinition.Style.THUNDERSTORM:
			_start_thunderstorm(_aim, _forward)
		UltimateDefinition.Style.NIGHTFALL:
			var night := NightfallEffect.new()
			night.setup(user, _ult)
			Vfx.scene_root().add_child(night)
	finish()

func cancel() -> void:
	if _casting_left > 0.0:
		_clear_warning()
	super.cancel()

func _flat_aim(aim: AimContext) -> Vector3:
	var direction := aim.direction
	if aim.has_target_position:
		direction = aim.target_position - user.global_position
	direction.y = 0.0
	if direction.length_squared() < 0.01:
		direction = -user.global_transform.basis.z
		direction.y = 0.0
	return direction.normalized()

## Ground point at the aim (clamped to range), or straight ahead.
func _aim_ground(aim: AimContext, forward: Vector3, fallback_distance: float) -> Vector3:
	var spot := user.global_position + forward * fallback_distance
	if aim.has_target_position:
		var offset := aim.target_position - user.global_position
		offset.y = 0.0
		spot = user.global_position + offset.limit_length(_ult.ult_range)
	var ground := CombatQuery.ground_below(user, spot + Vector3.UP * 2.0, user, 6.0, 30.0, 0.3)
	return ground.position if not ground.is_empty() else Vector3(spot.x, user.global_position.y, spot.z)

# --- Fire: Sunfall ----------------------------------------------------------------------

func _start_sunfall(aim: AimContext, forward: Vector3) -> void:
	var target := _aim_ground(aim, forward, 12.0)
	var movement := user as CharacterMovement
	if movement != null:
		movement.launch(Vector3(0.0, 8.5, 0.0))
	var sun := SunfallEffect.new()
	sun.setup(user, _ult, target)
	Vfx.scene_root().add_child(sun)

# --- Water: Tidal Wave ------------------------------------------------------------------

func _start_wave(forward: Vector3) -> void:
	var wave := TidalWaveEffect.new()
	wave.setup(user, _ult, forward)
	Vfx.scene_root().add_child(wave)
	var ground := CombatQuery.ground_below(user, user.global_position + forward * 2.0, user, 3.0, 8.0, 0.3)
	wave.global_position = ground.position if not ground.is_empty() else user.global_position + forward * 2.0

# --- Earth: Fault Line ------------------------------------------------------------------

func _start_fault_line(forward: Vector3) -> void:
	var fault := FaultLineEffect.new()
	fault.setup(user, _ult, forward)
	Vfx.scene_root().add_child(fault)
	fault.global_position = user.global_position

# --- Air: Typhoon (was Eye of the Storm) --------------------------------------------------

## Typhoon's slam: +8 per hit Air lands on the caught enemy, up to +40 (24 from ticks + 30 base
## + 40 = 94, the top of the 25-35% band, only for a full juggle).
const TYPHOON_PER_HIT: float = 8.0
const TYPHOON_BONUS_CAP: float = 40.0

func _start_storm(aim: AimContext, forward: Vector3) -> void:
	var spot := _aim_ground(aim, forward, 10.0)
	var cyclone_definition := CycloneDefinition.new()
	cyclone_definition.travel_speed = 1.2
	cyclone_definition.cyclone_duration = _ult.ult_duration
	cyclone_definition.radius = _ult.ult_radius
	cyclone_definition.pull_strength = 15.0
	cyclone_definition.lift_speed = 3.2
	cyclone_definition.tick_interval = 0.25
	cyclone_definition.tick_damage = 1.5
	cyclone_definition.final_damage = _ult.ult_damage
	# Typhoon: the slam grows with every hit Air lands on the trapped enemy.
	cyclone_definition.final_per_hit = TYPHOON_PER_HIT
	cyclone_definition.final_bonus_cap = TYPHOON_BONUS_CAP
	cyclone_definition.final_knockback = 18.0
	cyclone_definition.cyclone_color = _ult.ult_color
	var storm := Cyclone.new()
	storm.configure(user, cyclone_definition, forward)
	Vfx.scene_root().add_child(storm)
	storm.global_position = spot
	storm.add_child(StormFunnel.new(_ult.ult_radius, _ult.ult_color))
	Sound.play(&"wind_gust", spot + Vector3.UP * 2.0, 6.0)


# --- Lightning: Thunderstorm ------------------------------------------------------------

func _start_thunderstorm(aim: AimContext, forward: Vector3) -> void:
	var spot := _aim_ground(aim, forward, 12.0)
	# Follow whichever enemy is nearest the aimed spot.
	var target: Node3D = null
	var best := INF
	for fighter in get_tree().get_nodes_in_group(&"fighters"):
		var body := fighter as Node3D
		if body == null or body == user:
			continue
		var health := HealthComponent.find_on(body)
		if health == null or not DamageService.can_damage(user, health):
			continue
		var distance := body.global_position.distance_to(spot)
		if distance < best:
			best = distance
			target = body
	var storm := ThunderstormEffect.new()
	storm.setup(user, _ult, target, spot)
	Vfx.scene_root().add_child(storm)
	Sound.play(&"thunder", spot, 4.0)


## -------------------------------------------------------------------------------------
## Effect nodes. Each one damages with the caster as the source, so online the caster's
## machine decides the hits like any other attack.

class SunfallEffect extends Node3D:
	var _source: Node3D
	var _ult: UltimateDefinition
	var _target: Vector3
	var _age: float = 0.0
	var _sun: MeshInstance3D
	var _trail: CPUParticles3D
	var _marker: Node3D
	var _landed: bool = false

	func setup(source: Node3D, ult: UltimateDefinition, target: Vector3) -> void:
		_source = source
		_ult = ult
		_target = target

	func _ready() -> void:
		global_position = _target
		_marker = Vfx.telegraph(_target, _ult.ult_radius, _ult.ult_color)
		var mesh := SphereMesh.new()
		mesh.radius = 2.0
		mesh.height = 4.0
		mesh.material = Vfx.glow_material(Color(1.0, 0.75, 0.35, 0.95), 4.0, false)
		_sun = MeshInstance3D.new()
		_sun.mesh = mesh
		_sun.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_sun)
		var halo := MeshInstance3D.new()
		var halo_mesh := SphereMesh.new()
		halo_mesh.radius = 3.2
		halo_mesh.height = 6.4
		var halo_material := Vfx.glow_material(Color(_ult.ult_color, 0.35), 2.0)
		halo_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		halo_mesh.material = halo_material
		halo.mesh = halo_mesh
		_sun.add_child(halo)
		var light := OmniLight3D.new()
		light.light_color = _ult.ult_color
		light.light_energy = 6.0
		light.omni_range = 18.0
		_sun.add_child(light)
		_trail = CPUParticles3D.new()
		_trail.amount = 90
		_trail.lifetime = 0.7
		_trail.local_coords = false
		_trail.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		_trail.emission_sphere_radius = 1.6
		_trail.direction = Vector3.UP
		_trail.spread = 25.0
		_trail.initial_velocity_min = 3.0
		_trail.initial_velocity_max = 8.0
		_trail.gravity = Vector3.ZERO
		Vfx.style_glow_particles(_trail, _ult.ult_color, 0.22)
		_sun.add_child(_trail)
		_trail.emitting = true
		_sun.position = Vector3(6.0, 34.0, -4.0)
		Sound.play(&"fire_burst", _target + Vector3.UP * 10.0, 6.0)

	func _physics_process(delta: float) -> void:
		_age += delta
		if _landed:
			if _age > _ult.ult_windup + 1.0:
				queue_free()
			return
		var t := clampf(_age / _ult.ult_windup, 0.0, 1.0)
		var fall := t * t
		_sun.position = Vector3(6.0, 34.0, -4.0).lerp(Vector3.UP * 0.5, fall)
		_sun.rotate_y(delta * 2.0)
		if t >= 1.0:
			_land()

	func _land() -> void:
		_landed = true
		if is_instance_valid(_marker):
			_marker.queue_free()
		_trail.emitting = false
		_sun.visible = false
		var source := _source if is_instance_valid(_source) else null
		for target in CombatQuery.targets_in_sphere(self, _target + Vector3.UP, _ult.ult_radius, source):
			var push := target.global_position - _target
			DamageService.apply_ability_hit(target, _ult.ult_damage, source, push, _ult, _ult.ult_color, 1.6)
		Vfx.ring(_target, _ult.ult_radius * 1.5, _ult.ult_color, 0.55, 0.35)
		Vfx.ring(_target, _ult.ult_radius * 0.9, Color(1.0, 0.85, 0.5), 0.35, 0.5)
		Vfx.burst(_target + Vector3.UP * 0.5, _ult.ult_color, 120, 16.0, 0.2, 0.9, 2.0, Vector3.UP, 80.0)
		Vfx.column(_target, _ult.ult_radius * 0.55, 9.0, _ult.ult_color, 0.8)
		Vfx.flash_light(_target + Vector3.UP * 2.0, _ult.ult_color, 14.0, 30.0, 0.8)
		Sound.play(&"nova", _target, 6.0)
		Sound.play(&"rock_crack", _target, 3.0)
		var feel := get_tree().root.get_node_or_null(^"GameFeel")
		if feel != null:
			feel.call("shake", 0.9, _target)
		# A ring of fire is left burning where it hit (and the grass catches).
		var hazard := ElementalHazard.new()
		hazard.ignites_grass = true
		hazard.configure(source, _ult.ult_radius * 0.75, 5.0, 0.35, 4.0, _ult.ult_color)
		get_parent().add_child(hazard)
		hazard.global_position = _target
		for index in range(10):
			var angle := TAU * float(index) / 10.0
			GrassFire.ignite_at(get_tree(), _target + Vector3(cos(angle), 0.0, sin(angle)) * _ult.ult_radius * 0.8, source)


class TidalWaveEffect extends Node3D:
	const SPEED: float = 15.0
	const HEIGHT: float = 3.8
	var _source: Node3D
	var _ult: UltimateDefinition
	var _direction: Vector3
	var _age: float = 0.0
	var _hit: Dictionary = {}
	var _carried: Dictionary = {}
	var _push_left: float = 0.0
	var _body: Node3D
	var _spray: CPUParticles3D

	func setup(source: Node3D, ult: UltimateDefinition, direction: Vector3) -> void:
		_source = source
		_ult = ult
		_direction = direction

	func _ready() -> void:
		basis = Basis.looking_at(_direction, Vector3.UP)
		_body = Node3D.new()
		add_child(_body)
		var width := _ult.ult_radius * 2.0
		# A curling wave: a swept cross-section, deep blue at the base fading to a pale crest.
		var wave := MeshInstance3D.new()
		wave.mesh = _wave_mesh(width)
		wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_body.add_child(wave)
		var foam_mesh := CapsuleMesh.new()
		foam_mesh.radius = 0.28
		foam_mesh.height = width * 0.9
		foam_mesh.material = Vfx.glow_material(Color(0.92, 0.98, 1.0, 0.8), 1.6)
		var foam := MeshInstance3D.new()
		foam.mesh = foam_mesh
		foam.rotation.z = PI * 0.5
		foam.position = Vector3(0.0, HEIGHT + 0.15, -0.95)
		foam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_body.add_child(foam)
		_spray = CPUParticles3D.new()
		_spray.amount = 140
		_spray.lifetime = 0.8
		_spray.local_coords = false
		_spray.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_spray.emission_box_extents = Vector3(width * 0.5, 0.2, 0.4)
		_spray.direction = Vector3(0.0, 1.0, -0.6)
		_spray.spread = 25.0
		_spray.initial_velocity_min = 3.0
		_spray.initial_velocity_max = 7.0
		_spray.gravity = Vector3(0.0, -12.0, 0.0)
		Vfx.style_glow_particles(_spray, Color(0.85, 0.97, 1.0), 0.1)
		_body.add_child(_spray)
		_spray.position = Vector3(0.0, HEIGHT + 0.1, -1.2)
		_spray.emitting = true
		_body.scale = Vector3(1.0, 0.05, 1.0)
		create_tween().tween_property(_body, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		Sound.play(&"water_splash", global_position + Vector3.UP * 2.0, 8.0)

	## Cross-section (z, y) from the back slope up over the crest and down the curling face.
	const PROFILE: Array[Vector2] = [
		Vector2(3.2, 0.0), Vector2(2.2, 0.9), Vector2(1.2, 2.1), Vector2(0.4, 3.2), Vector2(-0.4, 3.85),
		Vector2(-1.1, 3.95), Vector2(-1.7, 3.55), Vector2(-1.95, 2.9), Vector2(-1.55, 2.6),
		Vector2(-1.0, 2.0), Vector2(-0.7, 1.0), Vector2(-0.6, 0.0)]

	func _wave_mesh(width: float) -> ArrayMesh:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		var columns := 24
		var deep := Color(0.03, 0.3, 0.62, 0.82)
		var crest := Color(0.7, 0.93, 1.0, 0.92)
		var rows: Array[PackedVector3Array] = []
		var colours: Array[PackedColorArray] = []
		for column in range(columns + 1):
			var u := float(column) / float(columns)
			var x := (u - 0.5) * width
			# Taper the height toward both ends so the wave isn't a hard-edged slab.
			var taper := 1.0 - pow(absf(u - 0.5) * 2.0, 3.0) * 0.75
			var ripple := 1.0 + 0.06 * sin(u * TAU * 3.0)
			var row := PackedVector3Array()
			var row_colours := PackedColorArray()
			for point in PROFILE:
				var y := point.y * taper * ripple
				row.append(Vector3(x, y, point.x * (0.6 + 0.4 * taper)))
				row_colours.append(deep.lerp(crest, clampf(y / HEIGHT, 0.0, 1.0)))
			rows.append(row)
			colours.append(row_colours)
		for column in range(columns):
			for index in range(PROFILE.size() - 1):
				var quad := [[column, index], [column + 1, index], [column, index + 1],
					[column + 1, index], [column + 1, index + 1], [column, index + 1]]
				for corner in quad:
					tool.set_color(colours[corner[0]][corner[1]])
					tool.add_vertex(rows[corner[0]][corner[1]])
		tool.generate_normals()
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.roughness = 0.08
		material.metallic_specular = 0.9
		material.emission_enabled = true
		material.emission = Color(0.1, 0.45, 0.8)
		material.emission_energy_multiplier = 0.35
		material.rim_enabled = true
		material.rim = 0.6
		tool.set_material(material)
		return tool.commit()

	func _physics_process(delta: float) -> void:
		_age += delta
		if _age >= _ult.ult_duration:
			_crash()
			return
		var next := global_position + _direction * SPEED * delta
		if _blocked_by_stone(next):
			_crash()
			return
		var ground := CombatQuery.ground_below(self, next + Vector3.UP * 2.0, _source if is_instance_valid(_source) else null, 4.0, 10.0, 0.2)
		if not ground.is_empty():
			next.y = lerpf(global_position.y, (ground.position as Vector3).y, 0.4)
		global_position = next
		var source := _source if is_instance_valid(_source) else null
		var right := _direction.cross(Vector3.UP).normalized()
		for step in range(-2, 3):
			var probe := global_position + right * (_ult.ult_radius * 0.4 * step) + Vector3.UP * 1.4
			for target in CombatQuery.targets_in_sphere(self, probe, 1.9, source):
				var key := target.get_instance_id()
				if not _hit.has(key):
					_hit[key] = true
					if DamageService.apply_ability_hit(target, _ult.ult_damage, source, _direction, _ult, _ult.ult_color, 1.4):
						_carried[key] = target
		# Carry everyone it caught along with it (throttled: online each push is a message).
		_push_left -= delta
		if _push_left <= 0.0:
			_push_left = 0.1
			for key in _carried.keys():
				if not is_instance_valid(_carried[key]):
					_carried.erase(key)
					continue
				var target := _carried[key] as Node3D
				var body := DamageService.find_movement(target)
				# Slammed into a wall: the splat stun takes over, so stop carrying them.
				if body != null and body.is_wall_splatted():
					_carried.erase(key)
					continue
				var ahead := (target.global_position - global_position).dot(_direction)
				if body != null and ahead < 3.0:
					body.apply_knockback(_direction * SPEED * 1.15 + Vector3.UP * 2.5, 0.25)

	## Earth's walls and pillars stop the wave dead (centre or either flank lane).
	func _blocked_by_stone(next: Vector3) -> bool:
		var space := get_world_3d().direct_space_state
		var right := _direction.cross(Vector3.UP).normalized()
		for lane in [-0.5, 0.0, 0.5]:
			var offset: Vector3 = right * (_ult.ult_radius * float(lane)) + Vector3.UP * 1.5
			var query := PhysicsRayQueryParameters3D.create(global_position + offset, next + offset + _direction * 0.6)
			var hit := space.intersect_ray(query)
			if not hit.is_empty() and (hit.collider as Node).is_in_group(StoneWall.BREAKABLE_GROUP):
				return true
		return false

	func _crash() -> void:
		set_physics_process(false)
		_spray.emitting = false
		Vfx.burst(global_position + Vector3.UP * 2.0, _ult.ult_color, 90, 11.0, 0.14, 0.8, -14.0, _direction + Vector3.UP, 70.0)
		Vfx.ring(global_position, _ult.ult_radius * 1.3, _ult.ult_color, 0.45)
		Sound.play(&"water_splash", global_position + Vector3.UP, 6.0)
		GrassFire.extinguish_at(get_tree(), global_position, _ult.ult_radius * 1.5)
		var tween := create_tween()
		tween.tween_property(_body, "scale", Vector3(1.2, 0.02, 1.4), 0.35).set_ease(Tween.EASE_IN)
		tween.tween_callback(queue_free)


class FaultLineEffect extends Node3D:
	const SPACING: float = 1.5
	const START: float = 2.0
	const STEP_SECONDS: float = 0.035
	var _source: Node3D
	var _ult: UltimateDefinition
	var _direction: Vector3
	var _age: float = 0.0
	var _spawned: int = 0
	var _count: int = 0
	var _hit: Dictionary = {}
	var _rock: StandardMaterial3D

	func setup(source: Node3D, ult: UltimateDefinition, direction: Vector3) -> void:
		_source = source
		_ult = ult
		_direction = direction

	func _ready() -> void:
		_count = int((_ult.ult_range - START) / SPACING)
		_rock = Vfx.rock_material(_ult.ult_color)
		Sound.play(&"rock_crack", global_position, 6.0)
		var feel := get_tree().root.get_node_or_null(^"GameFeel")
		if feel != null:
			feel.call("shake", 0.6, global_position)

	func _physics_process(delta: float) -> void:
		_age += delta
		while _spawned < _count and _age >= _spawned * STEP_SECONDS:
			_spawn_spire(_spawned)
			_spawned += 1
		if _age > _count * STEP_SECONDS + _ult.ult_duration + 1.0:
			queue_free()

	func _spawn_spire(index: int) -> void:
		var right := _direction.cross(Vector3.UP).normalized()
		var wobble := sin(index * 1.7) * 0.5
		var spot := global_position + _direction * (START + index * SPACING) + right * wobble
		var ground := CombatQuery.ground_below(self, spot + Vector3.UP * 3.0, _source if is_instance_valid(_source) else null, 6.0, 20.0, 0.2)
		if ground.is_empty():
			return
		var base: Vector3 = ground.position
		var height := randf_range(3.0, 4.6) * (0.8 + 0.4 * sin(float(index) / float(maxi(_count, 1)) * PI))
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.05
		mesh.bottom_radius = randf_range(0.8, 1.1)
		mesh.height = height
		mesh.radial_segments = 6
		mesh.material = _rock
		var spire := MeshInstance3D.new()
		spire.mesh = mesh
		add_child(spire)
		var tilt := Basis(right, randf_range(-0.25, 0.25)) * Basis(_direction, randf_range(-0.3, 0.3))
		spire.global_transform = Transform3D(tilt, base - Vector3.UP * height * 0.5)
		var risen := base + tilt.y * height * 0.42
		var tween := spire.create_tween()
		tween.tween_property(spire, "global_position", risen, 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_interval(_ult.ult_duration + randf_range(0.0, 0.3))
		tween.tween_property(spire, "global_position", base - Vector3.UP * height * 0.6, 0.5).set_ease(Tween.EASE_IN)
		tween.tween_callback(spire.queue_free)
		Vfx.burst(base + Vector3.UP * 0.3, Color(0.6, 0.52, 0.42), 10, 6.0, 0.12, 0.5, -14.0, Vector3.UP, 60.0, true)
		if index % 3 == 0:
			Sound.play(&"rock_crack", base, 0.0, 0.15)
		var source := _source if is_instance_valid(_source) else null
		for target in CombatQuery.targets_in_sphere(self, base + Vector3.UP, _ult.ult_radius, source):
			var key := target.get_instance_id()
			if _hit.has(key):
				continue
			_hit[key] = true
			DamageService.apply_ability_hit(target, _ult.ult_damage, source, _direction, _ult, _ult.ult_color, 1.5)


class StormFunnel extends Node3D:
	const SHADER: String = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
uniform vec4 tint : source_color = vec4(0.8, 0.9, 1.0, 1.0);
uniform float speed = 1.6;
uniform float opacity = 0.35;
void fragment() {
	// Diagonal bands that scroll around the funnel read as spinning wind.
	float band = sin((UV.x * 6.0 + UV.y * 2.5 - TIME * speed) * 6.2831);
	float streak = smoothstep(0.35, 1.0, band);
	float fade = smoothstep(0.0, 0.15, UV.y) * smoothstep(1.0, 0.75, UV.y);
	ALBEDO = mix(tint.rgb * 0.75, vec3(1.0), streak * 0.6);
	ALPHA = (0.06 + streak * opacity) * fade;
}
"""
	var _funnels: Array[MeshInstance3D] = []
	var _flash_left: float = 0.3

	func _init(radius: float, color: Color) -> void:
		var shader := Shader.new()
		shader.code = SHADER
		for index in range(3):
			var mesh := CylinderMesh.new()
			mesh.top_radius = radius * (1.3 - index * 0.25)
			mesh.bottom_radius = 0.7 + index * 0.35
			mesh.height = 13.0 - index * 2.5
			mesh.radial_segments = 24
			mesh.rings = 6
			mesh.cap_top = false
			mesh.cap_bottom = false
			var material := ShaderMaterial.new()
			material.shader = shader
			material.set_shader_parameter("tint", color.darkened(0.15 * index))
			material.set_shader_parameter("speed", 1.2 + index * 0.6)
			material.set_shader_parameter("opacity", 0.3 - index * 0.06)
			mesh.material = material
			var funnel := MeshInstance3D.new()
			funnel.mesh = mesh
			funnel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			funnel.position.y = mesh.height * 0.5
			add_child(funnel)
			_funnels.append(funnel)
		var debris := CPUParticles3D.new()
		debris.amount = 90
		debris.lifetime = 1.6
		debris.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		debris.emission_ring_axis = Vector3.UP
		debris.emission_ring_radius = radius
		debris.emission_ring_inner_radius = 1.0
		debris.emission_ring_height = 6.0
		debris.direction = Vector3.UP
		debris.spread = 20.0
		debris.initial_velocity_min = 3.0
		debris.initial_velocity_max = 7.0
		debris.orbit_velocity_min = 0.6
		debris.orbit_velocity_max = 1.0
		debris.gravity = Vector3.ZERO
		debris.position.y = 3.0
		Vfx.style_glow_particles(debris, Color(0.7, 0.8, 0.85), 0.09)
		add_child(debris)
		debris.emitting = true

	func _process(delta: float) -> void:
		for index in range(_funnels.size()):
			_funnels[index].rotate_y(delta * (2.0 + index * 1.2))
		_flash_left -= delta
		if _flash_left <= 0.0:
			_flash_left = randf_range(0.35, 0.8)
			Vfx.flash_light(global_position + Vector3(randf_range(-3, 3), randf_range(6, 11), randf_range(-3, 3)), Color(0.85, 0.9, 1.0), 9.0, 22.0, 0.12)


class ThunderstormEffect extends Node3D:
	const HEIGHT: float = 9.0
	const FOLLOW_SPEED: float = 4.5
	const STRIKE_EVERY: float = 0.75
	const WARNING: float = 0.45
	var _source: Node3D
	var _ult: UltimateDefinition
	var _target: Node3D
	var _age: float = 0.0
	var _next_strike: float = 0.35
	var _pending: Array = []  # [time_left, position, marker]
	var _cloud: Node3D

	func setup(source: Node3D, ult: UltimateDefinition, target: Node3D, spot: Vector3) -> void:
		_source = source
		_ult = ult
		_target = target
		global_position = spot

	func _ready() -> void:
		add_to_group(&"danger_zone")
		_cloud = Node3D.new()
		add_child(_cloud)
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(0.16, 0.16, 0.22, 0.92)
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.roughness = 1.0
		material.emission_enabled = true
		material.emission = Color(0.25, 0.2, 0.45)
		material.emission_energy_multiplier = 0.25
		for index in range(7):
			var puff := MeshInstance3D.new()
			var mesh := SphereMesh.new()
			mesh.radius = randf_range(1.2, 2.0)
			mesh.height = mesh.radius * 1.3
			mesh.material = material
			puff.mesh = mesh
			puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			puff.position = Vector3(randf_range(-2.4, 2.4), randf_range(-0.3, 0.4), randf_range(-2.0, 2.0))
			_cloud.add_child(puff)
		var rain := CPUParticles3D.new()
		rain.amount = 120
		rain.lifetime = 0.7
		rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		rain.emission_box_extents = Vector3(3.0, 0.2, 2.5)
		rain.direction = Vector3.DOWN
		rain.spread = 3.0
		rain.initial_velocity_min = 14.0
		rain.initial_velocity_max = 18.0
		rain.gravity = Vector3.ZERO
		var drop := BoxMesh.new()
		drop.size = Vector3(0.02, 0.45, 0.02)
		drop.material = Vfx.glow_material(Color(0.7, 0.75, 0.95, 0.5), 0.6)
		rain.mesh = drop
		_cloud.add_child(rain)
		rain.position.y = -0.8
		rain.emitting = true
		_cloud.position.y = HEIGHT
		_cloud.scale = Vector3(0.2, 0.2, 0.2)
		create_tween().tween_property(_cloud, "scale", Vector3.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	var danger_center: Vector3
	var danger_radius: float = 0.0

	func _physics_process(delta: float) -> void:
		_age += delta
		if is_instance_valid(_target):
			var goal := _target.global_position
			var offset := goal - global_position
			offset.y = 0.0
			global_position += offset.limit_length(FOLLOW_SPEED * delta)
			global_position.y = lerpf(global_position.y, goal.y, minf(delta * 3.0, 1.0))
		_cloud.rotate_y(delta * 0.3)
		danger_center = global_position
		danger_radius = _ult.ult_radius
		if _age < _ult.ult_duration:
			_next_strike -= delta
			if _next_strike <= 0.0:
				_next_strike = STRIKE_EVERY
				_mark_strike()
		for index in range(_pending.size() - 1, -1, -1):
			var entry: Array = _pending[index]
			entry[0] -= delta
			if entry[0] <= 0.0:
				_strike(entry[1])
				if is_instance_valid(entry[2]):
					(entry[2] as Node).queue_free()
				_pending.remove_at(index)
		if _age >= _ult.ult_duration + WARNING + 0.4 and _pending.is_empty():
			var tween := create_tween()
			tween.tween_property(_cloud, "scale", Vector3(0.05, 0.05, 0.05), 0.4)
			tween.tween_callback(queue_free)
			set_physics_process(false)

	func _mark_strike() -> void:
		# Aim a little ahead of where they're heading, so standing still or running both get tested.
		var spot := global_position
		if is_instance_valid(_target):
			var body := _target as CharacterBody3D
			var lead := Vector3(body.velocity.x, 0.0, body.velocity.z) * 0.25 if body != null else Vector3.ZERO
			spot = _target.global_position + lead
		var ground := CombatQuery.ground_below(self, spot + Vector3.UP * 3.0, null, 6.0, 20.0, 0.2)
		if not ground.is_empty():
			spot = ground.position
		var marker := Vfx.telegraph(spot, _ult.ult_radius, _ult.ult_color)
		_pending.append([WARNING, spot, marker])

	func _strike(spot: Vector3) -> void:
		var top := spot + Vector3.UP * HEIGHT
		LightningArc.strike(top, spot, _ult.ult_color, 0.3, 0.16)
		LightningArc.strike(top, spot, Color.WHITE, 0.2, 0.06)
		Vfx.ring(spot, _ult.ult_radius * 1.4, _ult.ult_color, 0.3, 0.35)
		Vfx.burst(spot + Vector3.UP * 0.3, _ult.ult_color.lightened(0.3), 30, 8.0, 0.06, 0.35, -6.0, Vector3.UP, 70.0)
		Vfx.flash_light(spot + Vector3.UP * 2.0, _ult.ult_color, 9.0, 14.0, 0.2)
		Sound.play(&"thunder", spot, 2.0)
		var source := _source if is_instance_valid(_source) else null
		for target in CombatQuery.targets_in_sphere(self, spot + Vector3.UP, _ult.ult_radius, source):
			DamageService.apply_ability_hit(target, _ult.ult_damage, source, target.global_position - spot, _ult, _ult.ult_color, 1.2)
		var feel := get_tree().root.get_node_or_null(^"GameFeel")
		if feel != null:
			feel.call("shake", 0.3, spot)


# --- Shadow: Nightfall ------------------------------------------------------------------

## The arena's lights and sky dim for the duration while the caster is buffed; then an Eclipse
## bursts on every enemy, spending their Dread (full damage at the Dread threshold or more).
## Only enemies get the deep night: on the caster's own screen it is a light dusk, and he wears
## a shadowy aura so it's clear he has ulted.
class NightfallEffect extends Node:
	const DIM: float = 0.18
	## How dark the caster's own view gets (lights x this) and his screen veil's opacity.
	const CASTER_DIM: float = 0.6
	const VEIL_ALPHA: float = 0.28
	const CASTER_VEIL_ALPHA: float = 0.1
	var _source: Node3D
	var _ult: UltimateDefinition
	var _age: float = 0.0
	var _lights: Array[Light3D] = []
	var _light_energy: Array[float] = []
	var _environment: Environment
	var _env_values: Dictionary = {}
	var _veil: ColorRect
	var _aura: Node3D
	var _ended: bool = false

	func setup(source: Node3D, ult: UltimateDefinition) -> void:
		_source = source
		_ult = ult

	func _ready() -> void:
		var scene := get_tree().current_scene
		var dim := CASTER_DIM if _viewed_by_caster() else DIM
		for node in scene.find_children("*", "DirectionalLight3D", true, false):
			var light := node as Light3D
			_lights.append(light)
			_light_energy.append(light.light_energy)
			create_tween().tween_property(light, "light_energy", light.light_energy * dim, 0.6)
		var world := scene.find_children("*", "WorldEnvironment", true, false)
		if not world.is_empty():
			_environment = (world[0] as WorldEnvironment).environment
		if _environment != null:
			for property in ["background_energy_multiplier", "ambient_light_energy"]:
				_env_values[property] = _environment.get(property)
				create_tween().tween_property(_environment, property, float(_env_values[property]) * minf(dim * 1.5, 1.0), 0.6)
		# A faint violet veil over everyone's screen sells the night even where the sky is baked.
		var layer := CanvasLayer.new()
		layer.layer = -1
		add_child(layer)
		_veil = ColorRect.new()
		_veil.color = Color(0.05, 0.0, 0.1, 0.0)
		_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
		layer.add_child(_veil)
		create_tween().tween_property(_veil, "color:a", CASTER_VEIL_ALPHA if _viewed_by_caster() else VEIL_ALPHA, 0.6)
		_buff(true)
		if is_instance_valid(_source):
			ShadowFx.puff(_source.global_position + Vector3.UP, 60)
			_aura = NightfallAura.new()
			_aura.name = &"NightfallAura"
			_source.add_child(_aura)
		Sound.play(&"thunder", _source.global_position if is_instance_valid(_source) else Vector3.ZERO, -2.0, 0.3)

	## True when this machine's camera belongs to the caster (his own screen, not his enemy's).
	func _viewed_by_caster() -> bool:
		var camera := get_viewport().get_camera_3d()
		return is_instance_valid(_source) and camera != null and _source.is_ancestor_of(camera)

	func _drop_aura() -> void:
		if is_instance_valid(_aura):
			(_aura as NightfallAura).finish()
		_aura = null

	func _buff(on: bool) -> void:
		if not is_instance_valid(_source):
			return
		var movement := _source as CharacterMovement
		if movement != null:
			movement.buff_speed_multiplier = _ult.night_move_speed if on else 1.0
		# Shadow Meld costs no Umbra while night lasts.
		if on:
			_source.set_meta(&"nightfall_active", true)
		elif _source.has_meta(&"nightfall_active"):
			_source.remove_meta(&"nightfall_active")
		var abilities := _source.get_node_or_null("AbilityController") as AbilityController
		if abilities != null:
			abilities.cooldown_rate_bonus = _ult.night_cooldown_rate if on else 1.0

	func _process(delta: float) -> void:
		_age += delta
		if _age >= _ult.ult_duration and not _ended:
			_ended = true
			_eclipse()
			_restore()

	func _eclipse() -> void:
		var source := _source if is_instance_valid(_source) else null
		var element := (source.get_node("AbilityController") as AbilityController).get_element() if source != null and source.has_node("AbilityController") else null
		var threshold := element.dread_threshold if element != null else 4
		for node in get_tree().get_nodes_in_group(&"fighters"):
			var target := node as Node3D
			if target == null or target == source:
				continue
			var health := HealthComponent.find_on(target)
			if health == null or not health.is_alive() or not DamageService.can_damage(source, health):
				continue
			var stacks := StatusEffects.for_target(target).consume_dread()
			var damage := _ult.ult_damage if stacks >= threshold else _ult.eclipse_weak_damage
			var center := target.global_position + Vector3.UP
			DamageService.apply_ability_hit(target, damage, source, Vector3.ZERO, _ult, _ult.ult_color, 1.0 + (0.6 if stacks >= threshold else 0.0))
			ShadowFx.puff(center, 50)
			Vfx.ring(target.global_position, 3.0, _ult.ult_color, 0.4, 0.4)
			Vfx.flash_light(center, _ult.ult_color, 8.0, 8.0, 0.35)
			Sound.play(&"nova", center, 2.0)

	func _restore() -> void:
		_buff(false)
		_drop_aura()
		for index in range(_lights.size()):
			if is_instance_valid(_lights[index]):
				create_tween().tween_property(_lights[index], "light_energy", _light_energy[index], 0.8)
		if _environment != null:
			for property in _env_values:
				create_tween().tween_property(_environment, property, float(_env_values[property]), 0.8)
		var tween := create_tween()
		tween.tween_property(_veil, "color:a", 0.0, 0.8)
		tween.tween_callback(queue_free)

	func _exit_tree() -> void:
		# Leaving mid-night (round over) must not leave the arena dark: the scene's Environment
		# and lights can be shared with the next round's copy.
		if not _ended:
			_buff(false)
			_drop_aura()
		for index in range(_lights.size()):
			if is_instance_valid(_lights[index]):
				_lights[index].light_energy = _light_energy[index]
		if _environment != null:
			for property in _env_values:
				_environment.set(property, _env_values[property])

## Nightfall's mark on the caster: dark smoke rolling up off him, violet embers and a faint
## violet glow, so both players can see he has ulted. Lives on the caster; finish() lets the
## smoke die out before it frees itself.
class NightfallAura extends Node3D:
	var _smoke: CPUParticles3D
	var _embers: CPUParticles3D
	var _glow: OmniLight3D

	func _ready() -> void:
		position = Vector3.UP * 0.2
		_smoke = CPUParticles3D.new()
		_smoke.amount = 40
		_smoke.lifetime = 1.1
		_smoke.local_coords = false
		_smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		_smoke.emission_ring_axis = Vector3.UP
		_smoke.emission_ring_radius = 0.55
		_smoke.emission_ring_inner_radius = 0.25
		_smoke.emission_ring_height = 0.2
		_smoke.direction = Vector3.UP
		_smoke.spread = 12.0
		_smoke.initial_velocity_min = 1.2
		_smoke.initial_velocity_max = 2.2
		_smoke.gravity = Vector3.ZERO
		_smoke.damping_min = 0.8
		_smoke.damping_max = 1.4
		_smoke.scale_amount_min = 0.6
		_smoke.scale_amount_max = 1.2
		var curve := Curve.new()
		curve.add_point(Vector2(0.0, 0.4))
		curve.add_point(Vector2(0.3, 1.0))
		curve.add_point(Vector2(1.0, 0.2))
		_smoke.scale_amount_curve = curve
		_smoke.mesh = ShadowFx.smoke_mesh(0.7)
		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.03, 0.01, 0.06, 0.0))
		ramp.set_color(1, Color(0.02, 0.0, 0.04, 0.0))
		ramp.add_point(0.15, Color(0.06, 0.02, 0.1, 0.6))
		ramp.add_point(0.7, Color(0.16, 0.05, 0.28, 0.3))
		_smoke.color_ramp = ramp
		add_child(_smoke)
		_embers = CPUParticles3D.new()
		_embers.amount = 16
		_embers.lifetime = 1.3
		_embers.local_coords = false
		_embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		_embers.emission_sphere_radius = 0.6
		_embers.direction = Vector3.UP
		_embers.spread = 30.0
		_embers.initial_velocity_min = 0.6
		_embers.initial_velocity_max = 1.4
		_embers.gravity = Vector3.ZERO
		_embers.scale_amount_min = 0.5
		_embers.scale_amount_max = 1.0
		var ember_mesh := QuadMesh.new()
		ember_mesh.size = Vector2(0.09, 0.09)
		var ember_material := StandardMaterial3D.new()
		ember_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ember_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ember_material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		ember_material.vertex_color_use_as_albedo = true
		ember_material.albedo_texture = ShadowFx.soft_texture()
		ember_mesh.material = ember_material
		_embers.mesh = ember_mesh
		var ember_ramp := Gradient.new()
		ember_ramp.set_color(0, Color(0.85, 0.55, 1.0, 1.0))
		ember_ramp.set_color(1, Color(0.5, 0.2, 0.9, 0.0))
		_embers.color_ramp = ember_ramp
		_embers.position = Vector3.UP * 0.9
		add_child(_embers)
		_glow = OmniLight3D.new()
		_glow.light_color = ShadowFx.VIOLET
		_glow.light_energy = 0.0
		_glow.omni_range = 3.0
		_glow.shadow_enabled = false
		_glow.position = Vector3.UP * 0.9
		add_child(_glow)
		create_tween().tween_property(_glow, "light_energy", 1.4, 0.5)
		_smoke.emitting = true
		_embers.emitting = true

	## Stop emitting and free once the last smoke has faded.
	func finish() -> void:
		if not is_inside_tree():
			queue_free()
			return
		_smoke.emitting = false
		_embers.emitting = false
		var tween := create_tween()
		tween.tween_property(_glow, "light_energy", 0.0, 0.6)
		tween.tween_interval(maxf(_embers.lifetime - 0.6, 0.0))
		tween.tween_callback(queue_free)
