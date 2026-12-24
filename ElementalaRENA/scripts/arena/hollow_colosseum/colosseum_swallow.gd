class_name ColosseumSwallow
extends ValleyBird
## A swallow of the Hollow Colosseum: wheels inside the light under the opening, then climbs out through it
## and comes back down a while later. Stays inside the ring of chains, so it never crosses one. Cosmetic only.

const ROUND_SECONDS: float = 34.0
## Where in its round it leaves (0-1), and how long it is gone for.
const LEAVES_AT: float = 0.62

var _way_round: float = 1.0
var _offset: float = 0.0

func setup(scene: PackedScene, bird_seed: int) -> void:
	super.setup(scene, bird_seed)
	scale = Vector3.ONE * 0.52
	_way_round = 1.0 if bird_seed % 2 == 0 else -1.0
	_offset = float(bird_seed % 7) / 7.0 * ROUND_SECONDS

func _course(t: float) -> Vector3:
	var u := fposmod(t + _offset, ROUND_SECONDS) / ROUND_SECONDS
	# Up through the opening and down again, smooth at both ends.
	var climb := smoothstep(LEAVES_AT, 0.80, u) * (1.0 - smoothstep(0.84, 1.0, u))
	var height := 15.5 + 3.2 * sin(t * 0.52 + _phase) + 1.4 * sin(t * 0.83 + _phase * 2.0)
	height = lerpf(height, 46.0, climb)
	var radius := lerpf(8.6 + 2.0 * sin(t * 0.37 + _phase), 5.0, smoothstep(0.0, 0.35, climb))
	var a := _way_round * t * 0.82 + _phase
	return Vector3(cos(a) * radius, height, sin(a) * radius)
