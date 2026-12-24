class_name DojoV3Life
extends Node3D
## Everything that moves or sounds in the Grand Dojo without touching the fight: birds on the roof beams and in
## the garden, koi, the bamboo that tips and knocks, incense smoke, creaking timber, wind and wind bells.
## Nothing is synced online; each player has their own.

## Birds put up by a fighter this close, by an ability this close, and by a neighbour taking off.
const FRIGHT: float = 5.0
const ALARM: float = 10.0
const PANIC: float = 3.5
## A perch is quiet when no fighter is this close.
const QUIET: float = 9.0
const HALL_BIRDS: int = 4
const GARDEN_BIRDS: int = 5
const SWIFTS: int = 4
const HALL_AIR: AABB = AABB(Vector3(-10.0, 9.0, -17.0), Vector3(20.0, 4.0, 32.0))
const GARDEN_AIR: AABB = AABB(Vector3(-20.0, 5.5, 44.0), Vector3(40.0, 5.0, 17.0))
## The deer-scarer: seconds to fill, to pour, and its two angles about x.
const FILL_SECONDS: Vector2 = Vector2(7.0, 11.0)
const POUR_SECONDS: float = 0.9
const RESTING: float = -0.52
const POURING: float = 0.62

var art: DojoV3Art
var koi: DojoV3Koi
var birds: Array[DojoV3Bird] = []
var hall_perches: Array[Vector3] = []
var garden_perches: Array[Vector3] = []

var _wait: float = 0.0
var _until_creak: float = 5.0
var _until_chime: float = 4.0
var _bamboo: Node3D
var _bamboo_clock: float = 4.0
var _bamboo_tipped: bool = false
var _wind: AudioStreamPlayer3D
var _leaves: AudioStreamPlayer3D
var _trickle: AudioStreamPlayer3D

func _ready() -> void:
	_find_perches()
	_build_birds()
	_build_koi()
	_build_bamboo()
	_build_smoke()
	_wind = Sound.loop(&"dojo_wind_loop", self, -20.0)
	_leaves = Sound.loop(&"leaves_loop", self, -21.0)
	_trickle = Sound.loop(&"dojo_trickle_loop", self, -14.0)
	if _leaves != null:
		_leaves.position = Vector3(0.0, 5.0, 50.0)
	if _trickle != null:
		_trickle.position = art.spot("FX_Shishi")
	_listen_for_casts.call_deferred()

func _enter_tree() -> void:
	for sound: AudioStreamPlayer3D in [_wind, _leaves, _trickle]:
		if sound != null:
			sound.play.call_deferred()                               # loops stop when a menu takes the map out of the tree

func _listen_for_casts() -> void:
	for node in get_tree().get_nodes_in_group(&"fighters"):
		var abilities := node.get_node_or_null("AbilityController") as AbilityController
		if abilities != null:
			abilities.ability_cast.connect(_on_cast.bind(node))

# --- Birds -------------------------------------------------------------------------------

## Tie beams, the gallery's hand rails; outside the lanterns, the wall's ridge, the wing roofs and the gravel.
func _find_perches() -> void:
	for z: float in [-21.0, -15.0, -9.0, -3.0, 3.0, 9.0, 15.0]:
		for x: float in [-12.6, -5.6, 6.2, 12.6]:
			hall_perches.append(Vector3(x, 15.05 + 0.52 + remap(absf(x), 14.0, 7.0, 0.22, 0.40), z))
	for z: float in [-6.0, 6.0, 12.0]:
		hall_perches.append(Vector3(-21.0, 5.53, z))
		hall_perches.append(Vector3(21.0, 5.53, z))
	for z: float in [47.0, 53.0, 59.0]:
		garden_perches.append(Vector3(-8.0, 1.11, z))
		garden_perches.append(Vector3(8.0, 1.11, z))
	for x: float in [-20.0, -13.0, 12.0, 21.0]:
		garden_perches.append(Vector3(x, 2.29, 67.5))
	for spot: Vector2 in [Vector2(-11.0, 60.5), Vector2(9.8, 45.2), Vector2(-9.6, 44.6), Vector2(11.0, 61.5), Vector2(-24.4, 41.8)]:
		garden_perches.append(Vector3(spot.x, -1.48, spot.y))

func _build_birds() -> void:
	for indoors: bool in [true, false]:
		var places := (hall_perches if indoors else garden_perches).duplicate()
		places.shuffle()
		for i in range(HALL_BIRDS if indoors else GARDEN_BIRDS):
			var bird := DojoV3Bird.new()
			bird.air = HALL_AIR if indoors else GARDEN_AIR
			add_child(bird)
			bird.setup(places[i], _is_ground(places[i]))
			bird.scale *= 0.85
			birds.append(bird)
	for i in range(SWIFTS):
		var swift := DojoV3Swift.new()
		swift.setup(VerdantArt.BIRD, 60 + i)
		add_child(swift)

func _is_ground(at: Vector3) -> bool:
	return at.y < -1.0

func _on_cast(_ability: StringName, _aim: AimContext, caster: Node3D) -> void:
	startle(caster.global_position, ALARM)

## Puts up every bird within `reach` of `at`; their neighbours follow a moment later.
func startle(at: Vector3, reach: float) -> void:
	for bird in birds:
		var away := bird.global_position.distance_to(at)
		if bird.mode == ValleyPercher.Mode.PERCHED and away < reach:
			bird.startle(at, away * 0.02 + randf() * 0.12)
			for other in birds:
				if other != bird and other.mode == ValleyPercher.Mode.PERCHED and other.global_position.distance_to(bird.global_position) < PANIC:
					other.startle(at, 0.15 + randf() * 0.3)

## A free perch of the bird's own place with nobody near it; INF when there is none.
func _quiet_perch(bird: DojoV3Bird, fighters: Array[Node]) -> Vector3:
	var places := hall_perches if bird.air == HALL_AIR else garden_perches
	for _try in range(5):
		var at := places[randi() % places.size()]
		var free := true
		for node in fighters:
			free = free and (node as Node3D).global_position.distance_to(at) > QUIET
		for other in birds:
			free = free and (other.mode == ValleyPercher.Mode.FLYING or other.perch.distance_to(at) > 1.0)
		if free:
			return at
	return Vector3.INF

# --- Garden ------------------------------------------------------------------------------

func _build_koi() -> void:
	var life := (load(VerdantArt.FOLDER + "verdant_life.glb") as PackedScene).instantiate()
	koi = DojoV3Koi.new()
	koi.name = "Koi"
	koi.setup((life.find_child("LIFE_Fish", true, false) as MeshInstance3D).mesh, art._v3_shader("koi"), art.shared_material("Dojo_PondWater"),
			DojoV3Builder.POND_CENTRE, DojoV3Builder.POND_RADII, DojoV3Builder.POND_SURFACE)
	life.free()
	add_child(koi)

func _build_bamboo() -> void:
	_bamboo = art.piece("MOVE_Shishi")
	if _bamboo == null:
		return
	_bamboo.global_position = art.spot("FX_Shishi")
	_bamboo.rotation.x = RESTING
	var feed := VerdantArt.emitter(16, 0.42, Vector3(0.012, 0.0, 0.012), Vector3(0.0, -0.25, 0.12), Color(0.86, 0.95, 0.96, 0.8), 0.035)
	(feed.process_material as ParticleProcessMaterial).gravity = Vector3(0.0, -6.0, 0.0)
	feed.position = _bamboo.global_position + Vector3(0.0, 0.40, 0.28)
	add_child(feed)

## Fills, tips, pours into the pond, falls back and knocks on its stone.
func _tip_bamboo() -> void:
	_bamboo_tipped = true
	var tween := create_tween()
	tween.tween_property(_bamboo, "rotation:x", POURING, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(_pour)
	tween.tween_interval(POUR_SECONDS)
	tween.tween_property(_bamboo, "rotation:x", RESTING, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(_knock)
	tween.tween_property(_bamboo, "rotation:x", RESTING + 0.10, 0.09).set_ease(Tween.EASE_OUT)
	tween.tween_property(_bamboo, "rotation:x", RESTING, 0.10).set_ease(Tween.EASE_IN)

func _pour() -> void:
	koi.ripple(Vector2(_bamboo.global_position.x, _bamboo.global_position.z + 1.5), 0.9)
	Sound.play(&"dojo_pour", _bamboo.global_position, -12.0, 0.08)

func _knock() -> void:
	_bamboo_tipped = false
	_bamboo_clock = randf_range(FILL_SECONDS.x, FILL_SECONDS.y)
	Sound.play(&"dojo_knock", _bamboo.global_position, -3.0, 0.05)

func _build_smoke() -> void:
	var at := art.spot("FX_Incense")
	if at == Vector3.INF:
		return
	var card := QuadMesh.new()
	card.size = Vector2(1.1, 3.0)
	card.center_offset = Vector3(0.0, 1.5, 0.0)
	var smoke := MeshInstance3D.new()
	smoke.name = "Incense"
	smoke.mesh = card
	smoke.material_override = art._v3_shader("smoke")
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smoke.custom_aabb = AABB(Vector3(-0.6, 0.0, -0.6), Vector3(1.2, 3.0, 1.2))
	add_child(smoke)
	smoke.global_position = at

# --- Every frame -------------------------------------------------------------------------

func _process(delta: float) -> void:
	_play_sounds(delta)
	if _bamboo != null and not _bamboo_tipped:
		_bamboo_clock -= delta
		if _bamboo_clock <= 0.0:
			_tip_bamboo()
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 0.1
	var fighters := get_tree().get_nodes_in_group(&"fighters")
	for node in fighters:
		startle((node as Node3D).global_position, FRIGHT)
	for bird in birds:
		if bird.free_to_land():
			var at := _quiet_perch(bird, fighters)
			if at != Vector3.INF:
				bird.land_on(at, _is_ground(at))

func _play_sounds(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	if _wind != null:
		_wind.global_position = camera.global_position + Vector3(0.0, 9.0, 0.0)
	_until_creak -= delta
	if _until_creak <= 0.0:
		_until_creak = randf_range(9.0, 22.0)
		Sound.play(&"dojo_creak", Vector3([-10.5, 10.5].pick_random(), 15.0, randf_range(-20.0, 16.0)), -13.0, 0.12)
	_until_chime -= delta
	if _until_chime <= 0.0:
		_until_chime = randf_range(6.0, 17.0)
		var bell := art.spot("FX_Chime_%d" % randi_range(1, 2))
		if bell != Vector3.INF:
			Sound.play(&"dojo_chime", bell, -9.0, 0.03)
