class_name FrostboundSheet
extends Node3D
## One of Frostbound Harbour's thin sheets of ice. It cracks (the warning), bursts, leaves open water with floes
## to hop across, and freezes again: frost creeps in from the edge, and whoever is still in the water ends up on
## top. Open water slows waders and its cold bites after a moment; Water fighters skate on it unhurt.
## The host decides and resolves the cold; every peer plays the same sheet from the same moment.

enum Stage { SOLID, CRACKING, OPEN }

const OPEN_SECONDS: float = 18.0
## Frost creeps in from the edge for this long before the hole closes.
const FREEZE_SECONDS: float = 3.0
const MELT_SECONDS: float = 1.2
const WATER_Y: float = -0.22
const FLOE_Y: float = -0.1
const FLOE_RADIUS: float = 1.7
const CORNERS: int = 24
## The cold leaves you alone this long, then bites every tick.
const COLD_AFTER: float = 1.0
const COLD_TICK: float = 0.5
const COLD_DAMAGE: float = 1.5
const SHARD_COUNT: int = 9
const COLD: Color = Color(0.72, 0.88, 0.96)
const STEAM: Color = Color(0.80, 0.85, 0.92, 0.30)

var stage: Stage = Stage.SOLID
## Seconds until the hole has closed again.
var left: float = 0.0
var radii: Vector2

var _clock: float = 0.0
var _crack_for: float = 1.0
var _wet_for: Dictionary[CharacterMovement, float] = {}
var _ice_body: StaticBody3D
var _block: MeshInstance3D
var _water_body: StaticBody3D
var _floe_bodies: Array[StaticBody3D] = []
var _zone: ValleyHazard
var _drawn: MeshInstance3D
var _look: ShaderMaterial
var _open_pieces: Array[MeshInstance3D] = []
var _floes: Array[MeshInstance3D] = []
var _water_look: ShaderMaterial
var _steam: GPUParticles3D
var _lapping: AudioStreamPlayer3D
var _shards: Array[Shard] = []

class Shard:
	var body: MeshInstance3D
	var velocity: Vector3
	var spin: Vector3

## `block` is the greybox sheet (its collision is the ice), `floes` where a floe floats (x, z), `art` null while
## only the plain blocks are drawn.
func setup(block: MeshInstance3D, at: Vector3, size: Vector2, floes: Array[Vector3], sheet: String, art: FrostboundArt) -> void:
	global_position = at
	radii = size
	_block = block
	_ice_body = block.find_children("*", "StaticBody3D", true, false)[0] as StaticBody3D
	var zone := WaterZone.new()
	zone.name = "Water"
	zone.surface_height = WATER_Y
	zone.center = Vector2(at.x, at.z)
	zone.radii = size
	zone.set_physics_process(false)
	add_child(zone)
	var ring := PackedVector3Array()
	for i in CORNERS:
		var out := Vector3(cos(TAU * i / CORNERS) * size.x, 0.0, sin(TAU * i / CORNERS) * size.y)
		ring.append_array([out + Vector3.UP * WATER_Y, out + Vector3.UP * (WATER_Y - 0.3)])
	_water_body = _solid(ring, Vector3.ZERO)
	for floe in floes:
		var disc := PackedVector3Array()
		for i in 12:
			var out := Vector3(cos(TAU * i / 12), 0.0, sin(TAU * i / 12)) * FLOE_RADIUS
			disc.append_array([out + Vector3.UP * FLOE_Y, out * 0.9 + Vector3.UP * (FLOE_Y - 0.6)])
		_floe_bodies.append(_solid(disc, Vector3(floe.x - at.x, 0.0, floe.z - at.z)))
	add_to_group(&"terrain_hazards")
	if art != null:
		_dress(art, sheet)

func _solid(points: PackedVector3Array, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var hull := ConvexPolygonShape3D.new()
	hull.points = points
	shape.shape = hull
	body.add_child(shape)
	body.collision_layer = 0
	body.position = at
	add_child(body)
	return body

func _dress(art: FrostboundArt, sheet: String) -> void:
	_drawn = art.piece("ART_ThinIce_" + sheet)
	_look = _drawn.get_surface_override_material(0).duplicate() as ShaderMaterial
	_drawn.set_surface_override_material(0, _look)
	var turned := PI if sheet.ends_with("2") else 0.0
	for kind: String in ["HZ_Water_", "HZ_Rim_"]:
		var piece := art.hazard_piece(kind + sheet.left(1), self)
		piece.rotation.y = turned
		_open_pieces.append(piece)
	_water_look = _open_pieces[0].get_surface_override_material(0).duplicate() as ShaderMaterial
	_open_pieces[0].set_surface_override_material(0, _water_look)
	for i in _floe_bodies.size():
		var floe := art.hazard_piece("HZ_Floe", self)
		floe.position = _floe_bodies[i].position + Vector3.UP * FLOE_Y
		floe.rotation.y = turned + i * 1.9
		_floes.append(floe)
		Vfx.glide(floe)
		_open_pieces.append(floe)
	for i in SHARD_COUNT:
		var shard := Shard.new()
		shard.body = art.hazard_piece("HZ_Shard_%d" % (i % 4 + 1), self)
		shard.body.visible = false
		Vfx.glide(shard.body)
		_shards.append(shard)
	for piece in _open_pieces:
		piece.visible = false
	_steam = VerdantArt.emitter(16, 4.0, Vector3(radii.x * 0.65, 0.05, radii.y * 0.65), Vector3(0.25, 0.5, 0.1), STEAM * Color(1, 1, 1, 0.5), 1.8)
	_steam.emitting = false
	_steam.preprocess = 0.0
	add_child(_steam)

func contains(point: Vector3, margin: float = 0.0) -> bool:
	return Vector2((point.x - global_position.x) / (radii.x + margin), (point.z - global_position.z) / (radii.y + margin)).length() < 1.0

## True while a fighter's feet are under the open water.
func in_water(point: Vector3) -> bool:
	return stage == Stage.OPEN and point.y < WATER_Y - 0.25 and contains(point)

## For the AI ("terrain_hazards" contract): go round open or breaking ice.
func crosses(from: Vector3, to: Vector3) -> bool:
	if stage == Stage.SOLID:
		return false
	for i in range(17):
		if contains(from.lerp(to, i / 16.0), 0.3):
			return true
	return false

## Fire: melts a solid sheet open (host or offline only).
func melt() -> void:
	if stage == Stage.SOLID and multiplayer.is_server():
		_melt.rpc()

@rpc("authority", "call_local", "reliable")
func _melt() -> void:
	crack(MELT_SECONDS)
	Sound.play(&"frostbound_steam", global_position, 0.0, 0.05)
	_puff(26, 2.2, Vector3.UP * 2.6)

## Water's frost: an open hole closes at once (host or offline only).
func freeze() -> void:
	if stage == Stage.OPEN and left > 0.4 and multiplayer.is_server():
		_freeze.rpc()

@rpc("authority", "call_local", "reliable")
func _freeze() -> void:
	if stage == Stage.OPEN:
		left = minf(left, 0.4)
		Vfx.ring(global_position, minf(radii.x, radii.y), COLD, 0.4, 0.25, &"ice")
		Sound.play(&"frostbound_freeze", global_position, 2.0, 0.05)

## Cracks for `seconds`, then bursts. Every peer calls it itself (from the whale's event or `_melt`).
## A hole that is already open stays open for longer instead.
func crack(seconds: float) -> void:
	if stage == Stage.OPEN:
		left = maxf(left, seconds + OPEN_SECONDS)
		_show_frost()
		return
	if stage == Stage.CRACKING:
		return
	stage = Stage.CRACKING
	_clock = 0.0
	_crack_for = seconds
	_zone = ValleyHazard.make(self, global_position, (radii.x + radii.y) * 0.5)
	Sound.play(&"frostbound_crack", global_position, 1.0, 0.06)

func _physics_process(delta: float) -> void:
	_fly_shards(delta)
	match stage:
		Stage.CRACKING:
			_clock += delta
			if _look != null:
				_look.set_shader_parameter("strain", minf(_clock / _crack_for, 1.0))
			if _clock >= _crack_for:
				_burst()
		Stage.OPEN:
			_clock += delta
			left -= delta
			_show_frost()
			_chill(delta)
			if left <= 0.0:
				_close()

func _burst() -> void:
	stage = Stage.OPEN
	_clock = 0.0
	left = OPEN_SECONDS
	_zone.queue_free()
	_ice_body.collision_layer = 0
	_water_body.collision_layer = 1 << (CharacterMovement.WATER_SURFACE_LAYER - 1)
	for body in _floe_bodies:
		body.collision_layer = 1
	(get_node("Water") as WaterZone).set_physics_process(true)
	for piece in _open_pieces:
		piece.visible = true
	if _drawn != null:
		_drawn.visible = false
		_steam.emitting = true
		_throw_shards()
	else:
		_block.visible = false
	Sound.play(&"frostbound_burst", global_position, 3.0, 0.06)
	ValleyHazard.splash(self, global_position, 1.6)
	ValleyHazard.shake(self, 0.3, global_position)
	if _lapping == null:
		_lapping = Sound.loop(&"frostbound_lapping_loop", self, -10.0)

## The last seconds: the drawn sheet grows back from its edge while the hole is still open.
func _show_frost() -> void:
	if _drawn == null:
		return
	_water_look.set_shader_parameter("since", _clock)
	for i in _floes.size():
		_floes[i].position.y = FLOE_Y + 0.025 * sin(_clock * 1.4 + i * 2.0)
		_floes[i].rotation.x = 0.022 * sin(_clock * 1.1 + i)
	var grown := clampf(1.0 - left / FREEZE_SECONDS, 0.0, 1.0)
	_drawn.visible = grown > 0.0
	_look.set_shader_parameter("grown", grown)
	_look.set_shader_parameter("strain", 0.0)

func _close() -> void:
	stage = Stage.SOLID
	(get_node("Water") as WaterZone).set_physics_process(false)
	# Up onto the ice before it turns solid; each peer lifts the fighters it drives.
	for node in get_tree().get_nodes_in_group(&"fighters"):
		var fighter := node as CharacterMovement
		if fighter != null and not fighter.net_puppet and contains(fighter.global_position, 0.3) and fighter.global_position.y < 0.05 and fighter.global_position.y > -2.0:
			fighter.global_position.y = 0.06
			fighter.velocity.y = maxf(fighter.velocity.y, 0.0)
	_wet_for.clear()
	_ice_body.collision_layer = 1
	_water_body.collision_layer = 0
	for body in _floe_bodies:
		body.collision_layer = 0
	for piece in _open_pieces:
		piece.visible = false
	if _drawn != null:
		_drawn.visible = true
		_look.set_shader_parameter("grown", 1.0)
		_steam.emitting = false
	else:
		_block.visible = true
	Sound.play(&"frostbound_freeze", global_position, -2.0, 0.06)
	if _lapping != null:
		Sound.stop(_lapping, 0.5)
		_lapping = null

## Splashes on every screen; the cold itself is the host's to resolve.
func _chill(delta: float) -> void:
	for node in get_tree().get_nodes_in_group(&"fighters"):
		var fighter := node as CharacterMovement
		if fighter == null:
			continue
		if not in_water(fighter.global_position):
			_wet_for.erase(fighter)
			continue
		if not _wet_for.has(fighter):
			_wet_for[fighter] = 0.0
			ValleyHazard.splash(self, Vector3(fighter.global_position.x, WATER_Y, fighter.global_position.z), 0.8)
			Sound.play(&"water_splash", fighter.global_position, -3.0, 0.1)
		var before := _wet_for[fighter]
		_wet_for[fighter] = before + delta
		if ValleyHazard.element_of(fighter) == &"water" or before + delta < COLD_AFTER:
			continue
		if floori((before + delta - COLD_AFTER) / COLD_TICK) > floori((before - COLD_AFTER) / COLD_TICK):
			ValleyHazard.strike(fighter, COLD_DAMAGE, self, Vector3.ZERO, 0.0, 0.0, 0.0, COLD)

func _puff(amount: int, size: float, rise: Vector3) -> void:
	var puff := VerdantArt.emitter(amount, 2.2, Vector3(radii.x * 0.6, 0.1, radii.y * 0.6), rise, STEAM, size)
	puff.one_shot = true
	puff.explosiveness = 0.5
	puff.preprocess = 0.0
	add_child(puff)
	puff.emitting = true
	puff.finished.connect(puff.queue_free)

func _throw_shards() -> void:
	for i in _shards.size():
		var out := Vector3(cos(TAU * i / _shards.size()), 0.0, sin(TAU * i / _shards.size()))
		var shard := _shards[i]
		shard.body.visible = true
		shard.body.position = Vector3(out.x * radii.x, 0.2, out.z * radii.y) * 0.45
		shard.body.reset_physics_interpolation()
		shard.velocity = out * randf_range(2.0, 4.0) + Vector3.UP * randf_range(5.0, 8.5)
		shard.spin = Vector3(randf_range(-5, 5), randf_range(-3, 3), randf_range(-5, 5))

func _fly_shards(delta: float) -> void:
	for shard in _shards:
		if not shard.body.visible:
			continue
		shard.velocity.y -= 16.0 * delta
		shard.body.position += shard.velocity * delta
		shard.body.rotation += shard.spin * delta
		if shard.body.position.y < -1.0:
			shard.body.visible = false
