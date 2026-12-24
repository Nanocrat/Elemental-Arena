class_name FrostboundSun
extends Node
## Frostbound Harbour's light: the low amber sun sinks over a round into blue dusk, the aurora comes out and the lamps
## carry more of the light; a squall dims it all. Light only; peers needn't agree on it.

const DUSK_SECONDS: float = 170.0
const ELEVATION: Vector2 = Vector2(38.0, 30.0)
const AZIMUTH: Vector2 = Vector2(43.9, 33.0)
const LIGHT: Array[Color] = [Color(1.0, 0.87, 0.74), Color(1.0, 0.72, 0.60)]
const ENERGY: Vector2 = Vector2(1.4, 1.12)
const AMBIENT: Array[Color] = [Color(0.55, 0.60, 0.74), Color(0.50, 0.60, 0.86)]
const LAMPS: Vector2 = Vector2(2.2, 3.4)
## Sky colours: early and late.
const SKY: Dictionary[String, Array] = {
	"top": [Color(0.085, 0.125, 0.245), Color(0.040, 0.065, 0.165)],
	"middle": [Color(0.25, 0.31, 0.45), Color(0.135, 0.195, 0.36)],
	"horizon": [Color(0.50, 0.48, 0.56), Color(0.33, 0.35, 0.50)],
	"amber": [Color(0.98, 0.60, 0.33), Color(0.86, 0.42, 0.33)],
	"cloud_lit": [Color(0.82, 0.60, 0.52), Color(0.55, 0.40, 0.48)],
	"cloud_dark": [Color(0.24, 0.28, 0.40), Color(0.13, 0.17, 0.29)],
}
const AURORA: Vector2 = Vector2(0.45, 1.25)
const FOG: Array[Color] = [Color(0.46, 0.47, 0.57), Color(0.31, 0.35, 0.50)]

## 0 = the amber evening, 1 = blue dusk.
var hour: float = 0.0
var held: bool = false
var art: FrostboundArt
var squall: FrostboundSquall

var _sun: DirectionalLight3D
var _world: Environment
var _sky: ShaderMaterial
var _tick: float = 0.0

## `stage` is the environment scene: its Sun and WorldEnvironment.
func setup(stage: Node) -> void:
	_sun = stage.get_node_or_null("Sun") as DirectionalLight3D
	var world := stage.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if _sun == null or world == null:
		set_process(false)
		return
	world.environment = world.environment.duplicate(true)       # the scene file's own stays as it is
	_world = world.environment
	_sky = _world.sky.sky_material as ShaderMaterial
	set_hour(0.0)

func _process(delta: float) -> void:
	if not held:
		hour = minf(hour + delta / DUSK_SECONDS, 1.0)
	_tick -= delta
	if squall.strength > 0.01 or _tick <= 0.0:
		_tick = 0.25
		set_hour(hour)

func set_hour(value: float) -> void:
	if _world == null:
		return
	hour = value
	var late := smoothstep(0.0, 1.0, hour)
	var gale := squall.strength
	var azimuth := deg_to_rad(lerpf(AZIMUTH.x, AZIMUTH.y, late))
	var elevation := deg_to_rad(lerpf(ELEVATION.x, ELEVATION.y, late))
	var way := Vector3(sin(azimuth) * cos(elevation), sin(elevation), cos(azimuth) * cos(elevation))
	_sun.global_basis = Basis.looking_at(-way, Vector3.UP)
	_sun.light_color = LIGHT[0].lerp(LIGHT[1], late)
	_sun.light_energy = lerpf(ENERGY.x, ENERGY.y, late) * (1.0 - 0.38 * gale)
	_world.ambient_light_color = AMBIENT[0].lerp(AMBIENT[1], late)
	_world.fog_light_color = FOG[0].lerp(FOG[1], late)
	_world.fog_depth_end = lerpf(260.0, 120.0, gale)             # the squall hides nothing nearer than fog_depth_begin
	for name_of: String in SKY:
		_sky.set_shader_parameter(name_of, (SKY[name_of][0] as Color).lerp(SKY[name_of][1], late))
	_sky.set_shader_parameter("aurora_strength", lerpf(AURORA.x, AURORA.y, late) * (1.0 - 0.6 * gale))
	art.set_sun(way)
	art.set_lamps(lerpf(LAMPS.x, LAMPS.y, late) * (1.0 - gale * 0.22 * (0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.021))))
