class_name ValleyWildlife
extends Node3D
## The Verdant Valley's animals: birds that perch and scatter, fish, butterflies' fright, and the sounds of the
## place (river, waterfall, leaves). Nothing here touches the fight, so nothing is synced online.

const BIRDS: int = 9
## Birds put up by a fighter this close, by an ability this close, and by a neighbour taking off.
const FRIGHT: float = 5.5
const ALARM: float = 11.0
const PANIC: float = 4.0
## A perch is quiet when no fighter is this close.
const QUIET: float = 12.0

var river: RiverZone
var flood: ValleyFlood
var boulders: Array[ValleyBoulder] = []
var fish: ValleyFish
var birds: Array[ValleyPercher] = []
## Places to stand: xyz = where, w = 1 in grass (birds feed there), 0 on rock or wood.
var perches: Array[Vector4] = []

## Where to look for perches: xyz = straight down from here, w as in `perches`.
var _spots: Array[Vector4] = []
var _wait: float = 0.0
var _ticks: int = 0
var _river_sound: AudioStreamPlayer3D
var _fall_sound: AudioStreamPlayer3D
var _leaf_sound: AudioStreamPlayer3D

## `grass` are feeding places: birds keep to their edge, where tall grass doesn't hide them. From each `high` spot the first rock or wood below is a perch.
func setup(grass: Array[Vector3], high: Array[Vector3]) -> void:
	for patch in grass:
		for i in range(5):
			var out := Vector2.from_angle((i + randf()) * TAU / 5.0) * randf_range(6.0, 8.0)
			_spots.append(Vector4(patch.x + out.x, patch.y + 3.0, patch.z + out.y, 1.0))
	for spot in high:
		_spots.append(Vector4(spot.x, spot.y, spot.z, 0.0))

func _ready() -> void:
	_river_sound = Sound.loop(&"river_loop", self, -13.0)
	_fall_sound = Sound.loop(&"waterfall_loop", self, -9.0)
	_leaf_sound = Sound.loop(&"leaves_loop", self, -19.0)
	if _fall_sound != null:
		_fall_sound.position = river.point_at(0.0)

## The menu takes the valley out of the tree and back, which stops its loops.
func _enter_tree() -> void:
	for sound: AudioStreamPlayer3D in [_river_sound, _fall_sound, _leaf_sound]:
		if sound != null:
			sound.play.call_deferred()

## The valley's collision can be searched from its second physics frame on; then the birds move in.
func _physics_process(_delta: float) -> void:
	_ticks += 1
	if _ticks < 3:
		return
	set_physics_process(false)
	for node in get_tree().get_nodes_in_group(&"fighters"):
		var abilities := node.get_node_or_null("AbilityController") as AbilityController
		if abilities != null:
			abilities.ability_cast.connect(_on_cast.bind(node))
	_find_perches()
	var order := range(perches.size())
	order.shuffle()
	for i in range(mini(BIRDS, order.size())):
		var bird := ValleyPercher.new()
		add_child(bird)
		var spot := perches[order[i]]
		bird.setup(Vector3(spot.x, spot.y, spot.z), spot.w > 0.5)
		birds.append(bird)

func _find_perches() -> void:
	var space := get_world_3d().direct_space_state
	for spot in _spots:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(spot.x, spot.y, spot.z), Vector3(spot.x, -0.4, spot.z), 1))
		if hit.is_empty() or (hit.normal as Vector3).y < 0.75:
			continue
		var at := hit.position as Vector3
		# Not on a boulder: it may roll away and leave the bird on thin air.
		if boulders.all(func(boulder: ValleyBoulder) -> bool: return boulder.global_position.distance_to(at) > 2.0):
			perches.append(Vector4(at.x, at.y, at.z, spot.w))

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

func _process(delta: float) -> void:
	_place_sounds(delta)
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 0.1
	var fighters := get_tree().get_nodes_in_group(&"fighters")
	for node in fighters:
		startle((node as Node3D).global_position, FRIGHT)
	if flood.stage == ValleyFlood.Stage.SURGE and flood.front() < river.length():
		startle(river.point_at(flood.front()), ALARM)
	for boulder in boulders:
		if boulder.stage == ValleyBoulder.Stage.ROLLING:
			startle(boulder.rolling_at(), ALARM)
	for bird in birds:
		if bird.free_to_land():
			var spot := _quiet_perch(fighters)
			if spot.w >= 0.0:
				bird.land_on(Vector3(spot.x, spot.y, spot.z), spot.w > 0.5)

## A random free perch with nobody near it (w = -1 when there is none).
func _quiet_perch(fighters: Array[Node]) -> Vector4:
	for _try in range(mini(perches.size(), 6)):
		var spot := perches[randi() % perches.size()]
		var at := Vector3(spot.x, spot.y, spot.z)
		var free := true
		for node in fighters:
			free = free and (node as Node3D).global_position.distance_to(at) > QUIET
		for bird in birds:
			free = free and (bird.mode == ValleyPercher.Mode.FLYING or bird.perch.distance_to(at) > 1.2)
		if free:
			return spot
	return Vector4(0.0, 0.0, 0.0, -1.0)

## The river is heard from its nearest point to the listener, the leaves from overhead; both swell in a flood.
func _place_sounds(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or _river_sound == null:
		return
	var along := river.locate(camera.global_position).x
	_river_sound.global_position = river.point_at(along)
	_leaf_sound.global_position = camera.global_position + Vector3.UP * 6.0
	var rising := flood.stage != ValleyFlood.Stage.CALM
	_river_sound.volume_db = move_toward(_river_sound.volume_db, -4.0 if rising else -13.0, delta * 6.0)
	_fall_sound.volume_db = move_toward(_fall_sound.volume_db, 0.0 if rising else -9.0, delta * 6.0)
