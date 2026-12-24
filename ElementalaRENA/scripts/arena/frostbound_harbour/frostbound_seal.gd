class_name FrostboundSeal
extends Node3D
## A seal hauled out beside its breathing hole. When a fighter comes near it hitches itself over the edge and is gone;
## later, once it is quiet, it comes up again. Cosmetic, so every online peer has its own.

enum Mode { BASKING, FLEEING, UNDER, RISING }

const FRIGHT: float = 7.5
const QUIET: float = 12.0
const FLEE_SECONDS: float = 1.15
const RISE_SECONDS: float = 2.6

var mode: Mode = Mode.BASKING

var _bed: Vector3
var _hole: Vector3
var _body: MeshInstance3D
var _clock: float = 0.0
var _under_for: float = 0.0
var _stride: float = 0.0

func setup(body: MeshInstance3D, bed: Vector3, hole: Vector3) -> void:
	_body = body
	_bed = bed
	_hole = hole
	_place(0.0)

func _process(delta: float) -> void:
	_clock += delta
	match mode:
		Mode.FLEEING:
			_place(minf(_clock / FLEE_SECONDS, 1.0))
			_hitch(delta * 15.0, 1.0)
			if _clock >= FLEE_SECONDS:
				_enter(Mode.UNDER)
				_under_for = randf_range(12.0, 24.0)
				_body.visible = false
				ValleyHazard.splash(self, _hole, 0.7)
				Sound.play(&"water_splash", _hole, -8.0, 0.15)
		Mode.RISING:
			var t := minf(_clock / RISE_SECONDS, 1.0)
			_place(1.0 - smoothstep(0.0, 1.0, t))
			_hitch(delta * 6.5, sin(t * PI))
			if t >= 1.0:
				_enter(Mode.BASKING)

## Told how near the nearest fighter is, a few times a second.
func watch(nearest: float) -> void:
	if mode == Mode.BASKING and nearest < FRIGHT:
		_enter(Mode.FLEEING)
		Sound.play(&"frostbound_seal", global_position, -5.0, 0.08)
	elif mode == Mode.UNDER and _clock > _under_for and nearest > QUIET:
		_body.visible = true
		_enter(Mode.RISING)

func _enter(next: Mode) -> void:
	mode = next
	_clock = 0.0

func _hitch(step: float, effort: float) -> void:
	_stride += step
	_body.set_instance_shader_parameter(&"stride", _stride)
	_body.set_instance_shader_parameter(&"effort", effort)

## 0 = on its bed, 1 = head first down the hole.
func _place(t: float) -> void:
	var way := (_hole - _bed).normalized()
	var dive := smoothstep(0.55, 1.0, t)
	global_position = _bed.lerp(_hole, t) + Vector3.DOWN * 1.1 * dive * dive
	basis = Basis.looking_at(way, Vector3.UP) * Basis(Vector3.RIGHT, -0.9 * dive)
