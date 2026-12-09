class_name BlinkExecutor
extends AbilityExecutor
## Blink: turn into a mini ball of lightning and zap a few metres (where you're moving, else
## where you aim), then reform. The afterimage left behind zaps anyone who walks into it.

func activate(aim: AimContext) -> bool:
	var bolt := definition as LightningDefinition
	var movement := user as CharacterMovement
	if bolt == null or movement == null:
		return false
	var direction := movement.get_move_direction()
	if direction.length_squared() < 0.01 and aim != null:
		direction = aim.direction
	direction.y = 0.0
	if direction.length_squared() < 0.01:
		direction = -user.global_transform.basis.z
	direction = direction.normalized()
	var start := user.global_position
	# Stop short of walls.
	var chest := start + Vector3.UP * 1.0
	var distance := bolt.blink_distance
	# Stop short of walls (teleporting straight through fighters is fine).
	var exclusions := CombatQuery.collect_rids(user)
	var wall := user.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(chest, chest + direction * distance, 1, exclusions))
	while not wall.is_empty() and HealthComponent.find_on(wall.get("collider") as Node) != null:
		exclusions.append((wall.get("collider") as CollisionObject3D).get_rid())
		wall = user.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(chest, chest + direction * distance, 1, exclusions))
	if not wall.is_empty():
		distance = maxf(chest.distance_to(wall.position) - 0.6, 0.0)
	# Turn into a crackling mini orb and streak there (a fast dash, so walls still stop it).
	_bolt = bolt
	_movement = movement
	_start = start
	_direction = direction
	movement.end_movement_ability()
	movement.face_direction(direction, TRAVEL_SECONDS + 0.2)
	movement.rotation.y = atan2(-direction.x, -direction.z)
	movement.request_dash(direction, maxf(distance, 0.5) / TRAVEL_SECONDS, TRAVEL_SECONDS, movement.base_speed)
	_rig = user.get_node_or_null("VisualRig") as Node3D
	if _rig != null:
		_rig.visible = false
	_orb = _build_orb(bolt)
	Vfx.burst(start + Vector3.UP, bolt.bolt_color, 24, 5.0, 0.05, 0.3, 0.0, Vector3.UP, 180.0)
	Sound.play(&"zap", start, 2.0)
	_afterimage(start, bolt)
	return true

const TRAVEL_SECONDS: float = 0.16
var _bolt: LightningDefinition
var _movement: CharacterMovement
var _rig: Node3D
var _orb: Node3D
var _start: Vector3
var _direction: Vector3
var _elapsed: float = 0.0

func _physics_process(delta: float) -> void:
	if _bolt == null:
		return
	_elapsed += delta
	var here := user.global_position + Vector3.UP
	LightningArc.strike(here - _direction * 0.8, here, _bolt.bolt_color, 0.1, 0.04)
	if _elapsed >= TRAVEL_SECONDS + 0.02 or _movement.movement_mode != CharacterMovement.MovementMode.DASH:
		_arrive()

func _arrive() -> void:
	var destination := user.global_position
	LightningArc.strike(_start + Vector3.UP, destination + Vector3.UP, _bolt.bolt_color, 0.22, 0.08)
	LightningArc.strike(_start + Vector3.UP * 0.5, destination + Vector3.UP * 1.4, Color.WHITE, 0.15, 0.03)
	Vfx.burst(destination + Vector3.UP, _bolt.bolt_color.lightened(0.3), 24, 6.0, 0.05, 0.3, 0.0, Vector3.UP, 180.0)
	Vfx.flash_light(destination + Vector3.UP, _bolt.bolt_color, 4.0, 5.0, 0.15)
	Sound.play(&"zap", destination, 0.0)
	_restore()
	finish()

func _restore() -> void:
	if is_instance_valid(_rig):
		_rig.visible = true
	if is_instance_valid(_orb):
		_orb.queue_free()
	_bolt = null

func cancel() -> void:
	if _bolt != null:
		_restore()
	super.cancel()

## The fighter's stand-in while travelling: a white-hot core in a violet halo, lit.
func _build_orb(bolt: LightningDefinition) -> Node3D:
	var orb := Node3D.new()
	user.add_child(orb)
	orb.position = Vector3.UP * 1.0
	var core_mesh := SphereMesh.new()
	core_mesh.radius = 0.22
	core_mesh.height = 0.44
	core_mesh.material = Vfx.glow_material(Color(0.95, 0.92, 1.0), 4.0, false)
	var core := MeshInstance3D.new()
	core.mesh = core_mesh
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	orb.add_child(core)
	var halo_mesh := SphereMesh.new()
	halo_mesh.radius = 0.45
	halo_mesh.height = 0.9
	var halo_material := Vfx.glow_material(Color(bolt.bolt_color, 0.4), 2.0)
	halo_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	halo_mesh.material = halo_material
	var halo := MeshInstance3D.new()
	halo.mesh = halo_mesh
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	orb.add_child(halo)
	var light := OmniLight3D.new()
	light.light_color = bolt.bolt_color
	light.light_energy = 3.0
	light.omni_range = 4.0
	orb.add_child(light)
	return orb

func _afterimage(spot: Vector3, bolt: LightningDefinition) -> void:
	var root := get_tree().current_scene
	var ghost := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.35
	mesh.height = 1.8
	var material := Vfx.glow_material(Color(bolt.bolt_color, 0.35), 2.0)
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mesh.material = material
	ghost.mesh = mesh
	root.add_child(ghost)
	ghost.global_position = spot + Vector3.UP * 0.9
	var source := user
	var tween := ghost.create_tween()
	tween.tween_interval(bolt.afterimage_delay)
	tween.tween_callback(func() -> void:
		var origin := ghost.global_position
		for target in CombatQuery.targets_in_sphere(ghost, origin, bolt.afterimage_radius, source if is_instance_valid(source) else null):
			LightningArc.strike(origin, target.global_position + Vector3.UP, bolt.bolt_color, 0.2, 0.05)
			DamageService.apply_ability_hit(target, bolt.afterimage_damage, source if is_instance_valid(source) else null, target.global_position - origin, bolt, bolt.bolt_color, 0.6)
		Vfx.burst(origin, bolt.bolt_color, 20, 5.0, 0.05, 0.3, 0.0, Vector3.UP, 180.0)
		Sound.play(&"zap", origin, -2.0))
	tween.tween_property(material, "albedo_color:a", 0.0, 0.2)
	tween.tween_callback(ghost.queue_free)
