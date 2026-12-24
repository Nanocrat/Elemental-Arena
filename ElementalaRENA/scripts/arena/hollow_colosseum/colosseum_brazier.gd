class_name ColosseumBrazier
extends Node3D
## One of the Hollow Colosseum's hanging braziers. Hit it and it swings (the warning, with a ring on the
## floor), then falls: whoever is under it is knocked down, and its coals burn on the floor for a while.
## A new one slides down the chain later. The striker's element changes the fall: Water puts it out, Fire
## feeds it, Air throws it further, Lightning jolts whoever stands under it at once.
## The host decides and resolves the hits; every peer plays the same fall.

enum Stage { HANGING, SWINGING, FALLING, DOWN, GONE, LOWERING }

const SWING_SECONDS: float = 0.75
const FALL_SECONDS: float = 0.7
const CRUSH_RADIUS: float = 2.2
const DAMAGE: float = 14.0
const BURN_RADIUS: float = 2.5
const BURN_SECONDS: float = 5.0
const FED_SECONDS: float = 8.0
const BURN_TICK: float = 0.5
const BURN_DAMAGE: float = 3.0
## A doused wreck lies this long: Fire can light it again.
const WRECK_SECONDS: float = 6.0
const RESTOCK_SECONDS: float = 20.0
const LOWER_SECONDS: float = 1.6
## How far along the wind an Air fighter's hit throws it.
const GUST_THROW: float = 3.6
const JOLT_DAMAGE: float = 6.0
const PIVOT_Y: float = 26.8
## The bowl's centre above the floor once it lies there.
const WRECK_HEIGHT: float = 0.5
const EMBER: Color = Color(1.0, 0.5, 0.14)
const BRONZE: Color = Color(0.62, 0.42, 0.2)
const JOLT_COLOUR: Color = Color(0.6, 0.85, 1.0)

var stage: Stage = Stage.HANGING
## Seconds the coals on the floor still burn.
var burn_left: float = 0.0
## Where it lies or will land.
var landing: Vector3

var _clock: float = 0.0
var _home: Vector3
var _pivot := Node3D.new()
var _visual := Node3D.new()
var _fire: Node3D
var _patch: Node3D
var _way: Vector3 = Vector3.ZERO
var _lean: float = 0.0
var _burn_for: float = BURN_SECONDS
var _fall_from: Vector3
var _tick: float = 0.0
var _striker: CharacterMovement
var _body: StaticBody3D
var _layer: int = 0
var _zone: ValleyHazard
var _fire_sound: AudioStreamPlayer3D

## Call once in the tree. The looks are null while only the plain blocks are drawn.
func setup(at: Vector3, bowl: Node3D = null, chain: Node3D = null, fire: Node3D = null, patch: Node3D = null) -> void:
	_home = at
	global_position = at
	landing = Vector3(at.x, 0.0, at.z)
	for part: Node3D in [_pivot, _visual]:
		add_child(part)
		part.top_level = true
		Vfx.glide(part)
	_pivot.global_position = Vector3(at.x, PIVOT_Y, at.z)
	_visual.global_position = at
	if bowl != null:
		bowl.reparent(_visual)
		chain.reparent(_pivot)
		fire.reparent(_visual)
		_fire = fire
		_patch = patch
		_patch.visible = false
	_body = StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var solid := CylinderShape3D.new()
	solid.radius = 1.45
	solid.height = 1.4
	shape.shape = solid
	_body.add_child(shape)
	add_child(_body)
	add_to_group(&"structures")
	add_to_group(&"terrain_hazards")
	var health := HealthComponent.new()
	health.name = "HealthComponent"
	health.maximum_health = 1000.0
	add_child(health)
	_layer = _body.collision_layer
	health.damaged.connect(func(_amount: float, source: Node) -> void:
		health.reset_to_full.call_deferred()
		var striker := DamageService.find_movement(source)
		var wind := Vector3.ZERO
		if striker != null and ValleyHazard.element_of(striker) == &"air":
			wind = global_position - striker.global_position
		loosen(striker, wind))

func is_burning() -> bool:
	return burn_left > 0.0

## Knocks it off its chain (host or offline only); `wind` carries it further along that way.
func loosen(striker: CharacterMovement, wind: Vector3 = Vector3.ZERO) -> void:
	if stage != Stage.HANGING or not multiplayer.is_server() or not is_physics_processing():
		return
	var element := ValleyHazard.element_of(striker) if striker != null else &""
	var throw := Vector3(wind.x, 0.0, wind.z).normalized() * GUST_THROW
	var burns := 0.0 if element == &"water" else FED_SECONDS if element == &"fire" else BURN_SECONDS
	_loosen.rpc(throw, burns, element == &"lightning", striker.get_path() if striker != null else NodePath())

@rpc("authority", "call_local", "reliable")
func _loosen(throw: Vector3, burns: float, jolt: bool, striker: NodePath) -> void:
	stage = Stage.SWINGING
	_clock = 0.0
	_way = throw.normalized() if not throw.is_zero_approx() else Vector3.RIGHT
	_lean = throw.length() / (PIVOT_Y - _home.y)
	_burn_for = burns
	_striker = get_node_or_null(striker) as CharacterMovement if not striker.is_empty() else null
	landing = _floor_at(_home + throw)
	_zone = ValleyHazard.make(self, landing, CRUSH_RADIUS)
	_zone.top_level = true
	_zone.user = _striker
	var ring := Vfx.telegraph(landing + Vector3.UP * 0.05, CRUSH_RADIUS, EMBER)
	if ring != null:
		get_tree().create_timer(SWING_SECONDS + FALL_SECONDS).timeout.connect(func() -> void:
			if is_instance_valid(ring):
				ring.queue_free())
	Sound.play(&"colosseum_chain_snap", _home, 2.0, 0.08)
	if burns <= 0.0:
		_put_out(_home)
	if jolt:
		_jolt()

## Down the bronze and into whoever stands below.
func _jolt() -> void:
	var under := _floor_at(_home)
	Vfx.flash_light(under + Vector3.UP, JOLT_COLOUR, 5.0, 9.0, 0.35)
	Vfx.column(under, 0.5, _home.y - under.y, JOLT_COLOUR, 0.3, &"lightning")
	Sound.play(&"zap", under, 2.0, 0.1)
	for fighter in _fighters_near(under, CRUSH_RADIUS):
		ValleyHazard.strike(fighter, JOLT_DAMAGE, self, Vector3.ZERO, 0.0, 0.0, 0.4, JOLT_COLOUR)

## Water: the coals go out, hanging, falling or on the floor (host or offline only).
func douse() -> void:
	if stage == Stage.DOWN and is_burning() and multiplayer.is_server():
		_relit.rpc(0.0)

## Fire: a wreck that was put out burns again (host or offline only).
func relight() -> void:
	if stage == Stage.DOWN and not is_burning() and multiplayer.is_server():
		_relit.rpc(BURN_SECONDS)

@rpc("authority", "call_local", "reliable")
func _relit(seconds: float) -> void:
	if stage != Stage.DOWN:
		return
	burn_left = seconds
	_clock = 0.0
	if seconds > 0.0:
		_kindle()
	else:
		_put_out(landing)

func _physics_process(delta: float) -> void:
	_clock += delta
	match stage:
		Stage.HANGING:
			_hang(0.012 * sin(_clock * 0.9 + _home.x))
		Stage.SWINGING:
			var t := minf(_clock / SWING_SECONDS, 1.0)
			_hang(_lean * smoothstep(0.0, 1.0, t) + 0.035 * sin(_clock * 21.0) * (1.0 - t * 0.5))
			if t >= 1.0:
				_let_go()
		Stage.FALLING:
			var t := minf(_clock / FALL_SECONDS, 1.0)
			var at := _fall_from.lerp(landing + Vector3.UP * WRECK_HEIGHT, t)
			at.y = lerpf(_fall_from.y, landing.y + WRECK_HEIGHT, t * t)
			_visual.global_transform = Transform3D(Basis(_way.cross(Vector3.UP), -0.42 * t), at)
			if t >= 1.0:
				_crash()
		Stage.DOWN:
			_burn(delta)
			if not is_burning() and _clock >= WRECK_SECONDS:
				_clear_away()
		Stage.GONE:
			if _clock >= RESTOCK_SECONDS and multiplayer.is_server():
				_clock = 0.0
				_lower.rpc()
		Stage.LOWERING:
			var t := minf(_clock / LOWER_SECONDS, 1.0)
			_visual.global_position = _home + Vector3.UP * (PIVOT_Y - 4.0 - _home.y) * (1.0 - smoothstep(0.0, 1.0, t))
			if t >= 1.0:
				stage = Stage.HANGING
				_body.collision_layer = _layer

## Chain and bowl turn together about the hook in the roof.
func _hang(angle: float) -> void:
	var turn := Basis((_way if not _way.is_zero_approx() else Vector3.RIGHT).cross(Vector3.UP).normalized(), angle)
	_pivot.basis = turn
	_visual.global_transform = Transform3D(turn, _pivot.global_position + turn * (_home - _pivot.global_position))

func _let_go() -> void:
	stage = Stage.FALLING
	_clock = 0.0
	_fall_from = _visual.global_position
	_body.collision_layer = 0
	_pivot.basis = Basis.IDENTITY

func _crash() -> void:
	stage = Stage.DOWN
	_clock = 0.0
	_zone.queue_free()
	Vfx.burst(landing + Vector3.UP * 0.3, BRONZE, 26, 7.0, 0.16, 0.8, -14.0, Vector3.UP, 100.0, true)
	Vfx.burst(landing + Vector3.UP * 0.2, Color(0.72, 0.68, 0.6), 24, 5.0, 0.22, 0.8, -4.0, Vector3.UP, 85.0)
	Sound.play(&"boulder_impact", landing, 4.0)
	Sound.play(&"metal_impact", landing, 4.0, 0.1)
	ValleyHazard.shake(self, 0.5, landing)
	for fighter in _fighters_near(landing, CRUSH_RADIUS):
		var away := fighter.global_position - landing
		away.y = 0.0
		ValleyHazard.strike(fighter, DAMAGE, self, away.normalized() if away.length() > 0.1 else _way, 6.0, 3.5, 0.4, EMBER, 1.0)
	if _burn_for > 0.0:
		burn_left = _burn_for
		_kindle()

## The fighters its fall may hurt: not the striker or the striker's team.
func _fighters_near(at: Vector3, radius: float) -> Array[CharacterMovement]:
	var found: Array[CharacterMovement] = []
	for node in get_tree().get_nodes_in_group(&"fighters"):
		var fighter := node as CharacterMovement
		if fighter == null or fighter == _striker:
			continue
		var offset := fighter.global_position - at
		var health := HealthComponent.find_on(fighter)
		if Vector2(offset.x, offset.z).length() <= radius + 0.4 and offset.y > -0.6 and offset.y < 2.0 \
				and health != null and health.is_alive() and DamageService.can_damage(_striker, health):
			found.append(fighter)
	return found

# --- Burning coals -----------------------------------------------------------------------

func _kindle() -> void:
	_tick = 0.35                                                # a moment to step out of it
	if _patch != null:
		_patch.global_position = landing
		_patch.visible = true
		_fire.visible = true
	if _fire_sound == null:
		_fire_sound = Sound.loop(&"fire_loop", self, -5.0)
	Vfx.burst(landing + Vector3.UP * 0.3, EMBER, 30, 7.0, 0.1, 0.7, -5.0, Vector3.UP, 80.0)

func _put_out(at: Vector3) -> void:
	burn_left = 0.0
	if _patch != null:
		_patch.visible = false
		_fire.visible = false
	if _fire_sound != null:
		Sound.stop(_fire_sound, 0.4)
		_fire_sound = null
	Vfx.burst(at + Vector3.UP * 0.5, Color(0.9, 0.95, 1.0, 0.6), 22, 2.5, 0.4, 1.1, 1.5, Vector3.UP, 50.0)

func _burn(delta: float) -> void:
	if not is_burning():
		return
	burn_left -= delta
	landing = _floor_at(landing)                                # a moving block may carry it
	_visual.global_position = landing + Vector3.UP * WRECK_HEIGHT
	if _patch != null:
		_patch.global_position = landing
	_tick -= delta
	if _tick <= 0.0:
		_tick = BURN_TICK
		for node in get_tree().get_nodes_in_group(&"fighters"):
			var fighter := node as CharacterMovement
			if fighter != null and contains(fighter.global_position):
				var halved := ValleyHazard.element_of(fighter) == &"fire"
				ValleyHazard.strike(fighter, BURN_DAMAGE * (0.5 if halved else 1.0), self, Vector3.ZERO, 0.0, 0.0, 0.0, EMBER)
	if not is_burning():
		_put_out(landing)
		_clock = WRECK_SECONDS

## True when a fighter's feet are in the burning coals.
func contains(point: Vector3) -> bool:
	var offset := point - landing
	return is_burning() and Vector2(offset.x, offset.z).length() < BURN_RADIUS and offset.y > -0.4 and offset.y < 1.6

## For the AI ("terrain_hazards" contract): don't run straight through the coals.
func crosses(from: Vector3, to: Vector3) -> bool:
	if not is_burning():
		return false
	var centre := Vector2(landing.x, landing.z)
	var closest := Geometry2D.get_closest_point_to_segment(centre, Vector2(from.x, from.z), Vector2(to.x, to.z))
	return closest.distance_to(centre) < BURN_RADIUS + 0.4

# --- The next one ------------------------------------------------------------------------

func _clear_away() -> void:
	stage = Stage.GONE
	_clock = 0.0
	_visual.visible = false
	Vfx.burst(landing + Vector3.UP * 0.4, BRONZE, 18, 4.0, 0.12, 0.6, -12.0, Vector3.UP, 110.0, true)

@rpc("authority", "call_local", "reliable")
func _lower() -> void:
	stage = Stage.LOWERING
	_clock = 0.0
	_way = Vector3.ZERO
	_visual.global_transform = Transform3D(Basis.IDENTITY, Vector3(_home.x, PIVOT_Y - 4.0, _home.z))
	_visual.reset_physics_interpolation()
	_visual.visible = true
	if _fire != null:
		_fire.visible = true
	Sound.play(&"colosseum_chain_run", _home + Vector3.UP * 6.0, -4.0, 0.06)

## The floor, terrace or block top under a point.
func _floor_at(at: Vector3) -> Vector3:
	var hit := CombatQuery.ground_below(self, Vector3(at.x, 4.5, at.z), null, 0.0, 8.0)
	return Vector3(at.x, (hit.position as Vector3).y if not hit.is_empty() else 0.0, at.z)
