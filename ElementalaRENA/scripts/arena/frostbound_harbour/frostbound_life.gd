class_name FrostboundLife
extends Node3D
## What lives and sounds in Frostbound Harbour: seals by their breathing holes, black guillemots on rails and booms, an
## arctic fox on the quay, silver fish under clear ice that scatter just before the whale comes, and the harbour's
## quiet noises (air, singing ice, a bell buoy). Nothing here touches the fight, so nothing is synced online.

const MODELS: String = "res://assets/environments/frostbound_harbour/frostbound_life.glb"
## Breathing holes near the cliffs (x, z) and the way the seal lies from its hole; each has its opposite.
const HOLES: Array[Vector4] = [Vector4(29.6, 17.4, -0.4, 0.9), Vector4(32.0, -19.0, 0.3, 0.95), Vector4(-29.6, -17.4, 0.4, -0.9), Vector4(-32.0, 19.0, -0.3, -0.95)]
const BIRDS: int = 8
const FRIGHT: float = 6.0
const SCHOOLS: Array[Vector3] = [Vector3(-3.0, 0.0, 6.5), Vector3(9.0, 0.0, 1.5), Vector3(-13.0, 0.0, -15.0), Vector3(-9.0, 0.0, 18.5)]
const FISH_EACH: int = 16
## The fox keeps to the back of the quay: from x to x, at z.
const QUAY: Vector3 = Vector3(-15.0, 5.0, -33.9)
const FOX_FRIGHT: float = 8.0

var seals: Array[FrostboundSeal] = []
var birds: Array[FrostboundGuillemot] = []
var fox: MeshInstance3D
## 0-1 while the fish are thrown apart.
var fright: float = 0.0

var _spots: Array[Vector3] = []
var _perches: Array[Vector3] = []
var _fish_look: ShaderMaterial
var _fright_goal: float = 0.0
var _fox_goal: float = QUAY.x
var _fox_wait: float = 1.0
var _fox_speed: float = 0.0
var _fox_stride: float = 0.0
var _tick: float = 0.0
var _ticks: int = 0
var _ping_in: float = 3.0
var _bell_in: float = 9.0
var _air: AudioStreamPlayer3D

## `perch_spots`: the first thing below each is a perch.
func setup(art: FrostboundArt, perch_spots: Array[Vector3]) -> void:
	_spots = perch_spots
	var models := (load(MODELS) as PackedScene).instantiate()
	for hole in HOLES:
		var at := Vector3(hole.x, 0.0, hole.y)
		for part: String in ["LF_SealHole", "LF_SealHoleRim"]:
			var piece := _copy(models, part, self)
			piece.position = at
			art.dress(piece)
		var seal := FrostboundSeal.new()
		add_child(seal)
		seal.setup(_animal(models, "LF_Seal", 0, seal), at + Vector3(hole.z, 0.0, hole.w) * 2.1, at)
		seals.append(seal)
	for i in BIRDS:
		var bird := FrostboundGuillemot.new()
		add_child(bird)
		bird.setup(_animal(models, "LF_Guillemot", 2, bird), Vector3(0.0, 30.0, 0.0))
		bird.visible = false
		birds.append(bird)
	fox = _animal(models, "LF_Fox", 1, self)
	fox.position = Vector3(QUAY.y, 2.5, QUAY.z)
	_build_fish((models.find_child("LF_Fish", true, false) as MeshInstance3D).mesh)
	models.free()
	_air = Sound.loop(&"frostbound_harbour_loop", self, -14.0)

## The whale is coming: the fish know first.
func follow(whale: FrostboundWhale) -> void:
	whale.warned.connect(func(_at: Vector3) -> void:
		_fright_goal = 1.0
		get_tree().create_timer(9.0).timeout.connect(func() -> void: _fright_goal = 0.0))

func _copy(models: Node, piece: String, parent: Node3D) -> MeshInstance3D:
	var made := models.find_child(piece, true, false).duplicate() as MeshInstance3D
	parent.add_child(made)
	made.transform = Transform3D.IDENTITY
	return made

func _animal(models: Node, piece: String, kind: int, parent: Node3D) -> MeshInstance3D:
	var made := _copy(models, piece, parent)
	var look := ShaderMaterial.new()
	look.shader = load("res://shaders/frostbound/animal.gdshader") as Shader
	look.set_shader_parameter("valley_noise", load(FrostboundArt.NOISE))
	look.set_shader_parameter("shade_tint", FrostboundArt.SHADE)
	look.set_shader_parameter("cloud_strength", 0.0)
	look.set_shader_parameter("kind", kind)
	look.next_pass = null
	made.material_override = look
	return made

func _build_fish(mesh: Mesh) -> void:
	_fish_look = ShaderMaterial.new()
	_fish_look.shader = load("res://shaders/frostbound/fish.gdshader") as Shader
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	for school in SCHOOLS:
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_custom_data = true
		multi.mesh = mesh
		multi.instance_count = FISH_EACH
		for i in FISH_EACH:
			multi.set_instance_transform(i, Transform3D.IDENTITY)
			multi.set_instance_custom_data(i, Color(rng.randf(), rng.randf_range(0.5, 2.3), rng.randf_range(0.35, 0.6), rng.randf_range(1.0, 1.8)))
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = multi
		instance.material_override = _fish_look
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.custom_aabb = AABB(Vector3(-13.0, -0.2, -13.0), Vector3(26.0, 0.4, 26.0))
		instance.position = school + Vector3.UP * 0.02
		add_child(instance)

## The map's collision can be searched from its second physics frame on; then the birds move in.
func _physics_process(_delta: float) -> void:
	_ticks += 1
	if _ticks < 3:
		return
	set_physics_process(false)
	for spot in _spots:
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(spot, spot + Vector3.DOWN * 9.0, 1))
		if not hit.is_empty() and (hit.normal as Vector3).y > 0.7 and (hit.position as Vector3).y > 0.8:
			_perches.append(hit.position)
	_perches.shuffle()
	for i in birds.size():
		if i < _perches.size():
			birds[i].visible = true
			birds[i]._settle(_perches[i])

func _enter_tree() -> void:
	if _air != null:                                             # the menu swaps stages, which stops loops
		_air.play.call_deferred()

func _process(delta: float) -> void:
	if fright != _fright_goal:
		fright = move_toward(fright, _fright_goal, delta * (0.9 if _fright_goal > fright else 0.25))
		_fish_look.set_shader_parameter("fright", fright)
	_noises(delta)
	_tick -= delta
	var look := _tick <= 0.0
	if look:
		_tick = 0.12
	if look:
		var fighters := get_tree().get_nodes_in_group(&"fighters")
		for seal in seals:
			seal.watch(_nearest(fighters, seal.global_position))
		for bird in birds:
			if bird.mode != FrostboundGuillemot.Mode.FLYING and _nearest(fighters, bird.global_position) < FRIGHT:
				bird.startle(randf() * 0.15)
			elif bird.free_to_land():
				_find_perch(bird, fighters)
		if _nearest(fighters, fox.global_position) < FOX_FRIGHT and _fox_speed < 4.0:
			var threat := _nearest_at(fighters, fox.global_position)
			_fox_goal = QUAY.x if threat.x > fox.position.x else QUAY.y
			_fox_speed = 5.2
			_fox_wait = 0.0
	_walk_fox(delta)

func _nearest(fighters: Array, at: Vector3) -> float:
	return _nearest_at(fighters, at).distance_to(at) if not fighters.is_empty() else INF

func _nearest_at(fighters: Array, at: Vector3) -> Vector3:
	var found := Vector3.INF
	for node: Node3D in fighters:
		if found == Vector3.INF or node.global_position.distance_to(at) < found.distance_to(at):
			found = node.global_position
	return found

func _find_perch(bird: FrostboundGuillemot, fighters: Array) -> void:
	for _try in mini(_perches.size(), 5):
		var at := _perches[randi() % _perches.size()]
		if _nearest(fighters, at) > FRIGHT * 1.8 and birds.all(func(other: FrostboundGuillemot) -> bool: return other == bird or other.perch.distance_to(at) > 0.8):
			bird.land_on(at)
			return

## Trots along the quay, stops to listen, and bolts for the far end when someone comes up.
func _walk_fox(delta: float) -> void:
	var gap := _fox_goal - fox.position.x
	if absf(gap) < 0.1:
		_fox_speed = 0.0
		_fox_wait -= delta
		if _fox_wait <= 0.0:
			_fox_goal = randf_range(QUAY.x, QUAY.y)
			_fox_wait = randf_range(2.0, 7.0)
			_fox_speed = 1.5
	else:
		_fox_speed = maxf(_fox_speed, 1.5)
		fox.position.x += clampf(gap, -_fox_speed * delta, _fox_speed * delta)
		fox.rotation.y = lerp_angle(fox.rotation.y, -PI * 0.5 * signf(gap), 1.0 - exp(-9.0 * delta))
		_fox_stride += delta * (5.0 + _fox_speed * 3.4)
	fox.set_instance_shader_parameter(&"stride", _fox_stride)
	fox.set_instance_shader_parameter(&"effort", clampf(_fox_speed / 2.2, 0.0, 1.3))

func _noises(delta: float) -> void:
	_ping_in -= delta
	_bell_in -= delta
	if _ping_in <= 0.0:
		_ping_in = randf_range(3.5, 11.0)
		Sound.play(&"frostbound_ping", Vector3(randf_range(-30, 30), 0.0, randf_range(-26, 26)), randf_range(-11.0, -4.0), 0.12)
	if _bell_in <= 0.0:
		_bell_in = randf_range(11.0, 24.0)
		Sound.play(&"frostbound_bell", Vector3(18.0, 2.0, 60.0), 0.0, 0.03)
	var camera := get_viewport().get_camera_3d()
	if camera != null and _air != null:
		_air.global_position = camera.global_position + Vector3.UP * 5.0
