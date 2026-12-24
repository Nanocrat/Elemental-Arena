class_name CinderElements
extends ArenaElements
## How the Cinder Caldera answers the elements:
##   Fire lights a steam vent; Water cools a stretch of lava into crust and sets vents off; Earth's heavy moves
##   topple nearby columns; Air bends a burning vent's flame; Lightning makes the ore in a column spark.

const FLAME: Array[String] = ["fire_ember_rush", "fire_coal_step", "fire_kiln", "fire_backdraft", "fire_comet_kick", "fire_phoenix_descent"]
const DOUSE: Array[String] = ["water_undertow", "water_slipstream", "water_needle_rain", "water_glacier_lance", "water_moon_pool", "water_ninth_wave"]
const NEAR: float = 2.2
const QUAKE_REACH: float = 12.0
const WIND_REACH: float = 12.0
const PLATE_SECONDS: float = 9.0
const MAX_PLATES: int = 2
## Length of a plate along the lava, thickness, and its top's height above the calm lava.
const PLATE_LENGTH: float = 4.2
const PLATE_DEPTH: float = 0.5
const PLATE_TOP: float = 0.62

class Plate:
	var body: StaticBody3D
	var channel: int
	var index: int
	var left: float = PLATE_SECONDS

var lava: Array[LavaChannel] = []
var vents: Array[CinderVent] = []
var columns: Array[CinderColumn] = []
var eruption: CinderEruption
var art: CalderaArt

var _plates: Array[Plate] = []

func plate_count() -> int:
	return _plates.size()

func react(fighter: CharacterMovement, ability: AbilityDefinition, aim: AimContext) -> void:
	var move := move_name(ability)
	if move in FLAME:
		var vent := _vent_near(first_spot(fighter, aim, func(at: Vector3) -> bool: return _vent_near(at) != null))
		if vent != null:
			vent.light.rpc(fighter.get_path())
	if move in DOUSE:
		var vent := _vent_near(first_spot(fighter, aim, func(at: Vector3) -> bool: return _vent_near(at) != null))
		if vent != null:
			vent.set_off()
	if move in FROST:
		for i in lava.size():
			var spot := first_spot(fighter, aim, func(at: Vector3) -> bool: return lava[i].is_over(at, -1.0))
			if spot != Vector3.INF and eruption.stage in [CinderEruption.Stage.CALM, CinderEruption.Stage.WARNING]:
				_cool.rpc(i, lava[i].nearest_index(spot))
				break
	if move in WIND:
		for vent in vents:
			if vent.is_lit() and vent.global_position.distance_to(fighter.global_position) < WIND_REACH and not flat_aim(aim).is_zero_approx():
				vent.bend.rpc(flat_aim(aim))
	if move in QUAKE:
		for column in columns:
			if column.global_position.distance_to(fighter.global_position) < QUAKE_REACH:
				column.topple(fighter)
	if move in SHOCK:
		var spot := first_spot(fighter, aim, func(at: Vector3) -> bool: return _column_near(at) != null)
		if spot != Vector3.INF:
			_column_near(spot).charge.rpc(fighter.get_path())

func _vent_near(at: Vector3) -> CinderVent:
	for vent in vents:
		if Vector2(at.x - vent.global_position.x, at.z - vent.global_position.z).length() < NEAR:
			return vent
	return null

func _column_near(at: Vector3) -> CinderColumn:
	for column in columns:
		if column.stage != CinderColumn.Stage.GONE and Vector2(at.x - column.global_position.x, at.z - column.global_position.z).length() < NEAR:
			return column
	return null

# --- Water's crossing --------------------------------------------------------------------

@rpc("authority", "call_local", "reliable")
func _cool(channel_index: int, index: int) -> void:
	var channel := lava[channel_index]
	var at := channel.course[index]
	for plate in _plates:
		if plate.channel == channel_index and channel.course[plate.index].distance_to(at) < PLATE_LENGTH:
			plate.left = PLATE_SECONDS
			return
	if _plates.size() >= MAX_PLATES:
		_break(_plates[0])
	var made := Plate.new()
	made.channel = channel_index
	made.index = index
	made.body = StaticBody3D.new()
	var width := channel.half_at(at) * 2.0 + 0.8
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width, PLATE_DEPTH, PLATE_LENGTH)
	shape.shape = box
	shape.position.y = -PLATE_DEPTH * 0.5
	made.body.add_child(shape)
	if art != null:
		var look := art.hazard_piece("HZ_Plate")
		var size := Vector3(width / 6.2, 1.0, 1.0)
		made.body.add_child(look)
		look.scale = Vector3(0.1, 0.4, 0.1)
		look.create_tween().tween_property(look, "scale", size, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	add_child(made.body)
	var flow := channel.flow_at(index)
	made.body.global_position = Vector3(at.x, channel.surface_y + PLATE_TOP, at.y)
	made.body.rotation.y = atan2(flow.x, flow.y)
	_plates.append(made)
	for node in get_tree().get_nodes_in_group(&"fighters"):     # whoever is in the lava there ends up on top
		var fighter := node as CharacterMovement
		if fighter == null or fighter.net_puppet:
			continue
		var local := made.body.to_local(fighter.global_position)
		if absf(local.x) < width * 0.5 + 0.4 and absf(local.z) < PLATE_LENGTH * 0.5 + 0.4 and local.y < 0.0 and local.y > -2.0:
			fighter.global_position.y = made.body.global_position.y + 0.05
	Vfx.burst(made.body.global_position, Color(0.9, 0.92, 0.98), 40, 5.0, 0.2, 0.9, -1.0, Vector3.UP, 85.0, false, &"air")
	Sound.play(&"geyser", made.body.global_position, -6.0, 0.2)
	Sound.play(&"rock_crack", made.body.global_position, -4.0, 0.2)

func _physics_process(delta: float) -> void:
	super(delta)
	for plate: Plate in _plates.duplicate():
		plate.left -= delta
		if plate.left <= 0.0 or eruption.stage == CinderEruption.Stage.SPILL:
			_break(plate)

func _break(plate: Plate) -> void:
	_plates.erase(plate)
	Vfx.burst(plate.body.global_position, Color(0.32, 0.28, 0.34), 30, 5.0, 0.2, 0.8, -13.0, Vector3.UP, 85.0, true)
	Sound.play(&"rock_crack", plate.body.global_position, -4.0, 0.2)
	plate.body.queue_free()
