class_name ShadowStitchExecutor
extends SignatureExecutor
## Shadow Stitch (Shadow F, D89): a needle that sews the enemy's shadow to the floor. They can't get further than a few
## steps from it, and his blows on the shadow hurt them wherever they stand. Pressed again he pulls the thread: they are
## dragged onto the stitch, and all their Dread is spent as damage.

const NEEDLE_RADIUS: float = 0.75
const CUT: float = 0.5
const CUT_REACH: float = 2.6

var _target: Node3D
var _pin: Vector3
var _needle: VfxPlayer
var _tip: Vector3
var _way: Vector3
var _flown: float = 0.0
var _shade: VfxPlayer
var _thread: GroundStroke
var _held: float = 0.0
var _cut_in: float = -1.0
var _cut_damage: float = 0.0
var _wind: float = 0.0
var _abilities: AbilityController
var _aim_point: Vector3

func activate(aim: AimContext) -> bool:
	if not ready_up(aim):
		return false
	_wind = maxf(move.impact_delay(), 0.0)
	_aim_point = aim.target_position if aim.has_target_position else aim.origin + aim.direction * move.reach
	return true

func is_winding_up() -> bool:
	return _wind > 0.0

func is_stitched() -> bool:
	return _held > 0.0

func can_recast() -> bool:
	return move != null and is_stitched() and is_instance_valid(_target)

## An AI pulls once the Dread is worth it, or before the stitch gives.
func follow_up() -> StringName:
	if not can_recast():
		return &""
	return &"recast" if _held < 0.8 or StatusEffects.for_target(_target).dread_stacks >= 3 else &""

func recast(_aim: AimContext) -> void:
	if not can_recast():
		return
	act(move.follow_animation, move.follow_animation_speed, false)
	var to := flat(_pin - _target.global_position)
	var stacks := StatusEffects.for_target(_target).consume_dread()
	VfxSpawner.play_at("shadow/grasp", _pin, 1.4)
	Sound.play(&"shadow_whoosh", _pin, 2.0)
	# The further they had strained from it, the harder they come back.
	strike(_target, move.follow_damage + move.damage_step * stacks, to.normalized() * (0.4 + to.length() * 0.3), 1.5)
	_end()

func _physics_process(delta: float) -> void:
	if move == null:
		return
	age += delta
	if _wind > 0.0:
		_wind -= delta
		if _wind <= 0.0:
			_throw()
	elif not is_stitched():
		_fly(delta)
	else:
		_hold(delta)

func _throw() -> void:
	if body.is_staggered():
		_end()
		return
	_tip = VfxSockets.position_of(body, &"hand_r")
	_way = (_aim_point - _tip).normalized()
	_needle = VfxSpawner.play(VfxSpawner.load_recipe("shadow/blade"), Transform3D(Basis(), _tip), 0.8)
	if _needle != null:
		_needle.set_direction(_way)
	Sound.play(&"shadow_cast", _tip, -4.0, 0.15)

func _fly(delta: float) -> void:
	var to := _tip + _way * move.speed * delta
	for target in enemies((_tip + to) * 0.5, NEEDLE_RADIUS + _tip.distance_to(to) * 0.5):
		if refuses(target):
			strike(target, move.damage, _way)
			_end()
			return
		_stitch(target)
		return
	var wall := SteelShard.world_ray(body, _tip, to, CombatQuery.collect_rids(body))
	_flown += _tip.distance_to(to)
	_tip = to
	if is_instance_valid(_needle):
		_needle.global_position = _tip
	if not wall.is_empty() or _flown >= move.reach:
		ShadowFx.puff(_tip, 8)
		_end()

func _stitch(target: Node3D) -> void:
	_target = target
	_held = move.seconds
	_pin = ground(target.global_position) + Vector3.UP * 0.05
	if is_instance_valid(_needle):
		_needle.stop(0.05)
	strike(target, move.damage, _way)
	var prey := target as CharacterMovement
	if prey != null:
		prey.leash_to(_pin, move.radius, move.seconds)
	_shade = VfxSpawner.play(VfxSpawner.load_recipe("shadow/pool"), Transform3D(Basis(), _pin), 1.0)
	_thread = GroundStroke.make(&"ink", 0.22)
	VfxSpawner.play_at("shadow/sigil", _pin, 1.2)
	_abilities = SteelMoves.controller_of(body)
	if _abilities != null:
		_abilities.ability_started.connect(_on_ability)

func _hold(delta: float) -> void:
	_held -= delta
	if not is_instance_valid(_target) or _held <= 0.0 or not HealthComponent.find_on(_target).is_alive():
		_end()
		return
	var feet := _target.global_position + Vector3.UP * 0.05
	var taut := clampf(flat(feet - _pin).length() / move.radius, 0.0, 1.0)
	var middle := (_pin + feet) * 0.5 + flat(feet - _pin).cross(Vector3.UP) * 0.12 * (1.0 - taut) * sin(age * 9.0)
	if is_instance_valid(_thread):
		_thread.draw(PackedVector3Array([_pin, _pin.lerp(middle, 0.6), middle, middle.lerp(feet, 0.4), feet]), 1.0, lerpf(0.34, 0.16, taut))
	if _cut_in >= 0.0:
		_cut_in -= delta
		if _cut_in < 0.0 and flat(_pin - body.global_position).length() <= CUT_REACH:
			ShadowFx.ink_splash(_pin + Vector3.UP * 0.3, Vector3.UP, move.tint)
			VfxSpawner.play_at("shadow/splash", _target.global_position + Vector3.UP, 0.8, Vector3.UP)
			DamageService.apply_hit(_target, _cut_damage * CUT, body, Vector3.ZERO, 0.0, 0.0, 0.0, move.hit_color, 0.6)

## His blow, thrown at the shadow while its owner is out of reach.
func _on_ability(ability: AbilityDefinition) -> void:
	if not is_instance_valid(_target) or flat(_target.global_position - body.global_position).length() < 3.0:
		return
	if ability is MeleeAttackDefinition:
		_cut_damage = (ability as MeleeAttackDefinition).melee_damage
		_cut_in = maxf(ability.impact_delay(), 0.05)
	elif ability is TechniqueDefinition and ability.basic_attack:
		_cut_damage = 0.0
		for beat: Dictionary in (ability as TechniqueDefinition).beats:
			if beat.do == "hit":
				_cut_damage += float(beat.dmg)
				_cut_in = maxf(float(beat.t), 0.05)
	elif ability is DuelStrikeDefinition:
		var blow := ability as DuelStrikeDefinition
		_cut_damage = blow.hit_damage[blow.hit_damage.size() - 1]
		_cut_in = blow.hit_times[blow.hit_times.size() - 1]

func _end() -> void:
	move = null
	if is_instance_valid(_abilities) and _abilities.ability_started.is_connected(_on_ability):
		_abilities.ability_started.disconnect(_on_ability)
	if is_instance_valid(_target) and _target is CharacterMovement:
		(_target as CharacterMovement).release_leash()
	_clear()
	finish()

func _clear() -> void:
	if is_instance_valid(_needle):
		_needle.stop(0.2)
	if is_instance_valid(_shade):
		_shade.stop(0.2)
	if is_instance_valid(_thread):
		_thread.queue_free()

func cancel() -> void:
	if move != null:
		_end()
	else:
		super.cancel()

func _exit_tree() -> void:
	if move != null:
		_clear()
