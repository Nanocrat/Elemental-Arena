class_name ValleyElements
extends ArenaElements
## How the Verdant Valley answers the elements. The host watches every fighter's casts and sends out
## what the valley does, so all screens agree:
##   Water's frost over the river freezes a crossing anyone can use; Lightning into the river charges the
##   water; Air drives grass fire the way the wind blows; Earth's heavy moves shake a boulder loose.
## (Fire lighting the grass is GrassFire's own doing.)

const ICE_SECONDS: float = 9.0
const ICE_SIZE: Vector3 = Vector3(8.0, 0.45, 4.2)
## Height of the ice above the calm water.
const ICE_TOP: float = 0.2
const MAX_ICE: int = 2
const CHARGE_SECONDS: float = 3.0
const CHARGE_REACH: float = 8.0
const CHARGE_TICK: float = 0.6
const CHARGE_DAMAGE: float = 4.0
const CHARGE_COLOUR: Color = Color(0.6, 0.85, 1.0)
const FAN_REACH: float = 9.0
const FAN_PATCHES: int = 9
const QUAKE_REACH: float = 17.0

class Ice:
	var body: StaticBody3D
	var along: float
	var left: float = ICE_SECONDS

var river: RiverZone
var flood: ValleyFlood
var boulders: Array[ValleyBoulder] = []
var water: ShaderMaterial
var ice_mesh: MeshInstance3D

var _ice: Array[Ice] = []
var _charge_left: float = 0.0
var _charge_tick: float = 0.0
var _charge_at: Vector3
var _charger: CharacterMovement
var _charge_zone: ValleyHazard

func ice_count() -> int:
	return _ice.size()

func is_charged() -> bool:
	return _charge_left > 0.0

func _physics_process(delta: float) -> void:
	super(delta)
	_update_ice(delta)
	_update_charge(delta)

func react(fighter: CharacterMovement, ability: AbilityDefinition, aim: AimContext) -> void:
	var move := move_name(ability)
	if move in FROST:
		var spot := _river_spot(fighter, aim)
		if spot != Vector3.INF:
			_freeze.rpc(river.locate(spot).x)
	elif move in SHOCK:
		var spot := _river_spot(fighter, aim)
		if spot != Vector3.INF:
			_charge.rpc(spot, fighter.get_path())
	elif move in WIND:
		_fan(fighter, aim)
	elif move in QUAKE:
		var nearest: ValleyBoulder = null
		var reach := QUAKE_REACH
		for boulder in boulders:
			var distance := boulder.global_position.distance_to(fighter.global_position)
			if boulder.stage == ValleyBoulder.Stage.REST and distance < reach:
				reach = distance
				nearest = boulder
		if nearest != null:
			nearest.loosen(fighter)

## Where a cast meets the river: its target point, else the first water along the aim.
func _river_spot(fighter: CharacterMovement, aim: AimContext) -> Vector3:
	if aim.has_target_position and river.contains(aim.target_position) and aim.target_position.y < river.surface_height + 1.5:
		return aim.target_position
	var spot := first_spot(fighter, aim, river.contains)
	return Vector3(spot.x, river.surface_height, spot.z) if spot != Vector3.INF else spot

# --- Ice crossing ------------------------------------------------------------------------

@rpc("authority", "call_local", "reliable")
func _freeze(along: float) -> void:
	for ice in _ice:
		if absf(ice.along - along) < ICE_SIZE.z:
			ice.left = ICE_SECONDS
			return
	if _ice.size() >= MAX_ICE:
		_shatter(_ice[0])
	var made := Ice.new()
	made.along = along
	made.body = StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = ICE_SIZE
	shape.shape = box
	shape.position.y = -ICE_SIZE.y * 0.5
	made.body.add_child(shape)
	if ice_mesh != null:
		var look := ice_mesh.duplicate() as MeshInstance3D
		look.visible = true
		made.body.add_child(look)
		look.scale = Vector3(0.1, 0.4, 0.1)
		look.create_tween().tween_property(look, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	add_child(made.body)
	var flow := river.flow_at(along)
	made.body.global_position = river.point_at(along) + Vector3.UP * ICE_TOP
	made.body.rotation.y = atan2(flow.x, flow.z)
	_ice.append(made)
	# Whoever stands in the water there ends up on top of the ice, not inside it.
	for node in get_tree().get_nodes_in_group(&"fighters"):
		var fighter := node as CharacterMovement
		if fighter == null or fighter.net_puppet:
			continue
		var local := made.body.to_local(fighter.global_position)
		if absf(local.x) < ICE_SIZE.x * 0.5 + 0.4 and absf(local.z) < ICE_SIZE.z * 0.5 + 0.4 and local.y < 0.0 and local.y > -2.0:
			fighter.global_position.y = made.body.global_position.y + 0.05
	Vfx.burst(made.body.global_position, Color(0.8, 0.95, 1.0), 40, 5.0, 0.12, 0.7, -5.0, Vector3.UP, 85.0)
	Sound.play(&"rock_crack", made.body.global_position, -2.0, 0.2)

func _update_ice(delta: float) -> void:
	for ice: Ice in _ice.duplicate():
		ice.left -= delta
		if ice.left <= 0.0 or (flood != null and flood.front() >= ice.along - 1.0):
			_shatter(ice)

func _shatter(ice: Ice) -> void:
	_ice.erase(ice)
	Vfx.burst(ice.body.global_position, Color(0.75, 0.92, 1.0), 34, 6.0, 0.17, 0.8, -13.0, Vector3.UP, 85.0, true)
	Sound.play(&"rock_crack", ice.body.global_position, -4.0, 0.2)
	ice.body.queue_free()

# --- Charged water -----------------------------------------------------------------------

@rpc("authority", "call_local", "reliable")
func _charge(at: Vector3, charger: NodePath) -> void:
	_charge_left = CHARGE_SECONDS
	_charge_tick = 0.25
	_charge_at = at
	_charger = get_node_or_null(charger) as CharacterMovement
	if _charge_zone == null:
		_charge_zone = ValleyHazard.make(self, at, 5.5)
	_charge_zone.global_position = at
	_charge_zone.user = _charger
	Vfx.flash_light(at + Vector3.UP, CHARGE_COLOUR, 5.0, 10.0, 0.4)
	Sound.play(&"thunder", at, -4.0, 0.1)
	if water != null:
		water.set_shader_parameter("charge_at", Vector3(at.x, at.z, CHARGE_REACH))

func _update_charge(delta: float) -> void:
	if _charge_left <= 0.0:
		return
	_charge_left -= delta
	_charge_tick -= delta
	if water != null:
		water.set_shader_parameter("charge", clampf(_charge_left * 2.0, 0.0, 1.0))
	if _charge_tick <= 0.0:
		_charge_tick = CHARGE_TICK
		Sound.play(&"zap", _charge_at, -6.0, 0.2)
		for node in get_tree().get_nodes_in_group(&"fighters"):
			var fighter := node as CharacterMovement
			if fighter == null or fighter == _charger or not _in_charge(fighter):
				continue
			Vfx.burst(fighter.global_position + Vector3.UP * 0.7, CHARGE_COLOUR, 14, 5.0, 0.06, 0.25, 0.0, Vector3.UP, 180.0)
			ValleyHazard.strike(fighter, CHARGE_DAMAGE, self, Vector3.ZERO, 0.0, 0.0, 0.2, CHARGE_COLOUR)
	if _charge_left <= 0.0 and _charge_zone != null:
		_charge_zone.queue_free()
		_charge_zone = null

## Touching charged water (standing on the ice or a stone is safe; Lightning doesn't mind).
func _in_charge(fighter: CharacterMovement) -> bool:
	var at := fighter.global_position
	var health := HealthComponent.find_on(fighter)
	return river.contains(at) and at.y < river.surface_height + 0.1 and at.distance_to(_charge_at) < CHARGE_REACH \
		and ValleyHazard.element_of(fighter) != &"lightning" and DamageService.can_damage(_charger, health)

# --- Wind on fire ------------------------------------------------------------------------

func _fan(fighter: CharacterMovement, aim: AimContext) -> void:
	var wind := flat_aim(aim)
	var fire := get_tree().get_first_node_in_group(&"grass_fire") as GrassFire
	var spots := PackedVector3Array()
	if fire != null and not wind.is_zero_approx():
		for patch in fire.burning_positions():
			var offset := patch - fighter.global_position
			if spots.size() >= FAN_PATCHES or offset.length() > FAN_REACH or offset.dot(wind) < -1.0:
				continue
			for ahead in range(1, 4):
				spots.append(patch + wind * GrassFire.CELL * ahead)
	_blow.rpc(fighter.global_position, wind, spots, fighter.get_path())

@rpc("authority", "call_local", "reliable")
func _blow(from: Vector3, wind: Vector3, spots: PackedVector3Array, blower: NodePath) -> void:
	var way := (wind + Vector3.UP * 0.35).normalized()
	Vfx.burst(from + Vector3.UP * 0.6 + wind, Color(0.98, 0.76, 0.82), 26, 11.0, 0.08, 1.3, -1.5, way, 32.0)
	Vfx.burst(from + Vector3.UP * 0.4 + wind, Color(0.62, 0.78, 0.36), 18, 9.0, 0.06, 1.0, -3.0, way, 38.0)
	var source := get_node_or_null(blower)
	for spot in spots:
		if GrassFire.ignite_at(get_tree(), spot, source):
			Vfx.burst(spot + Vector3.UP * 0.5, Color(1.0, 0.55, 0.15), 10, 7.0, 0.1, 0.5, 1.0, way, 25.0)
