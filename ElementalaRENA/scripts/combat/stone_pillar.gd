class_name StonePillar
extends MovableStone
## Pillar Leap's stone column: rises under the caster, stands as terrain (and wall-run surface),
## can be smashed (StoneWall.smash) or moved with Stone Command once it has risen.

var _risen: bool = false
var _height: float = 3.2

func setup(height: float) -> void:
	_height = height

func mark_risen() -> void:
	_risen = true

func is_movable() -> bool:
	return _risen and is_inside_tree() and not is_queued_for_deletion()

## Sinks back into the ground from wherever it now stands, then frees itself.
func sink() -> void:
	_risen = false
	var tween := create_tween()
	tween.tween_property(self, "global_position", global_position - Vector3.UP * (_height + 0.2), 0.6).set_ease(Tween.EASE_IN)
	tween.tween_callback(queue_free)
