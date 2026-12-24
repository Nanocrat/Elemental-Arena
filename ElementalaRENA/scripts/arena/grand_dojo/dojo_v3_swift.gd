class_name DojoV3Swift
extends ValleyBird
## A swift circling high over the Grand Dojo's garden and overlook.

const OVER: Vector3 = Vector3(0.0, 13.0, 62.0)

func _course(t: float) -> Vector3:
	return super(t) + OVER
