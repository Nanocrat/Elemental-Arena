class_name MoonPoolExecutor
extends SignatureExecutor
## Moon Pool (Water C, D89): a pool spreads where he presses his palm down. It mends him while he stands in it and leaves
## enemies in it Wet and slow. Pressed again, the whole pool turns to ice at once and throws up spikes: that freezes the Wet.

const TICK: float = 0.5
const FREEZE_DELAY: float = 0.22

var _swirl: Node3D
var _spot: Vector3
var _pool: VfxPlayer
var _tick: float = 0.0
var _freeze_in: float = -1.0
var _health: HealthComponent

func activate(aim: AimContext) -> bool:
	if not ready_up(aim) or not body.is_grounded():
		return false
	_spot = ground(body.global_position)
	_health = HealthComponent.find_on(body)
	_pool = VfxSpawner.play(VfxSpawner.load_recipe("water/geyser_bubbles"), Transform3D(Basis(), _spot), move.radius)
	VfxSpawner.play_at("water/ring", _spot, move.radius)
	GrassFire.extinguish_at(get_tree(), _spot, move.radius)
	return true

func can_recast() -> bool:
	return move != null and age > 0.4 and _freeze_in < 0.0

func follow_up() -> StringName:
	return &"recast" if can_recast() and not enemies(_spot, move.radius - 0.3).is_empty() else &""

func recast(_aim: AimContext) -> void:
	if not can_recast():
		return
	_freeze_in = FREEZE_DELAY
	if body.is_grounded():
		act(move.follow_animation, move.follow_animation_speed)
	Sound.play(&"ice_freeze", _spot, 0.0)

func _physics_process(delta: float) -> void:
	if move == null:
		return
	age += delta
	if _freeze_in >= 0.0:
		_freeze_in -= delta
		if _freeze_in < 0.0:
			_freeze()
		return
	_tick -= delta
	if _tick <= 0.0:
		_tick = TICK
		if _health != null and _health.is_alive() and _inside(body):
			var amount := move.heal_total * TICK / move.seconds
			if _health.current_health < _health.maximum_health:
				Vfx.damage_number(body.global_position + Vector3.UP * 2.0, amount, Color(0.5, 1.0, 0.6))
				if not is_instance_valid(_swirl):
					_swirl = FlipbookFx.play(&"heal_swirl", Vector3.UP, 2.2, body)
			_health.heal(amount)
		for target in enemies(_spot + Vector3.UP * 0.5, move.radius):
			if _inside(target):
				var status := StatusEffects.for_target(target)
				status.apply_wet(4.0)
				status.apply_slow(move.enemy_slow, TICK + 0.1)
		if is_instance_valid(_swirl) and (_health == null or _health.current_health >= _health.maximum_health or not _inside(body)):
			_swirl.queue_free()
	if age >= move.seconds:
		_end()

func _inside(who: Node3D) -> bool:
	return flat(who.global_position - _spot).length() <= move.radius and absf(who.global_position.y - _spot.y) < 1.2

func _freeze() -> void:
	VfxSpawner.play_at("ice/patch", _spot, move.radius)
	VfxSpawner.play_at("water/ice_burst", _spot + Vector3.UP * 0.4, move.radius * 1.3)
	for ring in range(2):
		for index in range(4 + ring * 4):
			var angle := TAU * index / (4 + ring * 4) + ring * 0.4
			var at := _spot + Vector3(cos(angle), 0.0, sin(angle)) * move.radius * (0.4 + ring * 0.42)
			VfxSpawner.play_at("ice/spray", at, 1.1, Vector3(cos(angle) * 0.35, 1.0, sin(angle) * 0.35))
	Sound.play(&"ice_shatter", _spot + Vector3.UP, 1.0)
	for target in enemies(_spot + Vector3.UP * 0.8, move.radius + 0.4):
		if target.global_position.y - _spot.y < 2.2:
			strike(target, move.follow_damage, target.global_position - _spot, 1.4)
	_end()

func _end() -> void:
	move = null
	if is_instance_valid(_swirl):
		_swirl.queue_free()
	if is_instance_valid(_pool):
		_pool.stop(0.3)
	finish()

func cancel() -> void:
	if move != null:
		_end()
	else:
		super.cancel()

func _exit_tree() -> void:
	if is_instance_valid(_swirl):
		_swirl.queue_free()
	if is_instance_valid(_pool):
		_pool.stop(0.1)
