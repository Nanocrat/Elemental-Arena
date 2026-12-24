class_name ReturnShotExecutor
extends AbilityExecutor
## Throws a caught shot back (D88): it leaves the hand on the strike frame in the thrower's own element,
## homing on whoever sent it, with the damage it was caught with (Duelist.take_energy). It can be caught
## and returned again, a little harder every time.

const TURN_DEGREES: float = 260.0

var _left: float = 0.0
var _aim: AimContext
var _energy: float = 0.0
var _at: Node3D

func activate(aim: AimContext) -> bool:
	if aim == null or definition == null or definition.projectile_scene == null:
		return false
	_aim = aim
	_left = maxf(definition.impact_delay(), 0.0)
	var duel := Duelist.of(user)
	_energy = definition.projectile_damage
	if duel != null and not duel.fighter.net_puppet:
		_at = duel.held_from
		_energy = maxf(duel.take_energy(), Duelist.RETURN_MIN_DAMAGE)
	if not is_instance_valid(_at):
		_at = CombatQuery.nearest_visible_enemy(user, 40.0)
	var movement := user as CharacterMovement
	if movement != null and is_instance_valid(_at):
		movement.face_direction(_at.global_position - user.global_position, 0.4)
	return true

func is_winding_up() -> bool:
	return _left > 0.0

func _physics_process(delta: float) -> void:
	_left -= delta
	if _left > 0.0:
		return
	var from := VfxSockets.position_of(user, definition.spawn_socket if definition.spawn_socket != &"" else &"hand_r")
	var direction := _aim.direction
	if is_instance_valid(_at):
		direction = _at.global_position + Vector3.UP - from
	elif _aim.has_target_position:
		direction = _aim.target_position - from
	direction = direction.normalized() if not direction.is_zero_approx() else -user.global_basis.z
	var shot := definition.projectile_scene.instantiate() as ElementalProjectile
	shot.scale = Vector3.ONE * definition.projectile_scale
	shot.configure(user, _energy, definition.projectile_lifetime, direction * definition.projectile_speed, Vector3.ZERO, definition.impact_color)
	shot.configure_reaction(definition)
	get_tree().current_scene.add_child(shot)
	shot.global_position = from + direction * 0.5
	if is_instance_valid(_at):
		shot.home_on(_at, TURN_DEGREES)
	DuelFx.return_leaves(user, from, direction)
	finish()
