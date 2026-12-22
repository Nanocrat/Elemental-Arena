class_name ValleyBird
extends Node3D
## One valley swift: wanders a looping course over the bowl, beats its wings to climb and glides to
## sink, and leans into its turns. Cosmetic only.

const SPEED: float = 7.5

var _phase: float = 0.0
var _reach := Vector2.ZERO
var _rate := Vector3.ONE
var _height: float = 9.0
var _time: float = 0.0
var _bank: float = 0.0
var _gliding: bool = false
var _player: AnimationPlayer

func setup(scene: PackedScene, bird_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = bird_seed
	_phase = rng.randf() * TAU
	_reach = Vector2(rng.randf_range(15.0, 29.0), rng.randf_range(15.0, 29.0))
	_rate = Vector3(1.0, rng.randf_range(1.6, 2.4), rng.randf_range(0.75, 1.25))
	_height = rng.randf_range(8.5, 14.5)
	scale = Vector3.ONE * rng.randf_range(0.8, 1.0)
	_player = dress(self, scene)
	_player.play("Flap")
	_player.seek(rng.randf() * 0.5)
	_player.speed_scale = rng.randf_range(0.9, 1.15)

## Adds a bird model to `parent` in the game's toon look, clips looping. Returns its AnimationPlayer.
static func dress(parent: Node3D, scene: PackedScene) -> AnimationPlayer:
	var model := scene.instantiate() as Node3D
	parent.add_child(model)
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var material := ToonStyle.world(true, false, 0.06, null, true)
		material.next_pass = ToonStyle.outline(0.0012)
		(node as MeshInstance3D).set_surface_override_material(0, material)
	var player := model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	for clip in player.get_animation_list():
		player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	return player

## Where the bird is at its own time `t` (a lopsided loop that never quite repeats the same line).
func _course(t: float) -> Vector3:
	var a := t * SPEED / maxf(_reach.x, _reach.y) + _phase
	return Vector3(sin(a * _rate.x) * _reach.x + sin(a * 0.43) * 6.0, _height + sin(a * _rate.y) * 2.2, cos(a * _rate.z) * _reach.y)

func _process(delta: float) -> void:
	_time += delta
	var here := _course(_time)
	var ahead := _course(_time + 0.15)
	var further := _course(_time + 0.55)
	var way := ahead - here
	var next := further - ahead
	if way.length_squared() < 0.0001:
		return
	var turn := wrapf(atan2(-next.x, -next.z) - atan2(-way.x, -way.z), -PI, PI)
	_bank = lerpf(_bank, clampf(turn * 2.4, -0.95, 0.95), 1.0 - exp(-3.0 * delta))
	global_position = here
	var size := scale
	basis = Basis.looking_at(way.normalized(), Vector3.UP) * Basis(Vector3.BACK, _bank)
	scale = size
	# Glide while sinking, beat while climbing.
	var gliding := way.y < (0.0 if _gliding else -0.06)
	if gliding != _gliding:
		_gliding = gliding
		_player.play("Glide" if gliding else "Flap", 0.35)
