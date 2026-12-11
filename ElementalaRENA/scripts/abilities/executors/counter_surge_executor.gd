class_name CounterSurgeExecutor
extends AbilityExecutor
## Counter Surge: a brief crackling guard. A hit that lands during it is cancelled; you blink
## behind the attacker and zap them (stun + Static). Whiff it and you're just exposed.
## DamageService checks the "counter" meta and calls trigger() on whichever machine resolves
## the hit; online the teleport is then carried out by the fighter's owner.

const COUNTER_META: StringName = &"counter"

var _bolt: LightningDefinition
var _left: float = 0.0
## The drawn crackling hexagon shown for the counter window.
var _guard: FlipbookFx
var _triggered: bool = false

func activate(_aim: AimContext) -> bool:
	_bolt = definition as LightningDefinition
	if _bolt == null or user == null:
		return false
	_left = _bolt.counter_window
	user.set_meta(COUNTER_META, self)
	_guard = FlipbookFx.play(&"counter_guard", Vector3.UP * 1.0, 2.4, user)
	var movement := user as CharacterMovement
	if movement != null:
		movement.speed_multiplier = 0.3
	Sound.play(&"zap", user.global_position + Vector3.UP, -4.0)
	return true

func _physics_process(delta: float) -> void:
	if _bolt == null:
		return
	_left -= delta
	if randf() < 0.4:
		var center := user.global_position + Vector3.UP * randf_range(0.5, 1.6)
		LightningArc.strike(center, center + Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)).normalized() * 0.8, _bolt.bolt_color, 0.06, 0.02)
	if _left <= 0.0:
		_end()

## Called when a hit lands during the window (the hit itself has already been cancelled).
func trigger(attacker: Node3D) -> void:
	if _bolt == null or _triggered or attacker == null or not is_instance_valid(attacker):
		return
	_triggered = true
	var movement := user as CharacterMovement
	if movement != null and movement.net_puppet:
		# Online: the owner moves their own fighter.
		var sync := user.get_node_or_null("NetSync")
		if sync != null:
			sync.call("request_counter", attacker)
		_end()
		return
	perform(attacker)

func perform(attacker: Node3D) -> void:
	var bolt := _bolt if _bolt != null else definition as LightningDefinition
	var movement := user as CharacterMovement
	var behind := -attacker.global_transform.basis.z
	behind.y = 0.0
	behind = behind.normalized() if behind.length_squared() > 0.01 else Vector3.FORWARD
	var start := user.global_position
	var spot := attacker.global_position - behind * 1.6
	var ground := CombatQuery.ground_below(user, spot + Vector3.UP * 2.0, user, 4.0, 8.0, 0.3)
	if not ground.is_empty():
		spot.y = (ground.position as Vector3).y + 0.05
	if movement != null:
		movement.end_movement_ability()
		movement.global_position = spot
		movement.velocity = Vector3.ZERO
		var face := attacker.global_position - spot
		face.y = 0.0
		movement.face_direction(face, 0.4)
		movement.rotation.y = atan2(-face.x, -face.z)
	LightningArc.strike(start + Vector3.UP, spot + Vector3.UP, bolt.bolt_color, 0.25, 0.08)
	LightningArc.strike(spot + Vector3.UP * 1.2, attacker.global_position + Vector3.UP, Color.WHITE, 0.25, 0.06)
	DamageService.apply_ability_hit(attacker, bolt.counter_damage, user, attacker.global_position - spot, bolt, bolt.bolt_color, 1.5)
	Vfx.flash_light(spot + Vector3.UP, bolt.bolt_color, 7.0, 8.0, 0.2)
	FlipbookFx.play(&"counter_cross", attacker.global_position + Vector3.UP, 2.6)
	Sound.play(&"thunder", spot, 0.0)
	var rig := user.get_node_or_null("VisualRig") as PlayerAnimationController
	if rig != null:
		rig.play_action(&"bend/bolt_throw", 1.6, true)
	var feel := get_tree().root.get_node_or_null(^"GameFeel")
	if feel != null:
		feel.call("shake", 0.4, spot)
	_end()

func _end() -> void:
	if user != null and user.has_meta(COUNTER_META) and user.get_meta(COUNTER_META) == self:
		user.remove_meta(COUNTER_META)
	var movement := user as CharacterMovement
	if movement != null:
		movement.speed_multiplier = 1.0
	if is_instance_valid(_guard):
		_guard.stop()
	_bolt = null
	finish()

func cancel() -> void:
	if _bolt != null:
		_end()
	else:
		super.cancel()
