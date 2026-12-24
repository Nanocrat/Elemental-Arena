class_name FrostboundAnchor
extends Node3D
## One of the great anchors hanging from the ship's cargo booms. Any hit sets it off: the chain groans, then it
## swings away from the striker and back, three passes low over the ice, and knocks down whoever it meets, once a
## pass, sparing the striker's side. Lightning charges it: it arcs at rivals who come near.
## The host decides and resolves the hits; every peer plays the same swing. The node hangs where the chain is hooked.

enum Stage { HANGING, GROANING, SWINGING, SETTLING }

const GROAN_SECONDS: float = 0.6
const PASS_SECONDS: float = 1.7
const PASSES: int = 3
const SETTLE_SECONDS: float = 2.6
const REST_SECONDS: float = 12.0
const ANGLE: float = deg_to_rad(40.0)
## Hook to the middle of the anchor.
const LENGTH: float = 7.0
const REACH: float = 1.35
const HALF_HEIGHT: float = 1.1
const DAMAGE: float = 14.0
const CHARGE_SECONDS: float = 4.0
const ARC_SECONDS: float = 0.6
const ARC_REACH: float = 4.0
const ARC_DAMAGE: float = 4.0
const IRON: Color = Color(0.75, 0.78, 0.86)
const SPARK: Color = Color(0.62, 0.6, 1.0)

var stage: Stage = Stage.HANGING
var charge_left: float = 0.0
## Seconds until it can be set off again.
var rest_left: float = 0.0

var _clock: float = 0.0
var _way: Vector3 = Vector3.RIGHT
var _angle: float = 0.0
var _pass: int = -1
var _met: Dictionary = {}
var _striker: CharacterMovement
var _charger: CharacterMovement
var _tick: float = 0.0
var _zone: ValleyHazard
var _parts: Array[Node3D] = []
var _homes: Array[Transform3D] = []
var _bodies: Array[StaticBody3D] = []
var _boom: Node3D
var _boom_home: Transform3D

## `blocks` are the greybox anchor and chain (their collision), `drawn` and `boom` the finished look or null.
func setup(hook: Vector3, blocks: Array[Node3D], drawn: Node3D, boom: Node3D) -> void:
	global_position = hook
	for part in blocks:
		part.reparent(self)
		_bodies.append(part.find_children("*", "StaticBody3D", true, false)[0] as StaticBody3D)
		_parts.append(part)
	if drawn != null:
		_parts.append(drawn)
		_boom = boom
		_boom_home = boom.global_transform
	for part in _parts:
		_homes.append(part.global_transform)
		Vfx.glide(part)
	add_to_group(&"structures")
	var health := HealthComponent.new()
	health.name = "HealthComponent"
	health.maximum_health = 1000.0
	add_child(health)
	health.damaged.connect(func(_amount: float, source: Node) -> void:
		health.reset_to_full.call_deferred()
		loosen(DamageService.find_movement(source)))

## The middle of the anchor now.
func swinging_at() -> Vector3:
	return global_position + (Vector3.DOWN * cos(_angle) + _way * sin(_angle)) * LENGTH

## Sets it swinging away from `striker` (host or offline only).
func loosen(striker: CharacterMovement) -> void:
	if stage != Stage.HANGING or rest_left > 0.0 or not multiplayer.is_server() or not is_physics_processing():
		return
	var way := Vector3.RIGHT
	if striker != null:
		way = global_position - striker.global_position
		way.y = 0.0
		way = way.normalized() if way.length() > 0.2 else -striker.global_basis.z
	_loosen.rpc(way, striker.get_path() if striker != null else NodePath())

@rpc("authority", "call_local", "reliable")
func _loosen(way: Vector3, striker: NodePath) -> void:
	stage = Stage.GROANING
	_clock = 0.0
	_pass = -1
	_way = way
	_striker = get_node_or_null(striker) as CharacterMovement if not striker.is_empty() else null
	_zone = ValleyHazard.make(self, global_position + Vector3.DOWN * LENGTH, LENGTH * sin(ANGLE) + REACH)
	_zone.user = _striker
	Sound.play(&"frostbound_chain_groan", swinging_at(), 3.0, 0.05)
	Sound.play(&"metal_impact", swinging_at(), -2.0, 0.1)
	Vfx.burst(swinging_at() + Vector3.UP, Color(0.85, 0.92, 1.0), 14, 3.0, 0.12, 0.7, -9.0, Vector3.DOWN, 70.0, false, &"ice")

## Lightning: anchor and chain hold a charge (host or offline only).
func charge(caster: CharacterMovement) -> void:
	if multiplayer.is_server() and is_physics_processing():
		_charge.rpc(caster.get_path())

@rpc("authority", "call_local", "reliable")
func _charge(caster: NodePath) -> void:
	charge_left = CHARGE_SECONDS
	_charger = get_node_or_null(caster) as CharacterMovement
	_tick = 0.3
	Sound.play(&"zap", swinging_at(), 1.0, 0.1)
	Vfx.flash_light(swinging_at(), SPARK, 4.0, 7.0, 0.3)

func _physics_process(delta: float) -> void:
	_clock += delta
	rest_left = maxf(rest_left - delta, 0.0)
	match stage:
		Stage.HANGING:
			_turn_to(0.0)
		Stage.GROANING:
			_turn_to(0.018 * sin(_clock * 42.0) - 0.05 * _clock / GROAN_SECONDS)
			if _clock >= GROAN_SECONDS:
				stage = Stage.SWINGING
				_clock = 0.0
				for body in _bodies:
					body.collision_layer = 0
		Stage.SWINGING:
			_turn_to(ANGLE * sin(PI * _clock / PASS_SECONDS))
			_sweep()
			if _clock >= PASS_SECONDS * PASSES:
				stage = Stage.SETTLING
				_clock = 0.0
				_zone.queue_free()
		Stage.SETTLING:
			var t := _clock / SETTLE_SECONDS
			_turn_to(-ANGLE * 0.45 * (1.0 - t) * (1.0 - t) * sin(PI * _clock / PASS_SECONDS * 1.05))
			if t >= 1.0 and _is_clear():
				_rest()
	if charge_left > 0.0:
		_spark(delta)

func _rest() -> void:
	stage = Stage.HANGING
	rest_left = REST_SECONDS
	_turn_to(0.0)
	for body in _bodies:
		body.collision_layer = 1 | HealthComponent.HURTBOX_MASK

func _is_clear() -> bool:
	var foot := global_position + Vector3.DOWN * LENGTH
	return get_tree().get_nodes_in_group(&"fighters").all(func(node: Node) -> bool:
		var offset := (node as Node3D).global_position - foot
		return Vector2(offset.x, offset.z).length() > 1.5 or offset.y > 1.5)

## Anchor and chain turn together about the hook; the boom gives a little.
func _turn_to(angle: float) -> void:
	if angle == _angle:
		return
	_angle = angle
	var turn := Transform3D(Basis(Vector3.DOWN.cross(_way).normalized(), angle), Vector3.ZERO)
	var about := Transform3D(Basis.IDENTITY, global_position) * turn * Transform3D(Basis.IDENTITY, -global_position)
	for i in _parts.size():
		_parts[i].global_transform = about * _homes[i]
	if _boom != null:
		_boom.global_transform = _boom_home * Transform3D(Basis(Vector3.UP, angle * 0.035), Vector3.ZERO)

func _sweep() -> void:
	var now := int(_clock / PASS_SECONDS)
	if now != _pass:
		_pass = now
		_met.clear()
		Sound.play(&"frostbound_anchor_swing", swinging_at(), 1.0, 0.06)
	var at := swinging_at()
	for fighter in _rivals(_striker):
		var offset := fighter.global_position + Vector3.UP * 0.9 - at
		if _met.has(fighter) or Vector2(offset.x, offset.z).length() > REACH or absf(offset.y) > HALF_HEIGHT + 0.8:
			continue
		_met[fighter] = true
		var push := _way * signf(cos(PI * _clock / PASS_SECONDS))
		ValleyHazard.strike(fighter, DAMAGE, self, push, 8.0, 3.5, 0.4, IRON, 1.0)
		Sound.play(&"metal_impact", at, 3.0, 0.1)
		ValleyHazard.shake(self, 0.4, at)

func _spark(delta: float) -> void:
	charge_left -= delta
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = ARC_SECONDS
	var at := swinging_at()
	LightningArc.strike(global_position + Vector3.DOWN, at, SPARK, 0.18, 0.09)
	LightningArc.strike(at, at + Vector3(randf_range(-1.5, 1.5), -1.6, randf_range(-1.5, 1.5)), SPARK, 0.14, 0.05)
	for fighter in _rivals(_charger):
		var chest := fighter.global_position + Vector3.UP
		if Vector2(chest.x - at.x, chest.z - at.z).length() < ARC_REACH and absf(chest.y - at.y) < 3.5:
			LightningArc.strike(at, chest, SPARK, 0.2, 0.09)
			Sound.play(&"zap", chest, -1.0, 0.15)
			ValleyHazard.strike(fighter, ARC_DAMAGE, self, Vector3.ZERO, 0.0, 0.0, 0.1, SPARK)

## The living fighters `side` may hurt; everyone when it is nobody's doing.
func _rivals(side: CharacterMovement) -> Array[CharacterMovement]:
	var found: Array[CharacterMovement] = []
	for node in get_tree().get_nodes_in_group(&"fighters"):
		var fighter := node as CharacterMovement
		var health := HealthComponent.find_on(fighter) if fighter != null and fighter != side else null
		if health != null and health.is_alive() and DamageService.can_damage(side, health):
			found.append(fighter)
	return found
