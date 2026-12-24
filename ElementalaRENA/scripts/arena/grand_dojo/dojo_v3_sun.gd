class_name DojoV3Sun
extends DirectionalLight3D
## The Grand Dojo's sun: drifts from morning to late afternoon and back, always on the side of the high east
## windows, so their light crosses the fighting floor during a round. Light only; peers needn't agree on it.

const DAY_SECONDS: float = 300.0
## Compass angle (0 = south, 90 = east) at each end, and height in degrees: morning, midday, late.
const AZIMUTH: Vector2 = Vector2(78.0, 36.0)
const ELEVATION: Vector3 = Vector3(33.0, 43.0, 32.0)
const MORNING: Color = Color(1.0, 0.82, 0.58)
const MIDDAY: Color = Color(1.0, 0.90, 0.74)
const LATE: Color = Color(1.0, 0.76, 0.48)

## 0 = morning, 1 = late; runs there and back.
@export_range(0.0, 1.0) var hour: float = 0.2
var _clock: float = 0.0

func _ready() -> void:
	set_hour(hour)
	_clock = hour * DAY_SECONDS

func _process(delta: float) -> void:
	_clock += delta
	set_hour(pingpong(_clock / DAY_SECONDS, 1.0))

func set_hour(value: float) -> void:
	hour = value
	var noon := 1.0 - absf(hour * 2.0 - 1.0)
	var azimuth := deg_to_rad(lerpf(AZIMUTH.x, AZIMUTH.y, hour))
	var low := ELEVATION.x if hour < 0.5 else ELEVATION.z
	var elevation := deg_to_rad(lerpf(low, ELEVATION.y, sin(noon * PI * 0.5)))
	var way := Vector3(sin(azimuth) * cos(elevation), sin(elevation), cos(azimuth) * cos(elevation))
	global_basis = Basis.looking_at(-way, Vector3.UP)
	light_color = (MORNING if hour < 0.5 else LATE).lerp(MIDDAY, noon)
	light_energy = lerpf(2.6, 2.7, noon)
