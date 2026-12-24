class_name StoneRiderExecutor
extends SignatureExecutor
## Stone Rider (Earth right click, D89): tears a slab out of the floor and rides it, steering with the movement keys and
## ramming whoever is in the way. Pressed again he kicks off it: he goes up, the slab goes on without him.

const STEER: float = 3.4
const SLAB: Vector3 = Vector3(1.35, 0.34, 2.1)
const LIFT: float = 0.32
const KICK_UP: float = 11.0

var _way: Vector3
var _slab: Node3D
var _dust: VfxPlayer
var _rammed: Dictionary = {}

func activate(aim: AimContext) -> bool:
	if not ready_up(aim) or not body.is_grounded():
		return false
	_way = body.get_move_direction()
	if _way.is_zero_approx():
		_way = flat(aim.direction)
	_way = _way.normalized() if not _way.is_zero_approx() else flat(-body.global_basis.z).normalized()
	_slab = Node3D.new()
	_slab.add_child(StoneArt.rock(SLAB, Color(0.55, 0.45, 0.33), 1))
	_slab.top_level = true
	Vfx.glide(_slab)
	body.add_child(_slab)
	_place_slab()
	_dust = VfxSpawner.play(VfxSpawner.load_recipe("earth/trail"), Transform3D.IDENTITY, 1.6, body)
	VfxSpawner.play_at("earth/pop", body.global_position, 1.8)
	body.dash_style = &"zip"
	return true

func can_recast() -> bool:
	return move != null and age > 0.2

func follow_up() -> StringName:
	var prey := CombatQuery.nearest_visible_enemy(body, 11.0)
	if not can_recast() or prey == null:
		return &""
	var to := flat(prey.global_position - body.global_position)
	return &"recast" if to.length() > 3.0 and to.normalized().dot(_way) > 0.95 else &""

## Kick off: up he goes, the slab flies on at the aim.
func recast(aim: AimContext) -> void:
	if not can_recast():
		return
	var way := _way
	if aim != null:
		var target := aim.target_position - _slab.global_position if aim.has_target_position else aim.direction
		if flat(target).length() > 1.0:
			way = Vector3(target.x, clampf(target.y, -2.0, 6.0), target.z).normalized()
	var shot := move.projectile_scene.instantiate() as ElementalProjectile
	shot.scale = Vector3.ONE * move.projectile_scale
	shot.configure(body, move.follow_damage * damage_scale, move.projectile_lifetime, way * move.projectile_speed + Vector3.UP * 1.5, move.projectile_gravity, move.impact_color)
	shot.configure_reaction(move)
	get_tree().current_scene.add_child(shot)
	shot.global_position = _slab.global_position + Vector3.UP * 0.5 + way * 0.6
	act(move.follow_animation, move.follow_animation_speed)
	Sound.play(&"rock_crack", body.global_position, 2.0)
	VfxSpawner.play_at("earth/spray", body.global_position + Vector3.UP * 0.3, 1.6, -way)
	var kicker := body
	_end(false)
	if not kicker.net_puppet:
		kicker.launch(Vector3(-way.x * 2.0, KICK_UP, -way.z * 2.0))

func _physics_process(delta: float) -> void:
	if move == null:
		return
	age += delta
	var stopped := body.is_staggered() or body.is_frozen() or body.is_knocked_down() \
		or (not body.net_puppet and age > 0.1 and body.movement_mode != CharacterMovement.MovementMode.DASH)
	if stopped or age >= move.seconds:
		_end(true)
		return
	if not body.net_puppet:
		var wanted := body.get_move_direction()
		if not wanted.is_zero_approx():
			_way = _way.slerp(wanted, minf(STEER * delta, 1.0)).normalized()
		body.request_dash(_way, move.speed, move.seconds - age, body.base_speed)
		body.dash_style = &"zip"
		body.face_direction(_way, 0.1)
	else:
		_way = flat(-body.global_basis.z).normalized()
	body.set_visual_offset(LIFT)
	_place_slab()
	for target in enemies(body.global_position + Vector3.UP * 0.8, move.radius):
		var id := target.get_instance_id()
		if not _rammed.has(id):
			_rammed[id] = true
			strike(target, move.damage, _way + flat(target.global_position - body.global_position).normalized() * 0.5, 1.3)
			VfxSpawner.play_at("earth/spray", target.global_position + Vector3.UP * 0.5, 1.3, _way)

func _place_slab() -> void:
	var nose := 0.1 + 0.03 * sin(age * 21.0)
	_slab.global_transform = Transform3D(Basis.looking_at(_way) * Basis(Vector3.RIGHT, nose), body.global_position + Vector3.UP * 0.16)

func _end(crumbles: bool) -> void:
	move = null
	if is_instance_valid(_dust):
		_dust.stop(0.2)
	if is_instance_valid(_slab):
		if crumbles:
			VfxSpawner.play_at("earth/pop", _slab.global_position, 1.5)
			Sound.play(&"stone_slide", _slab.global_position, -4.0)
		_slab.queue_free()
	if is_instance_valid(body):
		if body.movement_mode == CharacterMovement.MovementMode.DASH:
			body.end_movement_ability()
			body.velocity.x *= 0.5
			body.velocity.z *= 0.5
		body.dash_style = &"roll"
	finish()

func cancel() -> void:
	if move != null:
		_end(true)
	else:
		super.cancel()

func _exit_tree() -> void:
	if is_instance_valid(_slab):
		_slab.queue_free()
