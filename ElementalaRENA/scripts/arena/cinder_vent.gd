class_name CinderVent
extends Node3D
## A steam vent. It hisses, then blasts whoever stands on it up to terrace height: a way up, with no damage.
## Fire can light it: a column of flame for a few seconds, which Air bends over to reach further.
## The host keeps the rhythm; each fighter is thrown by whoever drives their movement.

const EVERY: float = 8.0
const HISS_SECONDS: float = 1.0
const BLAST_SECONDS: float = 0.35
const RADIUS: float = 1.6
const LIFT: float = 16.0
const FLAME_SECONDS: float = 3.0
const FLAME_HEIGHT: float = 5.0
const FLAME_REACH: float = 6.5
const FLAME_RADIUS: float = 1.4
const FLAME_TICK: float = 0.5
const FLAME_DAMAGE: float = 5.0
const STEAM: Color = Color(0.88, 0.9, 0.96)
const FLAME: Color = Color(1.0, 0.45, 0.12)

enum Stage { CALM, HISS, BLAST }

var stage: Stage = Stage.CALM
var steam: GPUParticles3D

var _clock: float = 0.0
var _thrown: Dictionary = {}
var _flame_left: float = 0.0
var _flame_tick: float = 0.0
var _bend: Vector3 = Vector3.ZERO
var _lighter: CharacterMovement
var _zones: Array[ValleyHazard] = []
var _light: OmniLight3D

## `offset` seconds into its rhythm, so the vents don't all go at once.
func setup(at: Vector3, offset: float) -> void:
	global_position = at
	_clock = offset
	steam = VerdantArt.emitter(26, 0.7, Vector3(0.4, 0.1, 0.4), Vector3(0.0, 9.0, 0.0), Color(STEAM, 0.5), 1.0)
	steam.preprocess = 0.0
	steam.emitting = false
	add_child(steam)
	_light = OmniLight3D.new()
	_light.light_color = FLAME
	_light.omni_range = 9.0
	_light.light_energy = 0.0
	_light.position.y = 2.0
	add_child(_light)

func is_lit() -> bool:
	return _flame_left > 0.0

## Hisses now instead of waiting (host or offline only).
func set_off() -> void:
	if stage == Stage.CALM and multiplayer.is_server():
		_hiss.rpc()

@rpc("authority", "call_local", "reliable")
func _hiss() -> void:
	stage = Stage.HISS
	_clock = 0.0
	_thrown.clear()
	Sound.play(&"geyser", global_position, -14.0, 0.1)
	Vfx.burst(global_position + Vector3.UP * 0.3, STEAM, 12, 2.5, 0.2, 0.8, 0.0, Vector3.UP, 40.0, false, &"air")

func _physics_process(delta: float) -> void:
	_clock += delta
	match stage:
		Stage.CALM:
			if _clock >= EVERY:
				_clock = 0.0
				set_off()
		Stage.HISS:
			if _clock >= HISS_SECONDS:
				stage = Stage.BLAST
				_clock = 0.0
				steam.emitting = true
				Sound.play(&"geyser", global_position, -2.0, 0.1)
				Vfx.ring(global_position, RADIUS, STEAM, 0.3, 0.2, &"air")
		Stage.BLAST:
			_throw()
			if _clock >= BLAST_SECONDS:
				stage = Stage.CALM
				_clock = 0.0
				steam.emitting = false
	if _flame_left > 0.0:
		_burn(delta)
	_light.light_energy = move_toward(_light.light_energy, 3.0 if is_lit() else 0.0, delta * 12.0)

func _throw() -> void:
	for node in get_tree().get_nodes_in_group(&"fighters"):
		var fighter := node as CharacterMovement
		if fighter == null or fighter.net_puppet or _thrown.has(fighter.get_instance_id()):
			continue
		var offset := fighter.global_position - global_position
		if Vector2(offset.x, offset.z).length() > RADIUS or offset.y < -0.5 or offset.y > 1.5:
			continue
		_thrown[fighter.get_instance_id()] = true
		fighter.launch(Vector3(fighter.velocity.x, LIFT, fighter.velocity.z))
		fighter.refund_air_jump()

# --- Flame -------------------------------------------------------------------------------

@rpc("authority", "call_local", "reliable")
func light(lighter: NodePath) -> void:
	_lighter = get_node_or_null(lighter) as CharacterMovement
	_flame_left = FLAME_SECONDS
	_flame_tick = 0.0
	_bend = Vector3.ZERO
	_mark()
	Sound.play(&"fire_burst", global_position, 2.0)

@rpc("authority", "call_local", "reliable")
func bend(wind: Vector3) -> void:
	_bend = wind
	_flame_tick = 0.0
	_mark()
	Sound.play(&"wind_gust", global_position, 0.0)

## The far end of the flame.
func flame_tip() -> Vector3:
	if _bend.is_zero_approx():
		return global_position + Vector3.UP * FLAME_HEIGHT
	return global_position + _bend * FLAME_REACH + Vector3.UP * 1.4

func _mark() -> void:
	_unmark()
	for t: float in ([0.0] if _bend.is_zero_approx() else [0.0, 0.5, 1.0]):
		var zone := ValleyHazard.make(self, global_position.lerp(flame_tip(), t), FLAME_RADIUS + 0.6)
		zone.user = _lighter
		_zones.append(zone)

func _unmark() -> void:
	for zone in _zones:
		zone.queue_free()
	_zones.clear()

func _burn(delta: float) -> void:
	_flame_left -= delta
	_flame_tick -= delta
	if _flame_left <= 0.0:
		_unmark()
		return
	if _flame_tick > 0.0:
		return
	_flame_tick = FLAME_TICK
	var tip := flame_tip()
	var way := tip - global_position
	var up := way.normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	var length := way.length()
	VfxSpawner.play(VfxSpawner.load_recipe("fire/column"),
		Transform3D(Basis(side * FLAME_RADIUS, up * length, side.cross(up) * FLAME_RADIUS), global_position))
	Sound.play(&"fire_burst", global_position, -8.0, 0.2)
	for node in get_tree().get_nodes_in_group(&"fighters"):
		var fighter := node as CharacterMovement
		if fighter == null or fighter == _lighter or not DamageService.can_damage(_lighter, HealthComponent.find_on(fighter)):
			continue
		var middle := fighter.global_position + Vector3.UP * 0.9
		if Geometry3D.get_closest_point_to_segment(middle, global_position, tip).distance_to(middle) < FLAME_RADIUS + 0.4:
			ValleyHazard.strike(fighter, FLAME_DAMAGE, self, Vector3.ZERO, 0.0, 0.0, 0.1, FLAME)
