class_name DojoV3Koi
extends MultiMeshInstance3D
## Koi in the garden pond: they wander in slow curves, gather a little, dart away from anyone wading and now and
## then break the surface. One draw call; the swimming is in dojo_v3_koi.gdshader. Cosmetic only.

const COUNT: int = 16
const SHY: float = 3.2
const LEAP_SECONDS: float = 0.8
## Fish keep inside this share of the pond's ellipse.
const ROOM: float = 0.80

class Koi:
	var at: Vector2
	var facing: float
	var speed: float = 0.3
	var fright: float = 0.0
	var goal: Vector2
	var luck: float
	var stroke: float = 0.0
	var leap: float = -1.0

var shoal: Array[Koi] = []
var _centre: Vector2
var _radii: Vector2
var _surface: float
var _water: ShaderMaterial
var _rings: PackedVector4Array = []
var _next_ring: int = 0
var _until_leap: float = 6.0
var _until_wake: float = 0.0

func setup(mesh: Mesh, material: Material, water: ShaderMaterial, centre: Vector2, radii: Vector2, surface: float) -> void:
	_centre = centre
	_radii = radii * ROOM
	_surface = surface
	_water = water
	_rings.resize(8)
	_rings.fill(Vector4(0.0, 0.0, -1.0, 0.0))
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_custom_data = true
	multi.mesh = mesh
	multi.instance_count = COUNT
	multimesh = multi
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(centre.x - radii.x, surface - 1.5, centre.y - radii.y), Vector3(radii.x * 2.0, 3.5, radii.y * 2.0))
	for i in range(COUNT):
		var koi := Koi.new()
		koi.luck = (i + randf() * 0.8) / COUNT
		koi.at = _somewhere()
		koi.goal = _somewhere()
		koi.facing = randf() * TAU
		shoal.append(koi)

func _somewhere() -> Vector2:
	return _centre + Vector2.from_angle(randf() * TAU) * sqrt(randf()) * _radii

## Rings on the water: a splash, a leap, a wading fighter. `strength` about 0.3-1.
func ripple(at: Vector2, strength: float) -> void:
	_rings[_next_ring] = Vector4(at.x, at.y, 0.0, strength)
	_next_ring = (_next_ring + 1) % _rings.size()

func _process(delta: float) -> void:
	for i in range(_rings.size()):
		if _rings[i].z >= 0.0:
			_rings[i].z = _rings[i].z + delta if _rings[i].z < 4.0 else -1.0
	var waders: Array[Vector2] = []
	for node in get_tree().get_nodes_in_group(&"fighters"):
		var body := node as Node3D
		var flat := Vector2(body.global_position.x, body.global_position.z)
		if absf(body.global_position.y - _surface) < 1.4 and ((flat - _centre) / (_radii * 1.25)).length() < 1.0:
			waders.append(flat)
	_until_wake -= delta
	if not waders.is_empty() and _until_wake <= 0.0:
		_until_wake = 0.45
		ripple(waders[randi() % waders.size()], 0.8)
	_water.set_shader_parameter("rings", _rings)
	_until_leap -= delta
	for i in range(COUNT):
		var koi := shoal[i]
		koi.fright = maxf(koi.fright - delta * 0.5, 0.0)
		for wader in waders:
			if wader.distance_to(koi.at) < SHY:
				koi.fright = 1.0
				koi.goal = _inside(koi.at + (koi.at - wader).normalized().rotated((koi.luck - 0.5) * 1.6) * 5.0)
		if koi.at.distance_to(koi.goal) < 0.5:
			koi.goal = _somewhere() if koi.luck > 0.3 else _inside(shoal[(i + 5) % COUNT].at + Vector2(randf_range(-0.8, 0.8), randf_range(-0.8, 0.8)))
		var way := koi.goal - koi.at
		koi.facing = rotate_toward(koi.facing, way.angle(), delta * (0.7 + koi.fright * 7.0))
		koi.speed = lerpf(koi.speed, 0.22 + koi.luck * 0.25 + koi.fright * 3.4, 1.0 - exp(-4.0 * delta))
		koi.at = _inside(koi.at + Vector2.from_angle(koi.facing) * koi.speed * delta)
		if _until_leap <= 0.0 and koi.leap < 0.0 and randf() < 0.1:
			_until_leap = randf_range(8.0, 18.0)
			koi.leap = 0.0
			_break_surface(koi.at)
		_place(i, koi, delta)

func _inside(at: Vector2) -> Vector2:
	return _centre + ((at - _centre) / _radii).limit_length(1.0) * _radii

func _place(i: int, koi: Koi, delta: float) -> void:
	var depth := 0.15 + fposmod(koi.luck * 7.0, 1.0) * 0.13
	var height := _surface - depth
	var pitch := 0.0
	if koi.leap >= 0.0:
		koi.leap += delta
		var u := minf(koi.leap / LEAP_SECONDS, 1.0)
		height = _surface - depth * absf(1.0 - 2.0 * u) + 2.6 * u * (1.0 - u)
		pitch = lerpf(0.9, -1.0, u)
		if u >= 1.0:
			koi.leap = -1.0
			_break_surface(koi.at)
	var ahead := Vector3(cos(koi.facing), 0.0, sin(koi.facing))
	var pose := Basis.looking_at(ahead, Vector3.UP) * Basis(Vector3.RIGHT, pitch)
	multimesh.set_instance_transform(i, Transform3D(pose.scaled(Vector3.ONE * (0.85 + koi.luck * 0.45)), Vector3(koi.at.x, height, koi.at.y)))
	var effort := clampf(koi.speed * 0.4, 0.12, 1.0)
	koi.stroke = fposmod(koi.stroke + delta * (3.0 + effort * 16.0), TAU)
	multimesh.set_instance_custom_data(i, Color(koi.luck, koi.stroke, effort, 0.0))

func _break_surface(at: Vector2) -> void:
	ripple(at, 1.0)
	Sound.play(&"fish_plop", Vector3(at.x, _surface, at.y), -9.0, 0.15)
