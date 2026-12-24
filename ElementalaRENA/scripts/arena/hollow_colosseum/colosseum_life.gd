class_name ColosseumLife
extends Node3D
## What lives and sounds in the Hollow Colosseum: swallows in the light, a colony of bats that pours out when
## the floor moves, lizards on the terrace parapets, dust shaken from the roof, and the echoing drips, water
## and draught. Nothing here touches the fight, so nothing is synced online.

const MODELS: String = "res://assets/environments/hollow_colosseum/colosseum_life.glb"
const SWALLOWS: int = 5
const BATS: int = 44
const BAT_FLIGHT: float = 13.0
## Where the bats hang: x, y, z of the middle of each cluster, under the roof between the ribs.
const ROOSTS: Array[Vector3] = [Vector3(9.5, 23.2, -26.5), Vector3(-27.0, 23.0, 9.0), Vector3(-10.5, 23.2, 26.0), Vector3(26.5, 23.0, -9.5)]
## Parapet pieces with a sunny top: octagon face, middle of the piece along the face.
const PARAPETS: Array[Vector2] = [Vector2(3, -6.5), Vector2(3, -0.5), Vector2(3, 5.5), Vector2(7, -6.5), Vector2(7, -0.5), Vector2(7, 5.5), Vector2(0, -6.5), Vector2(2, -6.5), Vector2(4, -6.5), Vector2(6, -6.5)]
const LIZARDS: int = 7
const DRIPS: Array[Vector3] = [Vector3(21, 6, 12), Vector3(-23, 6, -9), Vector3(12, 6, -25), Vector3(-14, 6, 24), Vector3(2, 3, 19), Vector3(-19, 3, 3)]
const DRIP_SECONDS: Vector2 = Vector2(1.6, 6.5)
const DUST: Color = Color(0.62, 0.45, 0.32, 0.85)

var swallows: Array[ColosseumSwallow] = []
var lizards: Array[ColosseumLizard] = []
## Seconds since the bats were last put up.
var bats_since: float = 1000.0

var _bats: ShaderMaterial
var _dust: Array[GPUParticles3D] = []
var _wait: float = 0.0
var _drip_in: float = 2.0
var _cave: AudioStreamPlayer3D
var _water: AudioStreamPlayer3D
var _sand: AudioStreamPlayer3D

func setup(water_at: Vector3, sand_at: Vector3) -> void:
	var models := (load(MODELS) as PackedScene).instantiate()
	_build_bats((models.find_child("Bat", true, false) as MeshInstance3D).mesh)
	_build_lizards((models.find_child("Lizard", true, false) as MeshInstance3D).mesh)
	models.free()
	for i in range(SWALLOWS):
		var bird := ColosseumSwallow.new()
		add_child(bird)
		bird.setup(ValleyPercher.FLYING_MODEL, 31 + i * 3)
		swallows.append(bird)
	for at: Vector3 in [Vector3(16, 22, 17), Vector3(-19, 22, 12), Vector3(-14, 22, -19), Vector3(20, 22, -13), Vector3(3, 23, 21), Vector3(-4, 23, -21)]:
		var dust := VerdantArt.emitter(110, 3.4, Vector3(1.5, 0.4, 1.5), Vector3(0.0, -2.4, 0.0), DUST, 0.09)
		(dust.process_material as ParticleProcessMaterial).gravity = Vector3(0.0, -1.6, 0.0)
		dust.one_shot = true
		dust.explosiveness = 0.2
		dust.preprocess = 0.0
		dust.emitting = false
		dust.position = at
		add_child(dust)
		_dust.append(dust)
	_cave = Sound.loop(&"colosseum_cave_loop", self, -17.0)
	_water = Sound.loop(&"colosseum_trickle_loop", self, -14.0)
	_sand = Sound.loop(&"colosseum_sand_loop", self, -20.0)
	if _water != null:
		_water.position = water_at
		_sand.position = sand_at

func follow(moving_floor: ColosseumFloor) -> void:
	moving_floor.warned.connect(func(_next: ColosseumFloor.Layout) -> void:
		scatter()
		get_tree().create_timer(ColosseumFloor.WARNING_SECONDS).timeout.connect(shake_dust))

## Puts the bats up. A second fright while they are out changes nothing.
func scatter() -> void:
	if bats_since < BAT_FLIGHT + 2.0:
		return
	bats_since = 0.0
	Sound.play(&"colosseum_bats", ROOSTS.pick_random(), -5.0, 0.08)

func shake_dust() -> void:
	for dust in _dust:
		dust.restart()

## Leaving the tree (the menu swaps stages) stops loops; start them again on the way back in.
func _enter_tree() -> void:
	for sound: AudioStreamPlayer3D in [_cave, _water, _sand]:
		if sound != null:
			sound.play.call_deferred()

func _build_bats(mesh: Mesh) -> void:
	_bats = ShaderMaterial.new()
	_bats.shader = load("res://shaders/colosseum/bat.gdshader") as Shader
	_bats.set_shader_parameter("valley_noise", load("res://assets/materials/textures/verdant_valley/verdant_noise.png"))
	_bats.set_shader_parameter("cloud_strength", 0.0)
	_bats.set_shader_parameter("flight_seconds", BAT_FLIGHT)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_custom_data = true
	multi.mesh = mesh
	multi.instance_count = BATS
	for i in range(BATS):
		var roost := ROOSTS[i % ROOSTS.size()]
		var at := roost + Vector3(rng.randfn(0.0, 0.9), rng.randf_range(-0.35, 0.35), rng.randfn(0.0, 0.9))
		multi.set_instance_transform(i, Transform3D(Basis.IDENTITY, at))
		multi.set_instance_custom_data(i, Color(rng.randf(), 1.0 if i % ROOSTS.size() < 2 else -1.0, rng.randf_range(0.0, 1.1), rng.randf_range(0.75, 1.1)))
	var instance := MultiMeshInstance3D.new()
	instance.name = "Bats"
	instance.multimesh = multi
	instance.material_override = _bats
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.custom_aabb = AABB(Vector3(-32.0, 10.0, -32.0), Vector3(64.0, 18.0, 64.0))
	add_child(instance)

## Each basks on a parapet's top and has a joint at the foot of its back to run to.
func _build_lizards(mesh: Mesh) -> void:
	var skin := ShaderMaterial.new()
	skin.shader = load("res://shaders/colosseum/lizard.gdshader") as Shader
	skin.set_shader_parameter("valley_noise", load("res://assets/materials/textures/verdant_valley/verdant_noise.png"))
	skin.set_shader_parameter("cloud_strength", 0.0)
	var spots: Array[Vector2] = PARAPETS.duplicate()
	spots.shuffle()
	for i in range(LIZARDS):
		var angle: float = PI / 4.0 * (spots[i].x + 1.0)
		var out := Vector3(cos(angle), 0.0, sin(angle))
		var along := Vector3(-out.z, 0.0, out.x)
		var sunny: Vector3 = out * 22.24 + along * (spots[i].y + randf_range(-1.0, 1.0)) + Vector3.UP * 3.51
		var over: Vector3 = sunny + along * (1.1 if randf() < 0.5 else -1.1) + out * 0.30
		var foot := Vector3(over.x, 2.55, over.z) + out * 0.04
		var lizard := ColosseumLizard.new()
		add_child(lizard)
		lizard.setup(mesh, skin, [sunny, over, foot] as Array[Vector3], [Vector3.UP, out] as Array[Vector3])
		lizards.append(lizard)

func _process(delta: float) -> void:
	if bats_since < BAT_FLIGHT + 2.0:
		bats_since += delta
		_bats.set_shader_parameter("since", bats_since)
	_drip_in -= delta
	if _drip_in <= 0.0:
		_drip_in = randf_range(DRIP_SECONDS.x, DRIP_SECONDS.y)
		Sound.play(&"colosseum_drip", DRIPS.pick_random(), randf_range(-13.0, -7.0), 0.12)
		if randf() < 0.12:
			Sound.play(&"bird_song", Vector3(0.0, 24.0, 0.0), -15.0, 0.1)
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 0.12
	var camera := get_viewport().get_camera_3d()
	if camera != null and _cave != null:
		_cave.global_position = camera.global_position + Vector3.UP * 5.0
	var fighters := get_tree().get_nodes_in_group(&"fighters")
	for lizard in lizards:
		var nearest := INF
		for node in fighters:
			nearest = minf(nearest, (node as Node3D).global_position.distance_to(lizard.global_position))
		lizard.watch(nearest)
