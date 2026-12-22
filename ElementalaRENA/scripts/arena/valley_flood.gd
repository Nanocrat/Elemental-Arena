class_name ValleyFlood
extends Node3D
## The Verdant Valley's flash flood. Every so often the waterfall roars and the river darkens (WARNING);
## then a wave runs down the river and carries off anyone standing in it. Water benders ride it unhurt.
## It smashes ice crossings and washes a new log in when the old one was broken.
## The host decides when; every peer runs the same wave from that moment. Hits resolve on the host, and
## each fighter is carried by whoever drives their movement (as LavaZone does).

enum Stage { CALM, WARNING, SURGE }

const FIRST_AFTER: float = 28.0
const CALM_SECONDS: Vector2 = Vector2(38.0, 52.0)
const WARNING_SECONDS: float = 2.6
const SPEED: float = 15.0
## How long the swollen water behind the front is, and how fast it carries a fighter.
const WAVE_LENGTH: float = 11.0
const CARRY_SPEED: float = 9.0
const RIDE_SPEED: float = 13.5
## The wave lifts fighters this far above the calm surface: over the stepping stones, not over the log.
const LIFT: float = 0.75
const LIFT_SPEED: float = 4.5
const DAMAGE: float = 10.0
## Feet higher than this above the calm surface are clear of the wave (the log's deck is).
const REACH: float = 1.1
const COLOUR: Color = Color(0.62, 0.9, 0.96)

var river: RiverZone
var fallen_log: ValleyLog
var water: ShaderMaterial
var fall: ShaderMaterial
var spray: GPUParticles3D
var stage: Stage = Stage.CALM

var _clock: float = 0.0
var _calm_for: float = FIRST_AFTER
var _length: float = 0.0
var _swept: Dictionary = {}
var _zones: Array[ValleyHazard] = []
var _gloom: float = 0.0
var _next_splash: float = 0.0

func _ready() -> void:
	add_to_group(&"terrain_hazards")
	_length = river.length()
	if spray != null:
		Vfx.glide(spray)

## Metres the wave has run down the river (-1 when there is none).
func front() -> float:
	return _clock * SPEED if stage == Stage.SURGE else -1.0

func contains(point: Vector3) -> bool:
	return stage != Stage.CALM and river.contains(point) and point.y < river.surface_height + REACH

## For the AI ("terrain_hazards" contract): don't wade across while the river is rising.
func crosses(from: Vector3, to: Vector3) -> bool:
	if stage == Stage.CALM:
		return false
	for i in range(13):
		if contains(from.lerp(to, i / 12.0)):
			return true
	return false

## Starts the warning on every peer (host or offline only).
func begin() -> void:
	if stage == Stage.CALM and multiplayer.is_server():
		_warn.rpc()

@rpc("authority", "call_local", "reliable")
func _warn() -> void:
	stage = Stage.WARNING
	_clock = 0.0
	_swept.clear()
	for along in range(0, int(_length), 5):
		_zones.append(ValleyHazard.make(self, river.point_at(along), river.half_width + 0.4))
	Sound.play(&"earth_rumble", null, -3.0, 0.0)
	Sound.play(&"flood_roar", null, -7.0, 0.0)
	ValleyHazard.shake(self, 0.35, river.point_at(0.0))

func _physics_process(delta: float) -> void:
	_clock += delta
	match stage:
		Stage.CALM:
			if _clock >= _calm_for:
				begin()
		Stage.WARNING:
			if _clock >= WARNING_SECONDS:
				_clock = 0.0
				stage = Stage.SURGE
				Sound.play(&"geyser", river.point_at(0.0), 4.0, 0.0)
				if fallen_log != null:
					fallen_log.wash_in()
		Stage.SURGE:
			_sweep()
			_splash(delta)
			if spray != null:
				spray.global_position = river.point_at(front()) + Vector3.UP * 0.7
			if front() - WAVE_LENGTH > _length:
				_calm_down()
	if spray != null:
		spray.emitting = stage == Stage.SURGE and front() < _length

## White water thrown up where the wave runs over the stepping stones, the banks and itself.
func _splash(delta: float) -> void:
	_next_splash -= delta
	if _next_splash > 0.0 or spray == null or front() > _length:
		return
	_next_splash = 0.16
	var side := -1.0 if randf() < 0.5 else 1.0
	var across := river.flow_at(front()).cross(Vector3.UP) * side * randf_range(2.2, 3.4)
	ValleyHazard.splash(self, river.point_at(front() - 0.6) + across + Vector3.UP * 0.4, randf_range(0.9, 1.5))

func _calm_down() -> void:
	stage = Stage.CALM
	_clock = 0.0
	_calm_for = randf_range(CALM_SECONDS.x, CALM_SECONDS.y)
	for zone in _zones:
		zone.queue_free()
	_zones.clear()

func _sweep() -> void:
	for node in get_tree().get_nodes_in_group(&"fighters"):
		var body := node as CharacterMovement
		if body == null or not contains(body.global_position):
			continue
		var along := river.locate(body.global_position).x
		if along > front() + 0.6 or along < front() - WAVE_LENGTH:
			continue
		var flow := river.flow_at(along)
		var rides := ValleyHazard.element_of(body) == &"water"
		if not _swept.has(body.get_instance_id()):
			_swept[body.get_instance_id()] = true
			ValleyHazard.splash(self, Vector3(body.global_position.x, river.surface_height + 0.6, body.global_position.z), 2.2)
			Sound.play(&"water_splash", body.global_position, 2.0)
			if not rides:
				ValleyHazard.strike(body, DAMAGE, self, flow, CARRY_SPEED, 2.5, 0.5, COLOUR)
		if not body.net_puppet:
			var speed := RIDE_SPEED if rides else CARRY_SPEED
			body.velocity.x = flow.x * speed
			body.velocity.z = flow.z * speed
			if body.global_position.y < river.surface_height + LIFT:
				body.velocity.y = maxf(body.velocity.y, LIFT_SPEED)

func _process(delta: float) -> void:
	if water == null:
		return
	_gloom = move_toward(_gloom, 0.0 if stage == Stage.CALM else 1.0, delta * 0.7)
	water.set_shader_parameter("gloom", _gloom)
	water.set_shader_parameter("surge_front", front())
	if fall != null:
		fall.set_shader_parameter("roar", _gloom)
