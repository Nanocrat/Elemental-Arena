class_name MomentumStrikeExecutor
extends AbilityExecutor
## Momentum strike (Steel, airborne left click): hold to wind up, release to lunge along the aim and
## slash everything in a sphere ahead. See MomentumStrikeDefinition.

var _strike: MomentumStrikeDefinition
var _movement: CharacterMovement
var _elapsed: float = 0.0
var _glow_left: float = 0.0
var _fired: bool = false
## Damage the last strike dealt per target before Momentum/armour (tests read it).
var last_damage: float = 0.0

func activate(_aim: AimContext) -> bool:
	_strike = definition as MomentumStrikeDefinition
	_movement = user as CharacterMovement
	if _strike == null or _movement == null:
		return false
	Sound.play(&"blade_ring", user.global_position + Vector3.UP, -8.0, 0.1)
	return true

func charge() -> float:
	return clampf(_elapsed / maxf(_strike.charge_seconds, 0.01), 0.0, 1.0) if _strike != null else 0.0

func _physics_process(delta: float) -> void:
	if _strike == null or _fired:
		return
	_elapsed += delta
	_glow_left -= delta
	if _glow_left <= 0.0:
		_glow_left = lerpf(0.15, 0.05, charge())
		var hand := user.global_position + Vector3.UP * 1.3 - user.global_transform.basis.z * 0.4
		Vfx.burst(hand, _strike.strike_color, 3 + int(charge() * 5), 1.5, 0.06, 0.2, 0.0)
	if _elapsed >= _strike.max_hold_seconds:
		release(null)

func release(aim: AimContext) -> void:
	if _strike == null or _fired:
		return
	_fired = true
	var direction := -user.global_transform.basis.z
	if aim != null and aim.direction.length_squared() > 0.01:
		direction = aim.direction.normalized()
	elif _movement.velocity.length_squared() > 1.0:
		direction = _movement.velocity.normalized()
	if not _movement.net_puppet:
		_movement.velocity += direction * _strike.lunge_speed
		_movement.face_direction(Vector3(direction.x, 0.0, direction.z), 0.3)
	var element := (user.get_node_or_null("AbilityController") as AbilityController).get_element() if user.get_node_or_null("AbilityController") != null else null
	var full_speed := element.momentum_full_speed if element != null else 24.0
	var speed := clampf(_movement.velocity.length() / maxf(full_speed, 0.1), 0.0, 1.0)
	last_damage = _strike.base_damage * (1.0 + charge()) * (1.0 + _strike.speed_bonus * speed)
	var center := user.global_position + Vector3.UP + direction * _strike.strike_reach
	SteelMoves.streak(user.global_position + Vector3.UP, center + direction * _strike.strike_radius, _strike.strike_color, 0.25)
	Vfx.burst(center, _strike.strike_color, 18, 6.0, 0.07, 0.3, 0.0, direction, 70.0)
	Sound.play(&"metal_impact", center, -2.0, 0.1)
	for enemy in SteelMoves.enemies_near(user, center, _strike.strike_radius):
		DamageService.apply_ability_hit(enemy, last_damage, user, direction, _strike, _strike.strike_color, 1.0 + charge() * 0.5)
	finish()

func cancel() -> void:
	_strike = null
	super.cancel()
