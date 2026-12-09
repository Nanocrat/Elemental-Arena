extends Node
## Game time in milliseconds (autoload `GameClock`). Unlike `Time.get_ticks_msec()` it follows
## `Engine.time_scale` (hit-stop, slow motion, Training speed), stops while the game is paused
## and stays correct when frames are stepped with `--fixed-fps` (the pacing simulation).
## Use it for gameplay timers (status effects, Fade, AI timing); keep the wall clock for purely
## visual pulses and sound throttling.

var _msec: float = 0.0

func _process(delta: float) -> void:
	_msec += delta * 1000.0

## Milliseconds of game time since the game started.
func now_msec() -> int:
	return int(_msec)
