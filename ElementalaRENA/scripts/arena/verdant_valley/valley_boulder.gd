class_name ValleyBoulder
extends Node3D
## One of the loose boulders on the Verdant Valley's west shelf. Strike it and it rocks (the warning),
## then rolls off the shelf toward the striker's nearest enemy below, through the river and on until it
## breaks up; whoever it runs into is knocked down. A new one drops from the cliff a while later.
## The host picks the direction and resolves the hits; every peer rolls the same boulder.

enum Stage { REST, ROCKING, ROLLING, GONE, FALLING }

const RADIUS: float = 1.15
const ROCK_SECONDS: float = 0.75
const START_SPEED: float = 3.0
const TOP_SPEED: float = 11.5
const ACCELERATION: float = 9.0
const ROLL_DISTANCE: float = 25.0
const DAMAGE: float = 16.0
const RESTOCK_SECONDS: float = 20.0
const DROP_HEIGHT: float = 13.0
const DROP_SECONDS: float = 0.85
## Off the shelf means east; a boulder is aimed within this angle of it.
const AIM_CONE: float = 0.95
const AIM_REACH: float = 34.0
const DUST: Color = Color(0.72, 0.68, 0.6)

var river: RiverZone
var stage: Stage = Stage.REST

var _clock: float = 0.0
var _home: Vector3
var _direction: Vector3 = Vector3.RIGHT
var _speed: float = 0.0
var _fall_speed: float = 0.0
var _travelled: float = 0.0
var _wet: bool = false
var _striker: CharacterMovement
var _hit: Dictionary = {}
var _visual := Node3D.new()
var _body: StaticBody3D
var _layer: int = 0
var _zone: ValleyHazard

func setup(block: MeshInstance3D, look: Node3D, zone: RiverZone) -> void:
	river = zone
	var box := block.global_transform * block.get_aabb()
	global_position = Vector3(box.get_center().x, box.end.y - RADIUS * 0.85, box.get_center().z)
	_home = global_position
	_body = block.find_children("*", "StaticBody3D", true, false)[0] as StaticBody3D
	_body.reparent(self)
	_body.top_level = true                                     # the collision block stays put; only the look rolls
	add_child(_visual)
	Vfx.glide(_visual)
	look.reparent(_visual)
	add_to_group(&"structures")
	var health := HealthComponent.new()
	health.name = "HealthComponent"
	health.maximum_health = 1000.0
	add_child(health)
	_layer = _body.collision_layer
	health.damaged.connect(func(_amount: float, source: Node) -> void:
		health.reset_to_full.call_deferred()
		loosen(DamageService.find_movement(source)))

## Where the stone itself is (the node stays at its resting place).
func rolling_at() -> Vector3:
	return _visual.global_position

## Sets the boulder off (host or offline only), aimed at `striker`'s nearest enemy below the shelf.
func loosen(striker: CharacterMovement) -> void:
	if stage != Stage.REST or not multiplayer.is_server():
		return
	var way := Vector3.RIGHT
	var nearest := AIM_REACH
	for node in get_tree().get_nodes_in_group(&"fighters"):
		var fighter := node as CharacterMovement
		if fighter == null or fighter == striker or not _may_hit(fighter, striker):
			continue
		var offset := fighter.global_position - _home
		offset.y = 0.0
		if offset.length() < nearest and absf(Vector3.RIGHT.angle_to(offset)) < AIM_CONE:
			nearest = offset.length()
			way = offset.normalized()
	_loosen.rpc(way, striker.get_path() if striker != null else NodePath())

@rpc("authority", "call_local", "reliable")
func _loosen(way: Vector3, striker: NodePath) -> void:
	stage = Stage.ROCKING
	_clock = 0.0
	_direction = way
	_striker = get_node_or_null(striker) as CharacterMovement if not striker.is_empty() else null
	_hit.clear()
	Sound.play(&"stone_slide", _home, 2.0)
	Vfx.burst(_home + way * 0.9 - Vector3.UP * 0.9, DUST, 18, 3.0, 0.14, 0.9, -3.0, way, 60.0)

func _may_hit(fighter: CharacterMovement, striker: CharacterMovement) -> bool:
	var health := HealthComponent.find_on(fighter)
	return health != null and health.is_alive() and DamageService.can_damage(striker, health)

func _physics_process(delta: float) -> void:
	_clock += delta
	match stage:
		Stage.ROCKING:
			var axis := Vector3.UP.cross(_direction)
			_visual.basis = Basis(axis, sin(_clock * 17.0) * 0.07 + _clock * 0.12)
			if _clock >= ROCK_SECONDS:
				_set_off()
		Stage.ROLLING:
			_roll(delta)
		Stage.GONE:
			if _clock >= RESTOCK_SECONDS and multiplayer.is_server():
				_clock -= 0.5
				if _is_clear():
					_restock.rpc()
		Stage.FALLING:
			var t := minf(_clock / DROP_SECONDS, 1.0)
			_visual.global_position = _home + Vector3.UP * DROP_HEIGHT * (1.0 - t * t)
			_visual.basis = Basis(Vector3(0.6, 0.0, 0.8), (1.0 - t) * 2.4)
			if t >= 1.0:
				_land()

func _set_off() -> void:
	stage = Stage.ROLLING
	_speed = START_SPEED
	_fall_speed = 0.0
	_travelled = 0.0
	_wet = false
	_body.collision_layer = 0
	_zone = ValleyHazard.make(self, _home, 2.4)
	_zone.top_level = true
	_zone.user = _striker
	Sound.play(&"earth_rumble", _home, 0.0)

func _roll(delta: float) -> void:
	var at := _visual.global_position
	_speed = minf(_speed + ACCELERATION * delta, TOP_SPEED * (0.7 if _wet else 1.0))
	var step := _speed * delta
	if _blocked(at, step):
		_break_up()
		return
	at += _direction * step
	_travelled += step
	_fall_speed += 24.0 * delta
	at.y -= _fall_speed * delta
	var ground := CombatQuery.ground_below(self, at, null, 1.5, 12.0, 0.3)
	if not ground.is_empty() and at.y < (ground.position as Vector3).y + RADIUS:
		at.y = (ground.position as Vector3).y + RADIUS
		if _fall_speed > 6.0:
			Sound.play(&"boulder_impact", at, 2.0)
			Vfx.burst(at - Vector3.UP * RADIUS * 0.8, DUST, 22, 5.0, 0.16, 0.7, -5.0, Vector3.UP, 85.0)
			ValleyHazard.shake(self, 0.4, at)
		_fall_speed = 0.0
	_visual.global_position = at
	_visual.global_basis = Basis(Vector3.UP.cross(_direction).normalized(), step / RADIUS) * _visual.global_basis
	_zone.global_position = at + _direction * 2.2
	var in_water := river.contains(at) and at.y - RADIUS < river.surface_height
	if in_water and not _wet:
		var entry := Vector3(at.x, river.surface_height, at.z)
		ValleyHazard.splash(self, entry + _direction * 0.8, 3.2)
		Sound.play(&"water_splash", at, 4.0)
	_wet = in_water
	_strike_near(at)
	if _travelled >= ROLL_DISTANCE:
		_break_up()

## True when a wall, trunk or cliff stands in the way (fighters don't stop it).
func _blocked(at: Vector3, step: float) -> bool:
	var query := PhysicsRayQueryParameters3D.create(at, at + _direction * (RADIUS + step), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and (hit.normal as Vector3).y < 0.35 and not hit.collider is CharacterBody3D

func _strike_near(at: Vector3) -> void:
	for node in get_tree().get_nodes_in_group(&"fighters"):
		var fighter := node as CharacterMovement
		if fighter == null or fighter == _striker or _hit.has(fighter.get_instance_id()) or not _may_hit(fighter, _striker):
			continue
		if (fighter.global_position + Vector3.UP * 0.9).distance_to(at) > RADIUS + 0.75:
			continue
		_hit[fighter.get_instance_id()] = true
		ValleyHazard.strike(fighter, DAMAGE, self, _direction, 9.0, 4.0, 0.4, DUST, 1.0)

func _break_up() -> void:
	var at := _visual.global_position
	stage = Stage.GONE
	_clock = 0.0
	_visual.visible = false
	_zone.queue_free()
	Vfx.burst(at, Color(0.5, 0.49, 0.47), 30, 7.5, 0.24, 0.9, -15.0, Vector3.UP, 120.0, true)
	Vfx.burst(at, DUST, 16, 3.5, 0.3, 0.8, -1.0, Vector3.UP, 180.0)
	Sound.play(&"rock_crack", at, 3.0)

func _is_clear() -> bool:
	for node in get_tree().get_nodes_in_group(&"fighters"):
		if (node as Node3D).global_position.distance_to(_home) < 3.0:
			return false
	return true

@rpc("authority", "call_local", "reliable")
func _restock() -> void:
	stage = Stage.FALLING
	_clock = 0.0
	_visual.global_position = _home + Vector3.UP * DROP_HEIGHT
	_visual.visible = true
	_visual.reset_physics_interpolation()
	Sound.play(&"rock_crack", _home + Vector3.UP * DROP_HEIGHT, 0.0)

func _land() -> void:
	stage = Stage.REST
	_visual.transform = Transform3D.IDENTITY
	_body.collision_layer = _layer
	Sound.play(&"boulder_impact", _home, 2.0)
	Vfx.burst(_home - Vector3.UP * 0.8, DUST, 26, 5.0, 0.18, 0.8, -4.0, Vector3.UP, 85.0)
	ValleyHazard.shake(self, 0.3, _home)
