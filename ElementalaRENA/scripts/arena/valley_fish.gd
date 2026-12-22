class_name ValleyFish
extends MultiMeshInstance3D
## Golden carp in the river: they hold their place against the current, dart away from anyone wading, hide
## from the flood, and now and then one leaps. One draw call; the swimming is in fish.gdshader. Cosmetic only.

const COUNT: int = 14
const SHY: float = 3.6
const LEAP_SECONDS: float = 0.9
const LEAP_HEIGHT: float = 1.15

class Fish:
	var home: float          # metres down the river
	var along: float
	var side: float
	var home_side: float
	var depth: float
	var speed: float = 0.0
	var fright: float = 0.0
	var facing: float = 0.0
	var leap: float = -1.0   # seconds into a leap, -1 = swimming
	var luck: float
	var stroke: float = 0.0

var river: RiverZone
var flood: ValleyFlood
var shoal: Array[Fish] = []
var _until_leap: float = 5.0

func setup(mesh: Mesh, material: Material) -> void:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_custom_data = true
	multi.mesh = mesh
	multi.instance_count = COUNT
	multimesh = multi
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var centre := river.point_at(river.length() * 0.5)
	custom_aabb = AABB(centre - Vector3(26.0, 4.0, 46.0), Vector3(52.0, 9.0, 92.0))
	for i in range(COUNT):
		var fish := Fish.new()
		# Small shoals: threes and fours share a stretch.
		fish.home = lerpf(4.0, river.length() - 8.0, (floorf(i / 3.5) + 0.5) / 4.0) + randf_range(-3.0, 3.0)
		fish.along = fish.home
		fish.home_side = randf_range(-2.0, 2.0)
		fish.side = fish.home_side
		fish.depth = randf_range(0.26, 0.42)
		fish.luck = randf()
		shoal.append(fish)

func where(fish: Fish) -> Vector3:
	return river.point_at(fish.along) + river.flow_at(fish.along).cross(Vector3.UP) * fish.side + Vector3.DOWN * fish.depth

func _process(delta: float) -> void:
	var waders: Array[Vector3] = []
	for node in get_tree().get_nodes_in_group(&"fighters"):
		if river.contains((node as Node3D).global_position):
			waders.append((node as Node3D).global_position)
	var hiding := flood.stage != ValleyFlood.Stage.CALM
	_until_leap -= delta
	var time := Time.get_ticks_msec() * 0.001
	for i in range(COUNT):
		var fish := shoal[i]
		var at := where(fish)
		fish.fright = maxf(fish.fright - delta * 0.6, 0.0)
		var goal := fish.home + sin(time * 0.23 + fish.luck * TAU) * 1.6
		var goal_side := fish.home_side + sin(time * 0.31 + fish.luck * 11.0) * 0.5
		for wader in waders:
			if Vector2(wader.x - at.x, wader.z - at.z).length() < SHY:
				var place := river.locate(wader).x
				fish.fright = 1.0
				fish.home = clampf(fish.along + (6.0 if fish.along > place else -6.0), 2.0, river.length() - 4.0)
		var pace := 0.9 + fish.fright * 7.0
		var step := clampf((goal - fish.along) * 1.5, -pace, pace)
		fish.speed = lerpf(fish.speed, step, 1.0 - exp(-6.0 * delta))
		fish.along += fish.speed * delta
		fish.side = lerpf(fish.side, goal_side, 1.0 - exp(-0.8 * delta))
		fish.depth = lerpf(fish.depth, 1.4 if hiding else 0.26 + fish.luck * 0.16, 1.0 - exp(-2.0 * delta))
		# Fish face the current; only a frightened one turns and runs with it.
		fish.facing = lerp_angle(fish.facing, PI if fish.speed > 1.6 else 0.0, 1.0 - exp(-7.0 * delta))
		if _until_leap <= 0.0 and not hiding and fish.leap < 0.0 and randf() < 0.2:
			_until_leap = randf_range(6.0, 14.0)
			fish.leap = 0.0
			_ripple(at, 0.55)
		_place(i, fish, delta)

func _place(i: int, fish: Fish, delta: float) -> void:
	var at := where(fish)
	var up_river := -river.flow_at(fish.along)
	var pitch := 0.0
	if fish.leap >= 0.0:
		fish.leap += delta
		var u := minf(fish.leap / LEAP_SECONDS, 1.0)
		at.y = river.surface_height - fish.depth * absf(1.0 - 2.0 * u) + 4.0 * LEAP_HEIGHT * u * (1.0 - u)
		fish.along -= delta * 1.6
		pitch = lerpf(1.0, -1.1, u)
		if u >= 1.0:
			fish.leap = -1.0
			_ripple(at, 0.7)
	var pose := Basis.looking_at(up_river.rotated(Vector3.UP, fish.facing), Vector3.UP) * Basis(Vector3.RIGHT, pitch)
	multimesh.set_instance_transform(i, Transform3D(pose.scaled(Vector3.ONE * (0.85 + fish.luck * 0.4)), at))
	var effort := 0.3 + fish.fright * 0.7 + (0.6 if fish.leap >= 0.0 else 0.0)
	fish.stroke = fposmod(fish.stroke + delta * (5.0 + effort * 14.0), TAU)
	multimesh.set_instance_custom_data(i, Color(fish.luck, fish.stroke, effort, 0.0))

func _ripple(at: Vector3, size: float) -> void:
	var surface := Vector3(at.x, river.surface_height + 0.05, at.z)
	ValleyHazard.splash(self, surface, size)
	Sound.play(&"fish_plop", surface, -6.0, 0.15)
