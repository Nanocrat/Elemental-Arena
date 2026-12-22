class_name SpectatorCamera
extends Camera3D
## Team modes: once you're knocked out and a teammate fights on, the view follows a living
## teammate from behind and above. When they fall it moves to the next one standing.
## Created and made current by ArenaMatch; frees itself with the round.

const HEIGHT: float = 4.5
const DISTANCE: float = 7.5
const SHARPNESS: float = 4.0

var _candidates: Array[Node3D] = []
var _target: Node3D

## Followable fighters, best first.
func setup(candidates: Array[Node3D]) -> void:
	_candidates = candidates
	_target = _next_target()
	if _target != null:
		global_position = PlayerAnimationController.smooth_position_of(_target) + Vector3(0.0, HEIGHT, DISTANCE)
		look_at(PlayerAnimationController.smooth_position_of(_target) + Vector3.UP, Vector3.UP)

func get_target() -> Node3D:
	return _target

func _process(delta: float) -> void:
	if _target == null or not _alive(_target):
		_target = _next_target()
		if _target == null:
			return
	var behind := _target.global_transform.basis.z
	behind.y = 0.0
	behind = behind.normalized() if behind.length_squared() > 0.01 else Vector3.BACK
	var goal := PlayerAnimationController.smooth_position_of(_target) + behind * DISTANCE + Vector3.UP * HEIGHT
	global_position = global_position.lerp(goal, minf(SHARPNESS * delta, 1.0))
	look_at(PlayerAnimationController.smooth_position_of(_target) + Vector3.UP * 1.2, Vector3.UP)

func _next_target() -> Node3D:
	for candidate in _candidates:
		if is_instance_valid(candidate) and _alive(candidate):
			return candidate
	return null

func _alive(fighter: Node3D) -> bool:
	var health := HealthComponent.find_on(fighter)
	return health != null and health.is_alive()
