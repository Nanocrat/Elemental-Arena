class_name SwordThrowExecutor
extends AbilityExecutor
## Sword Throw (Steel RMB, D65; replaces the Grapple). After a short wind-up he hurls his greatsword
## at the crosshair, up to `reach` metres. It hits the first enemy (`sword_damage`) and drops at their
## feet, or sticks in whatever it meets, and waits there `sword_stuck_seconds`:
## - pressing again pulls Steel to it (pressed while it still flies, he goes as soon as it sticks);
## - any other sword move (the left click) calls it back to his hand while he swings;
## - left alone, it flies back on its own.
## The throw interrupts a greatsword swing. Every machine flies its own copy from the replayed cast.

enum State { WINDUP, FLYING, DROPPING, STUCK, PULLING, RETURNING }

const HAND_HEIGHT: float = 1.3
const SPIN_RATE: float = 16.0
const DROP_SPEED: float = 22.0
const MAX_DROP_SECONDS: float = 1.5
const RETURN_SPEED: float = 65.0
## Grip to the ground once stuck: the rest of the blade is buried.
const STUCK_LENGTH: float = 1.3
## How close Steel gets before he grabs it.
const GRAB_DISTANCE: float = 1.3

var state: State = State.WINDUP
var _steel: SteelDefinition
var _movement: CharacterMovement
var _greatsword: SteelGreatsword
var _aim_point: Vector3
var _origin: Vector3
var _direction: Vector3
var _sword: Node3D
var _travelled: float = 0.0
var _left: float = 0.0
var _spin: float = 0.0
var _pull_queued: bool = false
## Where Steel is pulled to: just off the surface the sword stuck in.
var _pull_point: Vector3

func activate(aim: AimContext) -> bool:
	_steel = definition as SteelDefinition
	_movement = user as CharacterMovement
	if _steel == null or aim == null or _movement == null or not user.is_inside_tree():
		return false
	_aim_point = aim.target_position if aim.has_target_position else aim.origin + aim.direction.normalized() * (_steel.reach + 10.0)
	_left = maxf(_steel.impact_delay(), 0.0)
	_greatsword = user.get_node_or_null("SteelGreatsword") as SteelGreatsword
	var controller := SteelMoves.controller_of(user)
	var combo := user.get_node_or_null("BasicAttackComboController") as BasicAttackComboController
	if combo != null:
		combo.cut_wind_up()   # so the combo picks up from the swing it cuts
	if controller != null:
		for ability in controller.get_abilities():
			if ability.sword_move and ability != definition:
				controller.cancel_ability(ability.ability_id)
		controller.ability_started.connect(_on_ability_started)
	return true

func can_recast() -> bool:
	return not _pull_queued and state in [State.FLYING, State.DROPPING, State.STUCK]

## Pressed again: go to the sword.
func recast(_aim: AimContext) -> void:
	if state == State.STUCK:
		_start_pull()
	elif state in [State.WINDUP, State.FLYING, State.DROPPING]:
		_pull_queued = true

## Where the sword is now (tests, AI).
func sword_position() -> Vector3:
	return _sword.global_position if is_instance_valid(_sword) else user.global_position

## Swinging calls the sword back: it is in his hand before the blow lands.
func _on_ability_started(ability: AbilityDefinition) -> void:
	if ability != definition and ability.sword_move and state not in [State.WINDUP, State.RETURNING]:
		_movement.stop_zip()
		_start_return()

func _physics_process(delta: float) -> void:
	if _steel == null:
		return
	if not is_instance_valid(user) or not user.is_inside_tree():
		_end()
		return
	_left -= delta
	match state:
		State.WINDUP:
			if _left <= 0.0:
				_throw()
		State.FLYING:
			_fly(delta)
		State.DROPPING:
			_drop(delta)
		State.STUCK:
			if _left <= 0.0:
				_start_return()
		State.PULLING:
			var arrived := (user.global_position + Vector3.UP).distance_to(_pull_point) <= GRAB_DISTANCE
			if arrived or _left <= 0.0 or not (_movement.is_zipping() or _movement.net_puppet):
				if arrived:
					_movement.stop_zip()
				_start_return()
		State.RETURNING:
			_return(delta)

func _throw() -> void:
	var root := Vfx.scene_root()
	_sword = SteelShard.make_prop("Greatsword")
	if root == null or _sword == null:
		_end()
		return
	var from := user.global_position + Vector3.UP * HAND_HEIGHT
	_direction = _aim_point - from
	_direction = _direction.normalized() if _direction.length_squared() > 0.25 else -user.global_transform.basis.z
	_origin = from
	Vfx.glide(_sword)
	root.add_child(_sword)
	_sword.name = "ThrownGreatsword"
	SteelGreatsword.set_glow(_sword, SteelMoves.controller_of(user).is_tempered())
	_place(from, _direction)
	if _greatsword != null:
		_greatsword.set_thrown(true)
	state = State.FLYING
	Sound.play(&"steel_swing", from, 0.0, 0.1)

func _fly(delta: float) -> void:
	var step := minf(_steel.sword_speed * delta, _steel.reach - _travelled)
	var from := _sword.global_position
	var wall := SteelShard.world_ray(user, from, from + _direction * step, CombatQuery.collect_rids(user))
	var to := wall.position as Vector3 if not wall.is_empty() else from + _direction * step
	for target in SteelMoves.enemies_near(user, (from + to) * 0.5, _steel.sword_hit_radius + from.distance_to(to) * 0.5):
		if (target.global_position + Vector3.UP - _origin).dot(_direction) < 0.0:
			continue   # right behind him as he throws
		# A puppet's hits are dropped (its owner reports them), but its sword stops there all the same.
		if DamageService.apply_ability_hit(target, _steel.sword_damage, user, _direction, _steel, _steel.steel_color) or _movement.net_puppet:
			Vfx.burst(target.global_position + Vector3.UP, _steel.steel_color, 16, 6.0, 0.06, 0.3, 0.0, _direction, 60.0)
			_sword.global_position = target.global_position + Vector3.UP
			_start_drop()
			return
	if not wall.is_empty():
		_stick(to, wall.normal as Vector3)
		return
	_travelled += step
	_spin += delta * SPIN_RATE
	_place(to, _direction.rotated(_spin_axis(), -_spin))
	if _travelled >= _steel.reach - 0.01:
		_start_drop()

## Hit someone, or out of range: falls point-down to the ground below.
func _start_drop() -> void:
	state = State.DROPPING
	_left = MAX_DROP_SECONDS
	_place(_sword.global_position, Vector3.DOWN)

func _drop(delta: float) -> void:
	var from := _sword.global_position
	var to := from + Vector3.DOWN * DROP_SPEED * delta
	var ground := SteelShard.world_ray(user, from, to, CombatQuery.collect_rids(user))
	if not ground.is_empty():
		_stick(ground.position as Vector3, ground.normal as Vector3)
	elif _left <= 0.0:
		_start_return()   # nothing below (off the map)
	else:
		_sword.global_position = to

func _stick(at: Vector3, normal: Vector3) -> void:
	state = State.STUCK
	_left = _steel.sword_stuck_seconds
	var into := (-normal).lerp(_direction, 0.3).normalized()
	_place(at - into * STUCK_LENGTH, into)
	_pull_point = at + normal * 0.9
	var beacon := OmniLight3D.new()
	beacon.light_color = _steel.steel_color
	beacon.light_energy = 1.5
	beacon.omni_range = 3.0
	beacon.shadow_enabled = false
	_sword.add_child(beacon)
	Vfx.burst(at, _steel.steel_color, 14, 4.0, 0.05, 0.3, -6.0, normal, 60.0)
	Sound.play(&"metal_impact", at, -2.0, 0.1)
	if _pull_queued:
		_start_pull()

func _start_pull() -> void:
	_pull_queued = false
	if not _movement.net_puppet and (_movement.is_staggered() or _movement.is_frozen()):
		return
	var to := _pull_point - (user.global_position + Vector3.UP)
	state = State.PULLING
	_left = to.length() / _steel.travel_speed + 0.1
	SteelMoves.streak(user.global_position + Vector3.UP * HAND_HEIGHT, _sword.global_position, _steel.steel_color, 0.3)
	Sound.play(&"blade_ring", user.global_position + Vector3.UP, -2.0, 0.1)
	if not _movement.net_puppet and to.length() > GRAB_DISTANCE:
		_movement.face_direction(Vector3(to.x, 0.0, to.z), _left)
		_movement.request_zip(to, _steel.travel_speed, _left, _movement.base_speed * 1.5)

func _start_return() -> void:
	state = State.RETURNING

func _return(delta: float) -> void:
	var to := user.global_position + Vector3.UP * HAND_HEIGHT - _sword.global_position
	var step := RETURN_SPEED * delta
	if to.length() <= step + 0.3:
		Sound.play(&"blade_ring", user.global_position + Vector3.UP, -8.0, 0.15)
		_end()
		return
	_spin += delta * SPIN_RATE
	_place(_sword.global_position + to.normalized() * step, _direction.rotated(_spin_axis(), _spin))

## The sword's grip at `at`, its blade (+Y) along `blade`.
func _place(at: Vector3, blade: Vector3) -> void:
	var y := blade.normalized()
	var z := y.cross(Vector3.UP if absf(y.y) < 0.95 else _spin_axis().cross(Vector3.UP)).normalized()
	_sword.global_transform = Transform3D(Basis(y.cross(z), y, z), at)

## End over end, along the throw.
func _spin_axis() -> Vector3:
	var axis := _direction.cross(Vector3.UP)
	return axis.normalized() if axis.length_squared() > 0.001 else Vector3.RIGHT

func _end() -> void:
	if _steel == null:
		return
	_steel = null
	var controller := SteelMoves.controller_of(user) if is_instance_valid(user) else null
	if controller != null and controller.ability_started.is_connected(_on_ability_started):
		controller.ability_started.disconnect(_on_ability_started)
	if is_instance_valid(_sword):
		_sword.queue_free()
	if is_instance_valid(_greatsword):
		_greatsword.set_thrown(false)
	finish()

func cancel() -> void:
	if _steel != null:
		_end()
	else:
		super.cancel()

## Steel left the match (or the arena reloaded) with the sword still out.
func _exit_tree() -> void:
	if is_instance_valid(_sword):
		_sword.queue_free()
